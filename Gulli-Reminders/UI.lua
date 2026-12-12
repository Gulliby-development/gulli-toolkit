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

local function buildPanel()
    panel = CreateFrame("Frame", "GulliRemindersPanel", UIParent)
    panel:SetSize(40, 40)
    panel:SetFrameStrata("MEDIUM")
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    -- In the hub's Unlock mode the mover lies over it: drag to place, right click to reset.
    S.Mover(panel, { label = L.TITLE, hint = L.DRAG,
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
    for i, m in ipairs(list) do
        local b = icon(i)
        b.m = m
        b:SetSize(size, size)
        b:ClearAllPoints()
        if d.vertical then b:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(i - 1) * (size + GAP))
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
    if d.vertical then panel:SetSize(size, n * size + math.max(0, n - 1) * GAP)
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
    if #new == 0 or d.alert == "off" or ns.moving then return end
    if d.alert == "instance" and not ns.PlaceOK("instance") then return end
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

local function build()
    frame = S.Window("GulliRemindersFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    -- Showing and placing the panel is the hub's (Frames on screen), so the footer holds only the status.
    local ft = S.Footer(frame)
    frame.tiles = {}
    local body, width = frame.body, frame.inner[1]
    local colW = math.floor((width - S.GAP) / 2)
    local leftScroll, left = column(body, colW, "LEFT")
    local rightScroll, right = column(body, colW, "RIGHT")
    local leftCol, rightCol = leftScroll.child, rightScroll.child
    -- For the tests and the previews: the two scrolling columns.
    ns.Parts = function() return { left = leftScroll, right = rightScroll } end
    local cw = colW - 10
    frame.steppers = {}
    local function stepper(key, step, min, max, fmt)
        local st = S.Stepper(body, function() return ns.db[key] end, function(v) ns.SetPref(key, v) end,
            step, min, max, fmt, 104)
        frame.steppers[#frame.steppers + 1] = st
        return st
    end
    local function place(key, label, desc)
        return pick(key, label, desc, ns.PLACES, function(v) return L["PLACE_" .. v] end)
    end

    -- Left: what to check.
    local className = UnitClass("player")
    local rows = {}
    for _, b in ipairs(ns.ClassBuffs()) do
        local key = b.key
        rows[#rows + 1] = { b.name, not b.known and L.NOT_KNOWN or nil,
            function() return ns.Tracked({ key = key, on = b.on, tank = b.tank }) end,
            function(v) ns.SetTracked(key, v) end, icon = b.icon }
    end
    -- The class's own supplies: what goes on the weapons, the items it makes, pet, ammo, shards.
    local e = ns.Extras()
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
        local row = classSwitch(c.key:lower(), L["OPT_" .. c.key], not c.spell and L.NOT_KNOWN or nil,
            ns.SpellIconOf(c.spell or c.spells[#c.spells]))
        mine[#mine + 1] = row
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
    local other = {}
    other[#other + 1] = switch("durability", L.OPT_DURABILITY, nil, numberEdit(body, "durMin"))
    other[#other + 1] = switch("bags", L.OPT_BAGS, nil, numberEdit(body, "bagsMin"))
    other[#other + 1] = switch("weaponSkill", L.OPT_SKILL, nil, numberEdit(body, "skillGap"))
    other[#other + 1] = switch("gear", L.OPT_GEAR, L.OPT_GEAR_D)
    other[#other + 1] = switch("others", L.OPT_OTHERS, L.OPT_OTHERS_D)
    other[#other + 1] = { L.OPT_SOON, nil, icon = ns.OPT_ICON.soonMin, short = short("soonMin"),
        control = stepper("soonMin", 1, 0, 15, function(v) return v == 0 and L.OFF or L.MIN:format(v) end) }
    other[#other + 1] = place("where", L.OPT_WHERE)

    -- Consumables: food (the tile shows the one a click eats), and where to check them.
    frame.tiles.food = itemPick(body, function() return ns.db.foodItem end, function(v) ns.SetPref("foodItem", v) end,
        function() return ns.FoodPick(true) end, ns.OPT_ICON.food, L.SET_FOOD_TIP)
    local sections = {}
    if #rows > 0 then sections[#sections + 1] = { L.SEC_BUFFS .. ", " .. className, rows } end
    if #mine > 0 then sections[#sections + 1] = { L.SEC_CLASS .. ", " .. className, mine } end
    sections[#sections + 1] = { L.SEC_OTHER, other }
    sections[#sections + 1] = { L.SEC_ITEMS, {
        switch("food", L.OPT_FOOD),
        switch("attractor", L.OPT_ATTRACTOR, L.OPT_ATTRACTOR_D),
        { L.SET_FOOD, nil, icon = ns.OPT_ICON.foodItem, control = frame.tiles.food },
        place("whereItems", L.OPT_WHERE_ITEMS, L.OPT_WHERE_ITEMS_D),
    } }
    local kc, kh, checks = S.CompactCard(leftCol, cw, sections)
    left:Add(kc, kh)
    if #rows == 0 then
        local card = S.Card(leftCol, L.SEC_BUFFS, className)
        local p, ph = S.Paragraph(card.body, L.NO_BUFFS, cw - 2 * S.INSET)
        p:SetPoint("TOPLEFT")
        left:Add(card, card:Fit(ph))
    end

    -- Right: when and how the panel shows, then the player's own reminders.
    local pc, ph, looks = S.CompactCard(rightCol, cw, {
        { L.SEC_PLACES, {
            switch("inWorld", L.OPT_IN_WORLD, L.OPT_IN_WORLD_D),
            switch("inDungeon", L.OPT_IN_DUNGEON, L.OPT_IN_DUNGEON_D),
            switch("inRaid", L.OPT_IN_RAID, L.OPT_IN_RAID_D),
            switch("inPvp", L.OPT_IN_PVP, L.OPT_IN_PVP_D),
        }, L.SEC_PLACES_HINT },
        { L.SEC_WHEN, {
            switch("inRest", L.OPT_REST, L.OPT_REST_D),
            pick("alert", L.OPT_ALERT, nil, ns.ALERTS, function(v) return L["ALERT_" .. v] end),
        } },
        { L.SEC_PANEL, {
            { L.OPT_SIZE, nil, icon = ns.OPT_ICON.size, short = short("size"), control = stepper("size", 4, 24, 64) },
            { L.OPT_ALPHA, nil, icon = ns.OPT_ICON.alpha, short = short("alpha"),
              control = stepper("alpha", 10, 20, 100, function(v) return v .. "%" end) },
            switch("labels", L.OPT_LABELS),
            switch("vertical", L.OPT_VERTICAL),
        } },
    })
    right:Add(pc, ph)

    if e.petSkills then right:Add(petCard(rightCol)) end

    local kitGrid
    -- Gulli Buff Advisor's kit, one block of its own: on or off, what of it, and where; only while
    -- that addon is there.
    if ns.HasKit() then
        local kitOn = function() return ns.db.kit == true end
        local kinds, places = {}, {}
        for _, kind in ipairs(ns.KIT_KINDS) do
            kinds[#kinds + 1] = { L["OPT_KIT_" .. kind:upper()], L["OPT_KIT_" .. kind:upper() .. "_D"],
                function() return ns.KitKindOn(kind) end, function(v) ns.SetKitKind(kind, v) end,
                icon = ns.KIT_KIND_ICON[kind], when = kitOn }
        end
        for _, kind in ipairs({ "raid", "dungeon", "pvp", "world" }) do
            local key = ns.PLACE_PREF[kind]
            local up = key:sub(3):upper()
            places[#places + 1] = { L["OPT_IN_" .. up], L["OPT_KIT_IN_" .. up .. "_D"],
                function() return ns.KitPlaceOn(kind) end, function(v) ns.SetKitPlace(kind, v) end,
                icon = ns.OPT_ICON[key], when = kitOn }
        end
        local kc2, kh2
        kc2, kh2, kitGrid = S.CompactCard(rightCol, cw, {
            { L.SEC_KIT, { switch("kit", L.OPT_KIT, L.OPT_KIT_D) } },
            { L.SEC_KIT_WHAT, kinds },
            { L.SEC_KIT_WHERE, places, L.SEC_KIT_HINT },
        })
        right:Add(kc2, kh2)
    end
    -- The Buff Advisor items switched off one by one: each comes back with its cross.
    if ns.HasKit() then
        local kcard = S.Card(rightCol, L.SEC_KIT_ITEMS, nil, ns.OPT_ICON.kit)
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
        right:Add(kcard, kcard:Fit(kH))
    end

    local own = S.Card(rightCol, L.SEC_CUSTOM, nil, "Interface\\Icons\\INV_Misc_Note_02")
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
    frame.custom = list
    right:Add(own, own:Fit(40 + 6 + 30 + 8 + listH))

    leftCol:SetHeight(left:Height())
    leftScroll:Update(left:Height())
    rightCol:SetHeight(right:Height())
    rightScroll:Update(right:Height())

    refreshWindow = function(missing, why)
        if not frame:IsShown() then return end
        for _, st in ipairs(frame.steppers) do st:Refresh() end
        for _, t in pairs(frame.tiles) do t:Refresh() end
        frame.custom:SetData(ns.db.custom)
        if kitList then kitList:Refresh() end
        if petList then petList:Refresh() end
        local reason = why and L["STATUS_" .. why:upper()]
        if reason then ft:SetStatus(reason, S.MUTED)
        elseif #missing == 0 then ft:SetStatus(L.STATUS_NONE, S.GOOD)
        else
            local names = {}
            for _, m in ipairs(missing) do names[#names + 1] = m.text end
            ft:SetStatus(L.STATUS_SOME:format(table.concat(names, ", ")), S.WARN)
        end
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
    frame.grids = { checks, looks, kitGrid }
end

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
