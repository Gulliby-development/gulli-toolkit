-- The window, wide, as one panel (owner's OK of 2026-11-29): no page tabs and no footer. On top
-- a row of tools: the nine classes (the character's own in a gold ring; another one is only
-- looked at), the search, the role set and the state as drop-down lists, the character's macro
-- slots, the update button and the gear. Under it, on the left, the class's macros in blocks by
-- kind, two columns of one-line rows, each with its own small switch; on the right the chosen
-- macro's card: what each key casts, the macro's own options, then its key and targets (each
-- follows the general value until the player gives the macro its own), and its text. The gear
-- shows the settings for all macros in the card's place (owner's request of 2026-11-30). It
-- only draws what Core.lua decides (ns.View, ns.Chosen, ns.CardOf, ns.SharedOf).

local _, ns = ...
local L = ns.L
local S = ns.Skin
local TI = "Interface\\Icons\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BOW = (S.ROUND:gsub("Round$", "Ring2"))

local frame
local ui = {}

-- The body is 800 by 548; everything below is counted from that, so nothing overlaps.
local W, H = S.WIDE_W - 2 * S.PAD, S.DOCK_H - S.HEADER_H - 2 * S.PAD
local G = { TOOL = 28, TOP = 36, SIDE = 268, GAP = 8, CHIPS = 32, CHIP = 24, PAD = 6, BOTTOM = 2, COL_GAP = 6, BLOCK_GAP = 4,
            HEAD = 22, ROW = 20, ROW_MIN = 18, KEY = 22, SHARED = 26, HINT = 38, SET = 26, CARD_PAD = 8, MENU_ROW = 24 }
local MAIN_H = H - G.TOP
local LIST_W = W - G.SIDE - G.GAP
local ROWS_W = LIST_W - 2 * G.PAD
local COL_W = (ROWS_W - G.COL_GAP) / 2
local CARD_W = G.SIDE - 2 * G.CARD_PAD
ns.ROWS_H = MAIN_H - G.CHIPS - 2 - G.BOTTOM -- the room for the blocks: 476
ns.ZONE_H = MAIN_H - 146                   -- the room for a macro's keys and options: 366

local SELECTED = { S.FILL[1], S.FILL[2], S.FILL[3], 0.36 }
local CLASS_ICON = {
    WARRIOR = "Interface\\Icons\\ClassIcon_Warrior", PALADIN = "Interface\\Icons\\ClassIcon_Paladin",
    HUNTER = "Interface\\Icons\\ClassIcon_Hunter", ROGUE = "Interface\\Icons\\ClassIcon_Rogue",
    PRIEST = "Interface\\Icons\\ClassIcon_Priest", SHAMAN = "Interface\\Icons\\ClassIcon_Shaman",
    MAGE = "Interface\\Icons\\ClassIcon_Mage", WARLOCK = "Interface\\Icons\\ClassIcon_Warlock",
    DRUID = "Interface\\Icons\\ClassIcon_Druid",
}
local ROLE_ICON = { t = S.ROLE_ICON.TANK, h = S.ROLE_ICON.HEALER, d = S.ROLE_ICON.DPS }
local SLOT_ICON = TI .. "INV_Misc_Note_01"
local WAIT_ICON = TI .. "INV_Misc_PocketWatch_01"
local REFRESH_ICON = "Interface\\Buttons\\UI-RefreshButton"
local GEAR_ICON = S.TAB.settings

local function colour(text, c) return S.Hex(c) .. text .. "|r" end

local function className(class)
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    local n = type(names) == "table" and names[class]
    return n or (class:sub(1, 1) .. class:sub(2):lower())
end

-- A text's width; the fake clients of the tests measure nothing, so a guess stands in.
local ruler
local widths, widthsN = {}, 0
local function measure(text, size, face)
    text = tostring(text or "")
    if text == "" then return 0 end
    local key = (size or 12) .. (face or "") .. text
    if widths[key] then return widths[key] end
    if not ruler then
        ruler = S.Text(frame or UIParent, 12)
        ruler:Hide()
    end
    S.SetFont(ruler, size or 12, nil, face or "body")
    ruler:SetText(text)
    local w = tonumber((ruler:GetStringWidth())) or 0
    if w <= 0 then
        local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "xx")
        w = #plain * 6.5
    end
    w = math.ceil(w)
    if widthsN > 2000 then widths, widthsN = {}, 0 end
    widths[key], widthsN = w, widthsN + 1
    return w
end

-- Tooltips -------------------------------------------------------------------------------------------

local function hideTip() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

-- f.tip (white) and f.tip2 (grey under it), set when the frame is painted.
local function textTip(f, anchor)
    f:HookScript("OnEnter", function(self)
        local t = rawget(self, "tip")
        if not (t and GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
        GameTooltip:AddLine(t, 1, 1, 1, true)
        local t2 = rawget(self, "tip2")
        if t2 then GameTooltip:AddLine(t2, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    f:HookScript("OnLeave", hideTip)
end

-- A macro's tooltip: its name, its text and why it is dim.
local function showTip(owner, info, anchor)
    -- only a macro has a label: a block's head or an option shows no macro tooltip
    if not (info and info.label and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(info.label)
    local body = info.def and ns.CardOf(info).body or info.body
    if body then
        for line in body:gmatch("[^\n]+") do
            if not line:find("^#showtooltip") then GameTooltip:AddLine(line, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        end
    end
    local state = info.def and ns.StateOf(info) or nil
    if state == "lock" then GameTooltip:AddLine(S.Cap(L.NOT_LEARNED), S.FAINT[1], S.FAINT[2], S.FAINT[3], true)
    elseif state == "edit" then GameTooltip:AddLine(S.Cap(L.EDITED), S.WARN[1], S.WARN[2], S.WARN[3], true)
    elseif state == "long" then GameTooltip:AddLine(S.Cap(L.TOO_LONG), S.WARN[1], S.WARN[2], S.WARN[3], true)
    elseif state == "view" then GameTooltip:AddLine(L.VIEW_ONLY, S.FAINT[1], S.FAINT[2], S.FAINT[3], true) end
    if info.made then GameTooltip:AddLine(L.DRAG_TIP, S.FAINT[1], S.FAINT[2], S.FAINT[3], true) end
    GameTooltip:Show()
end
ns.ShowTip = showTip

-- Small parts ----------------------------------------------------------------------------------------

-- A small switch for a one-line row: the same pill as S.Switch, lower. Its button is wider and
-- higher than the pill, so a finger finds it.
local function miniSwitch(parent, w, h)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(w + 8, math.max(h + 4, G.ROW))
    local track = CreateFrame("Frame", nil, s)
    track:SetSize(w, h)
    track:SetPoint("CENTER")
    S.Box(track, S.OFF, S.CLEAR, h / 2)
    s.track = track
    s.knob = track:CreateTexture(nil, "ARTWORK", nil, 1)
    s.knob:SetTexture(S.ROUND)
    s.knob:SetSize(h - 4, h - 4)
    function s:SetChecked(on)
        self.on = on and true or false
        self.knob:ClearAllPoints()
        if self.on then
            self.knob:SetPoint("RIGHT", -2, 0)
            self.knob:SetVertexColor(1, 1, 1, 1)
            S.Fill(self.track, S.FILL)
            S.SetBorder(self.track, S.FILL_EDGE)
        else
            self.knob:SetPoint("LEFT", 2, 0)
            self.knob:SetVertexColor(S.OFF_KNOB[1], S.OFF_KNOB[2], S.OFF_KNOB[3], 1)
            S.Fill(self.track, S.OFF)
            S.SetBorder(self.track, S.CLEAR)
        end
    end
    function s:GetChecked() return self.on end
    S.FollowEnabled(s, function(self, on) self:SetAlpha(on and 1 or 0.4) end)
    s:SetChecked(false)
    return s
end

-- A padlock: not learned yet. A shape, so the state does not show by colour alone.
local function lockMark(parent, color)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(12, 12)
    local c = color or S.FAINT
    m.body = m:CreateTexture(nil, "OVERLAY")
    m.body:SetTexture(WHITE)
    m.body:SetSize(8, 6)
    m.body:SetPoint("BOTTOM", 0, 1)
    m.bow = m:CreateTexture(nil, "OVERLAY")
    m.bow:SetTexture(BOW)
    m.bow:SetSize(6, 4)
    m.bow:SetTexCoord(0, 1, 0, 0.5)
    m.bow:SetPoint("BOTTOM", m.body, "TOP", 0, 0)
    for _, t in ipairs({ m.body, m.bow }) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    return m
end

-- An amber diamond: the player changed this macro.
local function diamond(parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(WHITE)
    t:SetSize(6, 6)
    t:SetVertexColor(S.WARN[1], S.WARN[2], S.WARN[3], 1)
    if t.SetRotation then t:SetRotation(math.rad(45)) end
    return t
end

local function smallIcon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(parent, t)
    return t
end

local function label(parent, text)
    local t = S.Text(parent, 12, S.GOLD_DIM, nil, "bold")
    t:SetWordWrap(false)
    t:SetText(S.Upper(text))
    return t
end

-- Drop-down lists -------------------------------------------------------------------------------------
-- One menu for every list: a frame of UIParent over everything (the hub is a toplevel window
-- whose level climbs, so a child of the window would end up under its cards).

local menu
local function closeMenu() if menu and menu:IsShown() then menu:Hide() end end

local function menuRow(m)
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(G.MENU_ROW)
    S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT", 6, 0)
    r.right = S.Text(r, 12, S.FAINT)
    r.right:SetPoint("RIGHT", -8, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if self.it and not self.it.on then S.Fill(self, S.RAISED_HOVER) end
    end)
    r:SetScript("OnLeave", function(self)
        if self.it and not self.it.on then S.Fill(self, S.CLEAR) end
    end)
    r:SetScript("OnClick", function(self)
        local it = self.it
        m:Hide()
        if it and it.pick then it.pick() end
    end)
    return r
end

-- items: { { text, right, icon, on, pick } }.
local function openMenu(owner, items)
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
    local w = math.max(tonumber((owner:GetWidth())) or 0, rawget(owner, "menuW") or 150)
    for _, it in ipairs(items) do
        w = math.max(w, (it.icon and 28 or 8) + measure(it.text) + 6 + measure(it.right) + 16)
    end
    for i, it in ipairs(items) do
        local r = m.rows[i]
        if not r then
            r = menuRow(m)
            m.rows[i] = r
        end
        r.it = it
        r:SetWidth(w - 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * G.MENU_ROW)
        r.icon:SetShown(it.icon ~= nil)
        if it.icon then r.icon:SetIcon(it.icon) end
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", it.icon and 28 or 8, 0)
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.text:SetText(it.text)
        r.text:SetTextColor(unpack(it.on and S.Accent() or S.TEXT))
        r.right:SetText(it.right or "")
        S.Fill(r, it.on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        r:Show()
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(w, #items * G.MENU_ROW + 6)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
    m.catch:Show()
    m:Show()
    return m
end
ns.OpenMenu, ns.CloseMenu = openMenu, closeMenu

-- The button of a drop-down list: the chosen value, a number at its right and a small arrow
-- drawn from bars (the game's fonts have no arrow sign). items() gives the list when it opens.
local function dropdown(parent, width, height, items)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or 28)
    S.Box(b, S.INPUT, S.LINE, S.R_MD)
    b.icon = S.IconBox(b, 16)
    b.icon:SetPoint("LEFT", 6, 0)
    b.arrow = CreateFrame("Frame", nil, b)
    b.arrow:SetSize(9, 5)
    b.arrow:SetPoint("RIGHT", -8, -1)
    local c = S.MUTED
    for i, w in ipairs({ 9, 7, 5, 3, 1 }) do
        local t = b.arrow:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        t:SetVertexColor(c[1], c[2], c[3], 1)
        t:SetSize(w, 1)
        t:SetPoint("TOP", 0, 1 - i)
    end
    b.right = S.Text(b, 12, S.GOLD_DIM)
    b.right:SetPoint("RIGHT", b.arrow, "LEFT", -6, 0)
    b.right:SetJustifyH("RIGHT")
    b.right:SetWordWrap(false)
    b.text = S.Text(b, 12)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.items = items
    b:SetScript("OnClick", function(self)
        hideTip()
        if self:IsEnabled() then openMenu(self, self.items()) end
    end)
    b:SetScript("OnEnter", function(self) S.SetBorder(self, S.Accent()) end)
    b:SetScript("OnLeave", function(self) S.SetBorder(self, S.LINE) end)
    textTip(b, "ANCHOR_BOTTOM")
    function b:Set(text, icon, right)
        self.icon:SetShown(icon ~= nil)
        if icon then self.icon:SetIcon(icon) end
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", icon and 27 or 8, 0)
        self.text:SetPoint("RIGHT", self.right, "LEFT", -4, 0)
        self.text:SetText(text)
        self.right:SetText(right or "")
    end
    return b
end

-- The width a drop-down button needs for the longest of its values.
local function dropWidth(texts, icon, right)
    local w = 0
    for _, t in ipairs(texts) do w = math.max(w, measure(t)) end
    return (icon and 27 or 8) + w + 4 + (right and measure(right) or 0) + 6 + 9 + 8
end

-- The tools ------------------------------------------------------------------------------------------

local function roleItems()
    local items = { { text = L.CHIP_ALL, on = ns.filter.role == nil, pick = function() ns.SetFilter("role", nil) end } }
    for _, r in ipairs(ns.ClassRoles(ns.ViewClass())) do
        items[#items + 1] = { text = L["ROLE_" .. r], icon = ROLE_ICON[r], on = ns.filter.role == r,
                              pick = function() ns.SetFilter("role", r) end }
    end
    return items
end

local function stateItems()
    local items = {}
    local all = ui.view and ui.view.all or {}
    for _, state in ipairs(ns.STATES) do
        local n = 0
        local f = { role = ns.filter.role, find = ns.filter.find, state = state }
        for _, info in ipairs(all) do if ns.Shows(info, f) then n = n + 1 end end
        items[#items + 1] = { text = state == "all" and L.CHIP_ALL or L["ST_" .. state], right = tostring(n),
                              on = (ns.filter.state or "all") == state,
                              pick = function() ns.SetFilter("state", state) end }
    end
    return items
end

local function buildTools(body)
    local row = CreateFrame("Frame", nil, body)
    row:SetPoint("TOPLEFT")
    row:SetPoint("TOPRIGHT")
    row:SetHeight(G.TOOL)
    ui.tools = row

    -- the classes: one pill with nine round icons
    local strip = CreateFrame("Frame", nil, row)
    strip:SetSize(#ns.CLASSES * 24 + 4, G.TOOL)
    strip:SetPoint("LEFT")
    S.Box(strip, S.INPUT, S.LINE, 14)
    strip.cells = {}
    for i, class in ipairs(ns.CLASSES) do
        local b = CreateFrame("Button", nil, strip)
        b:SetSize(24, 24)
        b:SetPoint("LEFT", 2 + (i - 1) * 24, 0)
        b.ring = S.Circle(b, 24, S.GOLD, "BACKGROUND", 1)
        b.ring:SetPoint("CENTER")
        b.icon = S.IconBox(b, 20, CLASS_ICON[class])
        b.icon:SetPoint("CENTER")
        b.class = class
        b:SetScript("OnClick", function(self)
            hideTip()
            closeMenu()
            ns.SetView(self.class)
        end)
        textTip(b, "ANCHOR_BOTTOM")
        strip.cells[i] = b
    end
    ui.strip = strip

    local search = S.Edit(row, 140, G.TOOL)
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.FIND)
    search:HookScript("OnTextChanged", function(self) ns.SetFilter("find", self:GetText() or "") end)
    ui.search = search

    ui.role = dropdown(row, 120, G.TOOL, roleItems)
    ui.role.tip = L.D_ROLE
    ui.state = dropdown(row, 150, G.TOOL, stateItems)
    ui.state.tip = L.D_STATE

    -- the character's macro slots: the game has room for 30
    local slots = CreateFrame("Frame", nil, row)
    slots:SetHeight(G.TOOL)
    slots.icon = S.IconBox(slots, 16, SLOT_ICON)
    slots.icon:SetPoint("LEFT")
    slots.text = S.Text(slots, 12, S.MUTED)
    slots.text:SetPoint("LEFT", slots.icon, "RIGHT", 5, 0)
    slots.text:SetWordWrap(false)
    slots.bar = S.Progress(slots, 6)
    slots.bar:SetWidth(36)
    slots.bar:SetPoint("RIGHT")
    if slots.EnableMouse then slots:EnableMouse(true) end
    textTip(slots, "ANCHOR_BOTTOM")
    ui.slots = slots

    local update = S.Button(row, G.TOOL, G.TOOL)
    S.SetButtonIcon(update, REFRESH_ICON, 16)
    update.btnIcon:ClearAllPoints()
    update.btnIcon:SetPoint("CENTER")
    update.tip = L.UPDATE
    update:SetScript("OnClick", function()
        hideTip()
        ns.ready = true
        ns.Sync()
        ns.Refresh()
    end)
    textTip(update, "ANCHOR_BOTTOM")
    ui.update = update

    -- the gear: the settings for all macros, in the card's place; lit while they show
    local function gear(lit)
        local b = S.Button(row, G.TOOL, G.TOOL)
        if lit then S.Primary(b) end
        S.SetButtonIcon(b, GEAR_ICON, 16)
        b.btnIcon:ClearAllPoints()
        b.btnIcon:SetPoint("CENTER")
        b.tip, b.tip2 = L.SETTINGS, L.D_SETTINGS
        b:SetScript("OnClick", function()
            hideTip()
            ns.OpenSettings(not lit)
        end)
        textTip(b, "ANCHOR_BOTTOM")
        return b
    end
    ui.gear, ui.gearOn = gear(false), gear(true)
end

local function paintTools(view)
    local own, class, mine = not ns.Foreign(), ns.ViewClass(), ns.Class()
    for _, b in ipairs(ui.strip.cells) do
        local me, on = b.class == mine, b.class == class
        b.ring:SetShown(me or on)
        local c = me and S.GOLD or S.Accent()
        b.ring:SetVertexColor(c[1], c[2], c[3], 1)
        b.icon:SetAlpha((me or on) and 1 or 0.6)
        b.tip, b.tip2 = className(b.class), me and L.MY_CLASS or L.VIEW_ONLY
    end

    -- from the right edge: the update button, the slots, the state, the role; the search takes
    -- what is left
    local right = 0
    local function put(f, w)
        f:Show()
        f:SetWidth(w)
        f:ClearAllPoints()
        f:SetPoint("RIGHT", ui.tools, "RIGHT", -right, 0)
        right = right + w + 6
    end
    ui.gear:Hide()
    ui.gearOn:Hide()
    put(ui.settings and ui.gearOn or ui.gear, G.TOOL)
    ui.update:SetShown(own)
    ui.slots:SetShown(own)
    ui.state:SetShown(own)
    if own then
        put(ui.update, G.TOOL)
        local have, max = ns.CharMacros(), ns.MaxChar()
        local text = have .. "/" .. max
        local c = (ns.full or have >= max) and S.BAD or (have >= max - ns.KEEP_FREE and S.WARN or S.MUTED)
        ui.slots.text:SetText(text)
        ui.slots.text:SetTextColor(c[1], c[2], c[3], 1)
        put(ui.slots, 16 + 5 + measure(text) + 6 + 36)
        ui.slots.bar:Set(max > 0 and have / max or 0, c == S.MUTED and S.Accent() or c)
        ui.slots.tip = L.STATUS:format(have, max)
        ui.slots.tip2 = (ns.full and L.FULL) or (ns.pending and L.COMBAT_WAIT) or nil
        local state = ns.filter.state or "all"
        local names = { L.STATE_ANY }
        for _, s in ipairs(ns.STATES) do if s ~= "all" then names[#names + 1] = L["ST_" .. s] end end
        put(ui.state, math.max(110, dropWidth(names, false, "00")))
        if state == "all" then ui.state:Set(L.STATE_ANY)
        else ui.state:Set(L["ST_" .. state], nil, tostring(view.total)) end
    end
    local roles = ns.ClassRoles(class)
    ui.role:SetShown(#roles > 1)
    if #roles > 1 then
        local names = {}
        for i, r in ipairs(roles) do names[i] = L["ROLE_" .. r] end
        put(ui.role, math.max(dropWidth({ L.ROLE_ANY }), dropWidth(names, true)))
        local r = ns.filter.role
        if r then ui.role:Set(L["ROLE_" .. r], ROLE_ICON[r]) else ui.role:Set(L.ROLE_ANY) end
    end
    ui.search:ClearAllPoints()
    ui.search:SetPoint("LEFT", ui.strip, "RIGHT", 8, 0)
    ui.search:SetPoint("RIGHT", ui.tools, "RIGHT", -right, 0)
end

-- Chips ----------------------------------------------------------------------------------------------
-- The kinds as one row of round chips: "All" and an icon with a count per kind. The chosen kind
-- opens into its name; when that does not fit the counts go first, then the name (the mouse
-- still says it).

local function buildChips(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(ROWS_W, G.CHIP)
    f.pool = {}
    local function chip(i)
        local b = f.pool[i]
        if b then return b end
        b = CreateFrame("Button", nil, f)
        b:SetHeight(G.CHIP)
        if b.SetHitRectInsets then b:SetHitRectInsets(0, 0, -4, -4) end
        S.Box(b, S.CLEAR, S.CLEAR, 11)
        b.icon = S.IconBox(b, 16)
        b.label = S.Text(b, 12)
        b.label:SetWordWrap(false)
        b.count = S.Text(b, 12, S.FAINT)
        b.count:SetWordWrap(false)
        b:SetScript("OnEnter", function(self)
            if self.it and not self.it.on then S.Fill(self, S.RAISED_HOVER) end
        end)
        b:SetScript("OnLeave", function(self)
            if self.it and not self.it.on then S.Fill(self, { 1, 1, 1, 0.03 }) end
        end)
        b:SetScript("OnClick", function(self)
            hideTip()
            if self.it and self.it.pick then self.it.pick() end
        end)
        textTip(b, "ANCHOR_TOP")
        f.pool[i] = b
        return b
    end
    -- items: { { label, icon, count, on, all (the "All" chip), pick } }.
    function f:Set(items)
        self.items = items
        local function lay(level, apply)
            local x = 0
            for i, it in ipairs(items) do
                local named = it.all or (it.on and level <= 2)
                local count = it.all or it.on or level == 1 or level == 3
                local lw = named and measure(it.label) or 0
                local cw = count and measure(tostring(it.count)) or 0
                local pad = it.icon and 6 or 9
                local w = pad + (it.icon and 16 or 0) + (named and (it.icon and 5 or 0) + lw or 0) + (count and 4 + cw or 0) + pad
                if apply then
                    local b = chip(i)
                    b.it, b.tip, b.tip2 = it, it.label, L.SUMMARY:format(it.count)
                    b:SetWidth(w)
                    b:ClearAllPoints()
                    b:SetPoint("LEFT", x, 0)
                    b.icon:SetShown(it.icon ~= nil)
                    b.icon:ClearAllPoints()
                    b.icon:SetPoint("LEFT", pad, 0)
                    if it.icon then b.icon:SetIcon(it.icon) end
                    local tx = pad + (it.icon and 16 + 5 or 0)
                    b.label:SetShown(named)
                    b.label:ClearAllPoints()
                    b.label:SetPoint("LEFT", tx, 0)
                    b.label:SetText(it.label)
                    b.label:SetTextColor(unpack(it.on and S.TEXT or S.MUTED))
                    b.count:SetShown(count)
                    b.count:ClearAllPoints()
                    b.count:SetPoint("LEFT", named and tx + lw + 4 or (pad + (it.icon and 16 or 0) + 4), 0)
                    b.count:SetText(tostring(it.count))
                    S.Fill(b, it.on and SELECTED or { 1, 1, 1, 0.03 })
                    S.SetBorder(b, it.on and S.FILL_EDGE or S.CLEAR)
                    b:Show()
                end
                x = x + w + 4
            end
            return x - 4
        end
        local level = 1
        while level < 4 and lay(level) > ROWS_W do level = level + 1 end
        self.level = level
        lay(level, true)
        for i = #items + 1, #self.pool do self.pool[i]:Hide() end
    end
    return f
end

local function paintChips(view)
    local kind = ns.filter.kind
    local items = { { all = true, label = L.CHIP_ALL, count = view.total, on = kind == nil,
                      pick = function() ns.SetFilter("kind", nil) end } }
    for _, k in ipairs(ns.KINDS) do
        local n = view.counts[k] or 0
        if n > 0 or kind == k then
            items[#items + 1] = { key = k, label = L["K_" .. k], icon = ns.KIND_ICON[k], count = n, on = kind == k,
                                  pick = function() ns.SetFilter("kind", kind ~= k and k or nil) end }
        end
    end
    ui.chips:Set(items)
end

-- The list -------------------------------------------------------------------------------------------
-- The kinds as blocks in two columns on one sheet behind a clipping window. A class's whole
-- list fits without scrolling (rows lower a little for a long list); the wheel moves the sheet only past that.

-- Where each block stands: { block, x, y, w, h, cols, per, row }, the height of the taller column
-- and the row height. Rows are G.ROW high, lower down to G.ROW_MIN when that makes the whole list
-- fit (a class with many macros); past that the sheet scrolls. One block alone takes the whole
-- width, its rows in two columns.
local function placeAt(blocks, row)
    local out = {}
    if #blocks == 1 then
        local per = math.ceil(#blocks[1].items / 2)
        out[1] = { block = blocks[1], x = 0, y = 0, w = ROWS_W, h = G.HEAD + per * row, cols = 2, per = per, row = row }
        return out, out[1].h
    end
    local heights = {}
    for i, b in ipairs(blocks) do heights[i] = G.HEAD + #b.items * row end
    local left, right, top = ns.SplitColumns(heights, G.BLOCK_GAP, ns.ROWS_H)
    for c, list in ipairs({ left, right }) do
        local y = 0
        for _, i in ipairs(list) do
            out[#out + 1] = { block = blocks[i], x = (c - 1) * (COL_W + G.COL_GAP), y = y, w = COL_W, h = heights[i],
                              cols = 1, per = #blocks[i].items, row = row }
            y = y + heights[i] + G.BLOCK_GAP
        end
    end
    return out, top
end

function ns.Place(blocks)
    local out, top
    for row = G.ROW, G.ROW_MIN, -1 do
        out, top = placeAt(blocks, row)
        if top <= ns.ROWS_H then return out, top, row end
    end
    return out, top, G.ROW_MIN
end

local function newBox(g)
    local f = CreateFrame("Frame", nil, g.sheet)
    f:SetFrameLevel((tonumber(g.sheet:GetFrameLevel()) or 0) + 1)
    S.Box(f, { 1, 1, 1, 0.02 }, S.LINE, S.R_MD)
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("TOPLEFT", 1, -1)
    h:SetPoint("TOPRIGHT", -1, -1)
    h:SetHeight(G.HEAD - 2)
    S.Box(h, { 1, 0.925, 0.784, 0.05 }, S.CLEAR, S.R_SM, "top")
    f.rule = S.Divider(f)
    f.rule:SetHeight(1)
    f.rule:SetPoint("TOPLEFT", 1, -(G.HEAD - 1))
    f.rule:SetPoint("TOPRIGHT", -1, -(G.HEAD - 1))
    f.cut = S.Divider(f)
    f.cut:SetWidth(1)
    f.cut:SetPoint("TOP", 0, -G.HEAD)
    f.cut:SetPoint("BOTTOM", 0, 1)
    f.icon = S.IconBox(h, 14)
    f.icon:SetPoint("LEFT", 5, 0)
    f.count = S.Text(h, 12, S.FAINT)
    f.count:SetPoint("RIGHT", -7, 0)
    f.count:SetJustifyH("RIGHT")
    f.count:SetWordWrap(false)
    f.title = S.Text(h, 12, S.GOLD_DIM, nil, "bold")
    f.title:SetPoint("LEFT", 25, 0)
    f.title:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    return f
end

local function rowTip(self)
    local r = rawget(self, "row") or self
    if r.info then showTip(r, r.info) end
end

local function newRow(g)
    local r = CreateFrame("Button", nil, g.sheet)
    r:SetFrameLevel((tonumber(g.sheet:GetFrameLevel()) or 0) + 3)
    r:SetHeight(G.ROW)
    S.Box(r, S.CLEAR, S.CLEAR, S.R_SM)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT", 3, 0)
    r.name = S.Text(r, 12)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.extras = {}
    for i = 1, 3 do r.extras[i] = smallIcon(r, 14) end
    r.edit = diamond(r)
    r.lock = lockMark(r)
    r.lock:SetPoint("RIGHT", -8, 0)
    r.switch = miniSwitch(r, 28, 16)
    r.switch:SetPoint("RIGHT", 0, 0)
    rawset(r.switch, "row", r)
    r.switch:SetScript("OnClick", function(self)
        local info = self.row.info
        if not info then return end
        ns.sel[ns.ViewClass()] = info.key
        ns.SetOn(info.key, not info.on)
    end)
    r.switch:SetScript("OnEnter", rowTip)
    r.switch:SetScript("OnLeave", hideTip)
    r:SetScript("OnEnter", function(self)
        if self.info and self.info.key ~= ui.chosen then S.Fill(self, S.RAISED_HOVER) end
        rowTip(self)
    end)
    r:SetScript("OnLeave", function(self)
        if self.info and self.info.key ~= ui.chosen then S.Fill(self, S.CLEAR) end
        hideTip()
    end)
    r:SetScript("OnClick", function(self)
        closeMenu()
        -- a click on a macro is a wish to see it: the settings give the card its place back
        ui.settings = false
        if self.info then ns.Select(self.info.key) end
    end)
    -- a macro the module made goes to an action bar by dragging its row
    if r.RegisterForDrag then r:RegisterForDrag("LeftButton") end
    r:SetScript("OnDragStart", function(self)
        if self.info and self.info.made then ns.PickUp(self.info.key) end
    end)
    return r
end

local function fillRow(r, info, w)
    local state = ns.StateOf(info)
    r.info = info
    local chosen = info.key == ui.chosen
    S.Fill(r, chosen and SELECTED or S.CLEAR)
    S.SetBorder(r, chosen and S.FILL_EDGE or S.CLEAR)
    local locked = state == "lock"
    r.icon:SetIcon(info.icon)
    r.icon:SetAlpha(locked and 0.45 or 1)
    local text = info.label or info.key
    r.name:SetText(text)
    local c = (locked and S.FAINT) or ((info.on or state == "view") and S.TEXT) or S.MUTED
    r.name:SetTextColor(c[1], c[2], c[3], 1)
    -- from the right edge: the switch (or the padlock), the diamond, the other spells' icons
    local switch = state ~= "view" and (not locked or info.on)
    local padlock = locked and not info.on
    r.switch:SetShown(switch)
    r.switch:SetChecked(info.on)
    r.lock:SetShown(padlock)
    local x = (switch and 38) or (padlock and 24) or 4
    r.edit:SetShown(info.edited)
    if info.edited then
        r.edit:ClearAllPoints()
        r.edit:SetPoint("RIGHT", -(x + 2), 0)
        x = x + 12
    end
    local extras = ns.Extras(info)
    local n = #extras
    local room = w - 24 - x
    local need = measure(text)
    while n > 0 and need > room - n * 16 - 4 do n = n - 1 end
    for i, t in ipairs(r.extras) do
        -- the first spell stands nearest to the name
        local icon = i <= n and extras[n - i + 1] or nil
        t:SetShown(icon ~= nil)
        if icon then
            t:SetTexture(icon)
            t:SetAlpha(locked and 0.45 or 0.9)
            t:ClearAllPoints()
            t:SetPoint("RIGHT", -(x + (i - 1) * 16), 0)
        end
    end
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", 24, 0)
    r.name:SetPoint("RIGHT", -(x + (n > 0 and n * 16 + 4 or 0)), 0)
    r:Show()
end

local function buildList(card)
    local g = CreateFrame("Frame", nil, card)
    g:SetPoint("TOPLEFT", G.PAD, -(G.CHIPS + 2))
    g:SetPoint("BOTTOMRIGHT", -G.PAD, G.BOTTOM)
    if g.SetClipsChildren then g:SetClipsChildren(true) end
    g.sheet = CreateFrame("Frame", nil, g)
    g.sheet:SetSize(ROWS_W, ns.ROWS_H)
    g.sheet:SetPoint("TOPLEFT")
    g.boxes, g.rows, g.off, g.max = {}, {}, 0, 0
    g.thumb = S.Circle(card, 3, S.EDGE, "OVERLAY")
    g.thumb:SetSize(3, 40)
    g.thumb:SetTexture(WHITE)
    function g:Scroll(to)
        self.off = math.max(0, math.min(self.max, to or 0))
        self.sheet:ClearAllPoints()
        self.sheet:SetPoint("TOPLEFT", 0, self.off)
        self.thumb:SetShown(self.max > 0)
        if self.max > 0 then
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1,
                -(G.CHIPS + 2) - (ns.ROWS_H - 40) * self.off / self.max)
        end
    end
    if g.EnableMouseWheel then g:EnableMouseWheel(true) end
    g:SetScript("OnMouseWheel", function(self, d) self:Scroll(self.off - (tonumber(d) or 0) * 2 * G.ROW) end)

    g.empty = CreateFrame("Frame", nil, card)
    g.empty:SetPoint("TOPLEFT", g)
    g.empty:SetPoint("BOTTOMRIGHT", g)
    g.empty.text = S.Text(g.empty, 13, S.MUTED)
    g.empty.text:SetPoint("CENTER", 0, 20)
    g.empty.text:SetText(L.EMPTY)
    g.empty.clear = S.FitButton(g.empty, L.CLEAR, 28, 110)
    g.empty.clear:SetPoint("TOP", g.empty.text, "BOTTOM", 0, -12)
    g.empty.clear:SetScript("OnClick", function()
        ns.filter.state, ns.filter.role, ns.filter.kind, ns.filter.find = "all", nil, nil, ""
        ui.search:SetText("")
        ui.search:ClearFocus()
        ns.Refresh()
    end)
    g.empty:Hide()
    return g
end

local function paintList(view)
    local g = ui.list
    local placed, height = ns.Place(view.blocks)
    local n = 0
    for i, p in ipairs(placed) do
        local box = g.boxes[i]
        if not box then
            box = newBox(g)
            g.boxes[i] = box
        end
        box:SetSize(p.w, p.h)
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", g.sheet, "TOPLEFT", p.x, -p.y)
        box.icon:SetIcon(ns.KIND_ICON[p.block.kind])
        box.title:SetText(S.Upper(L["K_" .. p.block.kind]))
        box.count:SetText(tostring(#p.block.items))
        box.cut:SetShown(p.cols > 1)
        box:Show()
        local cw = (p.w - 2) / p.cols
        for j, info in ipairs(p.block.items) do
            n = n + 1
            local r = g.rows[n]
            if not r then
                r = newRow(g)
                g.rows[n] = r
            end
            local col, line = math.floor((j - 1) / p.per), (j - 1) % p.per
            local rw = cw - (p.cols > 1 and 2 or 0)
            r:SetSize(rw, p.row)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", g.sheet, "TOPLEFT", p.x + 1 + col * (cw + (col > 0 and 1 or 0)), -(p.y + G.HEAD + line * p.row))
            fillRow(r, info, rw)
        end
    end
    for i = #placed + 1, #g.boxes do g.boxes[i]:Hide() end
    for i = n + 1, #g.rows do g.rows[i]:Hide() end
    g.max = math.max(0, height - ns.ROWS_H)
    g:Scroll(g.off)
    g.empty:SetShown(#view.list == 0)
end

-- The macro's card -----------------------------------------------------------------------------------

-- Two small tabs with a line under the chosen one, each as wide as its word.
local function miniTabs(parent, labels, onSelect)
    local t = { buttons = {}, selected = 1 }
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(24)
    t.frame = f
    local rule = S.Divider(f)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    local a = S.Accent()
    local x = 0
    for i, text in ipairs(labels) do
        local b = CreateFrame("Button", nil, f)
        local w = measure(text) + 16
        b:SetSize(w, 24)
        b:SetPoint("LEFT", x, 0)
        b.text = S.Text(b, 12, S.MUTED)
        b.text:SetPoint("CENTER", 0, 1)
        b.text:SetWordWrap(false)
        b.text:SetText(text)
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetTexture(WHITE)
        b.bar:SetVertexColor(a[1], a[2], a[3], 1)
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 4, 0)
        b.bar:SetPoint("BOTTOMRIGHT", -4, 0)
        b:SetScript("OnClick", function() t:Select(i) end)
        t.buttons[i] = b
        x = x + w + 2
    end
    t.width = x - 2
    function t:Select(i, quiet)
        self.selected = i
        for j, b in ipairs(self.buttons) do
            local on = j == i
            b.bar:SetShown(on)
            local c = on and S.TEXT or S.MUTED
            b.text:SetTextColor(c[1], c[2], c[3], 1)
        end
        if onSelect and not quiet then onSelect(i) end
    end
    t:Select(1, true)
    return t
end

-- The height a macro's keys and options take in its card; never more than ns.ZONE_H (the test
-- checks every macro of every class).
function ns.CardNeed(info)
    local keys, opts = #ns.CardOf(info).rows, info.foreign and 0 or #ns.OptionsOf(info)
    local shared = info.foreign and 0 or #ns.SharedOf(info)
    return 18 + keys * G.KEY + (opts > 0 and 22 + opts * G.KEY or 0)
        + (shared > 0 and 26 + shared * G.SHARED + G.HINT or 0)
end

local function pickItems()
    local info = ui.card.info
    local items = {}
    if not (info and info.def.picks) then return items end
    local now = ns.Pick(info.def, ns.cdb.picks)
    for j, p in ipairs(info.def.picks) do
        if ns.Known(p[1]) then
            items[#items + 1] = { text = ns.SpellName(p[1]), icon = ns.SpellIcon(p[1]), on = j == now,
                                  pick = function() ns.SetPick(info.key, j); ns.Refresh() end }
        end
    end
    return items
end

local function spellTip(self)
    local id = rawget(self, "spell")
    if not (id and GameTooltip and GameTooltip.SetOwner and GameTooltip.SetSpellByID) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetSpellByID(id)
    GameTooltip:Show()
end

local function keyRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(CARD_W, G.KEY)
    r.cap = CreateFrame("Frame", nil, r)
    r.cap:SetSize(50, 18)
    r.cap:SetPoint("LEFT")
    S.Box(r.cap, S.INPUT, S.EDGE, S.R_SM)
    r.cap.text = S.Text(r.cap, 12, S.MUTED)
    r.cap.text:SetPoint("CENTER")
    r.cap.text:SetWordWrap(false)
    r.step = CreateFrame("Frame", nil, r)
    r.step:SetSize(18, 18)
    r.step:SetPoint("LEFT", 16, 0)
    r.step.disc = S.Circle(r.step, 18, S.FILL, "BACKGROUND")
    r.step.disc:SetPoint("CENTER")
    r.step.text = S.Text(r.step, 12)
    r.step.text:SetPoint("CENTER")
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT", 56, 0)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", 78, 0)
    r.name:SetPoint("RIGHT")
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hint = S.Text(r, 12, S.FAINT)
    r.hint:SetPoint("LEFT", 0, 0)
    r.hint:SetPoint("RIGHT")
    r.hint:SetJustifyH("LEFT")
    r.hint:SetWordWrap(false)
    if r.EnableMouse then r:EnableMouse(true) end
    r:SetScript("OnEnter", spellTip)
    r:SetScript("OnLeave", hideTip)
    return r
end

local function optRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(CARD_W, G.KEY)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT")
    r.switch = miniSwitch(r, 28, 16)
    r.switch:SetPoint("RIGHT", 4, 0)
    r.drop = dropdown(r, CARD_W - 22, 20, pickItems)
    r.drop:SetPoint("RIGHT")
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 22, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    local function click(self)
        local row = rawget(self, "row") or self
        if row.act then row.act() end
    end
    rawset(r.switch, "row", r)
    r.switch:SetScript("OnClick", click)
    r:SetScript("OnClick", click)
    textTip(r, "ANCHOR_LEFT")
    return r
end

-- A shared setting's value as a word.
local function valueText(o, v)
    if o == "mod" then return L["MOD_" .. v] end
    return v and L.V_ON or L.V_OFF
end

-- The list of a shared setting of one macro: the general value first, then its own ones.
local function sharedItems(r)
    local key, o = r.key, r.opt
    local own = ns.OptOwn(key, o)
    local items = { { text = L.GEN:format(valueText(o, ns.General(o))), on = own == nil,
                      pick = function() ns.SetOpt(key, o, nil); ns.Refresh() end } }
    local function add(v)
        items[#items + 1] = { text = S.Cap(valueText(o, v)), on = own == v,
                              pick = function() ns.SetOpt(key, o, v); ns.Refresh() end }
    end
    if o == "mod" then
        for _, m in ipairs(ns.MODS) do add(m) end
    else
        add(true)
        add(false)
    end
    return items
end

-- Every list of the shared settings has one width: the longest "General: ..." of the language.
local function sharedWidth()
    if ui.sharedW then return ui.sharedW end
    local texts = { L.GEN:format(L.V_ON), L.GEN:format(L.V_OFF) }
    for _, m in ipairs(ns.MODS) do texts[#texts + 1] = L.GEN:format(L["MOD_" .. m]) end
    ui.sharedW = math.min(150, math.max(96, dropWidth(texts)))
    return ui.sharedW
end

-- A shared setting of the macro (its key, mouseover, focus, Alt on yourself): a name and a
-- list of three or four values, the first of them "as for all macros".
local function sharedRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(CARD_W, G.SHARED)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT")
    r.drop = dropdown(r, sharedWidth(), 22, function() return sharedItems(r) end)
    r.drop:SetPoint("RIGHT")
    rawset(r.drop, "menuW", 1)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 22, 0)
    r.text:SetPoint("RIGHT", r.drop, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    if r.EnableMouse then r:EnableMouse(true) end
    textTip(r, "ANCHOR_LEFT")
    return r
end

local function buildCard(side)
    local c = S.Card(side)
    c:SetAllPoints(side)
    local P = G.CARD_PAD

    c.icon = S.IconBox(c, 40)
    c.icon:SetPoint("TOPLEFT", P, -P)
    c.pick = CreateFrame("Button", nil, c)
    c.pick:SetAllPoints(c.icon)
    c.pick:SetScript("OnClick", function() if c.info and c.info.made then ns.PickUp(c.info.key) end end)
    if c.pick.RegisterForDrag then c.pick:RegisterForDrag("LeftButton") end
    c.pick:SetScript("OnDragStart", function() if c.info and c.info.made then ns.PickUp(c.info.key) end end)
    textTip(c.pick, "ANCHOR_LEFT")
    c.name = S.Text(c, 14, S.GOLD, nil, "bold")
    c.name:SetPoint("LEFT", c.icon, "RIGHT", 10, 0)
    c.name:SetWidth(CARD_W - 50)
    c.name:SetJustifyH("LEFT")
    if c.name.SetMaxLines then c.name:SetMaxLines(2) end

    -- one line of state: the kind, or why the macro is not what the module would write
    c.kind = smallIcon(c, 14)
    c.kind:SetPoint("TOPLEFT", P, -(P + 46))
    c.lock = lockMark(c)
    c.lock:SetPoint("CENTER", c.kind)
    c.edit = diamond(c)
    c.edit:SetPoint("CENTER", c.kind)
    c.status = S.Text(c, 12, S.MUTED)
    c.status:SetPoint("LEFT", c.kind, "RIGHT", 5, 0)
    c.status:SetPoint("RIGHT", c, "RIGHT", -P, 0)
    c.status:SetJustifyH("LEFT")
    c.status:SetWordWrap(false)

    -- the switch and the way to a bar; another class has a note there
    local act = CreateFrame("Frame", nil, c)
    act:SetPoint("TOPLEFT", P, -(P + 66))
    act:SetSize(CARD_W, 28)
    c.act = act
    c.switch = miniSwitch(act, 36, 18)
    c.switch:SetSize(44, 28)
    c.switch:SetPoint("LEFT", -4, 0)
    c.switch:SetScript("OnClick", function()
        if c.info then ns.SetOn(c.info.key, not c.info.on) end
    end)
    c.switch.tip = L.D_SWITCH
    textTip(c.switch, "ANCHOR_LEFT")
    c.swLabel = S.Text(act, 12)
    c.swLabel:SetPoint("LEFT", c.switch, "RIGHT", 4, 0)
    c.swLabel:SetWordWrap(false)
    c.bar = S.Primary(S.FitButton(act, L.TO_BAR, 28, 84))
    c.bar:SetPoint("RIGHT")
    c.bar:SetScript("OnClick", function() if c.info then ns.PickUp(c.info.key) end end)
    c.bar.tip = L.D_BAR
    textTip(c.bar, "ANCHOR_LEFT")
    c.ro = CreateFrame("Frame", nil, c)
    c.ro:SetAllPoints(act)
    S.Box(c.ro, S.INPUT, S.LINE, S.R_MD)
    c.ro.icon = S.IconBox(c.ro, 18)
    c.ro.icon:SetPoint("LEFT", 6, 0)
    c.ro.text = S.Text(c.ro, 12, S.MUTED)
    c.ro.text:SetPoint("LEFT", 30, 0)
    c.ro.text:SetPoint("RIGHT", -6, 0)
    c.ro.text:SetJustifyH("LEFT")
    c.ro.text:SetWordWrap(false)
    c.ro.text:SetText(L.VIEW_ONLY)

    c.tabs = miniTabs(c, { L.CARD_KEYS, L.CARD_TEXT }, function(i)
        ui.page = i
        ns.Refresh()
    end)
    c.tabs.frame:SetPoint("TOPLEFT", P, -(P + 100))
    c.tabs.frame:SetWidth(CARD_W)
    c.len = S.Text(c.tabs.frame, 12, S.FAINT)
    c.len:SetPoint("RIGHT", 0, 1)
    c.len:SetJustifyH("RIGHT")
    c.len:SetWordWrap(false)

    local zone = CreateFrame("Frame", nil, c)
    zone:SetPoint("TOPLEFT", P, -(P + 130))
    zone:SetSize(CARD_W, ns.ZONE_H)
    if zone.SetClipsChildren then zone:SetClipsChildren(true) end
    c.zone = zone
    c.keys = CreateFrame("Frame", nil, zone)
    c.keys:SetAllPoints()
    c.hPress = label(c.keys, L.H_PRESS)
    c.hPress:SetPoint("TOPLEFT", 0, -1)
    c.turn = S.Text(c.keys, 12, S.FAINT)
    c.turn:SetPoint("TOPRIGHT", c.keys, "TOPRIGHT", 0, -1)
    c.turn:SetWordWrap(false)
    c.turn:SetText(L.IN_TURN)
    c.hOpts = label(c.keys, L.H_OPTS)
    c.hShared = label(c.keys, L.H_SHARED)
    c.gear = S.Ghost(S.Button(c.keys, 22, 22))
    S.SetButtonIcon(c.gear, GEAR_ICON, 14)
    c.gear.btnIcon:ClearAllPoints()
    c.gear.btnIcon:SetPoint("CENTER")
    c.gear.tip, c.gear.tip2 = L.SETTINGS, L.D_SETTINGS
    c.gear:SetScript("OnClick", function()
        hideTip()
        ns.OpenSettings(true)
    end)
    textTip(c.gear, "ANCHOR_LEFT")
    c.hint = S.Text(c.keys, 12, S.FAINT)
    c.hint:SetWidth(CARD_W)
    c.hint:SetJustifyH("LEFT")
    c.hint:SetJustifyV("TOP")
    if c.hint.SetMaxLines then c.hint:SetMaxLines(2) end
    c.hint:SetText(L.SHARED_HINT)
    c.krows, c.orows, c.srows = {}, {}, {}

    c.text = CreateFrame("Frame", nil, zone)
    c.text:SetAllPoints()
    S.Box(c.text, S.INPUT, S.LINE, S.R_MD)
    c.body = S.Text(c.text, 12, S.MUTED)
    c.body:SetPoint("TOPLEFT", 7, -6)
    c.body:SetPoint("BOTTOMRIGHT", -7, 6)
    c.body:SetJustifyH("LEFT")
    c.body:SetJustifyV("TOP")
    if c.body.SetNonSpaceWrap then c.body:SetNonSpaceWrap(true) end
    return c
end

local function paintCard(info)
    local c = ui.card
    c.info = info
    if not info then return end
    local card, state = ns.CardOf(info), ns.StateOf(info)
    local foreign = state == "view"
    c.icon:SetIcon(info.icon)
    c.name:SetText(info.label or info.key)
    c.pick.tip = info.made and L.PICK_TIP or nil

    local text, col, mark = L["K_" .. info.def.kind], S.MUTED, "kind"
    if state == "lock" then text, col, mark = S.Cap(L.NOT_LEARNED), S.FAINT, "lock"
    elseif state == "edit" then text, col, mark = S.Cap(L.EDITED), S.WARN, "edit"
    elseif state == "long" then text, col = S.Cap(L.TOO_LONG), S.WARN
    elseif ns.pending and not foreign then text, col, mark = L.PENDING, S.WARN, "wait" end
    c.kind:SetTexture(mark == "wait" and WAIT_ICON or ns.KIND_ICON[info.def.kind])
    c.kind:SetAlpha((mark == "lock" or mark == "edit") and 0 or 1)
    c.lock:SetShown(mark == "lock")
    c.edit:SetShown(mark == "edit")
    c.status:SetText(text)
    c.status:SetTextColor(col[1], col[2], col[3], 1)

    c.act:SetShown(not foreign)
    c.ro:SetShown(foreign)
    if foreign then
        c.ro.icon:SetIcon(CLASS_ICON[ns.ViewClass()])
    else
        c.switch:SetChecked(info.on)
        c.switch:SetEnabled(info.why ~= "unknown" or info.on)
        c.swLabel:SetText(info.on and L.SW_ON or L.SW_OFF)
        c.swLabel:SetTextColor(unpack(info.on and S.TEXT or S.MUTED))
        c.bar:SetEnabled(info.made and not InCombatLockdown())
    end

    local page = ui.page or 1
    if c.tabs.selected ~= page then c.tabs:Select(page, true) end
    c.len:SetText(card.len .. "/" .. ns.MAX_BODY)
    c.len:SetTextColor(unpack(state == "long" and S.WARN or S.FAINT))
    c.keys:SetShown(page == 1)
    c.text:SetShown(page == 2)
    c.body:SetText(card.body or "")

    -- what each key casts
    c.turn:SetShown(card.seq)
    local y = 18
    for i, row in ipairs(card.rows) do
        local r = c.krows[i]
        if not r then
            r = keyRow(c.keys)
            c.krows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        y = y + G.KEY
        local hint = row.hint ~= nil
        r.hint:SetShown(hint)
        r.hint:SetText(row.hint or "")
        r.icon:SetShown(not hint)
        r.name:SetShown(not hint)
        r.cap:SetShown(not hint and row.step == nil and row.cap ~= "")
        r.step:SetShown(row.step ~= nil)
        rawset(r, "spell", row.spell)
        if not hint then
            r.icon:SetIcon(row.icon)
            r.name:SetText(row.name or "")
            if row.step then r.step.text:SetText(tostring(row.step))
            elseif row.cap ~= "" then
                r.cap.text:SetText(row.cap == "press" and L.CAP_PRESS or L["MOD_" .. row.cap])
            end
        end
        r:Show()
    end
    for i = #card.rows + 1, #c.krows do c.krows[i]:Hide() end

    -- the macro's own options (another class has none: its macros are only looked at)
    local opts = foreign and {} or ns.OptionsOf(info)
    c.hOpts:SetShown(#opts > 0)
    if #opts > 0 then
        c.hOpts:ClearAllPoints()
        c.hOpts:SetPoint("TOPLEFT", 0, -(y + 5))
        y = y + 22
    end
    for i, o in ipairs(opts) do
        local r = c.orows[i]
        if not r then
            r = optRow(c.keys)
            c.orows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        y = y + G.KEY
        r.icon:SetIcon(ns.OPT_ICON[o])
        r.text:SetText(L["OPT_" .. o])
        local pick = o == "pick"
        r.switch:SetShown(not pick)
        r.drop:SetShown(pick)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", 22, 0)
        r.text:SetShown(not pick)
        if pick then
            -- the list takes the row: a spell's name is long, and the icon says what it is
            local j = ns.Pick(info.def, ns.cdb.picks)
            local id = j and info.def.picks[j][1]
            r.drop:Set(id and ns.SpellName(id) or "-", id and ns.SpellIcon(id) or nil)
            r.drop:SetEnabled(j ~= nil)
            r.drop.tip, r.drop.tip2 = L.OPT_pick, id and ns.SpellName(id) or nil
            r.act, r.tip, r.tip2 = nil, L.OPT_pick, nil
        else
            r.switch:SetChecked(ns.Opt(info.key, o))
            r.text:SetPoint("RIGHT", r.switch, "LEFT", -2, 0)
            r.act = function() ns.SetOpt(info.key, o, not ns.Opt(info.key, o)); ns.Refresh() end
            r.tip, r.tip2 = L["OPT_" .. o], L["D_" .. o]
            -- name the channels it waits for: a Mind Blast macro waits for Mind Flay
            local chans = o == "chan" and ns.ChanNames(info.def)
            if chans then r.tip2 = L.D_chan_of:format((chans:gsub("/", ", "))) end
        end
        -- a macro the player changed is theirs: its options change nothing
        r:SetAlpha(info.edited and 0.45 or 1)
        r:Show()
    end
    for i = #opts + 1, #c.orows do c.orows[i]:Hide() end

    -- its key and its targets: each follows the general value until the macro gets its own
    local shared = foreign and {} or ns.SharedOf(info)
    c.hShared:SetShown(#shared > 0)
    c.gear:SetShown(#shared > 0)
    if #shared > 0 then
        c.hShared:ClearAllPoints()
        c.hShared:SetPoint("TOPLEFT", 0, -(y + 8))
        c.gear:ClearAllPoints()
        c.gear:SetPoint("TOPRIGHT", c.keys, "TOPRIGHT", 2, -(y + 3))
        y = y + 26
    end
    for i, sh in ipairs(shared) do
        local r = c.srows[i]
        if not r then
            r = sharedRow(c.keys)
            c.srows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        y = y + G.SHARED
        local o = sh.key
        r.key, r.opt = info.key, o
        r.icon:SetIcon(ns.OPT_ICON[o])
        r.text:SetText(o == "mod" and L.KEY or (ns.T.en["SH_" .. o] and L["SH_" .. o]) or L["OPT_" .. o])
        local long = o == "mod" and L.OPT_mod or L["OPT_" .. o]
        r.tip, r.tip2 = long, L["D_" .. o]
        r.drop.tip, r.drop.tip2 = long, sh.own == nil and L.D_GEN or L.D_OWNV
        if sh.own == nil then
            r.drop:Set(L.GEN:format(valueText(o, sh.general)))
            r.drop.text:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
        else
            r.drop:Set(S.Cap(valueText(o, sh.own)))
            r.drop.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
        end
        r:SetAlpha(info.edited and 0.45 or 1)
        r:Show()
    end
    for i = #shared + 1, #c.srows do c.srows[i]:Hide() end
    c.hint:SetShown(#shared > 0)
    c.hint:ClearAllPoints()
    c.hint:SetPoint("TOPLEFT", 0, -(y + 6))
end

-- For all macros -------------------------------------------------------------------------------------

local function buildGlobal(side)
    local c = S.Card(side)
    c:SetAllPoints(side)
    local P = G.CARD_PAD
    c.back = S.Return(S.FitButton(c, L.BACK, 28, 84))
    c.back:SetPoint("TOPLEFT", P, -P)
    c.back:SetScript("OnClick", function() ns.OpenSettings(false) end)
    c.title = S.Text(c, 14, S.GOLD, nil, "bold")
    c.title:SetPoint("TOPLEFT", P, -(P + 40))
    c.title:SetWordWrap(false)
    c.title:SetText(L.H_GLOBAL)
    c.note = S.Text(c, 12, S.MUTED)
    c.note:SetPoint("TOPLEFT", P, -(P + 62))
    c.note:SetWidth(CARD_W)
    c.note:SetJustifyH("LEFT")
    c.note:SetJustifyV("TOP")
    c.note:SetText(L.D_GLOBAL)

    -- the key and the targets: what a macro follows until it has its own
    local y = P + 126
    c.head = label(c, L.H_SHARED)
    c.head:SetPoint("TOPLEFT", P, -y)
    y = y + 20
    local key = CreateFrame("Frame", nil, c)
    key:SetPoint("TOPLEFT", P, -y)
    key:SetSize(CARD_W, 28)
    key.icon = S.IconBox(key, 16, ns.OPT_ICON.mod)
    key.icon:SetPoint("LEFT")
    key.text = S.Text(key, 12)
    key.text:SetPoint("LEFT", 22, 0)
    key.text:SetWordWrap(false)
    key.text:SetText(L.KEY)
    local mods = {}
    for i, m in ipairs(ns.MODS) do mods[i] = L["MOD_" .. m] end
    c.mods = S.Tabs(key, mods, 46, function(i) ns.SetPref("mod", ns.MODS[i]) end, 26)
    c.mods.frame:ClearAllPoints()
    c.mods.frame:SetPoint("RIGHT")
    if key.EnableMouse then key:EnableMouse(true) end
    key.tip, key.tip2 = L.OPT_mod, L.D_mod
    textTip(key, "ANCHOR_LEFT")
    y = y + 30

    c.rows = {}
    local function switchRow(o)
        local r = optRow(c)
        r.drop:Hide()
        r:SetHeight(G.SET)
        r:SetPoint("TOPLEFT", P, -y)
        y = y + G.SET
        r.icon:SetIcon(ns.OPT_ICON[o])
        r.text:SetPoint("RIGHT", r.switch, "LEFT", -2, 0)
        r.text:SetText(L["OPT_" .. o])
        r.tip, r.tip2 = L["OPT_" .. o], L["D_" .. o]
        r.key = o
        r.act = function() ns.SetPref(o, not (ns.db[o] ~= false)) end
        c.rows[#c.rows + 1] = r
    end
    for _, o in ipairs({ "mouse", "focus", "self", "next" }) do switchRow(o) end

    -- the macros that have a value of their own, and the way back to the general ones
    y = y + 4
    local own = CreateFrame("Frame", nil, c)
    own:SetPoint("TOPLEFT", P, -y)
    own:SetSize(CARD_W, 28)
    own.icon = S.IconBox(own, 16, ns.OPT_ICON.own)
    own.icon:SetPoint("LEFT")
    c.reset = S.FitButton(own, L.OWN_RESET, 26, 64)
    c.reset:SetPoint("RIGHT")
    c.reset:SetScript("OnClick", function()
        hideTip()
        ns.ClearOwn()
    end)
    c.reset.tip, c.reset.tip2 = L.OWN_RESET, L.D_RESET
    textTip(c.reset, "ANCHOR_LEFT")
    own.text = S.Text(own, 12, S.MUTED)
    own.text:SetPoint("LEFT", 22, 0)
    own.text:SetPoint("RIGHT", c.reset, "LEFT", -6, 0)
    own.text:SetJustifyH("LEFT")
    own.text:SetWordWrap(false)
    if own.EnableMouse then own:EnableMouse(true) end
    own.tip2 = L.D_OWN
    textTip(own, "ANCHOR_LEFT")
    c.own = own
    y = y + 28 + 14

    c.headNew = label(c, L.H_NEW)
    c.headNew:SetPoint("TOPLEFT", P, -y)
    y = y + 20
    for _, o in ipairs({ "auto", "toast" }) do switchRow(o) end

    -- food, drink and potions are the toolkit's own tweak
    y = y + 6
    local link = CreateFrame("Frame", nil, c)
    link:SetPoint("TOPLEFT", P, -y)
    link:SetSize(CARD_W, 28)
    link.icon = S.IconBox(link, 16, ns.OPT_ICON.tweaks)
    link.icon:SetPoint("LEFT")
    c.open = S.Button(link, 28, 26)
    c.open:SetText("»")
    c.open:SetPoint("RIGHT")
    c.open:SetScript("OnClick", function()
        if SlashCmdList and SlashCmdList.GULLITOOLKIT then SlashCmdList.GULLITOOLKIT("tweaks") end
    end)
    link.text = S.Text(link, 12, S.MUTED)
    link.text:SetPoint("LEFT", 22, 0)
    link.text:SetPoint("RIGHT", c.open, "LEFT", -6, 0)
    link.text:SetJustifyH("LEFT")
    link.text:SetWordWrap(false)
    link.text:SetText(L.OPT_tweaks)
    if link.EnableMouse then link:EnableMouse(true) end
    link.tip, link.tip2 = L.OPT_tweaks, L.D_tweaks
    textTip(link, "ANCHOR_LEFT")
    c.open.tip, c.open.tip2 = L.OPT_tweaks, L.D_tweaks
    textTip(c.open, "ANCHOR_LEFT")
    return c
end

local function paintGlobal()
    local c = ui.global
    local sel = 1
    for i, m in ipairs(ns.MODS) do if m == ns.General("mod") then sel = i end end
    if c.mods.selected ~= sel then c.mods:Select(sel, true) end
    for _, r in ipairs(c.rows) do r.switch:SetChecked(ns.db[r.key] ~= false) end
    local n = ns.OwnCount()
    c.own.text:SetText(L.OWN_N:format(n))
    c.own.tip = L.OWN_N:format(n)
    c.reset:SetEnabled(n > 0)
    c.open:SetEnabled(SlashCmdList ~= nil and SlashCmdList.GULLITOOLKIT ~= nil)
end

-- The settings for all macros take the card's place, and give it back.
function ns.OpenSettings(on)
    if on == nil then on = not ui.settings end
    ui.settings = on and true or false
    closeMenu()
    if ns.Refresh then ns.Refresh() end
end

-- The window -----------------------------------------------------------------------------------------

function ns.Refresh()
    if not (frame and frame:IsShown() and ns.cdb) then return end
    local view = ns.View()
    local chosen = ns.Chosen(view)
    ui.view, ui.chosen = view, chosen and chosen.key or nil
    paintTools(view)
    paintChips(view)
    paintList(view)
    local set = ui.settings == true
    if set and not ui.global then ui.global = buildGlobal(ui.side) end
    ui.card:SetShown(not set)
    if ui.global then ui.global:SetShown(set) end
    if set then paintGlobal() else paintCard(chosen) end
end

local function build()
    frame = S.Window("GulliSimpleMacrosFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body = frame.body
    buildTools(body)

    local list = S.Card(body)
    list:SetPoint("TOPLEFT", 0, -G.TOP)
    list:SetPoint("BOTTOMLEFT")
    list:SetWidth(LIST_W)
    ui.box = list
    ui.chips = buildChips(list)
    ui.chips:SetPoint("TOPLEFT", G.PAD, -4)
    local rule = S.Divider(list)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 1, -G.CHIPS)
    rule:SetPoint("TOPRIGHT", -1, -G.CHIPS)
    ui.list = buildList(list)

    local side = CreateFrame("Frame", nil, body)
    side:SetPoint("TOPRIGHT", 0, -G.TOP)
    side:SetPoint("BOTTOMRIGHT")
    side:SetWidth(G.SIDE)
    ui.side = side
    ui.card = buildCard(side)

    frame:HookScript("OnShow", function() ns.Refresh() end)
    frame:HookScript("OnHide", closeMenu)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- For the tests and the previews: the window and its pieces (tools, strip, search, role, state,
-- slots, update, gear, chips, list, card, global, view, chosen, page, settings).
function ns.Parts() return frame, ui end
