-- The window: the professions (a profession, the slots of what it makes, its recipes and one
-- recipe's card), the reputations (the factions, one faction's rewards standing by standing)
-- and the wish list. It only shows what Core.lua worked out.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local TI = "Interface\\Icons\\"

local frame, tabs, search, filterTabs, countText
local pages = {}
local current = 1
local find = ""

local RAIL_W, DETAIL_W = 184, 240
local ROW_H, HEAD_H, HERE_H, NAV_H, FACTION_H = 44, 30, 26, 30, 48
local FACTS, REAGENTS = 7, 6
local MARK = { good = "Interface\\RaidFrame\\ReadyCheck-Ready", wait = "Interface\\RaidFrame\\ReadyCheck-Waiting",
               bad = "Interface\\RaidFrame\\ReadyCheck-NotReady" }
local WISH_ICON = TI .. "INV_Misc_Note_01"
-- The favourite star, as in My BiS List.
local STAR_ON, STAR_OFF = TI .. "INV_Misc_Gem_Topaz_02", TI .. "INV_Misc_Gem_Topaz_01"
local ACT_ICON = { map = TI .. "INV_Misc_Map_01", link = TI .. "INV_Misc_Book_09", wish = WISH_ICON }
local PAGE_ICON = { TI .. "INV_Scroll_03", TI .. "INV_BannerPVP_02", WISH_ICON }
local FILTER_ICON = { all = S.TAB.list, miss = TI .. "INV_Misc_QuestionMark", can = TI .. "INV_Misc_Coin_02" }
local BAND_COLOR = { open = S.GOOD, next = S.WARN, closed = S.FAINT }

local profP = {}        -- line, slot, selected (a recipe's spell)
local repP = {}         -- faction, line, selected (an item)
local wishP = {}        -- selected (a wish key)

local function colour(text, c) return S.Hex(c) .. text .. "|r" end
local function mark(path) return "|T" .. path .. ":13|t " end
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

-- Tooltips ----------------------------------------------------------------------------------------
-- A row shows the game's own tooltip of its item (an enchant: of its spell), and under it the
-- recipe's skill levels.

local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function showTip(self)
    local it = rawget(self, "tipOf")
    if not (GameTooltip and it) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local r, e = it.recipe, it.entry
    local item = (e and e.item) or (r and r.item > 0 and r.item) or nil
    if item and GameTooltip.SetItemByID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item) then
        GameTooltip:SetItemByID(item)
    elseif r and item == nil and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(r.spell)
    else
        GameTooltip:AddLine(it.name or "...", 1, 1, 1)
    end
    r = r or (e and e.spell > 0 and ns.bySpell[e.spell]) or nil
    if r then
        GameTooltip:AddLine(" ")
        for _, line in ipairs(ns.SkillLines(r)) do
            GameTooltip:AddDoubleLine(line[1], line[2], S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
        end
    end
    GameTooltip:Show()
end
local function tipOn(f, it)
    rawset(f, "tipOf", it)
    if not rawget(f, "tipSet") then
        rawset(f, "tipSet", true)
        f:SetScript("OnEnter", showTip)
        f:SetScript("OnLeave", hideTip)
    end
end
local function textTip(f)
    f:SetScript("OnEnter", function(self)
        local t = rawget(self, "tip")
        if not (GameTooltip and t) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t, 1, 1, 1, true)
        if rawget(self, "tip2") then GameTooltip:AddLine(self.tip2, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", hideTip)
end

-- Rows ------------------------------------------------------------------------------------------
-- One kind of row for every list: a head (a group or a standing), the "you are here" line of a
-- ladder, a recipe or a faction's item.

local function recipeView(r, state, arg)
    local text, c, m = ns.StateText(state or r.state, arg or r.arg)
    local src = ns.Source(r)
    local name = ns.RecipeName(r)
    if r.item > 0 then name = S.QualityHex(ns.ItemQuality(r.item)) .. name .. "|r" end
    return { recipe = r, name = name, icon = ns.RecipeIcon(r),
             sub = S.IconTag(ns.KIND_ICON[r.kind], 13) .. " " .. ns.SourceText(src),
             right = ns.CostText(src.cost, src.cur) or "", state = (m and mark(m) or "") .. text, stateColor = c,
             dim = ns.GOT[state or r.state], key = ns.WishKey(r) }
end
local function entryView(e, state)
    state = state or e.state
    local text, c, m = ns.StateText(state, e)
    local r = e.spell > 0 and ns.bySpell[e.spell] or nil
    local sub
    if r then
        sub = S.IconTag(ns.LINE_ICON[e.line], 13) .. " " .. L.E_RECIPE:format(ns.LineName(e.line), r.learn)
    else
        sub = L["KIND_" .. e.kind:upper()]
        if e.kind == "gear" and e.slot then sub = L["SLOT_" .. e.slot:upper()] end
    end
    return { entry = e, name = S.QualityHex(ns.ItemQuality(e.item)) .. ns.ItemName(e.item) .. "|r",
             icon = ns.ItemIcon(e.item), sub = sub, right = ns.CostText(e.cost, e.cur) or "",
             state = (m and mark(m) or "") .. text, stateColor = c, dim = ns.GOT[state], key = ns.WishKey(e) }
end

local function makeRow(P)
    return function(r)
        S.NavRow(r)
        r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
        r.head:SetPoint("BOTTOMLEFT", 8, 7)
        r.head:SetJustifyH("LEFT")
        r.head:SetWordWrap(false)
        r.band = S.Text(r, 12, S.MUTED)
        r.band:SetPoint("BOTTOMRIGHT", -10, 7)
        r.band:SetJustifyH("RIGHT")
        r.band:SetWordWrap(false)
        r.head:SetPoint("RIGHT", r.band, "LEFT", -8, 0)
        r.icon = S.IconBox(r, 32)
        r.icon:SetPoint("LEFT", 8, 0)
        r.wish = S.IconBox(r, 14, WISH_ICON)
        r.wish:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 4, -3)
        r.right = S.Text(r, 12, S.TEXT)
        r.right:SetPoint("TOPRIGHT", -10, -7)
        r.right:SetJustifyH("RIGHT")
        r.right:SetWordWrap(false)
        r.state = S.Text(r, 12, S.MUTED)
        r.state:SetPoint("BOTTOMRIGHT", -10, 7)
        r.state:SetJustifyH("RIGHT")
        r.state:SetWordWrap(false)
        r.name = S.Text(r, 13)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 9, 1)
        r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.sub = S.Text(r, 12, S.MUTED)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 9, -1)
        r.sub:SetPoint("RIGHT", r.state, "LEFT", -6, 0)
        r.sub:SetJustifyH("LEFT")
        r.sub:SetWordWrap(false)
        r.click = CreateFrame("Button", nil, r)
        r.click:SetAllPoints()
        r.click:SetScript("OnClick", function(self)
            local v = self:GetParent().view
            if v then P.selected = v.key; ns.Refresh() end
        end)
    end
end

local function fillRow(P)
    return function(r, v)
        local plain = v.head == nil and v.here == nil
        r.view = plain and v or nil
        r.head:SetShown(not plain)
        r.band:SetShown(v.head ~= nil)
        r.click:SetShown(plain)
        r.icon:SetShown(plain)
        for _, t in ipairs({ r.right, r.state, r.name, r.sub }) do t:SetShown(plain) end
        r.line:SetShown(plain)
        if not plain then
            r.wish:SetShown(false)
            r:SetSelected(false)
            r.head:SetText(v.head or v.here)
            r.head:SetTextColor(unpack(v.here and S.Accent() or S.GOLD_DIM))
            r.band:SetText(v.band or "")
            r.band:SetTextColor(unpack(v.bandColor or S.MUTED))
            return
        end
        r:SetSelected(v.key == P.selected)
        tipOn(r.click, v)
        r.icon:SetIcon(v.icon)
        r.icon:SetAlpha(v.dim and 0.55 or 1)
        r.wish:SetShown(ns.Wished(v.recipe or v.entry))
        r.name:SetText(v.name)
        r.sub:SetText(v.sub)
        r.right:SetText(v.right)
        r.state:SetText(v.state)
        r.state:SetTextColor(unpack(v.stateColor))
    end
end

-- One thing's card -----------------------------------------------------------------------------------

local function iconButton(parent, text, icon, width)
    local b = S.Button(parent, width, 28)
    S.SetButtonIcon(b, icon)
    b:SetText(text)
    return b
end

local function buildDetail(parent, P)
    local d = S.Card(parent)
    d:SetWidth(DETAIL_W)
    d.icon = S.IconBox(d, 40)
    d.icon:SetPoint("TOPLEFT", S.INSET, -S.INSET)
    d.name = S.Text(d, 13, S.GOLD)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, 2)
    d.name:SetPoint("RIGHT", -S.INSET, 0)
    d.name:SetHeight(32)
    d.name:SetJustifyH("LEFT")
    d.name:SetJustifyV("TOP")
    d.kind = S.Text(d, 12, S.MUTED)
    d.kind:SetPoint("BOTTOMLEFT", d.icon, "BOTTOMRIGHT", 10, -4)
    d.kind:SetPoint("RIGHT", -S.INSET, 0)
    d.kind:SetJustifyH("LEFT")
    d.kind:SetWordWrap(false)
    d.tip = CreateFrame("Frame", nil, d)
    d.tip:SetPoint("TOPLEFT", d.icon)
    d.tip:SetPoint("BOTTOMRIGHT", d.icon)
    d.tip:EnableMouse(true)
    d.facts = {}
    local y = S.INSET + 52
    for i = 1, FACTS do
        local f = CreateFrame("Frame", nil, d)
        f:SetPoint("TOPLEFT", S.INSET, -y)
        f:SetPoint("RIGHT", -S.INSET, 0)
        f:SetHeight(20)
        f:EnableMouse(true)
        f.label = S.Text(f, 12, S.MUTED)
        f.label:SetPoint("LEFT")
        f.label:SetWordWrap(false)
        f.value = S.Text(f, 12, S.TEXT)
        f.value:SetPoint("RIGHT")
        f.value:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
        f.value:SetJustifyH("RIGHT")
        f.value:SetWordWrap(false)
        textTip(f)
        d.facts[i] = f
        y = y + 20
    end
    d.factsEnd = y
    d.mats = S.Text(d, 12, S.GOLD_DIM, nil, "bold")
    d.mats:SetJustifyH("LEFT")
    d.mats:SetText(S.Upper(L.REAGENTS))
    d.reagents = {}
    for i = 1, REAGENTS do
        local f = CreateFrame("Frame", nil, d)
        f:SetHeight(20)
        f:EnableMouse(true)
        f.icon = S.IconBox(f, 16)
        f.icon:SetPoint("LEFT")
        f.count = S.Text(f, 12, S.TEXT)
        f.count:SetPoint("RIGHT")
        f.count:SetJustifyH("RIGHT")
        f.name = S.Text(f, 12, S.TEXT)
        f.name:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
        f.name:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
        f.name:SetJustifyH("LEFT")
        f.name:SetWordWrap(false)
        f:SetScript("OnEnter", function(self)
            local id = rawget(self, "item")
            if not (GameTooltip and id and GameTooltip.SetItemByID) then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(id)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", hideTip)
        d.reagents[i] = f
    end
    d.more = S.Text(d, 12, S.FAINT)
    d.more:SetJustifyH("LEFT")
    local half = math.floor((DETAIL_W - 2 * S.INSET - 6) / 2)
    d.map = iconButton(d, L.SHOW_MAP, ACT_ICON.map, DETAIL_W - 2 * S.INSET)
    d.map:SetPoint("BOTTOMLEFT", S.INSET, S.INSET + 34)
    d.want = iconButton(d, L.WANT, ACT_ICON.wish, half)
    d.want:SetPoint("BOTTOMLEFT", S.INSET, S.INSET)
    d.link = iconButton(d, L.WOWHEAD, ACT_ICON.link, half)
    d.link:SetPoint("BOTTOMRIGHT", -S.INSET, S.INSET)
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
    d.pick = S.Empty(d)
    d.pick:Set(L.PICK, L.PICK_SUB)
    P.detail = d
    return d
end

-- The lines of a card: { label, value, colour, tip }.
local function recipeFacts(r, state, arg)
    local src = ns.Source(r)
    local rank = ns.Rank(r.line)
    local out = {
        { L.F_SLOT, L["SLOT_" .. r.slot:upper()] },
        { L.F_LEARN, rank > 0 and L.F_OF_YOURS:format(r.learn, rank) or tostring(r.learn),
          rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or nil },
        { L.F_SOURCE, L["SRC_" .. r.kind:upper()] },
    }
    local spot
    if src.kind == "rep" and src.faction then
        local st = ns.Standing(src.faction)
        out[#out + 1] = { L.F_FACTION, st.name }
        out[#out + 1] = { L.F_STANDING, ns.StandingName(src.standing),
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
    return out, spot
end

local function entryFacts(e, state)
    local st = ns.Standing(e.faction)
    local out = {
        { L.F_FACTION, st.name },
        { L.F_STANDING, ns.StandingName(e.standing),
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
    end
    local text, c = ns.StateText(state, e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot
end

local function paintDetail(P, v)
    local d = P.detail
    d.shown = v
    local on = v ~= nil
    d.pick:SetShown(not on)
    for _, x in ipairs({ d.icon, d.name, d.kind, d.map, d.want, d.link, d.tip }) do x:SetShown(on) end
    if not on then
        for _, f in ipairs(d.facts) do f:Hide() end
        for _, f in ipairs(d.reagents) do f:Hide() end
        d.mats:Hide(); d.more:Hide()
        return
    end
    local r, e = v.recipe, v.entry
    d.icon:SetIcon(v.icon)
    d.name:SetText(v.name)
    tipOn(d.tip, v)
    local facts, spot
    if r then
        d.kind:SetText(ns.LineName(r.line))
        facts, spot = recipeFacts(r, v.rawState, v.rawArg)
    else
        d.kind:SetText(L["KIND_" .. e.kind:upper()])
        facts, spot = entryFacts(e, v.rawState)
    end
    for i, f in ipairs(d.facts) do
        local fact = facts[i]
        f:SetShown(fact ~= nil)
        if fact then
            f.label:SetText(fact[1])
            f.value:SetText(fact[2])
            f.value:SetTextColor(unpack(fact[3] or S.TEXT))
            f.tip, f.tip2 = fact[1], fact[2]
        end
    end
    local y = d.factsEnd - (FACTS - math.min(#facts, FACTS)) * 20 + 8
    local reagents = r and r.reagents or (e.spell > 0 and ns.bySpell[e.spell] and ns.bySpell[e.spell].reagents) or {}
    d.mats:SetShown(#reagents > 0)
    d.mats:ClearAllPoints()
    d.mats:SetPoint("TOPLEFT", S.INSET, -y)
    if #reagents > 0 then y = y + 20 end
    for i, f in ipairs(d.reagents) do
        local m = reagents[i]
        f:SetShown(m ~= nil)
        if m then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", S.INSET, -y)
            f:SetPoint("RIGHT", -S.INSET, 0)
            y = y + 20
            f.item = m[1]
            f.icon:SetIcon(ns.ItemIcon(m[1]))
            f.name:SetText(ns.ItemName(m[1]))
            local have = C_Item.GetItemCount and C_Item.GetItemCount(m[1], true) or 0
            f.count:SetText(have .. "/" .. m[2])
            f.count:SetTextColor(unpack(have >= m[2] and S.GOOD or S.MUTED))
        end
    end
    local rest = #reagents - REAGENTS
    d.more:SetShown(rest > 0)
    d.more:ClearAllPoints()
    d.more:SetPoint("TOPLEFT", S.INSET, -y - 2)
    if rest > 0 then d.more:SetText(L.AND_MORE:format(rest)) end
    d.spot = spot
    d.map:SetEnabled(spot ~= nil)
    d.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
    local wished = ns.Wished(r or e)
    d.want:SetText(wished and L.WANTED or L.WANT)
end

-- Shows the rows and the card of the chosen one. views: the list with heads; byKey: the plain rows.
local function paintList(P, views)
    local byKey, first = {}, nil
    for _, v in ipairs(views) do
        if v.key then
            byKey[v.key] = v
            first = first or v.key
        end
    end
    if not byKey[P.selected] then P.selected = first end
    P.views = views
    P.list:SetData(views)
    P.empty:SetShown(first == nil)
    paintDetail(P, byKey[P.selected])
end

-- A small square button with a game icon and a short text (a profession and its skill).
local function tile(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    S.Box(b, S.INPUT, S.LINE, S.R_MD)
    b.icon = S.IconBox(b, 22)
    b.icon:SetPoint("LEFT", 5, 0)
    b.text = S.Text(b, 12, S.MUTED)
    b.text:SetPoint("RIGHT", -5, 0)
    b.text:SetJustifyH("RIGHT")
    function b:SetSelected(on)
        S.Fill(self, on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.INPUT)
        S.SetBorder(self, on and S.Accent() or S.LINE)
    end
    b:SetScript("OnClick", onClick)
    textTip(b)
    return b
end

local function listCard(p, P, left, right)
    local c = S.Card(p)
    c:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    c:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -S.GAP, 0)
    local box = CreateFrame("Frame", nil, c)
    box:SetPoint("TOPLEFT", 4, -(P.top or 6))
    box:SetPoint("BOTTOMRIGHT", -4, 6)
    P.list = S.List(box, ROW_H, makeRow(P), fillRow(P))
    P.list:SetAllPoints()
    P.list.heightOf = function(v) return (v.head and HEAD_H) or (v.here and HERE_H) or ROW_H end
    P.empty = S.Empty(box)
    P.empty:Set(L.EMPTY, L.EMPTY_SUB)
    P.card = c
    return c
end

-- The professions ---------------------------------------------------------------------------------

local function professionsPage(body)
    local p = CreateFrame("Frame", nil, body)
    local rail = S.Card(p)
    rail:SetPoint("TOPLEFT")
    rail:SetPoint("BOTTOMLEFT")
    rail:SetWidth(RAIL_W)
    profP.tiles = {}
    local tw = math.floor((RAIL_W - 12 - 8) / 3)
    for i, line in ipairs(ns.Data.lines) do
        local b = tile(rail, tw, 32, function() ns.PickLine(line) end)
        b:SetPoint("TOPLEFT", 6 + ((i - 1) % 3) * (tw + 4), -6 - math.floor((i - 1) / 3) * 36)
        b.icon:SetIcon(ns.LINE_ICON[line])
        b.line = line
        profP.tiles[i] = b
    end
    local top = 6 + 3 * 36 + 4
    profP.slotHead = S.Text(rail, 12, S.GOLD_DIM, nil, "bold")
    profP.slotHead:SetPoint("TOPLEFT", 10, -top)
    profP.slotHead:SetText(S.Upper(L.SLOTS))
    local box = CreateFrame("Frame", nil, rail)
    box:SetPoint("TOPLEFT", 4, -top - 20)
    box:SetPoint("BOTTOMRIGHT", -4, 6)
    profP.slots = S.List(box, NAV_H, function(r)
        S.NavRow(r)
        r.icon = S.IconBox(r, 20)
        r.icon:SetPoint("LEFT", 6, 0)
        r.count = S.Text(r, 12, S.FAINT)
        r.count:SetPoint("RIGHT", -8, 0)
        r.count:SetJustifyH("RIGHT")
        r.name = S.Text(r, 12)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -4, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.click = CreateFrame("Button", nil, r)
        r.click:SetAllPoints()
        r.click:SetScript("OnClick", function(self) ns.PickSlot(self:GetParent().key) end)
    end, function(r, it)
        r.key = it.key
        r:SetSelected(it.key == profP.slot)
        r.icon:SetIcon(it.key and ns.SLOT_ICON[it.key] or S.TAB.list)
        r.name:SetText(it.key and L["SLOT_" .. it.key:upper()] or L.SLOT_ALL)
        r.count:SetText(tostring(it.count))
    end)
    profP.slots:SetAllPoints()
    local d = buildDetail(p, profP)
    d:SetPoint("TOPRIGHT")
    d:SetPoint("BOTTOMRIGHT")
    listCard(p, profP, rail, d)
    return p
end

local function paintProfessions()
    local profs = ns.Professions()
    if not profP.line then
        for _, line in ipairs(ns.Data.lines) do
            if profs[line] then profP.line = profP.line or line end
        end
        profP.line = profP.line or ns.Data.lines[1]
    end
    for _, b in ipairs(profP.tiles) do
        local own = profs[b.line]
        b:SetSelected(b.line == profP.line)
        b.text:SetText(own and tostring(own[1]) or "")
        b.text:SetTextColor(unpack(own and S.TEXT or S.FAINT))
        b.icon:SetAlpha(own and 1 or 0.6)
        b.tip = ns.LineName(b.line)
        b.tip2 = own and L.TIP_SKILL:format(own[1], own[2]) or L.S_NOPROF
    end
    local rows, slots, total = ns.Recipes(profP.line, { slot = profP.slot, filter = ns.db.filter, find = find })
    if profP.slot and not slots[profP.slot] then
        -- the chosen slot has nothing under this filter: back to every slot
        profP.slot = nil
        rows, slots, total = ns.Recipes(profP.line, { filter = ns.db.filter, find = find })
    end
    local nav = { { count = total } }
    for _, s in ipairs(ns.SlotList(slots)) do nav[#nav + 1] = s end
    profP.slots:SetData(nav)
    local views = {}
    for i, r in ipairs(rows) do
        local v = recipeView(r)
        v.rawState, v.rawArg = r.state, r.arg
        views[i] = v
    end
    paintList(profP, views)
    countText:SetText(L.COUNT:format(#rows))
end

-- The reputations -----------------------------------------------------------------------------------

local function reputationsPage(body)
    local p = CreateFrame("Frame", nil, body)
    local rail = S.Card(p)
    rail:SetPoint("TOPLEFT")
    rail:SetPoint("BOTTOMLEFT")
    rail:SetWidth(RAIL_W)
    local box = CreateFrame("Frame", nil, rail)
    box:SetPoint("TOPLEFT", 4, -6)
    box:SetPoint("BOTTOMRIGHT", -4, 6)
    repP.factions = S.List(box, FACTION_H, function(r)
        S.NavRow(r)
        r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
        r.head:SetPoint("BOTTOMLEFT", 8, 6)
        r.head:SetPoint("RIGHT", -8, 0)
        r.head:SetJustifyH("LEFT")
        r.head:SetWordWrap(false)
        r.can = S.Text(r, 12, S.WARN)
        r.can:SetPoint("TOPRIGHT", -8, -6)
        r.can:SetJustifyH("RIGHT")
        r.name = S.Text(r, 12)
        r.name:SetPoint("TOPLEFT", 8, -6)
        r.name:SetPoint("RIGHT", r.can, "LEFT", -4, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.standing = S.Text(r, 12, S.MUTED)
        r.standing:SetPoint("TOPLEFT", 8, -22)
        r.standing:SetPoint("RIGHT", -8, 0)
        r.standing:SetJustifyH("LEFT")
        r.standing:SetWordWrap(false)
        r.bar = S.Progress(r, 4)
        r.bar:SetPoint("BOTTOMLEFT", 8, 5)
        r.bar:SetPoint("BOTTOMRIGHT", -8, 5)
        r.click = CreateFrame("Button", nil, r)
        r.click:SetAllPoints()
        r.click:SetScript("OnClick", function(self) ns.PickFaction(self:GetParent().id) end)
        textTip(r.click)
    end, function(r, f)
        local head = f.head ~= nil
        r.id = not head and f.id or nil
        r.head:SetShown(head)
        r.click:SetShown(not head)
        r.line:SetShown(not head)
        for _, x in ipairs({ r.can, r.name, r.standing, r.bar }) do x:SetShown(not head) end
        if head then
            r:SetSelected(false)
            local text = S.Upper(L["GROUP_" .. f.head:upper()])
            r.head:SetText(f.head == "fav" and ("|T" .. STAR_ON .. ":13|t " .. text) or text)
            return
        end
        r:SetSelected(f.id == repP.faction)
        r.name:SetText(f.name)
        r.name:SetTextColor(unpack(f.id == repP.faction and S.GOLD or S.TEXT))
        r.can:SetText(f.can > 0 and tostring(f.can) or "")
        r.standing:SetText(f.met and ns.StandingName(f.reaction) or L.NOT_MET)
        r.bar:Set(ns.StandingShare(f.reaction, f.earned), f.reaction >= 8 and S.GOOD or nil)
        r.click.tip = f.name
        r.click.tip2 = f.can > 0 and L.TIP_CAN:format(f.can) or L.TIP_ITEMS:format(f.count)
    end)
    repP.factions:SetAllPoints()
    repP.factions.heightOf = function(f) return f.head and HEAD_H or FACTION_H end
    local d = buildDetail(p, repP)
    d:SetPoint("TOPRIGHT")
    d:SetPoint("BOTTOMRIGHT")
    repP.top = 42
    local c = listCard(p, repP, rail, d)
    -- the professions a faction's patterns are of: a strip over the ladder
    repP.strip = {}
    for i = 1, #ns.Data.lines + 2 do
        local b = tile(c, 30, 30, function(self) ns.PickRepLine(self.line) end)
        b.text:Hide()
        b.icon:ClearAllPoints()
        b.icon:SetPoint("CENTER")
        b:SetPoint("TOPLEFT", 8 + (i - 1) * 33, -7)
        repP.strip[i] = b
    end
    -- the star of the chosen faction: a favourite stays at the top of the list
    repP.star = S.Button(c, 30, 30)
    S.SetButtonIcon(repP.star, STAR_OFF, 18)
    repP.star.btnIcon:ClearAllPoints()
    repP.star.btnIcon:SetPoint("CENTER")
    repP.star:SetPoint("TOPRIGHT", -8, -7)
    repP.star:SetScript("OnClick", function()
        if repP.faction then ns.SetFav(repP.faction, not ns.IsFav(repP.faction)) end
    end)
    repP.star:SetScript("OnEnter", function(self)
        if not (GameTooltip and repP.faction) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.IsFav(repP.faction) and L.FAV_OFF or L.FAV_ON, 1, 1, 1)
        GameTooltip:AddLine(L.FAV_TIP, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    repP.star:SetScript("OnLeave", hideTip)
    repP.title = S.Text(c, 12, S.MUTED)
    repP.title:SetPoint("TOPLEFT", 10, -14)
    repP.title:SetPoint("RIGHT", repP.star, "LEFT", -6, 0)
    repP.title:SetJustifyH("LEFT")
    repP.title:SetWordWrap(false)
    return p
end

local function paintReputations()
    local factions = ns.Factions()
    local has = false
    for _, f in ipairs(factions) do if f.id == repP.faction then has = true end end
    if not has then
        repP.faction, repP.line = factions[1] and factions[1].id or nil, nil
    end
    local nav, group = {}, nil
    for _, f in ipairs(factions) do
        if f.group ~= group then
            group = f.group
            nav[#nav + 1] = { head = group }
        end
        nav[#nav + 1] = f
    end
    repP.factions:SetData(nav)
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
                views[#views + 1] = { here = L.HERE:format(text) }
            else
                local v = entryView(it)
                v.rawState = it.state
                views[#views + 1] = v
            end
        end
    end
    -- the strip shows only when the patterns are of more than one profession
    local strip = #profs > 1
    for i, b in ipairs(repP.strip) do
        local pr = strip and (i == 1 and { all = true } or profs[i - 1]) or nil
        b:SetShown(pr ~= nil)
        if pr then
            b.line = pr.line
            b:SetSelected(repP.line == pr.line)
            b.icon:SetIcon((pr.all and S.TAB.list) or (pr.line == 0 and TI .. "INV_Misc_Bag_10") or ns.LINE_ICON[pr.line])
            b.tip = (pr.all and L.STRIP_ALL) or (pr.line == 0 and L.STRIP_OTHER) or ns.LineName(pr.line)
            b.tip2 = pr.count and L.TIP_ITEMS:format(pr.count) or nil
        end
    end
    repP.title:SetShown(not strip)
    repP.star:SetShown(repP.faction ~= nil)
    local fav = repP.faction and ns.IsFav(repP.faction)
    repP.star.btnIcon:SetTexture(fav and STAR_ON or STAR_OFF)
    repP.star.btnIcon:SetAlpha(fav and 1 or 0.5)
    local f = repP.faction and ns.Standing(repP.faction)
    repP.title:SetText(f and (colour(f.name, S.GOLD) .. "  " .. (f.met and ns.StandingName(f.reaction) or L.NOT_MET)) or "")
    paintList(repP, views)
    countText:SetText(L.COUNT:format(shown))
end

-- The wish list -------------------------------------------------------------------------------------

local function wishPage(body)
    local p = CreateFrame("Frame", nil, body)
    local d = buildDetail(p, wishP)
    d:SetPoint("TOPRIGHT")
    d:SetPoint("BOTTOMRIGHT")
    local c = S.Card(p)
    c:SetPoint("TOPLEFT")
    c:SetPoint("BOTTOMRIGHT", d, "BOTTOMLEFT", -S.GAP, 0)
    local box = CreateFrame("Frame", nil, c)
    box:SetPoint("TOPLEFT", 4, -6)
    box:SetPoint("BOTTOMRIGHT", -4, 6)
    wishP.list = S.List(box, ROW_H, makeRow(wishP), fillRow(wishP))
    wishP.list:SetAllPoints()
    wishP.list.heightOf = function(v) return v.head and HEAD_H or ROW_H end
    wishP.empty = S.Empty(box)
    wishP.empty:Set(L.WISH_EMPTY, L.WISH_EMPTY_SUB)
    return p
end

local function paintWishes()
    local list, _, total = ns.Wishes()
    local views, n = {}, 0
    for _, w in ipairs(list) do
        if w.head then
            views[#views + 1] = { head = S.Upper(L["WISH_" .. w.head:upper()]) .. "  " .. colour(w.count, S.FAINT) }
        elseif ns.Matches(w.name, find) then
            local v = w.recipe and recipeView(w.recipe, w.state, w.arg) or entryView(w.entry, w.state)
            v.rawState, v.rawArg = w.state, w.arg
            views[#views + 1] = v
            n = n + 1
        end
    end
    -- a head with nothing under it (the search) goes
    local out = {}
    for i, v in ipairs(views) do
        if not (v.head and (views[i + 1] == nil or views[i + 1].head)) then out[#out + 1] = v end
    end
    paintList(wishP, out)
    countText:SetText(L.COUNT:format(total > 0 and n or 0))
end

-- The window ----------------------------------------------------------------------------------------

function ns.Refresh()
    if not ns.db then return end
    if not (frame and frame:IsShown()) then return end
    for i, key in ipairs(ns.FILTERS) do
        if key == ns.db.filter and filterTabs.selected ~= i then filterTabs:Select(i, true) end
    end
    filterTabs.frame:SetShown(current ~= 3)
    if current == 1 then paintProfessions() elseif current == 2 then paintReputations() else paintWishes() end
end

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
        for j, p in ipairs(pages) do p:SetShown(j == i) end
        ns.Refresh()
    end, nil, PAGE_ICON)
    tabs.frame:ClearAllPoints()
    tabs.frame:SetPoint("TOPLEFT", 0, -st.y)
    st:Space(30 + S.GAP)
    local row = CreateFrame("Frame", nil, body)
    row:SetPoint("TOPLEFT", 0, -st.y)
    row:SetPoint("RIGHT")
    row:SetHeight(30)
    search = S.Edit(row, RAIL_W, 28)
    search:SetPoint("LEFT")
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.SEARCH)
    search:HookScript("OnTextChanged", function(self) ns.SetFind(self:GetText()) end)
    local labels, icons = {}, {}
    for i, key in ipairs(ns.FILTERS) do labels[i], icons[i] = L["FILTER_" .. key:upper()], FILTER_ICON[key] end
    filterTabs = S.Tabs(row, labels, 128, function(i) ns.SetPref("filter", ns.FILTERS[i]) end, 28, icons)
    filterTabs.frame:ClearAllPoints()
    filterTabs.frame:SetPoint("LEFT", search, "RIGHT", S.GAP, 0)
    for i, b in ipairs(filterTabs.buttons) do b.tip = L["FILTER_" .. ns.FILTERS[i]:upper() .. "_TIP"] end
    countText = S.Text(row, 12, S.MUTED)
    countText:SetPoint("RIGHT", -2, 0)
    countText:SetJustifyH("RIGHT")
    st:Space(30 + S.GAP)
    pages[1] = professionsPage(body)
    pages[2] = reputationsPage(body)
    pages[3] = wishPage(body)
    for i, p in ipairs(pages) do
        p:SetPoint("TOPLEFT", 0, -st.y)
        p:SetPoint("BOTTOMRIGHT")
        p:SetShown(i == 1)
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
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

-- For the tests and the previews.
function ns.Parts()
    local P = (current == 2 and repP) or (current == 3 and wishP) or profP
    return frame, P, tabs, filterTabs, search
end
