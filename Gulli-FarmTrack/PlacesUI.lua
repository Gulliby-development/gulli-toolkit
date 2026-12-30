-- The Places tab: every place farmed, kept for good. Three parts: the places with a dungeon's
-- runs alone and in a group, the mobs (MobsUI.lua) and the ways of the open zones (RoutesUI.lua).
-- Built when the tab first shows.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local K = ns.Kit

local TILE_H, TOP = 58, 58 + S.GAP
local POCKET = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local place = { part = 1, filter = 1, mine = false, sort = "total", asc = false }
local ui

function ns.PlaceState() return place end

-- The list as the tab shows it.
function ns.PlaceView(t)
    return ns.Places({ filter = ns.PLACE_FILTERS[place.filter], mine = place.mine, sort = place.sort,
                       asc = place.asc }, t)
end

function ns.SortPlaces(key)
    if place.sort == key then place.asc = not place.asc else place.sort, place.asc = key, key == "name" end
    ns.Refresh()
end

function ns.RemovePlaceRow(z)
    if place.pick == z.key then place.pick = nil end
    K.Undo(ns.RemovePlace(z.key, place.mine), L.REMOVED:format(z.name or ""), ns.RestorePlaces)
end

-- Every place of every character, from the Settings tab.
function ns.ClearPlaceRows()
    place.pick = nil
    K.Undo(ns.ClearPlaces(false), L.CLEARED, ns.RestorePlaces)
end

local function perRun(k) return k.usual and k.usual.copper or math.floor(k.copper / math.max(1, k.runs) + 0.5) end
local function runTime(k) return k.usual and k.usual.sec or k.avgSec or 0 end

-- What a row says: { runs, typical, time, gph, total, share }. A dungeon run alone and in a
-- group has two lines in a cell, the first one alone.
function ns.PlaceRow(z)
    local out = { share = z.total > 0 and math.max(0, math.min(1, z.confirmed / z.total)) or 1,
                  gph = S.MoneyText(z.gph, true), total = S.MoneyText(z.total, true),
                  runs = "-", typical = "-", time = ns.Clock(z.elapsed or 0) }
    if not z.isInstance then return out end
    local kinds = z.kinds or {}
    local list = {}
    for _, k in ipairs({ "s", "g" }) do
        local r = kinds[k]
        if r and r.runs > 0 then list[#list + 1] = { r, S.IconTag(k == "s" and K.SOLO or K.GROUP, 14) .. " " } end
    end
    if #list > 0 then
        local function cell(fn)
            local t = {}
            for i, e in ipairs(list) do t[i] = fn(e[1], e[2]) end
            return table.concat(t, "\n")
        end
        out.two = #list > 1
        out.runs = cell(function(r, icon) return icon .. r.runs end)
        out.typical = cell(function(r) return S.MoneyText(perRun(r), true) end)
        out.time = cell(function(r) return ns.Clock(runTime(r)) end)
        out.gph = cell(function(r) return S.MoneyText(r.hour, true) end)
    else
        -- runs of an older version, which did not tell alone from a group
        out.runs = tostring(z.runs or 0)
        local each, sec = z.typical or z.avgPerRun, z.typicalSec or z.avgRunSec
        if each then out.typical, out.time = S.MoneyText(each, true), ns.Clock(sec or 0) end
    end
    return out
end

-- "-2:20": a buff's help, green when the runs with it are faster.
local function clockDiff(d)
    return (d < 0 and "-" or "+") .. ns.Clock(math.abs(d))
end

-- The card beside the list, line by line (K.Lines): a dungeon's runs alone and in a group in two
-- columns, which of them pays more, what the buffs do; for any place its money.
function ns.PlaceCard(z)
    local lines = {}
    local function add(label, value, mid) lines[#lines + 1] = { label, value, mid = mid } end
    local kinds = z.isInstance and z.kinds or {}
    local s, g = kinds.s, kinds.g
    if s or g then
        local function both(label, fn)
            local function text(r) return r and r.runs > 0 and fn(r) or S.Hex(S.FAINT) .. "-|r" end
            add(label, text(g), text(s))
        end
        add("", S.IconTag(K.GROUP, 14) .. " " .. S.Hex(S.GOLD_DIM) .. L.GROUP .. "|r",
            S.IconTag(K.SOLO, 14) .. " " .. S.Hex(S.GOLD_DIM) .. L.SOLO .. "|r")
        both(L.COL_RUNS, function(r) return tostring(r.runs) end)
        both(L.COL_TYPICAL, function(r) return S.MoneyText(perRun(r), true) end)
        both(L.COL_TIME, function(r) return ns.Clock(runTime(r)) end)
        both(L.PL_BEST, function(r) return r.best and ns.Clock(r.best) or "-" end)
        both(L.COL_GPH, function(r) return S.MoneyText(r.hour, true) end)
        local better, d = ns.BetterKind(kinds)
        if better == "same" then lines[#lines + 1] = { note = L.KIND_SAME }
        elseif better then
            lines[#lines + 1] = { note = (better == "s" and L.KIND_SOLO or L.KIND_GROUP):format(math.floor(d * 100 + 0.5)), color = S.GOOD }
        end
        -- the buffs of the kind with more runs: alone and in a group do not compare
        local kind = (s and s.runs or 0) >= (g and g.runs or 0) and s or g
        local list, wait = ns.BuffEffect(kind.log)
        if #list > 0 or (wait or 0) > 0 then
            lines[#lines + 1] = { head = kind == s and L.BUFFS_SOLO or L.BUFFS_GROUP }
            for i = 1, math.min(3, #list) do
                local b = list[i]
                local name, icon = ns.BuffName(b.id)
                local big = math.abs(b.d) >= 10
                lines[#lines + 1] = { name, S.Hex(big and (b.d < 0 and S.GOOD or S.WARN) or S.MUTED) .. clockDiff(b.d) .. "|r",
                                      icon = icon, tip = L.BUFF_LINE:format(ns.Clock(b.with), ns.Clock(b.without)) }
            end
            if #list == 0 then lines[#lines + 1] = { note = L.BUFF_WAIT } end
        end
        lines[#lines + 1] = { head = L.PL_BOTH }
    end
    add(L.COL_TOTAL, S.MoneyText(z.total, true))
    add(L.LEG_SAFE, S.MoneyText(z.confirmed, true))
    add(L.LEG_EST, S.MoneyText(z.ahEstCopper, true))
    add(L.PL_SAFE_GPH, S.MoneyText(z.safeGph, true))
    add(L.PL_TIME, ns.Span(z.elapsed or 0))
    if z.isInstance and not (s or g) then
        if z.best then add(L.PL_BEST, ns.Clock(z.best)) end
        if not z.typical then add(L.PL_TYPICAL, S.Hex(S.FAINT) .. L.PL_TYPICAL_FEW:format(3) .. "|r") end
    end
    if z.isInstance and #z.samples > 0 then
        lines[#lines + 1] = { head = L.PL_LAST }
        for _, sample in ipairs(z.samples) do
            add(K.Day(sample.at) .. S.DOT .. ns.Clock(sample.sec), S.MoneyText(sample.copper or 0, true))
            if z.best and sample.sec == z.best then lines[#lines][3] = L.PL_BEST_TAG end
        end
    end
    return lines
end

-- ---- the page ----

local COLS = { { "name", "COL_PLACE" }, { "runs", "COL_RUNS", 58 }, { "typical", "COL_TYPICAL", 94 },
               { "time", "COL_TIME", 56 }, { "gph", "COL_GPH", 72 }, { "total", "COL_TOTAL", 66 } }

local function listPage(p, width)
    local page = CreateFrame("Frame", nil, p)
    page:SetPoint("TOPLEFT", 0, -(TOP + K.ROW))
    page:SetPoint("BOTTOMRIGHT")
    local left, side = K.Split(page, width, 0, nil, L.SEC_PLACES, L.SEC_PLACE)
    left.hint:SetText(K.Legend({ { S.GOOD, L.LEG_SAFE }, { K.EST, L.LEG_EST } }))
    ui.list = K.Table(left.body, COLS, {
        right = 24,
        sort = function() return place.sort, place.asc end, onSort = function(key) ns.SortPlaces(key) end,
        picked = function(z) return place.pick == z.key end,
        pick = function(z) place.pick = z.key; ns.Refresh() end,
        make = function(r)
            r.mixBack = K.Plain(r, "BACKGROUND", K.EST, 0.85)
            r.mixBack:SetSize(110, 4)
            r.mixBack:SetPoint("TOPLEFT", r.icon, "RIGHT", 8, -7)
            r.mix = K.Plain(r, "ARTWORK", S.GOOD)
            r.mix:SetPoint("TOPLEFT", r.mixBack, "TOPLEFT")
            r.mix:SetHeight(4)
            r.name:ClearAllPoints()
            r.name:SetPoint("BOTTOMLEFT", r.icon, "RIGHT", 8, -3)
            r.name:SetPoint("RIGHT", -374, 0)
            r.remove = S.Close(r, function() if r.item then ns.RemovePlaceRow(r.item) end end)
            r.remove:ClearAllPoints()
            r.remove:SetPoint("RIGHT", 2, 0)
            K.TipOn(r.remove, L.TIP_REMOVE)
        end,
        fill = function(r, z)
            local d = ns.PlaceRow(z)
            r.icon:SetIcon(z.isInstance and "Interface\\Icons\\INV_Misc_Key_03" or "Interface\\Icons\\INV_Misc_Map_01")
            r.name:SetText(z.name or "?")
            r.cells[2]:SetText(d.runs)
            r.cells[3]:SetText(d.typical)
            r.cells[4]:SetText(d.time)
            r.cells[5]:SetText(d.gph)
            r.cells[6]:SetText(d.total)
            r.mix:SetWidth(math.max(1, 110 * d.share))
        end,
    })
    ui.side = K.SideHead(side, L.PL_PICK)
    ui.lines = K.Lines(side.body, 22, 32)
    return page
end

local function paintList()
    local v = ns.PlaceView()
    local picked
    for _, z in ipairs(v.zones) do if z.key == place.pick then picked = z end end
    if not picked then picked = v.zones[1]; place.pick = picked and picked.key end
    ui.list:Paint(v.zones)
    ui.list.empty:Set(L.PL_EMPTY, L.PL_EMPTY_SUB)
    ui.side:Set(picked and (picked.isInstance and "Interface\\Icons\\INV_Misc_Key_03" or "Interface\\Icons\\INV_Misc_Map_01"),
        picked and picked.name)
    ui.lines:Set(picked and ns.PlaceCard(picked) or {})
    local runs = 0
    for _, z in ipairs(v.zones) do runs = runs + (z.runs or 0) end
    local t = ui.tiles.tiles
    t[1]:Set(S.MoneyText(v.total, true), v.total > 0 and S.TEXT or S.MUTED)
    t[2]:Set(S.MoneyText(v.avgGph or 0, true), (v.avgGph or 0) > 0 and S.TEXT or S.MUTED)
    t[3]:Set(tostring(runs), runs > 0 and S.TEXT or S.MUTED)
end

function ns.BuildPlaces(body, width)
    local p = CreateFrame("Frame", nil, body)
    ui = { pages = {}, width = width }
    ui.tiles = S.StatRow(p, { L.COL_TOTAL, L.COL_GPH, L.COL_RUNS }, TILE_H,
        { ns.GOLD_ICON, POCKET, "Interface\\Icons\\INV_Misc_Key_03" })
    ui.tiles:SetPoint("TOPLEFT")
    ui.tiles:SetPoint("TOPRIGHT")
    ui.tiles:Layout(width)
    ui.part = S.Tabs(p, { L.PT_PLACES, L.PT_MOBS, L.PT_WAYS }, nil, function(i) place.part = i; ns.Refresh() end, 28)
    ui.part.frame:ClearAllPoints()
    ui.part.frame:SetPoint("TOPLEFT", 0, -TOP)
    ui.mine = K.Mine(p, -TOP - 2, function() return place.mine end, function(v) place.mine = v; ns.Refresh() end)
    local labels = {}
    for i, k in ipairs(ns.PLACE_FILTERS) do labels[i] = L["F_" .. k:upper()] end
    ui.filter = S.Tabs(p, labels, nil, function(i) place.filter = i; ns.Refresh() end, 28)
    ui.filter.frame:ClearAllPoints()
    ui.filter.frame:SetPoint("RIGHT", ui.mine, "LEFT", -12, 0)
    return p
end

-- Shows a part, as a click on its tab does.
function ns.PickPlacePart(i) place.part = i; if ui then ui.part:Select(i, true) end; ns.Refresh() end

-- The parts beside the places: { build(p, width, top), paint(page) }, by their number.
ns.PlaceParts = {}

function ns.PaintPlaces(p)
    if not ui then return end
    local other = ns.PlaceParts[place.part]
    if not ui.pages[place.part] then
        ui.pages[place.part] = (other and other.build or listPage)(p, ui.width, TOP, ui.mine)
    end
    for i, page in pairs(ui.pages) do page:SetShown(i == place.part) end
    ui.tiles:SetShown(place.part == 1)
    ui.filter.frame:SetShown(place.part == 1)
    if other then other.paint(ui.pages[place.part]) else paintList() end
end
