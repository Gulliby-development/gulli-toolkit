-- The window: a database to look things up in, so as much as fits shows on one screen (owner's
-- request of 2026-11-29): the filters are drop-down lists on one row, the list is one-line rows
-- in two columns, everything else about a row is on the mouse and, for the chosen one, in the
-- strip under the list. It only shows what Core.lua worked out.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local TI = "Interface\\Icons\\"

local frame, tabs, search, countText
local drops = {}
local pages = {}
local current = 1
local find = ""

local LINE_H, STRIP_H = 20, 66           -- a line of the list; the chosen row's strip
local SRC_W = 104                         -- the source column of a cell
local MENU_ROW, MENU_ROWS = 24, 16        -- a drop-down list: a row's height, rows in a column
local MARK = { good = S.GOOD, wait = S.WARN, bad = S.BAD }
local WISH_ICON = TI .. "INV_Misc_Note_01"
local ACT_ICON = { map = TI .. "INV_Misc_Map_01", link = TI .. "INV_Misc_Book_09", wish = WISH_ICON }
local PAGE_ICON = { TI .. "INV_Scroll_03", TI .. "INV_BannerPVP_02", WISH_ICON }
local FILTER_ICON = { all = S.TAB.list, miss = TI .. "INV_Misc_QuestionMark", can = TI .. "INV_Misc_Coin_02" }
local BAND_COLOR = { open = S.GOOD, next = S.WARN, closed = S.FAINT }

local profP = {}        -- line, slot, selected (a recipe's spell)
local repP = {}         -- faction, line, selected (an item)
local wishP = {}        -- selected (a wish key)

local function colour(text, c) return S.Hex(c) .. text .. "|r" end
local function number(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    return (out:gsub("^ ", ""))
end
ns.Number = number

-- "Learned", "Needs skill 250", "Needs Honored"... with its colour and mark. A state always has
-- its word, never the colour alone.
function ns.StateText(state, arg)
    if state == "known" then return L.S_KNOWN, S.GOOD, MARK.good end
    if state == "have" then return L.S_HAVE, S.GOOD, MARK.good end
    if state == "alt" then return L.S_ALT:format(tostring(arg)), S.GOOD, MARK.good end
    if state == "can" then return L.S_CAN, S.WARN, MARK.wait end
    if state == "skill" then return L.S_SKILL:format(arg or 0), S.BAD, MARK.bad end
    if state == "rep" then
        return L.S_REP:format(ns.StandingName(type(arg) == "table" and arg.standing or 5)), S.BAD, MARK.bad
    end
    if state == "cost" then return L.S_COST, S.BAD, MARK.bad end
    if state == "noprof" then return L.S_NOPROF, S.FAINT end
    return L.S_HUNT, S.MUTED
end

-- "Trainer", a vendor's name, "Cenarion Circle, Honored"... for a recipe's source.
function ns.SourceText(src)
    if src.kind == "vendor" and src.who then return src.who end
    if src.kind == "rep" and src.faction then
        return ns.Standing(src.faction).name .. ", " .. ns.StandingName(src.standing)
    end
    return L["SRC_" .. src.kind:upper()]
end

-- A price: money, or an amount of a currency with its picture.
function ns.CostText(cost, cur)
    if not cost or cost <= 0 then return nil end
    if cur and cur > 0 then
        local c = ns.Currency(cur)
        if c.icon then return number(cost) .. " |T" .. c.icon .. ":14|t" end
        return number(cost) .. " " .. (c.name or L.CURRENCY)
    end
    return S.MoneyText(cost, true)
end

-- A small box over the window with a link to copy (Ctrl+C); the game cannot open a link.
local linkBox
function ns.ShowLink(url, title)
    if not url or not frame then return end
    local f = linkBox
    if not f then
        f = CreateFrame("Frame", nil, frame)
        linkBox = f
        f:SetSize(440, 104)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        if f.SetToplevel then f:SetToplevel(true) end
        f:EnableMouse(true)
        S.Box(f, S.SOLID, S.EDGE, S.R_LG)
        f.title = S.Text(f, 12, S.GOLD)
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetPoint("RIGHT", -44, 0)
        f.title:SetWordWrap(false)
        f.edit = S.Edit(f, 412, 28)
        f.edit:SetPoint("TOPLEFT", 14, -34)
        f.edit:SetPoint("RIGHT", -14, 0)
        f.edit:SetJustifyH("LEFT")
        f.hint = S.Text(f, 12, S.MUTED)
        f.hint:SetPoint("BOTTOMLEFT", 14, 12)
        f.hint:SetPoint("RIGHT", -14, 0)
        f.hint:SetWordWrap(false)
        f.hint:SetText(L.LINK_HINT)
        local function close() f:Hide() end
        local function whole(self) if self.HighlightText then self:HighlightText() end end
        f.close = S.Close(f, close)
        f.close:SetPoint("TOPRIGHT", -4, -2)
        f.edit:SetScript("OnEscapePressed", close)
        f.edit:SetScript("OnEnterPressed", close)
        f.edit:HookScript("OnTextChanged", function(self, user)
            if user and f.url then self:SetText(f.url); whole(self) end
        end)
        f.edit:HookScript("OnMouseUp", whole)
    end
    f.url = url
    f.title:SetText(title and (L.WOWHEAD .. " " .. S.DOT .. " " .. title) or L.WOWHEAD)
    f.edit:SetText(url)
    f:Show()
    if f.Raise then f:Raise() end
    if f.edit.SetFocus then f.edit:SetFocus() end
    if f.edit.HighlightText then f.edit:HighlightText() end
    return f
end

-- While the world map a click opened shows, the window (and the hub around it) lies under it.
local lowered
function ns.MapClosed()
    if not lowered then return end
    for _, e in ipairs(lowered) do e[1]:SetFrameStrata(e[2]) end
    lowered = nil
end
function ns.BehindMap()
    local map = _G.WorldMapFrame
    if lowered or not frame or not frame:IsShown() or not map then return end
    lowered = {}
    local f = frame
    while f and f ~= UIParent and #lowered < 6 do
        local strata = f:GetFrameStrata()
        lowered[#lowered + 1] = { f, type(strata) == "string" and strata or "DIALOG" }
        f:SetFrameStrata("LOW")
        f = f:GetParent()
    end
    if not rawget(ns, "mapHooked") and map.HookScript then
        ns.mapHooked = true
        map:HookScript("OnHide", ns.MapClosed)
        frame:HookScript("OnHide", ns.MapClosed)
    end
end


-- What a row is --------------------------------------------------------------------------------------
-- A view is one cell of the list: { recipe or entry, name, icon, src, num, numColor, dot, dim,
-- lineIcon, key, state, arg }.

local function recipeView(r, state, arg)
    state, arg = state or r.state, arg or r.arg
    local _, c, m = ns.StateText(state, arg)
    local src = ns.Source(r)
    local name = ns.RecipeName(r)
    if r.item > 0 then name = S.QualityHex(ns.ItemQuality(r.item)) .. name .. "|r" end
    local rank = ns.Rank(r.line)
    return { recipe = r, name = name, icon = ns.RecipeIcon(r),
             -- a cell has room for the faction alone; its standing is in the tooltip
             src = S.IconTag(ns.KIND_ICON[r.kind], 12) .. " "
                 .. ((src.kind == "rep" and src.faction) and ns.Standing(src.faction).name or ns.SourceText(src)),
             num = tostring(r.learn), numColor = rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or S.MUTED,
             dot = m and c or nil, dim = ns.GOT[state], lineIcon = ns.LINE_ICON[r.line],
             key = ns.WishKey(r), state = state, arg = arg }
end
local function entryView(e, state)
    state = state or e.state
    local _, c, m = ns.StateText(state, e)
    local r = e.spell > 0 and ns.bySpell[e.spell] or nil
    local src
    if r then
        src = ns.LineName(e.line) .. " " .. r.learn
    else
        src = L["KIND_" .. e.kind:upper()]
        if e.kind == "gear" and e.slot then src = L["SLOT_" .. e.slot:upper()] end
    end
    return { entry = e, name = S.QualityHex(ns.ItemQuality(e.item)) .. ns.ItemName(e.item) .. "|r",
             icon = ns.ItemIcon(e.item), src = src, num = ns.CostText(e.cost, e.cur) or "", numColor = S.TEXT,
             dot = m and c or nil, dim = ns.GOT[state], lineIcon = r and ns.LINE_ICON[e.line] or nil,
             key = ns.WishKey(e), state = state }
end

-- Everything about a view, as lines { label, value, colour }, its place on the map and its reagents.
local function recipeFacts(r, state, arg)
    local src = ns.Source(r)
    local rank = ns.Rank(r.line)
    local out = {
        { L.F_PROF, ns.LineName(r.line) },
        { L.F_LEARN, rank > 0 and L.F_OF_YOURS:format(r.learn, rank) or tostring(r.learn),
          rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or nil },
        { L.F_SLOT, L["SLOT_" .. r.slot:upper()] },
        { L.F_SOURCE, L["SRC_" .. r.kind:upper()] },
    }
    local spot
    if src.kind == "rep" and src.faction then
        local st = ns.Standing(src.faction)
        out[#out + 1] = { L.F_FACTION, st.name .. ", " .. ns.StandingName(src.standing),
                          st.reaction >= src.standing and S.GOOD or S.BAD }
    end
    if src.who then
        spot = ns.Spot(src.npc)
        local where = spot and spot.zone and (src.who .. ", " .. spot.zone) or src.who
        if (src.more or 0) > 0 then where = where .. " " .. L.AND_MORE:format(src.more) end
        out[#out + 1] = { L.F_WHO, where }
    end
    local cost = ns.CostText(src.cost, src.cur)
    if cost then
        local c
        if src.cur and src.cur > 0 then
            local have = ns.Currency(src.cur).have
            cost = L.F_OF_YOURS:format(cost, ns.Number(have))
            c = have >= src.cost and S.GOOD or S.BAD
        end
        out[#out + 1] = { L.F_COST, cost, c }
    end
    local text, c = ns.StateText(state, arg)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, r.reagents
end

local function entryFacts(e, state)
    local st = ns.Standing(e.faction)
    local out = {
        { L.F_FACTION, st.name .. ", " .. ns.StandingName(e.standing),
          st.reaction >= e.standing and S.GOOD or S.BAD },
    }
    local cost = ns.CostText(e.cost, e.cur)
    if cost then
        local have = e.cur > 0 and ns.Currency(e.cur).have or nil
        out[#out + 1] = { L.F_COST, have and L.F_OF_YOURS:format(cost, ns.Number(have)) or cost,
                          have and (have >= e.cost and S.GOOD or S.BAD) or nil }
    end
    local spot = ns.Spot(e.npc)
    if spot and spot.who ~= "" then
        out[#out + 1] = { L.F_WHO, spot.zone and (spot.who .. ", " .. spot.zone) or spot.who }
    end
    local r = e.spell > 0 and ns.bySpell[e.spell] or nil
    if r then
        local rank = ns.Rank(r.line)
        out[#out + 1] = { L.F_TEACHES, ns.RecipeName(r) }
        out[#out + 1] = { ns.LineName(r.line), rank > 0 and L.F_OF_YOURS:format(r.learn, rank) or tostring(r.learn),
                          rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or nil }
    else
        out[#out + 1] = { L.F_SOURCE, L["KIND_" .. e.kind:upper()] }
    end
    local text, c = ns.StateText(state, e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, r and r.reagents or {}
end

local function factsOf(v)
    if v.recipe then return recipeFacts(v.recipe, v.state, v.arg) end
    return entryFacts(v.entry, v.state)
end
ns.FactsOf = factsOf

-- Tooltips ----------------------------------------------------------------------------------------
-- A row shows the game's own tooltip of its item (an enchant: of its spell) and under it all we
-- know: the profession and its skill levels, where it comes from, the price and the reagents.

local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function showTip(self)
    local v = rawget(self, "tipOf")
    if not (GameTooltip and v) then return end
    GameTooltip:SetOwner(self, rawget(self, "tipAnchor") or "ANCHOR_RIGHT")
    local r, e = v.recipe, v.entry
    local item = (e and e.item) or (r and r.item > 0 and r.item) or nil
    if item and GameTooltip.SetItemByID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item) then
        GameTooltip:SetItemByID(item)
    elseif r and item == nil and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(r.spell)
    else
        GameTooltip:AddLine(v.name or "...", 1, 1, 1)
    end
    local m = S.MUTED
    GameTooltip:AddLine(" ")
    local facts, _, reagents = factsOf(v)
    for _, f in ipairs(facts) do
        local c = f[3] or S.TEXT
        GameTooltip:AddDoubleLine(f[1], f[2], m[1], m[2], m[3], c[1], c[2], c[3])
    end
    r = r or (e and e.spell > 0 and ns.bySpell[e.spell]) or nil
    if r and r.yellow > 0 and r.grey > 0 then
        local line = ns.SkillLines(r)[2]
        if line then GameTooltip:AddDoubleLine(line[1], line[2], m[1], m[2], m[3], 1, 1, 1) end
    end
    if #reagents > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.REAGENTS, S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3])
        for _, mat in ipairs(reagents) do
            local have = C_Item.GetItemCount and C_Item.GetItemCount(mat[1], true) or 0
            local c = have >= mat[2] and S.GOOD or S.TEXT
            GameTooltip:AddDoubleLine(S.IconTag(ns.ItemIcon(mat[1]), 14) .. " " .. ns.ItemName(mat[1]),
                have .. "/" .. mat[2], 1, 1, 1, c[1], c[2], c[3])
        end
    end
    GameTooltip:Show()
end
local function tipOn(f, v, anchor)
    rawset(f, "tipOf", v)
    rawset(f, "tipAnchor", anchor)
    if not rawget(f, "tipSet") then
        rawset(f, "tipSet", true)
        f:HookScript("OnEnter", showTip)
        f:HookScript("OnLeave", hideTip)
    end
end
local function textTip(f)
    f:HookScript("OnEnter", function(self)
        local t = rawget(self, "tip")
        if not (GameTooltip and t) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t, 1, 1, 1, true)
        if rawget(self, "tip2") then GameTooltip:AddLine(self.tip2, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    f:HookScript("OnLeave", hideTip)
end

-- Drop-down lists -------------------------------------------------------------------------------------
-- One menu for every filter: a frame of UIParent over everything (the hub is a toplevel window
-- whose level climbs, so a child of the window would end up under its cards). A long list
-- (the slots, the factions) breaks into columns, so it never scrolls.

local menu, openMenu
local function closeMenu() if menu and menu:IsShown() then menu:Hide() end end

local function menuRow(m)
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(MENU_ROW)
    S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT", 6, 0)
    r.right = S.Text(r, 12, S.FAINT)
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if not self.it or self.it.head then return end
        if not self.it.on then S.Fill(self, S.RAISED_HOVER) end
        if self.it.tip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.it.tip, 1, 1, 1, true)
            GameTooltip:Show()
            if GameTooltip.SetFrameStrata then GameTooltip:SetFrameStrata("TOOLTIP") end
            if GameTooltip.Raise then GameTooltip:Raise() end
        end
    end)
    r:SetScript("OnLeave", function(self)
        hideTip()
        if self.it and not self.it.head and not self.it.on then S.Fill(self, S.CLEAR) end
    end)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    -- a right-click does the row's second thing (a faction's star) and keeps the list open
    r:SetScript("OnClick", function(self, button)
        local it = self.it
        if not it or it.head then return end
        if button == "RightButton" then
            if it.alt then
                local owner = m.owner
                it.alt()
                if owner and m:IsShown() then m.owner = nil; openMenu(owner, owner.items()) end
            end
            return
        end
        m:Hide()
        if it.pick then it.pick() end
    end)
    return r
end

-- items: { { text, right, icon, on, tip, pick } or { head = text } }.
function openMenu(owner, items)
    if menu and menu:IsShown() and menu.owner == owner then menu:Hide(); return end
    local m = menu
    if not m then
        m = CreateFrame("Frame", nil, UIParent)
        menu = m
        m:SetFrameStrata("TOOLTIP")
        m:EnableMouse(true)
        S.Box(m, S.SOLID, S.EDGE, S.R_MD)
        m.catch = CreateFrame("Button", nil, UIParent)
        m.catch:SetFrameStrata("TOOLTIP")
        m.catch:SetAllPoints(UIParent)
        m.catch:SetScript("OnClick", function() m:Hide() end)
        m.catch:Hide()
        m:SetScript("OnHide", function(self) self.catch:Hide(); self.owner = nil end)
        m.rows = {}
    end
    m.owner = owner
    local a, b = owner:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(a) == "number" and type(b) == "number" and b > 0 then m:SetScale(a / b) end
    m.catch:SetFrameLevel(1)
    m:SetFrameLevel(10)
    local cols = math.max(1, math.ceil(#items / MENU_ROWS))
    local per = math.ceil(#items / cols)
    local w = math.max(owner:GetWidth(), rawget(owner, "menuW") or 180)
    for i, it in ipairs(items) do
        local r = m.rows[i]
        if not r then
            r = menuRow(m)
            m.rows[i] = r
        end
        local col, row = math.floor((i - 1) / per), (i - 1) % per
        r.it = it
        r:SetWidth(w - 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3 + col * w, -3 - row * MENU_ROW)
        local head = it.head ~= nil
        r.icon:SetShown(not head and it.icon ~= nil)
        if it.icon then r.icon:SetIcon(it.icon) end
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", (head or not it.icon) and 8 or 28, 0)
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        S.SetFont(r.text, 12, nil, head and "bold" or "body")
        r.text:SetText(head and S.Upper(it.head) or it.text)
        r.text:SetTextColor(unpack((head and S.GOLD_DIM) or (it.on and S.Accent()) or S.TEXT))
        r.right:SetText(it.right or "")
        S.Fill(r, it.on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        r:Show()
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(cols * w, math.min(per, #items) * MENU_ROW + 6)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
    m.catch:Show()
    m:Show()
    return m
end
ns.OpenMenu, ns.CloseMenu = openMenu, closeMenu

-- The button of a drop-down list: an icon, the chosen value and a small arrow drawn from bars
-- (the game's fonts have no arrow sign). items() gives the list when it opens.
local function dropdown(parent, width, tip, items)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 28)
    S.Box(b, S.INPUT, S.LINE, S.R_MD)
    b.icon = S.IconBox(b, 18)
    b.icon:SetPoint("LEFT", 6, 0)
    b.arrow = CreateFrame("Frame", nil, b)
    b.arrow:SetSize(9, 5)
    b.arrow:SetPoint("RIGHT", -8, -1)
    local c = S.MUTED
    for i, width in ipairs({ 9, 7, 5, 3, 1 }) do
        local t = b.arrow:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetVertexColor(c[1], c[2], c[3], 1)
        t:SetSize(width, 1)
        t:SetPoint("TOP", 0, 1 - i)
    end
    b.text = S.Text(b, 12)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.text:SetPoint("RIGHT", b.arrow, "LEFT", -5, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.items = items
    b.tip = tip
    b:SetScript("OnClick", function(self) hideTip(); openMenu(self, self.items()) end)
    b:SetScript("OnEnter", function(self) S.SetBorder(self, S.Accent()) end)
    b:SetScript("OnLeave", function(self) S.SetBorder(self, S.LINE) end)
    textTip(b)
    function b:Set(text, icon)
        self.text:SetText(text)
        self.icon:SetIcon(icon)
        self.tip2 = text
    end
    return b
end

-- The list ------------------------------------------------------------------------------------------
-- One-line rows in two columns, like a loot table. Only the lines in view have frames: the list
-- holds hundreds of recipes, and the wheel or the bar moves which of them those frames show.

local function buildCell(line, P)
    local c = CreateFrame("Button", nil, line)
    S.Box(c, S.CLEAR, S.CLEAR, S.R_SM)
    c.icon = S.IconBox(c, 16)
    c.icon:SetPoint("LEFT", 3, 0)
    c.wish = c:CreateTexture(nil, "OVERLAY")
    c.wish:SetTexture(WISH_ICON)
    c.wish:SetSize(10, 10)
    c.wish:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", 4, -2)
    c.dot = c:CreateTexture(nil, "OVERLAY")
    c.dot:SetTexture(S.ROUND)
    c.dot:SetSize(8, 8)
    c.dot:SetPoint("RIGHT", -5, 0)
    c.num = S.Text(c, 12, S.MUTED)
    c.num:SetPoint("RIGHT", -18, 0)
    c.num:SetWidth(P.numW)
    c.num:SetJustifyH("RIGHT")
    c.num:SetWordWrap(false)
    c.src = S.Text(c, 12, S.MUTED)
    c.src:SetPoint("RIGHT", c.num, "LEFT", -6, 0)
    c.src:SetWidth(P.srcW or SRC_W)
    c.src:SetJustifyH("LEFT")
    c.src:SetWordWrap(false)
    c.prof = c:CreateTexture(nil, "ARTWORK")
    c.prof:SetSize(14, 14)
    c.prof:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.prof:SetPoint("RIGHT", c.src, "LEFT", -4, 0)
    c.name = S.Text(c, 12)
    c.name:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c:SetScript("OnEnter", function(self)
        if self.view and self.view.key ~= P.selected then S.Fill(self, S.RAISED_HOVER) end
    end)
    c:SetScript("OnLeave", function(self)
        if self.view and self.view.key ~= P.selected then S.Fill(self, S.CLEAR) end
    end)
    c:SetScript("OnClick", function(self)
        if self.view then P.selected = self.view.key; ns.Refresh() end
    end)
    return c
end

local function fillCell(c, v, P)
    c.view = v
    c:SetShown(v ~= nil)
    if not v then return end
    S.Fill(c, v.key == P.selected and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
    tipOn(c, v)
    c.icon:SetIcon(v.icon)
    c.icon:SetAlpha(v.dim and 0.55 or 1)
    c.wish:SetShown(ns.Wished(v.recipe or v.entry))
    c.dot:SetShown(v.dot ~= nil)
    if v.dot then c.dot:SetVertexColor(v.dot[1], v.dot[2], v.dot[3], 1) end
    c.num:SetText(v.num)
    c.num:SetTextColor(unpack(v.numColor or S.MUTED))
    c.src:SetText(v.src)
    local prof = P.showProf and v.lineIcon or nil
    c.prof:SetShown(prof ~= nil)
    if prof then c.prof:SetTexture(prof) end
    c.name:SetPoint("RIGHT", prof and c.prof or c.src, "LEFT", -5, 0)
    c.name:SetText(v.name)
    c.name:SetAlpha(v.dim and 0.7 or 1)
end

local function buildLine(g, P, i)
    local f = CreateFrame("Frame", nil, g)
    f:SetHeight(LINE_H)
    f:SetPoint("TOPLEFT", 0, -(i - 1) * LINE_H)
    f:SetPoint("TOPRIGHT", -10, -(i - 1) * LINE_H)
    f.rule = S.Divider(f)
    f.rule:SetPoint("BOTTOMLEFT")
    f.rule:SetPoint("BOTTOMRIGHT")
    f.rule:SetHeight(1)
    f.head = S.Text(f, 12, S.GOLD_DIM, nil, "bold")
    f.head:SetPoint("LEFT", 6, 0)
    f.head:SetJustifyH("LEFT")
    f.head:SetWordWrap(false)
    f.band = S.Text(f, 12, S.MUTED)
    f.band:SetPoint("RIGHT", -8, 0)
    f.band:SetJustifyH("RIGHT")
    f.band:SetWordWrap(false)
    f.head:SetPoint("RIGHT", f.band, "LEFT", -8, 0)
    f.cells = { buildCell(f, P), buildCell(f, P) }
    f.cells[1]:SetPoint("TOPLEFT", 0, 0)
    f.cells[1]:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 1)
    f.cells[2]:SetPoint("TOPLEFT", f, "TOP", 4, 0)
    f.cells[2]:SetPoint("BOTTOMRIGHT", 0, 1)
    return f
end

local function buildGrid(parent, P)
    local g = CreateFrame("Frame", nil, parent)
    g.lines, g.slots, g.offset = {}, {}, 0
    g.mid = S.Divider(g)
    g.mid:SetWidth(1)
    g.mid:SetPoint("TOP", -5, 0)
    g.mid:SetPoint("BOTTOM", -5, 0)
    local bar = CreateFrame("Slider", nil, g)
    bar:SetWidth(6)
    bar:SetPoint("TOPRIGHT")
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetOrientation("VERTICAL")
    S.Box(bar, { 1, 1, 1, 0.03 }, S.CLEAR, 3)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(1, 1, 1, 0.22)
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    g.bar = bar
    -- how many lines fit
    function g:Rows()
        local h = self:GetHeight()
        if type(h) ~= "number" or h < LINE_H then h = 400 end
        return math.max(1, math.floor(h / LINE_H))
    end
    function g:Paint()
        local n = self:Rows()
        for i = 1, n do
            local f = self.slots[i]
            if not f then
                f = buildLine(self, P, i)
                self.slots[i] = f
            end
            local line = self.lines[self.offset + i]
            f:SetShown(line ~= nil)
            if line then
                local plain = line.head == nil
                f.head:SetShown(not plain)
                f.band:SetShown(not plain)
                fillCell(f.cells[1], plain and line[1] or nil, P)
                fillCell(f.cells[2], plain and line[2] or nil, P)
                if not plain then
                    f.head:SetText(line.head)
                    f.head:SetTextColor(unpack(line.here and S.Accent() or S.GOLD_DIM))
                    f.band:SetText(line.band or "")
                    f.band:SetTextColor(unpack(line.bandColor or S.MUTED))
                end
            end
        end
        for i = n + 1, #self.slots do self.slots[i]:Hide() end
    end
    function g:Scroll(to)
        local max = math.max(0, #self.lines - self:Rows())
        to = math.max(0, math.min(max, math.floor(to + 0.5)))
        bar:SetMinMaxValues(0, max)
        bar:SetShown(max > 0)
        if max > 0 then thumb:SetHeight(math.max(24, math.floor(self:Rows() * LINE_H * self:Rows() / #self.lines))) end
        if to ~= self.offset or self.dirty then
            self.offset, self.dirty = to, nil
            self:Paint()
        end
        if bar:GetValue() ~= to then bar:SetValue(to) end
    end
    -- views: the cells in order, with { head = text, band, bandColor, here } lines between them.
    function g:SetData(views, keep)
        local lines, open = {}, nil
        for _, v in ipairs(views) do
            if v.head then
                lines[#lines + 1] = v
                open = nil
            elseif open then
                open[2] = v
                open = nil
            else
                open = { v }
                lines[#lines + 1] = open
            end
        end
        self.lines, self.dirty = lines, true
        self:Scroll(keep and self.offset or 0)
    end
    bar:SetScript("OnValueChanged", function(_, v)
        if type(v) == "number" and math.floor(v + 0.5) ~= g.offset then g:Scroll(v) end
    end)
    g:EnableMouseWheel(true)
    g:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * 3) end)
    g:SetScript("OnSizeChanged", function(self)
        if #self.lines > 0 then self.dirty = true; self:Scroll(self.offset) end
    end)
    return g
end

-- The chosen row's strip ---------------------------------------------------------------------------

local function iconButton(parent, text, icon, width)
    local b = S.Button(parent, width, 28)
    S.SetButtonIcon(b, icon)
    b:SetText(text)
    return b
end

local function buildStrip(parent, P)
    local d = S.Card(parent)
    d:SetHeight(STRIP_H)
    d.icon = S.IconBox(d, 36)
    d.icon:SetPoint("TOPLEFT", 10, -7)
    d.tip = CreateFrame("Frame", nil, d)
    d.tip:SetPoint("TOPLEFT", d.icon)
    d.tip:SetPoint("BOTTOMRIGHT", d.icon)
    d.tip:EnableMouse(true)
    d.link = iconButton(d, L.WOWHEAD, ACT_ICON.link, 112)
    d.link:SetPoint("TOPRIGHT", -8, -5)
    d.want = iconButton(d, L.WANT, ACT_ICON.wish, 112)
    d.want:SetPoint("RIGHT", d.link, "LEFT", -6, 0)
    d.map = iconButton(d, L.SHOW_MAP, ACT_ICON.map, 150)
    d.map:SetPoint("RIGHT", d.want, "LEFT", -6, 0)
    d.name = S.Text(d, 13, S.GOLD)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
    d.name:SetPoint("RIGHT", d.map, "LEFT", -10, 0)
    d.name:SetJustifyH("LEFT")
    d.name:SetWordWrap(false)
    -- the facts and the reagents: one line each, whole in the tooltip when they are cut
    d.factsBox = CreateFrame("Frame", nil, d)
    d.factsBox:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -22)
    d.factsBox:SetPoint("RIGHT", -10, 0)
    d.factsBox:SetHeight(34)
    d.factsBox:EnableMouse(true)
    d.facts = S.Text(d.factsBox, 12, S.MUTED)
    d.facts:SetPoint("TOPLEFT")
    d.facts:SetPoint("RIGHT")
    d.facts:SetJustifyH("LEFT")
    d.facts:SetWordWrap(false)
    d.mats = S.Text(d.factsBox, 12, S.TEXT)
    d.mats:SetPoint("TOPLEFT", 0, -17)
    d.mats:SetPoint("RIGHT")
    d.mats:SetJustifyH("LEFT")
    d.mats:SetWordWrap(false)
    d.map:SetScript("OnClick", function()
        if d.spot then ns.SetPin(d.spot, true) end
    end)
    d.want:SetScript("OnClick", function()
        local x = d.shown and (d.shown.recipe or d.shown.entry)
        if x then ns.SetWish(x, not ns.Wished(x)) end
    end)
    d.link:SetScript("OnClick", function()
        local v = d.shown
        if not v then return end
        if v.entry then ns.ShowLink(ns.WowheadURL("item", v.entry.item), ns.ItemName(v.entry.item))
        else ns.ShowLink(ns.WowheadURL("spell", v.recipe.spell), ns.RecipeName(v.recipe)) end
    end)
    d.pick = S.Text(d, 12, S.MUTED)
    d.pick:SetPoint("LEFT", 14, 0)
    d.pick:SetPoint("RIGHT", -14, 0)
    d.pick:SetJustifyH("LEFT")
    d.pick:SetText(colour(L.PICK, S.TEXT) .. S.DOT .. L.PICK_SUB)
    P.strip = d
    return d
end

local function paintStrip(P, v)
    local d = P.strip
    d.shown = v
    local on = v ~= nil
    d.pick:SetShown(not on)
    for _, x in ipairs({ d.icon, d.name, d.map, d.want, d.link, d.tip, d.factsBox }) do x:SetShown(on) end
    if not on then return end
    d.icon:SetIcon(v.icon)
    d.name:SetText(v.name)
    tipOn(d.tip, v, "ANCHOR_TOPLEFT")
    tipOn(d.factsBox, v, "ANCHOR_TOPLEFT")
    local facts, spot, reagents = factsOf(v)
    local parts = {}
    for i, f in ipairs(facts) do
        parts[i] = f[1] .. ": " .. colour(f[2], f[3] or S.TEXT)
    end
    d.facts:SetText(table.concat(parts, S.DOT))
    local mats = {}
    for i, m in ipairs(reagents) do
        local have = C_Item.GetItemCount and C_Item.GetItemCount(m[1], true) or 0
        mats[i] = S.IconTag(ns.ItemIcon(m[1]), 14) .. " " .. ns.ItemName(m[1]) .. " "
            .. colour(have .. "/" .. m[2], have >= m[2] and S.GOOD or S.MUTED)
    end
    d.mats:SetText(table.concat(mats, "   "))
    d.spot = spot
    d.map:SetEnabled(spot ~= nil)
    d.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
    d.want:SetText(ns.Wished(v.recipe or v.entry) and L.WANTED or L.WANT)
end

-- Shows the cells and the strip of the chosen one. keep: the list stays where it was scrolled to.
local function paintList(P, views)
    local byKey, any = {}, false
    for _, v in ipairs(views) do
        if v.key then
            byKey[v.key] = v
            any = true
        end
    end
    if not byKey[P.selected] then P.selected = nil end
    local sig = P.sig and P.sig() or ""
    P.views = views
    P.grid:SetData(views, sig == P.lastSig)
    P.lastSig = sig
    P.empty:SetShown(not any)
    paintStrip(P, byKey[P.selected])
end

-- A page: the list in a card and the strip under it.
local function listPage(body, P, numW, srcW, emptyTitle, emptySub)
    local p = CreateFrame("Frame", nil, body)
    P.numW, P.srcW = numW, srcW
    local d = buildStrip(p, P)
    d:SetPoint("BOTTOMLEFT")
    d:SetPoint("BOTTOMRIGHT")
    local c = S.Card(p)
    c:SetPoint("TOPLEFT")
    c:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT", 0, S.GAP)
    P.grid = buildGrid(c, P)
    P.grid:SetPoint("TOPLEFT", 4, -4)
    P.grid:SetPoint("BOTTOMRIGHT", -4, 4)
    P.empty = S.Empty(c)
    P.empty:Set(emptyTitle, emptySub)
    P.card = c
    return p
end

-- The professions ---------------------------------------------------------------------------------

local ALL = 0   -- every profession at once

local function lineLabel(line)
    if line == ALL then return L.PROF_ALL, S.TAB.list end
    return ns.LineName(line), ns.LINE_ICON[line]
end

local function paintProfessions()
    local profs = ns.Professions()
    if not profP.line then
        for _, line in ipairs(ns.Data.lines) do
            if profs[line] then profP.line = profP.line or line end
        end
        profP.line = profP.line or ALL
    end
    profP.showProf = profP.line == ALL
    local opts = { slot = profP.slot, filter = ns.db.filter, find = find }
    local rows, slots, total = ns.Recipes(profP.line, opts)
    if profP.slot and not slots[profP.slot] then
        -- the chosen slot has nothing under this filter: back to every slot
        profP.slot = nil
        opts.slot = nil
        rows, slots, total = ns.Recipes(profP.line, opts)
    end
    profP.slots, profP.total = ns.SlotList(slots), total
    local views = {}
    for i, r in ipairs(rows) do views[i] = recipeView(r) end
    paintList(profP, views)
    drops[1]:Set(lineLabel(profP.line))
    drops[1].menuW = nil
    drops[2]:Set(profP.slot and L["SLOT_" .. profP.slot:upper()] or L.SLOT_ALL,
                 profP.slot and ns.SLOT_ICON[profP.slot] or S.TAB.list)
    drops[2]:Show()
    countText:SetText(L.COUNT:format(#rows))
end
profP.sig = function() return table.concat({ profP.line or "", profP.slot or "", ns.db.filter, find }, "|") end

local function professionItems()
    local profs = ns.Professions()
    local items = { { text = L.PROF_ALL, icon = S.TAB.list, on = profP.line == ALL,
                      pick = function() ns.PickLine(ALL) end } }
    for _, line in ipairs(ns.Data.lines) do
        local own = profs[line]
        items[#items + 1] = { text = ns.LineName(line), icon = ns.LINE_ICON[line], on = profP.line == line,
                              right = own and colour(tostring(own[1]), S.TEXT) or tostring(#(ns.lineRows[line] or {})),
                              tip = own and L.TIP_SKILL:format(own[1], own[2]) or L.S_NOPROF,
                              pick = function() ns.PickLine(line) end }
    end
    return items
end

local function slotItems()
    local items = { { text = L.SLOT_ALL, icon = S.TAB.list, on = profP.slot == nil, right = tostring(profP.total or 0),
                      pick = function() ns.PickSlot(nil) end } }
    for _, s in ipairs(profP.slots or {}) do
        items[#items + 1] = { text = L["SLOT_" .. s.key:upper()], icon = ns.SLOT_ICON[s.key], on = profP.slot == s.key,
                              right = tostring(s.count), pick = function() ns.PickSlot(s.key) end }
    end
    return items
end

local function filterItems()
    local items = {}
    for i, key in ipairs(ns.FILTERS) do
        items[i] = { text = L["FILTER_" .. key:upper()], icon = FILTER_ICON[key], on = ns.db.filter == key,
                     tip = L["FILTER_" .. key:upper() .. "_TIP"], pick = function() ns.SetPref("filter", key) end }
    end
    return items
end

-- The reputations -----------------------------------------------------------------------------------

local OTHER_ICON = TI .. "INV_Misc_Bag_10"
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"   -- the game's star mark: a favourite
local function repLineLabel(line)
    if line == nil then return L.STRIP_ALL, S.TAB.list end
    if line == 0 then return L.STRIP_OTHER, OTHER_ICON end
    return ns.LineName(line), ns.LINE_ICON[line]
end

local function paintReputations()
    local factions = ns.Factions()
    local has = false
    for _, f in ipairs(factions) do if f.id == repP.faction then has = true end end
    if not has then
        repP.faction, repP.line = factions[1] and factions[1].id or nil, nil
    end
    local views, shown = {}, 0
    local profs = {}
    if repP.faction then
        local rows
        rows, profs, shown = ns.Ladder(repP.faction, { filter = ns.db.filter, find = find, line = repP.line })
        if repP.line and shown == 0 then
            repP.line = nil
            rows, profs, shown = ns.Ladder(repP.faction, { filter = ns.db.filter, find = find })
        end
        local st = ns.Standing(repP.faction)
        for _, it in ipairs(rows) do
            if it.head then
                local band = (it.band == "open" and L.BAND_OPEN) or (it.band == "next" and L.BAND_NEXT:format(number(it.need)))
                    or L.BAND_CLOSED:format(number(it.need))
                views[#views + 1] = { head = S.Upper(ns.StandingName(it.head)) .. "  " .. colour(it.count, S.FAINT),
                                      band = band, bandColor = BAND_COLOR[it.band] }
            elseif it.here then
                local to = ns.REP_AT[st.reaction + 1]
                local text = st.met and ns.StandingName(st.reaction) or L.NOT_MET
                if st.met and to then text = text .. ", " .. number(st.earned) .. " / " .. number(to) end
                views[#views + 1] = { head = L.HERE:format(text), here = true }
            else
                views[#views + 1] = entryView(it)
            end
        end
    end
    repP.profs = profs
    paintList(repP, views)
    local f = repP.faction and ns.Standing(repP.faction)
    drops[1]:Set(f and f.name or "", (repP.faction and ns.IsFav(repP.faction)) and STAR or PAGE_ICON[2])
    drops[1].tip2 = f and (f.name .. ", " .. (f.met and ns.StandingName(f.reaction) or L.NOT_MET)) or nil
    drops[1].menuW = 290
    -- the profession list shows only when the patterns are of more than one profession
    drops[2]:SetShown(#profs > 1)
    drops[2]:Set(repLineLabel(repP.line))
    countText:SetText(L.COUNT:format(shown))
end
repP.sig = function() return table.concat({ repP.faction or "", tostring(repP.line), ns.db.filter, find }, "|") end

local function factionItems()
    local items, group = {}, nil
    for _, f in ipairs(ns.Factions()) do
        if f.group ~= group then
            group = f.group
            items[#items + 1] = { head = L["GROUP_" .. group:upper()] }
        end
        local standing = f.met and ns.StandingName(f.reaction) or L.NOT_MET
        local tip = f.can > 0 and L.TIP_CAN:format(f.can) or L.TIP_ITEMS:format(f.count)
        if f.level > 0 then tip = tip .. "\n" .. L.TIP_LEVEL:format(f.level) end
        items[#items + 1] = { text = f.level > 0 and (f.name .. "  " .. colour(f.level, S.FAINT)) or f.name,
                              icon = f.fav and STAR or nil, on = f.id == repP.faction,
                              right = f.can > 0 and (standing .. "  " .. colour(f.can, S.WARN)) or standing,
                              tip = tip .. "\n" .. colour(f.fav and L.TIP_UNFAV or L.TIP_FAV, S.MUTED),
                              pick = function() ns.PickFaction(f.id) end,
                              alt = function() ns.SetFav(f.id, not f.fav) end }
    end
    return items
end

local function repLineItems()
    local items = { { text = L.STRIP_ALL, icon = S.TAB.list, on = repP.line == nil,
                      pick = function() ns.PickRepLine(nil) end } }
    for _, pr in ipairs(repP.profs or {}) do
        local text, icon = repLineLabel(pr.line)
        items[#items + 1] = { text = text, icon = icon, on = repP.line == pr.line, right = tostring(pr.count),
                              pick = function() ns.PickRepLine(pr.line) end }
    end
    return items
end

-- The wish list -------------------------------------------------------------------------------------

local function paintWishes()
    local list, _, total = ns.Wishes()
    local views, n = {}, 0
    for _, w in ipairs(list) do
        if w.head then
            views[#views + 1] = { head = S.Upper(L["WISH_" .. w.head:upper()]) .. "  " .. colour(w.count, S.FAINT) }
        elseif ns.Matches(w.name, find) then
            views[#views + 1] = w.recipe and recipeView(w.recipe, w.state, w.arg) or entryView(w.entry, w.state)
            n = n + 1
        end
    end
    -- a head with nothing under it (the search) goes
    local out = {}
    for i, v in ipairs(views) do
        if not (v.head and (views[i + 1] == nil or views[i + 1].head)) then out[#out + 1] = v end
    end
    wishP.showProf = true
    paintList(wishP, out)
    countText:SetText(L.COUNT:format(total > 0 and n or 0))
end
wishP.sig = function() return find end

-- The window ----------------------------------------------------------------------------------------

function ns.Refresh()
    if not ns.db then return end
    if not (frame and frame:IsShown()) then return end
    for _, b in ipairs(drops) do b:SetShown(current ~= 3) end
    if current ~= 3 then
        drops[3]:Set(L["FILTER_" .. ns.db.filter:upper()], FILTER_ICON[ns.db.filter])
    end
    if current == 1 then paintProfessions() elseif current == 2 then paintReputations() else paintWishes() end
end

-- line: a profession's skill line, or 0 for every profession.
function ns.PickLine(line)
    profP.line, profP.slot, profP.selected = line, nil, nil
    ns.Refresh()
end
function ns.PickSlot(key)
    profP.slot, profP.selected = key, nil
    ns.Refresh()
end
function ns.PickFaction(id)
    repP.faction, repP.line, repP.selected = id, nil, nil
    ns.Refresh()
end
function ns.PickRepLine(line)
    repP.line, repP.selected = line, nil
    ns.Refresh()
end
function ns.SetFind(text)
    find = strtrim(text or "")
    ns.Refresh()
end

local function build()
    frame = S.Window("GulliTreasuryFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body = frame.body
    local st = S.Stack(body)
    tabs = S.PageTabs(body, { L.TAB_PROFESSIONS, L.TAB_REPUTATIONS, L.TAB_WISHES }, nil, function(i)
        current = i
        closeMenu()
        for j, p in ipairs(pages) do p:SetShown(j == i) end
        ns.Refresh()
    end, nil, PAGE_ICON)
    tabs.frame:ClearAllPoints()
    tabs.frame:SetPoint("TOPLEFT", 0, -st.y)
    st:Space(30 + S.GAP)
    local row = CreateFrame("Frame", nil, body)
    row:SetPoint("TOPLEFT", 0, -st.y)
    row:SetPoint("RIGHT")
    row:SetHeight(28)
    search = S.Edit(row, 160, 28)
    search:SetPoint("LEFT")
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.SEARCH)
    search:HookScript("OnTextChanged", function(self) ns.SetFind(self:GetText()) end)
    -- the three lists: what (a profession or a faction), its part (a slot or the patterns'
    -- profession) and the state
    drops[1] = dropdown(row, 214, nil, function() return current == 2 and factionItems() or professionItems() end)
    drops[2] = dropdown(row, 160, nil, function() return current == 2 and repLineItems() or slotItems() end)
    drops[3] = dropdown(row, 146, L.F_STATE, filterItems)
    drops[1]:SetPoint("LEFT", search, "RIGHT", 6, 0)
    drops[2]:SetPoint("LEFT", drops[1], "RIGHT", 6, 0)
    drops[3]:SetPoint("LEFT", drops[2], "RIGHT", 6, 0)
    drops[1]:HookScript("OnEnter", function(self) self.tip = current == 2 and L.F_FACTION or L.F_PROF end)
    drops[2]:HookScript("OnEnter", function(self) self.tip = current == 2 and L.F_PROF or L.F_SLOT end)
    countText = S.Text(row, 12, S.MUTED)
    countText:SetPoint("RIGHT", -2, 0)
    countText:SetJustifyH("RIGHT")
    st:Space(28 + S.GAP)
    pages[1] = listPage(body, profP, 30, SRC_W, L.EMPTY, L.EMPTY_SUB)
    pages[2] = listPage(body, repP, 70, 116, L.EMPTY, L.EMPTY_SUB)
    pages[3] = listPage(body, wishP, 70, SRC_W, L.WISH_EMPTY, L.WISH_EMPTY_SUB)
    for i, p in ipairs(pages) do
        p:SetPoint("TOPLEFT", 0, -st.y)
        p:SetPoint("BOTTOMRIGHT")
        p:SetShown(i == 1)
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
    frame:HookScript("OnHide", closeMenu)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- Opens the window on a page: 1 professions, 2 reputations, 3 the wish list.
function ns.ShowPage(i)
    local f = ns.Window()
    if not f:IsShown() then ns.Toggle() end
    tabs:Select(i)
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- For the tests and the previews: the window, the page's state (its grid, strip and views), the
-- tabs, the drop-down buttons and the search box.
function ns.Parts()
    local P = (current == 2 and repP) or (current == 3 and wishP) or profP
    return frame, P, tabs, drops, search
end
