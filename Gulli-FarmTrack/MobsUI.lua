-- The Mobs part of the Places tab: what one mob brings, from the corpses looted, and what fell
-- from it. It only draws Mobs.lua.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local K = ns.Kit

local MOB_ICON = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
local AH = { 0.80, 0.62, 0.36 }
local mobs = { sort = "each", asc = false, find = "" }
local ui

function ns.MobState() return mobs end

function ns.MobView()
    return ns.Mobs({ mine = ns.PlaceState().mine, find = mobs.find, sort = mobs.sort, asc = mobs.asc })
end

function ns.SortMobs(key)
    if mobs.sort == key then mobs.asc = not mobs.asc
    else mobs.sort, mobs.asc = key, key == "name" or key == "place" end
    ns.Refresh()
end

-- The drops of a mob as lines for the card.
function ns.MobLines(row)
    local lines = {}
    for i, d in ipairs(ns.MobDrops(row)) do
        if i > 8 then break end
        lines[i] = { K.ItemText(d.id), S.MoneyText(d.worth, true), id = d.id, icon = ns.ItemIcon(d.id),
                     mid = S.Hex(S.MUTED) .. "x" .. ns.Short(d.n) .. ", " .. math.floor(d.share * 100 + 0.5) .. "%|r" }
    end
    return lines
end

local COLS = { { "name", "COL_MOB" }, { "place", "COL_WHERE", 130 }, { "corpses", "COL_CORPSES", 76 }, { "each", "COL_ONE", 84 } }

local function build(p, width, top, mine)
    local page = CreateFrame("Frame", nil, p)
    page:SetAllPoints()
    ui = {}
    ui.tiles = S.StatRow(page, { L.MB_CORPSES, L.MB_KINDS, L.MB_BEST }, 58,
        { MOB_ICON, S.TAB.group, ns.GOLD_ICON })
    ui.tiles:SetPoint("TOPLEFT")
    ui.tiles:SetPoint("TOPRIGHT")
    ui.tiles:Layout(width)
    ui.find = K.Search(page, 200, L.MB_FIND, function(text)
        if mobs.find ~= text then mobs.find = text; ns.Refresh() end
    end)
    ui.find:SetPoint("RIGHT", mine, "LEFT", -12, 0)
    local left, side, _, sw = K.Split(page, width, top + K.ROW, nil, L.SEC_MOBS, L.SEC_MOB)
    ui.list = K.Table(left.body, COLS, {
        rowH = 40,
        sort = function() return mobs.sort, mobs.asc end, onSort = function(key) ns.SortMobs(key) end,
        picked = function(m) return mobs.pick == m.npc end,
        pick = function(m) mobs.pick = m.npc; ns.Refresh() end,
        fill = function(r, m)
            local few = m.left and m.left > 0
            r.icon:SetIcon(MOB_ICON)
            r.name:SetText((few and S.Hex(S.MUTED) or "") .. (m.name or "?") .. (few and "|r" or ""))
            r.cells[2]:SetText(S.Hex(S.MUTED) .. (m.place or "") .. "|r")
            r.cells[3]:SetText((few and S.Hex(S.MUTED) or "") .. (few and ("%d / %d"):format(m.corpses, m.corpses + m.left) or ns.Short(m.corpses)) .. (few and "|r" or ""))
            r.cells[4]:SetText(few and S.Hex(S.FAINT) .. "-|r" or S.MoneyText(m.each or 0, true))
        end,
    })
    ui.side = K.SideHead(side, L.MB_PICK)
    ui.each = K.Lines(side.body, 1, 32)
    ui.barW = sw - 2 * S.INSET
    ui.bar = {}
    for i, c in ipairs({ S.GOLD, S.GOOD, AH }) do
        ui.bar[i] = K.Plain(side.body, "ARTWORK", c)
        ui.bar[i]:SetHeight(8)
    end
    ui.parts = K.Lines(side.body, 3, 32 + 21 + 14)
    ui.drops = K.Lines(side.body, 9, 32 + 21 + 14 + 3 * 21 + 6)
    return page
end

local function paint()
    local rows, sum = ns.MobView()
    local picked
    for _, m in ipairs(rows) do if m.npc == mobs.pick then picked = m end end
    if not picked then picked = rows[1]; mobs.pick = picked and picked.npc end
    ui.list:Paint(rows)
    if mobs.find ~= "" then ui.list.empty:Set(L.NOT_FOUND, "") else ui.list.empty:Set(L.MB_EMPTY, L.MB_EMPTY_SUB) end
    local best
    for _, m in ipairs(rows) do
        if (m.left or 0) <= 0 and m.each and (not best or m.each > best) then best = m.each end
    end
    local t = ui.tiles.tiles
    t[1]:Set(ns.Short(sum.corpses), sum.corpses > 0 and S.TEXT or S.MUTED)
    t[2]:Set(ns.Short(sum.kinds), sum.kinds > 0 and S.TEXT or S.MUTED)
    t[3]:Set(best and S.MoneyText(best, true) or "-", best and S.TEXT or S.MUTED)
    ui.side:Set(MOB_ICON, picked and picked.name)
    local x, all = 0, picked and picked.coins + picked.vendor + picked.est or 0
    for i, v in ipairs(picked and { picked.coins, picked.vendor, picked.est } or { 0, 0, 0 }) do
        local w = all > 0 and v / all * ui.barW or 0
        ui.bar[i]:SetShown(w >= 1)
        ui.bar[i]:ClearAllPoints()
        ui.bar[i]:SetPoint("TOPLEFT", x, -(32 + 21 + 2))
        ui.bar[i]:SetWidth(math.max(1, w))
        x = x + w
    end
    if not picked then ui.each:Set({}); ui.parts:Set({}); ui.drops:Set({}); return end
    local n = math.max(1, picked.corpses)
    local function each(v) return S.MoneyText(math.floor(v / n + 0.5), true) end
    local few = picked.left and picked.left > 0
    ui.each:Set({ { L.MB_ONE, few and S.Hex(S.FAINT) .. L.MB_MORE:format(picked.left) .. "|r" or S.MoneyText(picked.each or 0, true) } })
    ui.parts:Set({ { K.Legend({ { S.GOLD, L.MB_COINS } }), each(picked.coins) },
                   { K.Legend({ { S.GOOD, L.MB_VENDOR } }), each(picked.vendor) },
                   { K.Legend({ { AH, L.MB_AH } }), each(picked.est) } })
    local lines = ns.MobLines(picked)
    table.insert(lines, 1, { head = L.MB_DROPS })
    ui.drops:Set(lines)
end

ns.PlaceParts[2] = { build = build, paint = paint }
