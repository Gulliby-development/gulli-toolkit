local _, ns = ...

-- Whether something stands at a spot, asked of the minimap. Taken from NodeRadar 3.25.1 (Map.lua), Copyright (C) 2026
-- ThPi, GPL-3.0-or-later; changed by us: the hooks are laid at the first reading, a map the player hid is not handled,
-- no heights and no log.
-- An addon cannot point the minimap's mouseover anywhere but at the real cursor. The client resolves it once per frame,
-- before OnUpdate, for wherever the minimap was drawn, so a spot is read by moving the minimap under the resting cursor
-- in one frame and asking C_TooltipInfo.GetMinimapMouseover() in the next. A hidden map still reads. For the frames a
-- reading takes the minimap is out of sight and out of the player's way (LiveCover.lua stands in for it); between
-- readings it is back in its place.

local M = {}
ns.LiveMap = M

local G = ns.Game
local isSecret = G.Secret
local abs, huge = math.abs, math.huge

-- stands in a reading for a line whose text the client keeps secret
M.HIDDEN = "?"

-- Whether this client can be asked at all.
function M.Available()
    return C_TooltipInfo ~= nil and type(C_TooltipInfo.GetMinimapMouseover) == "function"
        and rawget(_G, "Minimap") ~= nil and type(Minimap.UpdateBlips) == "function"
end

-- The gamepad interface keeps the cursor hidden in the middle of the screen (its GamepadReticle stands there), which
-- may count as looking round with the mouse all the time. Read there only where ns.LIVE_PAD says so (Pocket Neats).
function M.Pad()
    return InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() == true
end

-- far enough off every screen that nothing of the map is drawn
local PARK = -10000
-- a second refresh of the blips after the map came home, once the client has settled
local BLIP_REFRESH_DELAY = 0.1
-- a cursor that ended more than this many pixels from where the map was placed for it was read between the two points
local CURSOR_DRIFT_PX = 2
-- how far down the minimap's frame tree addon pins and buttons are looked for
local CHILD_DEPTH = 4
-- Alpha does not reach the icons the client draws itself, so they are shrunk out of sight while the map is away.
local ICON_HIDE_SCALE = 0.01

-- Minimap addons hook these on the minimap itself and put it straight back. The frame type's own methods skip those
-- hooks.
local frameMethods
local function call(method, ...)
    return frameMethods[method](Minimap, ...)
end

local held
local iconScale = 1
local iconHidden = false

-- Below an alpha of 1 the client redraws the map's terrain empty and keeps it so until the player moves. So the map
-- hides behind a transparent mask, which covers what the client draws, while its own frames and textures take alpha 0.
local EMPTY_MASK = "Interface\\AddOns\\Gulli-Gathering\\Art\\Empty"
local SQUARE_MASK = "Interface\\Buttons\\WHITE8X8"
local FOREVER_MASK = "ui-hud-minimap-frame-generic-mask"
local CLASSIC_MASK = "Textures\\MinimapMask"

-- the mask a minimap addon (or our farm map) gave the map; the client has no getter
local maskSet
-- set while we take the mask away or put it back, which is no addon's choice
local ownMask = false

local function emptyMask()
    ownMask = true
    call("SetMaskTexture", EMPTY_MASK)
    ownMask = false
end

local function setup()
    if frameMethods then return end
    local meta = getmetatable(Minimap)
    frameMethods = type(meta) == "table" and type(meta.__index) == "table" and meta.__index or Minimap
    if type(Minimap.SetMaskTexture) == "function" then
        hooksecurefunc(Minimap, "SetMaskTexture", function(_, mask)
            if ownMask or isSecret(mask) then return end
            if type(mask) == "string" or type(mask) == "number" then maskSet = mask end
            -- minimap skins give their mask again when the map's size changes, as it does for every reading
            if held and held.away and held.masked then emptyMask() end
        end)
    end
    -- there is no getter for the icon scale either
    if type(Minimap.SetIconScale) == "function" then
        hooksecurefunc(Minimap, "SetIconScale", function(_, scale)
            if not iconHidden and type(scale) == "number" then iconScale = scale end
        end)
    end
end

-- The mask the map wears at home: one an addon set since, else the game's for the map's shape; and whether one was set.
function M.HomeMask()
    if maskSet then return maskSet, true end
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then return SQUARE_MASK, false end
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(FOREVER_MASK) then return FOREVER_MASK, false end
    return CLASSIC_MASK, false
end

-- A file added while the game runs is found only after a restart; without it the map falls back to hiding by alpha.
local maskLoads
local function canMask()
    if maskLoads == nil then
        local probe = UIParent:CreateTexture(nil, "BACKGROUND")
        probe:Hide()
        maskLoads = probe:SetTexture(EMPTY_MASK) == true and type(frameMethods.SetMaskTexture) == "function"
    end
    return maskLoads
end

-- Buttons shown only while the cursor is over the map - LibDBIcon's, SexyMap's - fade
-- in when a reading puts the map under it, and fade out at home a moment later. Shrunk
-- to this scale they do both out of sight, and stay shrunk until hidden again: at least
-- SETTLE_MIN after the map came home, at most SETTLE_MAX, or at once when the cursor is
-- on the map. After Lueur.
local SHRINK_SCALE = 0.001
local SETTLE_MIN, SETTLE_MAX = 1.5, 3
-- shrunk frame -> its own scale; outlives the reading that shrank it
local shrunk = {}

local function locked(object)
    return G.InCombat() and object.IsProtected and object:IsProtected()
end

local function unseen(object, alpha)
    return alpha == 0 or not object:IsShown()
end

local function shrink(frame)
    if shrunk[frame] or not frame.IsObjectType or not frame:IsObjectType("Frame")
        or locked(frame) then
        return
    end
    local scale = frame:GetScale()
    if isSecret(scale) then return end
    shrunk[frame] = scale
    frame:SetScale(SHRINK_SCALE)
end

local function settle(now)
    if not next(shrunk) then return end
    local waited = GetTime() - (held and held.homeAt or -huge)
    if not now and waited < SETTLE_MIN then return end
    local over = Minimap:IsMouseOver()
    for frame, scale in pairs(shrunk) do
        local alpha = frame:GetAlpha()
        if (now or over or waited > SETTLE_MAX or isSecret(alpha) or unseen(frame, alpha))
            and not locked(frame) then
            frame:SetScale(scale)
            shrunk[frame] = nil
        end
    end
end

local function hideOwn(object)
    if held.own[object] ~= nil or isSecret(object) then return end
    local alpha = object:GetAlpha()
    if isSecret(alpha) or locked(object) then return end
    held.own[object] = alpha
    object:SetAlpha(0)
    if unseen(object, alpha) then shrink(object) end
end

-- The map's own frames and textures, which the mask leaves visible. Every frame of a
-- reading: a button an addon shows when the cursor is over the map, and a pin it adds
-- meanwhile, go out of sight again.
local function hideOwnAll()
    for object in pairs(held.own) do
        local alpha = object:GetAlpha()
        if not isSecret(alpha) and alpha > 0 then
            object:SetAlpha(0)
            shrink(object)
        end
    end
    local count = Minimap:GetNumChildren()
    if count == held.ownChildren then return end
    held.ownChildren = count
    for _, child in ipairs({ Minimap:GetChildren() }) do hideOwn(child) end
    for _, region in ipairs({ Minimap:GetRegions() }) do hideOwn(region) end
end

function M.IconScale() return iconScale end

function M.IsHeld() return held ~= nil end

-- Whether the map is away from its place right now, under the cursor for a reading.
function M.IsAway() return held ~= nil and held.away == true end

-- The client delivers a reading's mouseover tooltip up to a few frames late, when the
-- map may be home again; anything within this window still belongs to the reading.
local LATE_TOOLTIP_SECONDS = 0.5

function M.JustRead()
    return held ~= nil and (held.away or GetTime() - (held.homeAt or -huge) < LATE_TOOLTIP_SECONDS)
end

-- Frames the client protects cannot be moved in a fight.
function M.CanChange() return not G.InCombat() or not Minimap:IsProtected() end

-- Addon pins and buttons hang under the minimap and travel with it: a mouse-enabled one
-- under the cursor takes the mouseover from the map, and one that opts out of its
-- parent's alpha stays visible. Both are switched off while the map is away, or hidden at home; `store` keeps
-- what was switched off to be put back.
-- Whether a frame takes clicks and hears the cursor, or nil when the game does not say.
local function mouseOf(frame)
    if not (frame.IsMouseClickEnabled and frame.IsMouseMotionEnabled) then return nil end
    local clicks, motion = frame:IsMouseClickEnabled(), frame:IsMouseMotionEnabled()
    if isSecret(clicks) or isSecret(motion) then return nil end
    return { clicks = clicks == true, motion = motion == true }
end

local function deafen(frame, store)
    local mouse = mouseOf(frame)
    if store.mouse[frame] or not mouse or not (mouse.clicks or mouse.motion) then return end
    store.mouse[frame] = mouse
    frame:EnableMouse(false)
end

local function mute(frame, depth, store)
    if depth > CHILD_DEPTH then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not locked(child) then deafen(child, store) end
        if child.IsIgnoringParentAlpha and child:IsIgnoringParentAlpha() then
            store.alpha[child] = true
            child:SetIgnoreParentAlpha(false)
        end
        mute(child, depth + 1, store)
    end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.IsIgnoringParentAlpha and region:IsIgnoringParentAlpha() then
            store.alpha[region] = true
            region:SetIgnoreParentAlpha(false)
        end
    end
end

local function unmute(store)
    for frame, mouse in pairs(store.mouse) do
        frame:SetMouseClickEnabled(mouse.clicks)
        frame:SetMouseMotionEnabled(mouse.motion)
    end
    for region in pairs(store.alpha) do region:SetIgnoreParentAlpha(true) end
    wipe(store.mouse)
    wipe(store.alpha)
end

local function anchorsOf(frame)
    local list = {}
    for index = 1, frame:GetNumPoints() do list[index] = { frame:GetPoint(index) } end
    return list
end

local function sameAnchors(a, b)
    if #a ~= #b then return false end
    for index, point in ipairs(a) do
        for field = 1, 5 do
            if point[field] ~= b[index][field] then return false end
        end
    end
    return true
end

-- LibDBIcon and SexyMap place a minimap button - HereBeDragons a map pin - at an offset
-- worked out from the map's width at that moment; one placed while the map is shrunk for
-- a reading would stay off its place, so it gets back the anchor it had before.
local function restoreButtons()
    for child, before in pairs(held.buttons) do
        if not sameAnchors(before, anchorsOf(child)) then
            child:ClearAllPoints()
            for _, point in ipairs(before) do child:SetPoint(unpack(point)) end
        end
    end
    wipe(held.buttons)
end

-- HereBeDragons places minimap pins from the map's width, cached at its full update once
-- a second; one taken while the map is shrunk for a reading draws every pin near the
-- centre until the next. GatherMate2 and Guidelime share the LibStub copy, Questie ships
-- its own as a QuestieLoader module; their update frames wait while the map is away.
local function pinUpdaters()
    local found = {}
    local questie = type(QuestieLoader) == "table" and type(QuestieLoader._modules) == "table"
        and QuestieLoader._modules.HBDPins or nil
    for _, pins in ipairs({ LibStub and LibStub("HereBeDragons-Pins-2.0", true) or false, questie or false }) do
        if pins and pins.Minimap == Minimap and pins.updateFrame and pins.updateFrame:IsShown() then
            found[#found + 1] = pins.updateFrame
        end
    end
    return found
end

-- Frames outside the minimap's tree but anchored into it - Blizzard's coordinates and LFG
-- eye, a skin's border - travel with it to the cursor without taking its alpha. They are
-- looked for among UIParent's children and in the minimap's cluster; deeper in UIParent
-- would cost a walk of every addon's frames per burst.
local CLUSTER_DEPTH = 3
-- generations between a region and the minimap that still count as inside it
local INSIDE_DEPTH = 10

local function usable(object)
    return object ~= nil and not isSecret(object) and type(object) == "table"
        and not (object.IsForbidden and object:IsForbidden())
end

local function insideMinimap(object)
    for _ = 1, INSIDE_DEPTH do
        if object == Minimap then return true end
        object = object:GetParent()
        if not usable(object) then return false end
    end
    return false
end

local function anchoredToMinimap(frame, answered)
    if answered[frame] ~= nil then return answered[frame] end
    answered[frame] = false
    -- anchors may be any region; a Line refuses the point getters
    local ok, points = pcall(frame.GetNumPoints, frame)
    if not ok or isSecret(points) or type(points) ~= "number" then return false end
    for index = 1, points do
        local got, _, relative = pcall(frame.GetPoint, frame, index)
        if got and usable(relative) and (insideMinimap(relative) or relative.GetNumPoints
            and anchoredToMinimap(relative, answered)) then
            answered[frame] = true
            return true
        end
    end
    return false
end

local function findFollowers(parent, depth, answered, found)
    for _, frame in ipairs({ parent:GetChildren() }) do
        if frame ~= Minimap and usable(frame) then
            if anchoredToMinimap(frame, answered) then
                if not insideMinimap(frame) then found[#found + 1] = frame end
            elseif parent ~= UIParent and depth < CLUSTER_DEPTH then
                findFollowers(frame, depth + 1, answered, found)
            end
        end
    end
end

local function followers()
    local found, answered = {}, {}
    findFollowers(UIParent, 1, answered, found)
    if MinimapCluster then findFollowers(MinimapCluster, 1, answered, found) end
    return found
end

local function hideFollowers(found, store)
    for _, frame in ipairs(found) do
        local alpha = frame:GetAlpha()
        if not store.followers[frame] and not isSecret(alpha)
            and not (G.InCombat() and frame:IsProtected()) then
            store.followers[frame] = alpha
            frame:SetAlpha(0)
            deafen(frame, store)
            mute(frame, 1, store)
        end
    end
end

-- The minimap draws quest areas whatever its alpha, so a reading on a large map flashes
-- them across the screen; and since 70938 a reading cannot tell a mailbox, a trainer or
-- a flight master from a node. So every tracking that is no spell - the gathering ones
-- are - is off while the map is away. The client keeps it otherwise, so a list left at
-- login is a session that ended mid-reading.
local function trackingIndex(filterID)
    for index = 1, C_Minimap.GetNumTrackingTypes() do
        local filter = C_Minimap.GetTrackingFilter(index)
        if type(filter) == "table" and not isSecret(filter) and filter.filterID == filterID then
            return index
        end
    end
end

local function hideOtherTracking()
    if not (C_Minimap.GetTrackingFilter and C_Minimap.SetTracking) then return end
    local off = {}
    for index = 1, C_Minimap.GetNumTrackingTypes() do
        local filter, info = C_Minimap.GetTrackingFilter(index), C_Minimap.GetTrackingInfo(index)
        if type(filter) == "table" and not isSecret(filter) and type(filter.filterID) == "number"
            and type(info) == "table" and not isSecret(info) and info.active == true
            and not isSecret(info.spellID) and (info.spellID == nil or info.spellID == 0) then
            off[#off + 1] = filter.filterID
        end
    end
    if #off == 0 then return end
    ns.cdb.trackingOff = off
    held.trackingOff = off
    for _, filterID in ipairs(off) do
        local index = trackingIndex(filterID)
        if index then C_Minimap.SetTracking(index, false) end
    end
end

local function restoreTracking(off)
    for _, filterID in ipairs(off) do
        local index = trackingIndex(filterID)
        if index then C_Minimap.SetTracking(index, true) end
    end
    ns.cdb.trackingOff = nil
end

-- A list left at a login is a session that ended in the middle of a reading (Core.lua, PLAYER_ENTERING_WORLD).
function M.Leftover()
    local off = ns.cdb and ns.cdb.trackingOff
    if type(off) ~= "table" or (held and held.away) then return end
    if C_Minimap and C_Minimap.GetTrackingFilter and C_Minimap.SetTracking then restoreTracking(off) end
end

local function applyIconScale(shrunk)
    if type(Minimap.SetIconScale) ~= "function" or shrunk == iconHidden then return end
    if shrunk then
        iconHidden = true
        Minimap:SetIconScale(ICON_HIDE_SCALE)
    else
        Minimap:SetIconScale(iconScale)
        iconHidden = false
    end
end

-- Out of sight and out of the player's way: invisible, above every frame, unclamped so
-- it can sit anywhere, deaf to clicks and the wheel - which would ping or zoom - but not
-- to hover, which is what produces the mouseover.
local function goAway()
    -- first what it was, all of it: an error after that finds its way back through comeHome
    local found = followers()
    held.points = anchorsOf(Minimap)
    for _, child in ipairs({ Minimap:GetChildren() }) do held.buttons[child] = anchorsOf(child) end
    held.width, held.height = Minimap:GetSize()
    held.ownAlpha = Minimap:GetAlpha()
    held.strata = Minimap:GetFrameStrata()
    held.clamped = Minimap:IsClampedToScreen()
    held.clicks = Minimap:IsMouseClickEnabled()
    held.motion = Minimap:IsMouseMotionEnabled()
    held.wheel = Minimap:IsMouseWheelEnabled()
    held.pinUpdaters = pinUpdaters()
    held.away = true
    ns.LiveCover.Begin(found)
    for _, updater in ipairs(held.pinUpdaters) do updater:Hide() end

    held.masked = canMask()
    if held.masked then
        emptyMask()
        held.ownChildren = nil
        hideOwnAll()
    else
        call("SetAlpha", 0)
    end
    Minimap:SetFrameStrata("TOOLTIP")
    call("SetClampedToScreen", false)
    Minimap:SetMouseClickEnabled(false)
    Minimap:EnableMouseWheel(false)
    Minimap:SetMouseMotionEnabled(true)
    applyIconScale(true)
    mute(Minimap, 1, held)
    hideFollowers(found, held)
    hideOtherTracking()
end

-- a refresh that comes after a reading has taken the map away again would be wasted
local function refreshBlips()
    if held and held.away then return end
    Minimap:UpdateBlips()
end

-- After a reading the client may keep part of the terrain undrawn until the player moves
-- or zooms; a zoom step there and back in one frame redraws it without a visible change.
local function redrawTerrain()
    if not held or held.away then return end
    local zoom = call("GetZoom")
    call("SetZoom", zoom > 0 and zoom - 1 or zoom + 1)
    call("SetZoom", zoom)
end

local function comeHome()
    call("ClearAllPoints")
    for _, point in ipairs(held.points) do call("SetPoint", unpack(point)) end
    call("SetSize", held.width, held.height)
    if held.masked then
        -- through the hooks: an addon that keeps its own mask on the map sees it go back
        ownMask = true
        pcall(Minimap.SetMaskTexture, Minimap, (M.HomeMask()))
        ownMask = false
        for object, alpha in pairs(held.own) do object:SetAlpha(alpha) end
        wipe(held.own)
    else
        call("SetAlpha", held.ownAlpha)
    end
    Minimap:SetFrameStrata(held.strata)
    call("SetClampedToScreen", held.clamped)
    Minimap:SetMouseClickEnabled(held.clicks)
    Minimap:SetMouseMotionEnabled(held.motion)
    Minimap:EnableMouseWheel(held.wheel)
    applyIconScale(false)
    for frame, alpha in pairs(held.followers) do frame:SetAlpha(alpha) end
    wipe(held.followers)
    unmute(held)
    if held.trackingOff then
        restoreTracking(held.trackingOff)
        held.trackingOff = nil
    end
    restoreButtons()
    for _, updater in ipairs(held.pinUpdaters or {}) do updater:Show() end
    held.pinUpdaters = nil
    ns.LiveCover.End()
    held.away = false
    held.homeAt = GetTime()
    -- The client applies the home size a frame late, and a refresh now alone left the
    -- blips from before the burst on the map - NPCs long left behind - until its own
    -- next refresh.
    Minimap:UpdateBlips()
    C_Timer.After(0, refreshBlips)
    C_Timer.After(BLIP_REFRESH_DELAY, refreshBlips)
    -- after the home size applies, still under the fading stand-in
    C_Timer.After(BLIP_REFRESH_DELAY, redrawTerrain)
end

-- After a burst: back in its own place, as the player left it.
function M.GoHome()
    if held and held.away then comeHome() end
end

-- Allows readings. The map stays in its place and goes away only for the frames a reading takes; its place is taken
-- anew each time, so the player may move it between.
function M.Hold()
    setup()
    if not held then
        held = { mouse = {}, alpha = {}, buttons = {}, followers = {}, own = {}, away = false }
    end
end

-- Ends them, with the map in its place. False when the game does not let us move it now.
function M.Release()
    if not held then return true end
    if held.away and not M.CanChange() then return false end
    if held.away then comeHome() end
    settle(true)
    held = nil
    return true
end

-- Every frame while the map is held: what addons show on it while away goes out of sight again, and at home what was
-- shrunk gets its size back once hidden.
function M.Tick()
    if not held.away then settle(false)
    elseif held.masked then hideOwnAll() end
end

-- Whether the map is away and `pixels` across, ready to go under the cursor.
function M.Ready(pixels)
    return held.away and abs(Minimap:GetWidth() * Minimap:GetEffectiveScale() - pixels) < 0.01
end

-- The client applies a new icon scale only a frame later - until then it draws the
-- blips at full size. So the map is made invisible, shrunk and resized off screen, a
-- frame before it goes under the cursor. The new size takes effect only once the map
-- is on screen; the scanner lets that first frame under the cursor pass unread.
function M.Prepare(pixels)
    if not held.away then goAway() end
    M.Resize(pixels)
    call("ClearAllPoints")
    call("SetPoint", "CENTER", UIParent, "BOTTOMLEFT", PARK, PARK)
end

-- `pixels` across; only while the map is away.
function M.Resize(pixels)
    local size = pixels / Minimap:GetEffectiveScale()
    call("SetSize", size, size)
end

-- The cursor as sampled once per frame, and how far it moved since the frame before.
local cursor = { vx = 0, vy = 0 }

-- Whether the cursor moves as it did a frame earlier - resting counts - so that where it
-- will be when a reading is read can be foretold. Called once every frame.
function M.CursorSteady()
    local x, y = GetCursorPosition()
    local steady = false
    if cursor.x then
        local vx, vy = x - cursor.x, y - cursor.y
        steady = abs(vx - cursor.vx) <= CURSOR_DRIFT_PX
            and abs(vy - cursor.vy) <= CURSOR_DRIFT_PX
        cursor.vx, cursor.vy = vx, vy
    end
    cursor.x, cursor.y = x, y
    return steady
end

-- Puts the prepared minimap so that the point (ox, oy) - in map units from its centre -
-- lies under the cursor `ahead` frames from now, when the reading is read: where the
-- cursor will be if it keeps moving as it did over the last frame.
function M.Place(ox, oy, ahead)
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    cursorX, cursorY = cursorX + cursor.vx * ahead, cursorY + cursor.vy * ahead
    call("ClearAllPoints")
    call("SetPoint", "CENTER", UIParent, "BOTTOMLEFT", cursorX / scale - ox, cursorY / scale - oy)
    Minimap:UpdateBlips()
    held.cursorX, held.cursorY = cursorX, cursorY
end

-- Where the cursor sits now relative to the map's centre, in map units. The cursor may
-- have moved since the map was placed, and another addon may have moved the map; the
-- mouseover belongs to this point, not to the one aimed at.
function M.CursorOffset()
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    local mapX, mapY = Minimap:GetCenter()
    return cursorX / scale - mapX, cursorY / scale - mapY
end

-- Names without the client's markup: the arrow of a node above or below, colours, links.
local function plain(text)
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""):gsub("|n", " ")
    return strtrim(text)
end

-- Every name under the cursor, M.HIDDEN for a line the client keeps secret, or nil when the reading does not count:
-- what counts is that the cursor stayed put and lies on the map. The second value: the game hid the whole answer.
function M.Read()
    -- a press since the map was placed: while the camera turns most frames resolve nothing
    local pad = M.Pad()
    if IsMouselooking() and not pad or IsMouseButtonDown() then return nil end
    local cursorX, cursorY = GetCursorPosition()
    if abs(cursorX - held.cursorX) > CURSOR_DRIFT_PX or abs(cursorY - held.cursorY) > CURSOR_DRIFT_PX then return nil end
    local ox, oy = M.CursorOffset()
    local half = Minimap:GetWidth() / 2
    if abs(ox) > half or abs(oy) > half then return nil end
    -- a hidden cursor may not reach the map at all: that is no empty spot but no answer
    if pad and GetMouseFoci()[1] ~= Minimap then return nil, true end
    local data = C_TooltipInfo.GetMinimapMouseover()
    if isSecret(data) then return nil, true end
    if data == nil then return {} end
    if type(data) ~= "table" then return nil end
    if isSecret(data.lines) then return nil, true end
    local names = {}
    for _, line in ipairs(type(data.lines) == "table" and data.lines or {}) do
        local text
        if isSecret(line) then names[#names + 1] = M.HIDDEN
        elseif type(line) == "table" then text = line.leftText end
        if isSecret(text) then
            names[#names + 1] = M.HIDDEN -- something stands here, not what
        elseif type(text) == "string" then
            for row in text:gmatch("[^\n]+") do
                local name = plain(row)
                if name ~= "" then names[#names + 1] = name end
            end
        end
    end
    return names
end
