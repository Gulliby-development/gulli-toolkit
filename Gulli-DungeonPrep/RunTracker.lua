-- The run tracker (owner's request of 2026-12-02): a small panel that shows by itself inside
-- a dungeon with the coins and experience of this run, the bosses as circles (five in a row)
-- and the rares under them. A click on a circle targets that boss: only a secure click may
-- target, so each circle has a secure button of UIParent over it, placed and aimed only out
-- of combat; the panel itself is plain, so it shows, hides and redraws in a fight too.
-- Run.lua holds the rules; this file only draws ns.RunTrackerView().

local _, ns = ...
local L = ns.L
local S = ns.Skin

local W, PAD, HEAD_H = 248, 12, 28
local SIZE, GAP = 40, 6
local TILE_H, LABEL_H, GUESS_H, FOOT_H = 40, 20, 18, 20
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local RARE_RING = { 0.72, 0.76, 0.82, 1 }
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local ARROW_W = 18
-- The line under the name of a dungeon of wings: how the wing is known, as a mark and words.
local HOW = { guess = { "RUN_GUESS", "RUN_GUESS_TIP", "WARN", "ring" },
              manual = { "RUN_MANUAL", "RUN_MANUAL_TIP", "TEXT", "dot" },
              kill = { "RUN_HOW_KILL" }, seen = { "RUN_HOW_SEEN" }, room = { "RUN_HOW_ROOM" },
              gate = { "RUN_HOW_GATE" }, floor = { "RUN_HOW_FLOOR" } }

local frame, dirty, needAim, last
local secure = {}

local function combat() return InCombatLockdown and InCombatLockdown() or false end

local function place()
    frame:ClearAllPoints()
    local p = ns.db and ns.db.runPoint
    if p then frame:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else frame:SetPoint("LEFT", UIParent, "LEFT", 40, 60) end
end

local function span(secs)
    local m = math.floor(secs / 60)
    if m >= 60 then return L.RUN_HM:format(math.floor(m / 60), m % 60) end
    return L.RUN_MIN:format(m)
end

local function number(n)
    n = math.floor(n or 0)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

local COLORS = { gold = "GOLD", text = "TEXT", muted = "MUTED", good = "GOOD", warn = "WARN" }
local function showTip(owner, c)
    if not (GameTooltip and c and last) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    if c.sample then
        GameTooltip:AddLine(L.RUN_TITLE, 1, 1, 1)
        GameTooltip:Show()
        return
    end
    for _, line in ipairs(ns.RunTip(c, last.total)) do
        if line.item then
            local name, _, quality = (C_Item and C_Item.GetItemInfo or GetItemInfo)(line.item)
            local left = S.QualityHex(quality or 1) .. (name or "...") .. "|r"
            local right = (line.pct or 0) > 0 and (("%d%%"):format(math.floor(line.pct + 0.5))) or ""
            GameTooltip:AddDoubleLine(left, right, 1, 1, 1, S.MUTED[1], S.MUTED[2], S.MUTED[3])
        else
            local col = S[COLORS[line[2]] or "TEXT"]
            GameTooltip:AddLine(line[1], col[1], col[2], col[3], true)
        end
    end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

-- The page of a boss in the journal (a right-click on its circle).
local function openBoss(c)
    if not (c and last and last.key) or c.sample or not ns.Window then return end
    ns.selected, ns.home, ns.openQuest = last.key, false, nil
    ns.boss, ns.modelBoss = c.npc, c.npc
    local f = ns.Window()
    if not f:IsShown() then ns.aimed = true; ns.Toggle() end
    ns.ShowTab(1)
end

local function makeCircle(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(SIZE, SIZE)
    b:EnableMouse(true)
    b.ring = S.Circle(b, SIZE, S.EDGE, "BACKGROUND", 1)
    b.ring:SetPoint("CENTER")
    b.fill = S.Circle(b, SIZE - 4, S.INPUT, "BACKGROUND", 2)
    b.fill:SetPoint("CENTER")
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetSize(SIZE - 6, SIZE - 6)
    b.tex:SetPoint("CENTER")
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(b, b.tex)
    b.check = b:CreateTexture(nil, "OVERLAY")
    b.check:SetTexture(CHECK)
    b.check:SetSize(20, 20)
    b.check:SetPoint("CENTER")
    -- the badge: how many items of My BiS List the boss can drop
    b.badge = S.Circle(b, 17, S.GOLD, "OVERLAY", 2)
    b.badge:SetPoint("BOTTOMRIGHT", 3, -3)
    b.badgeEdge = S.Circle(b, 19, { 0, 0, 0, 1 }, "OVERLAY", 1)
    b.badgeEdge:SetPoint("CENTER", b.badge, "CENTER")
    b.count = S.Text(b, 12, { 0.08, 0.06, 0.03, 1 }, nil, "bold")
    b.count:SetDrawLayer("OVERLAY", 3)
    b.count:SetShadowColor(0, 0, 0, 0)
    b.count:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
    b:SetScript("OnEnter", function(self) showTip(self, self.c) end)
    b:SetScript("OnLeave", hideTip)
    b:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then openBoss(self.c) end end)
    return b
end

local function paintCircle(b, c, key)
    b.c = c
    local pic = (not c.sample) and ns.BossIcon and ns.BossIcon(key, { display = c.display, name = c.name })
    local done = false
    if pic then b.tex:SetTexture(pic); done = true end
    if not done and (c.display or 0) > 0 and SetPortraitTextureFromCreatureDisplayID then
        done = pcall(SetPortraitTextureFromCreatureDisplayID, b.tex, c.display)
    end
    if not done then b.tex:SetTexture(key and ns.Icon(key) or "Interface\\Icons\\INV_Misc_QuestionMark") end
    local ring = (c.dead and S.GOOD) or (c.next and S.GOLD) or (c.rare and RARE_RING) or S.EDGE
    b.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
    if b.tex.SetDesaturated then b.tex:SetDesaturated(c.dead and true or false) end
    local v = c.dead and 0.4 or 1
    b.tex:SetVertexColor(v, v, v, 1)
    b.check:SetShown(c.dead and true or false)
    local n = (not c.dead) and #c.bis or 0
    b.badge:SetShown(n > 0)
    b.badgeEdge:SetShown(n > 0)
    b.count:SetText(n > 0 and tostring(n) or "")
end

local function makeTile(parent, label, icon)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(TILE_H)
    t:EnableMouse(true)
    S.Box(t, S.SURFACE, S.CARD_EDGE, S.R_LG)
    t.label = S.Text(t, 12, S.MUTED)
    t.label:SetPoint("TOPLEFT", 8, -5)
    t.label:SetText(label)
    t.label:SetWordWrap(false)
    t.value = S.Text(t, 13, S.TEXT, nil, "bold")
    t.value:SetPoint("BOTTOMLEFT", 8, 6)
    t.value:SetWordWrap(false)
    t.side = S.Text(t, 12, S.FAINT)
    t.side:SetPoint("BOTTOMRIGHT", -8, 6)
    t.icon = icon
    return t
end

local function label(parent)
    local t = S.Text(parent, 12, S.GOLD_DIM, nil, "bold")
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    return t
end

-- An arrow beside the name: the wing before or the next one (ns.StepWing). The circles' secure
-- buttons cannot follow in a fight, so a click there waits for its end.
local function makeArrow(parent, dir)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ARROW_W, 22)
    b.over = S.Circle(b, ARROW_W, S.RAISED, "BACKGROUND", 1)
    b.over:SetPoint("CENTER")
    b.over:Hide()
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexture(ARROW)
    b.tex:SetSize(12, 12)
    b.tex:SetPoint("CENTER")
    if dir < 0 then b.tex:SetTexCoord(1, 0, 0, 1) end
    if b.tex.SetDesaturated then b.tex:SetDesaturated(true) end
    function b:Paint(strong, over)
        local c = (over or strong) and S.Accent() or S.FAINT
        self.tex:SetVertexColor(c[1], c[2], c[3], 1)
        self.over:SetShown(over and true or false)
    end
    b:SetScript("OnEnter", function(self)
        self:Paint(self.strong, true)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(dir < 0 and L.RUN_WING_PREV or L.RUN_WING_NEXT, 1, 1, 1)
        GameTooltip:AddLine(L.RUN_WING_TIP, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:Paint(self.strong, false); hideTip() end)
    b:SetScript("OnClick", function()
        S.AfterCombat("GulliDungeonPrepWing", function() ns.StepWing(dir) end)
    end)
    b:Hide()
    return b
end

local function build()
    frame = CreateFrame("Frame", "GulliDungeonPrepRun", UIParent)
    frame:SetSize(W, 120)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    S.HudPanel(frame)
    frame.icon = S.IconBox(frame, 18)
    frame.icon:SetPoint("TOPLEFT", 8, -5)
    frame.close = S.Close(frame, function()
        ns.runClosed = true
        ns.RefreshRun(true)
    end)
    frame.close:SetSize(24, 24)
    frame.close:SetPoint("TOPRIGHT", -2, -2)
    frame.title = S.Text(frame, 12, S.GOLD, nil, "bold")
    frame.title:SetPoint("LEFT", frame.icon, "RIGHT", 8, 0)
    frame.title:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)
    frame.prev, frame.next = makeArrow(frame, -1), makeArrow(frame, 1)
    local line = S.Divider(frame)
    line:SetPoint("TOPLEFT", 1, -HEAD_H)
    line:SetPoint("TOPRIGHT", -1, -HEAD_H)
    line:SetHeight(1)
    -- "the wing is a guess": a hollow ring and a word, never the colour alone
    frame.guess = CreateFrame("Frame", nil, frame)
    frame.guess:SetSize(W - 2 * PAD, GUESS_H)
    frame.guess:EnableMouse(true)
    frame.guess.dot = S.Circle(frame.guess, 8, S.TEXT, "ARTWORK", 1)
    frame.guess.dot:SetPoint("LEFT", 1, 0)
    frame.guess.ring = S.Circle(frame.guess, 10, S.WARN, "ARTWORK", 1)
    frame.guess.ring:SetPoint("LEFT", 0, 0)
    frame.guess.hole = S.Circle(frame.guess, 6, { 0.1, 0.08, 0.06, 1 }, "ARTWORK", 2)
    frame.guess.hole:SetPoint("CENTER", frame.guess.ring, "CENTER")
    frame.guess.text = S.Text(frame.guess, 12, S.WARN)
    frame.guess.text:SetPoint("LEFT", 16, 0)
    frame.guess.text:SetPoint("RIGHT", 0, 0)
    frame.guess.text:SetJustifyH("LEFT")
    frame.guess.text:SetWordWrap(false)
    frame.guess.text:SetText(L.RUN_GUESS)
    frame.guess:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        local h = HOW[self.how or "guess"] or HOW.guess
        local c = S[h[3] or "MUTED"]
        GameTooltip:AddLine(L[h[1]], c[1], c[2], c[3])
        if h[2] then GameTooltip:AddLine(L[h[2]], 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame.guess:SetScript("OnLeave", hideTip)
    frame.gold = makeTile(frame, L.RUN_GOLD)
    frame.gold:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_GOLD, 1, 1, 1)
        GameTooltip:AddLine(L.RUN_GOLD_TIP, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    frame.gold:SetScript("OnLeave", hideTip)
    frame.xp = makeTile(frame, L.RUN_XP)
    -- what the run's loot is worth, only with Farm Tracker
    frame.loot = makeTile(frame, L.RUN_LOOT)
    frame.loot:SetScript("OnEnter", function(self)
        local v = last and last.loot
        if not (GameTooltip and v) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_LOOT_NAME, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.RUN_GOLD, S.MoneyText(v.coins), S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
        GameTooltip:AddDoubleLine(L.RUN_LOOT_ITEMS, S.MoneyText(v.items), S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
        GameTooltip:AddLine(L.RUN_LOOT_TIP, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    frame.loot:SetScript("OnLeave", hideTip)
    frame.bossLabel = label(frame)
    frame.rareLabel = label(frame)
    frame.rareLabel:SetText(S.Upper and S.Upper(L.RUN_RARES) or L.RUN_RARES)
    frame.circles = {}
    frame.foot = S.Text(frame, 12, S.FAINT)
    frame.foot:SetJustifyH("LEFT")
    frame.foot:SetWordWrap(false)
    -- today's Reals of the dungeon, in the bottom right corner
    frame.reals = CreateFrame("Frame", nil, frame)
    frame.reals:SetSize(64, FOOT_H)
    frame.reals:EnableMouse(true)
    frame.reals.text = S.Text(frame.reals, 12, S.TEXT, nil, "bold")
    frame.reals.text:SetPoint("RIGHT", 0, 0)
    frame.reals.text:SetJustifyH("RIGHT")
    frame.reals.text:SetWordWrap(false)
    frame.reals:SetScript("OnEnter", function(self)
        local r = last and last.reals
        if not (GameTooltip and r) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.REAL_NAME, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        GameTooltip:AddLine(L.RUN_REALS_TIP:format(r.got, r.total), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.reals:SetScript("OnLeave", hideTip)
    S.Mover(frame, { label = L.RUN_TITLE,
        save = function(p, rp, x, y)
            if ns.db then ns.db.runPoint = { p, rp, x, y } end
            needAim = true
        end,
        reset = function() if ns.db then ns.db.runPoint = nil end; place(); needAim = true end })
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function() needAim = true; ns.AimRun() end)
    local wait, tick = 0, 0
    frame:SetScript("OnUpdate", function(_, dt)
        wait, tick = wait + (dt or 0), tick + (dt or 0)
        if tick >= 20 then dirty, tick = true, 0 end
        if dirty and wait >= 0.3 then wait = 0; ns.DrawRun() end
        if needAim then ns.AimRun() end
    end)
    frame:SetScript("OnHide", function() needAim = true; ns.AimRun() end)
    frame:Hide()
end

-- The secure button over a circle: the left click runs its target macro, the right click
-- opens the boss's page. Made and changed only out of combat.
local function secureButton(i)
    if secure[i] then return secure[i] end
    local b = CreateFrame("Button", "GulliDungeonPrepRunTarget" .. i, UIParent, "SecureActionButtonTemplate")
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(50)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type1", "macro")
    b:SetScript("PostClick", function(self, button, down)
        if down then return end
        if button == "RightButton" then openBoss(self.c) end
    end)
    b:SetScript("OnEnter", function(self) showTip(self, self.c) end)
    b:SetScript("OnLeave", hideTip)
    b:Hide()
    secure[i] = b
    return b
end

-- Puts a secure button over every circle shown and gives it that boss's macro. In a fight it
-- waits (needAim) for the fight's end; a circle then keeps the boss it had.
function ns.AimRun()
    if combat() then needAim = true return false end
    local shown = frame and frame:IsShown() and last and not last.sample and not ns.movingRun
    local n = 0
    if shown then
        for _, c in ipairs(frame.circles) do
            if c:IsShown() and c.c then
                local x, y = c:GetCenter()
                if not x then needAim = true return false end
                n = n + 1
                local b = secureButton(n)
                local own, ui = c:GetEffectiveScale(), UIParent:GetEffectiveScale()
                if type(own) == "number" and type(ui) == "number" and ui > 0 then b:SetScale(own / ui) end
                b:ClearAllPoints()
                if type(x) == "number" then b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y) end
                b:SetSize(SIZE, SIZE)
                b:SetAttribute("macrotext", ns.RunMacro(c.c.names))
                b.c = c.c
                b:Show()
            end
        end
    end
    for i = n + 1, #secure do secure[i].c = nil; secure[i]:Hide() end
    needAim = nil
    return true
end

-- Lays the circles of one list out from y down, five in a row; returns the y under them.
local function grid(list, key, used, y)
    for i, c in ipairs(list) do
        used = used + 1
        local b = frame.circles[used]
        if not b then b = makeCircle(frame); frame.circles[used] = b end
        local col, row = (i - 1) % ns.RUN_ROW, math.floor((i - 1) / ns.RUN_ROW)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", PAD + col * (SIZE + GAP), -(y + row * (SIZE + GAP)))
        paintCircle(b, c, key)
        b:Show()
    end
    local rows = math.ceil(#list / ns.RUN_ROW)
    return used, y + rows * (SIZE + GAP)
end

function ns.DrawRun()
    dirty = nil
    if not frame then return end
    local v = ns.RunTrackerView(ns.movingRun)
    last = v
    if not v then
        frame:SetMoving(false)
        frame:Hide()
        ns.AimRun()
        return
    end
    if v.key and not v.sample then ns.RaresToFinder(v.key) end
    frame.icon:SetIcon(v.key and ns.Icon(v.key) or ns.OPT_ICON.runTracker)
    frame.title:SetText(v.name)
    -- a dungeon of wings: an arrow on each side of its name; a name too long for the room
    -- between them takes the icon's place too
    local wings = v.wings and not v.sample
    frame.prev:SetShown(wings and true or false)
    frame.next:SetShown(wings and true or false)
    frame.title:ClearAllPoints()
    frame.icon:Show()
    if wings then
        local room = W - 8 - 18 - 2 - ARROW_W - 4 - 4 - ARROW_W - 26
        local tw = tonumber((frame.title:GetStringWidth())) or 0
        local tight = tw > room
        frame.icon:SetShown(not tight)
        frame.prev:ClearAllPoints()
        if tight then frame.prev:SetPoint("TOPLEFT", 4, -3)
        else frame.prev:SetPoint("LEFT", frame.icon, "RIGHT", 2, 0) end
        frame.next:ClearAllPoints()
        frame.next:SetPoint("RIGHT", frame.close, "LEFT", 0, 0)
        frame.title:SetPoint("LEFT", frame.prev, "RIGHT", 4, 0)
        frame.title:SetPoint("RIGHT", frame.next, "LEFT", -4, 0)
        frame.title:SetJustifyH("CENTER")
        local strong = v.how == "guess" or v.how == "manual"
        for _, b in ipairs({ frame.prev, frame.next }) do b.strong = strong; b:Paint(strong, false) end
    else
        frame.title:SetPoint("LEFT", frame.icon, "RIGHT", 8, 0)
        frame.title:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
        frame.title:SetJustifyH("LEFT")
    end
    local y = HEAD_H + 8
    -- how the wing is known: a guess (a hollow ring), the player's pick (a dot), else the sign
    local how = (wings and HOW[v.how] and v.how) or (v.guess and "guess") or nil
    frame.guess:SetShown(how ~= nil)
    if how then
        local h = HOW[how]
        local c = S[h[3] or "MUTED"]
        frame.guess.how = how
        frame.guess.text:SetText(L[h[1]])
        frame.guess.text:SetTextColor(c[1], c[2], c[3], 1)
        frame.guess.ring:SetShown(h[4] == "ring")
        frame.guess.hole:SetShown(h[4] == "ring")
        frame.guess.dot:SetShown(h[4] == "dot")
        frame.guess.text:ClearAllPoints()
        frame.guess.text:SetPoint("LEFT", h[4] and 16 or 0, 0)
        frame.guess.text:SetPoint("RIGHT", 0, 0)
        frame.guess:ClearAllPoints()
        frame.guess:SetPoint("TOPLEFT", PAD, -y)
        y = y + GUESS_H + 4
    end
    local tw = v.showXP and (W - 2 * PAD - GAP) / 2 or (W - 2 * PAD)
    frame.gold:ClearAllPoints()
    frame.gold:SetPoint("TOPLEFT", PAD, -y)
    frame.gold:SetWidth(tw)
    frame.gold.value:SetText(S.MoneyText(v.money))
    frame.xp:SetShown(v.showXP and true or false)
    if v.showXP then
        frame.xp:ClearAllPoints()
        frame.xp:SetPoint("TOPLEFT", PAD + tw + GAP, -y)
        frame.xp:SetWidth(tw)
        frame.xp.value:SetText(number(v.xp))
        frame.xp.value:SetTextColor(S.XP[1], S.XP[2], S.XP[3], 1)
        frame.xp.side:SetText(("%d%%"):format(math.floor(v.xpPct + 0.5)))
    end
    -- the loot's worth: beside the coins at the top level, else a row of its own
    frame.loot:SetShown(v.loot and true or false)
    if v.loot then
        frame.loot:ClearAllPoints()
        if v.showXP then
            y = y + TILE_H + GAP
            frame.loot:SetPoint("TOPLEFT", PAD, -y)
            frame.loot:SetWidth(W - 2 * PAD)
        else
            tw = (W - 2 * PAD - GAP) / 2
            frame.gold:SetWidth(tw)
            frame.loot:SetPoint("TOPLEFT", PAD + tw + GAP, -y)
            frame.loot:SetWidth(tw)
        end
        frame.loot.value:SetText(S.MoneyText(v.loot.total))
    end
    y = y + TILE_H + 8
    local used = 0
    frame.bossLabel:ClearAllPoints()
    frame.bossLabel:SetPoint("TOPLEFT", PAD, -y)
    local text = L.RUN_BOSSES:format(v.dead, v.total)
    frame.bossLabel:SetText(S.Upper and S.Upper(text) or text)
    y = y + LABEL_H
    used, y = grid(v.bosses, v.key, used, y)
    frame.rareLabel:SetShown(#v.rares > 0)
    if #v.rares > 0 then
        y = y + 2
        frame.rareLabel:ClearAllPoints()
        frame.rareLabel:SetPoint("TOPLEFT", PAD, -y)
        y = y + LABEL_H
        used, y = grid(v.rares, v.key, used, y)
    end
    for i = used + 1, #frame.circles do frame.circles[i].c = nil; frame.circles[i]:Hide() end
    frame.foot:ClearAllPoints()
    frame.foot:SetPoint("TOPLEFT", PAD, -y)
    frame.foot:SetText(v.sample and "" or L.RUN_TIME:format(span(v.secs)))
    frame.reals:SetShown(v.reals and true or false)
    if v.reals then
        frame.reals:ClearAllPoints()
        frame.reals:SetPoint("TOPRIGHT", -PAD, -y + 3)
        frame.reals.text:SetText(S.IconTag(ns.REAL_ICON, 14) .. " " .. L.RUN_REALS:format(v.reals.got, v.reals.total))
    end
    frame:SetHeight(y + FOOT_H)
    needAim = true
end

-- Shows, hides or redraws the tracker. An event only marks it (the panel draws once, a moment
-- later); with `now` it draws at once.
function ns.RefreshRun(now)
    if not ns.db then return end
    local on = ns.movingRun or ns.RunTrackerOn()
    if not on then
        if frame and frame:IsShown() then
            frame:SetMoving(false)
            frame:Hide()
            ns.AimRun()
        end
        return
    end
    local first = not frame or not frame:IsShown()
    if not frame then build() end
    if first then place() end
    frame:SetMoving(ns.movingRun and not combat() or false)
    dirty = true
    frame:Show()
    if now or first then
        ns.DrawRun()
        if frame:IsShown() then ns.AimRun() end
    end
end

-- The hub's Unlock mode: the panel shows (a sample outside a dungeon) with its mover.
function ns.MoveRun(on)
    ns.movingRun = on and true or nil
    ns.RefreshRun(true)
end

-- The panel, for the hub's Unlock mode (built when it is asked for), and its parts for the tests.
function ns.RunFrame()
    if not frame and ns.db then build(); place() end
    return frame
end
function ns.RunSecure() return secure end
