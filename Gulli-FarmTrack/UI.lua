-- The panel on the screen (income an hour with the session's total, the safe part against the
-- estimate, what is in the wallet and what is left to sell, a row per target, the dungeon run
-- and the hour's limit, Pause and New; folded it is one line) and the window: the session's
-- estimate item by item, the targets with what was looted, the places farmed, the settings.
-- It only draws what Core.lua and Farm.lua say.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local panel, frame, tabs, tiles, targetCard, lootList, lootEmpty, targetEmpty
local pages, targetRows, steppers = {}, {}, {}
local built = {} -- the Gold and Places pages, by their tab, once they showed
local worthRows, worthNote, worthList, worthEmpty = {}
local PANEL_W, HEAD_H, ROW_H = 300, 26, 46
ns.PANEL_POINT = { "RIGHT", "RIGHT", -40, 120 }

local function amount(kind, n, colored)
    if kind == "gold" then return colored and S.MoneyText(n, true) or ns.Money(n) end
    return ns.Short(n)
end

-- "37 / 100" or "+37".
function ns.ValueText(i, colored)
    if i.goal then return amount(i.kind, i.gained, colored) .. S.Hex(S.FAINT) .. " / " .. amount(i.kind, i.goal) .. "|r" end
    return "+" .. amount(i.kind, i.gained, colored)
end

-- "52/h · goal in 1 h 10 min".
function ns.PaceText(i)
    local parts = { L.PER_HOUR:format(amount(i.kind, i.rate)) }
    if i.done then parts[#parts + 1] = S.Hex(S.GOOD) .. L.DONE .. "|r"
    elseif i.eta then parts[#parts + 1] = L.ETA:format(ns.Span(i.eta)) end
    return table.concat(parts, S.DOT)
end

-- The panel ---------------------------------------------------------------------------------------
-- What the farm brings, at a glance: gold an hour after costs, the session's total, how much of
-- it is safe, the run in the dungeon, the hour's dungeon count, Pause and New. Folded it is one
-- row of the same numbers.

local BIG_H, BAR_H, LINE_H, RUN_H, LIMIT_H, BTN_H, MINI_H = 44, 24, 17, 36, 20, 24, 28
local PAD = 10
local ROUND = "Interface\\AddOns\\Gulli-FarmTrack\\Media\\Round"

-- The game keeps a dragged frame by the point nearest to it (its middle, a side, a corner), and a
-- frame kept by its middle or its bottom folds away from under its head. So the panel's place is
-- always kept by its top: any other point -> the one over it, and how much of the height lies between.
local TO_TOP = { LEFT = { "TOPLEFT", 0.5 }, CENTER = { "TOP", 0.5 }, RIGHT = { "TOPRIGHT", 0.5 },
                 BOTTOMLEFT = { "TOPLEFT", 1 }, BOTTOM = { "TOP", 1 }, BOTTOMRIGHT = { "TOPRIGHT", 1 } }

-- The same place of a frame `height` high, kept by its top.
function ns.TopPoint(p, height)
    local t = TO_TOP[p[1]]
    if not t then return p end
    return { t[1], p[2] or p[1], p[3] or 0, (p[4] or 0) + height * t[2] }
end

function ns.Place()
    if not panel then return end
    local p = ns.db.point or ns.PANEL_POINT
    panel:ClearAllPoints()
    panel:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
end

-- The default place and one of an older version stand as they always did until the panel has its
-- height; from then on their top is what is kept.
local function pinTop()
    local p = ns.db.point or ns.PANEL_POINT
    if not TO_TOP[p[1]] then return end
    ns.db.point = ns.TopPoint(p, panel:GetHeight())
    ns.Place()
end

local function tipOn(b, text)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(type(text) == "function" and text() or text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A small head button drawn from plain bars: "minus", "plus", "pause" or "play".
local function glyphButton(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bars = {}
    for i = 1, 5 do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        b.bars[i] = t
    end
    function b:SetGlyph(kind, color)
        local c = color or S.MUTED
        for _, t in ipairs(self.bars) do
            t:Hide()
            t:ClearAllPoints()
            t:SetVertexColor(c[1], c[2], c[3], 1)
        end
        local function bar(i, w, h, x)
            local t = self.bars[i]
            t:SetSize(w, h)
            t:SetPoint("CENTER", x or 0, 0)
            t:Show()
        end
        if kind == "minus" then bar(1, 9, 2)
        elseif kind == "plus" then bar(1, 9, 2); bar(2, 2, 9)
        elseif kind == "pause" then bar(1, 3, 10, -3); bar(2, 3, 10, 3)
        else for i = 1, 5 do bar(i, 2, 12 - 2 * i, -6 + 2 * i) end end
        self.glyph = kind
    end
    return b
end

local function panelRow(i)
    local r = CreateFrame("Frame", nil, panel)
    r:SetHeight(ROW_H)
    r.icon = S.IconBox(r, 24)
    r.icon:SetPoint("LEFT", 2, 2)
    r.value = S.Text(r, 12, S.TEXT, "OUTLINE")
    r.value:SetPoint("TOPRIGHT", 0, -3)
    r.value:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", 34, -3)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r.pace = S.Text(r, 12, S.MUTED)
    r.pace:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.pace:SetPoint("RIGHT", 0, 0)
    r.pace:SetWordWrap(false)
    r.bar = S.Progress(r, 3)
    r.bar:SetPoint("BOTTOMLEFT", 34, 2)
    r.bar:SetPoint("BOTTOMRIGHT", 0, 2)
    r.bar:SetWidth(PANEL_W - 54)
    r.index = i
    return r
end

-- A line of the panel: a muted label at the left, its value at the right.
local function panelLine(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(LINE_H)
    r.value = S.Text(r, 12)
    r.value:SetPoint("RIGHT")
    r.value:SetJustifyH("RIGHT")
    r.label = S.Text(r, 12, S.MUTED)
    r.label:SetPoint("LEFT")
    r.label:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.label:SetWordWrap(false)
    return r
end

local function dot(parent, color)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(ROUND)
    t:SetSize(8, 8)
    t:SetVertexColor(color[1], color[2], color[3], 1)
    return t
end

local EST_COLOR = S.GOLD

local function buildPanel()
    panel = CreateFrame("Button", "GulliFarmTrackPanel", UIParent)
    panel:SetSize(PANEL_W, HEAD_H + ROW_H)
    panel:SetFrameStrata("MEDIUM")
    S.HudPanel(panel)
    panel.ico = panel:CreateTexture(nil, "ARTWORK")
    panel.ico:SetSize(16, 16)
    panel.ico:SetPoint("TOPLEFT", 8, -5)
    panel.ico:SetTexture("Interface\\AddOns\\Gulli-FarmTrack\\icon")
    panel.title = S.Text(panel, 12)
    panel.title:SetPoint("LEFT", panel.ico, "RIGHT", 6, 0)
    panel.title:SetText(L.PANEL_TITLE)
    -- why the count stands still, as a word beside the title
    panel.tag = S.Text(panel, 12, S.WARN)
    panel.tag:SetPoint("LEFT", panel.title, "RIGHT", 6, 0)
    panel.fold = glyphButton(panel, 18)
    panel.fold:SetPoint("TOPRIGHT", -5, -4)
    panel.fold:SetScript("OnClick", function() ns.SetPref("compact", not ns.db.compact) end)
    tipOn(panel.fold, function() return ns.db.compact and L.TIP_UNFOLD or L.TIP_FOLD end)
    panel.gear = CreateFrame("Button", nil, panel)
    panel.gear:SetSize(16, 16)
    panel.gear:SetPoint("RIGHT", panel.fold, "LEFT", -4, 0)
    panel.gear.tex = panel.gear:CreateTexture(nil, "ARTWORK")
    panel.gear.tex:SetAllPoints()
    panel.gear.tex:SetTexture(S.TAB.settings)
    panel.gear:SetScript("OnClick", function() ns.ShowTab(5) end)
    tipOn(panel.gear, L.TAB_SETTINGS)
    panel.time = S.Text(panel, 12, S.TIME)
    panel.time:SetPoint("RIGHT", panel.gear, "LEFT", -6, 0)
    panel.time:SetJustifyH("RIGHT")
    panel.headLine = S.Divider(panel)
    panel.headLine:SetPoint("TOPLEFT", 1, -HEAD_H + 2)
    panel.headLine:SetPoint("TOPRIGHT", -1, -HEAD_H + 2)
    panel.headLine:SetHeight(1)

    -- the full look
    local full = CreateFrame("Frame", nil, panel)
    full:SetPoint("TOPLEFT", 0, -HEAD_H)
    full:SetPoint("BOTTOMRIGHT")
    panel.full = full
    local big = CreateFrame("Frame", nil, full)
    big:SetHeight(BIG_H)
    big.rate = S.Text(big, 22, S.TEXT, "OUTLINE", "title")
    big.rate:SetPoint("TOPLEFT", 0, -2)
    big.rateLabel = S.Text(big, 12, S.MUTED)
    big.rateLabel:SetPoint("BOTTOMLEFT", 0, 2)
    big.rateLabel:SetText(L.PANEL_NET)
    big.total = S.Text(big, 14, S.TEXT, "OUTLINE")
    big.total:SetPoint("TOPRIGHT", 0, -8)
    big.total:SetJustifyH("RIGHT")
    big.totalLabel = S.Text(big, 12, S.MUTED)
    big.totalLabel:SetPoint("BOTTOMRIGHT", 0, 2)
    big.totalLabel:SetText(L.PANEL_TOTAL)
    panel.big = big
    -- safe against estimate: one bar with its legend under it
    local mix = CreateFrame("Frame", nil, full)
    mix:SetHeight(BAR_H)
    mix.back = mix:CreateTexture(nil, "BACKGROUND")
    mix.back:SetTexture("Interface\\Buttons\\WHITE8x8")
    mix.back:SetVertexColor(EST_COLOR[1], EST_COLOR[2], EST_COLOR[3], 0.85)
    mix.back:SetPoint("TOPLEFT")
    mix.back:SetPoint("TOPRIGHT")
    mix.back:SetHeight(5)
    mix.safe = mix:CreateTexture(nil, "ARTWORK")
    mix.safe:SetTexture("Interface\\Buttons\\WHITE8x8")
    mix.safe:SetVertexColor(S.GOOD[1], S.GOOD[2], S.GOOD[3], 1)
    mix.safe:SetPoint("TOPLEFT")
    mix.safe:SetHeight(5)
    mix.safeDot = dot(mix, S.GOOD)
    mix.safeDot:SetPoint("BOTTOMLEFT", 0, 3)
    mix.safeText = S.Text(mix, 12, S.MUTED)
    mix.safeText:SetPoint("LEFT", mix.safeDot, "RIGHT", 4, 0)
    mix.estText = S.Text(mix, 12, S.MUTED)
    mix.estText:SetPoint("BOTTOMRIGHT", 0, 0)
    mix.estText:SetJustifyH("RIGHT")
    mix.estDot = dot(mix, EST_COLOR)
    mix.estDot:SetPoint("RIGHT", mix.estText, "LEFT", -4, 0)
    panel.mix = mix
    panel.lines = {}
    for i = 1, 4 do panel.lines[i] = panelLine(full) end
    panel.rows = {}
    for i = 1, ns.MAX_TARGETS do panel.rows[i] = panelRow(i) end
    for _, r in ipairs(panel.rows) do r:SetParent(full) end
    -- the run in the dungeon
    local run = CreateFrame("Frame", nil, full)
    run:SetHeight(RUN_H)
    run.line = S.Divider(run)
    run.line:SetPoint("TOPLEFT", -PAD + 1, 0)
    run.line:SetPoint("TOPRIGHT", PAD - 1, 0)
    run.line:SetHeight(1)
    run.time = S.Text(run, 13, S.TEXT, "OUTLINE")
    run.time:SetPoint("TOPRIGHT", 0, -4)
    run.time:SetJustifyH("RIGHT")
    run.name = S.Text(run, 12)
    run.name:SetPoint("TOPLEFT", 0, -4)
    run.name:SetPoint("RIGHT", run.time, "LEFT", -6, 0)
    run.name:SetWordWrap(false)
    run.gold = S.Text(run, 12)
    run.gold:SetPoint("BOTTOMRIGHT", 0, 2)
    run.gold:SetJustifyH("RIGHT")
    run.best = S.Text(run, 12, S.MUTED)
    run.best:SetPoint("BOTTOMLEFT", 0, 2)
    run.best:SetPoint("RIGHT", run.gold, "LEFT", -6, 0)
    run.best:SetWordWrap(false)
    panel.run = run
    -- the hour's dungeons, read from Instance Limit
    local limit = CreateFrame("Frame", nil, full)
    limit:SetHeight(LIMIT_H)
    limit.label = S.Text(limit, 12, S.MUTED)
    limit.label:SetPoint("LEFT")
    limit.label:SetWordWrap(false)
    limit.wait = S.Text(limit, 12, S.MUTED)
    limit.wait:SetPoint("RIGHT")
    limit.wait:SetJustifyH("RIGHT")
    limit.pips = {}
    panel.limit = limit
    -- Pause wide, New small: a new session throws the numbers away, so it is never the big one
    local btns = CreateFrame("Frame", nil, full)
    btns:SetHeight(BTN_H)
    btns.new = S.FitButton(btns, L.NEW, BTN_H, 56)
    btns.new:SetPoint("RIGHT")
    btns.new:SetScript("OnClick", function() ns.Start(nil, true); ns.Refresh() end)
    tipOn(btns.new, L.NEW_SESSION)
    btns.pause = S.Button(btns, 100, BTN_H)
    btns.pause:SetPoint("LEFT")
    btns.pause:SetPoint("RIGHT", btns.new, "LEFT", -6, 0)
    btns.pause:SetScript("OnClick", function() ns.TogglePause() end)
    panel.btns = btns

    -- the folded look: one row
    local mini = CreateFrame("Frame", nil, panel)
    mini:SetPoint("TOPLEFT")
    mini:SetPoint("BOTTOMRIGHT")
    mini.pause = glyphButton(mini, 20)
    mini.pause:SetPoint("LEFT", 6, 0)
    mini.pause:SetScript("OnClick", function() ns.TogglePause() end)
    tipOn(mini.pause, function() return ns.Paused() and L.CONTINUE or L.PAUSE end)
    mini.rate = S.Text(mini, 13, S.TEXT, "OUTLINE")
    mini.rate:SetPoint("LEFT", mini.pause, "RIGHT", 6, 0)
    mini.rest = S.Text(mini, 12, S.MUTED)
    mini.rest:SetPoint("LEFT", mini.rate, "RIGHT", 8, 0)
    mini.rest:SetPoint("RIGHT", -28, 0)
    mini.rest:SetJustifyH("RIGHT")
    mini.rest:SetWordWrap(false)
    panel.mini = mini

    S.Mover(panel, { label = L.TITLE, hint = L.TIP_MOVE,
        save = function(p, rp, x, y) ns.db.point = ns.TopPoint({ p, rp, x, y }, panel:GetHeight()); ns.Place() end,
        reset = function() ns.db.point = nil; ns.Place(); ns.Refresh() end })
    panel:SetScript("OnClick", function() ns.Toggle() end)
    panel:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L.TITLE, 1, 1, 1)
        local m = S.MUTED
        local st = ns.Stats()
        GameTooltip:AddDoubleLine(L.LEG_SAFE, S.MoneyText(st.safe, true), m[1], m[2], m[3], 1, 1, 1)
        GameTooltip:AddDoubleLine(L.LEG_EST, S.MoneyText(st.est, true), m[1], m[2], m[3], 1, 1, 1)
        if st.costs > 0 then
            GameTooltip:AddDoubleLine(L.LINE_COSTS, "-" .. S.MoneyText(st.costs, true), m[1], m[2], m[3], 1, 1, 1)
        end
        GameTooltip:AddLine(L.WORTH_TIP, m[1], m[2], m[3], true)
        for _, t in ipairs(ns.Targets()) do
            local i = ns.Info(t)
            GameTooltip:AddDoubleLine(i.name, ns.ValueText(i, true), S.TEXT[1], S.TEXT[2], S.TEXT[3], 1, 1, 1)
            GameTooltip:AddLine(ns.PaceText(i), m[1], m[2], m[3])
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.TIP_CLICK, S.FAINT[1], S.FAINT[2], S.FAINT[3], true)
        GameTooltip:Show()
    end)
    panel:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local elapsed = 0
    panel:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0)
        -- a run's clock is read by the second, the rest every few
        if elapsed >= ((ns.s and ns.s.run and ns.db.runLine) and 1 or 5) then elapsed = 0; ns.Refresh() end
    end)
    ns.Place()
end

-- The panel shows by itself once the farm brings something (or a target is picked, or the player
-- started the session by hand), and in the Unlock mode so it can be placed.
function ns.PanelShown()
    if ns.Unlocked() then return true end
    return ns.db.panel and (#ns.Targets() > 0 or ns.HasIncome() or (ns.s and ns.s.byHand)) and true or false
end

-- "12g 34s" of the whole session after costs, with the items still loading counted beside it.
function ns.WorthText()
    local st = ns.Stats()
    local text = S.MoneyText(st.total, true)
    if st.unknown > 0 then text = text .. S.Hex(S.FAINT) .. " +" .. st.unknown .. "?|r" end
    return text
end

local function signed(copper)
    if copper < 0 then return "-" .. S.MoneyText(-copper, true) end
    return S.MoneyText(copper, true)
end

-- "+2:32" behind the best run, "-0:40" ahead of it.
function ns.DeltaText(run)
    if not run or not run.delta then return nil end
    local late = run.delta > 0
    return S.Hex(late and S.WARN or S.GOOD) .. (late and "+" or "-") .. ns.Clock(math.abs(run.delta)) .. "|r"
end

-- The texts of the panel, for the panel and the tests: what each part says now.
function ns.PanelTexts(v)
    v = v or ns.PanelView()
    local st = v.stats
    local out = { rate = L.PER_HOUR:format(signed(st.gph)), total = signed(st.total),
                  safe = L.LEG_SAFE .. " " .. S.MoneyText(st.safe, true),
                  est = L.LEG_EST .. " " .. S.MoneyText(st.est, true),
                  tag = v.paused and L["PAUSE_" .. tostring(v.paused):upper()] or nil, lines = {} }
    out.lines[1] = { L.LINE_WALLET, signed(st.received) }
    out.lines[2] = { L.LINE_LEFT, S.MoneyText(st.left, true) }
    if st.costs > 0 then out.lines[#out.lines + 1] = { L.LINE_COSTS, S.Hex(S.BAD) .. "-|r" .. S.MoneyText(st.costs, true) } end
    if v.free then out.lines[#out.lines + 1] = { L.LINE_BAGS, tostring(v.free), v.free <= 2 and S.WARN or nil } end
    if v.run then
        local r = v.run
        out.run = { name = L.RUN_N:format(r.name or "", r.n), time = ns.Clock(r.elapsed),
                    gold = S.MoneyText(r.copper or 0, true) }
        if r.pb then
            out.run.best = (r.group and L.RS_GROUP or L.RS_SOLO) .. ", " .. L.RUN_BEST:format(ns.Clock(r.pb)) .. ", " .. (ns.DeltaText(r) or "")
        else
            out.run.best = L.RUN_FIRST
        end
    end
    if v.limit then
        out.limit = L.LIMIT:format(v.limit.used, v.limit.limit)
        out.wait = v.limit.wait and L.LIMIT_WAIT:format(ns.Clock(v.limit.wait)) or nil
    end
    -- the folded row: total, run time, dungeons
    local rest = { signed(st.total) }
    if out.run then rest[#rest + 1] = out.run.time end
    -- the narrow line has room for three parts: a pause word takes the limit's place
    if v.limit and not out.tag then rest[#rest + 1] = v.limit.used .. "/" .. v.limit.limit end
    out.mini = table.concat(rest, S.DOT)
    return out
end

local function paintPips(limit, v)
    local n = math.min(v.limit, 10)
    for i = 1, math.max(n, #limit.pips) do
        local p = limit.pips[i]
        if not p and i <= n then
            p = limit:CreateTexture(nil, "ARTWORK")
            p:SetTexture(ROUND)
            p:SetSize(8, 8)
            limit.pips[i] = p
        end
        if p then
            p:SetShown(i <= n)
            if i <= n then
                p:ClearAllPoints()
                p:SetPoint("LEFT", limit.label, "RIGHT", 6 + (i - 1) * 11, 0)
                local c = i <= v.used and (v.used >= v.limit and S.BAD or S.WARN) or S.FAINT
                p:SetVertexColor(c[1], c[2], c[3], i <= v.used and 1 or 0.5)
            end
        end
    end
end

local function paintPanel()
    local v = ns.PanelView()
    local x = ns.PanelTexts(v)
    local list = ns.Targets()
    local full, mini = panel.full, panel.mini
    full:SetShown(not v.compact)
    mini:SetShown(v.compact)
    panel.ico:SetShown(not v.compact)
    panel.title:SetShown(not v.compact)
    panel.time:SetShown(not v.compact)
    panel.gear:SetShown(not v.compact)
    panel.headLine:SetShown(not v.compact)
    panel.tag:SetShown(not v.compact and x.tag ~= nil)
    panel.fold:SetGlyph(v.compact and "plus" or "minus")
    panel:SetScale((ns.db.scale or 100) / 100)
    -- a paused panel is dim, and says why in words
    panel:SetAlpha((ns.db.alpha or 100) / 100 * (v.paused and not ns.Unlocked() and 0.75 or 1))
    if v.compact then
        mini.pause:SetGlyph(v.paused and "play" or "pause", v.paused and S.WARN or S.MUTED)
        mini.rate:SetText(x.rate)
        mini.rest:SetText((x.tag and (S.Hex(S.WARN) .. x.tag .. "|r" .. S.DOT) or "") .. x.mini)
        panel:SetHeight(MINI_H)
        return
    end
    panel.time:SetText(ns.Span(v.stats.active))
    panel.tag:SetText(x.tag or "")
    local y = 6
    local function put(f, h, gap)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", PAD, -y)
        f:SetPoint("TOPRIGHT", -PAD, -y)
        f:Show()
        y = y + h + (gap or 0)
    end
    put(panel.big, BIG_H, 4)
    panel.big.rate:SetText(x.rate)
    panel.big.total:SetText(x.total)
    put(panel.mix, BAR_H, 4)
    panel.mix.safe:SetWidth(math.max(1, (PANEL_W - 2 * PAD) * v.safeShare))
    panel.mix.safeText:SetText(x.safe)
    panel.mix.estText:SetText(x.est)
    for i, r in ipairs(panel.lines) do
        local d = x.lines[i]
        if d then
            put(r, LINE_H)
            r.label:SetText(d[1])
            r.value:SetText(d[2])
            local c = d[3] or S.TEXT
            r.value:SetTextColor(c[1], c[2], c[3], 1)
        else
            r:Hide()
        end
    end
    y = y + 2
    for k, r in ipairs(panel.rows) do
        local t = list[k]
        if t then
            local i = ns.Info(t)
            put(r, ROW_H)
            r.icon:SetIcon(i.icon)
            r.name:SetText(i.name)
            r.value:SetText(ns.ValueText(i, true))
            r.pace:SetText(ns.PaceText(i))
            r.bar:SetShown(i.goal ~= nil)
            if i.goal then r.bar:Set(i.pct, i.done and S.GOOD or nil) end
        else
            r:Hide()
        end
    end
    if x.run then
        put(panel.run, RUN_H, 2)
        panel.run.name:SetText(x.run.name)
        panel.run.time:SetText(x.run.time)
        panel.run.best:SetText(x.run.best)
        panel.run.gold:SetText(x.run.gold)
    else
        panel.run:Hide()
    end
    if x.limit then
        put(panel.limit, LIMIT_H, 2)
        panel.limit.label:SetText(x.limit)
        panel.limit.wait:SetText(x.wait or "")
        paintPips(panel.limit, v.limit)
    else
        panel.limit:Hide()
    end
    y = y + 2
    put(panel.btns, BTN_H, 8)
    panel.btns.pause:SetText(v.paused and L.CONTINUE or L.PAUSE)
    panel:SetHeight(HEAD_H + y)
end

-- A drop worth telling about (the rules decide; behind its switch).
function ns.OnDrop(d)
    if not S.Toast then return end
    S.Toast({ key = "FarmTrack:drop", icon = ns.ItemIcon(d.id), title = L.DROP_TITLE,
              text = L.DROP_TEXT:format(ns.ItemName(d.id), S.MoneyText(d.value, true)), kind = "good", seconds = 6 })
end

-- A goal reached: a Gulli HUD notice.
function ns.OnGoal(i, text)
    if S.Toast then
        S.Toast({ key = "FarmTrack:" .. i.key, icon = i.icon, title = L.DONE, text = text, kind = "good", seconds = 8 })
    end
end

-- The window ------------------------------------------------------------------------------------

local function goalOf(t, edit)
    local n = tonumber(edit:GetText())
    if n and t.kind == "gold" then n = n * 10000 end
    return n
end

local function targetRow(parent, k)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(36)
    r:SetPoint("TOPLEFT", 0, -(k - 1) * 38)
    r:SetPoint("TOPRIGHT", 0, -(k - 1) * 38)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 2, 0)
    r.remove = S.Close(r, function() ns.RemoveTarget(k) end)
    r.remove:SetPoint("RIGHT")
    r.goal = S.Edit(r, 70, 28)
    r.goal:SetPoint("RIGHT", r.remove, "LEFT", -6, 0)
    r.goal:SetNumeric(true)
    r.goal.hint = S.Placeholder(r.goal, L.GOAL)
    -- The box belongs to the target it was entered for: a target removed above moves the rows. A
    -- box left as it was changes nothing (gold shows whole gold, the goal may hold silver).
    r.goal:HookScript("OnEditFocusGained", function(self)
        self.target, self.was = ns.Targets()[k], self:GetText()
    end)
    local function save(self)
        local target = self.target
        self.target = nil
        if self:GetText() == self.was then return end
        for i, t in ipairs(ns.Targets()) do
            if t == target then ns.SetGoal(i, goalOf(t, self)) return end
        end
        if ns.Refresh then ns.Refresh() end
    end
    r.goal:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    r.goal:HookScript("OnEditFocusLost", save)
    r.value = S.Text(r, 13)
    r.value:SetPoint("RIGHT", r.goal, "LEFT", -10, 0)
    r.value:SetJustifyH("RIGHT")
    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
    r.name:SetWordWrap(false)
    r.pace = S.Text(r, 12, S.MUTED)
    r.pace:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.pace:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
    r.pace:SetWordWrap(false)
    return r
end

-- Picks up the item on the cursor as a target.
local function dropItem()
    if not GetCursorInfo then return end
    local kind, id = GetCursorInfo()
    if kind ~= "item" or not id then return end
    if ClearCursor then ClearCursor() end
    if not ns.AddTarget("item", id) then print(L.FULL:format(ns.MAX_TARGETS)) end
end

-- Adds the item typed into the box (an id, a link or a name).
function ns.AddTyped(box)
    local id = ns.ParseItem(box:GetText())
    if not id then print(L.UNKNOWN_ITEM) return false end
    if not ns.AddTarget("item", id) then print(L.FULL:format(ns.MAX_TARGETS)) return false end
    box:SetText("")
    box:ClearFocus()
    return true
end

-- The wide window: a column on the left, the list beside it on the right.
-- The targets need room for their goal box, so the Farm tab gives its left column more.
local function leftWidth(width, share)
    return math.floor((width - S.GAP) * (share or 0.44))
end
local FARM_SHARE = 0.64

local function farmPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    targetCard = S.Card(p, L.SEC_TARGETS)
    for k = 1, ns.MAX_TARGETS do targetRows[k] = targetRow(targetCard.body, k) end
    targetEmpty = S.Note(targetCard.body, 12)
    targetEmpty:SetPoint("TOPLEFT", 0, -4)
    targetEmpty:SetPoint("RIGHT")
    targetEmpty:SetText(L.NO_TARGETS_SUB)
    local add = CreateFrame("Frame", nil, targetCard.body)
    add:SetHeight(36)
    add:SetPoint("BOTTOMLEFT")
    add:SetPoint("BOTTOMRIGHT")
    targetCard.gold = S.FitButton(add, L.ADD_GOLD, 36, 90)
    targetCard.gold:SetPoint("RIGHT")
    S.SetButtonIcon(targetCard.gold, ns.GOLD_ICON)
    targetCard.gold:SetScript("OnClick", function()
        if not ns.AddTarget("gold") then print(L.FULL:format(ns.MAX_TARGETS)) end
    end)
    local drop = S.DropZone(add, L.DROP, dropItem, 36)
    drop:SetPoint("LEFT")
    drop:SetPoint("RIGHT", targetCard.gold, "LEFT", -8, 0)
    local typed = CreateFrame("Frame", nil, targetCard.body)
    typed:SetHeight(32)
    typed:SetPoint("BOTTOMLEFT", add, "TOPLEFT", 0, 8)
    typed:SetPoint("BOTTOMRIGHT", add, "TOPRIGHT", 0, 8)
    local addBtn = S.FitButton(typed, L.ADD, 32, 90)
    addBtn:SetPoint("RIGHT")
    local box = S.Edit(typed, 100, 32)
    box:SetJustifyH("LEFT")
    box:SetPoint("LEFT")
    box:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)
    box.hint = S.Text(box, 12, S.FAINT)
    box.hint:SetPoint("LEFT", 8, 0)
    box.hint:SetPoint("RIGHT", -8, 0)
    box.hint:SetWordWrap(false)
    box.hint:SetText(L.ID_HINT)
    local function hint() box.hint:SetShown(box:GetText() == "" and not box:HasFocus()) end
    box:SetScript("OnTextChanged", hint)
    box:HookScript("OnEditFocusGained", hint)
    box:HookScript("OnEditFocusLost", hint)
    box:SetScript("OnEnterPressed", function(self) ns.AddTyped(self) end)
    addBtn:SetScript("OnClick", function() ns.AddTyped(box) end)
    targetCard.box, targetCard.addBtn = box, addBtn
    -- Shift+click on an item puts its link into the box while it has the focus.
    ns.Game.OnLink(function(link)
        if box:HasFocus() and type(link) == "string" and link:find("item:") then box:SetText(link) end
    end)
    targetCard:SetPoint("TOPLEFT")
    targetCard:SetWidth(leftWidth(width, FARM_SHARE))
    targetCard:Fit(ns.MAX_TARGETS * 38 + 84)

    local loot = S.Card(p, L.SEC_LOOT)
    loot:SetPoint("TOPLEFT", leftWidth(width, FARM_SHARE) + S.GAP, 0)
    loot:SetPoint("BOTTOMRIGHT")
    lootList = S.List(loot.body, 34, function(r)
        r.icon = S.IconBox(r, 24)
        r.icon:SetPoint("LEFT", 2, 0)
        r.track = S.Ghost(S.FitButton(r, L.TRACK, 28, 70))
        r.track:SetPoint("RIGHT", -4, 0)
        r.count = S.Text(r, 13)
        r.count:SetPoint("RIGHT", r.track, "LEFT", -10, 0)
        r.count:SetJustifyH("RIGHT")
        r.name = S.Text(r, 12)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
        r.name:SetWordWrap(false)
    end, function(r, it)
        r.icon:SetIcon(it.icon)
        r.name:SetText(it.name)
        r.count:SetText(it.text)
        local on = ns.Tracked(it.kind, it.id)
        r.track:SetEnabled(not on)
        r.track:SetScript("OnClick", function()
            if not ns.AddTarget(it.kind, it.id) then print(L.FULL:format(ns.MAX_TARGETS)) end
        end)
    end)
    lootList:SetAllPoints()
    lootEmpty = S.Empty(loot.body)
    lootEmpty:Set(L.NO_LOOT, L.NO_LOOT_SUB)
    return p
end

-- The Session tab ----------------------------------------------------------------------------
-- How the estimate of the session is made: the gold looted, the items by how each was judged,
-- their sum, and every item with its price, how many and what it adds.

-- How an item was judged: its word and colour on the list.
ns.HOW = {
    auction = { "HOW_AUCTION", S.GOLD }, vendor = { "HOW_VENDOR", S.MUTED },
    disenchant = { "HOW_DISENCHANT", { 0.70, 0.55, 1.00, 1 } }, noprice = { "HOW_NOPRICE", S.WARN },
    quest = { "HOW_QUEST", S.FAINT }, unknown = { "HOW_UNKNOWN", S.FAINT },
    made = { "HOW_MADE", S.GOOD }, used = { "HOW_USED", S.BAD },
    slow = { "HOW_SLOW", S.WARN }, forced = { "HOW_FORCED", S.TEXT },
}
-- The ways of judging a click on the item's row cannot change.
local NO_CLICK = { made = true, used = true, quest = true, unknown = true }

local PARTS = {
    { "ROW_GOLD", ns.GOLD_ICON },
    { "ROW_AUCTION", "Interface\\Minimap\\Tracking\\Auctioneer" },
    { "ROW_VENDOR", "Interface\\Icons\\INV_Misc_Coin_02" },
    { "ROW_DISENCHANT", "Interface\\Icons\\INV_Enchant_DustVision" },
    { "ROW_CRAFT", "Interface\\Icons\\Trade_BlackSmithing" },
    { "ROW_ESTIMATE", "Interface\\Icons\\INV_Misc_Gem_Pearl_04" },
}
local PART_H = 24

local function partRow(parent, i, d)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(PART_H - 4)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * PART_H)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * PART_H)
    local ic = S.IconBox(r, 18, d[2])
    ic:SetPoint("LEFT")
    r.value = S.Text(r, 13)
    r.value:SetPoint("RIGHT")
    r.value:SetJustifyH("RIGHT")
    r.value:SetWordWrap(false)
    r.label = S.Text(r, 12, i == #PARTS and S.TEXT or S.MUTED)
    r.label:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    r.label:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
    r.label:SetWordWrap(false)
    r.label:SetText(L[d[1]])
    return r
end

-- "+12g 30s" or a grey dash for nothing.
local function money(c, sign)
    if not c or c == 0 then return S.Hex(S.FAINT) .. "-|r" end
    return (sign and c > 0 and "+" or "") .. S.MoneyText(c)
end

-- The rows of the item list: name, "19 × 1s 80c · Auction", and what it adds.
function ns.WorthItems()
    local out = {}
    for _, r in ipairs(ns.WorthRows()) do
        -- an item that adds nothing (a quest item, one the client does not know yet) stays off;
        -- a reagent a craft used takes off (a total below 0); one the player counts at the vendor's
        -- price stays also at 0, so a second click can take that back
        if r.total and (r.total ~= 0 or r.how == "forced") then
            local how = ns.HOW[r.how] or ns.HOW.vendor
            local sub = r.unit and L.UNIT:format(r.n, S.MoneyText(r.unit)) or L.UNIT_COUNT:format(r.n)
            out[#out + 1] = { id = r.id, name = ns.ItemName(r.id), icon = ns.ItemIcon(r.id), how = r.how,
                              sub = sub .. S.DOT .. S.Hex(how[2]) .. L[how[1]] .. "|r", total = r.total,
                              click = not NO_CLICK[r.how] and not ns.db.vendorOnly or nil }
        end
    end
    return out
end

-- The lines of the card: the parts of the estimate and the note under them.
function ns.WorthLines()
    local p = ns.WorthParts()
    local slow, forced = p.by.slow or 0, p.by.forced or 0
    p.count.shop = p.count.vendor + p.count.noprice + (p.count.slow or 0) + (p.count.forced or 0)
    local function n(k) return p.count[k] > 0 and (" " .. S.Hex(S.FAINT) .. L.TIMES:format(p.count[k]) .. "|r") or "" end
    local lines = {
        money(p.gold, true),
        money(p.by.auction, true) .. n("auction"),
        money(p.by.vendor + p.by.noprice + slow + forced, true) .. n("shop"),
        money(p.by.disenchant, true) .. n("disenchant"),
        money(p.craft, true),
        S.MoneyText(p.total),
    }
    local notes = {}
    if ns.db.vendorOnly then notes[#notes + 1] = L.NOTE_VENDOR end
    if p.sold > 0 then notes[#notes + 1] = L.NOTE_SOLD:format(S.MoneyText(p.sold)) end
    if p.count.made + p.count.used > 0 then notes[#notes + 1] = L.NOTE_CRAFT end
    if p.spent > 0 then notes[#notes + 1] = L.NOTE_SPENT:format(S.MoneyText(p.spent)) end
    if p.count.noprice > 0 then notes[#notes + 1] = L.NOTE_NOPRICE end
    if (p.count.slow or 0) > 0 then notes[#notes + 1] = L.NOTE_SLOW end
    if p.unknown > 0 then notes[#notes + 1] = L.NOTE_UNKNOWN:format(p.unknown) end
    if #notes == 0 then notes[1] = L.NOTE_HOW end
    notes[#notes + 1] = L.NOTE_CLICK
    return lines, table.concat(notes, " "), p
end

local function sessionPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    local card = S.Card(p, L.SEC_ESTIMATE)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMLEFT")
    card:SetWidth(leftWidth(width))
    for i, d in ipairs(PARTS) do worthRows[i] = partRow(card.body, i, d) end
    worthNote = S.Note(card.body, 12)
    worthNote:SetPoint("TOPLEFT", 0, -#PARTS * PART_H - 8)
    worthNote:SetPoint("RIGHT")
    worthNote:SetMaxLines(10)

    local items = S.Card(p, L.SEC_WORTH_ITEMS)
    items:SetPoint("TOPLEFT", leftWidth(width) + S.GAP, 0)
    items:SetPoint("BOTTOMRIGHT")
    worthList = S.List(items.body, 40, function(r)
        r.icon = S.IconBox(r, 26)
        r.icon:SetPoint("LEFT", 2, 0)
        r.total = S.Text(r, 13)
        r.total:SetPoint("RIGHT", -4, 0)
        r.total:SetJustifyH("RIGHT")
        r.name = S.Text(r, 12)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 2)
        r.name:SetPoint("RIGHT", r.total, "LEFT", -8, 0)
        r.name:SetWordWrap(false)
        r.sub = S.Text(r, 12, S.MUTED)
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.sub:SetPoint("RIGHT", r.total, "LEFT", -8, 0)
        r.sub:SetWordWrap(false)
        -- a click counts the item at the vendor's price, a second one gives the estimate back
        r.hit = CreateFrame("Button", nil, r)
        r.hit:SetAllPoints()
        r.hit:SetScript("OnClick", function() if r.it and r.it.click then ns.ToggleVendor(r.it.id) end end)
        tipOn(r.hit, function()
            local it = r.it
            if not it then return "" end
            if not it.click then return it.name end
            return it.name .. "\n" .. (it.how == "forced" and L.TIP_ROW_BACK or L.TIP_ROW_CLICK)
        end)
    end, function(r, it)
        r.it = it
        r.icon:SetIcon(it.icon)
        r.name:SetText(it.name)
        r.sub:SetText(it.sub)
        r.total:SetText(it.total and it.total ~= 0 and S.MoneyText(it.total) or (S.Hex(S.FAINT) .. "-|r"))
    end)
    worthList:SetAllPoints()
    worthEmpty = S.Empty(items.body)
    worthEmpty:Set(L.NO_LOOT, L.NO_LOOT_SUB)
    return p
end

local function paintSession()
    local lines, note = ns.WorthLines()
    for i, r in ipairs(worthRows) do r.value:SetText(lines[i]) end
    worthNote:SetText(note)
    local rows = ns.WorthItems()
    worthList:SetData(rows)
    worthEmpty:SetShown(#rows == 0)
end

-- Where the auction prices come from: the price addons that are loaded, the first one wins.
function ns.PriceSource()
    local list = S.PriceAddons and S.PriceAddons() or {}
    if #list == 0 then return S.Hex(S.WARN) .. L.PRICES_NONE .. "|r" end
    return table.concat(list, ", ")
end

local function settingsPage(body, width)
    local page = S.ScrollPage(body, width)
    local p = page.inner
    local function pct(v) return v .. "%" end
    local alpha = S.Stepper(p, function() return ns.db.alpha end, function(v) ns.SetPref("alpha", v) end, 10, 30, 100, pct)
    local scale = S.Stepper(p, function() return ns.db.scale end, function(v) ns.SetPref("scale", v) end, 10, 60, 200, pct)
    steppers = { alpha, scale }
    -- a button that clears one kind of what is saved, with Undo on its notice
    local function wipe(run)
        local b = S.FitButton(p, L.CLEAR_ALL, 24, 90)
        b:SetScript("OnClick", run)
        return b
    end
    local source = CreateFrame("Frame", nil, p)
    source:SetSize(190, 20)
    source.text = S.Text(source, 12, S.MUTED)
    source.text:SetPoint("RIGHT")
    source.text:SetWidth(190)
    source.text:SetJustifyH("RIGHT")
    source.text:SetWordWrap(false)
    function source:Refresh() self.text:SetText(ns.PriceSource()) end
    source:Refresh()
    steppers[3] = source
    local function sw(key, label, tip, when)
        return { label, tip, function() return ns.db[key] end, function(v) ns.SetPref(key, v) end,
                 icon = ns.OPT_ICON[key], when = when }
    end
    local card, h, grid = S.CompactCard(p, width, {
        { L.SEC_PANEL, {
            { L.OPT_ALPHA, nil, control = alpha, icon = "Interface\\Icons\\Spell_Magic_LesserInvisibilty" },
            { L.OPT_SCALE, nil, control = scale, icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
            sw("compact", L.OPT_COMPACT, L.OPT_COMPACT_TIP),
            sw("runLine", L.OPT_RUNLINE, L.OPT_RUNLINE_TIP),
            sw("limitLine", L.OPT_LIMITLINE, L.OPT_LIMITLINE_TIP),
        } },
        { L.SEC_COUNT, {
            sw("sales", L.OPT_SALES, L.OPT_SALES_TIP),
            sw("mail", L.OPT_MAIL, L.OPT_MAIL_TIP),
            sw("vendorOnly", L.OPT_VENDOR, L.OPT_VENDOR_TIP),
            sw("slow", L.OPT_SLOW, L.OPT_SLOW_TIP, function() return not ns.db.vendorOnly end),
            sw("disenchant", L.OPT_DE, L.OPT_DE_TIP, function() return not ns.db.vendorOnly end),
            sw("deductRepairs", L.OPT_REPAIRS, L.OPT_REPAIRS_TIP),
            sw("deductConsumables", L.OPT_CONSUM, L.OPT_CONSUM_TIP),
            { L.OPT_PRICES, L.OPT_PRICES_TIP, control = source, icon = ns.GOLD_ICON },
        } },
        { L.SEC_NOTICE, {
            sw("runCard", L.OPT_RUNCARD, L.OPT_RUNCARD_TIP),
            sw("autoPause", L.OPT_AUTOPAUSE, L.OPT_AUTOPAUSE_TIP),
            sw("alert", L.OPT_ALERT, L.OPT_ALERT_TIP),
            sw("drop", L.OPT_DROP, L.OPT_DROP_TIP),
            { L.OPT_DROPGOLD, L.OPT_DROPGOLD_TIP, function() return ns.db.dropGold end,
              function(v) ns.SetPref("dropGold", v) end, values = ns.DROP_GOLD,
              text = function(v) return S.MoneyText((tonumber(v) or 0) * 10000, true) end,
              icon = ns.OPT_ICON.drop, when = function() return ns.db.drop end },
        } },
        { L.SEC_SAVED, {
            sw("ways", L.OPT_WAYS, L.OPT_WAYS_TIP),
            { L.PT_PLACES, L.WIPE_PLACES_TIP, control = wipe(function() ns.ClearPlaceRows() end), icon = "Interface\\Icons\\INV_Misc_Key_03" },
            { L.PT_MOBS, L.WIPE_MOBS_TIP, control = wipe(function() ns.Kit.Undo(ns.ClearMobs(), L.CLEARED, ns.RestoreMobs) end),
              icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
            { L.TAB_GOLD, L.WIPE_GOLD_TIP, control = wipe(function() ns.Kit.Undo(ns.ClearGold(), L.CLEARED, ns.RestoreGold) end),
              icon = ns.GOLD_ICON },
        } },
    })
    card:SetPoint("TOPLEFT")
    card:SetWidth(width)
    steppers[#steppers + 1] = grid
    page:SetContent(h)
    return page
end

-- The rows of the loot list: gold first, then the items, the most first.
function ns.LootRows()
    local out = {}
    if ns.s.money > 0 then
        out[1] = { kind = "gold", name = L.GOLD, icon = ns.GOLD_ICON, text = "+" .. S.MoneyText(ns.s.money, true) }
    end
    for _, it in ipairs(ns.Looted()) do
        out[#out + 1] = { kind = "item", id = it.id, name = ns.ItemName(it.id), icon = ns.ItemIcon(it.id),
                          text = "+" .. ns.Short(it.n) }
    end
    return out
end

local function paintWindow()
    if built[3] and pages[3]:IsShown() then return ns.PaintGold(pages[3]) end
    if built[4] and pages[4]:IsShown() then return ns.PaintPlaces(pages[4]) end
    local items = 0
    for _, n in pairs(ns.s.items) do items = items + n end
    local t = tiles.tiles
    t[1]:Set(ns.Span(ns.Active()), S.TIME)
    t[2]:Set(S.MoneyText(ns.s.money, true), ns.s.money > 0 and S.TEXT or S.MUTED)
    t[3]:Set(ns.Short(items), items > 0 and S.TEXT or S.MUTED)
    local list = ns.Targets()
    for k, r in ipairs(targetRows) do
        local tg = list[k]
        if tg then
            local i = ns.Info(tg)
            r.icon:SetIcon(i.icon)
            r.name:SetText(i.name)
            r.value:SetText(ns.ValueText(i, true))
            r.pace:SetText(ns.PaceText(i))
            if not r.goal:HasFocus() then
                local g = tg.goal and (tg.kind == "gold" and math.floor(tg.goal / 10000) or tg.goal)
                r.goal:SetText(g and g > 0 and tostring(g) or "")
            end
        end
        r:SetShown(tg ~= nil)
    end
    targetEmpty:SetShown(#list == 0)
    targetCard.gold:SetEnabled(not ns.Tracked("gold") and #list < ns.MAX_TARGETS)
    local rows = ns.LootRows()
    lootList:SetData(rows)
    lootEmpty:SetShown(#rows == 0)
    paintSession()
    if frame.pause then frame.pause:SetText(ns.Paused() and L.CONTINUE or L.PAUSE) end
end

function ns.Refresh()
    if not ns.s or not ns.db then return end
    local show = ns.PanelShown()
    if show and not panel then buildPanel() end
    if panel then
        panel:SetShown(show)
        if show then paintPanel(); pinTop() end
        panel:SetMoving(ns.Unlocked() and not (InCombatLockdown and InCombatLockdown()))
    end
    if ns.RefreshResult then ns.RefreshResult() end
    if frame and frame:IsShown() then paintWindow() end
end

local function build()
    frame = S.Window("GulliFarmTrackFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body, width = frame.body, frame.inner[1]
    local ft = S.Footer(frame)
    local new = S.Primary(S.FitButton(frame, L.NEW_SESSION, 30, 120))
    new:SetScript("OnClick", function() ns.Start(nil, true); ns.Refresh(); ft:SetStatus(L.NEW_SESSION_DONE) end)
    ft:Add(new)
    frame.pause = S.FitButton(frame, L.CONTINUE, 30, 110)
    frame.pause:SetScript("OnClick", function() ns.TogglePause() end)
    ft:Add(frame.pause)
    ft:SetStatus(L.STATUS)
    tiles = S.StatRow(body, { L.ST_TIME, L.ST_GOLD, L.ST_ITEMS }, 62,
        { "Interface\\Icons\\INV_Misc_PocketWatch_01", ns.GOLD_ICON, "Interface\\Icons\\INV_Misc_Bag_10" })
    local top = 30 + S.GAP
    tiles:SetPoint("TOPLEFT", 0, -top)
    tiles:SetPoint("TOPRIGHT", 0, -top)
    tiles:Layout(width)
    -- the Session and Farm pages share the tiles; the others begin right under the tabs
    local function put(page, i)
        page:SetPoint("TOPLEFT", 0, -(i <= 2 and top + 62 + S.GAP or top))
        page:SetPoint("BOTTOMRIGHT")
        page:Hide()
        pages[i] = page
        return page
    end
    tabs = S.PageTabs(body, { L.TAB_SESSION, L.TAB_FARM, L.TAB_GOLD, L.TAB_PLACES, L.TAB_SETTINGS }, nil, function(i)
        -- Gold and Places are built when they first show
        if i == 3 and not built[3] then built[3] = put(ns.BuildGold(body, width), 3) end
        if i == 4 and not built[4] then built[4] = put(ns.BuildPlaces(body, width), 4) end
        for j, p in ipairs(pages) do p:SetShown(j == i) end
        tiles:SetShown(i <= 2)
        -- the other pages have no actions: the footer gives its room to them. The body's
        -- bottom is set here too, since the footer's own hooks do not run while it is hidden.
        frame.footer:SetShown(i <= 2)
        body:SetPoint("BOTTOMRIGHT", -S.PAD, (i <= 2 and S.FOOTER_H or 0) + S.PAD)
        for _, x in ipairs(steppers) do x:Refresh() end
        ns.Refresh()
    end, nil, { S.TAB.recent, S.TAB.list, ns.GOLD_ICON, "Interface\\Icons\\INV_Misc_Map_01", S.TAB.settings })
    put(sessionPage(body, width), 1):Show()
    put(farmPage(body, width), 2)
    put(CreateFrame("Frame", nil, body), 3)
    put(CreateFrame("Frame", nil, body), 4)
    put(settingsPage(body, width), 5)
    frame:HookScript("OnShow", function() ns.Refresh() end)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- The Session tab, for the hub's session card.
function ns.ShowSessionTab()
    if tabs then tabs:Select(1) end
end

-- A tab by its number (the panel's gear opens the settings).
function ns.ShowTab(i)
    local w = ns.Window()
    if not w:IsShown() then ns.Toggle() end
    if tabs then tabs:Select(i) end
end

-- For the tests and the previews.
function ns.Parts() return panel, frame, tabs, pages end

-- The panel for the hub's Unlock mode, built hidden when it is asked for.
function ns.PanelFrame()
    if not panel and ns.db then buildPanel(); panel:SetShown(ns.PanelShown()) end
    return panel
end
