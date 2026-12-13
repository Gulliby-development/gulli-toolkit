-- The panel beside the journal on a raid's Tactics tab (owner's request of 2026-12-11): who
-- stands where for the boss shown, as Assign.lua suggests it. Every place is a block of its
-- own (owner's request of 2026-12-12): a stripe and the icon of its floor marker, its people
-- under it with their class icons, a shield on a tank and a cross on a healer wherever they
-- stand. A click on a player, then on a place, moves them. It is built when it first shows
-- and only draws what Assign.lua gives.

local _, ns = ...
local S = ns.Skin
local L = ns.L

local panel
local st = { blocks = {}, cells = {} } -- the boss shown, the player picked, what is drawn
local W, CELL, HEAD, PADB, GAPB = 300, 28, 26, 4, 6
local TANK_ICON = "Interface\\Icons\\Ability_Warrior_DefensiveStance"
local RANGED_ICON = "Interface\\Icons\\Ability_Marksmanship"
local MELEE_ICON = "Interface\\Icons\\Ability_MeleeDamage"
local ROLES = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
-- the small role marks of the game: a shield and a cross, cut from one picture
local ROLE_CUT = { tank = { 0, 19 / 64, 22 / 64, 41 / 64 }, heal = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 } }
-- the stripe of a place: the colour of its floor marker, blue for a tank's place
local MARK_INK = {
    { 0.95, 0.82, 0.24, 1 }, { 0.94, 0.54, 0.14, 1 }, { 0.75, 0.36, 0.88, 1 }, { 0.30, 0.78, 0.36, 1 },
    { 0.70, 0.80, 0.90, 1 }, { 0.26, 0.56, 0.92, 1 }, { 0.86, 0.26, 0.22, 1 }, { 0.85, 0.82, 0.77, 1 },
}
local TANK_INK = { 0.44, 0.62, 0.85, 1 }

-- The panel opens by itself only in a raid (owner's request of 2026-12-12); anywhere else it
-- waits behind the Groups button. The player's own pick (that button, the cross) counts until
-- they join or leave a raid, and is kept in memory only.
local function inRaid() return (IsInRaid and IsInRaid()) and true or false end
-- the raid leader or an assistant: the one who places people (a client without the calls counts)
local function leads()
    if not (UnitIsGroupLeader or UnitIsGroupAssistant) then return true end
    return ((UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")))
        and true or false
end
-- it opens by itself only in a raid and only for its leader or an assistant
local function auto() return inRaid() and leads() end
local function shown()
    local a = auto()
    if st.open ~= nil and st.openRaid == a then return st.open end
    return a
end
local function refill() if panel and st.boss then ns.FillAssign(st.boss) end end
local function classIcon(class)
    return class and ("Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()) or nil
end

local function note(text)
    if not panel then return end
    if text then panel.hint:SetText(text) return end
    panel.hint:SetText(st.pick and L.AS_PICKED:format(st.pick) or (st.count == 0 and L.AS_NO_GROUP or L.AS_HINT))
end

-- A click on a player picks them; with a player picked, a click on a place or on another
-- player moves the picked one there.
local function clickPlace(slot)
    if not (panel and st.boss and st.pick and slot) then return end
    ns.AssignMove(st.boss.npc, st.pick, slot.key)
    st.pick = nil
    refill()
end
local function clickPlayer(m, slot)
    if not (panel and st.boss and m) then return end
    if st.pick and m.name ~= st.pick then return clickPlace(slot) end
    st.pick = st.pick ~= m.name and m.name or nil
    refill()
end

local function tipPlace(self, slot)
    if not (slot and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(slot.label, 1, 1, 1)
    GameTooltip:AddLine(st.pick and L.AS_TIP_HERE:format(st.pick) or L.AS_HINT, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end
local function tipPlayer(self, m)
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(m.name, 1, 1, 1)
    GameTooltip:AddLine(L["AS_ROLE_" .. m.role:upper()], 0.8, 0.8, 0.8)
    if m.own then GameTooltip:AddLine(L.AS_MOVED, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

-- One place: a box with a stripe, a head (icon, name, how many) and room for its people.
-- What it shows now is in the table, not in fields of its frames.
local function makeBlock(parent)
    local b = { }
    local f = CreateFrame("Button", nil, parent)
    b.frame = f
    S.Box(f, S.SURFACE, S.CARD_EDGE, S.R_LG)
    b.band = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    b.band:SetPoint("TOPLEFT", 4, -1)
    b.band:SetPoint("TOPRIGHT", -4, -1)
    b.band:SetHeight(HEAD - 1)
    b.band:SetColorTexture(S.SIDE[1], S.SIDE[2], S.SIDE[3], 0.7)
    -- the stripe keeps clear of the box's round corners
    b.stripe = f:CreateTexture(nil, "ARTWORK")
    b.stripe:SetPoint("TOPLEFT", 1, -4)
    b.stripe:SetPoint("BOTTOMLEFT", 1, 4)
    b.stripe:SetWidth(3)
    b.icon = f:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("TOPLEFT", 10, -5)
    b.count = S.Text(f, 12, S.MUTED)
    b.count:SetPoint("TOPRIGHT", -8, -6)
    b.title = S.Text(f, 13, S.GOLD, nil, "bold")
    if ns.Inset then ns.Inset(f) end -- beside the book a place is pressed into the sheet like its cards
    b.title:SetPoint("TOPLEFT", 32, -5)
    b.title:SetPoint("RIGHT", b.count, "LEFT", -4, 0)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)
    b.empty = S.Text(f, 12, S.FAINT)
    b.empty:SetPoint("TOPLEFT", 12, -(HEAD + PADB + 7))
    b.empty:SetText(L.AS_FREE)
    f:SetScript("OnClick", function() clickPlace(b.slot) end)
    f:SetScript("OnEnter", function(self) tipPlace(self, b.slot) end)
    f:SetScript("OnLeave", hideTip)
    b.click = function() clickPlace(b.slot) end
    return b
end

-- One player: the class's icon, the name in the class's colour, the role's mark and a gold
-- dot for a player the leader moved.
local function makeCell(parent)
    local c = { }
    local f = CreateFrame("Button", nil, parent)
    c.frame = f
    f:SetHeight(CELL)
    c.back = f:CreateTexture(nil, "BACKGROUND")
    c.back:SetPoint("TOPLEFT", 0, -1)
    c.back:SetPoint("BOTTOMRIGHT", 0, 1)
    c.back:SetColorTexture(S.FILL[1], S.FILL[2], S.FILL[3], 0.5)
    c.icon = S.IconBox(f, 18)
    c.icon:SetPoint("LEFT", 4, 0)
    c.own = S.Circle(f, 6, S.GOLD, "ARTWORK")
    c.own:SetPoint("RIGHT", -4, 0)
    c.role = f:CreateTexture(nil, "ARTWORK")
    c.role:SetSize(14, 14)
    c.role:SetTexture(ROLES)
    c.text = S.Text(f, 12)
    c.text:SetPoint("LEFT", 27, 0)
    c.text:SetJustifyH("LEFT")
    c.text:SetWordWrap(false)
    f:SetScript("OnClick", function() clickPlayer(c.m, c.slot) end)
    f:SetScript("OnEnter", function(self) tipPlayer(self, c.m) end)
    f:SetScript("OnLeave", hideTip)
    c.click = function() clickPlayer(c.m, c.slot) end
    return c
end
local function fillCell(c, m, slot, x, y, w, parent)
    c.m, c.slot = m, slot
    local f = c.frame
    f:SetParent(parent)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    f:SetWidth(w)
    local col = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
    c.icon.tex:SetTexture(classIcon(m.class) or (m.role == "ranged" and RANGED_ICON or MELEE_ICON))
    c.text:SetText(m.name)
    if col then c.text:SetTextColor(col.r, col.g, col.b, 1) else c.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1) end
    -- at the right: the gold dot of a moved player, then the role's mark; the name ends before them
    local right = -4
    c.own:SetShown(m.own and true or false)
    if m.own then right = right - 10 end
    local cut = ROLE_CUT[m.role]
    c.role:SetShown(cut and true or false)
    if cut then
        c.role:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
        c.role:ClearAllPoints()
        c.role:SetPoint("RIGHT", right, 0)
        right = right - 16
    end
    c.text:SetPoint("RIGHT", right, 0)
    c.picked = m.name == st.pick
    c.back:SetShown(c.picked)
    f:Show()
end

-- Lays the places out on the sheet: a place of one player is one line, a group a block with
-- its people in two columns. Returns the sheet's height.
local function layout(f, slots)
    local sheet, width = f.page.inner, f.sheetW
    local y, nb, nc, i = 0, 0, 0, 1
    local function block(slot, x, w, h)
        nb = nb + 1
        local b = st.blocks[nb]
        if not b then b = makeBlock(sheet); st.blocks[nb] = b end
        b.slot = slot
        b.frame:ClearAllPoints()
        b.frame:SetPoint("TOPLEFT", sheet, "TOPLEFT", x, -y)
        b.frame:SetSize(w, h)
        local ink = slot.kind == "tank" and TANK_INK or MARK_INK[slot.mark or 0] or S.FAINT
        b.stripe:SetColorTexture(ink[1], ink[2], ink[3], 1)
        if slot.kind == "tank" then
            b.icon:SetTexture(ROLES)
            b.icon:SetTexCoord(ROLE_CUT.tank[1], ROLE_CUT.tank[2], ROLE_CUT.tank[3], ROLE_CUT.tank[4])
        else
            b.icon:SetTexCoord(0, 1, 0, 1)
            if slot.mark then
                b.icon:SetTexture(ns.MarkIcon(slot.mark))
            else
                b.icon:SetTexture(slot.kind == "melee" and MELEE_ICON or RANGED_ICON)
                b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
        end
        b.title:SetText(slot.label)
        b.count:SetText(slot.one and "" or tostring(#slot.people))
        b.empty:SetShown(#slot.people == 0)
        -- with a player picked, every place they can go to is outlined
        b.target = st.pick ~= nil
        for _, m in ipairs(slot.people) do
            if m.name == st.pick then b.target = false end
        end
        S.SetBorder(b.frame, b.target and S.GOLD or S.CARD_EDGE)
        b.frame:Show()
        return b
    end
    local function people(b, slot, x, w, cols)
        local cw = math.floor((w - 12 - (cols - 1) * 4) / cols)
        for k, m in ipairs(slot.people) do
            nc = nc + 1
            local c = st.cells[nc]
            if not c then c = makeCell(b.frame); st.cells[nc] = c end
            local col, row = (k - 1) % cols, math.floor((k - 1) / cols)
            fillCell(c, m, slot, 7 + col * (cw + 4), HEAD + PADB + row * CELL, cw, b.frame)
        end
    end
    local ROW_H, NAME_W = CELL + 6, 150
    while slots[i] do
        local s = slots[i]
        local b
        if s.one then
            -- a place of one player is one line: its name left, the player right
            b = block(s, 0, width, ROW_H)
            for k, m in ipairs(s.people) do
                if k == 1 then
                    nc = nc + 1
                    local c = st.cells[nc]
                    if not c then c = makeCell(b.frame); st.cells[nc] = c end
                    fillCell(c, m, s, NAME_W, 3, width - NAME_W - 6, b.frame)
                end
            end
            y = y + ROW_H + GAPB
        else
            local rows = math.max(1, math.ceil(#s.people / 2))
            local h = HEAD + PADB * 2 + rows * CELL
            b = block(s, 0, width, h)
            people(b, s, 0, width, 2)
            y = y + h + GAPB
        end
        local dy = s.one and -9 or -5
        b.band:SetShown(not s.one)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("TOPLEFT", 10, dy)
        b.title:ClearAllPoints()
        b.title:SetPoint("TOPLEFT", 32, dy - (s.one and 1 or 0))
        if s.one then b.title:SetWidth(NAME_W - 34) else b.title:SetPoint("RIGHT", b.count, "LEFT", -4, 0) end
        -- the journal's own letters for a place's name
        if ns.DisplayFont then ns.DisplayFont(b.title, s.one and 13 or 14) else S.SetFont(b.title, s.one and 12 or 13, nil, "bold") end
        b.empty:ClearAllPoints()
        b.empty:SetPoint("TOPLEFT", s.one and NAME_W + 6 or 12, s.one and -10 or -(HEAD + PADB + 7))
        i = i + 1
    end
    for k = nb + 1, #st.blocks do st.blocks[k].frame:Hide(); st.blocks[k].slot = nil end
    for k = nc + 1, #st.cells do st.cells[k].frame:Hide(); st.cells[k].m = nil end
    st.nb, st.nc = nb, nc
    return math.max(1, y - GAPB)
end

local POST_NOTE = { group = "TAC_N_GROUP", combat = "TAC_N_COMBAT", again = "TAC_N_AGAIN", refused = "TAC_N_REFUSED", none = "AS_NO_GROUP" }
local function build()
    local win = ns.Window()
    local f = CreateFrame("Frame", nil, win)
    panel = f
    rawset(f, "gulliOutside", true) -- it stands beside the window, on purpose
    f:SetWidth(W)
    S.Box(f, S.SOLID or S.BG, S.EDGE, S.R_XL)
    f:EnableMouse(true)
    -- with no room beside the window it is a window of its own: dragged anywhere, kept on the screen
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if st.free then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if not st.free then return end
        local l, t = self:GetLeft(), self:GetTop()
        if type(l) == "number" and type(t) == "number" then st.at = { l, t } end
        ns.FillAssign(st.boss)
    end)
    f.title = ns.Title and ns.Title(f, 18, true) or S.Text(f, 16, S.GOLD, nil, "title")
    f.title:SetPoint("TOPLEFT", S.INSET, -10)
    f.title:SetText(L.AS_TITLE)
    f.close = S.Button(f, 28, 28)
    f.close:SetText("x")
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f.close:SetScript("OnClick", function() ns.SetAssignShown(false) end)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.name = S.Text(f, 13, S.MUTED)
    if ns.DisplayFont then ns.DisplayFont(f.name, 14) end
    f.name:SetPoint("TOPLEFT", S.INSET, -34)
    f.name:SetPoint("RIGHT", -S.INSET, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.hint = S.Note(f, 12)
    f.hint:SetPoint("TOPLEFT", S.INSET, -52)
    f.hint:SetPoint("RIGHT", -S.INSET, 0)
    f.hint:SetHeight(30)
    f.hint:SetJustifyH("LEFT")

    local half = math.floor((W - 2 * S.INSET - 6) / 2)
    f.reset = S.Button(f, half, 28)
    f.reset:SetText(L.AS_RESET)
    f.reset:SetPoint("BOTTOMLEFT", S.INSET, 10)
    f.reset:SetScript("OnClick", function()
        if not st.boss then return end
        ns.AssignReset(st.boss.npc)
        st.pick = nil
        refill()
    end)
    f.post = S.Button(f, half, 28)
    f.post:SetText(L.AS_POST)
    f.post:SetPoint("LEFT", f.reset, "RIGHT", 6, 0)
    f.post:SetScript("OnClick", function()
        if not st.boss then return end
        local ok, why = ns.PostTactic(st.boss.npc, "groups", st.boss.name)
        note(ok and L.TAC_N_SENT or (POST_NOTE[why] and L[POST_NOTE[why]]) or nil)
    end)

    -- what the marks beside a name mean, in words
    f.legend = CreateFrame("Frame", nil, f)
    f.legend:SetPoint("BOTTOMLEFT", S.INSET, 44)
    f.legend:SetPoint("BOTTOMRIGHT", -S.INSET, 44)
    f.legend:SetHeight(16)
    local x = 0
    local function word(make, text)
        local mark = make()
        mark:SetPoint("LEFT", f.legend, "LEFT", x, 0)
        local t = S.Text(f.legend, 12, S.FAINT)
        t:SetPoint("LEFT", mark, "RIGHT", 4, 0)
        t:SetText(text)
        x = x + 4 + (mark.GetWidth and tonumber(mark:GetWidth()) or 14) + (tonumber(t:GetStringWidth()) or 40) + 12
    end
    local function roleMark(role)
        return function()
            local t = f.legend:CreateTexture(nil, "ARTWORK")
            t:SetSize(14, 14)
            t:SetTexture(ROLES)
            t:SetTexCoord(ROLE_CUT[role][1], ROLE_CUT[role][2], ROLE_CUT[role][3], ROLE_CUT[role][4])
            return t
        end
    end
    word(roleMark("tank"), L.AS_ROLE_TANK)
    word(roleMark("heal"), L.AS_ROLE_HEAL)
    word(function() return S.Circle(f.legend, 6, S.GOLD, "ARTWORK") end, L.AS_OWN)

    f.sheetW = W - 2 * 8 - 10
    f.page = S.ScrollPage(f, f.sheetW + 10)
    f.page:SetPoint("TOPLEFT", 8, -88)
    f.page:SetPoint("BOTTOMRIGHT", -8, 66)

    return f
end

-- Is there room for the panel right of the window on this screen?
function ns.AssignFits(win, gap)
    local right = win.GetRight and win:GetRight()
    local scale = win.GetEffectiveScale and win:GetEffectiveScale()
    local screen = UIParent and UIParent.GetRight and UIParent:GetRight()
    local uis = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if type(right) ~= "number" or type(scale) ~= "number" or type(screen) ~= "number" or type(uis) ~= "number"
        or scale <= 0 then
        return true
    end
    return (right + gap + W) * scale <= screen * uis + 0.5
end

-- Shows who stands where for a boss of the Tactics tab; nil (no tactic, another tab) hides it.
function ns.FillAssign(boss)
    if not (boss and shown()) or ns.paused then
        if panel then st.boss = boss; panel:Hide() end
        return
    end
    local f = panel or build()
    local win = ns.Window()
    f:ClearAllPoints()
    -- beside the book it lies in a leather wallet of its own, edge to edge with the cover
    local book = ns.IsBook and ns.IsBook() and ns.Wallet and true or false
    local gap, out = S.GAP, 0
    if book then
        gap = ns.BOOK.right + ns.WALLET.left + ns.ASSIGN_GAP_BOOK
        out = ns.WALLET.right
    end
    local free = not ns.AssignFits(win, gap + out)
    if free then
        -- no room beside the window on this screen: never glued onto it, a window of its own
        -- that the player drags where it hides nothing (the place is kept for the session)
        book = false
        local h = win.GetHeight and tonumber(win:GetHeight()) or 0
        if h > 0 then f:SetHeight(h) end
        if st.at then
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", st.at[1], st.at[2])
        else
            f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -S.PAD, -S.PAD)
        end
    else
        f:SetPoint("TOPLEFT", win, "TOPRIGHT", gap, 0)
        f:SetPoint("BOTTOMLEFT", win, "BOTTOMRIGHT", gap, 0)
    end
    if ns.Wallet then ns.Wallet(f, book, f.close) end
    f.close:SetShown(not book)
    f.title:SetPoint("RIGHT", f, "RIGHT", book and -S.INSET or -38, 0)
    st.book, st.gap, st.free = book, gap, free
    if st.boss and st.boss.npc ~= boss.npc then st.pick = nil end
    st.boss = boss
    f.name:SetText(boss.name)
    local slots, n = ns.Assign(boss.npc)
    st.count = n
    local here = false
    for _, s in ipairs(slots) do
        for _, m in ipairs(s.people) do
            if m.name == st.pick then here = true end
        end
    end
    if not here then st.pick = nil end
    f:Show()
    f.page:SetContent(layout(f, slots))
    f.post:SetEnabled(n > 0)
    note()
end
ns.ASSIGN_GAP_BOOK = 4 -- between the book's cover and the wallet's leather
ns.ASSIGN_W = W

function ns.AssignShown() return shown() end
-- The player opens or closes the panel: their pick stands until they join or leave a raid.
function ns.SetAssignShown(on)
    st.open, st.openRaid = on and true or false, auto()
    local page = ns.TacticsPage and ns.TacticsPage()
    if on and page and page:IsShown() and page.boss and ns.Tactic(page.boss.npc) then
        ns.FillAssign(page.boss)
    elseif panel then
        panel:Hide()
    end
    if page and page.groups then page.groups:SetShown(not on) end
end
-- The group changed: in a raid the panel comes by itself, out of one it goes, and what it
-- shows is suggested again. Called by the Tactics page, which hears the roster.
function ns.AssignRosterChanged()
    local page = ns.TacticsPage and ns.TacticsPage()
    if not (page and page:IsShown()) then return end
    local t = page.boss and ns.Tactic(page.boss.npc)
    ns.FillAssign(t and page.boss or nil)
    if page.groups then page.groups:SetShown(t ~= nil and not shown()) end
end
function ns.AssignFrame() return panel end
function ns.AssignState() return st end
