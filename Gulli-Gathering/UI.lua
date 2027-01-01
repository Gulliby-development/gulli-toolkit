-- The window: where to gather (zones, their loops and what grows there), a guide book of the nodes,
-- and the settings. It shows what Core.lua and Loop.lua know. Each page is built when it first shows.
--
-- The zone preview lays the client's own map tiles like Blizzard's world map does, the explored parts
-- of a zone over its bare sheet.
local ADDON, ns = ...
local L, S, G, R = ns.L, ns.Skin, ns.Game, ns.Routes
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local TOP = 34 + S.GAP                -- where a page starts, under the page tabs
local W = S.WIDE_W - 2 * S.PAD
local LEFT, HALF = 372, (W - S.GAP) / 2
local TILE = 256
local COIN = "Interface\\Icons\\INV_Misc_Coin_02"
local MODE_ICON = { skill = "Interface\\Icons\\INV_Misc_Book_11", gold = COIN, craft = "Interface\\Icons\\Trade_BlackSmithing" }
local PAGES = { "go", "book", "settings" }

local frame, tabs
local pages, page = {}, 1
local parts = {}                      -- for the tests and the previews
function ns.Parts() return parts end

local function clickable(b)
    b:SetScript("OnEnter", function(self)
        if not self.lit then S.Fill(self, S.RAISED) end
        if self.tip then self:tip() end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.lit then S.Fill(self, S.CLEAR) end
        GameTooltip:Hide()
    end)
end
-- The chosen row: filled, with an edge.
local function light(b, on)
    b.lit = on
    S.Fill(b, on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
    S.SetBorder(b, on and { S.FILL_EDGE[1], S.FILL_EDGE[2], S.FILL_EDGE[3], 0.6 } or S.CLEAR)
end
-- A whole-row button inside a row of S.VList.
local function rowButton(r, bottom)
    local b = CreateFrame("Button", nil, r)
    b:SetPoint("TOPLEFT", 0, -1)
    b:SetPoint("BOTTOMRIGHT", 0, bottom or 2)
    S.Box(b, S.CLEAR, S.CLEAR, S.R_MD)
    clickable(b)
    return b
end
-- The mark of what a node gives: a shape and a word, never its colour alone.
local function showBand(tex, text, band, need)
    local art = ns.BAND_ART[band]
    tex:SetShown(art ~= nil)
    if art then
        local c = ns.BandColor(band)
        tex:SetTexture(art)
        tex:SetVertexColor(c[1], c[2], c[3], 1)
    end
    if band == "high" then
        text:SetText(S.Emph(L.FROM_SKILL:format(need), S.BAD))
    else
        text:SetText(band ~= "none" and ns.BandText(band) or need and tostring(need) or "")
    end
end

-- Where to go -------------------------------------------------------------------------------------------

-- What the page shows: the zone and loop chosen, and the nodes unticked in it.
local pick
function ns.Picked() return pick end

local function sameLoop(a, b) return a and b and a.map == b.map and a.which == b.which and a.loop == b.loop end
local function followed() return ns.Following() and sameLoop(pick, ns.cdb.loop) end

local function choose(map, which, loop)
    if ns.Following() and sameLoop(ns.cdb.loop, { map = map, which = which, loop = loop }) then
        pick = { map = map, which = which, loop = loop, off = ns.cdb.loop.off }
    else
        pick = { map = map, which = which, loop = loop, off = {} }
    end
end
-- The player picked a zone or a loop: the world map shows it too.
function ns.ChooseLoop(map, which, loop)
    choose(map, which, loop)
    ns.PickLoop(map, which, loop, pick.off)
    ns.Refresh()
end
-- Opens the page on a zone, on the loop with the most places of a node.
function ns.ShowZone(map, node)
    local which = ns.Which(map)
    local z, best, most = R.Zone(map), 1, -1
    for i, loop in ipairs(which and z[which] or {}) do
        local n = node and loop[4][node] or loop[3]
        if n and n > most then best, most = i, n end
    end
    if most < 0 then return end
    ns.ChooseLoop(map, which, best)
    if tabs then tabs:Select(1) end
end
-- A tick at a material: its places join the loop or are left out.
function ns.TickNode(node)
    if not pick then return end
    if followed() then
        ns.LoopNode(node, pick.off[node] == true)
        pick.off = ns.cdb.loop.off
        ns.Refresh()
        return
    end
    local off = {}
    for k, v in pairs(pick.off) do off[k] = v end
    off[node] = not off[node] or nil
    pick.off = off
    ns.PickLoop(pick.map, pick.which, pick.loop, off)
    ns.Refresh()
end
function ns.Lead()
    if not pick then return end
    if followed() then ns.StopLoop() else ns.StartLoop(pick.map, pick.which, pick.loop, pick.off) end
    ns.Refresh()
end

-- The map of a zone, cut to its loop.
local function buildPreview(parent, width, height)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(width, height)
    S.Box(p, S.INPUT, S.EDGE, S.R_MD)
    local view = CreateFrame("Frame", nil, p)
    view:SetPoint("TOPLEFT", 1, -1)
    view:SetPoint("BOTTOMRIGHT", -1, 1)
    if view.SetClipsChildren then view:SetClipsChildren(true) end
    local sheet = CreateFrame("Frame", nil, view)
    sheet:SetAllPoints()
    local over = CreateFrame("Frame", nil, view)
    over:SetAllPoints()
    over:SetFrameLevel((tonumber(sheet:GetFrameLevel()) or 0) + 5)
    local tiles = {}
    local dark, line, dots = ns.LinePool(over, 4.5, 1), ns.LinePool(over, 2.5, 2), ns.DotPool(over)
    local function tile(n, file, x, y, w, h, fw, fh, layer)
        local t = tiles[n]
        if not t then t = sheet:CreateTexture(nil, "BACKGROUND"); tiles[n] = t end
        t:SetDrawLayer("BACKGROUND", layer)
        t:SetTexture(file)
        t:SetTexCoord(0, w / fw, 0, h / fh)
        t.at = { x, y, w, h }
        t:Show()
        return n + 1
    end
    -- a file is a power of two, its last row and column may be smaller
    local function fileSize(px)
        local f = 16
        while f < px do f = f * 2 end
        return f
    end
    local function lay(map)
        if p.map == map then return p.size end
        local layers = C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
        local art = layers and layers[1]
        local files = art and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
        local n = 1
        p.map, p.size = map, art and { art.layerWidth, art.layerHeight } or { 1002, 668 }
        if files then
            local tw, th = art.tileWidth or TILE, art.tileHeight or TILE
            local cols = ceil(art.layerWidth / tw)
            for i, file in ipairs(files) do
                n = tile(n, file, (i - 1) % cols * tw, floor((i - 1) / cols) * th, tw, th, tw, th, 0)
            end
        end
        local seen = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
            and C_MapExplorationInfo.GetExploredMapTextures(map)
        for _, info in ipairs(seen or {}) do
            local cols, rows = ceil(info.textureWidth / TILE), ceil(info.textureHeight / TILE)
            for row = 1, rows do
                local h = row < rows and TILE or (info.textureHeight - 1) % TILE + 1
                for col = 1, cols do
                    local w = col < cols and TILE or (info.textureWidth - 1) % TILE + 1
                    local file = info.fileDataIDs and info.fileDataIDs[(row - 1) * cols + col]
                    if file then
                        n = tile(n, file, info.offsetX + (col - 1) * TILE, info.offsetY + (row - 1) * TILE, w, h,
                            fileSize(w), fileSize(h), 1)
                    end
                end
            end
        end
        for i = n, #tiles do tiles[i]:Hide() end
        p.tiles = n - 1
        return p.size
    end
    function p:Draw(route, stops)
        local size = lay(route.map)
        local vw, vh = width - 2, height - 2
        local pts, x0, y0, x1, y1 = {}, math.huge, math.huge, -math.huge, -math.huge
        for i, at in ipairs(route.path) do
            local x, y = R.ToMap(route.map, at[1], at[2])
            x, y = x * size[1], y * size[2]
            pts[i] = { x, y }
            x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
        end
        local pad = 14
        local k = min((vw - 2 * pad) / max(1, x1 - x0), (vh - 2 * pad) / max(1, y1 - y0), 1.3)
        -- the sheet covers the view while the loop still fits, else the ground shows beside it
        k = max(k, min(vw / size[1], vh / size[2]))
        local function place(lo, hi, view1, full)
            local at = view1 / 2 - (lo + hi) / 2 * k
            if full * k <= view1 then return (view1 - full * k) / 2 end
            return max(view1 - full * k, min(0, at))
        end
        local ox, oy = place(x0, x1, vw, size[1]), place(y0, y1, vh, size[2])
        for i = 1, p.tiles do
            local t, at = tiles[i], tiles[i].at
            t:SetSize(at[3] * k, at[4] * k)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", sheet, "TOPLEFT", ox + at[1] * k, -(oy + at[2] * k))
        end
        -- a little past both ends, so the stretches of a bend meet
        local function put(l, a, b)
            local dx, dy = (b[1] - a[1]) * k, (b[2] - a[2]) * k
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0 then dx, dy = dx / len / k, dy / len / k end
            a, b = { a[1] - dx, a[2] - dy }, { b[1] + dx, b[2] + dy }
            l:SetStartPoint("TOPLEFT", over, ox + a[1] * k, -(oy + a[2] * k))
            l:SetEndPoint("TOPLEFT", over, ox + b[1] * k, -(oy + b[2] * k))
        end
        for i, a in ipairs(pts) do
            local b = pts[i % #pts + 1]
            local d, l = dark(i), line(i)
            d:SetColorTexture(0.04, 0.03, 0.02, 0.8)
            l:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.95)
            put(d, a, b)
            put(l, a, b)
        end
        dark.rest(#pts)
        line.rest(#pts)
        for i, s in ipairs(stops) do
            local x, y = R.ToMap(route.map, s.east, s.north)
            local d = dots(i)
            ns.Dot(d, 7, ns.BandColor(ns.Band(s.place.node)), 1)
            d:ClearAllPoints()
            d:SetPoint("CENTER", over, "TOPLEFT", ox + x * size[1] * k, -(oy + y * size[2] * k))
        end
        dots.rest(#stops)
    end
    function p:Clear()
        dark.rest(0); line.rest(0); dots.rest(0)
    end
    return p
end

-- The lines over the zones that say why they are ranked by their places alone.
local function buildWhy(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT")
    f:SetWidth(width)
    f.title = S.Text(f, 14, S.TEXT, nil, "bold")
    f.title:SetPoint("TOPLEFT", 8, -4)
    f.title:SetWidth(width - 16)
    f.title:SetJustifyH("LEFT")
    f.text = S.Note(f, 12)
    f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.text:SetWidth(width - 16)
    f.text:SetJustifyH("LEFT")
    function f:Set(title, how)
        self.title:SetText(title)
        self.text:SetText(how .. "\n" .. L.NOTE_ANY)
        self:SetHeight(floor((tonumber(self.title:GetStringHeight()) or 14) + (tonumber(self.text:GetStringHeight()) or 42)) + 18)
    end
    return f
end

-- What the gold of a loop is made of, under the tooltip that is open.
local function goldTip(g)
    local m, t = S.MUTED, S.TEXT
    local function row(left, right) GameTooltip:AddDoubleLine(left, right, m[1], m[2], m[3], t[1], t[2], t[3]) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L.HEAD_GOLD, S.MoneyText(ns.RoundGold(g.gold), true), S.GOLD[1], S.GOLD[2], S.GOLD[3], t[1], t[2], t[3])
    for _, part in ipairs(ns.GOLD_PARTS) do
        local sum = g.parts[part] or 0
        if sum >= 1 then
            local name, rank = ns.Text("GOLD_" .. part:upper()), ns.HarvestRank()
            if part == "scarce" and rank > 0 then name = name .. " " .. L.GOLD_TALENT:format(rank * 20) end
            row(name, S.MoneyText(ns.RoundGold(sum), true))
        end
    end
    if g.nodes >= 1 then row(L.GOLD_NODES, tostring(floor(g.nodes + 0.5))) end
    row(L.GOLD_RIDE, ns.RidePercent() > 0 and "+" .. ns.RidePercent() .. "%" or L.GOLD_FOOT)
    if g.top then row(L.GOLD_TOP, ns.ItemName(g.top)) end
    if g.age >= 1 then row(L.GOLD_AGE, L.AGO_D:format(floor(g.age))) end
    GameTooltip:AddLine(L.TIP_GOLD, m[1], m[2], m[3], true)
end

local function zoneRow(r)
    local b = rowButton(r, 1)
    r.b = b
    b.name = S.Text(b, 14)
    b.name:SetPoint("TOPLEFT", 10, -7)
    b.name:SetWordWrap(false)
    b.name:SetJustifyH("LEFT")
    b.value = S.Text(b, 18, S.TEXT, nil, "bold")
    b.value:SetPoint("RIGHT", -10, 0)
    b.value:SetJustifyH("RIGHT")
    b.name:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b.icons = {}
    for i = 1, 5 do
        b.icons[i] = S.IconBox(b, 18)
        b.icons[i]:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 22, 6)
    end
    b.levels = S.Text(b, 12, S.MUTED)
    function b:tip()
        local z = self.zone
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(z.name, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        local m, t = S.MUTED, S.TEXT
        for _, n in ipairs(ns.LoopNodes(z.map, z.which, z.loop, ns.Mode())) do
            if n.worth > 0 then
                GameTooltip:AddDoubleLine(ns.NodeName(n.node), L.TIP_PLACES:format(n.places), m[1], m[2], m[3], t[1], t[2], t[3])
            end
        end
        if ns.Mode() == "gold" then
            goldTip(ns.LoopGold(z.map, R.Zone(z.map)[z.which][z.loop]))
        else
            GameTooltip:AddLine(L.TIP_VALUE, m[1], m[2], m[3], true)
        end
        if ns.Mode() == "skill" then GameTooltip:AddLine(L.TIP_VALUE_SKILL, m[1], m[2], m[3], true) end
        GameTooltip:Show()
    end
    b:SetScript("OnClick", function(self) ns.ChooseLoop(self.zone.map, self.zone.which, self.zone.loop) end)
end
local function fillZone(r, z)
    local b = r.b
    b.zone = z
    b.name:SetText(z.name)
    b:SetAlpha(z.far and 0.6 or 1)
    for i, icon in ipairs(b.icons) do
        icon:SetShown(z.nodes[i] ~= nil)
        if z.nodes[i] then icon:SetIcon(ns.NodeIcon(z.nodes[i])) end
    end
    b.levels:ClearAllPoints()
    b.levels:SetPoint("BOTTOMLEFT", 14 + #z.nodes * 22, 8)
    b.levels:SetText(z.lo and (z.lo == z.hi and tostring(z.lo) or z.lo .. "-" .. z.hi) or "")
    b.value:SetText(ns.Mode() == "gold" and ns.GoldHour(z.value) or tostring(max(1, floor(z.value + 0.5))))
    light(b, pick ~= nil and pick.map == z.map)
end

-- What one node brings, item by item: how often or how many, and what that is worth on average.
function ns.LootTip(node)
    local m, t = S.MUTED, S.TEXT
    if not ns.NodeYield(node) then
        GameTooltip:AddLine(L.LOOT_UNKNOWN_D, m[1], m[2], m[3], true)
        return
    end
    local y = ns.NodeGold(node) > 0 and ns.NodeYield(node)
    if not y then return end
    local rest = 0
    for i = 9, #y.items do rest = rest + y.items[i][3] end
    for i = 1, min(8, #y.items) do
        local id, count, worth = y.items[i][1], y.items[i][2], y.items[i][3]
        if worth >= 1 then
            local much = count >= 1 and "x" .. floor(count * 10 + 0.5) / 10 or count >= 0.01 and floor(count * 100 + 0.5) .. "%" or "<1%"
            GameTooltip:AddDoubleLine("   " .. S.IconTag(ns.ItemIcon(id), 14) .. " " .. ns.ItemName(id) .. "  " .. much,
                S.MoneyText(worth, true), m[1], m[2], m[3], t[1], t[2], t[3])
        end
    end
    if rest >= 1 then GameTooltip:AddDoubleLine("   ...", S.MoneyText(rest, true), m[1], m[2], m[3], t[1], t[2], t[3]) end
end

local function nodeRow(r)
    local b = rowButton(r)
    r.b = b
    b.check = S.Check(b, 20)
    b.check:SetPoint("LEFT", 2, 0)
    b.icon = S.IconBox(b, 20)
    b.icon:SetPoint("LEFT", 30, 0)
    b.word = S.Text(b, 12)
    b.word:SetPoint("RIGHT", -6, 0)
    b.word:SetJustifyH("RIGHT")
    b.word:SetWordWrap(false)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(11, 11)
    b.mark:SetPoint("RIGHT", b.word, "LEFT", -5, 0)
    b.bar = S.Progress(b, 6)
    b.bar:SetWidth(42)
    b.bar:SetPoint("RIGHT", -138, 0)
    b.name = S.Text(b, 13)
    b.name:SetPoint("LEFT", 58, 0)
    b.name:SetPoint("RIGHT", b.bar, "LEFT", -5, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    local function click() ns.TickNode(b.node) end
    b.check:SetScript("OnClick", click)
    b:SetScript("OnClick", click)
    function b:tip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        ns.PlaceTip({ node = self.node, map = pick.map }, nil, false)
        ns.LootTip(self.node)
        GameTooltip:AddLine(L.TIP_PLACES:format(self.places), S.MUTED[1], S.MUTED[2], S.MUTED[3])
        GameTooltip:Show()
    end
end
local function fillNode(r, n)
    local b, off = r.b, pick.off[n.node] == true
    b.node, b.places = n.node, n.places
    b.check:SetChecked(not off)
    b.icon:SetIcon(ns.NodeIcon(n.node))
    b.name:SetText(ns.NodeName(n.node))
    b:SetAlpha(off and 0.5 or 1)
    b.bar:Set(n.places / max(1, parts.most or 1), S.FILL)
    if ns.Mode() == "gold" then
        b.mark:Hide()
        local gold = parts.gold and parts.gold.node[n.node]
        b.word:SetText(gold and gold > 0 and ns.GoldHour(gold) or not ns.NodeYield(n.node) and L.LOOT_UNKNOWN or "")
    elseif ns.Mode() == "craft" and ns.NodeNeed(n.node) then
        b.mark:Hide()
        b.word:SetText(L.TIP_STILL:format(ns.NodeNeed(n.node)))
    else
        showBand(b.mark, b.word, n.band, ns.NODES[n.node][3])
    end
end

local function chip(parent, kind)
    local b = S.Button(parent, 120, 30)
    b.kindOf = kind
    S.SetButtonIcon(b, ns.KINDS[kind].icon, 18)
    b:SetScript("OnClick", function() ns.ToggleKind(kind) end)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.KindName(kind), S.GOLD[1], S.GOLD[2], S.GOLD[3])
        GameTooltip:AddLine(L["TIP_" .. kind:upper()], S.TEXT[1], S.TEXT[2], S.TEXT[3], true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    function b:Look()
        local s, on = ns.Skill(kind), ns.KindOn(kind)
        self:SetText(L["KIND_" .. kind:upper()] .. (s and "  " .. S.Emph(tostring(s.rank)) or ""))
        self:SetWidth(max(96, (tonumber((self.text:GetStringWidth())) or 0) + 44))
        light(self, on)
        self:SetAlpha(on and 1 or 0.5)
    end
    return b
end

-- The strip under the materials of a loop: what comes along with them, and the gold of an hour in all.
local ALONG = 4
local function buildAlong(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 28)
    f:EnableMouse(true)
    f.total = S.Text(f, 14, S.TEXT, nil, "bold")
    f.total:SetPoint("RIGHT", -6, 0)
    f.total:SetJustifyH("RIGHT")
    f.head = S.Text(f, 12, S.MUTED)
    f.head:SetPoint("LEFT", 6, 0)
    f.items = {}
    for i = 1, ALONG do
        local e = { icon = S.IconBox(f, 18), sum = S.Text(f, 12) }
        e.icon:SetPoint("LEFT", i == 1 and f.head or f.items[i - 1].sum, "RIGHT", i == 1 and 8 or 10, 0)
        e.sum:SetPoint("LEFT", e.icon, "RIGHT", 4, 0)
        f.items[i] = e
    end
    function f:Set(g)
        self.gold = g
        self.total:SetText(ns.GoldHour(g.gold))
        self.head:SetText(g.extra[1] and L.ALONG or "")
        local room = width - 24 - (tonumber((self.total:GetStringWidth())) or 0) - (tonumber((self.head:GetStringWidth())) or 0)
        for i, e in ipairs(self.items) do
            local x = g.extra[i]
            if x then
                e.icon:SetIcon(ns.ItemIcon(x[1]))
                e.sum:SetText(S.MoneyText(ns.RoundGold(x[2]), true))
                room = room - 32 - (tonumber((e.sum:GetStringWidth())) or 0)
            end
            e.icon:SetShown(x ~= nil and room >= 0)
            e.sum:SetShown(x ~= nil and room >= 0)
        end
    end
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.ALONG, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        local m, t = S.MUTED, S.TEXT
        for i = 1, min(8, #self.gold.extra) do
            local x = self.gold.extra[i]
            GameTooltip:AddDoubleLine(S.IconTag(ns.ItemIcon(x[1]), 14) .. " " .. ns.ItemName(x[1]),
                ns.GoldHour(x[2]), m[1], m[2], m[3], t[1], t[2], t[3])
        end
        goldTip(self.gold)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

local function buildGo(p, h)
    local labels, icons = {}, {}
    for i, m in ipairs(ns.MODES) do labels[i], icons[i] = L["MODE_" .. m:upper()], MODE_ICON[m] end
    p.modes = S.Tabs(p, labels, nil, function(i) ns.SetPref("mode", ns.MODES[i]) end, 30, icons)
    p.ore, p.herb = chip(p, "ore"), chip(p, "herb")
    p.ore:SetPoint("TOPRIGHT")
    p.herb:SetPoint("RIGHT", p.ore, "LEFT", -8, 0)

    local ch = h - 30 - S.GAP
    p.zones = S.Card(p, L.HEAD_ZONE, "")
    p.zones:SetPoint("TOPLEFT", 0, -(30 + S.GAP))
    p.zones:SetSize(LEFT, ch)
    p.zones.body:SetPoint("BOTTOMRIGHT", -6, 6)
    p.zones.body:SetPoint("TOPLEFT", 6, -34)
    p.list = S.VList(p.zones.body, 50, zoneRow, fillZone)
    p.list:SetPoint("BOTTOMRIGHT")
    p.empty = S.Empty(p.zones.body)
    p.why = buildWhy(p.zones.body, LEFT - 12)

    local c = S.Card(p)
    p.card = c
    c:SetPoint("TOPRIGHT", 0, -(30 + S.GAP))
    c:SetSize(W - LEFT - S.GAP, ch)
    local cw = W - LEFT - S.GAP - 2 * S.INSET
    local bh = ch - 2 * S.INSET
    local rows = 5
    local mapH = bh - 34 - rows * 28 - 12 - 30
    p.map = buildPreview(c.body, cw, mapH)
    p.map:SetPoint("TOPLEFT")
    p.title = S.Text(c.body, 20, S.GOLD, nil, "title")
    p.title:SetPoint("TOPLEFT", 0, -(mapH + 8))
    p.title:SetJustifyH("LEFT")
    p.title:SetWordWrap(false)
    p.loops = S.Button(c.body, 120, 28)
    p.loops:SetPoint("TOPRIGHT", 0, -(mapH + 4))
    p.pair = S.Tabs(c.body, { L.LOOP_N:format(1), L.LOOP_N:format(2) }, nil, function(i)
        ns.ChooseLoop(pick.map, pick.which, i)
    end, 28)
    p.pair.frame:ClearAllPoints()
    p.pair.frame:SetPoint("TOPRIGHT", 0, -(mapH + 4))
    p.loops:SetScript("OnClick", function(self)
        local items, z = {}, R.Zone(pick.map)
        for i, loop in ipairs(z[pick.which]) do
            local _, count = ns.LoopValue(loop, ns.Mode())
            local what = ns.Mode() == "gold" and ns.GoldHour(ns.LoopBrings(pick.map, loop, "gold")) .. S.DOT or ""
            items[i] = { text = L.LOOP_N:format(i) .. S.DOT .. what .. L.LOOP_LINE:format(count, ns.LapMinutes(loop[2])),
                on = i == pick.loop, pick = function() ns.ChooseLoop(pick.map, pick.which, i) end }
        end
        S.PickMenu(self, items, 160)
    end)
    p.nodes = S.VList(c.body, 28, nodeRow, fillNode)
    p.nodes:SetPoint("TOPLEFT", 0, -(mapH + 36))
    p.nodes:SetSize(cw, rows * 28)
    p.nodesH = rows * 28
    p.along = buildAlong(c.body, cw)
    p.along:SetPoint("TOPLEFT", 0, -(mapH + 36 + (rows - 1) * 28))
    p.line = S.Text(c.body, 12, S.MUTED)
    p.line:SetPoint("BOTTOMLEFT", 0, 9)
    p.line:SetJustifyH("LEFT")
    p.line:SetWordWrap(false)
    p.lead = S.Primary(S.FitButton(c.body, L.LEAD, 30, 96))
    p.stop = S.FitButton(c.body, L.LOOP_STOP, 30, 96)
    p.lead:SetPoint("BOTTOMRIGHT")
    p.stop:SetPoint("BOTTOMRIGHT")
    p.lead:SetScript("OnClick", ns.Lead)
    p.stop:SetScript("OnClick", ns.Lead)
    p.open = S.FitButton(c.body, L.ON_MAP, 30, 96)
    p.open:SetScript("OnClick", function()
        if not followed() then ns.PickLoop(pick.map, pick.which, pick.loop, pick.off) end
        ns.OpenMap(pick.map)
    end)
    p.line:SetPoint("RIGHT", p.open, "LEFT", -8, 0)
end

-- Why nothing counts in a mode.
local function emptyText(mode)
    if mode == "gold" then return L.EMPTY_GOLD, S.HasPrices() and L.EMPTY_SCAN_D or L.EMPTY_GOLD_D end
    if mode == "craft" then return L.EMPTY_CRAFT, L.EMPTY_CRAFT_D end
    if not ns.Gathers() then return L.EMPTY_NONE, L.EMPTY_NONE_D end
    local full = true
    for _, kind in ipairs({ "herb", "ore" }) do
        local s = ns.Skill(kind)
        if s and ns.KindOn(kind) and s.rank < 300 then full = false end
    end
    if full then return L.EMPTY_TOP, L.EMPTY_TOP_D end
    return L.EMPTY_SKILL, L.EMPTY_SKILL_D
end
ns.EmptyText = emptyText

local function refreshGo(p)
    local mode = ns.Mode()
    for i, m in ipairs(ns.MODES) do if m == ns.db.mode and p.modes.selected ~= i then p.modes:Select(i, true) end end
    for _, kind in ipairs({ "herb", "ore" }) do
        local b = p[kind]
        b:SetShown(ns.KindThere(kind))
        b:Look()
    end
    p.herb:ClearAllPoints()
    if p.ore:IsShown() then p.herb:SetPoint("RIGHT", p.ore, "LEFT", -8, 0) else p.herb:SetPoint("TOPRIGHT") end
    local rows = ns.ZoneRows(mode)
    if pick and not (R.Zone(pick.map) and pick.which == ns.Which(pick.map)) then pick = nil end
    if not pick and ns.Following() then
        local l = ns.cdb.loop
        choose(l.map, l.which, l.loop)
    end
    if not pick and rows[1] then choose(rows[1].map, rows[1].which, rows[1].loop) end
    if followed() then pick.off = ns.cdb.loop.off end
    p.zones:SetTitle(L.HEAD_ZONE, ns.Text("HEAD_" .. mode:upper()))
    p.empty:SetShown(#rows == 0)
    p.why:SetShown(#rows > 0 and mode ~= ns.db.mode)
    local title, how = emptyText(ns.db.mode)
    if #rows == 0 then
        p.empty:Set(title, how)
    elseif p.why:IsShown() then
        p.why:Set(title, how)
    end
    p.list:SetPoint("TOPLEFT", 0, p.why:IsShown() and -p.why:GetHeight() or 0)
    p.list:SetData(rows)
    p.card:SetShown(pick ~= nil)
    if not pick then return end

    local nodes = ns.LoopNodes(pick.map, pick.which, pick.loop, mode)
    parts.most = 1
    for _, n in ipairs(nodes) do parts.most = max(parts.most, n.places) end
    local z = R.Zone(pick.map)
    p.title:SetText(ns.MapName(pick.map))
    -- two loops are two tabs, more are a list
    local loops = #z[pick.which]
    p.pair.frame:SetShown(loops == 2)
    p.loops:SetShown(loops > 2)
    if loops == 2 and p.pair.selected ~= pick.loop then p.pair:Select(pick.loop, true) end
    p.loops:SetText(L.LOOP_OF:format(pick.loop, loops))
    p.title:SetPoint("RIGHT", loops == 2 and p.pair.frame or p.loops, "LEFT", -8, 0)
    parts.gold = mode == "gold" and ns.LoopGold(pick.map, z[pick.which][pick.loop], pick.off) or nil
    p.along:SetShown(parts.gold ~= nil)
    if parts.gold then p.along:Set(parts.gold) end
    p.nodes:SetHeight(p.nodesH - (parts.gold and 28 or 0))
    p.nodes:SetData(nodes)
    local on = followed()
    local route = R.Get(pick.map, pick.which, pick.loop)
    local stops = on and ns.Loop().stops or ns.LoopStops(route, pick)
    p.map:Draw(route, stops)
    p.line:SetText(L.LOOP_LINE:format(#stops, ns.LapMinutes(route.length)))
    p.lead:SetShown(not on)
    p.stop:SetShown(on)
    p.lead:SetEnabled(#stops > 0)
    p.open:ClearAllPoints()
    p.open:SetPoint("RIGHT", on and p.stop or p.lead, "LEFT", -8, 0)
end

-- The guide book ---------------------------------------------------------------------------------------------

local bookNode

local function bookRow(r)
    local b = rowButton(r)
    r.b = b
    b.icon = S.IconBox(b, 20)
    b.icon:SetPoint("LEFT", 6, 0)
    b.price = S.Text(b, 12)
    b.price:SetPoint("RIGHT", -8, 0)
    b.price:SetJustifyH("RIGHT")
    b.word = S.Text(b, 12)
    b.word:SetJustifyH("RIGHT")
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(11, 11)
    b.mark:SetPoint("RIGHT", b.word, "LEFT", -5, 0)
    b.name = S.Text(b, 13)
    b.name:SetPoint("LEFT", 34, 0)
    b.name:SetPoint("RIGHT", b.mark, "LEFT", -6, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self) ns.BookNode(self.node) end)
end
local function fillBook(r, item)
    local b = r.b
    b.node = item.node
    b.icon:SetIcon(ns.NodeIcon(item.node))
    b.name:SetText(ns.NodeName(item.node))
    local prices = S.HasPrices()
    b.price:SetText(item.price and S.MoneyText(item.price, true) or "")
    b.word:ClearAllPoints()
    b.word:SetPoint("RIGHT", prices and -76 or -8, 0)
    showBand(b.mark, b.word, item.band, item.need)
    b:SetAlpha(item.band == "high" and bookNode ~= item.node and 0.6 or 1)
    light(b, bookNode == item.node)
end
function ns.BookNode(node)
    bookNode = node
    ns.Refresh()
end

local function buildBook(p, h)
    local function card(kind, height)
        local c = S.Card(p, "", "", ns.KINDS[kind].icon)
        c:SetSize(HALF, height)
        c.body:SetPoint("TOPLEFT", 6, -34)
        c.body:SetPoint("BOTTOMRIGHT", -6, 6)
        c.list = S.VList(c.body, 28, bookRow, fillBook)
        c.list:SetAllPoints()
        return c
    end
    local detail = 196
    p.herb, p.ore = card("herb", h), card("ore", h - detail - S.GAP)
    p.herb:SetPoint("TOPLEFT")
    p.ore:SetPoint("TOPRIGHT")
    local d = S.Card(p)
    p.detail = d
    d:SetSize(HALF, detail)
    d:SetPoint("BOTTOMRIGHT")
    d.icon = S.IconBox(d.body, 34)
    d.icon:SetPoint("TOPLEFT")
    d.name = S.Text(d.body, 16, S.GOLD, nil, "title")
    d.name:SetPoint("TOPLEFT", 44, 0)
    d.name:SetPoint("RIGHT", -4, 0)
    d.name:SetJustifyH("LEFT")
    d.name:SetWordWrap(false)
    d.line = S.Text(d.body, 12, S.MUTED)
    d.line:SetPoint("TOPLEFT", 44, -20)
    d.line:SetPoint("RIGHT", -4, 0)
    d.line:SetJustifyH("LEFT")
    d.line:SetWordWrap(false)
    d.head = S.Text(d.body, 12, S.GOLD_DIM, nil, "bold")
    d.head:SetPoint("TOPLEFT", 0, -48)
    d.head:SetPoint("RIGHT", -4, 0)
    d.head:SetJustifyH("LEFT")
    d.head:SetWordWrap(false)
    d.head:SetText(S.Upper(L.BOOK_WHERE))
    d.rows = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, d.body)
        b:SetPoint("TOPLEFT", -6, -(66 + (i - 1) * 34))
        b:SetPoint("RIGHT", 6, 0)
        b:SetHeight(32)
        S.Box(b, S.CLEAR, S.CLEAR, S.R_MD)
        clickable(b)
        b.value = S.Text(b, 12)
        b.value:SetPoint("RIGHT", -8, 0)
        b.bar = S.Progress(b, 6)
        b.bar:SetWidth(90)
        b.bar:SetPoint("RIGHT", -92, 0)
        b.name = S.Text(b, 13)
        b.name:SetPoint("LEFT", 6, 0)
        b.name:SetPoint("RIGHT", b.bar, "LEFT", -5, 0)
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(false)
        b:SetScript("OnClick", function(self) ns.ShowZone(self.map, bookNode) end)
        d.rows[i] = b
    end
end

-- What the skill says about a node, in one line.
function ns.BookLine(node)
    local n = ns.NODES[node]
    local s, band = ns.Skill(n[2]), ns.Band(node)
    if not s then return L.BOOK_NEED:format(n[3]) end
    if band == "high" then return L.BOOK_MORE:format(n[3] - s.skill) end
    return L.BOOK_NEED:format(n[3]) .. S.DOT .. ns.BandText(band)
end

local function refreshBook(p)
    if not bookNode then
        -- the first node the skill still learns from, else the book's top
        for _, kind in ipairs({ "herb", "ore" }) do
            for _, item in ipairs(ns.Book(kind)) do
                if not bookNode and (item.band == "always" or item.band == "often") then bookNode = item.node end
            end
        end
        bookNode = bookNode or ns.Book("herb")[1].node
    end
    for _, kind in ipairs({ "herb", "ore" }) do
        local s = ns.Skill(kind)
        p[kind]:SetTitle(ns.KindName(kind), s and S.Emph(tostring(s.rank)) .. " / " .. s.cap or L.NOT_LEARNED)
        p[kind].list:SetData(ns.Book(kind))
    end
    local d = p.detail
    d.icon:SetIcon(ns.NodeIcon(bookNode))
    d.name:SetText(ns.NodeName(bookNode))
    d.line:SetText(ns.BookLine(bookNode))
    local best = ns.BestZones(bookNode, 3)
    for i, b in ipairs(d.rows) do
        local z = best[i]
        b:SetShown(z ~= nil)
        if z then
            b.map = z.map
            b.name:SetText(z.name)
            b.value:SetText(L.TIP_PLACES:format(z.places))
            b.bar:Set(z.places / best[1].places)
        end
    end
end

-- The settings -----------------------------------------------------------------------------------------------

-- The key button: a click waits for a key, a mouse button or the wheel, a right-click clears it.
local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
local function mods()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end
local function keyText(key)
    if not key then return L.KEY_NONE end
    return GetBindingText and GetBindingText(key) or key
end
local function capture(b, on)
    b.capturing = on
    b:EnableKeyboard(on)
    if b.EnableMouseWheel then b:EnableMouseWheel(on) end
    if b.SetPropagateKeyboardInput and not G.InCombat() then b:SetPropagateKeyboardInput(not on) end
    b:SetText(on and L.KEY_PRESS or keyText(ns.db.farmKey))
end
function ns.SetFarmKey(key)
    ns.db.farmKey = key and S.KeyBase(key) or nil
    ns.ApplyFarmKey()
end
function ns.KeyButton(parent)
    local b = S.Button(parent, 130, 24)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(self, mouse)
        if self.capturing and MOUSE[mouse] then
            ns.SetFarmKey(mods() .. MOUSE[mouse])
            capture(self, false)
        elseif mouse == "RightButton" then
            ns.SetFarmKey(nil)
            capture(self, false)
        elseif mouse == "LeftButton" then
            capture(self, not self.capturing)
        end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.capturing then return end
        ns.SetFarmKey(mods() .. (delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
        capture(self, false)
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIER[key] then return end
        if key ~= "ESCAPE" then ns.SetFarmKey(mods() .. key) end
        capture(self, false)
    end)
    b:SetScript("OnShow", function(self) capture(self, false) end)
    b.Look = function(self) if not self.capturing then self:SetText(keyText(ns.db.farmKey)) end end
    capture(b, false)
    return b
end

local function buildSettings(p, h)
    local sheet = S.ScrollPage(p, W)
    sheet:SetAllPoints()
    parts.settings = sheet
    p.key = ns.KeyButton(sheet.inner)
    local function row(key, more)
        local up = key:upper()
        local r = { L["OPT_" .. up], L["TIP_" .. up], function() return ns.db[key] end,
            function(v) ns.SetPref(key, v) end, icon = ns.OPT_ICON[key] }
        for k, v in pairs(more or {}) do r[k] = v end
        return r
    end
    local function values(key, list, text, more)
        local r = row(key, more)
        r.values, r.text = list, text
        return r
    end
    local function fmt(f) return function(v) return f:format(v) end end
    local function word(prefix) return function(v) return ns.Text(prefix .. v:upper()) end end
    local percent = function(v) return v .. "%" end
    -- is the ground of this continent installed
    local function ground() local s = ns.GroundState() return s == "ready" or s == "there" end
    -- a row that only says something: say() gives the words and whether all is well
    local function says(say)
        local f = CreateFrame("Frame", nil, sheet.inner)
        f:SetSize(260, S.CELL_H)
        f.text = S.Text(f, 13)
        f.text:SetPoint("LEFT")
        f.text:SetPoint("RIGHT", -4, 0)
        f.text:SetJustifyH("RIGHT")
        f.text:SetWordWrap(false)
        f.Look = function(self)
            local text, good = say()
            local c = good and S.GOOD or S.WARN
            self.text:SetText(text)
            self.text:SetTextColor(c[1], c[2], c[3])
        end
        return f
    end
    local data = says(function()
        local s = ns.GroundState()
        local waits = ground() and ns.GroundWaits()
        return waits == "quest" and L.DATA_QUEST or waits and L.DATA_PIN or ground() and L.DATA_THERE
            or s == "off" and L.DATA_OFF or L.DATA_NONE, ground() and not waits
    end)
    p.live = says(function()
        if not ns.db.live then return L.LIVE_OFF, false end
        local waits = ns.LiveWaits()
        return waits and ns.Text("LIVE_" .. waits) or L.LIVE_ON, not waits
    end)
    p.data = data
    local card, ch = S.CompactCard(sheet.inner, W - 10, {
        { L.SET_MAP, {
            row("worldMap"), row("mapLoop"), row("pins"), row("waypoint"), row("high"), row("grey"), row("noProf"),
            values("hideMin", { 0, 5, 10, 15, 20, 30, 60 },
                function(v) return v == 0 and L.NEVER or L.MINUTES:format(v) end),
        } },
        { L.SET_GROUND, {
            row("groundLoop", { when = ground }), row("groundRings", { when = ground }),
            row("groundPath", { when = function() return ground() and ns.db.live end }),
            row("groundPrice", { when = function() return ground() and ns.db.groundRings end }),
            { L.OPT_GROUNDDATA, L.TIP_GROUNDDATA, control = data, icon = ns.OPT_ICON.groundData, wide = true },
            row("circle"),
        } },
        { L.SET_FARM, {
            { L.OPT_FARMKEY, L.TIP_FARMKEY, control = p.key, icon = ns.OPT_ICON.farmKey }, row("farmMount"),
            values("farmSize", { 35, 45, 55, 65, 75, 85, 95 }, percent),
            values("farmAlpha", { 0, 15, 30, 45, 60, 75, 90 }, percent),
            values("farmShape", ns.SHAPES, word("SHAPE_")), values("farmCombat", ns.COMBAT, word("COMBAT_")),
        } },
        { L.SET_FIND, {
            row("swap"),
            values("swapEvery", { 3, 5, 8, 10, 15, 20, 30 }, fmt(L.SECONDS), { when = function() return ns.db.swap end }),
            row("near"), row("ping", { when = function() return ns.db.near end }), row("live"),
            { L.OPT_LIVESTATE, L.TIP_LIVESTATE, control = p.live, icon = ns.OPT_ICON.liveState, wide = true },
        } },
        { L.SET_TELL, { row("tellTrack"), row("tellSkin"), row("tellTrainer") } },
    })
    card:SetPoint("TOPLEFT")
    card:SetWidth(W)
    p.grid = card.grid
    sheet:SetContent(ch)
end
local function refreshSettings(p)
    p.grid:Refresh()
    p.key:Look()
    p.data:Look()
    p.live:Look()
end

-- The window -------------------------------------------------------------------------------------------------

local BUILD = { buildGo, buildBook, buildSettings }
local FILL = { refreshGo, refreshBook, refreshSettings }

local function build()
    frame = S.Window("GulliGatheringFrame", L.TITLE, S.WIDE_W, S.DOCK_H, { sub = "/ggt", icon = ns.ICON })
    local h = frame.inner[2] - TOP
    tabs = S.PageTabs(frame.body, { L.TAB_GO, L.TAB_BOOK, L.TAB_SETTINGS }, nil, function(i)
        page = i
        for k, p in pairs(pages) do p:SetShown(k == i) end
        ns.Refresh()
    end)
    frame.tabs = tabs
    parts.tabs, parts.pages, parts.names = tabs, pages, PAGES
    parts.make = function(i)
        local p = CreateFrame("Frame", nil, frame.body)
        p:SetPoint("TOPLEFT", 0, -TOP)
        p:SetSize(W, h)
        BUILD[i](p, h)
        pages[i] = p
        return p
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
    return frame
end
function ns.Window() return frame or build() end
function ns.ShowPage(name)
    for i, key in ipairs(PAGES) do if key == name then ns.Window(); tabs:Select(i) end end
end

function ns.Refresh()
    if not (frame and frame:IsShown() and ns.db) then return end
    local p = pages[page] or parts.make(page)
    p:Show()
    FILL[page](p)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end
