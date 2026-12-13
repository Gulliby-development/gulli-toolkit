-- The panel of icons on screen (the hub's Unlock mode places it; it then shows every icon it can show) and the
-- settings window: the class buffs to watch, the other checks, when to show the panel and its look.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local panel, frame
local icons = {}
local GAP = 4
local CAP_W = 64 -- in a row with captions, each icon gets a slot this wide, its caption under it

-- Panel --------------------------------------------------------------------------------------

local function tip(owner, m)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(m.text or L.TITLE)
    if m.sample then
        GameTooltip:AddLine(L.TIP_SAMPLE, 0.6, 0.61, 0.66, true)
    elseif m.left then
        GameTooltip:AddLine(L.TIP_ENDS:format(ns.Short(m.left)), 1, 0.72, 0.3)
    elseif m.hint then
        GameTooltip:AddLine(m.hint, 1, 0.72, 0.3, true) -- a hint, nothing is missing: what to do for it
    else
        GameTooltip:AddLine(L.TIP_MISSING, 0.93, 0.42, 0.40)
    end
    if m.none then GameTooltip:AddLine(L.TIP_NONE, 0.93, 0.42, 0.40, true) end
    if m.kitItem and not ns.moving then GameTooltip:AddLine(L.TIP_KIT_OFF, 0.6, 0.61, 0.66, true) end
    local hint = ns.moving and L.DRAG or m.act and L.TIP_ACT or (m.buy and L.TIP_BUY) or (m.pin and L.TIP_PIN) or L.TIP_LOCKED
    GameTooltip:AddLine(hint, 0.6, 0.61, 0.66, true)
    GameTooltip:Show()
end

function ns.KitItemOffClick(id, name, icon)
    ns.SetKitItem(id, false)
    if GameTooltip then GameTooltip:Hide() end
    if S.Toast then
        S.Toast({ key = "kitoff", icon = icon, title = L.KIT_OFF_T, text = L.KIT_OFF_X:format(name or ("item:" .. id)), seconds = 10,
                  buttons = { { text = L.KIT_UNDO, onClick = function() ns.SetKitItem(id, true) end } } })
    end
end

-- The most a column of icons may be high (columnMax, set in the hub's Unlock mode or, alone, on
-- the Look tab): the icons are secure buttons, which cannot scroll in a fight, so a longer column
-- goes on in a second one beside it, laid out out of combat only, like every move of the icons.
ns.COLUMN_HEIGHT = S.HeightLimit(function() return ns.db end, "columnMax", 600, 60, 900,
    function() if ns.Refresh then ns.Refresh() end end)

-- How many icons of `size` one column holds under the limit.
function ns.ColumnRows(size)
    size = tonumber(size) or 40
    return math.max(1, math.floor((ns.COLUMN_HEIGHT.get() + GAP) / (size + GAP)))
end

local function buildPanel()
    panel = CreateFrame("Frame", "GulliRemindersPanel", UIParent)
    panel:SetSize(40, 40)
    panel:SetFrameStrata("MEDIUM")
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    -- In the hub's Unlock mode the mover lies over it: drag to place, right click to reset.
    S.Mover(panel, { label = L.TITLE, hint = L.DRAG, height = ns.COLUMN_HEIGHT,
        save = function(point, rel, x, y) ns.db.point = { point, x, y, rel } end,
        reset = function() ns.db.point = nil; ns.Refresh() end })
end

-- The panel for the hub's Unlock mode, built when it is asked for.
function ns.PanelFrame()
    if not panel and ns.db then buildPanel() end
    return panel
end

local function keyDown()
    return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and true or false
end

-- A left click does what the icon asks (cast, use, apply to the weapon); the button is secure,
-- so its attributes change only out of combat, and the panel is hidden in combat anyway.
-- A right click, or a left click on an icon without an action, opens the settings; at an open
-- vendor a count icon buys what is missing.
local function postClick(self, button, down)
    if down ~= keyDown() then return end
    local m = self.m
    -- Shift and a right click on a Buff Advisor item: no reminder for that item any more (Undo on the notice).
    if button == "RightButton" and m and m.kitItem and not ns.moving and IsShiftKeyDown and IsShiftKeyDown() then
        ns.KitItemOffClick(m.kitItem, m.kitName, m.icon)
        return
    end
    if button == "RightButton" then ns.Toggle(); return end
    if ns.moving then return end
    if m and m.act and ns.NoteClick then ns.NoteClick(m.key) end
    if m and m.buy and ns.Buy(m) > 0 then return end
    -- A pet skill hint whose beast or trainer is near: a pin on it and the map.
    if m and m.pin and ns.PetShowOnMap(m.pin) then return end
    if not (m and m.act) then ns.Toggle() end
end

local function aim(b, m)
    local act = not ns.moving and m and not m.sample and m.act or nil
    b:SetAttribute("type1", act and act.type or nil)
    b:SetAttribute("spell1", act and act.spell or nil)
    b:SetAttribute("item1", act and act.item or nil)
    b:SetAttribute("macrotext1", act and act.macrotext or nil)
    b:SetAttribute("unit1", act and act.type == "spell" and "player" or nil)
end

local function icon(i)
    if icons[i] then return icons[i] end
    local b = CreateFrame("Button", "GulliRemindersIcon" .. i, panel, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetFrameLevel(panel:GetFrameLevel() + 5) -- above the drag frame, so each icon has its tooltip
    S.HudIcon(b, ns.db.size or 40)
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetColorTexture(1, 1, 1, 0.15)
    S.RoundMask(b, h, S.ROUND_SQ)
    b.label = S.Text(b, 12, S.TEXT, "OUTLINE")
    b.label:SetWordWrap(false)
    b:SetScript("PostClick", postClick)
    b:SetScript("OnEnter", function(self) tip(self, self.m) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    icons[i] = b
    return b
end

-- Places the icons in a row or a column with the size, opacity and place from the settings.
local function layout(list, missingKeys)
    local d = ns.db
    local size = d.size
    local n = #list
    -- A row with captions spaces the icons by the caption's slot, so a caption never pushes another.
    local captions = d.labels and not d.vertical
    local slot = captions and math.max(size, CAP_W) or size
    local per = d.vertical and ns.ColumnRows(size) or n
    -- a column's width: the icon, and with names its widest name beside it
    local colW = size
    if d.vertical and d.labels and n > per then
        for i, m in ipairs(list) do
            local b = icon(i)
            b.label:SetText(m.text or "")
            colW = math.max(colW, size + 8 + math.ceil(tonumber((b.label:GetStringWidth())) or 0))
        end
    end
    for i, m in ipairs(list) do
        local b = icon(i)
        b.m = m
        b:SetSize(size, size)
        b:ClearAllPoints()
        if d.vertical then
            local col, row = math.floor((i - 1) / per), (i - 1) % per
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", col * (colW + 2 * GAP), -row * (size + GAP))
        else b:SetPoint("TOPLEFT", panel, "TOPLEFT", (i - 1) * (slot + GAP) + (slot - size) / 2, 0) end
        b:SetIcon(m.icon)
        aim(b, m)
        local dim = m.sample and missingKeys and not missingKeys[m.key]
        b:SetDone(dim)
        b:SetAlpha(dim and 0.6 or 1)
        -- Red and pulsing: missing; yellow with the time on it: runs out soon.
        local state = nil
        if not (dim or m.sample) then state = (m.left or m.hint) and "soon" or "need" end
        b:SetState(state)
        b:SetMid(m.left and ns.Short(m.left) or "")
        b:SetCount(m.count and tostring(m.count) or "")
        b.label:ClearAllPoints()
        if captions then
            b.label:SetPoint("TOP", b, "BOTTOM", 0, -3)
            b.label:SetWidth(slot + GAP)
            b.label:SetJustifyH("CENTER")
            b.label:SetText(ns.Caption(m))
        else
            b.label:SetPoint("LEFT", b, "RIGHT", 8, 0)
            b.label:SetWidth(0)
            b.label:SetJustifyH("LEFT")
            b.label:SetText(m.text or "")
        end
        b.label:SetShown(d.labels)
        b:Show()
    end
    for i = n + 1, #icons do icons[i]:Hide() end
    if d.vertical then
        local cols, rows = math.max(1, math.ceil(n / per)), math.min(n, per)
        panel:SetSize(cols * size + (cols - 1) * (colW - size + 2 * GAP), rows * size + math.max(0, rows - 1) * GAP)
    else panel:SetSize(n * slot + math.max(0, n - 1) * GAP, size) end
    panel:SetMoving(ns.moving)
    panel:SetAlpha(math.max(0.2, d.alpha / 100))
    panel:ClearAllPoints()
    local p = d.point or ns.PANEL_POINT
    panel:SetPoint(p[1], UIParent, p[4] or p[1], p[2], p[3])
end

local refreshWindow

local function alert(missing)
    local d = ns.db
    -- A pet skill hint has its own notice; the sound is for what is missing.
    local new = {}
    for _, m in ipairs(ns.NewOnes(missing)) do if not m.hint then new[#new + 1] = m end end
    -- The Sound and text row of the place table says where a new reminder rings.
    if #new == 0 or ns.moving or not ns.GroupHere("alert") then return end
    if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
    if UIErrorsFrame then UIErrorsFrame:AddMessage(new[1].text, 1, 0.72, 0.3) end
end

-- In a fight the secure icons cannot move, show or hide, and their clicks cannot change. So an
-- icon whose need was met fades out (alpha may change), and what went missing since the fight
-- began (a form lost to death, a buff that fell off) shows on a plain strip after them, with
-- no click: the player uses their own key.
local strip
local stripIcons = {}

local function stripIcon(j)
    if stripIcons[j] then return stripIcons[j] end
    local b = CreateFrame("Button", nil, strip)
    S.HudIcon(b, ns.db.size or 40)
    b.label = S.Text(b, 12, S.TEXT, "OUTLINE")
    b.label:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        tip(self, self.m)
        if GameTooltip then GameTooltip:AddLine(L.TIP_COMBAT, 0.6, 0.61, 0.66, true); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    stripIcons[j] = b
    return b
end

function ns.CombatView(missing)
    local d = ns.db
    local size = d.size
    local captions = d.labels and not d.vertical
    local slot = captions and math.max(size, CAP_W) or size
    local now = {}
    for _, m in ipairs(missing) do now[m.key] = m end
    local shown = 0
    local onPanel = panel and panel:IsShown()
    for i, b in ipairs(icons) do
        if onPanel and b:IsShown() and b.m and not b.m.sample then
            shown = i
            local m = now[b.m.key]
            if not (m and m.unsure) then b:SetAlpha(m and 1 or 0) end -- unsure: left as it was
            if m and not m.unsure then
                b:SetMid(m.left and ns.Short(m.left) or "")
                now[b.m.key] = nil
            end
        end
    end
    local extra = {}
    for _, m in ipairs(missing) do
        if now[m.key] and not m.unsure then extra[#extra + 1] = m end
    end
    if #extra == 0 then
        if strip then strip:Hide() end
        return extra
    end
    if not panel then buildPanel() end
    if #icons == 0 then
        -- No secure icon yet, so the panel is a plain frame and may be placed now.
        local p = d.point or ns.PANEL_POINT
        panel:ClearAllPoints()
        panel:SetPoint(p[1], UIParent, p[4] or p[1], p[2], p[3])
        panel:SetSize(size, size)
    end
    if not strip then
        strip = CreateFrame("Frame", "GulliRemindersCombat", UIParent)
        strip:SetFrameStrata("MEDIUM")
    end
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    strip:SetSize(size, size)
    strip:SetAlpha(math.max(0.2, d.alpha / 100))
    for j, m in ipairs(extra) do
        local b = stripIcon(j)
        local k = shown + j - 1
        b.m = m
        b:SetSize(size, size)
        b:ClearAllPoints()
        if d.vertical then b:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, -k * (size + GAP))
        else b:SetPoint("TOPLEFT", strip, "TOPLEFT", k * (slot + GAP) + (slot - size) / 2, 0) end
        b:SetIcon(m.icon)
        b:SetState((m.left or m.hint) and "soon" or "need")
        b:SetMid(m.left and ns.Short(m.left) or "")
        b:SetCount("")
        b.label:ClearAllPoints()
        if captions then
            b.label:SetPoint("TOP", b, "BOTTOM", 0, -3)
            b.label:SetWidth(slot + GAP)
            b.label:SetJustifyH("CENTER")
            b.label:SetText(ns.Caption(m))
        else
            b.label:SetPoint("LEFT", b, "RIGHT", 8, 0)
            b.label:SetWidth(0)
            b.label:SetJustifyH("LEFT")
            b.label:SetText(m.text or "")
        end
        b.label:SetShown(d.labels)
        b:Show()
    end
    for j = #extra + 1, #stripIcons do stripIcons[j]:Hide() end
    strip:Show()
    return extra
end

function ns.Refresh()
    local missing, why = ns.Missing()
    local d = ns.db
    if InCombatLockdown() then
        if not ns.moving then ns.CombatView(missing) end
        local sure = {}
        for _, m in ipairs(missing) do if not m.unsure then sure[#sure + 1] = m end end
        if refreshWindow then refreshWindow(sure) end
        return sure
    end
    if strip then strip:Hide() end
    alert(missing)
    local list, keys
    if ns.moving and why ~= "combat" then
        keys = {}
        for _, m in ipairs(missing) do keys[m.key] = m end
        list = ns.Sample()
        for i, m in ipairs(list) do
            if keys[m.key] then list[i] = keys[m.key]; list[i].sample = nil end
        end
    elseif #missing > 0 then
        list = missing
    end
    if list then
        if not panel then buildPanel() end
        layout(list, keys)
        panel:Show()
    elseif panel then
        panel:Hide()
    end
    if refreshWindow then refreshWindow(missing, why) end
    return missing
end

-- Window --------------------------------------------------------------------------------------

local function numberEdit(parent, key)
    local e = S.Edit(parent, 44, 22)
    e:SetNumeric(true)
    e:SetMaxLetters(4)
    e:SetText(tostring(ns.db[key]))
    e:SetScript("OnShow", function(self) self:SetText(tostring(ns.db[key])) end)
    local function apply(self)
        local n = tonumber(self:GetText())
        if n then ns.db[key] = n end
        self:SetText(tostring(ns.db[key]))
        self:ClearFocus()
        ns.Refresh()
    end
    e:SetScript("OnEnterPressed", apply)
    e:SetScript("OnEditFocusLost", function(self) S.SetBorder(self, S.EDGE); apply(self) end)
    return e
end

-- The short name of a setting for its cell, when the language has one.
local function short(key)
    local s = L["S_" .. key]
    return s ~= "S_" .. key and s or nil
end

local function switch(key, label, desc, extra)
    return { label, desc, function() return ns.db[key] end, function(v) ns.SetPref(key, v) end,
             extra = extra, icon = ns.OPT_ICON[key], short = short(key) }
end

-- A setting with a list of values to pick one from.
local function pick(key, label, desc, values, text, get, set)
    return { label, desc, get or function() return ns.db[key] end, set or function(v) ns.SetPref(key, v) end,
             values = values, text = text, icon = ns.OPT_ICON[key], short = short(key) }
end

-- A tile low enough for a settings cell: the icon and one line.
local function lowTile(t)
    t.sub:Hide()
    t.title:ClearAllPoints()
    t.title:SetPoint("LEFT", t.item, "RIGHT", 5, 0)
    t.title:SetPoint("RIGHT", -4, 0)
    return t
end

-- The item on the cursor, or nil.
local function cursorItem()
    if not GetCursorInfo then return nil end
    local kind, id = GetCursorInfo()
    if kind == "item" and id then
        if ClearCursor then ClearCursor() end
        return id
    end
end

-- A tile that shows what a setting uses: the item's icon and name, dimmed while it is only the
-- best one in the bags. An item dropped on it (or clicked with on the cursor) becomes the pick;
-- a right click clears it. get/set read and write the pick, auto() gives the automatic one.
local function itemPick(parent, get, set, auto, fallback, tipText)
    local t = lowTile(S.IconTile(parent, 176, 26))
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function t:Refresh()
        local id = get()
        local shown = id or auto()
        self.shown, self.mine = shown, id ~= nil
        self:Set({ icon = shown and ns.ItemIcon(shown) or fallback,
                   title = shown and (ns.ItemName(shown) or ("#" .. shown)) or L.PICK_NONE,
                   sub = id and L.PICK_MINE or L.PICK_AUTO })
        self.item:SetAlpha(id and 1 or 0.65)
    end
    local function take()
        local id = cursorItem()
        if id then set(id) end
        t:Refresh()
    end
    t:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then set(nil); self:Refresh() else take() end
    end)
    t:SetScript("OnReceiveDrag", take)
    t:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tipText)
        if self.shown then GameTooltip:AddLine(ns.ItemName(self.shown) or ("#" .. self.shown), 1, 1, 1) end
        GameTooltip:AddLine(L.PICK_TIP, 0.6, 0.61, 0.66, true)
        GameTooltip:Show()
    end)
    t:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    t:SetScript("OnShow", function(self) self:Refresh() end)
    t:Refresh()
    return t
end

-- The shaman's imbue: a click steps through the imbues learned (right click: back).
local function imbuePick(parent)
    local t = lowTile(S.IconTile(parent, 176, 26))
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function t:Refresh()
        local _, id = ns.WeaponPick("main")
        local mine = ns.ClassPref("imbue")
        self.shown, self.mine = id, mine ~= nil and mine == id
        self:Set({ icon = id and ns.SpellIconOf(id) or ns.KIT_ICON.IMBUE,
                   title = id and ns.SpellNameOf(id) or L.NOT_KNOWN, sub = self.mine and L.PICK_MINE or L.PICK_BEST })
    end
    t:SetScript("OnClick", function(self, mouse)
        local known = {}
        for _, id in ipairs(ns.IMBUES) do if ns.Knows(id) then known[#known + 1] = id end end
        if #known == 0 then return end
        local at = 1
        for i, id in ipairs(known) do if id == self.shown then at = i end end
        at = (at - 1 + (mouse == "RightButton" and -1 or 1)) % #known + 1
        ns.SetClassPref("imbue", known[at])
        self:Refresh()
    end)
    t:SetScript("OnShow", function(self) self:Refresh() end)
    t:Refresh()
    return t
end

-- A scrolling column; returns the column frame and its stack.
local function column(body, width, anchor)
    local sf = S.Scroll(body)
    sf:SetPoint("TOP" .. anchor, anchor == "LEFT" and 0 or -10, 0)
    sf:SetPoint("BOTTOM" .. anchor, anchor == "LEFT" and 0 or -10, 0)
    sf:SetWidth(width - 10)
    sf.child:SetWidth(width - 10)
    return sf, S.Stack(sf.child)
end

local CUSTOM_ROWS = 5
local customList
local KIT_ROWS = 3
local kitList
local PET_ROWS, PET_ROW_H = 4, 58

-- The world map opened from a hint must not hide behind the window: while that map shows, the
-- window (and the hub around it) lies under the map, and comes back up when the map or the
-- window closes. Only our own frames change strata, never the game's map.
local lowered
function ns.MapClosed()
    if not lowered then return end
    for _, x in ipairs(lowered) do x[1]:SetFrameStrata(x[2]) end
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

-- A hunter's card: the ranks the pet can learn now (who teaches each, a tick to watch the skill,
-- the map button), then the next rank each other skill waits for. Returns the card and its height.
local petList
local function petCard(parent)
    local card = S.Card(parent, L.SEC_PETSKILLS, nil, ns.OPT_ICON.petSkills)
    -- The card's own switch: the same setting as the cell under Class supplies, so hints can be
    -- turned off where they show.
    local onOff = S.MiniSwitch(card)
    onOff:SetPoint("TOPRIGHT", -2, -6)
    card.hint:ClearAllPoints()
    card.hint:SetPoint("RIGHT", onOff, "LEFT", 2, 0)
    onOff:SetScript("OnClick", function(self)
        local on = not self:GetChecked()
        ns.SetPref("petSkills", on)
        if on then ns.CheckPetSkills() end
        if frame and frame.grids then for _, g in ipairs(frame.grids) do g:Refresh() end end
    end)
    onOff:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.OPT_PETSKILLS)
        GameTooltip:AddLine(L.OPT_PETSKILLS_D, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    onOff:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local listH = PET_ROWS * PET_ROW_H
    local list = S.List(card.body, PET_ROW_H, function(r)
        r:EnableMouse(true)
        r.icon = S.IconBox(r, 28)
        r.icon:SetPoint("TOPLEFT", 0, -6)
        r.watch = S.Check(r)
        r.watch:SetPoint("RIGHT", 0, 0)
        r.map = S.Button(r, 28, 28)
        r.map:SetPoint("RIGHT", r.watch, "LEFT", -4, 0)
        S.SetButtonIcon(r.map, ns.OPT_ICON.where, 16)
        r.name = S.Text(r, 13)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 2)
        r.name:SetPoint("RIGHT", r.map, "LEFT", -6, 0)
        r.name:SetWordWrap(false)
        r.where = S.Text(r, 12, S.MUTED)
        r.where:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
        r.where:SetPoint("RIGHT", r.map, "LEFT", -6, 0)
        r.where:SetJustifyH("LEFT")
        r.where:SetWordWrap(true)
        r.where:SetMaxLines(2)
        local function tipOn(owner, more)
            local e = r.e
            if not (e and GameTooltip) then return end
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            GameTooltip:SetText(e.label)
            GameTooltip:AddLine(ns.PetWhere(e), 1, 1, 1, true)
            if e.map and not (e.x and e.x > 0) then GameTooltip:AddLine(L.PS_NO_SPOT, 0.6, 0.61, 0.66, true) end
            if e.others and #e.others > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L.PS_OTHERS, 0.6, 0.61, 0.66)
                for _, o in ipairs(e.others) do
                    local line = o.who .. " (" .. o.levels .. ")"
                    if o.zone ~= "" then line = line .. ", " .. o.zone end
                    GameTooltip:AddLine(line, 1, 1, 1, true)
                end
                if (e.more or 0) > 0 then GameTooltip:AddLine(L.PS_MORE:format(e.more), 0.6, 0.61, 0.66) end
            end
            if more then GameTooltip:AddLine(more, 0.6, 0.61, 0.66, true) end
            GameTooltip:Show()
        end
        local function tipOff() if GameTooltip then GameTooltip:Hide() end end
        r:SetScript("OnEnter", function(self) tipOn(self) end)
        r:SetScript("OnLeave", tipOff)
        r.map:HookScript("OnEnter", function(self) tipOn(self, L.PS_MAP_TIP) end)
        r.map:HookScript("OnLeave", tipOff)
        r.watch:HookScript("OnEnter", function(self) tipOn(self, L.PS_WATCH) end)
        r.watch:HookScript("OnLeave", tipOff)
        r.map:SetScript("OnClick", function() if r.e then ns.PetShowOnMap(r.e) end end)
        r.watch:SetScript("OnClick", function(self)
            if r.e then ns.SetPetSkill(r.e.key, not self:GetChecked()) end
        end)
    end, function(r, e)
        r.e = e
        local hint = e.how ~= "later"
        r.icon:SetIcon(e.icon)
        r.icon:SetAlpha((hint and not e.off) and 1 or 0.5)
        r.name:SetText(e.label)
        local c = (hint and not e.off) and S.TEXT or S.MUTED
        r.name:SetTextColor(c[1], c[2], c[3], 1)
        r.where:SetText(ns.PetWhere(e))
        r.map:SetShown(hint and e.how ~= "teach" and e.map ~= nil)
        r.watch:SetShown(hint)
        r.watch:SetChecked(not e.off)
    end)
    list:SetPoint("TOPLEFT")
    list:SetPoint("RIGHT", card.body, "RIGHT", -10, 0)
    list:SetHeight(listH)
    local empty = S.Empty(list)
    function list:Refresh()
        local on = ns.db.petSkills == true
        onOff:SetChecked(on)
        local items, why = {}, "off"
        if on then items, why = ns.PetSkills(true) end
        self:SetData(items)
        empty:SetShown(#items == 0)
        if #items == 0 then empty:Set(why == "off" and L.PS_OFF or why == "nopet" and L.PS_NOPET or L.PS_NONE) end
        if not on then card:SetTitle(L.SEC_PETSKILLS, ""); return end
        local level = not why and UnitLevel and UnitLevel("pet")
        local known = type(level) == "number" and not (issecretvalue and issecretvalue(level))
        card:SetTitle(L.SEC_PETSKILLS, known and L.PS_PETLEVEL:format(level) or "")
    end
    petList = list
    return card, card:Fit(listH)
end

-- The window (owner's OK of 2026-12-13): a tab per kind of reminder, each with a line that says
-- where it works, and the Where tab with the one table of what is reminded where.
ns.TABS = { "class", "items", "kit", "checks", "where", "look" }
local TAB_ICON = {
    class = "Interface\\Icons\\Spell_Holy_WordFortitude", items = "Interface\\Icons\\INV_Misc_Food_14",
    kit = "Interface\\Icons\\INV_Potion_97", checks = "Interface\\Icons\\Trade_BlackSmithing",
    where = "Interface\\Icons\\INV_Misc_Map_01", look = "Interface\\Icons\\INV_Misc_Spyglass_03",
}
-- The row of the place table a tab's reminders follow.
local TAB_GROUP = { class = "class", items = "items", kit = "kit", checks = "checks" }
ns.SPOT_ICON = {
    world = "Interface\\Icons\\INV_Misc_Map_01", dungeon = "Interface\\Icons\\INV_Misc_Key_03",
    raid = "Interface\\Icons\\INV_Misc_Head_Dragon_01", pvp = "Interface\\Icons\\INV_BannerPVP_02",
    city = "Interface\\Icons\\Spell_Nature_Sleep",
}
ns.GROUP_ICON = {
    class = TAB_ICON.class, items = TAB_ICON.items, kit = TAB_ICON.kit, checks = TAB_ICON.checks,
    alert = "Interface\\Icons\\INV_Misc_Bell_01",
}
local tabs, tabKeys, pages, built, placeTable = nil, {}, {}, {}, nil
local worksLines = {}

local function tabIndex(key)
    for i, k in ipairs(tabKeys) do if k == key then return i end end
end

-- "Works in: Dungeons, Raids" with a way to the table; one per tab that follows a row of it.
local function worksLine(parent, group)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(28)
    f.icon = S.IconBox(f, 18, TAB_ICON.where)
    f.icon:SetPoint("LEFT", 2, 0)
    f.go = S.Button(f, 120, 28)
    f.go:SetText(L.WORKS_CHANGE)
    f.go:SetWidth(math.max(90, (tonumber(f.go.text and f.go.text:GetStringWidth()) or 80) + 24))
    f.go:SetPoint("RIGHT", 0, 0)
    f.go:SetScript("OnClick", function() ns.ShowTab("where") end)
    f.text = S.Text(f, 12, S.MUTED)
    f.text:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    f.text:SetPoint("RIGHT", f.go, "LEFT", -8, 0)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    function f:Refresh() self.text:SetText(ns.PlacesText(group)) end
    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.PlacesText(group), 1, 1, 1, 1, true)
        GameTooltip:AddLine(L.WORKS_TIP, 0.6, 0.61, 0.66, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f:Refresh()
    worksLines[#worksLines + 1] = f
    return f
end

-- The table of the Where tab: a row per group, a switch per spot; the column of the spot the
-- character is in now is lit and named under the table.
local ROW_H, HEAD_H2 = 36, 50
local function buildTable(parent, width)
    local groups = {}
    for _, g in ipairs(ns.GROUPS) do
        if g ~= "kit" or ns.HasKit() then groups[#groups + 1] = g end
    end
    local card = S.Card(parent, L.SEC_WHERE, nil, TAB_ICON.where)
    local inner = width - 2 * S.INSET
    local labelW = math.floor(inner * 0.34)
    local colW = math.floor((inner - labelW) / #ns.SPOTS)
    local t = { cells = {}, cols = {}, rows = {} }
    for j, spot in ipairs(ns.SPOTS) do
        local x = labelW + (j - 1) * colW
        local lit = card.body:CreateTexture(nil, "BACKGROUND")
        lit:SetColorTexture(1, 1, 1, 0.05)
        lit:SetPoint("TOPLEFT", x + 2, 0)
        lit:SetSize(colW - 4, HEAD_H2 + #groups * ROW_H)
        lit:Hide()
        local icon = S.IconBox(card.body, 20, ns.SPOT_ICON[spot])
        icon:SetPoint("TOP", card.body, "TOPLEFT", x + colW / 2, -4)
        local name = S.Text(card.body, 12, S.TEXT)
        name:SetPoint("TOP", icon, "BOTTOM", 0, -4)
        name:SetWidth(colW - 6)
        name:SetJustifyH("CENTER")
        name:SetWordWrap(false)
        name:SetText(L["SPOT_" .. spot:upper()])
        t.cols[spot] = { lit = lit, name = name }
    end
    for i, g in ipairs(groups) do
        local y = -(HEAD_H2 + (i - 1) * ROW_H)
        local line = S.Divider(card.body, S.LINE)
        line:SetPoint("TOPLEFT", 0, y)
        line:SetPoint("TOPRIGHT", 0, y)
        local icon = S.IconBox(card.body, 20, ns.GROUP_ICON[g])
        icon:SetPoint("LEFT", card.body, "TOPLEFT", 2, y - ROW_H / 2)
        local name = S.Text(card.body, 13, S.TEXT)
        name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        name:SetWidth(labelW - 36)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetText(L["GROUP_" .. g:upper()])
        local hit = CreateFrame("Frame", nil, card.body)
        hit:SetPoint("TOPLEFT", 0, y)
        hit:SetSize(labelW, ROW_H)
        hit:EnableMouse(true)
        hit:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["GROUP_" .. g:upper()])
            GameTooltip:AddLine(L["GROUP_" .. g:upper() .. "_D"], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        t.rows[g] = { name = name, icon = icon }
        t.cells[g] = {}
        for j, spot in ipairs(ns.SPOTS) do
            local sw = S.MiniSwitch(card.body)
            sw:SetPoint("CENTER", card.body, "TOPLEFT", labelW + (j - 1) * colW + colW / 2, y - ROW_H / 2)
            sw:SetScript("OnClick", function(self) ns.SetPlace(g, spot, not self:GetChecked()) end)
            sw:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["GROUP_" .. g:upper()] .. ", " .. L["SPOT_" .. spot:upper()])
                GameTooltip:AddLine(L["SPOT_" .. spot:upper() .. "_D"], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            sw:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            t.cells[g][spot] = sw
        end
    end
    local bodyH = HEAD_H2 + #groups * ROW_H
    t.now = S.Text(card.body, 12, S.MUTED)
    t.now:SetPoint("TOPLEFT", 2, -(bodyH + 10))
    t.now:SetPoint("RIGHT", 0, 0)
    t.now:SetJustifyH("LEFT")
    t.now:SetWordWrap(false)
    function t:Refresh()
        local here = ns.SpotNow()
        for spot, c in pairs(self.cols) do
            c.lit:SetShown(spot == here)
            local col = spot == here and S.GOLD or S.TEXT
            c.name:SetTextColor(col[1], col[2], col[3], 1)
        end
        for g, row in pairs(self.cells) do
            -- the kit's row is dim while the kit's reminders are off as a whole
            local dim = g == "kit" and ns.db.kit ~= true
            self.rows[g].name:SetAlpha(dim and 0.45 or 1)
            for spot, sw in pairs(row) do
                sw:SetChecked(ns.PlaceOn(g, spot))
                sw:SetAlpha(dim and 0.45 or 1)
            end
        end
        self.now:SetText(L.WHERE_NOW:format(L["SPOT_" .. here:upper()]))
    end
    t.card = card
    t:Refresh()
    return card, card:Fit(bodyH + 10 + 18), t
end

local function build()
    frame = S.Window("GulliRemindersFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    -- Showing and placing the panel is the hub's (Frames on screen), so the footer holds only the status.
    local ft = S.Footer(frame)
    frame.tiles = {}
    frame.grids = {}
    frame.steppers = {}
    local body, width = frame.body, frame.inner[1]
    local cw = width - 10
    local function stepper(key, step, min, max, fmt)
        local st = S.Stepper(body, function() return ns.db[key] end, function(v) ns.SetPref(key, v) end,
            step, min, max, fmt, 104)
        frame.steppers[#frame.steppers + 1] = st
        return st
    end
    local function grid(page, st, sections, cols)
        local card, h, g = S.CompactCard(page.inner, cw, sections, cols or 3)
        st:Add(card, h)
        frame.grids[#frame.grids + 1] = g
        return g
    end
    -- A page under the tabs, built when it first shows: its line of where it works, then make(page, stack).
    local function newPage(key, make)
        local page = S.ScrollPage(body, width)
        page:SetPoint("TOPLEFT", 0, -30 - S.GAP)
        page:SetPoint("BOTTOMRIGHT")
        local st = S.Stack(page.inner)
        if TAB_GROUP[key] then st:Add(worksLine(page.inner, TAB_GROUP[key]), 28, 6) end
        make(page, st)
        page:SetContent(st:Height())
        return page
    end
    local className = UnitClass("player")
    local e = ns.Extras()
    local makers = {}

    -- Class: the buffs, what goes on the weapons, the items the class makes, pet, ammo, shards.
    makers.class = function(page, st)
        local rows = {}
        for _, b in ipairs(ns.ClassBuffs()) do
            local key = b.key
            rows[#rows + 1] = { b.name, not b.known and L.NOT_KNOWN or nil,
                function() return ns.Tracked({ key = key, on = b.on, tank = b.tank }) end,
                function(v) ns.SetTracked(key, v) end, icon = b.icon }
        end
        local mine = {}
        local function classSwitch(key, label, desc, icon)
            return { label, desc, function() return ns.ClassPref(key) end, function(v) ns.SetClassPref(key, v) end, icon = icon }
        end
        local kit = e.weapon
        if kit then
            mine[#mine + 1] = classSwitch("weapon", L["KIT_" .. kit.kind], L["KIT_" .. kit.kind .. "_D"], ns.KIT_ICON[kit.kind])
            if kit.spells then
                frame.tiles.main = imbuePick(body)
                mine[#mine + 1] = { L.OPT_IMBUE, nil, icon = ns.OPT_ICON.mainHand, control = frame.tiles.main }
            else
                local function hand(key, label, icon)
                    frame.tiles[key] = itemPick(body, function() return ns.ClassPref(key) end,
                        function(v) ns.SetClassPref(key, v) end, function() return ns.WeaponPick(key, true) end,
                        ns.KIT_ICON[kit.kind], L["KIT_" .. kit.kind])
                    mine[#mine + 1] = { label, nil, icon = icon, control = frame.tiles[key] }
                end
                hand("main", L.HAND_MAIN, ns.OPT_ICON.mainHand)
                if kit.off then hand("off", L.HAND_OFF, ns.OPT_ICON.offHand) end
            end
        end
        for _, c in ipairs(ns.ClassItems()) do
            mine[#mine + 1] = classSwitch(c.key:lower(), L["OPT_" .. c.key], not c.spell and L.NOT_KNOWN or nil,
                ns.SpellIconOf(c.spell or c.spells[#c.spells]))
        end
        if e.pet then
            local r = switch("pet", L.OPT_PET)
            r.icon = ns.PetIcon()
            mine[#mine + 1] = r
            local _, class = UnitClass("player")
            if class == "WARLOCK" then
                local names = {}
                for _, id in ipairs(ns.WARLOCK_PETS) do names[id] = ns.SpellNameOf(id) end
                local r2 = pick("lockPet", L.OPT_LOCK_PET, nil, ns.WARLOCK_PETS, function(v) return names[v] or "?" end,
                    function() return ns.db.lockPet or ns.WARLOCK_PETS[1] end)
                r2.icon = ns.PetIcon()
                mine[#mine + 1] = r2
            end
        end
        if e.petSkills then
            local r = switch("petSkills", L.OPT_PETSKILLS, L.OPT_PETSKILLS_D)
            local set = r[4]
            r[4] = function(v) set(v); if v then ns.CheckPetSkills() end end
            mine[#mine + 1] = r
        end
        if e.petFeed then
            local r = switch("petFeed", L.OPT_PETFEED, L.OPT_PETFEED_D)
            r.icon = ns.SpellIconOf(6991) or r.icon
            mine[#mine + 1] = r
        end
        -- The hawk bar's show switch, here too, since a hunter looks for it in the window
        -- (owner's request of 2026-12-05); the place is set in the hub's Unlock mode.
        if e.hawks then
            local r = switch("hawks", L.FR_HAWKS, L.OPT_HAWKS_D)
            r.icon = ns.HawkIcon and ns.HawkIcon() or r.icon
            mine[#mine + 1] = r
        end
        if e.ammo then mine[#mine + 1] = switch("ammo", L.OPT_AMMO, nil, numberEdit(body, "ammoMin")) end
        if e.shards then mine[#mine + 1] = switch("shards", L.OPT_SHARDS, nil, numberEdit(body, "shardsMin")) end
        local sections = {}
        if #rows > 0 then sections[#sections + 1] = { L.SEC_BUFFS .. ", " .. className, rows } end
        if #mine > 0 then sections[#sections + 1] = { L.SEC_CLASS .. ", " .. className, mine } end
        sections[#sections + 1] = { L.SEC_GROUP, { switch("others", L.OPT_OTHERS, L.OPT_OTHERS_D) } }
        grid(page, st, sections)
        if #rows == 0 then
            local card = S.Card(page.inner, L.SEC_BUFFS, className)
            local p, ph = S.Paragraph(card.body, L.NO_BUFFS, cw - 2 * S.INSET)
            p:SetPoint("TOPLEFT")
            st:Add(card, card:Fit(ph))
        end
        if e.petSkills then st:Add(petCard(page.inner)) end
    end

    -- Consumables: food (the tile shows the one a click eats), the attractor, the player's own.
    makers.items = function(page, st)
        frame.tiles.food = itemPick(body, function() return ns.db.foodItem end, function(v) ns.SetPref("foodItem", v) end,
            function() return ns.FoodPick(true) end, ns.OPT_ICON.food, L.SET_FOOD_TIP)
        grid(page, st, { { L.SEC_ITEMS, {
            switch("food", L.OPT_FOOD),
            { L.SET_FOOD, nil, icon = ns.OPT_ICON.foodItem, control = frame.tiles.food },
            switch("attractor", L.OPT_ATTRACTOR, L.OPT_ATTRACTOR_D .. "\n" .. L.ATTRACTOR_WHERE),
        } } })
        local own = S.Card(page.inner, L.SEC_CUSTOM, nil, "Interface\\Icons\\INV_Misc_Note_02")
        local drop = S.DropZone(own.body, L.DROP, function()
            local id = cursorItem()
            if id then ns.AddItem(id) end
        end, 40)
        drop:SetPoint("TOPLEFT")
        drop:SetPoint("TOPRIGHT")
        local hint = S.Note(own.body, 12)
        hint:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -6)
        hint:SetPoint("TOPRIGHT", drop, "BOTTOMRIGHT", 0, -6)
        hint:SetText(L.CUSTOM_HINT)
        local listH = CUSTOM_ROWS * 36
        local list = S.List(own.body, 36, function(r)
            r.icon = S.IconBox(r, 26)
            r.icon:SetPoint("LEFT", 0, 0)
            r.del = S.Button(r, 28, 28)
            r.del:SetText("x")
            r.del:SetPoint("RIGHT", 0, 0)
            r.min = S.Stepper(r, function() return r.c and r.c.min or 1 end,
                function(v) ns.SetCustom(r.i, "min", v) end, 1, 1, 200, nil, 90)
            r.min:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
            r.kind = S.Button(r, 70, 28)
            r.kind:SetPoint("RIGHT", r.min, "LEFT", -6, 0)
            r.name = S.Text(r, 12)
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.name:SetPoint("RIGHT", r.kind, "LEFT", -8, 0)
            r.name:SetWordWrap(false)
            r.del:SetScript("OnClick", function() ns.RemoveCustom(r.i) end)
            r.kind:SetScript("OnClick", function()
                if r.c and r.c.id then ns.SetCustom(r.i, "kind", r.c.kind == "count" and "buff" or "count") end
            end)
        end, function(r, c, i)
            r.c, r.i = c, i
            if c.spell then
                r.icon:SetIcon(ns.SpellIconOf(c.spell))
                r.name:SetText(ns.SpellNameOf(c.spell) or ("#" .. c.spell))
                r.kind:SetText(L.KIND_SPELL)
                r.kind:SetEnabled(false)
                r.min:Hide()
            else
                r.icon:SetIcon(ns.ItemIcon(c.id))
                r.name:SetText(ns.ItemName(c.id) or ("#" .. c.id))
                r.kind:SetText(c.kind == "count" and L.KIND_COUNT or L.KIND_BUFF)
                r.kind:SetEnabled(true)
                r.min:SetShown(c.kind == "count")
                r.min:Refresh()
            end
        end)
        list:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -8)
        list:SetPoint("RIGHT", own.body, "RIGHT", -10, 0)
        list:SetHeight(listH)
        customList = list
        st:Add(own, own:Fit(40 + 6 + 30 + 8 + listH))
    end

    -- Gulli Buff Advisor's kit: on or off, what of it, and the items switched off one by one.
    makers.kit = function(page, st)
        local kitOn = function() return ns.db.kit == true end
        local kinds = {}
        for _, kind in ipairs(ns.KIT_KINDS) do
            kinds[#kinds + 1] = { L["OPT_KIT_" .. kind:upper()], L["OPT_KIT_" .. kind:upper() .. "_D"],
                function() return ns.KitKindOn(kind) end, function(v) ns.SetKitKind(kind, v) end,
                icon = ns.KIT_KIND_ICON[kind], when = kitOn }
        end
        local main = switch("kit", L.OPT_KIT, L.OPT_KIT_D)
        local set = main[4]
        main[4] = function(v) set(v); if placeTable then placeTable:Refresh() end end
        grid(page, st, {
            { L.SEC_KIT, { main } },
            { L.SEC_KIT_WHAT, kinds },
        })
        local kcard = S.Card(page.inner, L.SEC_KIT_ITEMS, nil, ns.OPT_ICON.kit)
        local kH = KIT_ROWS * 32
        local klist = S.List(kcard.body, 32, function(r)
            r.icon = S.IconBox(r, 24)
            r.icon:SetPoint("LEFT", 0, 0)
            r.del = S.Button(r, 28, 28)
            r.del:SetText("x")
            r.del:SetPoint("RIGHT", 0, 0)
            r.name = S.Text(r, 12)
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.name:SetPoint("RIGHT", r.del, "LEFT", -8, 0)
            r.name:SetWordWrap(false)
            r.del:SetScript("OnClick", function() if r.id then ns.SetKitItem(r.id, true) end end)
            r.del:HookScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L.KIT_BACK, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            r.del:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end, function(r, id)
            r.id = id
            r.icon:SetIcon(ns.ItemIcon(id))
            r.name:SetText(ns.ItemName(id) or ("#" .. id))
        end)
        klist:SetPoint("TOPLEFT")
        klist:SetPoint("RIGHT", kcard.body, "RIGHT", -10, 0)
        klist:SetHeight(kH)
        local kempty = S.Empty(klist)
        kempty:Set(L.KIT_ITEMS_NONE, L.KIT_ITEMS_HINT)
        function klist:Refresh()
            local items = ns.KitItemsOff()
            self:SetData(items)
            kempty:SetShown(#items == 0)
        end
        kitList = klist
        st:Add(kcard, kcard:Fit(kH))
    end

    makers.checks = function(page, st)
        grid(page, st, { { L.SEC_CHECKS, {
            switch("durability", L.OPT_DURABILITY, nil, numberEdit(body, "durMin")),
            switch("bags", L.OPT_BAGS, nil, numberEdit(body, "bagsMin")),
            switch("weaponSkill", L.OPT_SKILL, nil, numberEdit(body, "skillGap")),
            switch("gear", L.OPT_GEAR, L.OPT_GEAR_D),
        } } }, 2)
    end

    makers.where = function(page, st)
        local card, h
        card, h, placeTable = buildTable(page.inner, cw)
        st:Add(card, h)
        local note = S.Card(page.inner)
        local p, ph = S.Paragraph(note.body, L.WHERE_NOTE, cw - 2 * S.INSET)
        p:SetPoint("TOPLEFT")
        st:Add(note, note:Fit(ph))
    end

    makers.look = function(page, st)
        grid(page, st, { { L.SEC_PANEL, {
            { L.OPT_SIZE, nil, icon = ns.OPT_ICON.size, short = short("size"), control = stepper("size", 4, 24, 64) },
            { L.OPT_ALPHA, nil, icon = ns.OPT_ICON.alpha, short = short("alpha"),
              control = stepper("alpha", 10, 20, 100, function(v) return v .. "%" end) },
            switch("labels", L.OPT_LABELS),
            switch("vertical", L.OPT_VERTICAL),
            { L.OPT_SOON, nil, icon = ns.OPT_ICON.soonMin, short = short("soonMin"),
              control = stepper("soonMin", 1, 0, 15, function(v) return v == 0 and L.OFF or L.MIN:format(v) end) },
            -- the column's height: in the hub's Unlock mode, so here only while it stands alone
            rawget(ns, "alone") and { L.OPT_COLUMN_H, L.OPT_COLUMN_H_D, icon = "Interface\\Icons\\INV_Misc_Note_06",
              control = S.HeightStepper(page.inner, ns.COLUMN_HEIGHT) } or nil,
        } } }, 2)
    end

    local labels, icons = {}, {}
    tabKeys = {}
    for _, key in ipairs(ns.TABS) do
        if key ~= "kit" or ns.HasKit() then
            tabKeys[#tabKeys + 1] = key
            labels[#labels + 1] = L["TAB_" .. key:upper()]
            icons[#icons + 1] = TAB_ICON[key]
        end
    end
    local function show(i)
        local key = tabKeys[i]
        if not pages[key] then pages[key] = newPage(key, makers[key]); built[#built + 1] = key end
        for k, pg in pairs(pages) do pg:SetShown(k == key) end
        if frame:IsShown() then ns.Refresh() end
    end
    tabs = S.PageTabs(body, labels, nil, show, nil, icons)
    show(1)

    refreshWindow = function(missing, why)
        if not frame:IsShown() then return end
        for _, st in ipairs(frame.steppers) do st:Refresh() end
        for _, t in pairs(frame.tiles) do t:Refresh() end
        for _, w in ipairs(worksLines) do w:Refresh() end
        if placeTable then placeTable:Refresh() end
        if customList then customList:SetData(ns.db.custom) end
        if kitList then kitList:Refresh() end
        if petList then petList:Refresh() end
        local reason = why and L["STATUS_" .. why:upper()]
        if why == "place" then ft:SetStatus(L.STATUS_PLACE:format(L["SPOT_" .. ns.SpotNow():upper()]), S.MUTED)
        elseif reason then ft:SetStatus(reason, S.MUTED)
        elseif #missing == 0 then ft:SetStatus(L.STATUS_NONE, S.GOOD)
        else
            local names = {}
            for _, m in ipairs(missing) do names[#names + 1] = m.text end
            ft:SetStatus(L.STATUS_SOME:format(table.concat(names, ", ")), S.WARN)
        end
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
end

-- Shows a tab by its key (ns.TABS) or its number; false for one the window does not have.
function ns.ShowTab(key)
    ns.Window()
    local i = type(key) == "number" and key or tabIndex(key)
    if not (i and tabKeys[i]) then return false end
    tabs:Select(i)
    return true
end

-- For the tests and the previews: the pages built so far by key, the tabs' keys, the place table.
function ns.Parts() return { pages = pages, tabs = tabKeys, table = placeTable } end

-- After a reset: every switch and button shows the saved value again.
function ns.RebuildWindow()
    if not frame then return end
    for _, g in ipairs(frame.grids) do
        g:Refresh()
        for _, c in ipairs(g.cells) do
            for _, part in ipairs({ c.opt.control or false, c.opt.extra or false }) do
                local on = part and part.GetScript and part:GetScript("OnShow")
                if on then on(part) end
            end
        end
    end
    if frame:IsShown() then ns.Refresh() end
end

function ns.Toggle()
    S.ToggleWindow(ns.Window())
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end
