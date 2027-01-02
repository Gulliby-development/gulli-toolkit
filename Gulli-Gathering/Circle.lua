local _, ns = ...

-- Where nothing can be drawn on the ground (a cave, a floor the height data does not know), a thin circle round the
-- character's feet: an arrow on it for each place near, and outside it the node with how far it is. It turns with the
-- character, comes by itself and goes as soon as the ground is drawn again.

local S, L, G = ns.Skin, ns.L, ns.Game
local sin, cos, atan2, sqrt, abs, min, max, floor, pi = math.sin, math.cos, math.atan2, math.sqrt, math.abs, math.min, math.max, math.floor, math.pi

local ART = "Interface\\AddOns\\Gulli-Gathering\\Art\\Circle"
-- the picture's sides, the share of the screen's width it takes, its bounds, and how far under the screen's middle the
-- feet are, as a share of its height
local ART_RATIO, WIDE, WIDE_MIN, WIDE_MAX, FEET = 80 / 256, 0.28, 280, 460, 0.18
local MARKS, ICON, ARROW, OUT = 6, 30, 16, 1.24
-- how far a place may be, how much sooner one comes that stands there now, and how far apart two arrows stay
local REACH, LIVE_FIRST, APART = 120, 60, 20 * pi / 180
-- the ground must be out of reach this long before the circle comes, and drawn this long before it goes
local COME, GO = 1.5, 0.8
local LOOK = 0.25

local frame, watch
local missing, back = 0, 0

-- Can the ground not be drawn here: true, false, or nil when it only is not for the moment (the camera looks away).
local function noGround()
    if not ns.GroundRunning() then return IsIndoors ~= nil and IsIndoors() == true end
    return ns.Kit.GroundDots.CannotHere()
end

-- The places the arrows point to, at most MARKS: the loop's next stop, then what stands there now, then the nearest.
-- Each { place, node, d, angle = clockwise from north, live, next }.
function ns.CircleMarks()
    local _, east, north = ns.Here()
    local out = {}
    if not east then return out end
    local function add(place, isNext, live)
        local dx, dy = place.east - east, place.north - north
        local angle = atan2(dx, dy)
        for _, m in ipairs(out) do
            local apart = abs(m.angle - angle) % (2 * pi)
            if m.place == place or min(apart, 2 * pi - apart) < APART then return end
        end
        out[#out + 1] = { place = place, node = place.node, d = sqrt(dx * dx + dy * dy), angle = angle,
            live = live, next = isNext }
    end
    local run = ns.Following() and ns.Loop()
    local stop = run and not run.away and run.next
    if stop then add(stop.place, true, ns.StopGrows(stop)) end
    ns.Kit.ReadNear(GetTime())
    local near = {}
    for i = 1, ns.Kit.nearCount do
        local e = ns.Kit.near[i]
        local live = ns.Grows(e.place) and true or false
        if e.d <= REACH then near[#near + 1] = { place = e.place, live = live, rank = e.d - (live and LIVE_FIRST or 0) + (e.extra and REACH + LIVE_FIRST or 0) } end
    end
    table.sort(near, function(a, b) return a.rank < b.rank end)
    for _, e in ipairs(near) do
        if #out >= MARKS then break end
        add(e.place, false, e.live)
    end
    return out
end

local function build()
    frame = CreateFrame("Frame", "GulliGatheringCircle", UIParent)
    frame:SetFrameStrata("LOW")
    frame:EnableMouse(false)
    frame:Hide()
    frame.line = frame:CreateTexture(nil, "BACKGROUND")
    frame.line:SetTexture(ART)
    frame.line:SetAllPoints()
    frame.line:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.7)
    frame.marks, frame.list = {}, {}
end
local function markOf(i)
    local m = frame.marks[i]
    if m then return m end
    m = ns.StopMark(frame)
    m:Size(ICON)
    m.arrow = frame:CreateTexture(nil, "ARTWORK")
    m.arrow:SetTexture(ns.ARROW)
    m.arrow:SetSize(ARROW, ARROW)
    m.far = S.Text(m, 12, S.TEXT)
    m.far:SetPoint("TOP", m, "BOTTOM", 0, -5)
    m.far:SetWordWrap(false)
    frame.marks[i] = m
    return m
end

local function place()
    local w, h = tonumber((UIParent:GetWidth())) or 1366, tonumber((UIParent:GetHeight())) or 768
    local size = max(WIDE_MIN, min(WIDE_MAX, w * WIDE))
    if frame.wide == size and frame.high == h then return end
    frame.wide, frame.high = size, h
    frame:SetSize(size, size * ART_RATIO)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -h * FEET)
end

-- Reads the places anew; with `only` that one alone.
local function fill(only)
    frame.list = only and {} or ns.CircleMarks()
    local _, east, north = ns.Here()
    if only and east then
        local dx, dy = only.east - east, only.north - north
        frame.list[1] = { place = only, node = only.node, d = sqrt(dx * dx + dy * dy), angle = atan2(dx, dy), live = true }
    end
    for i, e in ipairs(frame.list) do
        local m = markOf(i)
        m:Look(e.node, e.next and "next" or nil, e.live)
        m.far:SetText(L.YARDS:format(floor(e.d + 0.5)))
        local c = ns.BandColor(ns.Band(e.node))
        m.arrow:SetVertexColor(c[1], c[2], c[3], 1)
        m:Show()
        m.arrow:Show()
    end
    for i = #frame.list + 1, #frame.marks do
        frame.marks[i]:Hide()
        frame.marks[i].arrow:Hide()
    end
end
-- Puts them round the circle for the way the character faces. False when the game does not tell it.
local function turn()
    local facing = GetPlayerFacing and GetPlayerFacing()
    if not G.Readable(facing) or type(facing) ~= "number" then return false end
    if facing == frame.facing then return true end
    frame.facing = facing
    -- the line lies 4 of the picture's 256 pixels inside its edge
    local a, b = frame.wide / 2 * (1 - 8 / 256), frame.wide * ART_RATIO / 2 * (1 - 8 / 80)
    for i, e in ipairs(frame.list) do
        local m, at = frame.marks[i], e.angle + facing
        local x, y = sin(at) * a, cos(at) * b
        m.arrow:ClearAllPoints()
        m.arrow:SetPoint("CENTER", frame, "CENTER", x, y)
        m.arrow:SetRotation(-atan2(x, y))
        m:ClearAllPoints()
        m:SetPoint("CENTER", frame, "CENTER", x * OUT, y * OUT + (y >= 0 and ICON * 1.05 or -ICON * 0.5))
    end
    return true
end

local function hide()
    if frame and frame:IsShown() then frame:Hide() end
end
local function show(only)
    if not frame then build() end
    place()
    fill(only)
    frame.facing = nil
    if #frame.list == 0 or not turn() then return hide() end
    if not frame:IsShown() then
        frame:Show()
        S.MotionIn(frame, 0, S.BASE)
    end
end

local function rests()
    return G.InCombat() or IsResting() or UnitOnTaxi("player") == true or UnitIsDeadOrGhost("player")
        or IsInInstance and IsInInstance() == true
end

-- One look: is the ground missing for long enough, and is there something to point to.
function ns.CircleStep(elapsed)
    if rests() then
        missing = 0
        return hide()
    end
    local no = noGround()
    if no == true then missing, back = missing + elapsed, 0
    elseif no == false then
        back = back + elapsed
        -- a circle not out yet starts over: short misses one after another are no cave
        if back >= GO or missing < COME then missing = 0 end
    end
    if missing >= COME then return show() end
    -- the ground is there but nothing can be drawn now: one arrow to what stands behind the player (Near.lua)
    local only = ns.NearLost()
    if only then return show(only) end
    hide()
end

function ns.CircleWanted()
    return ns.entered and not ns.paused and ns.db ~= nil and ns.db.circle == true
        and (ns.Looks() or ns.Following()) or false
end

-- Starts or stops it: after entering the world, a setting, a pause, a loop, a profession learned.
function ns.CircleApply()
    if not ns.CircleWanted() then
        if watch then watch:Hide() end
        missing = 0
        return hide()
    end
    if not watch then
        watch = CreateFrame("Frame")
        watch:Hide()
        local since = 0
        watch:SetScript("OnUpdate", function(_, elapsed)
            elapsed = elapsed or 0
            since = since + elapsed
            if since >= LOOK then
                ns.CircleStep(since)
                since = 0
            elseif frame and frame:IsShown() and not turn() then
                hide()
            end
        end)
    end
    watch:Show()
end

-- For the previews.
function ns.CircleFrame() return frame end
