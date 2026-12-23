-- The window has three pages. Status: the entries left this hour as one big number, a slot per
-- entry of the hour with the dungeon that holds it and when it frees, the group, and the runs
-- of the last day by character, with Reset in the footer. Runs: this character's run journal
-- to compare runs (time, boss splits, deaths, gold, XP, rare drops). Settings: alerts, the
-- group and the counter. The counter is a small badge on screen that opens the window.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, tabs, statusPage, runsPage, settingsPage, hero, groupRow, list, empty, entries
local resetBtn, footer, badge
local TIME_ICON = "Interface\\Icons\\Spell_Nature_TimeStop"
local page = 1
local SLOT_GAP, SLOTS_MAX, CHIPS_MAX = 6, 10, 6
local I = "Interface\\Icons\\"
-- A slot of the hour: a key while it is free, the clock (time, as everywhere) while it is taken.
local FREE_ICON, TAKEN_ICON = I .. "INV_Misc_Key_14", I .. "INV_Misc_PocketWatch_01"
local SLOT_ICON = 22

local function ago(t)
    return L.AGO:format(ns.Clock(time() - t))
end

---- The entry list -------------------------------------------------------------

local function makeRow(r)
    -- a dot marks a run that still holds a slot of the hour
    r.dot = S.Circle(r, 8, S.WARN, "ARTWORK")
    r.dot:SetPoint("TOPLEFT", 2, -9)
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", 16, -5)
    r.name:SetPoint("RIGHT", -110, 0)
    r.name:SetWordWrap(false)
    r.run = S.Text(r, 12, S.MUTED)
    r.run:SetPoint("BOTTOMLEFT", 16, 5)
    r.run:SetPoint("RIGHT", -110, 0)
    r.run:SetWordWrap(false)
    r.when = S.Text(r, 12, S.MUTED)
    r.when:SetPoint("RIGHT", -2, 0)
    r.when:SetJustifyH("RIGHT")
    r.head = S.Text(r, 12)
    r.head:SetPoint("LEFT", 6, 0)
end

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return S.Hex(S.TEXT) end
    return string.format("|cff%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
end

local function fillRow(r, e)
    local header = e.header
    r.head:SetShown(header)
    r.name:SetShown(not header); r.run:SetShown(not header); r.when:SetShown(not header)
    r.dot:SetShown(not header and time() - e.t < ns.HOUR)
    if header then
        S.Fill(r, S.RAISED)
        r.head:SetText(classHex(e.class) .. (e.char or "?") .. "|r  " .. S.Hex(S.FAINT) .. "(" .. e.count .. ")|r")
        return
    end
    S.Fill(r, S.CLEAR)
    r.name:SetText(e.name or "?")
    r.run:SetText(e.out and ns.RunText(e) or (S.Hex(S.GOOD) .. L.INSIDE .. "|r"))
    r.when:SetText(ago(e.t))
end

-- The runs of the last day, grouped by character (the player's first), the newest first.
function ns.ListItems(now)
    now = now or time()
    local byChar, chars, names, me = {}, {}, {}, {}
    for _, e in ipairs(ns.db.entries) do
        if now - e.t < ns.DAY then
            -- an entry of an older version has no `who`: this character's own goes with its new ones
            local c = ns.Mine(e) and me or e.who or e.char or "?"
            if not byChar[c] then byChar[c] = {}; names[c] = e.char or "?"; chars[#chars + 1] = c end
            if e.who then names[c] = e.char or names[c] end
            table.insert(byChar[c], e)
        end
    end
    table.sort(chars, function(a, b)
        if a == me then return b ~= me end
        if b == me then return false end
        if names[a] ~= names[b] then return names[a] < names[b] end
        return a < b
    end)
    local out = {}
    for _, c in ipairs(chars) do
        local runs = byChar[c]
        table.sort(runs, function(a, b) return a.t > b.t end)
        if #chars > 1 then out[#out + 1] = { header = true, char = names[c], class = runs[1].class, count = #runs } end
        for _, e in ipairs(runs) do out[#out + 1] = e end
    end
    return out
end

-- "Runs: 4 · 46:20 on average" over the runs of the list; the mean only of finished runs.
function ns.RunsHint(items)
    local n, sum, done = 0, 0, 0
    for _, e in ipairs(items) do
        if not e.header then
            n = n + 1
            if e.out then sum, done = sum + (e.secs or 0), done + 1 end
        end
    end
    if n == 0 then return "" end
    local text = L.RUNS_N:format(n)
    if done > 0 then text = text .. S.DOT .. L.SES_AVG:format(ns.Clock(sum / done)) end
    return text
end

---- The hero card: the number, the state and the slots of the hour ---------------

local function buildHero(parent, width)
    local c = S.Card(parent)
    c.big = S.Text(c, 28, S.GOOD, nil, "title")
    c.big:SetPoint("TOPLEFT", S.INSET + 2, -S.INSET - 4)
    c.dot = S.Circle(c, 8, S.GOOD, "ARTWORK")
    c.dot:SetPoint("TOPLEFT", S.INSET + 96, -S.INSET - 9)
    c.state = S.Text(c, 14)
    c.state:SetPoint("TOPLEFT", S.INSET + 112, -S.INSET - 4)
    c.state:SetPoint("RIGHT", -S.INSET, 0)
    c.state:SetWordWrap(false)
    c.sub = S.Text(c, 12, S.MUTED)
    c.sub:SetPoint("TOPLEFT", S.INSET + 112, -S.INSET - 26)
    c.sub:SetPoint("RIGHT", -S.INSET, 0)
    c.sub:SetWordWrap(false)
    c.slots = {}
    local function slot(i)
        local f = c.slots[i]
        if f then return f end
        f = CreateFrame("Frame", nil, c)
        -- A light tile like every other one: the darkest fill reads as a hole in the card.
        S.Box(f, S.RAISED, S.CARD_EDGE, S.R_MD)
        S.Depth(f, S.R_MD)
        f:SetHeight(50)
        f.icon = S.IconBox(f, SLOT_ICON, FREE_ICON)
        f.icon:SetPoint("TOP", 0, -6)
        f.icon:SetGlow(S.GOOD)
        f.clock = S.IconBox(f, 14, TAKEN_ICON)
        f.clock:SetPoint("TOPLEFT", 7, -22)
        f.name = S.Text(f, 12)
        f.name:SetWordWrap(false)
        f.time = S.Text(f, 12, S.MUTED)
        f.time:SetPoint("LEFT", f.clock, "RIGHT", 4, 0)
        f.track = f:CreateTexture(nil, "ARTWORK")
        f.track:SetColorTexture(1, 1, 1, 0.07)
        f.track:SetHeight(3)
        f.track:SetPoint("BOTTOMLEFT", 7, 7)
        f.track:SetPoint("BOTTOMRIGHT", -7, 7)
        f.fill = f:CreateTexture(nil, "OVERLAY")
        f.fill:SetHeight(3)
        f.fill:SetPoint("BOTTOMLEFT", 7, 7)
        -- Free: a key over the word, in the middle. Taken: the name, the time left and its bar.
        function f:Lay(free)
            self.name:ClearAllPoints()
            if free then
                self.name:SetPoint("BOTTOMLEFT", 3, 6)
                self.name:SetPoint("BOTTOMRIGHT", -3, 6)
                self.name:SetJustifyH("CENTER")
            else
                self.name:SetPoint("TOPLEFT", 7, -6)
                self.name:SetPoint("RIGHT", -5, 0)
                self.name:SetJustifyH("LEFT")
            end
            self.icon:SetShown(free)
            self.clock:SetShown(not free)
            self.time:SetShown(not free)
            self.track:SetShown(not free)
        end
        -- A long dungeon name is cut in its slot: the tooltip has all of it.
        f:SetScript("OnEnter", function(self)
            if not self.full or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.full)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c.slots[i] = f
        return f
    end
    function c:Set(s, slots)
        local tone = s.left == 0 and S.BAD or (s.left == 1 and S.WARN or S.GOOD)
        self.big:SetText(S.Hex(tone) .. s.leftHour .. "|r" .. S.Hex(S.FAINT) .. " / " .. s.limit .. "|r")
        self.dot:SetVertexColor(tone[1], tone[2], tone[3], 1)
        if s.left == 0 then
            self.state:SetText(L.NO_LEFT)
            self.sub:SetText(S.Emph(L.NEXT_IN:format(ns.Clock(s.wait))))
        else
            self.state:SetText(L.ALL_FREE)
            self.sub:SetText(s.nextFree > 0 and S.Emph(L.SLOT_NEXT:format(ns.Clock(s.nextFree))) or "")
        end
        S.SetBorder(self, s.left == 0 and S.BAD or S.CARD_EDGE)
        local n = math.min(#slots, SLOTS_MAX)
        local w = math.floor((width - 2 * S.INSET - (n - 1) * SLOT_GAP) / n)
        for i = 1, math.max(n, #self.slots) do
            local f = slot(i)
            local d = slots[i]
            f:SetShown(i <= n)
            if i <= n then
                f:ClearAllPoints()
                f:SetPoint("BOTTOMLEFT", S.INSET + (i - 1) * (w + SLOT_GAP), S.INSET)
                f:SetWidth(w)
                local a = S.Accent()
                if d.isFree then
                    f:Lay(true)
                    f.full = nil
                    f.name:SetText(S.Hex(S.GOOD) .. L.SLOT_FREE .. "|r")
                    f.time:SetText("")
                    f.fill:Hide()
                    S.SetBorder(f, S.CARD_EDGE)
                else
                    f:Lay(false)
                    f.full = d.name
                    f.name:SetText(d.name or "?")
                    f.time:SetText(ns.Clock(d.free))
                    local c2 = d.first and S.WARN or S.MUTED
                    f.time:SetTextColor(c2[1], c2[2], c2[3], 1)
                    f.fill:SetColorTexture(a[1], a[2], a[3], 1)
                    f.fill:SetWidth(math.max(1, (w - 14) * math.max(0, math.min(1, d.frac))))
                    f.fill:Show()
                    S.SetBorder(f, d.first and S.WARN or S.CARD_EDGE)
                end
            end
        end
    end
    return c
end

---- The group: a chip per member ------------------------------------------------

local function buildGroup(parent, width)
    local g = CreateFrame("Frame", nil, parent)
    g.label = S.Text(g, 12, S.GOLD_DIM, nil, "bold")
    g.label:SetPoint("LEFT", 2, 0)
    g.label:SetText(S.Upper(L.GROUP))
    g.none = S.Text(g, 12, S.FAINT)
    g.none:SetPoint("LEFT", g.label, "RIGHT", 10, 0)
    g.none:SetPoint("RIGHT")
    g.none:SetWordWrap(false)
    g.more = S.Text(g, 12, S.FAINT)
    g.chips = {}
    local function chip(i)
        local f = g.chips[i]
        if f then return f end
        f = CreateFrame("Frame", nil, g)
        S.Box(f, S.INPUT, S.LINE, 11)
        f:SetHeight(22)
        f.text = S.Text(f, 12, S.MUTED)
        f.text:SetPoint("CENTER")
        g.chips[i] = f
        return f
    end
    function g:Set(members)
        self.none:SetShown(#members == 0)
        self.none:SetText(L.GROUP_NONE)
        local x = (tonumber(self.label:GetStringWidth()) or 0) + 12
        local shown = 0
        for i = 1, math.max(#members, #self.chips) do
            local m = members[i]
            local f = (m or self.chips[i]) and chip(i)
            if f then
                local fits = false
                if m and i <= CHIPS_MAX and shown == i - 1 then
                    local tail = m.none and L.NO_ADDON or
                        (S.Hex(m.left == 0 and S.BAD or (m.left == 1 and S.WARN or S.TEXT)) .. L.CHIP_LEFT:format(m.left) .. "|r")
                    f.text:SetText(classHex(m.class) .. m.name .. "|r " .. tail)
                    local w = math.floor((tonumber(f.text:GetStringWidth()) or 0) + 20)
                    if x + w <= width - 34 then
                        f:SetWidth(w)
                        f:ClearAllPoints()
                        f:SetPoint("LEFT", x, 0)
                        x = x + w + 6
                        shown = i
                        fits = true
                    end
                end
                f:SetShown(fits)
            end
        end
        self.more:SetShown(shown < #members)
        self.more:ClearAllPoints()
        self.more:SetPoint("LEFT", x, 0)
        self.more:SetText("+" .. (#members - shown))
    end
    return g
end

---- The badge -------------------------------------------------------------------

-- Whether the counter shows: always, never, or in a group, in a dungeon or when entries are short.
local function unlocked() return ns.moving end

function ns.BadgeShown(s)
    if unlocked() then return true end
    if ns.paused then return false end
    local mode = ns.db.badgeMode
    if mode == "HIDDEN" then return false end
    if mode == "GROUP" then
        return (IsInGroup and IsInGroup()) or ns.inside ~= nil or s.left <= 1
    end
    return true
end

local function updateBadge(s)
    if not badge then return end
    badge:SetShown(ns.BadgeShown(s))
    badge:SetScale((ns.db.badgeScale or 100) / 100)
    badge:SetAlpha((ns.db.badgeAlpha or 100) / 100)
    local color = s.left == 0 and S.BAD or (s.left == 1 and S.WARN or nil)
    badge:Set(TIME_ICON, s.leftHour .. "/" .. ns.db.limit, color, s.leftHour, ns.db.limit,
        s.wait > 0 and ns.Clock(s.wait) or nil)
    badge:SetMoving(unlocked() and not InCombatLockdown())
end

-- "A dungeon entry is free again" as a Gulli HUD notice.
function ns.ShowFree(s)
    s = s or ns.Status()
    return S.Toast({ key = "free", icon = TIME_ICON, kind = "good", title = L.FREE,
        text = L.LEFT_HOUR:format(s.leftHour, ns.db.limit), seconds = 12 })
end

function ns.Refresh()
    local s = ns.Status()
    updateBadge(s)
    if not frame or not frame:IsShown() then return end
    statusPage:SetShown(page == 1)
    runsPage:SetShown(page == 2)
    settingsPage:SetShown(page == 3)
    footer:SetShown(page == 1)
    -- the footer's hooks do not run while it is hidden: the pages end at the body's bottom
    if page == 2 then
        runsPage:Fill()
        return
    end
    if page ~= 1 then return end
    hero:Set(s, ns.Slots())
    groupRow:Set(ns.GroupList())
    local items = ns.ListItems()
    list:SetData(items)
    entries:SetTitle(L.RUNS, ns.RunsHint(items))
    empty:SetShown(#items == 0)
    resetBtn:SetEnabled(ns.CanReset())
    footer:SetStatus(L.RESET_TIP)
end

---- Runs: the run journal ---------------------------------------------------------

local RUN_ROW, DROP_ICON, DROPS_SHOWN = 66, 18, 4
local BEST_ICON = I .. "INV_Misc_Ribbon_01"
ns.runFilter = nil

-- "12:30 ago" within a day, else "3 d ago".
local function agoText(t)
    local secs = time() - t
    if secs < ns.DAY then return ago(t) end
    return L.DAYS_AGO:format(math.floor(secs / ns.DAY))
end

local function itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id) or nil
end

local function itemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and (C_Item and C_Item.GetItemInfo or GetItemInfo) then name = (C_Item and C_Item.GetItemInfo or GetItemInfo)(id) end
    return name or ("#" .. id)
end

-- The rows of the Runs page and the numbers they are compared by.
function ns.RunItems()
    local runs = ns.Runs(ns.runFilter)
    ns.runCompare = ns.Compare(runs)
    return runs
end

function ns.SetRunFilter(name)
    ns.runFilter = name
    if ns.Refresh then ns.Refresh() end
end

-- As many parts as fit the text's width, joined by sep; the rest is counted as "+3" (the
-- row's tooltip has all of them).
local function fitParts(fs, parts, sep, width)
    local shown = #parts
    while true do
        local text = table.concat(parts, sep, 1, shown)
        if shown < #parts then text = text .. " " .. S.Hex(S.FAINT) .. "+" .. (#parts - shown) .. "|r" end
        fs:SetText(text)
        local w = tonumber((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth()) or 0
        if shown <= 1 or w <= width then return shown end
        shown = shown - 1
    end
end

-- Each boss's split ("4:10"), and how far it is behind the dungeon's best ("4:40 +0:30");
-- the names are in the row's tooltip.
local function splitParts(e, best)
    local parts = {}
    for _, b in ipairs(e.bosses or {}) do
        local split = b.at - e.t
        local d = best and ns.Delta(split, best.boss[b.n])
        parts[#parts + 1] = S.Hex(S.TIME) .. ns.Clock(split) .. "|r" .. (d and (" " .. S.Hex(S.FAINT) .. d .. "|r") or "")
    end
    return parts
end

local function runTip(self)
    local e = self.run
    if not e or not GameTooltip then return end
    local best = ns.runCompare and ns.runCompare.dungeons[e.name or "?"]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.name or "?", S.GOLD[1], S.GOLD[2], S.GOLD[3])
    GameTooltip:AddDoubleLine(L.RUN_STARTED, agoText(e.t), S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
    if e.out then
        GameTooltip:AddDoubleLine(L.RUN_TIME, ns.Clock(e.secs or 0), S.MUTED[1], S.MUTED[2], S.MUTED[3],
            S.TIME[1], S.TIME[2], S.TIME[3])
    end
    for _, b in ipairs(e.bosses or {}) do
        local split = b.at - e.t
        local d = best and ns.Delta(split, best.boss[b.n])
        GameTooltip:AddDoubleLine(b.n, ns.Clock(split) .. (d and (" " .. d) or ""), 1, 1, 1, S.TIME[1], S.TIME[2], S.TIME[3])
    end
    local died = e.died and #e.died or 0
    GameTooltip:AddDoubleLine(L.RUN_DIED, tostring(died), S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
    if e.out then GameTooltip:AddLine(ns.RunText(e, true), 1, 1, 1) end
    for _, d in ipairs(e.drops or {}) do
        GameTooltip:AddLine(S.IconTag(itemIcon(d.id) or I .. "INV_Misc_QuestionMark") .. " " .. S.QualityHex(d.q) .. itemName(d.id) .. "|r")
    end
    GameTooltip:Show()
end

local function makeRunRow(r)
    r:EnableMouse(true)
    r.name = S.Text(r, 14, S.GOLD)
    r.name:SetPoint("TOPLEFT", 4, -6)
    r.name:SetWordWrap(false)
    r.time = S.Text(r, 14, S.TIME)
    r.time:SetPoint("TOPRIGHT", -4, -6)
    r.time:SetJustifyH("RIGHT")
    r.name:SetPoint("RIGHT", r.time, "LEFT", -8, 0)
    r.splits = S.Text(r, 12, S.MUTED)
    r.splits:SetPoint("TOPLEFT", 4, -26)
    r.splits:SetPoint("RIGHT", -4, 0)
    r.splits:SetWordWrap(false)
    r.facts = S.Text(r, 12, S.MUTED)
    r.facts:SetPoint("BOTTOMLEFT", 4, 7)
    r.facts:SetWordWrap(false)
    r.drops = {}
    for i = 1, DROPS_SHOWN do
        local d = S.IconBox(r, DROP_ICON)
        d:SetPoint("BOTTOMRIGHT", -4 - (i - 1) * (DROP_ICON + 4), 5)
        r.drops[i] = d
    end
    r:SetScript("OnEnter", runTip)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function fillRunRow(r, e)
    r.run = e
    local best = ns.runCompare and ns.runCompare.dungeons[e.name or "?"]
    r.name:SetText(e.name or "?")
    if not e.out then
        r.time:SetText(S.Hex(S.GOOD) .. L.INSIDE .. "|r")
    elseif best and best.best == e.secs and best.done > 1 then
        r.time:SetText(S.IconTag(BEST_ICON) .. " " .. S.Hex(S.GOOD) .. L.BEST .. "|r  " .. ns.Clock(e.secs or 0))
    else
        local d = best and ns.Delta(e.secs or 0, best.best)
        r.time:SetText(ns.Clock(e.secs or 0) .. (d and (" " .. S.Hex(S.FAINT) .. d .. "|r") or ""))
    end
    local width = (tonumber(r:GetWidth()) or 400) - 8
    local splits = splitParts(e, best)
    if #splits == 0 then
        r.splits:SetText(S.Hex(S.FAINT) .. L.NO_BOSSES .. "|r")
    else
        local head = S.Hex(S.FAINT) .. L.BOSSES .. "|r  "
        r.splits:SetText(head)
        local hw = tonumber(r.splits:GetStringWidth()) or 0
        splits[1] = head .. splits[1]
        fitParts(r.splits, splits, "  ", width - hw)
    end
    local drops = {}
    for _, d in ipairs(e.drops or {}) do drops[#drops + 1] = d end
    table.sort(drops, function(a, b) return (a.q or 0) > (b.q or 0) end)
    local nd = math.min(#drops, DROPS_SHOWN)
    for i, f in ipairs(r.drops) do
        local d = drops[i]
        f:SetShown(i <= nd)
        if i <= nd then f:SetIcon(itemIcon(d.id) or I .. "INV_Misc_QuestionMark") end
    end
    -- the run's numbers in the order they compare by; what does not fit is in the tooltip
    local parts = { agoText(e.t) }
    if e.out then
        local died = e.died and #e.died or 0
        parts[#parts + 1] = S.Hex(died > 0 and S.BAD or S.FAINT) .. L.RUN_DEATHS:format(died) .. "|r"
        if (e.money or 0) ~= 0 then parts[#parts + 1] = S.MoneyText(e.money) end
        if (e.xp or 0) > 0 then parts[#parts + 1] = S.Hex(S.XP) .. L.RUN_XP:format(e.xp) .. "|r" end
        if (e.kills or 0) > 0 then parts[#parts + 1] = S.Hex(S.KILLS) .. L.RUN_KILLS:format(e.kills) .. "|r" end
    end
    fitParts(r.facts, parts, S.DOT, width - (nd > 0 and nd * (DROP_ICON + 4) + 6 or 0))
end

local function buildRuns(body, width)
    runsPage = CreateFrame("Frame", nil, body)
    runsPage:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    runsPage:SetPoint("BOTTOMRIGHT")
    local pick = S.FitButton(runsPage, L.ALL_DUNGEONS, 28, 160)
    S.SetButtonIcon(pick, I .. "INV_Misc_Map_01")
    pick:SetPoint("TOPLEFT", 0, 0)
    local hint = S.Text(runsPage, 12, S.FAINT)
    hint:SetPoint("LEFT", pick, "RIGHT", 10, 0)
    hint:SetPoint("RIGHT", runsPage, "RIGHT", 0, 0)
    hint:SetPoint("TOP", pick, "TOP", 0, -7)
    hint:SetWordWrap(false)
    hint:SetJustifyH("RIGHT")
    local function label(name) return name or L.ALL_DUNGEONS end
    pick:SetScript("OnClick", function(self)
        local items = { { text = L.ALL_DUNGEONS, on = ns.runFilter == nil, pick = function() ns.SetRunFilter(nil) end } }
        for _, d in ipairs(ns.RunDungeons()) do
            items[#items + 1] = { text = d.name .. "  " .. S.Hex(S.FAINT) .. "(" .. d.n .. ")|r", on = ns.runFilter == d.name,
                                  pick = function() ns.SetRunFilter(d.name) end }
        end
        S.PickMenu(self, items, self:GetWidth())
    end)

    local stats = S.StatRow(runsPage, { L.ST_BEST, L.ST_AVG, L.ST_GOLD }, 62,
        { BEST_ICON, I .. "INV_Misc_PocketWatch_01", I .. "INV_Misc_Coin_02" })
    stats:SetPoint("TOPLEFT", 0, -28 - S.GAP)
    stats:SetWidth(width)
    stats:Layout(width)

    local card = S.Card(runsPage, L.RUNS_ALL, " ")
    card:SetPoint("TOPLEFT", 0, -28 - S.GAP - 62 - S.GAP)
    card:SetPoint("BOTTOMRIGHT")
    local runList = S.List(card.body, RUN_ROW, makeRunRow, fillRunRow)
    runList:SetPoint("TOPLEFT")
    runList:SetPoint("BOTTOMRIGHT", -10, 0)
    local none = S.Empty(card.body)
    none:Set(L.NO_RUNS)

    function runsPage:Fill()
        local items = ns.RunItems()
        local c = ns.runCompare
        pick:SetText(label(ns.runFilter))
        pick:SetWidth(math.max(160, math.floor((tonumber(pick.text:GetStringWidth()) or 0) + 46)))
        hint:SetText(L.RUNS_HINT)
        local t = stats.tiles
        -- one dungeon: its best and mean time; every dungeon: how many runs and bosses, since
        -- the times of different dungeons do not compare
        if ns.runFilter then
            t[1]:Set(c.best and ns.Clock(c.best) or "-", c.best and S.GOOD or S.FAINT, L.ST_BEST)
            t[2]:Set(c.avg and ns.Clock(c.avg) or "-", c.avg and S.TIME or S.FAINT, L.ST_AVG)
            t[1].icon:SetIcon(BEST_ICON)
            t[2].icon:SetIcon(I .. "INV_Misc_PocketWatch_01")
        else
            t[1]:Set(tostring(c.runs), S.TEXT, L.ST_RUNS)
            t[2]:Set(tostring(c.bosses), S.KILLS, L.ST_BOSSES)
            t[1].icon:SetIcon(I .. "INV_Misc_Key_03")
            t[2].icon:SetIcon(I .. "INV_Misc_Bone_HumanSkull_01")
        end
        t[3]:Set(c.perHour and S.MoneyText(c.perHour, true) or "-", c.perHour and S.TEXT or S.FAINT)
        runList:SetData(items)
        card:SetTitle(L.RUNS_ALL, #items > 0 and L.RUNS_N:format(#items) or "")
        none:SetShown(#items == 0)
    end
end

---- Settings --------------------------------------------------------------------

local function switch(key, label, desc, icon)
    return { label, desc, function() return ns.db[key] end, function(v) ns.db[key] = v; ns.Refresh() end, icon = icon }
end

local function buildSettings(body, width)
    -- A holder, so hiding the page also hides the scroll bar (it hangs off the scroll's parent).
    settingsPage = CreateFrame("Frame", nil, body)
    settingsPage:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    settingsPage:SetPoint("BOTTOMRIGHT")
    local scroll = S.Scroll(settingsPage)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    local c = scroll.child
    c:SetWidth(width - 12)
    local st = S.Stack(c)

    local warnAt = S.Stepper(c, function() return ns.db.warnAt end, function(v) ns.db.warnAt = v end, 1, 0, 4, nil, 100)
    -- When the counter shows; hiding it is the hub's switch (Frames on screen), and while it is
    -- hidden the choice is kept for when it comes back.
    local SHOWN = { "ALWAYS", "GROUP" }
    local modeLabels = {}
    for i, m in ipairs(SHOWN) do modeLabels[i] = L["MODE_" .. m] end
    local modeHolder = CreateFrame("Frame", nil, c)
    modeHolder:SetSize(#SHOWN * 136 + 4, 28)
    local modes = S.Tabs(modeHolder, modeLabels, 136, function(i)
        if ns.db.badgeMode == "HIDDEN" then ns.db.badgeWas = SHOWN[i] else ns.db.badgeMode = SHOWN[i] end
        ns.Refresh()
    end, 26)
    modeHolder:SetScript("OnShow", function()
        local cur = ns.db.badgeMode == "HIDDEN" and (ns.db.badgeWas or "ALWAYS") or ns.db.badgeMode
        for i, m in ipairs(SHOWN) do if m == cur then modes:Select(i, true) end end
    end)
    local pct = function(v) return v .. "%" end
    local scale = S.Stepper(c, function() return ns.db.badgeScale end, function(v) ns.db.badgeScale = v; ns.Refresh() end,
        10, 60, 200, pct, 110)
    local alpha = S.Stepper(c, function() return ns.db.badgeAlpha end, function(v) ns.db.badgeAlpha = v; ns.Refresh() end,
        10, 20, 100, pct, 110)
    local card, h = S.CompactCard(c, width - 12, {
        { L.SEC_ALERTS, {
            { L.WARN_AT, nil, control = warnAt, icon = I .. "Spell_Nature_TimeStop" },
            switch("freeAlert", L.OPT_FREE, nil, ns.OPT_ICON.freeAlert),
            switch("sound", L.OPT_SOUND, nil, I .. "INV_Misc_Drum_01"),
            switch("summary", L.OPT_SUMMARY, nil, I .. "INV_Misc_Note_01"),
        } },
        { L.SEC_GROUP, {
            switch("tellGroup", L.OPT_TELL, nil, I .. "INV_Letter_15"),
            switch("sync", L.OPT_SYNC, L.OPT_SYNC_D, ns.OPT_ICON.sync),
        } },
        { L.SEC_COUNTER, {
            { L.BADGE_MODE, nil, control = modeHolder, icon = I .. "INV_Misc_Spyglass_03" },
            { L.BADGE_SIZE, nil, control = scale, icon = I .. "INV_Misc_Spyglass_02" },
            { L.BADGE_ALPHA, nil, control = alpha, icon = I .. "Spell_Shadow_Twilight" },
        } },
    })
    st:Add(card, h)
    c:SetHeight(st:Height())
    settingsPage:SetScript("OnShow", function() scroll:Update(st:Height()) end)
end

---- The window ------------------------------------------------------------------

local function build()
    frame = S.Window("GulliInstanceLimitFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    footer = S.Footer(frame)
    resetBtn = footer:Add(S.FitButton(footer, L.RESET, 32, 110))
    resetBtn:SetScript("OnClick", function() ns.Reset() end)

    local body, width = frame.body, frame.inner[1]
    tabs = S.PageTabs(body, { L.TAB_STATUS, L.TAB_RUNS, L.TAB_SETTINGS }, 120, function(i) page = i; ns.Refresh() end, nil,
        { S.TAB.overview, S.TAB.list, S.TAB.settings })

    statusPage = CreateFrame("Frame", nil, body)
    statusPage:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    statusPage:SetPoint("BOTTOMRIGHT")
    local st = S.Stack(statusPage)
    hero = buildHero(statusPage, width)
    st:Add(hero, 2 * S.INSET + 50 + 12 + 46)
    groupRow = buildGroup(statusPage, width)
    st:Add(groupRow, 22)

    entries = S.Card(statusPage, L.RUNS, " ")
    entries:SetPoint("TOPLEFT", 0, -st.y)
    entries:SetPoint("BOTTOMRIGHT")
    list = S.List(entries.body, 40, makeRow, fillRow)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT", -10, 0)
    empty = S.Empty(entries.body)
    empty:Set(L.NONE_DAY)

    buildRuns(body, width)
    buildSettings(body, width)
    frame:SetScript("OnShow", function() tabs:Select(page) end)
end

-- Picks a page (1 Status, 2 Runs, 3 Settings), for the previews and the tests.
function ns.ShowPage(i)
    ns.Window():Show()
    tabs:Select(i)
end

-- The counter: a Gulli HUD chip "3/5" with a mark per entry and the wait time. Click opens the
-- window; /gulli move places it.
local function badgePlace()
    badge:ClearAllPoints()
    local p = ns.db.badgePoint
    if p then badge:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0) else badge:SetPoint("TOP", 0, -120) end
end

local function buildBadge()
    badge = S.Chip(UIParent, "GulliInstanceLimitBadge")
    badgePlace()
    S.Mover(badge, { label = L.TITLE, save = function(point, rel, x, y) ns.db.badgePoint = { point, rel, x, y } end,
        reset = function() ns.db.badgePoint = nil; badgePlace() end })
    badge:SetScript("OnClick", function() ns.Toggle() end)
    local elapsed = 0
    badge:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed >= 1 then elapsed = 0; ns.Refresh() end
    end)
end

-- The hub's Unlock mode: the counter shows even when its mode hides it, so it can be placed.
function ns.MoveBadge(on)
    ns.moving = on and true or nil
    ns.Refresh()
end

function ns.Toggle()
    S.ToggleWindow(ns.Window())
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

function ns.BadgeFrame()
    if not badge and ns.db then buildBadge() end
    return badge
end

function ns.SetupBadge()
    if not badge then buildBadge() end
    ns.Refresh()
end
