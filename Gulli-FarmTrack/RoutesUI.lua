-- The Routes part of the Places tab: the ways walked while farming in an open zone, drawn on the
-- zone's own map with what fell on them. How the map is put together from the game's pieces (the
-- layer's tiles, then the explored land) is taken from an addon under the MIT licence; its name,
-- copyright and licence text are at the top of Ledger.lua.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local K = ns.Kit

local MAP_ICON = "Interface\\Icons\\INV_Misc_Map_01"
local ZOOM, EDGE, DOTS = 3, 0.12, 200
local CREAM, DARK = { 0.98, 0.93, 0.80 }, { 0.10, 0.06, 0.03 }
local MENU_MAX = 16
local ways = {}
local ui

function ns.WayState() return ways end

-- What the page shows: the zones, the zone and its ways, the chosen way.
function ns.WayView()
    local mine = ns.PlaceState().mine
    local zones = ns.WayZones(mine)
    local zone
    for _, z in ipairs(zones) do if z.zone == ways.zone then zone = z end end
    zone = zone or zones[1]
    local list = zone and ns.Ways(zone.zone, mine) or {}
    local way
    for _, w in ipairs(list) do if w.ref == ways.ref then way = w end end
    return { zones = zones, zone = zone, list = list, way = way or list[1] }
end

function ns.RemoveWayRow(w)
    K.Undo(ns.RemoveWay(w.ref), L.WY_REMOVED, ns.RestoreWay)
end

-- Where the sheet of the map (lw by lh) lies in a card w by h so the box (parts of 1) fills it:
-- its scale and its left top corner. Never past ZOOM times the whole map, never past its edges.
function ns.MapFit(w, h, lw, lh, x1, y1, x2, y2)
    local whole = math.min(w / lw, h / lh)
    local bw, bh = math.max(0.02, x2 - x1) * (1 + 2 * EDGE), math.max(0.02, y2 - y1) * (1 + 2 * EDGE)
    local s = math.max(whole, math.min(whole * ZOOM, w / (bw * lw), h / (bh * lh)))
    local function at(room, size, mid)
        if size <= room then return (room - size) / 2 end
        return math.max(room - size, math.min(0, room / 2 - mid * size))
    end
    return s, at(w, lw * s, (x1 + x2) / 2), at(h, lh * s, (y1 + y2) / 2)
end

local function pool(make)
    local list, used = {}, 0
    return { next = function()
                 used = used + 1
                 if not list[used] then list[used] = make() end
                 list[used]:Show()
                 return list[used]
             end,
             free = function() for i = 1, used do list[i]:Hide() end used = 0 end }
end

local function piece(tex, file, x, y, w, h, u, v)
    tex:SetTexture(file, nil, nil, "TRILINEAR")
    tex:SetTexCoord(0, u or 1, 0, v or 1)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", x, -y)
    tex:SetSize(w, h)
end

local function pow2(n)
    local p = 16
    while p < n do p = p * 2 end
    return p
end

-- The pieces of the zone's map on the sheet; false when the game gives none.
local function drawMap(sheet, map, s, layer)
    ui.tilePool.free()
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    if type(files) ~= "table" or #files == 0 then return false end
    local tw, th = layer.tileWidth, layer.tileHeight
    local cols = math.ceil(layer.layerWidth / tw)
    for i, file in ipairs(files) do
        local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
        local t = ui.tilePool.next()
        t:SetDrawLayer("BACKGROUND", 0)
        piece(t, file, c * tw * s, r * th * s, tw * s, th * s)
    end
    local seen = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
        and C_MapExplorationInfo.GetExploredMapTextures(map)
    for _, o in ipairs(type(seen) == "table" and seen or {}) do
        if not o.isShownByMouseOver and type(o.fileDataIDs) == "table" then
            local wide, tall = math.ceil(o.textureWidth / tw), math.ceil(o.textureHeight / th)
            for r = 1, tall do
                for c = 1, wide do
                    local w = c < wide and tw or o.textureWidth - (wide - 1) * tw
                    local h = r < tall and th or o.textureHeight - (tall - 1) * th
                    local t = ui.tilePool.next()
                    t:SetDrawLayer("BACKGROUND", o.isDrawOnTopLayer and 2 or 1)
                    piece(t, o.fileDataIDs[(r - 1) * wide + c], (o.offsetX + (c - 1) * tw) * s, (o.offsetY + (r - 1) * th) * s,
                        w * s, h * s, w / (c < wide and tw or pow2(w)), h / (r < tall and th or pow2(h)))
                end
            end
        end
    end
    return true
end

local function clearWay()
    for _, p in ipairs({ ui.tilePool, ui.linePool, ui.dotPool, ui.findPool }) do p.free() end
    ui.start:Hide()
    ui.startText:SetText("")
end

local function drawWay(way)
    clearWay()
    local w, h = tonumber((ui.canvas:GetWidth())) or 0, tonumber((ui.canvas:GetHeight())) or 0
    if w < 10 then w = ui.canvasW end
    if h < 10 then h = ui.canvasH end
    local lines, start = ns.WayLines(way.ref)
    local drops, best = ns.WayDrops(way.ref)
    local x1, y1, x2, y2 = 1, 1, 0, 0
    local function grow(x, y) x1, y1, x2, y2 = math.min(x1, x), math.min(y1, y), math.max(x2, x), math.max(y2, y) end
    for _, l in ipairs(lines) do grow(l[1], l[2]); grow(l[3], l[4]) end
    for _, d in ipairs(drops) do grow(d.x, d.y) end
    if x2 < x1 then x1, y1, x2, y2 = 0, 0, 1, 1 end
    local ok, layers = pcall(function() return C_Map.GetMapArtLayers(way.map) end)
    local layer = ok and type(layers) == "table" and layers[1]
    if not (type(layer) == "table" and (tonumber(layer.layerWidth) or 0) > 0 and (tonumber(layer.tileWidth) or 0) > 0) then
        layer = nil
    end
    local lw, lh = layer and layer.layerWidth or 1002, layer and layer.layerHeight or 668
    local s, left, top = ns.MapFit(w, h, lw, lh, x1, y1, x2, y2)
    ui.sheet:ClearAllPoints()
    ui.sheet:SetPoint("TOPLEFT", left, -top)
    ui.sheet:SetSize(lw * s, lh * s)
    local fine, drawn = pcall(function() return layer ~= nil and drawMap(ui.sheet, way.map, s, layer) end)
    ui.noMap:SetShown(not (fine and drawn))
    local function spot(x, y) return left + x * lw * s, -(top + y * lh * s) end
    for pass = 1, 2 do
        local c, thick = pass == 1 and DARK or CREAM, pass == 1 and 5 or 2.5
        for _, l in ipairs(lines) do
            local t = ui.linePool.next()
            if t.SetStartPoint then
                t:SetDrawLayer("ARTWORK", pass)
                t:SetColorTexture(c[1], c[2], c[3], pass == 1 and 0.75 or 1)
                t:SetThickness(thick)
                t:SetStartPoint("TOPLEFT", ui.top, spot(l[1], l[2]))
                t:SetEndPoint("TOPLEFT", ui.top, spot(l[3], l[4]))
            end
        end
    end
    local n = 0
    for _, d in ipairs(drops) do
        if not d.best and n < DOTS then
            n = n + 1
            local x, y = spot(d.x, d.y)
            for pass = 1, 2 do
                local t = ui.dotPool.next()
                local c = pass == 1 and DARK or S.GOOD
                t:SetDrawLayer("OVERLAY", pass)
                t:SetVertexColor(c[1], c[2], c[3], 1)
                t:SetSize(pass == 1 and 10 or 7, pass == 1 and 10 or 7)
                t:ClearAllPoints()
                t:SetPoint("CENTER", ui.top, "TOPLEFT", x, y)
            end
        end
    end
    for _, d in ipairs(best) do
        local x, y = spot(d.x, d.y)
        local f = ui.findPool.next()
        f.id = d.id
        f.icon:SetIcon(ns.ItemIcon(d.id))
        f:ClearAllPoints()
        f:SetPoint("CENTER", ui.top, "TOPLEFT", math.max(14, math.min(w - 14, x + 12)), math.min(-14, math.max(14 - h, y + 12)))
    end
    if start then
        local x, y = spot(start[1], start[2])
        ui.start:ClearAllPoints()
        ui.start:SetPoint("CENTER", ui.top, "TOPLEFT", x, y)
        ui.start:Show()
        ui.startText:SetText(L.WY_START)
        ui.startText:ClearAllPoints()
        ui.startText:SetPoint(x > w - 80 and "RIGHT" or "LEFT", ui.start, x > w - 80 and "LEFT" or "RIGHT", x > w - 80 and -4 or 4, 0)
    end
    return best
end

local function build(p, width, top, mine)
    local page = CreateFrame("Frame", nil, p)
    page:SetAllPoints()
    ui = {}
    ui.tiles = S.StatRow(page, { L.WY_GOT, L.COL_GPH, L.WY_TIME }, 58,
        { ns.GOLD_ICON, "Interface\\Icons\\INV_Misc_Coin_02", "Interface\\Icons\\INV_Misc_PocketWatch_01" })
    ui.tiles:SetPoint("TOPLEFT")
    ui.tiles:SetPoint("TOPRIGHT")
    ui.tiles:Layout(width)
    ui.drop = K.Drop(page, 210, function()
        local items = {}
        local v = ns.WayView()
        for i, z in ipairs(v.zones) do
            if i > MENU_MAX then break end
            items[i] = { text = z.name, on = v.zone == z, icon = MAP_ICON,
                         pick = function() ways.zone, ways.ref = z.zone, nil; ns.Refresh() end }
        end
        return items
    end)
    ui.drop:SetPoint("RIGHT", mine, "LEFT", -12, 0)
    local left, side, lw = K.Split(page, width, top + K.ROW, 0.65, nil, L.SEC_WAYS)
    ui.canvas = CreateFrame("Frame", nil, left)
    ui.canvas:SetPoint("TOPLEFT", 3, -3)
    ui.canvas:SetPoint("BOTTOMRIGHT", -3, 3)
    if ui.canvas.SetClipsChildren then ui.canvas:SetClipsChildren(true) end
    ui.canvasW, ui.canvasH = lw - 6, S.DOCK_H - 200
    ui.sheet = CreateFrame("Frame", nil, ui.canvas)
    if ui.sheet.SetClipsChildren then ui.sheet:SetClipsChildren(true) end
    ui.top = CreateFrame("Frame", nil, ui.canvas)
    ui.top:SetAllPoints()
    ui.top:SetFrameLevel(ui.sheet:GetFrameLevel() + 2)
    ui.tilePool = pool(function()
        local t = ui.sheet:CreateTexture(nil, "BACKGROUND")
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        return t
    end)
    ui.linePool = pool(function()
        return ui.top.CreateLine and ui.top:CreateLine(nil, "ARTWORK") or ui.top:CreateTexture(nil, "ARTWORK")
    end)
    ui.dotPool = pool(function()
        local t = ui.top:CreateTexture(nil, "OVERLAY")
        t:SetTexture(K.ROUND)
        return t
    end)
    ui.findPool = pool(function()
        local f = CreateFrame("Frame", nil, ui.top)
        f:SetSize(26, 26)
        f:SetFrameLevel(ui.top:GetFrameLevel() + 2)
        f.back = f:CreateTexture(nil, "BACKGROUND")
        f.back:SetTexture(K.ROUND)
        f.back:SetAllPoints()
        f.back:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        f.icon = S.IconBox(f, 22)
        f.icon:SetPoint("CENTER")
        K.ItemTip(f, function() return f.id end)
        return f
    end)
    ui.start = CreateFrame("Frame", nil, ui.top)
    ui.start:SetSize(14, 14)
    for i, c in ipairs({ DARK, S.FILL, CREAM }) do
        local t = ui.start:CreateTexture(nil, "OVERLAY", nil, i)
        t:SetTexture(K.ROUND)
        t:SetSize(17 - 4 * i, 17 - 4 * i)
        t:SetPoint("CENTER")
        t:SetVertexColor(c[1], c[2], c[3], 1)
    end
    ui.startText = S.Text(ui.top, 12, S.TEXT, "OUTLINE", "bold")
    -- the legend lies on a dark strip over the map's foot
    local foot = CreateFrame("Frame", nil, left)
    foot:SetHeight(22)
    foot:SetPoint("BOTTOMLEFT", 3, 3)
    foot:SetPoint("BOTTOMRIGHT", -3, 3)
    foot:SetFrameLevel(ui.top:GetFrameLevel() + 6)
    K.Plain(foot, "BACKGROUND", DARK, 0.75):SetAllPoints()
    local legend = S.Text(foot, 12)
    legend:SetPoint("LEFT", 8, 0)
    legend:SetText(K.Legend({ { CREAM, L.LEG_WAY }, { S.GOOD, L.LEG_LOOT }, { S.GOLD, L.LEG_FIND } }))
    ui.foot = foot
    ui.noMap = S.Text(foot, 12, S.MUTED)
    ui.noMap:SetPoint("RIGHT", -8, 0)
    ui.noMap:SetText(L.WY_NOMAP)
    ui.empty = S.Empty(left)
    ui.empty:Set(L.WY_EMPTY, L.WY_EMPTY_SUB)
    ui.list = S.VList(side.body, 40, function(r)
        r.pick = K.Plain(r, "BACKGROUND", S.FILL, 0.34)
        r.pick:SetAllPoints()
        r.hit = CreateFrame("Button", nil, r)
        r.hit:SetAllPoints()
        r.hit:SetScript("OnClick", function() if r.item then ways.ref = r.item.ref; ns.Refresh() end end)
        r.remove = S.Close(r, function() if r.item then ns.RemoveWayRow(r.item) end end)
        r.remove:ClearAllPoints()
        r.remove:SetPoint("RIGHT", 2, 0)
        K.TipOn(r.remove, L.TIP_REMOVE)
        r.when, r.sum, r.time, r.gph = S.Text(r, 13), S.Text(r, 13), S.Text(r, 12, S.TIME), S.Text(r, 12, S.MUTED)
        r.when:SetPoint("TOPLEFT", 6, -5)
        r.time:SetPoint("BOTTOMLEFT", 6, 5)
        r.sum:SetPoint("TOPRIGHT", -26, -5)
        r.gph:SetPoint("BOTTOMRIGHT", -26, 5)
    end, function(r, w)
        r.item = w
        r.pick:SetShown(ui.way == w.ref)
        r.when:SetText(K.Day(w.at) .. (date and date(", %H:%M", w.at) or ""))
        r.sum:SetText(S.MoneyText(w.copper, true))
        r.time:SetText(ns.Clock(w.sec))
        r.gph:SetText(L.PER_HOUR:format(S.MoneyText(w.hour, true)))
    end)
    ui.list:SetPoint("TOPLEFT")
    ui.list:SetPoint("BOTTOMRIGHT", 0, 4 * 21 + 8)
    local low = CreateFrame("Frame", nil, side.body)
    low:SetHeight(4 * 21)
    low:SetPoint("BOTTOMLEFT")
    low:SetPoint("BOTTOMRIGHT")
    ui.best = K.Lines(low, 4, 0)
    return page
end

local function paint()
    local v = ns.WayView()
    local way = v.way
    ui.way = way and way.ref
    ui.drop:SetValue(v.zone and v.zone.name or L.WY_NOZONE)
    ui.drop:SetEnabled(#v.zones > 0)
    local t = ui.tiles.tiles
    t[1]:Set(way and S.MoneyText(way.copper, true) or "-", way and S.TEXT or S.MUTED)
    t[2]:Set(way and S.MoneyText(way.hour, true) or "-", way and S.TEXT or S.MUTED)
    t[3]:Set(way and ns.Clock(way.sec) or "-", way and S.TIME or S.MUTED)
    ui.list:SetData(v.list)
    ui.empty:SetShown(way == nil)
    ui.foot:SetShown(way ~= nil)
    if not way then
        ui.drawn = nil
        clearWay()
        ui.best:Set({})
        return
    end
    -- a loot elsewhere redraws the window often, the map only when another way shows
    local key = tostring(way.ref.at) .. way.ref.pts .. #(way.ref.drops or {})
    if ui.drawn ~= key then ui.drawn = key; drawWay(way) end
    local _, best = ns.WayDrops(way.ref)
    local lines = { { head = L.WY_BEST } }
    for i, d in ipairs(best) do
        lines[i + 1] = { K.ItemText(d.id), S.MoneyText(d.worth, true), id = d.id, icon = ns.ItemIcon(d.id) }
    end
    if #best == 0 then lines[2] = { note = L.WY_NOBEST } end
    ui.best:Set(lines)
end

ns.PlaceParts[3] = { build = build, paint = paint }
