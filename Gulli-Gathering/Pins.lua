-- The marks on the maps: the loop as a line with its stops and the other places as dots, on the world
-- map and at the minimap, and the tooltips of nodes and creatures. It only shows what Core.lua and
-- Loop.lua hold. The world map's frames and pins are never touched: ours lie on a layer over its canvas.
-- Where a place shows at the minimap follows NodeRadar's SpawnRings.lua by ThPi (GNU GPL v3 or later,
-- the licence of this repository).
local _, ns = ...
local L, S, G, R = ns.L, ns.Skin, ns.Game, ns.Routes
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

local ART = "Interface\\AddOns\\Gulli-Gathering\\Art\\"
local BLACK = { 0.03, 0.02, 0.01, 1 }
local PLAIN = { 1, 1, 1 }
local PASSED = { 0.42, 0.40, 0.37, 1 }

-- What a node gives the skill, as a colour (the quest log's steps) and as a shape.
local STEP = { high = 66, always = 63, often = 60, rare = 55, never = 40 }
function ns.BandColor(band)
    if not STEP[band] then return S.GOLD_DIM end
    return S.LevelColor(STEP[band], 60)
end
ns.BAND_ART = { always = ART .. "Always", often = ART .. "Often", rare = ART .. "Rare" }
ns.ARROW = ART .. "Arrow"
local SPOT = ART .. "Spot"
-- The white light round a mark of something that stands there now (Live.lua); its middle is free, and it is this
-- much wider than the mark.
local HALO, HALO_WIDE = ART .. "Halo", 1.8
function ns.BandText(band)
    local text = ns.Text("BAND_" .. band:upper())
    local c = ns.BandColor(band)
    return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, text)
end

-- A stop ----------------------------------------------------------------------------------------------

-- A node's icon in a ring of its colour, with the mark of what it gives: mark:Look(node, state, live), the
-- state "next", "passed" or nil; live = it stands there now.
function ns.StopMark(parent, kind)
    local m = CreateFrame(kind or "Frame", nil, parent)
    m.glow = m:CreateTexture(nil, "BACKGROUND", nil, 0)
    m.glow:SetTexture(S.GLOW_TEX)
    m.glow:SetPoint("CENTER")
    m.halo = m:CreateTexture(nil, "BACKGROUND", nil, 0)
    m.halo:SetTexture(HALO)
    m.halo:SetPoint("CENTER")
    m.halo:Hide()
    m.edge = S.Circle(m, 10, BLACK, "BACKGROUND", 1)
    m.ring = S.Circle(m, 10, BLACK, "BACKGROUND", 2)
    m.fill = S.Circle(m, 10, BLACK, "BACKGROUND", 3)
    m.tex = m:CreateTexture(nil, "ARTWORK")
    m.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(m, m.tex)
    m.badge = S.Circle(m, 10, BLACK, "OVERLAY", 1)
    m.mark = m:CreateTexture(nil, "OVERLAY", nil, 2)
    for _, t in ipairs({ m.edge, m.ring, m.fill, m.tex }) do t:SetPoint("CENTER") end
    m.badge:SetPoint("CENTER", m, "BOTTOMRIGHT", -2, 3)
    m.mark:SetPoint("CENTER", m.badge, "CENTER")
    function m:Size(size)
        if self.size == size then return end
        self.size = size
        self:SetSize(size, size)
        local thick = max(1.5, size * 0.09)
        self.glow:SetSize(size * 1.9, size * 1.9)
        self.halo:SetSize(size * HALO_WIDE, size * HALO_WIDE)
        self.edge:SetSize(size, size)
        self.ring:SetSize(size - 2, size - 2)
        self.fill:SetSize(size - 2 - 2 * thick, size - 2 - 2 * thick)
        self.tex:SetSize(size - 3 - 2 * thick, size - 3 - 2 * thick)
        local badge = max(9, size * 0.5)
        self.badge:SetSize(badge, badge)
        self.mark:SetSize(badge * 0.72, badge * 0.72)
    end
    function m:Look(node, state, live)
        local band = ns.Band(node)
        self.halo:SetShown(live == true)
        local c = state == "passed" and PASSED or ns.BandColor(band)
        self.tex:SetTexture(ns.NodeIcon(node))
        if self.tex.SetDesaturated then self.tex:SetDesaturated(state == "passed") end
        self.tex:SetVertexColor(1, 1, 1, state == "passed" and 0.55 or 1)
        self.ring:SetVertexColor(c[1], c[2], c[3], 1)
        self.glow:SetShown(state == "next")
        self.glow:SetVertexColor(ns.Kit.AIM[1], ns.Kit.AIM[2], ns.Kit.AIM[3], 0.9)
        local art = state ~= "passed" and ns.BAND_ART[band] or nil
        self.badge:SetShown(art ~= nil)
        self.mark:SetShown(art ~= nil)
        if art then
            self.mark:SetTexture(art)
            self.mark:SetVertexColor(c[1], c[2], c[3], 1)
        end
    end
    return m
end

-- Pools: pool(i) gives the i-th part, pool.rest(n) hides the ones after n.
local function pooled(make)
    local list = {}
    return setmetatable({ list = list, rest = function(n) for i = n + 1, #list do list[i]:Hide() end end }, {
        __call = function(_, i)
            if not list[i] then list[i] = make() end
            list[i]:Show()
            return list[i]
        end })
end
local function dotPool(layer)
    return pooled(function()
        local d = S.Circle(layer, 8, BLACK, "BORDER", 1)
        d.core = S.Circle(layer, 6, BLACK, "BORDER", 2)
        d.core:SetPoint("CENTER", d, "CENTER")
        hooksecurefunc(d, "Hide", function() d.core:Hide() end)
        hooksecurefunc(d, "Show", function() d.core:Show() end)
        return d
    end)
end
local function linePool(layer, thick, sub)
    return pooled(function()
        local l = layer:CreateLine(nil, "BACKGROUND", nil, sub)
        l:SetThickness(thick)
        return l
    end)
end
local function dot(d, size, color, alpha)
    d:SetSize(size, size)
    d:SetVertexColor(BLACK[1], BLACK[2], BLACK[3], 0.85 * alpha)
    d.core:SetSize(size - 2, size - 2)
    d.core:SetVertexColor(color[1], color[2], color[3], alpha)
end

-- At the minimap a mark is only a ring: the game draws its yellow dot for what stands there now, and that dot must
-- show inside. A stop of the loop is a bigger ring with the mark of what it gives; the next one has a blue ring round it.
local function ringPool(layer)
    return pooled(function()
        local d = layer:CreateTexture(nil, "BORDER", nil, 1)
        d:SetTexture(SPOT)
        return d
    end)
end
local function ring(d, size, color, alpha)
    d:SetSize(size, size)
    d:SetVertexColor(color[1], color[2], color[3], alpha)
end
local function haloPool(layer)
    return pooled(function()
        local d = layer:CreateTexture(nil, "BACKGROUND", nil, 7)
        d:SetTexture(HALO)
        return d
    end)
end
local function halo(d, size)
    d:SetSize(size * HALO_WIDE, size * HALO_WIDE)
end
local function stopRing(layer)
    local m = CreateFrame("Frame", nil, layer)
    m.halo = m:CreateTexture(nil, "BACKGROUND", nil, 7)
    m.halo:SetTexture(HALO)
    m.halo:SetPoint("CENTER")
    m.ring, m.aim = m:CreateTexture(nil, "BORDER", nil, 2), m:CreateTexture(nil, "BORDER", nil, 1)
    m.ring:SetTexture(SPOT)
    m.aim:SetTexture(SPOT)
    m.ring:SetPoint("CENTER")
    m.aim:SetPoint("CENTER")
    m.badge = S.Circle(m, 9, BLACK, "OVERLAY", 1)
    m.badge:SetPoint("CENTER", m, "BOTTOMRIGHT", -2, 2)
    m.mark = m:CreateTexture(nil, "OVERLAY", nil, 2)
    m.mark:SetPoint("CENTER", m.badge, "CENTER")
    function m:Look(node, state, size, live)
        local band = ns.Band(node)
        halo(self.halo, state == "next" and size + 7 or size)
        self.halo:SetShown(live == true)
        local c = state == "passed" and PASSED or ns.BandColor(band)
        self:SetSize(size, size)
        ring(self.ring, size, c, state == "passed" and 0.6 or 1)
        ring(self.aim, size + 7, ns.Kit.AIM, 1)
        self.aim:SetShown(state == "next")
        local art = state ~= "passed" and ns.BAND_ART[band] or nil
        self.badge:SetShown(art ~= nil)
        self.mark:SetShown(art ~= nil)
        if art then
            local badge = max(9, size * 0.42)
            self.badge:SetSize(badge, badge)
            self.mark:SetSize(badge * 0.72, badge * 0.72)
            self.mark:SetTexture(art)
            self.mark:SetVertexColor(c[1], c[2], c[3], 1)
        end
    end
    return m
end

-- Which loop shows --------------------------------------------------------------------------------------

-- The loop a map shows: the one that is followed, the one picked in the window (ns.PickLoop), else the
-- zone's best one: { map, which, loop, off }, and whether it is followed. nil when there is none.
function ns.PickLoop(map, which, index, off)
    ns.picked = map and { map = map, which = which, loop = index, off = off or {} } or nil
    if ns.PinsChanged then ns.PinsChanged() end
end
function ns.BestLoop(map)
    local which = ns.Which(map)
    local z, best, most, mode = R.Zone(map), nil, 0, ns.Mode()
    for i, loop in ipairs(which and z[which] or {}) do
        local value = ns.LoopBrings(map, loop, mode)
        if value > most then best, most = i, value end
    end
    return best and { map = map, which = which, loop = best, off = {} } or nil
end
function ns.ShownLoop(map)
    if ns.Following() and ns.cdb.loop.map == map then return ns.cdb.loop, true end
    if ns.picked and ns.picked.map == map then return ns.picked, false end
    if ns.db.mapLoop then return ns.BestLoop(map), false end
end

-- The loop with its stops: the followed one as Loop.lua has it, any other kept until something changes.
local shown = {}
local function loopOf(map)
    local l, following = ns.ShownLoop(map)
    if not l then return nil end
    if following then return ns.Loop().route, ns.Loop().stops, true end
    local key = l.map .. l.which .. l.loop
    if shown.key ~= key or shown.off ~= l.off then
        local route = ns.LoopRoute(l)
        shown = { key = key, off = l.off, route = route, stops = route and ns.LoopStops(route, l) or {} }
    end
    return shown.route, shown.stops, false
end
ns.LoopOf = loopOf

ns.LinePool, ns.DotPool, ns.Dot = linePool, dotPool, dot

-- Is a stretch of the followed loop behind the player on this lap?
local function behind(run, middle)
    local walked = ns.LoopWalked()
    return walked > 0 and (run.along - middle) * ns.cdb.loop.dir % run.route.len < walked
end

-- What a stop's or a place's tooltip says -----------------------------------------------------------------

local function ago(at)
    local days = floor((time() - at) / 86400)
    if days < 1 then
        local h = floor((time() - at) / 3600)
        return h < 1 and L.AGO_NOW or L.AGO_H:format(h)
    end
    return L.AGO_D:format(days)
end
function ns.PlaceTip(p, stop, following)
    local n = ns.NODES[p.node]
    local s = ns.Skill(n[2])
    GameTooltip:SetText(ns.NodeName(p.node), S.GOLD[1], S.GOLD[2], S.GOLD[3])
    local m, t = S.MUTED, S.TEXT
    local function row(left, right) GameTooltip:AddDoubleLine(left, right, m[1], m[2], m[3], t[1], t[2], t[3]) end
    row(ns.KindName(n[2]), s and L.TIP_NEED:format(n[3], s.skill) or tostring(n[3]))
    if s then row(L.TIP_SKILL, ns.BandText(ns.Band(p.node))) end
    local price = ns.Price(p.node)
    if price then row(L.TIP_AUCTION, S.MoneyText(price, true)) end
    local whole = ns.NodeGold(p.node)
    if whole > 0 then row(L.TIP_NODE, S.MoneyText(whole, true)) end
    local need = ns.NodeNeed(p.node)
    if need then row("Craft Profit", L.TIP_STILL:format(need)) end
    if stop and ns.StopGrows(stop) or ns.Grows(p) then GameTooltip:AddLine(L.GROWS_NOW, S.GOOD[1], S.GOOD[2], S.GOOD[3]) end
    local at, count = ns.TakenAt(p)
    if at then row(L.TIP_LAST, (count or 0) > 0 and L.TIP_TOOK:format(ago(at), count) or ago(at)) end
    if stop and #stop.places > 1 then
        local by, order = {}, {}
        for _, q in ipairs(stop.places) do
            if not by[q.node] then by[q.node] = 0; order[#order + 1] = q.node end
            by[q.node] = by[q.node] + 1
        end
        table.sort(order, function(a, b) return by[a] > by[b] end)
        GameTooltip:AddLine(" ")
        for i = 1, min(5, #order) do row(ns.NodeName(order[i]), L.TIP_PLACES:format(by[order[i]])) end
    end
    if following then GameTooltip:AddLine(L.TIP_SKIP, S.FAINT[1], S.FAINT[2], S.FAINT[3]) end
    GameTooltip:Show()
end

-- The world map ----------------------------------------------------------------------------------------------

local STOP, NEXT, DOT, HOVER = 24, 32, 7, 8
-- A mark takes only the right click that skips it, and only on the loop followed: every other click is
-- the map's own (a waypoint, a zone, one step out).
local function passClicks(b, following)
    if not b.SetPassThroughButtons or b.passes == following or G.InCombat() then return end
    b.passes = following
    if following then b:SetPassThroughButtons("LeftButton", "MiddleButton")
    else b:SetPassThroughButtons("LeftButton", "MiddleButton", "RightButton") end
end
local wm = { shown = 0 }

-- The game stacks the map by frame levels its own manager gives out: the land the player explored lies over the
-- bare map, then the fog, the quest areas and the zone highlight, and only then the pins to click. Map addons that
-- uncover the land draw at the same level. Our marks go over all of the land and stay under those pins.
local LAND = { "MAP_EXPLORATION", "PLUNDERSTORM_CIRCLE", "EVENT_OVERLAY", "GARRISON_PLOT", "FOG_OF_WAR", "QUEST_BLOB",
    "SCENARIO_BLOB", "MAP_HIGHLIGHT" }
-- The pins of that land are placed once, before the levels above are given out, and the game lifts them with the map
-- when it raises the window: where they really are counts too.
local LAND_PINS = { "MapExplorationPinTemplate", "FogOfWarPinTemplate", "QuestBlobPinTemplate",
    "ScenarioBlobPinTemplate", "MapHighlightPinTemplate" }
local OVER_LAND, OVER_PINS = 2010, 3000 -- where the game has them today, for a client that does not say
-- The level of our marks, and the level over every pin for what the player presses.
function ns.MapLayers(map)
    local land, pins = OVER_LAND, OVER_PINS
    pcall(function()
        local levels, top = map:GetPinFrameLevelsManager(), 0
        for _, name in ipairs(LAND) do top = max(top, levels:GetValidFrameLevel("PIN_FRAME_LEVEL_" .. name)) end
        land, pins = top + 1, levels:GetValidFrameLevel("PIN_FRAME_LEVEL_TOPMOST", math.huge) + 10
    end)
    pcall(function()
        for _, template in ipairs(LAND_PINS) do
            for pin in map:EnumeratePinsByTemplate(template) do land = max(land, pin:GetFrameLevel() + 1) end
        end
    end)
    return land, max(pins, land + 10)
end
local function setLevels()
    local land, pins = ns.MapLayers(wm.map)
    wm.layer:SetFrameLevel(land)
    wm.level = land
    if wm.top then
        wm.top:SetFrameLevel(pins)
        wm.low:SetFrameLevel(pins)
    end
end

local function build(map)
    local canvas = map.ScrollContainer and map.ScrollContainer.Child
    if not canvas then return false end
    wm.map, wm.canvas = map, canvas
    -- as big as the canvas, but at the screen's scale: marks and lines keep their size at every zoom
    local layer = CreateFrame("Frame", nil, canvas)
    layer:SetPoint("TOPLEFT")
    wm.layer = layer
    wm.dark, wm.line, wm.dots = linePool(layer, 5, 1), linePool(layer, 2.5, 2), dotPool(layer)
    wm.halos = haloPool(layer)
    wm.stops = pooled(function()
        local b = ns.StopMark(layer, "Button")
        b:RegisterForClicks("RightButtonUp")
        b:SetScript("OnClick", function(self) if self.stop and self.lead then ns.SkipStop(self.stop) end end)
        b:SetScript("OnEnter", function(self)
            if not (GameTooltip and self.stop) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            ns.PlaceTip(self.stop.place, self.stop, self.lead)
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return b
    end)
    -- the map changes its zoom and zone without an event of ours: a light look while it shows
    local wait = 0
    layer:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = 0.1
        ns.PaintMap()
        ns.HoverMap()
    end)
    layer:SetScript("OnHide", function() ns.HoverMap(true) end)
    return true
end

-- Over the map: the bar of what shows, and the loop with the way to follow it.
local function over(parent, width, height)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(width, height)
    p:EnableMouse(true)
    return p
end
-- The bar has no words: each switch is an icon, and its tooltip says the rest. A mark of ours (glyph) is tinted.
local BAR, CELL, ICON = 34, 32, 26
local SHOW = {
    { key = "herb", kind = true, icon = "Interface\\Icons\\INV_Misc_Flower_02", text = "MAP_HERBS", tip = "TIP_MAP_KIND" },
    { key = "ore", kind = true, icon = "Interface\\Icons\\INV_Ore_Copper_01", text = "MAP_ORE", tip = "TIP_MAP_KIND" },
    { key = "mapLoop", icon = ART .. "Loop", glyph = true, text = "MAP_LOOP", tip = "TIP_MAPLOOP" },
    { key = "high", icon = ART .. "Lock", glyph = true, text = "MAP_HIGH", tip = "TIP_HIGH" },
}
local function isOn(o)
    if o.kind then return ns.MapKind(o.key) end
    return ns.db[o.key] ~= false
end
local function showTip(b)
    if not GameTooltip then return end
    local g, m, t = S.GOLD, S.MUTED, S.TEXT
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(ns.Text(b.show.text), g[1], g[2], g[3])
    GameTooltip:AddLine(ns.Text(b.show.tip), m[1], m[2], m[3], true)
    GameTooltip:AddLine(isOn(b.show) and L.MAP_ON or L.MAP_OFF, t[1], t[2], t[3], true)
    -- a loop the player follows or picked is on the map whatever the switch says
    local map = wm.map:GetMapID()
    if b.show.key == "mapLoop" and (ns.Following() and ns.cdb.loop.map == map or ns.picked and ns.picked.map == map) then
        GameTooltip:AddLine(L.MAP_LOOP_STAYS, m[1], m[2], m[3], true)
    end
    GameTooltip:Show()
end
local function showButton(parent, o)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CELL, BAR)
    b.show = o
    b.light = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.light:SetPoint("TOPLEFT", 1, -1)
    b.light:SetPoint("BOTTOMRIGHT", -1, 1)
    b.light:SetColorTexture(1, 0.925, 0.784, 0.10)
    b.light:Hide()
    b.icon = S.IconBox(b, ICON, o.icon)
    b.icon:SetPoint("CENTER")
    b.off = b.icon:CreateTexture(nil, "OVERLAY")
    b.off:SetTexture(ART .. "Off")
    b.off:SetAllPoints()
    b.off:SetVertexColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
    -- on: in full colour in a gold rim; off: grey with a slash over it
    function b:Look()
        local on = isOn(o)
        local c, tex = o.glyph and S.TEXT or PLAIN, self.icon.tex
        self.icon:SetRim(on)
        self.off:SetShown(not on)
        if tex.SetDesaturated then tex:SetDesaturated(not on) end
        tex:SetVertexColor(c[1], c[2], c[3], on and 1 or 0.45)
    end
    b:SetScript("OnClick", function(self)
        if o.kind then ns.ToggleMapKind(o.key) else ns.SetPref(o.key, not isOn(o)) end
        self:Look()
        if self:IsMouseOver() then showTip(self) end
    end)
    b:SetScript("OnEnter", function(self) self.light:Show(); showTip(self) end)
    b:SetScript("OnLeave", function(self)
        self.light:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end
local function buildPanels()
    local box = wm.map.ScrollContainer
    -- in the very corner of the map, so only the corner that lies on the map is round
    local top = over(box, 0, BAR)
    top:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 0)
    S.Box(top, S.HUD_GLASS, S.GLASS_EDGE, S.R_LG, "bottomleft")
    S.HeadArt(top)
    top.buttons = {}
    for i, o in ipairs(SHOW) do top.buttons[i] = showButton(top, o) end
    -- what grows here on the left of it, how it shows on the right
    top.line = top:CreateTexture(nil, "ARTWORK")
    top.line:SetColorTexture(1, 0.925, 0.784, 0.16)
    top.line:SetSize(1, BAR - 14)
    local low = over(box, 330, 48)
    S.HudPanel(low)
    low:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 8, 8)
    low.text = S.Text(low, 13, S.TEXT)
    low.text:SetPoint("LEFT", 12, 0)
    low.lead = S.Button(low, 90, 30)
    low.lead:SetPoint("RIGHT", -9, 0)
    low.turn = S.Button(low, 120, 30)
    low.turn:SetPoint("RIGHT", low.lead, "LEFT", -8, 0)
    low.lead:SetScript("OnClick", function()
        if not wm.id then return end
        -- the button ends only the loop this map shows, never the one of another zone
        local l, following = ns.ShownLoop(wm.id)
        if following then return ns.StopLoop() end
        if l then ns.StartLoop(l.map, l.which, l.loop, l.off) end
    end)
    low.turn:SetText(L.LOOP_TURN)
    low.turn:SetScript("OnClick", function() ns.TurnLoop() end)
    wm.top, wm.low = top, low
end

local function paintPanels(route, stops, following)
    local top, low = wm.top, wm.low
    top:Show()
    local x, kinds = 4, false
    top.line:Hide()
    for _, b in ipairs(top.buttons) do
        -- a kind the character does not gather has no marks to switch
        local there = not b.show.kind or ns.KindThere(b.show.key) or ns.Extra(b.show.key)
        b:SetShown(there)
        if there then
            if kinds and not b.show.kind then
                top.line:SetPoint("LEFT", x + 3, 0)
                top.line:Show()
                x = x + 7
            end
            kinds = b.show.kind == true
            b:SetPoint("LEFT", x, 0)
            b:Look()
            x = x + CELL
        end
    end
    top:SetWidth(x + 4)
    low:SetShown(route ~= nil)
    if not route then return end
    low.text:SetText(S.Emph(L.LOOP_LINE:format(#stops, ns.LapMinutes(route.length))))
    low.lead:SetText(following and L.LOOP_STOP or L.LOOP_LEAD)
    if not following then
        S.Primary(low.lead)
    elseif low.lead.kind ~= "normal" then
        low.lead.kind = "normal"
        low.lead.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
        low.lead.text:SetShadowColor(0, 0, 0, 1)
        low.lead:GetScript("OnLeave")(low.lead)
    end
    local w = low.text:GetStringWidth() or 0
    local lead = max(80, floor(low.lead.text and low.lead.text:GetStringWidth() or 50) + 28)
    low.lead:SetWidth(lead)
    local turn = following and max(80, floor(low.turn.text and low.turn.text:GetStringWidth() or 80) + 28) or 0
    low.turn:SetShown(following)
    if following then low.turn:SetWidth(turn) end
    low:SetWidth(floor(w) + 12 + 16 + lead + 9 + (following and turn + 8 or 0))
end

local function hideAll()
    wm.dots.rest(0); wm.halos.rest(0); wm.dark.rest(0); wm.line.rest(0); wm.stops.rest(0)
    wm.at = nil
    if wm.top then wm.top:Hide(); wm.low:Hide() end
end

-- Draws the map's marks when the map, its zoom or what we show has changed.
function ns.PaintMap()
    local map = wm.map
    if not (wm.layer and map and map:IsShown()) then return end
    local id = map.GetMapID and map:GetMapID()
    local scale = wm.canvas:GetScale() or 1
    if scale <= 0 then scale = 1 end
    local w, h = (wm.canvas:GetWidth() or 0) * scale, (wm.canvas:GetHeight() or 0) * scale
    local key = ("%s:%.3f:%d:%d:%d"):format(tostring(id), scale, w, h, wm.shown)
    if key == wm.key then return end
    wm.key, wm.id = key, id
    if ns.paused or not (ns.db.worldMap and id and R.Zone(id)) then return hideAll() end
    if not wm.top then buildPanels() end
    setLevels()
    wm.layer:SetScale(1 / scale)
    wm.layer:SetSize(w, h)
    local route, stops, following = loopOf(id)
    local run, now = following and ns.Loop() or nil, time()
    local at, onLoop = {}, {}
    -- the line: gold ahead, thin grey where the player walked on this lap
    local n = 0
    if route then
        local path = route.path
        local x0, y0 = R.ToMap(id, path[#path][1], path[#path][2])
        for i = 1, #path do
            local x, y = R.ToMap(id, path[i][1], path[i][2])
            local from = i == 1 and #path or i - 1
            local past = run and run.along and behind(run, (route.along[from] + route.along[from + 1]) / 2)
            n = n + 1
            for _, line in ipairs({ wm.dark(n), wm.line(n) }) do
                line:SetStartPoint("TOPLEFT", wm.layer, x0 * w, -y0 * h)
                line:SetEndPoint("TOPLEFT", wm.layer, x * w, -y * h)
            end
            wm.dark(n):SetColorTexture(0.08, 0.05, 0.02, past and 0.25 or 0.85)
            if past then wm.line(n):SetColorTexture(0.7, 0.68, 0.64, 0.45)
            else wm.line(n):SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1) end
            x0, y0 = x, y
        end
    end
    wm.dark.rest(n); wm.line.rest(n)
    -- the stops as icons where they have room (the next one first, then what counts most), else as dots
    local order = {}
    for i, s in ipairs(stops or {}) do order[i] = s end
    if run and run.next and run.next.extra then order[#order + 1] = run.next end
    local mode = ns.Mode()
    local function rank(s)
        if run and s == run.next then return math.huge end
        return ns.Worth(s.place.node, mode) - (run and run.seen[s] and 1000000 or 0)
    end
    table.sort(order, function(a, b)
        local x, y = rank(a), rank(b)
        if x ~= y then return x > y end
        if #a.places ~= #b.places then return #a.places > #b.places end
        return a.along < b.along
    end)
    local icons = {}
    n = 0
    for _, s in ipairs(order) do
        local p, room = s.place, true
        local x, y = p.x * w, p.y * h
        for _, o in ipairs(icons) do
            if (o[1] - x) ^ 2 + (o[2] - y) ^ 2 < (STOP + 4) ^ 2 then room = false; break end
        end
        for _, q in ipairs(s.places) do onLoop[q] = true end
        -- a kind switched off on the map has no icon, but for the stop the loop leads to now
        if room and (ns.MapKind(ns.NODES[p.node][2]) or run and s == run.next) then
            icons[#icons + 1] = { x, y }
            n = n + 1
            local b = wm.stops(n)
            local next, live = run ~= nil and s == run.next, ns.StopGrows(s)
            b.stop, b.lead = s, following
            passClicks(b, following)
            b:Size(next and NEXT or STOP)
            b:Look(p.node, next and "next" or run and run.seen[s] and not live and "passed" or nil, live)
            b:SetFrameLevel(wm.level + (next and 2 or 1))
            b:ClearAllPoints()
            b:SetPoint("CENTER", wm.layer, "TOPLEFT", x, -y)
            for _, q in ipairs(s.places) do onLoop[q] = q == p and "icon" or true end
        end
    end
    wm.stops.rest(n)
    n = 0
    local lit = 0
    -- the nodes left out of the loop that shows
    local off = (ns.ShownLoop(id) or {}).off or {}
    for _, p in ipairs(R.Places(id)) do
        if onLoop[p] ~= "icon" and not off[p.node] and ns.Shows(p.node) and ns.MapKind(ns.NODES[p.node][2]) then
            n = n + 1
            local d, x, y = wm.dots(n), p.x * w, p.y * h
            local live = ns.Grows(p)
            local taken = not live and ns.JustTaken(p, now)
            if live then
                lit = lit + 1
                local light = wm.halos(lit)
                halo(light, DOT + 4)
                light:ClearAllPoints()
                light:SetPoint("CENTER", wm.layer, "TOPLEFT", x, -y)
            end
            dot(d, DOT, taken and PASSED or ns.BandColor(ns.Band(p.node)), taken and 0.35 or onLoop[p] and 1 or 0.7)
            d:ClearAllPoints()
            d:SetPoint("CENTER", wm.layer, "TOPLEFT", x, -y)
            at[n] = { x, y, p }
        end
    end
    wm.dots.rest(n); wm.halos.rest(lit)
    wm.at = at
    paintPanels(route, stops, following)
end

-- The dot under the cursor names itself, unless the game or another addon shows a tooltip.
function ns.HoverMap(off)
    local tip = GameTooltip
    if not tip then return end
    local found
    if not off and wm.at and wm.layer:IsVisible() and GetCursorPosition and wm.map.ScrollContainer:IsMouseOver() then
        local s = wm.layer:GetEffectiveScale() or 1
        local cx, cy = GetCursorPosition()
        local left, top = wm.layer:GetLeft(), wm.layer:GetTop()
        if left and top and s > 0 then
            local x, y, best = cx / s - left, top - cy / s, HOVER * HOVER
            for _, a in ipairs(wm.at) do
                local d = (a[1] - x) ^ 2 + (a[2] - y) ^ 2
                if d < best then best, found = d, a[3] end
            end
        end
    end
    if found == wm.hover then return end
    local ours = tip:IsShown() and tip:GetOwner() == wm.layer
    if found and (ours or not tip:IsShown()) then
        wm.hover = found
        tip:SetOwner(wm.layer, "ANCHOR_CURSOR_RIGHT", 12, 0)
        ns.PlaceTip(found)
    elseif not found then
        wm.hover = nil
        if ours then tip:Hide() end
    end
end

function ns.HookWorldMap()
    local map = rawget(_G, "WorldMapFrame")
    if wm.hooked or not (map and map.HookScript) then return end
    wm.hooked = true
    map:HookScript("OnShow", function(self)
        if ns.paused or not ns.db or not (wm.layer or build(self)) then return end
        wm.key = nil
        ns.PaintMap()
    end)
end

-- The minimap ---------------------------------------------------------------------------------------------------

local LOOK_FAR, EDGE = 60, 0.94
local mm = { every = 0.05 }

-- Where a place shows on the minimap, from its middle: x, y in the minimap's own units, and whether it lies
-- inside. `half` is half its width, `view` the yards it shows from the middle to the edge.
function ns.OnMinimap(dx, dy, half, view, facing, square)
    if facing then
        local s, c = math.sin(facing), math.cos(facing)
        dx, dy = dx * c + dy * s, -dx * s + dy * c
    end
    local x, y, rim = dx * half / view, dy * half / view, half * EDGE
    if square then return x, y, math.abs(x) <= rim and math.abs(y) <= rim end
    return x, y, x * x + y * y <= rim * rim
end
-- The part of a line inside the round (or square) map: x1, y1, x2, y2, or nil.
function ns.ClipLine(x1, y1, x2, y2, rim, square)
    local dx, dy = x2 - x1, y2 - y1
    local t0, t1 = 0, 1
    if square then
        for _, e in ipairs({ { -dx, x1 + rim }, { dx, rim - x1 }, { -dy, y1 + rim }, { dy, rim - y1 } }) do
            if e[1] == 0 then if e[2] < 0 then return nil end
            else
                local t = e[2] / e[1]
                if e[1] < 0 then t0 = max(t0, t) else t1 = min(t1, t) end
            end
        end
    else
        local a, b, c = dx * dx + dy * dy, x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - rim * rim
        local d = b * b - a * c
        if a == 0 or d <= 0 then return nil end
        d = sqrt(d)
        t0, t1 = max(0, (-b - d) / a), min(1, (-b + d) / a)
    end
    if t0 >= t1 then return nil end
    return x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1
end

local function mapSquare()
    if ns.FarmOpen and ns.FarmOpen() then return ns.db.farmShape == "square" end
    local shape = GetMinimapShape and GetMinimapShape()
    return shape == "SQUARE"
end

-- Places closer than this on the minimap share one ring, in the colour of the best of them: many places near each
-- other, or several herbs that take turns on one spot, would else lie over each other until nothing shows through.
-- A stop takes them in too, but not one the player rode past while a place beside it is still open.
local JOIN = 9
local GIVES = { always = 6, often = 5, rare = 4, high = 3, never = 2, none = 1 }
local function joined(out, p, band, taken, near, live)
    for _, o in ipairs(out) do
        if (o.p.east - p.east) ^ 2 + (o.p.north - p.north) ^ 2 < near * near and (o.state ~= "passed" or taken) then
            if not o.stop and (o.taken and not taken or o.taken == taken and GIVES[band] > GIVES[o.band]) then
                o.band, o.taken = band, taken
            end
            o.live = o.live or live
            return true
        end
    end
end

-- The places and the stretches of the loop near the player, read again after a walk or a change.
local function gather(map, east, north, view, half)
    local reach, out, onLoop = view + LOOK_FAR, {}, {}
    local route, stops, following = loopOf(map)
    local run, now = following and ns.Loop() or nil, time()
    local near = half > 0 and JOIN * view / half or 0 -- in yards
    if not following then route = nil end -- a loop nobody follows only shows on the world map
    for _, s in ipairs(following and stops or {}) do
        local p = s.place
        if (p.east - east) ^ 2 + (p.north - north) ^ 2 < reach * reach then
            onLoop[p] = true
            local live = ns.StopGrows(s)
            local state = s == run.next and "next" or run.seen[s] and not live and "passed" or nil
            out[#out + 1] = { p = p, stop = s, state = state, live = live }
        end
    end
    local extra = run and run.next and run.next.extra and run.next.place
    if extra and extra.map == map then
        onLoop[extra] = true
        out[#out + 1] = { p = extra, stop = run.next, state = "next", live = true }
    end
    for _, p in ipairs(R.Places(map)) do
        if not onLoop[p] and (p.east - east) ^ 2 + (p.north - north) ^ 2 < reach * reach and ns.Shows(p.node)
            and not ns.LeftOut(p.node, map) then
            local band, live = ns.Band(p.node), ns.Grows(p)
            local taken = not live and ns.JustTaken(p, now) and true or false
            if not joined(out, p, band, taken, near, live) then
                out[#out + 1] = { p = p, band = band, taken = taken, live = live }
            end
        end
    end
    local lines = {}
    if route then
        local path = route.path
        for i = 1, #path do
            local a, b = path[i], path[i % #path + 1]
            if min(a[1], b[1]) < east + reach and max(a[1], b[1]) > east - reach
                and min(a[2], b[2]) < north + reach and max(a[2], b[2]) > north - reach then
                lines[#lines + 1] = { a, b, run.along and behind(run, (route.along[i] + route.along[i + 1]) / 2) }
            end
        end
    end
    mm.places, mm.lines, mm.map, mm.east, mm.north, mm.view, mm.half = out, lines, map, east, north, view, half
    mm.old = nil
end

-- What is left of a line outside the rings (spots: { x, y }, r their radius): a list of { x1, y1, x2, y2 }.
function ns.CutLine(x1, y1, x2, y2, spots, r)
    local dx, dy = x2 - x1, y2 - y1
    local long = dx * dx + dy * dy
    if long == 0 then return {} end
    local gaps = {}
    for _, s in ipairs(spots) do
        local t = ((s[1] - x1) * dx + (s[2] - y1) * dy) / long
        local off = (x1 + t * dx - s[1]) ^ 2 + (y1 + t * dy - s[2]) ^ 2
        if off < r * r then
            local side = ((r * r - off) / long) ^ 0.5
            if t + side > 0 and t - side < 1 then gaps[#gaps + 1] = { t - side, t + side } end
        end
    end
    table.sort(gaps, function(a, b) return a[1] < b[1] end)
    local out, at = {}, 0
    gaps[#gaps + 1] = { 1, 1 }
    for _, g in ipairs(gaps) do
        if g[1] > at then out[#out + 1] = { x1 + at * dx, y1 + at * dy, x1 + g[1] * dx, y1 + g[1] * dy } end
        at = max(at, g[2])
    end
    return out
end

local function hideMini()
    if not mm.layer or mm.hidden then return end
    mm.hidden = true
    mm.stops.rest(0); mm.dots.rest(0); mm.halos.rest(0); mm.dark.rest(0); mm.line.rest(0)
end

function ns.PaintMinimap()
    local layer = mm.layer
    if not layer then return end
    if ns.paused or not ns.db.pins then return hideMini() end
    if ns.LiveMap.IsAway() then return end -- a reading moves the map for a moment
    local map, east, north = ns.Here()
    local view = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    if not (map and east and G.Readable(view) and type(view) == "number" and view > 0) then return hideMini() end
    local half, square = (Minimap:GetWidth() or 0) / 2, mapSquare()
    if mm.old ~= nil or mm.map ~= map or mm.view ~= view or mm.half ~= half or mm.hidden
        or (mm.east - east) ^ 2 + (mm.north - north) ^ 2 > (LOOK_FAR / 2) ^ 2 then
        gather(map, east, north, view, half)
        mm.seen = nil
    end
    local facing
    if GetCVar and GetCVar("rotateMinimap") == "1" then
        facing = GetPlayerFacing and GetPlayerFacing()
        if not (G.Readable(facing) and type(facing) == "number") then facing = nil end
    end
    -- a player who stands still costs nothing
    local seen = ("%.1f:%.1f:%.3f:%.1f:%s"):format(east, north, facing or 9, half, tostring(square))
    if seen == mm.seen then return end
    mm.seen, mm.hidden = seen, nil
    local farm = ns.FarmOpen and ns.FarmOpen()
    local size, small = farm and 30 or 20, farm and 22 or 15
    local stops, dots, lits, lines, spots = 0, 0, 0, 0, {}
    for _, o in ipairs(mm.places) do
        local x, y, inside = ns.OnMinimap(o.p.east - east, o.p.north - north, half, view, facing, square)
        if inside and o.stop then
            stops = stops + 1
            spots[stops] = { x, y }
            local m = mm.stops(stops)
            m:Look(o.p.node, o.state, size, o.live)
            m:ClearAllPoints()
            m:SetPoint("CENTER", Minimap, "CENTER", x, y)
        elseif inside then
            dots = dots + 1
            local d = mm.dots(dots)
            ring(d, small, o.taken and PASSED or ns.BandColor(o.band), o.taken and 0.3 or 0.8)
            if o.live then
                lits = lits + 1
                local light = mm.halos(lits)
                halo(light, small)
                light:ClearAllPoints()
                light:SetPoint("CENTER", Minimap, "CENTER", x, y)
            end
            d:ClearAllPoints()
            d:SetPoint("CENTER", Minimap, "CENTER", x, y)
        end
    end
    for _, l in ipairs(mm.lines) do
        local x1, y1 = ns.OnMinimap(l[1][1] - east, l[1][2] - north, half, view, facing)
        local x2, y2 = ns.OnMinimap(l[2][1] - east, l[2][2] - north, half, view, facing)
        x1, y1, x2, y2 = ns.ClipLine(x1, y1, x2, y2, half * EDGE, square)
        for _, c in ipairs(x1 and ns.CutLine(x1, y1, x2, y2, spots, size * 0.45) or {}) do
            lines = lines + 1
            for _, t in ipairs({ mm.dark(lines), mm.line(lines) }) do
                t:SetStartPoint("CENTER", Minimap, c[1], c[2])
                t:SetEndPoint("CENTER", Minimap, c[3], c[4])
            end
            mm.dark(lines):SetColorTexture(0.08, 0.05, 0.02, l[3] and 0.2 or 0.8)
            if l[3] then mm.line(lines):SetColorTexture(0.7, 0.68, 0.64, 0.4)
            else mm.line(lines):SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1) end
        end
    end
    mm.stops.rest(stops); mm.dots.rest(dots); mm.halos.rest(lits); mm.dark.rest(lines); mm.line.rest(lines)
end

function ns.StartPins()
    if mm.layer or ns.paused or not (ns.db and ns.db.pins and rawget(_G, "Minimap")) then return end
    local layer = CreateFrame("Frame", nil, Minimap)
    layer:SetAllPoints(Minimap)
    layer:SetFrameLevel((tonumber(Minimap:GetFrameLevel()) or 0) + 3)
    -- a see-through farm map keeps its marks bright
    if layer.SetIgnoreParentAlpha then layer:SetIgnoreParentAlpha(true) end
    mm.layer = layer
    mm.dark, mm.line, mm.dots = linePool(layer, 3.5, 1), linePool(layer, 1.75, 2), ringPool(layer)
    mm.halos = haloPool(layer)
    mm.stops = pooled(function() return stopRing(layer) end)
    local wait = 0
    layer:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = mm.every
        ns.PaintMinimap()
    end)
end

-- What shows has changed: the marks are drawn again on the next look, nothing while no map shows.
function ns.PinsChanged()
    wm.shown, shown, mm.old = wm.shown + 1, {}, true
    if ns.db and ns.db.pins and ns.entered then ns.StartPins() end
end

-- For the tests: the parts that show now.
function ns.WorldMarks() return wm end
function ns.MapMarks()
    local function count(pool) local n = 0; for _, t in ipairs(pool and pool.list or {}) do if t:IsShown() then n = n + 1 end end return n end
    return { stops = count(wm.stops), dots = count(wm.dots), halos = count(wm.halos), lines = count(wm.line), top = wm.top, low = wm.low, stop = wm.stops and wm.stops.list },
        { stops = count(mm.stops), dots = count(mm.dots), halos = count(mm.halos), lines = count(mm.line), stop = mm.stops and mm.stops.list, dot = mm.dots and mm.dots.list,
          line = mm.line and mm.line.list }
end

-- Tooltips of the game world ---------------------------------------------------------------------------------------

-- A herb or a vein: what it asks for and gives, from which skill it gives less, and its price.
function ns.NodeTip(guid, name)
    if ns.paused or not ns.db then return nil end
    local node = ns.NodeOfGuid(guid) or ns.NodeByName(name)
    if not node then return nil end
    local n = ns.NODES[node]
    local s = ns.Skill(n[2])
    local out, band = {}, ns.Band(node)
    out[1] = { group = "craft", icon = ns.KINDS[n[2]].icon, left = ns.KindName(n[2]) .. " " .. n[3],
               right = s and L.TIP_YOU:format(s.skill) or nil, color = S.MUTED, rcolor = S.TEXT }
    if s then
        local _, yellow, green, grey = ns.Steps(n[3])
        local til = band == "always" and yellow or band == "often" and green or band == "rare" and grey or nil
        out[2] = { group = "craft", sub = true, left = L.TIP_SKILL, right = ns.BandText(band)
                   .. (til and "  " .. L.TIP_UNTIL:format(til) or ""), color = S.MUTED, rcolor = S.TEXT }
    end
    local price = ns.Price(node)
    if price then
        out[#out + 1] = { group = "price", icon = "Interface\\Minimap\\Tracking\\Auctioneer", left = L.TIP_AUCTION,
                          right = S.MoneyText(price, true), color = S.MUTED, rcolor = S.TEXT }
    end
    local whole = ns.NodeGold(node)
    if whole > 0 then
        out[#out + 1] = { group = "price", icon = not price and "Interface\\Icons\\INV_Misc_Coin_02" or nil, sub = price ~= nil,
                          left = L.TIP_NODE, right = S.MoneyText(whole, true), color = S.MUTED, rcolor = S.TEXT }
    end
    local need = ns.NodeNeed(node)
    if need then
        out[#out + 1] = { group = "craft", sub = true, left = "Craft Profit", right = L.TIP_STILL:format(need),
                          color = S.MUTED, rcolor = S.GOOD }
    end
    return out
end
S.TipProvider("object", "Gathering", function(guid, name) return ns.NodeTip(guid, name) end)
S.TipProvider("unit", "Gathering", function(_, _, unit) return ns.UnitTip(unit) end)
