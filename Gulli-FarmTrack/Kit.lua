-- The parts the window's pages share: a table with sortable heads, a search box, a drop-down
-- button, the lines of a side card, a chart of days. They only draw what a page gives them.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local K = {}
ns.Kit = K

local WHITE = "Interface\\Buttons\\WHITE8x8"
K.ROUND = "Interface\\AddOns\\Gulli-FarmTrack\\Media\\Round"
K.EST = S.GOLD
K.SOLO = "Interface\\Icons\\INV_Misc_Head_Human_01"
K.GROUP = "Interface\\Icons\\INV_Misc_GroupNeedMore"
K.ROW = 40 -- the control row with its gap: where a page's cards begin

function K.TipOn(b, text)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(type(text) == "function" and text() or text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- The game's own tooltip of the item get() gives.
function K.ItemTip(f, get)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local id = get()
        if not (id and GameTooltip and GameTooltip.SetItemByID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, id)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

function K.LeftWidth(width, share) return math.floor((width - S.GAP) * (share or 0.67)) end

function K.Plain(parent, layer, c, alpha)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(WHITE)
    t:SetVertexColor(c[1], c[2], c[3], alpha or 1)
    return t
end

-- The switch "This character" at the right end of a row, its words inside the page.
function K.Mine(parent, y, get, set)
    local s = S.SwitchLabel(parent, L.F_MINE, get, set)
    local w = math.min(170, math.ceil(s.label:GetStringWidth() or 0) + 4)
    s.label:SetWidth(w)
    s:SetPoint("TOPRIGHT", -w - 4, y)
    return s
end

-- "o Safe  o Auction": coloured dots with their words, so no colour stands alone.
function K.Legend(list)
    local out = {}
    for i, e in ipairs(list) do
        local c = e[1]
        out[i] = ("|T%s:8:8:0:0:16:16:0:16:0:16:%d:%d:%d|t %s"):format(K.ROUND, c[1] * 255, c[2] * 255, c[3] * 255, e[2])
    end
    return table.concat(out, "  ")
end

-- "+12g 30s", "-4g", or 0 as it is.
function K.Signed(copper)
    if copper == 0 then return S.MoneyText(0, true) end
    return S.Hex(copper < 0 and S.WARN or S.GOOD) .. (copper < 0 and "-" or "+") .. "|r" .. S.MoneyText(math.abs(copper), true)
end

-- "today", "yesterday" or the day.
function K.Day(at)
    if not (at and date) then return "" end
    local key = ns.DayKey(at)
    if key == ns.DayKey() then return L.TODAY end
    if key == ns.DayKey(time() - 86400) then return L.YESTERDAY end
    return date("%d.%m", at)
end

function K.ItemColor(id)
    local q = id and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    return S.QualityHex(type(q) == "number" and q or 1)
end
function K.ItemText(id, name) return K.ItemColor(id) .. (name or ns.ItemName(id) or "") .. "|r" end

-- A two way card row: the left card and the right one, from `top` down to the page's end.
function K.Split(p, width, top, share, leftTitle, rightTitle)
    local lw = K.LeftWidth(width, share)
    local a, b = S.Card(p, leftTitle), S.Card(p, rightTitle)
    a:SetPoint("TOPLEFT", 0, -top)
    a:SetPoint("BOTTOMLEFT")
    a:SetWidth(lw)
    b:SetPoint("TOPLEFT", lw + S.GAP, -top)
    b:SetPoint("BOTTOMRIGHT")
    return a, b, lw, width - lw - S.GAP
end

-- A search box; changed(text) after every letter.
function K.Search(parent, width, hint, changed)
    local e = S.Edit(parent, width, 26)
    e:SetJustifyH("LEFT")
    S.Placeholder(e, hint)
    e:SetScript("OnTextChanged", function(self) changed(self:GetText() or "") end)
    return e
end

-- A button that opens a list: items() for S.PickMenu, :SetValue(text) what is chosen.
function K.Drop(parent, width, items)
    local b = S.Button(parent, width, 28)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", 10, 0)
    b.text:SetPoint("RIGHT", -20, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    for i = 1, 4 do
        local t = K.Plain(b, "OVERLAY", S.MUTED)
        t:SetSize(9 - 2 * i, 1)
        t:SetPoint("RIGHT", -9 - i, 2 - i)
    end
    b:SetScript("OnClick", function(self) S.PickMenu(self, items(), width) end)
    function b:SetValue(text) self:SetText(text) end
    return b
end

-- A table: cols[1] = { key, label } takes the room left, the others { key, label, width }.
-- o.sort() gives the sorted key and whether it goes up, o.onSort(key) a click on a head,
-- o.make(r) adds a row's own parts, o.fill(r, item) its texts, o.pick(item) a click,
-- o.picked(item) whether it is the chosen one, o.right the room kept at the right edge.
function K.Table(parent, cols, o)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local right, height = o.right or 4, o.rowH or 44
    local head = CreateFrame("Frame", nil, f)
    head:SetHeight(22)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    f.heads = {}
    local at, x = {}, right + 10
    for i = #cols, 2, -1 do at[i] = x; x = x + cols[i][3] end
    local all = x
    for i, c in ipairs(cols) do
        local b = CreateFrame("Button", nil, head)
        b:SetHeight(22)
        b.text = S.Text(b, 12, S.GOLD_DIM)
        b.text:SetWordWrap(false)
        if i == 1 then
            b:SetPoint("LEFT", 2, 0)
            b:SetPoint("RIGHT", -all, 0)
            b.text:SetPoint("LEFT")
        else
            b:SetPoint("RIGHT", -at[i], 0)
            b:SetWidth(c[3])
            b.text:SetPoint("RIGHT")
            b.text:SetJustifyH("RIGHT")
        end
        b:SetScript("OnClick", function() o.onSort(c[1]) end)
        K.TipOn(b, L.TIP_SORT)
        f.heads[i] = b
    end
    f.list = S.VList(f, height, function(r)
        r.pick = K.Plain(r, "BACKGROUND", S.FILL, 0.34)
        r.pick:SetAllPoints()
        r.hit = CreateFrame("Button", nil, r)
        r.hit:SetAllPoints()
        r.hit:SetScript("OnClick", function() if r.item then o.pick(r.item) end end)
        r.icon = S.IconBox(r, 24)
        r.icon:SetPoint("LEFT", 4, 0)
        r.cells = {}
        for i = 2, #cols do
            local t = S.Text(r, 12)
            t:SetWidth(cols[i][3])
            t:SetJustifyH("RIGHT")
            t:SetWordWrap(false)
            t:SetPoint("RIGHT", -(at[i] - 10), 0)
            r.cells[i] = t
        end
        r.name = S.Text(r, 13)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", -(all - 4), 0)
        r.name:SetWordWrap(false)
        if o.make then o.make(r, function(i) return at[i] - 10 end) end
    end, function(r, item, i)
        r.item = item
        r.pick:SetShown(o.picked and o.picked(item) or false)
        o.fill(r, item, i)
    end)
    f.list:SetPoint("TOPLEFT", 0, -24)
    f.list:SetPoint("BOTTOMRIGHT")
    f.empty = S.Empty(f)
    function f:Paint(items)
        local key, asc = o.sort()
        for i, b in ipairs(self.heads) do
            local on = cols[i][1] == key
            b.text:SetText(L[cols[i][2]] .. (on and (asc and " ^" or " v") or ""))
            local c = on and S.TEXT or S.GOLD_DIM
            b.text:SetTextColor(c[1], c[2], c[3], 1)
        end
        self.list:SetData(items)
        self.empty:SetShown(#items == 0)
        self.list:SetShown(#items > 0)
        head:SetShown(#items > 0)
    end
    return f
end

-- The lines of a side card under each other: { label, value, tag }, { head = text },
-- { icon, id, label, value } for an item, { note = text } in grey. What has no room stays out.
local LINE = 21
function K.Lines(parent, n, top)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, -(top or 0))
    f:SetPoint("BOTTOMRIGHT")
    f.rows = {}
    for i = 1, n do
        local r = CreateFrame("Frame", nil, f)
        r:SetHeight(LINE)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * LINE)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * LINE)
        r.value = S.Text(r, 12)
        r.value:SetPoint("RIGHT")
        r.value:SetJustifyH("RIGHT")
        r.icon = S.IconBox(r, 16)
        r.icon:SetPoint("LEFT")
        r.label = S.Text(r, 12, S.MUTED)
        r.label:SetWordWrap(false)
        r.label:SetJustifyH("LEFT")
        r.mid = S.Text(r, 12)
        r.mid:SetJustifyH("RIGHT")
        r.mid:SetPoint("RIGHT", -78, 0)
        K.ItemTip(r, function() return r.id end)
        local enter = r:GetScript("OnEnter")
        r:SetScript("OnEnter", function(self, ...)
            if not self.tip then if enter then enter(self, ...) end return end
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        f.rows[i] = r
    end
    function f:Set(lines)
        local h = tonumber((self:GetHeight())) or 0
        local room = h > 0 and math.floor(h / LINE) or #self.rows
        for i, r in ipairs(self.rows) do
            local d = i <= room and lines[i] or nil
            r:SetShown(d ~= nil)
            if d then
                r.id, r.tip = d.id, d.tip
                r.mid:SetText(d.mid or "")
                r.icon:SetShown(d.icon ~= nil)
                if d.icon then r.icon:SetIcon(d.icon) end
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", d.icon and 22 or 0, 0)
                r.label:SetPoint("RIGHT", d.mid and r.mid or r.value, "LEFT", -6, 0)
                r.label:SetText(d.head and (S.Hex(S.GOLD_DIM) .. d.head .. "|r")
                    or d.note and (S.Hex(d.color or S.FAINT) .. d.note .. "|r") or d[1] or "")
                r.value:SetText((d[3] and (S.Hex(S.GOOD) .. d[3] .. "|r  ") or "") .. (d[2] or ""))
            end
        end
    end
    return f
end

-- A side card's head: the icon and the name of what is chosen, or a hint to choose.
function K.SideHead(card, hint)
    local h = { icon = S.IconBox(card.body, 24), name = S.Text(card.body, 14, S.GOLD, nil, "title"), note = S.Note(card.body, 12) }
    h.icon:SetPoint("TOPLEFT")
    h.name:SetPoint("LEFT", h.icon, "RIGHT", 8, 0)
    h.name:SetPoint("RIGHT", card.body, "RIGHT")
    h.name:SetWordWrap(false)
    h.note:SetPoint("TOPLEFT", 0, -4)
    h.note:SetPoint("RIGHT")
    h.note:SetText(hint)
    function h:Set(icon, name)
        self.icon:SetShown(name ~= nil)
        if icon then self.icon:SetIcon(icon) end
        self.name:SetText(name or "")
        self.note:SetShown(name == nil)
    end
    return h
end

-- A line of dots through values, with a dashed line at the usual value. values: { v, ... }.
function K.Curve(parent, n)
    local f = CreateFrame("Frame", nil, parent)
    f.dots, f.lines, f.dash = {}, {}, {}
    for i = 1, 12 do f.dash[i] = K.Plain(f, "BACKGROUND", S.MUTED, 0.5) end
    for i = 1, n do
        local d = f:CreateTexture(nil, "OVERLAY")
        d:SetTexture(K.ROUND)
        d:SetSize(7, 7)
        d:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        f.dots[i] = d
        if i > 1 and f.CreateLine then
            local l = f:CreateLine(nil, "ARTWORK")
            l:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.7)
            l:SetThickness(1.5)
            f.lines[i] = l
        end
    end
    function f:Set(values, usual, w, h)
        local from = math.max(1, #values - n + 1)
        local lo, hi = usual or math.huge, usual or 0
        for i = from, #values do lo, hi = math.min(lo, values[i]), math.max(hi, values[i]) end
        local span = hi > lo and hi - lo or 1
        local count = #values - from + 1
        local function spot(i)
            local v = values[from + i - 1]
            local x = count > 1 and 4 + (i - 1) / (count - 1) * (w - 8) or w / 2
            return x, 5 + (hi > lo and (v - lo) / span or 0.5) * (h - 10)
        end
        for i, d in ipairs(self.dots) do
            local on = i <= count
            d:SetShown(on)
            local l = self.lines[i]
            if l then l:SetShown(on) end
            if on then
                local x, y = spot(i)
                d:ClearAllPoints()
                d:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
                if l then
                    local px, py = spot(i - 1)
                    l:SetStartPoint("BOTTOMLEFT", self, px, py)
                    l:SetEndPoint("BOTTOMLEFT", self, x, y)
                end
            end
        end
        for i, t in ipairs(self.dash) do
            t:SetShown(usual ~= nil and count > 1)
            if usual then
                t:ClearAllPoints()
                t:SetSize(w / 24, 1)
                t:SetPoint("LEFT", self, "BOTTOMLEFT", (i - 1) * w / 12, 5 + (hi > lo and (usual - lo) / span or 0.5) * (h - 10))
            end
        end
    end
    return f
end

-- Takes something out of the saves with a notice that can put it back.
function K.Undo(saved, text, restore)
    if not (saved and S.Toast) then return end
    S.Toast({ key = "FarmTrack:undo", icon = "Interface\\AddOns\\Gulli-FarmTrack\\icon", title = text, text = "",
              seconds = 10, buttons = { { text = L.UNDO, onClick = function() restore(saved); ns.Refresh() end } } })
end
