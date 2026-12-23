-- The panel next to the mailbox, in two tabs: Letters (Take all, the summary, each letter
-- with Take and Return, ticks for Take selected) and Write (names to tap with a search,
-- quick attach by kind, all gold, and a Send button with a line that says what the letter
-- holds, and the letters the mailing rules would send). /gml away from a mailbox opens the
-- settings window: the panel's switch, the mailing rules and the log.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local panel, tabs, pages = nil, nil, {}
local summary, stats, takeBtn, takeRow, letters, noLetters, takeSel
local names, noNames, search, attachRow, goldBtn, sendBtn, sendLine
local tools, rulesBox, ruleRows, rulesMore = nil, nil, {}, nil
local settings, logList, logEmpty, setTabs, setPages, rulesList, rulesEmpty, addBtn
local selected = {}

local PANEL_W, PANEL_H = 380, 728
local TILE_H = 52
local GOLD_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local SEND_W, SEND_H = 116, 36
local RULE_H, RULES_MAX, RULES_HEAD = 38, 3, 22

-- The tooltip of a quick-attach tile: what goes, most first, and how many fit.
local function kindTip(self)
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    local info = self.info or ns.KindInfo(self.kind)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["KIND_" .. self.kind:upper()])
    if self.kind == "auction" then
        GameTooltip:AddLine(S.HasPrices() and L.TILE_AUCTION or L.TILE_NO_PRICES, 0.8, 0.8, 0.8, true)
    end
    if info.stacks == 0 then
        GameTooltip:AddLine(L.TILE_NONE, 0.6, 0.6, 0.6)
    else
        for i, it in ipairs(info.items) do
            if i > 10 then break end
            GameTooltip:AddDoubleLine(it.name, "x" .. it.count, 1, 1, 1, 1, 1, 1)
        end
        if info.going < info.stacks then
            GameTooltip:AddLine(L.TILE_FIT:format(info.going, info.stacks), 1, 0.82, 0)
        end
    end
    GameTooltip:Show()
end

-- The tooltip of a take-by-kind tile: what the letters hold of that kind, most first.
local function takeTip(self)
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    local info = self.info or ns.InboxKindInfo(self.kind)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["KIND_" .. self.kind:upper()])
    if info.stacks == 0 then
        GameTooltip:AddLine(L.TILE_MAIL_NONE, 0.6, 0.6, 0.6)
    else
        for i, it in ipairs(info.items) do
            if i > 10 then break end
            GameTooltip:AddDoubleLine(it.name, "x" .. it.count, 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine(#info.items > 1 and L.TILE_MAIL_PICK or L.TILE_MAIL_TAKE, 1, 0.82, 0)
    end
    GameTooltip:Show()
end

-- Four tiles a row, one per quick-attach kind; a `send` kind only on the send side.
local function kindTiles(parent, onClick, tip, sending)
    local row = CreateFrame("Frame", nil, parent)
    row.buttons = {}
    local bw = math.floor((PANEL_W - 2 * S.PAD - 3 * 6) / 4)
    local kinds = {}
    for _, kind in ipairs(ns.ATTACH_KINDS) do
        if sending or not kind.send then kinds[#kinds + 1] = kind end
    end
    local rows = math.ceil(#kinds / 4)
    row:SetHeight(TILE_H * rows + 6 * (rows - 1))
    for k, kind in ipairs(kinds) do
        local b = S.IconTile(row, bw, TILE_H, true)
        local r, col = math.floor((k - 1) / 4), (k - 1) % 4
        b:SetPoint("TOPLEFT", col * (bw + 6), -r * (TILE_H + 6))
        b.kind, b.col = kind.key, col
        b:SetScript("OnClick", function() onClick(kind.key, b); ns.Refresh() end)
        b:HookScript("OnEnter", tip)
        b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        row.buttons[#row.buttons + 1] = b
    end
    return row
end

-- The list under a take-by-kind tile --------------------------------------------------------------

-- A click on a tile opens what the letters hold of that kind under it: all of it first, then each
-- material, most first; a click on one takes only that one. It is a frame of UIParent in TOOLTIP,
-- the one strata over every window, and a click anywhere else closes it.
local MENU_W, MENU_ROW, MENU_PAD, MENU_MAX, MENU_MIN = 262, 34, 6, 10, 4
local takeMenu

-- The tile of the open list is lit; another look of the tile (hover, enabled) is painted over it.
local function lightTile(b)
    if not (takeMenu and takeMenu:IsShown() and takeMenu.owner == b) then return end
    local c = S.Accent()
    S.Fill(b, { c[1], c[2], c[3], 0.34 })
    S.SetBorder(b, S.GOLD)
end

local function makeTakeRow(r)
    r.line:Hide()
    r.hit = S.Ghost(S.Button(r, 1, MENU_ROW - 2))
    r.hit:SetPoint("TOPLEFT", 0, -1)
    r.hit:SetPoint("BOTTOMRIGHT", 0, 1)
    r.icon = S.IconBox(r.hit, 24)
    r.icon:SetPoint("LEFT", 6, 0)
    r.count = S.Text(r.hit, 13)
    r.count:SetPoint("RIGHT", -8, 0)
    r.count:SetJustifyH("RIGHT")
    r.name = S.Text(r.hit, 13)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 9, 0)
    r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hit:SetScript("OnClick", function() ns.PickTake(r.row) end)
    r.hit:HookScript("OnEnter", function(self)
        if not (r.row and r.row.id and GameTooltip and GameTooltip.SetItemByID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(r.row.id)
        GameTooltip:Show()
        -- the game's tooltip lives in the same strata
        GameTooltip:SetFrameLevel(takeMenu:GetFrameLevel() + 100)
    end)
    r.hit:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function fillTakeRow(r, row)
    r.row = row
    r.icon:SetIcon(row.icon)
    r.name:SetText(row.name)
    local c = row.id and S.TEXT or S.GOLD
    r.name:SetTextColor(c[1], c[2], c[3], 1)
    r.count:SetText(tostring(row.count))
end

local function closeTakeMenu() if takeMenu then takeMenu:Hide() end end

local function drawTakeMenu()
    local m = takeMenu
    if not (m and m:IsShown()) then return end
    local rows = ns.TakeRows(m.kind)
    if ns.taking or #rows == 0 then m:Hide() return end
    -- as many rows as there is room for under the tile; the rest scrolls
    local room = tonumber((m.owner:GetBottom()))
    local fit = room and math.floor((room - 12 - 2 * MENU_PAD) / MENU_ROW) or MENU_MAX
    local n = math.min(#rows, math.max(MENU_MIN, math.min(MENU_MAX, fit)))
    m:SetHeight(n * MENU_ROW + 2 * MENU_PAD)
    m.list:SetHeight(n * MENU_ROW)
    -- the list keeps 10 at its right for the bar, which only a longer list has
    m.list:SetPoint("TOPRIGHT", #rows > n and -MENU_PAD or 10 - MENU_PAD, -MENU_PAD)
    m.list:SetData(rows)
    lightTile(m.owner)
end

local function buildTakeMenu()
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetFrameStrata("TOOLTIP")
    m:SetFrameLevel(10)
    m:SetWidth(MENU_W)
    m:EnableMouse(true)
    S.Box(m, S.SOLID, S.GOLD_DIM, S.R_MD)
    m.list = S.VList(m, MENU_ROW, makeTakeRow, fillTakeRow, 1)
    m.list:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD)
    m.catch = CreateFrame("Button", nil, UIParent)
    m.catch:SetFrameStrata("TOOLTIP")
    m.catch:SetFrameLevel(1)
    m.catch:SetAllPoints(UIParent)
    m.catch:SetScript("OnClick", closeTakeMenu)
    m.catch:Hide()
    m:Hide()
    m:SetScript("OnHide", function(self)
        self.catch:Hide()
        local b = self.owner
        self.owner = nil
        -- the tile paints its own look again
        if b then b:SetEnabled(b:IsEnabled() and true or false) end
    end)
    panel:HookScript("OnHide", closeTakeMenu)
    pages[1]:HookScript("OnHide", closeTakeMenu)
    return m
end

-- A row of the list was clicked: all of the kind, or the one material.
function ns.PickTake(row)
    if not row then return end
    closeTakeMenu()
    if GameTooltip then GameTooltip:Hide() end
    if row.id then ns.TakeItem(row.id) else ns.TakeAll(nil, row.kind) end
    ns.Refresh()
end

-- A click on a take-by-kind tile. One material alone needs no list: it is taken at once.
local function clickTake(kind, b)
    if ns.taking then return end
    if takeMenu and takeMenu:IsShown() and takeMenu.owner == b then closeTakeMenu() return end
    local rows = ns.TakeRows(kind)
    if #rows == 0 then return end
    if #rows == 1 then return ns.PickTake(rows[1]) end
    takeMenu = takeMenu or buildTakeMenu()
    local m = takeMenu
    closeTakeMenu()
    m.kind, m.owner, m.list.offset = kind, b, 0
    local a, base = b:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(a) == "number" and type(base) == "number" and base > 0 then S.ApplyScale(m, a / base) end
    m:ClearAllPoints()
    -- the right half of the tiles opens to the left, so the list stays inside the panel
    if b.col >= 2 then m:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -4)
    else m:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4) end
    if GameTooltip then GameTooltip:Hide() end
    m.catch:Show()
    m:Show()
    drawTakeMenu()
end
-- For the tests and previews: the list, once it was opened, and a click on a tile.
function ns.TakeMenu() return takeMenu end
function ns.ClickTake(kind)
    for _, b in ipairs(takeRow.buttons) do if b.kind == kind then clickTake(kind, b) end end
end

-- Letters tab ---------------------------------------------------------------------------------

local KIND_ICON = {
    sold = "Interface\\Minimap\\Tracking\\Auctioneer",
    bought = "Interface\\Icons\\INV_Misc_Bag_10",
    expired = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    player = "Interface\\Icons\\INV_Letter_15",
    system = "Interface\\Icons\\INV_Letter_15",
}

local function makeLetter(r)
    r.check = S.Check(r, 26)
    r.check:SetPoint("LEFT", -4, 0)
    r.check:SetScript("OnClick", function(self)
        local h = self:GetParent().letter
        selected[h.i] = not selected[h.i] or nil
        ns.Refresh()
    end)
    r.icon = S.IconBox(r, 22)
    r.icon:SetPoint("LEFT", r.check, "RIGHT", 2, 0)
    r.back = S.FitButton(r, L.RETURN_SHORT, 26, 40)
    r.back:SetPoint("RIGHT", -2, 0)
    r.back:SetScript("OnClick", function(self) ns.Return(self:GetParent().letter.i) end)
    r.back:SetScript("OnEnter", function(self)
        if GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.RETURN)
            GameTooltip:Show()
        end
    end)
    r.back:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.take = S.FitButton(r, L.TAKE, 26, 40)
    r.take:SetPoint("RIGHT", r.back, "LEFT", -4, 0)
    r.take:SetScript("OnClick", function(self) ns.TakeAll({ self:GetParent().letter.i }) end)
    r.from = S.Text(r, 12)
    r.from:SetPoint("BOTTOMLEFT", r.icon, "RIGHT", 8, 1)
    r.from:SetPoint("RIGHT", r.take, "LEFT", -6, 0)
    r.from:SetWordWrap(false)
    r.what = S.Text(r, 12, S.MUTED)
    r.what:SetPoint("TOPLEFT", r.icon, "RIGHT", 8, -1)
    r.what:SetPoint("RIGHT", r.take, "LEFT", -6, 0)
    r.what:SetWordWrap(false)
end

local function fillLetter(r, h)
    r.letter = h
    r.check:SetChecked(selected[h.i] and true or false)
    r.icon:SetIcon(KIND_ICON[h.kind])
    r.from:SetText((h.sender or "?") .. (h.subject and h.subject ~= "" and ("  " .. S.Hex(S.FAINT) .. h.subject .. "|r") or ""))
    local parts = {}
    if h.money > 0 then parts[#parts + 1] = S.MoneyText(h.money) end
    if h.items > 0 then parts[#parts + 1] = L.N_ITEMS:format(h.items) end
    if h.cod > 0 then parts[#parts + 1] = L.COD_SHORT:format(S.MoneyText(h.cod)) end
    local days = h.days < 1 and L.HOURS:format(math.max(0, math.floor(h.days * 24))) or L.DAYS:format(math.floor(h.days))
    local dc = h.days < 3 and S.Hex(S.BAD) or S.Hex(S.FAINT)
    r.what:SetText(dc .. days .. "|r  " .. table.concat(parts, ", "))
    r.take:SetEnabled(not ns.taking and h.cod == 0 and not h.gm and (h.money > 0 or h.items > 0))
    r.back:SetShown(h.canReturn and true or false)
    r.take:ClearAllPoints()
    if h.canReturn then r.take:SetPoint("RIGHT", r.back, "LEFT", -4, 0) else r.take:SetPoint("RIGHT", -2, 0) end
end

-- Write tab -----------------------------------------------------------------------------------

local SELECTED = { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 }
local GROUP = { alt = "ALT", friend = "FRIEND", guild = "GUILD" }

local function makeName(r)
    r.dot = S.Circle(r, 8, S.FILL)
    r.dot:SetPoint("LEFT", 8, 0)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 24, 0)
    r.text:SetPoint("RIGHT", -8, 0)
    r.text:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self) ns.Pick(self:GetParent().entry.name); ns.Refresh() end)
    r.click:SetScript("OnEnter", function(self) S.Fill(self:GetParent(), S.HOVER) end)
    r.click:SetScript("OnLeave", function(self)
        local row = self:GetParent()
        S.Fill(row, row.picked and SELECTED or S.CLEAR)
    end)
end

local picked = ""
local function fillName(r, e)
    r.entry = e
    local g = GROUP[e.group]
    -- the picked name: a dot and the chosen fill, never colour alone
    r.picked = ns.Game.Fold(e.name) == picked
    r.dot:SetShown(r.picked)
    S.Fill(r, r.picked and SELECTED or S.CLEAR)
    r.text:SetText((r.picked and S.Hex(S.Accent()) .. e.name .. "|r" or e.name)
        .. (g and ("  " .. S.Hex(S.FAINT) .. L[g] .. "|r") or ""))
end

-- The line beside Send: who gets the letter and what is in it. The second value says whether
-- Send works now.
function ns.SendLine()
    local st = ns.SendState()
    if st.to == "" then return L.ST_PICK, false, st end
    local parts = {}
    if st.items > 0 then parts[#parts + 1] = L.N_ITEMS:format(st.items) end
    if st.money > 0 then parts[#parts + 1] = S.MoneyText(st.money) end
    if #parts == 0 then return L.ST_TO:format(st.to) .. "\n" .. S.Hex(S.FAINT) .. L.ST_EMPTY .. "|r", st.can, st end
    return L.ST_TO:format(st.to) .. "\n" .. S.Emph(table.concat(parts, ", ")), st.can, st
end

-- Only the send footer and the picked name: runs on every change of the letter.
function ns.RefreshSend()
    if not panel or not panel:IsShown() or not sendLine then return end
    local text, can, st = ns.SendLine()
    sendLine:SetText(text)
    sendBtn:SetEnabled(can and not ns.paused)
    local now = ns.Game.Fold(st.to)
    if now ~= picked then
        picked = now
        names:SetData(ns.Names(search and search:GetText()))
    end
end

-- The letters of the mailing rules: a row each (the kind, how many, who gets them), Fill puts
-- one letter together. Shown only while a rule has something to send.
local function makeRuleRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(RULE_H)
    S.Box(r, S.SURFACE, S.CARD_EDGE, S.R_MD)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 6, 0)
    r.fill = S.FitButton(r, L.FILL, 28, 64)
    r.fill:SetPoint("RIGHT", -5, 0)
    r.fill:SetScript("OnClick", function(self) ns.FillRule(self:GetParent().index); ns.Refresh() end)
    r.what = S.Text(r, 12)
    r.what:SetPoint("BOTTOMLEFT", r.icon, "RIGHT", 8, 1)
    r.what:SetPoint("RIGHT", r.fill, "LEFT", -6, 0)
    r.what:SetWordWrap(false)
    r.to = S.Text(r, 12, S.MUTED)
    r.to:SetPoint("TOPLEFT", r.icon, "RIGHT", 8, -1)
    r.to:SetPoint("RIGHT", r.fill, "LEFT", -6, 0)
    r.to:SetWordWrap(false)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        if not (GameTooltip and GameTooltip.SetOwner and self.entry) then return end
        local e = self.entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["KIND_" .. e.kind:upper()] .. " » " .. e.to)
        if e.rule.auto then GameTooltip:AddLine(ns.RuleWhy(e.rule), 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(L.RULE_LETTERS:format(e.letters), 1, 0.82, 0)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return r
end

-- Why a profession rule sends there: "By profession: Alchemy 250".
function ns.RuleWhy(rule)
    if not rule.auto then return nil end
    local prof = rule.line and L["PROF_" .. rule.line] or ""
    return L.RULE_AUTO:format(prof .. (rule.rank and rule.rank > 0 and (" " .. rule.rank) or ""))
end

local function layoutTools(n)
    local shown = math.min(n, RULES_MAX)
    local h = shown > 0 and (RULES_HEAD + shown * (RULE_H + 4) + 4) or 0
    rulesBox:SetHeight(math.max(1, h))
    rulesBox:SetShown(shown > 0)
    attachRow:ClearAllPoints()
    attachRow:SetPoint("TOPLEFT", 0, -h)
    attachRow:SetPoint("TOPRIGHT", 0, -h)
    tools:SetHeight(h + attachRow:GetHeight() + (30 + 6) + (SEND_H + 8))
end

local function refreshRules()
    local list = ns.RuleLetters()
    for i, r in ipairs(ruleRows) do
        local e = list[i]
        r:SetShown(e ~= nil)
        if e then
            r.entry, r.index = e, i
            r.icon:SetIcon(ns.KindInfo(e.kind).icon or ns.KindIcon(e.kind))
            r.what:SetText(L["KIND_" .. e.kind:upper()] .. "  " .. S.Emph("x" .. e.total))
            local why = e.rule.auto and (S.Hex(S.FAINT) .. "  " .. L.RULE_AUTO_SHORT .. "|r") or ""
            r.to:SetText("» " .. S.Hex(S.Accent()) .. e.to .. "|r" .. why)
            r.fill:SetEnabled(not ns.paused)
        end
    end
    rulesMore:SetText(#list > RULES_MAX and L.RULES_MORE:format(#list - RULES_MAX) or "")
    layoutTools(#list)
end

-- The plan of Gulli Craftsman's Writ ---------------------------------------------------------

-- The card under the take-by-kind tiles: today's things in one click, a day at a time on the
-- ribbon, everything, or as many days as the bags hold. It is built when a plan first shows and
-- hidden (no height) whenever ns.WritCard gives nil: no Craftsman's Writ, no plan, nothing of it
-- in the letters.
local writs, writPage = nil, 1
local WRIT_ICON = "Interface\\Icons\\INV_Scroll_03"
local WRIT_PAD, WRIT_HEAD, WRIT_BTN, WRIT_DAY_H, WRIT_ROW, WRIT_PER = 8, 28, 30, 50, 32, 7
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"

-- A button whose text changes takes its text's width again.
local function refit(b, min)
    local w = b.text and b.text.GetStringWidth and b.text:GetStringWidth()
    if type(w) == "number" then b:SetWidth(math.max(min or 60, math.floor(w + 24))) end
end

local function writDayTip(self)
    local day = self.day
    if not (day and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.WRIT_TIP_DAY:format(day.d, day.writs))
    if day.ready then GameTooltip:AddLine(L.WRIT_TIP_READY, S.GOOD[1], S.GOOD[2], S.GOOD[3], true)
    elseif day.units > 0 then
        GameTooltip:AddLine(L.WRIT_TIP_MAIL:format(day.units, day.stacks), 1, 1, 1, true)
    end
    if day.miss > 0 then GameTooltip:AddLine(L.WRIT_TIP_NONE:format(day.miss), 0.7, 0.7, 0.7, true) end
    if day.late then
        GameTooltip:AddLine(L.WRIT_LATE:format(day.d, math.max(0, math.floor(day.expire))), S.BAD[1], S.BAD[2], S.BAD[3], true)
    end
    if day.units > 0 then GameTooltip:AddLine(L.WRIT_TIP_CLICK, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function writAllTip(self)
    local card = self.card
    if not (card and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.WRIT_DAY:format(card.today.d, card.last))
    GameTooltip:AddLine(L.WRIT_ROOM:format(card.stacks, card.free), 1, 1, 1, true)
    if self.what == "fit" then GameTooltip:AddLine(L.WRIT_TIP_FIT, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function buildWrits(p)
    local f = CreateFrame("Frame", nil, p)
    S.Box(f, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(f, S.R_LG)
    local w = PANEL_W - 2 * S.PAD - 2 * WRIT_PAD
    -- the head: the title, with everything (or what fits in the bags) at its right
    f.all = S.Ghost(S.FitButton(f, L.WRIT_ALL:format(0), WRIT_HEAD, 60))
    f.all:SetPoint("TOPRIGHT", -WRIT_PAD, -WRIT_PAD)
    f.all:SetScript("OnClick", function(self) ns.TakeWrits(self.what or "all"); ns.Refresh() end)
    f.all:HookScript("OnEnter", writAllTip)
    f.all:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.icon = S.IconBox(f, 16, WRIT_ICON)
    f.icon:SetPoint("LEFT", f, "TOPLEFT", WRIT_PAD, -(WRIT_PAD + WRIT_HEAD / 2))
    f.title = S.Text(f, 12, S.GOLD_DIM, nil, "bold")
    f.title:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.title:SetPoint("RIGHT", f.all, "LEFT", -6, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.title:SetText(S.Upper(L.WRIT_TITLE))
    f.today = S.Primary(S.Button(f, w, WRIT_BTN))
    f.today:SetPoint("TOPLEFT", WRIT_PAD, -(WRIT_PAD + WRIT_HEAD + 4))
    f.today:SetScript("OnClick", function(self) ns.TakeWrits(self.what or "today"); ns.Refresh() end)
    -- the ribbon: seven days a page
    f.ribbon = CreateFrame("Frame", nil, f)
    f.ribbon:SetPoint("TOPLEFT", f.today, "BOTTOMLEFT", 0, -6)
    f.ribbon:SetSize(w, WRIT_DAY_H)
    local function arrow(text, step)
        local b = S.Button(f.ribbon, 20, WRIT_DAY_H)
        b:SetText(text)
        b:SetScript("OnClick", function() writPage = writPage + step; ns.Refresh() end)
        return b
    end
    f.prev, f.next = arrow("«", -1), arrow("»", 1)
    f.prev:SetPoint("LEFT")
    f.next:SetPoint("RIGHT")
    f.cells = {}
    for i = 1, WRIT_PER do
        local b = CreateFrame("Button", nil, f.ribbon)
        S.Box(b, S.RAISED, S.EDGE, S.R_MD)
        b.kind = "normal"
        b.wd = S.Text(b, 12, S.MUTED)
        b.wd:SetPoint("TOP", 0, -3)
        b.dn = S.Text(b, 13, nil, nil, "bold")
        b.dn:SetPoint("TOP", 0, -17)
        b.mark = S.Text(b, 12)
        b.mark:SetPoint("BOTTOM", 0, 3)
        b:SetScript("OnClick", function(self) if self.day then ns.TakeWrits(self.day.d); ns.Refresh() end end)
        b:SetScript("OnEnter", writDayTip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        S.FollowEnabled(b, function(self, on) self.wd:SetAlpha(on and 1 or 0.5); self.dn:SetAlpha(on and 1 or 0.5) end)
        f.cells[i] = b
    end
    -- letters that run out before their day
    f.lateBtn = S.Ghost(S.FitButton(f, L.WRIT_LATE_TAKE, WRIT_ROW - 2, 60))
    f.lateBtn:SetScript("OnClick", function() ns.TakeWrits("late"); ns.Refresh() end)
    f.late = S.Text(f, 12, S.WARN)
    f.late:SetJustifyH("LEFT")
    f.late:SetWordWrap(true)
    f.late:SetMaxLines(2)
    return f
end

-- Shows the card for what ns.WritCard says, or hides it; the stats under it follow.
local function refreshWrits()
    local ok, card = pcall(ns.WritCard)
    if not ok then card = nil end
    local p = pages[1]
    if card and not writs then
        writs = buildWrits(p)
        writs:SetPoint("TOPLEFT", takeRow, "BOTTOMLEFT", 0, -8)
        writs:SetPoint("TOPRIGHT", takeRow, "BOTTOMRIGHT", 0, -8)
    end
    ns.cardsUnder = card and writs or takeRow
    if not writs then return end
    writs:SetShown(card ~= nil)
    if not card then return end
    local f, busy = writs, ns.taking ~= nil
    local w = PANEL_W - 2 * S.PAD - 2 * WRIT_PAD
    local h = WRIT_PAD + WRIT_HEAD + 4 + WRIT_BTN
    local today = card.today
    f.ribbon:SetShown(card.pinned)
    f.all:SetShown(card.pinned)
    f.all.card = card
    f.late:Hide()
    f.lateBtn:Hide()
    if not card.pinned then
        f.today.what = "all"
        f.today:SetText(L.WRIT_TAKE:format(card.units))
        f.today:SetEnabled(not busy)
        f:SetHeight(h + WRIT_PAD)
        return
    end
    f.today.what = "today"
    f.today:SetText(today.ready and L.WRIT_TODAY_READY or L.WRIT_TODAY:format(today.units))
    f.today:SetEnabled(not busy and today.units > 0)
    -- everything, or the days that fit in the bags
    local n = #card.days
    local fits = card.fit >= n
    f.all.what = fits and "all" or "fit"
    f.all:SetText(fits and L.WRIT_ALL:format(card.units) or L.WRIT_FIT:format(card.fit))
    refit(f.all)
    f.all:SetEnabled(not busy and (fits or card.fit > 0))
    -- the ribbon
    local pagesN = math.max(1, math.ceil(n / WRIT_PER))
    writPage = math.max(1, math.min(pagesN, writPage))
    local paged = pagesN > 1
    f.prev:SetShown(paged)
    f.next:SetShown(paged)
    f.prev:SetEnabled(writPage > 1)
    f.next:SetEnabled(writPage < pagesN)
    local left = paged and 24 or 0
    local shown = paged and WRIT_PER or math.max(1, n)
    local cw = math.floor((w - 2 * left - (shown - 1) * 4) / shown)
    for i, b in ipairs(f.cells) do
        local day = card.days[(writPage - 1) * WRIT_PER + i]
        b.day = day
        b:SetShown(day ~= nil and i <= shown)
        if day then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", left + (i - 1) * (cw + 4), 0)
            b:SetSize(cw, WRIT_DAY_H)
            b.wd:SetText(day.wd)
            b.dn:SetText(tostring(day.dn))
            if day.ready then b.mark:SetText(TICK)
            elseif day.units > 0 then b.mark:SetText((day.late and "|cffff5a4a!|r " or "") .. "x" .. day.units)
            else b.mark:SetText("|cff808080-|r") end
            b:SetEnabled(not busy and day.units > 0)
        end
    end
    h = h + 6 + WRIT_DAY_H
    local late = card.late[1]
    if late then
        f.late:Show()
        f.lateBtn:Show()
        f.lateBtn:SetEnabled(not busy)
        f.lateBtn:ClearAllPoints()
        f.lateBtn:SetPoint("TOPRIGHT", -WRIT_PAD, -(h + 4))
        f.late:ClearAllPoints()
        f.late:SetPoint("LEFT", f, "TOPLEFT", WRIT_PAD, -(h + 4 + (WRIT_ROW - 2) / 2))
        f.late:SetPoint("RIGHT", f.lateBtn, "LEFT", -6, 0)
        f.late:SetText(L.WRIT_LATE:format(late.d, math.max(0, math.floor(late.expire))))
        h = h + 4 + WRIT_ROW - 2
    end
    f:SetHeight(h + WRIT_PAD)
end
ns.RefreshWrits = refreshWrits
-- For the tests and previews: the card's frame, once it was built.
function ns.WritFrame() return writs end

-- The route of Gulli Craft Profit ---------------------------------------------------------------

-- The card under the writs' card (or the tiles): the nearest stage's things in one click, a
-- stage at a time on the ribbon, everything, or the stages that fit in the bags. Built when a
-- route first shows and hidden (no height) whenever ns.RouteCard gives nil: no Craft Profit, no
-- route with purchases, nothing of it in the letters.
local route, routePage = nil, 1
local ROUTE_ICON = "Interface\\Icons\\INV_Misc_Map_01"
local ROUTE_CELL_H, ROUTE_PER, ROUTE_LINE = 58, 5, 18

local function span(s) return s.from .. "-" .. s.to end

local function routeItemName(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = f and f(id)
    return type(name) == "string" and name or ("#" .. id)
end
local function routeIcon(id)
    if not id then return nil end
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id) or nil
end

local function routeStageTip(self)
    local s = self.stage
    if not (s and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.ROUTE_TIP_STAGE:format(span(s)) .. (s.name and (": " .. s.name) or ""))
    if s.ready then GameTooltip:AddLine(L.ROUTE_TIP_READY, S.GOOD[1], S.GOOD[2], S.GOOD[3], true) end
    for _, it in ipairs(s.items) do
        local c = it.have >= it.need and S.TEXT or S.WARN
        GameTooltip:AddDoubleLine(routeItemName(it.id), it.have .. " / " .. it.need, 1, 1, 1, c[1], c[2], c[3])
    end
    if s.units > 0 then GameTooltip:AddLine(L.WRIT_TIP_MAIL:format(s.units, s.stacks), 1, 1, 1, true) end
    if s.miss > 0 then GameTooltip:AddLine(L.WRIT_TIP_NONE:format(s.miss), 0.7, 0.7, 0.7, true) end
    if s.late then
        GameTooltip:AddLine(L.ROUTE_LATE:format(span(s), math.max(0, math.floor(s.expire))), S.BAD[1], S.BAD[2], S.BAD[3], true)
    end
    if s.units > 0 then GameTooltip:AddLine(L.ROUTE_TIP_CLICK, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function routeAllTip(self)
    local card = self.card
    if not (card and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(card.prof .. " " .. card.from .. "-" .. card.to)
    GameTooltip:AddLine(L.WRIT_ROOM:format(card.stacks, card.free), 1, 1, 1, true)
    if self.what == "fit" then GameTooltip:AddLine(L.ROUTE_TIP_FIT, 1, 0.82, 0, true) end
    GameTooltip:Show()
end

local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local function buildRoute(p)
    local f = CreateFrame("Frame", nil, p)
    S.Box(f, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(f, S.R_LG)
    local w = PANEL_W - 2 * S.PAD - 2 * WRIT_PAD
    f.all = S.Ghost(S.FitButton(f, L.WRIT_ALL:format(0), WRIT_HEAD, 60))
    f.all:SetPoint("TOPRIGHT", -WRIT_PAD, -WRIT_PAD)
    f.all:SetScript("OnClick", function(self) ns.TakeRoute(f.prof, self.what or "all"); ns.Refresh() end)
    f.all:HookScript("OnEnter", routeAllTip)
    f.all:HookScript("OnLeave", hideTip)
    f.icon = S.IconBox(f, 16, ROUTE_ICON)
    f.icon:SetPoint("LEFT", f, "TOPLEFT", WRIT_PAD, -(WRIT_PAD + WRIT_HEAD / 2))
    -- the head names the profession; with two routes here it is the list to pick one from
    f.head = CreateFrame("Button", nil, f)
    f.head:SetHeight(WRIT_HEAD)
    f.head:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.head:SetPoint("RIGHT", f.all, "LEFT", -6, 0)
    f.title = S.Text(f.head, 12, S.GOLD_DIM, nil, "bold")
    f.title:SetAllPoints()
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.head:SetScript("OnClick", function(self)
        local items = {}
        for _, r in ipairs(self.routes or {}) do
            items[#items + 1] = { text = r.prof, icon = r.icon, on = r.on,
                                  pick = function() ns.routeProf = r.prof; routePage = 1; ns.Refresh() end }
        end
        if #items > 1 then S.PickMenu(self, items, 200) end
    end)
    f.head:SetScript("OnEnter", function(self)
        if #(self.routes or {}) > 1 and GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.ROUTE_PICK)
            GameTooltip:Show()
        end
    end)
    f.head:SetScript("OnLeave", hideTip)
    f.take = S.Primary(S.Button(f, w, WRIT_BTN))
    f.take:SetPoint("TOPLEFT", WRIT_PAD, -(WRIT_PAD + WRIT_HEAD + 4))
    f.take:SetScript("OnClick", function() ns.TakeRoute(f.prof, "next"); ns.Refresh() end)
    -- the ribbon: five stages a page
    f.ribbon = CreateFrame("Frame", nil, f)
    f.ribbon:SetPoint("TOPLEFT", f.take, "BOTTOMLEFT", 0, -6)
    f.ribbon:SetSize(w, ROUTE_CELL_H)
    local function arrow(text, step)
        local b = S.Button(f.ribbon, 20, ROUTE_CELL_H)
        b:SetText(text)
        b:SetScript("OnClick", function() routePage = routePage + step; ns.Refresh() end)
        return b
    end
    f.prev, f.next = arrow("«", -1), arrow("»", 1)
    f.prev:SetPoint("LEFT")
    f.next:SetPoint("RIGHT")
    f.cells = {}
    for i = 1, ROUTE_PER do
        local b = CreateFrame("Button", nil, f.ribbon)
        S.Box(b, S.RAISED, S.EDGE, S.R_MD)
        b.kind = "normal"
        b.span = S.Text(b, 12, S.MUTED)
        b.span:SetPoint("TOP", 0, -3)
        b.pic = S.IconBox(b, 18, ROUTE_ICON)
        b.pic:SetPoint("TOP", 0, -18)
        b.mark = S.Text(b, 12)
        b.mark:SetPoint("BOTTOM", 0, 3)
        b:SetScript("OnClick", function(self) if self.stage then ns.TakeRoute(f.prof, self.stage.k); ns.Refresh() end end)
        b:SetScript("OnEnter", routeStageTip)
        b:SetScript("OnLeave", hideTip)
        S.FollowEnabled(b, function(self, on) self.span:SetAlpha(on and 1 or 0.5); self.pic:SetAlpha(on and 1 or 0.5) end)
        f.cells[i] = b
    end
    local function line(color)
        local t = S.Text(f, 12, color)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        return t
    end
    f.bags, f.miss = line(S.MUTED), line(S.WARN)
    f.lateBtn = S.Ghost(S.FitButton(f, L.WRIT_LATE_TAKE, WRIT_ROW - 2, 60))
    f.lateBtn:SetScript("OnClick", function() ns.TakeRoute(f.prof, "late"); ns.Refresh() end)
    f.late = S.Text(f, 12, S.WARN)
    f.late:SetJustifyH("LEFT")
    f.late:SetWordWrap(true)
    f.late:SetMaxLines(2)
    return f
end

-- Shows the card for what ns.RouteCard says, or hides it; returns the frame the stats follow.
local function refreshRoute(above)
    local ok, card = pcall(ns.RouteCard)
    if not ok then card = nil end
    local p = pages[1]
    if card and not route then route = buildRoute(p) end
    if not route then return above end
    route:SetShown(card ~= nil)
    if not card then return above end
    route:ClearAllPoints()
    route:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -8)
    route:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -8)
    local f, busy = route, ns.taking ~= nil
    local w = PANEL_W - 2 * S.PAD - 2 * WRIT_PAD
    local h = WRIT_PAD + WRIT_HEAD + 4 + WRIT_BTN
    f.prof = card.prof
    f.head.routes = card.routes
    f.icon.tex:SetTexture(card.icon or ROUTE_ICON)
    local nxt = card.next
    f.take:SetText(L.ROUTE_TAKE:format(span(nxt), nxt.units))
    f.take:SetEnabled(not busy)
    -- everything, or the stages that fit in the bags
    local n = #card.stages
    local fits = card.fit >= n
    f.all.card = card
    f.all.what = fits and "all" or "fit"
    f.all:SetText(fits and L.WRIT_ALL:format(card.units) or L.ROUTE_FIT:format(card.fit))
    refit(f.all)
    f.all:SetEnabled(not busy and (fits or card.fit > 0))
    -- the head: the profession with the route's range, the range dropped where it would be cut
    local more = #card.routes > 1 and "  »" or ""
    f.title:SetText(S.Upper(card.prof) .. " " .. card.from .. "-" .. card.to .. more)
    local tw, aw = f.title.GetStringWidth and f.title:GetStringWidth(), f.all:GetWidth()
    if type(tw) == "number" and type(aw) == "number" and tw > w - 16 - 12 - aw then f.title:SetText(S.Upper(card.prof) .. more) end
    -- the ribbon
    local pagesN = math.max(1, math.ceil(n / ROUTE_PER))
    routePage = math.max(1, math.min(pagesN, routePage))
    local paged = pagesN > 1
    f.prev:SetShown(paged)
    f.next:SetShown(paged)
    f.prev:SetEnabled(routePage > 1)
    f.next:SetEnabled(routePage < pagesN)
    local left = paged and 24 or 0
    local shown = paged and ROUTE_PER or math.max(1, n)
    local cw = math.floor((w - 2 * left - (shown - 1) * 4) / shown)
    for i, b in ipairs(f.cells) do
        local s = card.stages[(routePage - 1) * ROUTE_PER + i]
        b.stage = s
        b:SetShown(s ~= nil and i <= shown)
        if s then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", left + (i - 1) * (cw + 4), 0)
            b:SetSize(cw, ROUTE_CELL_H)
            b.span:SetText(span(s))
            local pic = routeIcon(s.out)
            b.pic.tex:SetTexture(pic or ROUTE_ICON)
            if s.ready then b.mark:SetText(TICK)
            elseif s.units > 0 then
                b.mark:SetText((s.late and "|cffff5a4a!|r " or "") .. (s.miss > 0 and (S.Hex(S.WARN) .. "x" .. s.units .. "|r") or ("x" .. s.units)))
            else b.mark:SetText("|cff808080-|r") end
            b:SetEnabled(not busy and s.units > 0)
        end
    end
    h = h + 6 + ROUTE_CELL_H
    local function put(t, text, color)
        t:SetShown(text ~= nil)
        if not text then return end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", WRIT_PAD, -(h + 5))
        t:SetPoint("RIGHT", -WRIT_PAD, 0)
        t:SetText(text)
        if color then t:SetTextColor(color[1], color[2], color[3], 1) end
        h = h + 5 + ROUTE_LINE - 5
    end
    put(f.bags, L.ROUTE_BAGS:format(card.free, nxt.stacks), nxt.stacks > card.free and S.WARN or S.MUTED)
    local short = card.short
    put(f.miss, short and L.ROUTE_MISS:format(span(short), short.miss) or nil)
    local late = card.late[1]
    f.late:SetShown(late ~= nil)
    f.lateBtn:SetShown(late ~= nil)
    if late then
        f.lateBtn:SetEnabled(not busy)
        f.lateBtn:ClearAllPoints()
        f.lateBtn:SetPoint("TOPRIGHT", -WRIT_PAD, -(h + 4))
        f.late:ClearAllPoints()
        f.late:SetPoint("LEFT", f, "TOPLEFT", WRIT_PAD, -(h + 4 + (WRIT_ROW - 2) / 2))
        f.late:SetPoint("RIGHT", f.lateBtn, "LEFT", -6, 0)
        f.late:SetText(L.ROUTE_LATE:format(span(late), math.max(0, math.floor(late.expire))))
        h = h + 4 + WRIT_ROW - 2
    end
    f:SetHeight(h + WRIT_PAD)
    return f
end
-- For the tests and previews: the card's frame, once it was built.
function ns.RouteFrame() return route end

-- Refresh -------------------------------------------------------------------------------------

function ns.Refresh()
    if settings and settings:IsShown() and ns.RefreshSettings then ns.RefreshSettings() end
    if not panel or not panel:IsShown() then return end
    local s = ns.Summary()
    stats.tiles[1]:Set(S.MoneyText(s.money), nil, L.ST_BOX:format(s.items))
    stats.tiles[2]:Set(S.MoneyText(ns.visit.money), nil, L.ST_VISIT:format(ns.visit.items))
    local lines = {}
    if s.cod > 0 then lines[#lines + 1] = L.COD:format(s.cod) end
    if s.more > 0 then lines[#lines + 1] = L.MORE:format(s.more) end
    if ns.taking and ns.taking.waiting then lines[#lines + 1] = L.WAITING end
    if ns.visit.money > 0 or ns.visit.items > 0 then
        if ns.visit.sold > 0 then lines[#lines + 1] = L.VISIT_SOLD:format(S.MoneyText(ns.visit.sold)) end
    end
    summary:SetText(table.concat(lines, "\n"))
    summary:SetShown(#lines > 0)
    takeBtn:SetEnabled(not ns.taking and (s.items > 0 or s.money > 0 or s.more > 0))
    takeBtn:SetText(ns.taking and L.TAKING or L.TAKE_ALL)
    for _, b in ipairs(takeRow.buttons) do
        local info = ns.InboxKindInfo(b.kind)
        b.info = info
        b:Set({ icon = info.icon, title = L["KIND_" .. b.kind:upper()], count = info.total })
        b:SetEnabled(not ns.taking and info.stacks > 0)
    end
    drawTakeMenu()

    refreshWrits()
    -- the route's card stands under the writs' card, and the stats under both
    local under = refreshRoute(ns.cardsUnder or takeRow)
    stats:ClearAllPoints()
    stats:SetPoint("TOPLEFT", under, "BOTTOMLEFT", 0, -8)
    stats:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT", 0, -8)

    local list = ns.Letters()
    -- a letter that came or went moves the numbers the ticks are kept by
    if ns.lettersShown ~= #list then wipe(selected) end
    ns.lettersShown = #list
    local n, keep = 0, {}
    for _, h in ipairs(list) do if selected[h.i] then n = n + 1; keep[h.i] = true end end
    for i in pairs(selected) do if not keep[i] then selected[i] = nil end end
    letters:SetData(list)
    noLetters:SetShown(#list == 0)
    takeSel:SetText(L.TAKE_SELECTED:format(n))
    takeSel:SetEnabled(n > 0 and not ns.taking)

    picked = ns.Game.Fold(ns.SendState().to)
    local nm = ns.Names(search and search:GetText())
    names:SetData(nm)
    noNames:SetShown(#nm == 0)
    -- the tiles and the gold work from any tab: a click opens the send tab itself
    for _, b in ipairs(attachRow.buttons) do
        local info = ns.KindInfo(b.kind)
        b.info = info
        b:Set({ icon = info.icon, title = L["KIND_" .. b.kind:upper()], count = info.going })
        b:SetEnabled(info.stacks > 0 and info.going > 0)
    end
    local gold = ns.GoldToSend()
    goldBtn:SetEnabled(gold > 0)
    goldBtn:SetText(L.ALL_GOLD:format(S.MoneyText(gold)))
    refreshRules()
    ns.RefreshSend()
end

local function showPage(i)
    for j, p in ipairs(pages) do p:SetShown(i == j) end
    if i == 2 and MailFrameTab2 and MailFrameTab2.Click then MailFrameTab2:Click() end
    ns.Refresh()
end

local function buildPanel()
    panel = S.Window("GulliMailPanel", L.TITLE, PANEL_W, PANEL_H)
    local body = panel.body
    tabs = S.PageTabs(body, { L.TAB_LETTERS, L.TAB_WRITE }, math.floor((PANEL_W - 2 * S.PAD - 4) / 2), showPage, nil,
        { S.TAB.mail, S.TAB.write })
    for i = 1, 2 do
        local p = CreateFrame("Frame", nil, body)
        p:SetPoint("TOPLEFT", 0, -30 - S.GAP)
        p:SetPoint("BOTTOMRIGHT")
        pages[i] = p
    end

    -- Letters
    local p = pages[1]
    takeBtn = S.Primary(S.Button(p, 1, 34))
    takeBtn:SetPoint("TOPLEFT")
    takeBtn:SetPoint("TOPRIGHT")
    takeBtn:SetScript("OnClick", function() ns.TakeAll(); ns.Refresh() end)
    takeRow = kindTiles(p, clickTake, takeTip)
    for _, b in ipairs(takeRow.buttons) do b:HookScript("OnLeave", lightTile) end
    takeRow:SetPoint("TOPLEFT", takeBtn, "BOTTOMLEFT", 0, -6)
    takeRow:SetPoint("TOPRIGHT", takeBtn, "BOTTOMRIGHT", 0, -6)
    stats = S.StatRow(p, { "", "" }, 56, { "Interface\\Icons\\INV_Letter_15", "Interface\\Icons\\INV_Misc_Coin_01" })
    stats:SetPoint("TOPLEFT", takeRow, "BOTTOMLEFT", 0, -8)
    stats:SetPoint("TOPRIGHT", takeRow, "BOTTOMRIGHT", 0, -8)
    stats:Layout(PANEL_W - 2 * S.PAD)
    summary = S.Note(p, 12)
    summary:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -6)
    summary:SetPoint("RIGHT")
    summary:SetMaxLines(6)
    takeSel = S.Button(p, 1, 30)
    takeSel:SetPoint("BOTTOMLEFT")
    takeSel:SetPoint("BOTTOMRIGHT")
    takeSel:SetScript("OnClick", function()
        local list = {}
        for i in pairs(selected) do list[#list + 1] = i end
        wipe(selected)
        ns.TakeAll(list)
        ns.Refresh()
    end)
    local card = S.Card(p, nil)
    card:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -(8 + 16 * 2))
    card:SetPoint("BOTTOMRIGHT", takeSel, "TOPRIGHT", 0, 8)
    letters = S.List(card.body, 40, makeLetter, fillLetter)
    letters:SetPoint("TOPLEFT")
    letters:SetPoint("BOTTOMRIGHT", -10, 0)
    noLetters = S.Empty(card.body)
    noLetters:Set(L.NO_LETTERS, "")

    -- Write
    p = pages[2]
    search = S.Edit(p, 1, 28)
    search:SetPoint("TOPLEFT")
    search:SetPoint("TOPRIGHT")
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.SEARCH)
    search:SetScript("OnTextChanged", function() ns.Refresh() end)
    tools = CreateFrame("Frame", nil, p)
    tools:SetPoint("BOTTOMLEFT")
    tools:SetPoint("BOTTOMRIGHT")
    rulesBox = CreateFrame("Frame", nil, tools)
    rulesBox:SetPoint("TOPLEFT")
    rulesBox:SetPoint("TOPRIGHT")
    local head = S.Text(rulesBox, 12, S.GOLD_DIM, nil, "bold")
    head:SetPoint("TOPLEFT", 2, -3)
    head:SetText(S.Upper(L.RULES_TITLE))
    local edit = S.Ghost(S.FitButton(rulesBox, L.RULES_EDIT, 20, 40))
    edit:SetPoint("TOPRIGHT", 0, 0)
    edit:SetScript("OnClick", function() ns.ShowRules() end)
    rulesMore = S.Text(rulesBox, 12, S.FAINT)
    rulesMore:SetPoint("RIGHT", edit, "LEFT", -6, 0)
    head:SetPoint("RIGHT", rulesMore, "LEFT", -6, 0)
    head:SetWordWrap(false)
    head:SetJustifyH("LEFT")
    for i = 1, RULES_MAX do
        local r = makeRuleRow(rulesBox)
        r:SetPoint("TOPLEFT", 0, -(RULES_HEAD + (i - 1) * (RULE_H + 4)))
        r:SetPoint("TOPRIGHT", 0, -(RULES_HEAD + (i - 1) * (RULE_H + 4)))
        ruleRows[i] = r
    end
    attachRow = kindTiles(tools, ns.AttachKind, kindTip, true)
    layoutTools(0)
    goldBtn = S.Button(tools, 1, 30)
    S.SetButtonIcon(goldBtn, GOLD_ICON)
    goldBtn:SetPoint("TOPLEFT", attachRow, "BOTTOMLEFT", 0, -6)
    goldBtn:SetPoint("TOPRIGHT", attachRow, "BOTTOMRIGHT", 0, -6)
    goldBtn:SetScript("OnClick", function() ns.FillGold(); ns.Refresh() end)
    -- our own Send: a click on the game's button, with what the letter holds beside it
    sendBtn = S.Primary(S.Button(tools, SEND_W, SEND_H))
    sendBtn:SetPoint("BOTTOMRIGHT")
    sendBtn:SetText(L.SEND)
    sendBtn:SetScript("OnClick", function() ns.Send() end)
    sendLine = S.Text(tools, 12, S.MUTED)
    sendLine:SetPoint("LEFT", tools, "BOTTOMLEFT", 2, SEND_H / 2)
    sendLine:SetPoint("RIGHT", sendBtn, "LEFT", -8, 0)
    sendLine:SetJustifyH("LEFT")
    sendLine:SetWordWrap(true)
    sendLine:SetMaxLines(2)
    local nameCard = S.Card(p, L.SEND_TO)
    nameCard:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
    nameCard:SetPoint("BOTTOMRIGHT", tools, "TOPRIGHT", 0, 8)
    names = S.List(nameCard.body, 30, makeName, fillName)
    names:SetPoint("TOPLEFT")
    names:SetPoint("BOTTOMRIGHT", -10, 0)
    -- Before any alt or letter is known the list is empty; say how it fills.
    noNames = S.Empty(nameCard.body)
    noNames:Set(L.NO_NAMES, L.NO_NAMES_SUB)

    showPage(1)
    panel:SetScript("OnShow", function() ns.Refresh() end)
end

-- The panel sits right of the open letter when there is one, else right of the mailbox, so it
-- never covers the letter the player is reading.
function ns.PanelAnchor()
    if OpenMailFrame and OpenMailFrame:IsShown() then return OpenMailFrame end
    return MailFrame
end

local function place()
    if not panel then return end
    local to = ns.PanelAnchor()
    panel:ClearAllPoints()
    if to then panel:SetPoint("TOPLEFT", to, "TOPRIGHT", 8, 0) else panel:SetPoint("CENTER") end
end

local hooked
function ns.ShowPanel()
    if not panel then buildPanel() end
    if not hooked and OpenMailFrame and OpenMailFrame.HookScript then
        hooked = true
        OpenMailFrame:HookScript("OnShow", place)
        OpenMailFrame:HookScript("OnHide", place)
    end
    if not ns.sendHooked and SendMailFrame and SendMailFrame.HookScript then
        ns.sendHooked = true
        SendMailFrame:HookScript("OnShow", function() ns.Refresh() end)
        SendMailFrame:HookScript("OnHide", function() ns.Refresh() end)
    end
    place()
    panel:Show()
end

function ns.HidePanel() if panel then panel:Hide() end end
function ns.ShowTab(i) if tabs then tabs:Select(i) end end

-- Settings window -----------------------------------------------------------------------------

local function makeLog(r)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 4, 0)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetWordWrap(false)
end

local function fillLog(r, e)
    local when = date and date("%d.%m %H:%M", e.t) or tostring(e.t)
    local what = {}
    if e.money > 0 then what[#what + 1] = S.MoneyText(e.money) end
    if e.items > 0 then what[#what + 1] = L.N_ITEMS:format(e.items) end
    r.text:SetText(S.Hex(S.FAINT) .. when .. "|r  " .. e.sender .. "  " .. table.concat(what, ", "))
end

-- A name being typed is saved before a click changes the list: the row may hold another rule after it.
local function settle()
    for _, r in ipairs(rulesList and rulesList.rows or {}) do
        if r.to.HasFocus and r.to:HasFocus() then r.to:ClearFocus() end
    end
end
-- A button of a row: its rule as it was clicked, once the typing is saved.
local function ruleClick(fn)
    return function(self, button)
        local rule = self:GetParent().rule
        settle()
        if rule then fn(rule, button); ns.Refresh() end
    end
end

-- A mailing rule: the kind (a click turns to the next, a right-click back), the recipient
-- (typed, or the next own character from the button beside it), an on/off switch, and Remove
-- for the player's own rules. The line under it says where a rule comes from.
local function makeRule(r)
    r.kind = S.Button(r, 150, 30)
    r.kind:SetPoint("TOPLEFT", 4, -6)
    r.kind:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.kind:SetScript("OnClick", ruleClick(function(rule, button)
        if not rule.auto then ns.CycleRuleKind(rule.index, button == "RightButton") end
    end))
    r.arrow = S.Text(r, 14, S.FAINT)
    r.arrow:SetPoint("LEFT", r.kind, "RIGHT", 6, 0)
    r.arrow:SetText("»")
    r.on = S.Switch(r)
    r.on:SetPoint("RIGHT", -4, 0)
    r.on:SetScript("OnClick", ruleClick(function(rule) ns.SetRuleOn(rule, rule.off and true or false) end))
    r.pick = S.Button(r, 30, 30)
    r.pick:SetPoint("RIGHT", r.on, "LEFT", -10, 0)
    r.pick:SetPoint("TOP", r.kind, "TOP")
    S.SetButtonIcon(r.pick, S.TAB.char)
    r.pick.btnIcon:ClearAllPoints()
    r.pick.btnIcon:SetPoint("CENTER")
    r.pick:SetScript("OnClick", ruleClick(ns.CycleRuleTo))
    r.pick:SetScript("OnEnter", function(self)
        if GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.PICK_OWN)
            GameTooltip:Show()
        end
    end)
    r.pick:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.to = S.Edit(r, 120, 30)
    r.to:SetPoint("LEFT", r.arrow, "RIGHT", 6, 0)
    r.to:SetPoint("RIGHT", r.pick, "LEFT", -6, 0)
    r.to:SetJustifyH("LEFT")
    S.Placeholder(r.to, L.RULE_NAME)
    local function save(self)
        local rule = self:GetParent().rule
        if rule and strtrim(self:GetText() or "") ~= (rule.to or "") then ns.SetRuleTo(rule, self:GetText()); ns.Refresh() end
    end
    r.to:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    r.to:SetScript("OnEditFocusLost", save)
    r.to:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    r.why = S.Text(r, 12, S.FAINT)
    r.why:SetPoint("TOPLEFT", r.kind, "BOTTOMLEFT", 4, -4)
    r.why:SetWordWrap(false)
    r.del = S.Ghost(S.FitButton(r, L.REMOVE, 20, 40))
    r.del:SetPoint("TOPRIGHT", r.pick, "BOTTOMRIGHT", 0, -2)
    r.del:SetScript("OnClick", ruleClick(function(rule) ns.RemoveRule(rule.index) end))
    r.why:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
end

local function fillRule(r, rule)
    r.rule = rule
    r.kind:SetText(L["KIND_" .. rule.kind:upper()])
    S.SetButtonIcon(r.kind, ns.KindIcon(rule.kind))
    if not (r.to.HasFocus and r.to:HasFocus()) and r.to:GetText() ~= rule.to then r.to:SetText(rule.to or "") end
    r.on:SetChecked(not rule.off)
    r.del:SetShown(not rule.auto)
    local why
    if rule.off then why = L.RULE_OFF
    elseif rule.auto then why = ns.RuleWhy(rule)
    elseif (rule.to or "") == "" then why = L.RULE_NO_NAME
    else why = L.RULE_OWN end
    r.why:SetText(why)
    r:SetAlpha(rule.off and 0.6 or 1)
end

function ns.RefreshSettings()
    if not settings then return end
    local rules = ns.Rules()
    rulesList:SetData(rules)
    rulesEmpty:SetShown(#rules == 0)
    logList:SetData(ns.db.log)
    logEmpty:SetShown(#ns.db.log == 0)
end

-- The panel's switch on top, then two pages: the mailing rules (Add a rule in the footer) and
-- the log with one line about Take all.
local function buildSettings()
    settings = S.Window("GulliMailFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    local body, width = settings.body, settings.inner[1]
    local card, h = S.SettingsCard(body, nil, {
        { L.OPT_PANEL, nil, function() return ns.db.panel end, function(v) ns.db.panel = v; ns.Refresh() end,
          icon = ns.OPT_ICON.panel },
    })
    card:SetPoint("TOPLEFT")
    card:SetPoint("TOPRIGHT")
    card:SetHeight(h)
    local footer = S.Footer(settings)
    addBtn = footer:Add(S.Primary(S.FitButton(footer, L.ADD_RULE, 32, 140)))
    addBtn:SetScript("OnClick", function() settle(); ns.AddRule(); ns.Refresh() end)
    setPages = {}
    setTabs = S.PageTabs(body, { L.TAB_RULES, L.TAB_LOG }, math.floor((width - 4) / 2), function(i)
        for j, pg in ipairs(setPages) do pg:SetShown(i == j) end
        footer:SetShown(i == 1)
        ns.RefreshSettings()
    end, nil, { S.TAB.rules, S.TAB.recent })
    setTabs.frame:ClearAllPoints()
    setTabs.frame:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -S.GAP)
    for i = 1, 2 do
        local pg = CreateFrame("Frame", nil, body)
        pg:SetPoint("TOPLEFT", setTabs.frame, "BOTTOMLEFT", 0, -S.GAP)
        pg:SetPoint("BOTTOMRIGHT")
        setPages[i] = pg
    end

    local rcard = S.Card(setPages[1], nil)
    rcard:SetAllPoints()
    local help = S.Note(rcard.body, 12)
    help:SetPoint("TOPLEFT", 2, 0)
    help:SetPoint("TOPRIGHT", -2, 0)
    help:SetText(L.RULES_HELP)
    help:SetMaxLines(3)
    rulesList = S.List(rcard.body, 62, makeRule, fillRule)
    rulesList:SetPoint("TOPLEFT", 0, -52)
    rulesList:SetPoint("BOTTOMRIGHT", -10, 0)
    rulesEmpty = S.Empty(rcard.body)
    rulesEmpty:Set(L.RULES_EMPTY, L.RULES_EMPTY_SUB)

    local hint = S.Note(setPages[2], 12)
    hint:SetPoint("BOTTOMLEFT", 2, 0)
    hint:SetPoint("BOTTOMRIGHT", -2, 0)
    hint:SetWidth(width - 4)
    hint:SetText(L.TAKE_HINT)
    local lcard = S.Card(setPages[2], L.LOG_TITLE, nil, "Interface\\Icons\\INV_Misc_PocketWatch_01")
    lcard:SetPoint("TOPLEFT")
    lcard:SetPoint("BOTTOMRIGHT", 0, 40)
    logList = S.List(lcard.body, 26, makeLog, fillLog)
    logList:SetPoint("TOPLEFT")
    logList:SetPoint("BOTTOMRIGHT", -10, 0)
    logEmpty = S.Empty(lcard.body)
    logEmpty:Set(L.LOG_EMPTY, "")
    setTabs:Select(1)
    settings:SetScript("OnShow", function() ns.RefreshSettings() end)
end

function ns.ShowLogTab() if setTabs then setTabs:Select(2) end end

-- The settings window on its Rules page (the link on the Write tab).
function ns.ShowRules()
    local w = ns.Window()
    if not w:IsShown() then S.ToggleWindow(w) end
    if setTabs then setTabs:Select(1) end
end

function ns.Toggle()
    if ns.open then
        if panel and panel:IsShown() then panel:Hide() else ns.ShowPanel() end
        return
    end
    S.ToggleWindow(ns.Window())
end

-- The settings window, for the hub (/gulli) to show inside it. The mailbox panel stays at the
-- mailbox.
function ns.Window()
    if not settings then buildSettings() end
    return settings
end
