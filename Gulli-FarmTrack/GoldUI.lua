-- The Gold tab: the ledger (what came in and went out, by reason, day by day) and what the
-- auction house sold, item by item. Built when the tab first shows; it only draws Ledger.lua.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local K = ns.Kit

local ICONS = "Interface\\Icons\\"
local AUCTION = "Interface\\Minimap\\Tracking\\Auctioneer"
local REASON_ICON = {
    i = { ah = AUCTION, loot = ns.GOLD_ICON, vendor = ICONS .. "INV_Misc_Coin_02", quest = ICONS .. "INV_Scroll_03",
          mail = ICONS .. "INV_Letter_15", other = ICONS .. "INV_Misc_Note_05" },
    o = { ah = AUCTION, trainer = ICONS .. "INV_Misc_Book_09", repair = ICONS .. "Trade_BlackSmithing",
          vendor = ICONS .. "INV_Misc_Bag_10", fees = ICONS .. "INV_Letter_15", flight = ICONS .. "Ability_Mount_Gryphon_01",
          other = ICONS .. "INV_Misc_Note_05" },
}
local OUT = S.WARN
local TILE_H, TOP = 58, 58 + S.GAP
local ROW = 29

local gold = { part = 1, period = 3, mine = false, sort = "total", asc = false, find = "" }
local ui

function ns.GoldState() return gold end

local function period() return ns.GOLD_PERIODS[gold.period] end

-- The sales as the page shows them.
function ns.SaleView()
    return ns.Sales({ period = period(), mine = gold.mine, find = gold.find, sort = gold.sort, asc = gold.asc })
end

function ns.SortSales(key)
    if gold.sort == key then gold.asc = not gold.asc else gold.sort, gold.asc = key, key == "name" end
    ns.Refresh()
end

-- What a day's price says beside the usual one: a line and its colour.
function ns.SaleWord(ratio)
    if not ratio then return nil end
    local p = math.floor(math.abs(ratio - 1) * 100 + 0.5)
    if p < 5 then return L.SL_SAME, S.TEXT end
    if ratio > 1 then return L.SL_UP:format(p), S.GOOD end
    return L.SL_DOWN:format(p), S.WARN
end

local function reasonRow(parent, i, color)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
    r.icon = S.IconBox(r, 20)
    r.icon:SetPoint("LEFT", 0, 1)
    r.value = S.Text(r, 13)
    r.value:SetPoint("TOPRIGHT", 0, -5)
    r.value:SetJustifyH("RIGHT")
    r.part = S.Text(r, 12, S.MUTED)
    r.part:SetPoint("TOPRIGHT", -112, -6)
    r.part:SetJustifyH("RIGHT")
    r.label = S.Text(r, 12)
    r.label:SetPoint("TOPLEFT", 28, -6)
    r.label:SetPoint("RIGHT", r.part, "LEFT", -6, 0)
    r.label:SetWordWrap(false)
    r.back = K.Plain(r, "BACKGROUND", { 1, 1, 1 }, 0.07)
    r.back:SetHeight(3)
    r.back:SetPoint("BOTTOMLEFT", 28, 2)
    r.back:SetPoint("BOTTOMRIGHT", 0, 2)
    r.bar = K.Plain(r, "ARTWORK", color)
    r.bar:SetHeight(3)
    r.bar:SetPoint("BOTTOMLEFT", 28, 2)
    return r
end

local function ledgerPage(p, width)
    local page = CreateFrame("Frame", nil, p)
    page:SetPoint("TOPLEFT", 0, -(TOP + K.ROW))
    page:SetPoint("BOTTOMRIGHT")
    local w = math.floor((width - S.GAP) / 2)
    local h = #ns.GOLD_OUT * ROW + 36 + S.INSET
    ui.sides = {}
    for i, side in ipairs({ { "i", L.SEC_IN, ns.GOLD_IN, S.GOOD }, { "o", L.SEC_OUT, ns.GOLD_OUT, OUT } }) do
        local card = S.Card(page, side[2])
        card:SetPoint("TOPLEFT", (i - 1) * (w + S.GAP), 0)
        card:SetSize(w, h)
        card.icons, card.rows, card.barW = REASON_ICON[side[1]], {}, w - 2 * S.INSET - 28
        card.prefix = side[1] == "i" and "GI_" or "GO_"
        for k = 1, #side[3] do card.rows[k] = reasonRow(card.body, k, side[4]) end
        card.empty = S.Note(card.body, 12)
        card.empty:SetPoint("TOPLEFT", 0, -2)
        card.empty:SetPoint("RIGHT")
        card.empty:SetText(L.G_EMPTY)
        ui.sides[i] = card
    end
    local days = S.Card(page, L.SEC_DAYS)
    days:SetPoint("TOPLEFT", 0, -(h + S.GAP))
    days:SetPoint("BOTTOMRIGHT")
    days.hint:SetText(K.Legend({ { S.GOOD, L.LEG_IN }, { OUT, L.LEG_OUT } }))
    ui.own = S.Text(days, 12, S.FAINT)
    ui.own:SetPoint("BOTTOMLEFT", S.INSET, 8)
    ui.own:SetPoint("RIGHT", -S.INSET, 0)
    ui.own:SetJustifyH("LEFT")
    ui.own:SetWordWrap(false)
    ui.days, ui.dayCard = {}, days
    ui.dayW = math.floor((width - 2 * S.INSET) / ns.GOLD_CHART)
    ui.mid = K.Plain(days.body, "BACKGROUND", S.MUTED, 0.4)
    ui.mid:SetHeight(1)
    for i = 1, ns.GOLD_CHART do
        local d = CreateFrame("Frame", nil, days.body)
        d:SetWidth(ui.dayW)
        d:SetPoint("TOPLEFT", (i - 1) * ui.dayW, 0)
        d:SetPoint("BOTTOM", 0, 14)
        d.pick = K.Plain(d, "BACKGROUND", S.FILL, 0.22)
        d.pick:SetAllPoints()
        d.up = K.Plain(d, "ARTWORK", S.GOOD)
        d.down = K.Plain(d, "ARTWORK", OUT)
        d.text = S.Text(d, 12, S.MUTED)
        d.text:SetPoint("BOTTOM", 0, 1)
        d:EnableMouse(true)
        d:SetScript("OnEnter", function(self)
            local x = self.day
            if not (x and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(("%02d.%02d"):format(x.day, x.month), S.GOLD[1], S.GOLD[2], S.GOLD[3])
            GameTooltip:AddDoubleLine(L.G_IN, S.MoneyText(x.income, true), 1, 1, 1)
            GameTooltip:AddDoubleLine(L.G_OUT, S.MoneyText(x.spent, true), 1, 1, 1)
            GameTooltip:Show()
        end)
        d:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        ui.days[i] = d
    end
    return page
end

local function paintLedger()
    local v = ns.GoldView(period(), gold.mine)
    for i, card in ipairs(ui.sides) do
        local rows = i == 1 and v.inRows or v.outRows
        for k, r in ipairs(card.rows) do
            local d = rows[k]
            r:SetShown(d ~= nil)
            if d then
                r.icon:SetIcon(card.icons[d.key])
                r.label:SetText(L[card.prefix .. d.key:upper()])
                r.part:SetText(math.floor(d.share * 100 + 0.5) .. "%")
                r.value:SetText(S.MoneyText(d.copper, true))
                r.bar:SetWidth(math.max(1, card.barW * d.share))
            end
        end
        card.empty:SetShown(#rows == 0)
    end
    ui.own:SetText(v.own > 0 and L.G_OWN:format(S.MoneyText(v.own, true)) or "")
    local list, most = ns.GoldDays(gold.mine), 1
    for _, d in ipairs(list) do most = math.max(most, d.income, d.spent) end
    local h = tonumber((ui.dayCard.body:GetHeight())) or 0
    local half = math.max(8, (h - 14 - 18) / 2)
    ui.mid:ClearAllPoints()
    ui.mid:SetPoint("LEFT", ui.dayCard.body, "TOPLEFT", 0, -half)
    ui.mid:SetPoint("RIGHT", ui.dayCard.body, "TOPRIGHT", 0, -half)
    for i, d in ipairs(ui.days) do
        local x = list[i]
        d.day = x
        d.pick:SetShown(i == #list)
        d.text:SetText(tostring(x.day))
        for _, side in ipairs({ { d.up, x.income, "BOTTOM", 1 }, { d.down, x.spent, "TOP", -1 } }) do
            local t = side[1]
            t:SetShown(side[2] > 0)
            t:ClearAllPoints()
            t:SetSize(ui.dayW * 0.44, math.max(1, side[2] / most * (half - 4)))
            t:SetPoint(side[3], d, "TOP", 0, -half + side[4])
        end
    end
    return v
end

local COLS = { { "name", "COL_ITEM" }, { "n", "COL_N", 60 }, { "each", "COL_EACH", 86 }, { "total", "COL_TOTAL", 92 },
               { "last", "COL_LAST", 82 } }

local function salesPage(p, width)
    local page = CreateFrame("Frame", nil, p)
    page:SetPoint("TOPLEFT", 0, -(TOP + K.ROW))
    page:SetPoint("BOTTOMRIGHT")
    local left, side, _, sw = K.Split(page, width, 0, nil, L.SEC_SOLD, L.SEC_ITEM)
    ui.find = K.Search(left, 170, L.SL_FIND, function(text)
        if gold.find ~= text then gold.find = text; ns.Refresh() end
    end)
    ui.find:SetPoint("TOPRIGHT", -S.INSET, -6)
    ui.sold = K.Table(left.body, COLS, {
        sort = function() return gold.sort, gold.asc end, onSort = function(key) ns.SortSales(key) end,
        picked = function(row) return gold.pick == row.name end,
        pick = function(row) gold.pick = row.name; ns.Refresh() end,
        make = function(r) K.ItemTip(r.icon, function() return r.item and r.item.id end) end,
        fill = function(r, row)
            r.icon:SetIcon(row.id and ns.ItemIcon(row.id) or ICONS .. "INV_Misc_Bag_10")
            r.name:SetText(K.ItemText(row.id, row.name))
            r.cells[2]:SetText(ns.Short(row.n))
            r.cells[3]:SetText(S.MoneyText(row.each, true))
            r.cells[4]:SetText(S.MoneyText(row.total, true))
            r.cells[5]:SetText(S.Hex(S.MUTED) .. K.Day(row.last) .. "|r")
        end,
    })
    ui.side = K.SideHead(side, L.SL_PICK)
    ui.facts = K.Lines(side.body, 4, 32)
    ui.curve = K.Curve(side.body, 14)
    ui.curveW, ui.curveH = sw - 2 * S.INSET, 74
    ui.curve:SetPoint("TOPLEFT", 0, -(32 + 4 * 21 + 4))
    ui.curve:SetSize(ui.curveW, ui.curveH)
    ui.first, ui.last = S.Text(side.body, 12, S.FAINT), S.Text(side.body, 12, S.FAINT)
    ui.first:SetPoint("TOPLEFT", ui.curve, "BOTTOMLEFT", 0, -2)
    ui.last:SetPoint("TOPRIGHT", ui.curve, "BOTTOMRIGHT", 0, -2)
    ui.now = K.Lines(side.body, 3, 32 + 4 * 21 + 4 + 74 + 24)
    ui.word = S.Note(side.body, 12)
    ui.word:SetPoint("TOPLEFT", 0, -(32 + 4 * 21 + 4 + 74 + 24 + 3 * 21 + 6))
    ui.word:SetPoint("RIGHT")
    return page
end

-- The side card of an item: { facts, now, word, wordColor }.
function ns.SaleCard(row)
    local out = { facts = { { L.SL_SOLD, ns.Short(row.n) }, { L.SL_USUAL, S.MoneyText(row.usual, true) },
                            { L.SL_BEST, S.MoneyText(row.best, true) }, { head = L.SL_DAYS } } }
    local price, net, ratio = ns.SaleNow(row)
    out.now = { { head = L.SL_NOW } }
    if price then
        out.now[2] = { L.SL_PRICE, S.MoneyText(price, true) }
        out.now[3] = { L.SL_HAND, S.MoneyText(net, true) }
        out.word, out.color = ns.SaleWord(ratio)
    else
        out.now[2] = { note = L.SL_NOPRICE }
    end
    return out
end

local function paintSales()
    local rows, sum = ns.SaleView()
    local picked
    for _, r in ipairs(rows) do if r.name == gold.pick then picked = r end end
    if not picked then picked = rows[1]; gold.pick = picked and picked.name end
    ui.sold:Paint(rows)
    if gold.find ~= "" then ui.sold.empty:Set(L.NOT_FOUND, "") else ui.sold.empty:Set(L.SL_EMPTY, L.SL_EMPTY_SUB) end
    ui.side:Set(picked and (picked.id and ns.ItemIcon(picked.id) or ICONS .. "INV_Misc_Bag_10"), picked and picked.name)
    local card = picked and ns.SaleCard(picked) or { facts = {}, now = {} }
    ui.facts:Set(card.facts)
    ui.now:Set(card.now)
    ui.word:SetText(card.word or "")
    local c = card.color or S.MUTED
    ui.word:SetTextColor(c[1], c[2], c[3], 1)
    ui.curve:SetShown(picked ~= nil)
    ui.first:SetText("")
    ui.last:SetText("")
    if picked then
        local values = {}
        for i = #picked.list, 1, -1 do values[#values + 1] = picked.list[i].each end
        ui.curve:Set(values, picked.usual, ui.curveW, ui.curveH)
        ui.last:SetText(K.Day(picked.list[1].t))
        if #picked.list > 1 then ui.first:SetText(K.Day(picked.list[math.min(#picked.list, 14)].t)) end
    end
    return sum
end

-- Shows a part, as a click on its tab does.
function ns.PickGoldPart(i) gold.part = i; if ui then ui.part:Select(i, true) end; ns.Refresh() end

function ns.BuildGold(body, width)
    local p = CreateFrame("Frame", nil, body)
    ui = { pages = {} }
    p.ui = ui
    ui.tiles = S.StatRow(p, { L.G_IN, L.G_OUT, L.G_NET }, TILE_H, { ns.GOLD_ICON, ICONS .. "INV_Misc_Coin_02", ICONS .. "INV_Misc_Coin_06" })
    ui.tiles:SetPoint("TOPLEFT")
    ui.tiles:SetPoint("TOPRIGHT")
    ui.tiles:Layout(width)
    ui.saleTiles = S.StatRow(p, { L.SL_NET, L.SL_CUT, L.SL_LOTS }, TILE_H, { ns.GOLD_ICON, AUCTION, ICONS .. "INV_Misc_Bag_10" })
    ui.saleTiles:SetPoint("TOPLEFT")
    ui.saleTiles:SetPoint("TOPRIGHT")
    ui.saleTiles:Layout(width)
    ui.part = S.Tabs(p, { L.GT_LEDGER, L.GT_SALES }, nil, function(i) gold.part = i; ns.Refresh() end, 28)
    ui.part.frame:ClearAllPoints()
    ui.part.frame:SetPoint("TOPLEFT", 0, -TOP)
    ui.mine = K.Mine(p, -TOP - 2, function() return gold.mine end, function(v) gold.mine = v; ns.Refresh() end)
    local labels = {}
    for i, k in ipairs(ns.GOLD_PERIODS) do labels[i] = L["GP_" .. k:upper()] end
    ui.period = S.Tabs(p, labels, nil, function(i) gold.period = i; ns.Refresh() end, 28)
    ui.period.frame:ClearAllPoints()
    ui.period.frame:SetPoint("RIGHT", ui.mine, "LEFT", -12, 0)
    ui.period:Select(gold.period, true)
    ui.width = width
    return p
end

function ns.PaintGold(p)
    if not ui then return end
    if not ui.pages[gold.part] then ui.pages[gold.part] = (gold.part == 1 and ledgerPage or salesPage)(p, ui.width) end
    for i = 1, 2 do if ui.pages[i] then ui.pages[i]:SetShown(i == gold.part) end end
    ui.tiles:SetShown(gold.part == 1)
    ui.saleTiles:SetShown(gold.part == 2)
    if gold.part == 1 then
        local v, t = paintLedger(), ui.tiles.tiles
        t[1]:Set(S.MoneyText(v.income, true), v.income > 0 and S.GOOD or S.MUTED)
        t[2]:Set(S.MoneyText(v.spent, true), v.spent > 0 and OUT or S.MUTED)
        t[3]:Set(K.Signed(v.net), v.net ~= 0 and S.TEXT or S.MUTED)
    else
        local sum, t = paintSales(), ui.saleTiles.tiles
        t[1]:Set(S.MoneyText(sum.net, true), sum.net > 0 and S.TEXT or S.MUTED)
        t[2]:Set(S.MoneyText(sum.cut, true), sum.cut > 0 and S.TEXT or S.MUTED)
        t[3]:Set(tostring(sum.lots), sum.lots > 0 and S.TEXT or S.MUTED)
    end
end
