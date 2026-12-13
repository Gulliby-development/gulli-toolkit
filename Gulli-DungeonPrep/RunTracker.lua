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
-- A raid's layout: the id line, a strip of the bosses, the raid's parts as rows of smaller
-- circles, the note card and a footer line.
local ID_H, STRIP_H, PART_H, PART_GAP, RAID_SIZE, RAID_GAP = 18, 14, 36, 3, 30, 4
local NOTE_PAD, NOTE_HEAD = 8, 20
local ROLE_ICON = { tank = "Interface\\Icons\\Ability_Defend", heal = "Interface\\Icons\\Spell_Holy_FlashHeal",
                    dps = "Interface\\Icons\\Ability_MeleeDamage" }
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local ARROW_W = 18
-- The line under the name of a dungeon of wings: how the wing is known, as a mark and words.
local HOW = { guess = { "RUN_GUESS", "RUN_GUESS_TIP", "WARN", "ring" },
              manual = { "RUN_MANUAL", "RUN_MANUAL_TIP", "TEXT", "dot" },
              kill = { "RUN_HOW_KILL" }, seen = { "RUN_HOW_SEEN" }, room = { "RUN_HOW_ROOM" },
              gate = { "RUN_HOW_GATE" }, floor = { "RUN_HOW_FLOOR" } }

-- The panel is at most ns.RunHeight() high (owner's request of 2026-12-13). What does not fit
-- scrolls inside it, in two parts: everything with the circles (TOP0 down, on `sheet` behind
-- `clip`) and the text of a raid's note. The secure buttons stand over the circles, so the upper
-- part scrolls and changes its height only out of combat; the note's text scrolls any time.
local TOP0 = HEAD_H + 1
local TOP_STEP, NOTE_STEP, GRIP_H = PART_H + PART_GAP, 30, 7
local frame, dirty, needAim, last
local sheet, clip, sizing
local view = { top = 0, topMax = 0, note = 0, noteMax = 0 }   -- the two scroll places
local raidUI   -- the parts only a raid shows, built with the first raid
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

local COLORS = { gold = "GOLD", text = "TEXT", muted = "MUTED", good = "GOOD", warn = "WARN", head = "GOLD_DIM" }
local function showTip(owner, c)
    if not (GameTooltip and c and last) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    if c.sample then
        GameTooltip:AddLine(L.RUN_TITLE, 1, 1, 1)
        GameTooltip:Show()
        return
    end
    for _, line in ipairs(ns.RunTip(c, last.total, last.raid)) do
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

-- A circle at another size (a raid's parts hold smaller ones).
local function sizeCircle(b, size)
    if b.size == size then return end
    b.size = size
    b:SetSize(size, size)
    b.ring:SetSize(size, size)
    b.fill:SetSize(size - 4, size - 4)
    b.tex:SetSize(size - 6, size - 6)
    local k = size / SIZE
    b.check:SetSize(20 * k, 20 * k)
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
    clip = CreateFrame("Frame", nil, frame)
    clip:SetPoint("TOPLEFT", 0, -TOP0)
    clip:SetSize(W, 60)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    sheet = CreateFrame("Frame", nil, clip)
    sheet:SetSize(W, 60)
    sheet:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, TOP0)
    if clip.EnableMouseWheel then clip:EnableMouseWheel(true) end
    clip:SetScript("OnMouseWheel", function(_, delta) ns.RunScroll("top", delta > 0 and -1 or 1) end)
    frame.clip, frame.sheet = clip, sheet
    frame.bar = frame:CreateTexture(nil, "OVERLAY")
    frame.bar:SetColorTexture(S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3], 0.8)
    frame.bar:SetWidth(2)
    frame.bar:Hide()
    -- the bottom edge: a drag there sets how high the panel may be
    local grip = CreateFrame("Button", nil, frame)
    frame.grip = grip
    grip:SetHeight(GRIP_H)
    grip:SetPoint("BOTTOMLEFT", 10, 0)
    grip:SetPoint("BOTTOMRIGHT", -10, 0)
    grip.mark = grip:CreateTexture(nil, "OVERLAY")
    grip.mark:SetSize(30, 2)
    grip.mark:SetPoint("CENTER", 0, 0)
    grip.mark:SetColorTexture(S.FAINT[1], S.FAINT[2], S.FAINT[3], 0.7)
    local function cursorY()
        if not GetCursorPosition then return nil end
        local _, y = GetCursorPosition()
        local k = frame:GetEffectiveScale()
        if type(y) ~= "number" or type(k) ~= "number" or k <= 0 then return nil end
        return y / k
    end
    grip:SetScript("OnEnter", function(self)
        self.mark:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_SIZE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self)
        if not sizing then self.mark:SetColorTexture(S.FAINT[1], S.FAINT[2], S.FAINT[3], 0.7) end
        hideTip()
    end)
    grip:SetScript("OnMouseDown", function()
        local y = cursorY()
        if not y or ns.movingRun then return end
        -- from the height it has now, so the edge follows the cursor at once
        local h = math.min(ns.RunHeight(), tonumber((frame:GetHeight())) or ns.RunHeight())
        sizing = { y = y, h = h, cursor = cursorY }
    end)
    grip:SetScript("OnMouseUp", function(self)
        if not sizing then return end
        sizing = nil
        self.mark:SetColorTexture(S.FAINT[1], S.FAINT[2], S.FAINT[3], 0.7)
        if ns.Refresh then ns.Refresh() end
    end)
    -- "the wing is a guess": a hollow ring and a word, never the colour alone
    frame.guess = CreateFrame("Frame", nil, sheet)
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
    frame.gold = makeTile(sheet, L.RUN_GOLD)
    frame.gold:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_GOLD, 1, 1, 1)
        GameTooltip:AddLine(L.RUN_GOLD_TIP, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    frame.gold:SetScript("OnLeave", hideTip)
    frame.xp = makeTile(sheet, L.RUN_XP)
    -- what the run's loot is worth, only with Farm Tracker
    frame.loot = makeTile(sheet, L.RUN_LOOT)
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
    frame.bossLabel = label(sheet)
    frame.rareLabel = label(sheet)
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
    -- a raid's own parts, built when a raid first shows (buildRaid)
    S.Mover(frame, { label = L.RUN_TITLE,
        save = function(p, rp, x, y)
            if ns.db then ns.db.runPoint = { p, rp, x, y } end
            needAim = true
        end,
        reset = function() if ns.db then ns.db.runPoint = nil end; place(); needAim = true end })
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function() needAim = true; dirty = true; ns.AimRun() end)
    local wait, tick = 0, 0
    frame:SetScript("OnUpdate", function(_, dt)
        wait, tick = wait + (dt or 0), tick + (dt or 0)
        local sz = sizing
        if sz then
            local y = sz.cursor()
            if y and ns.db then
                local h = ns.RunHeightClamp(sz.h + (sz.y - y))
                if h ~= ns.db.runHeight then ns.db.runHeight = h; ns.DrawRun() end
            end
        end
        if tick >= 20 then dirty, tick = true, 0 end
        if dirty and wait >= 0.3 then wait = 0; ns.DrawRun() end
        if needAim then ns.AimRun() end
    end)
    frame:SetScript("OnHide", function() needAim = true; ns.AimRun() end)
    frame:Hide()
end

local grid

-- The parts only a raid shows: the line of its id, the strip of its bosses, the note card.
local function buildRaid()
    local r = { segs = {}, parts = {}, lines = {} }
    raidUI = r
    r.id = S.Text(sheet, 12, S.MUTED)
    r.id:SetJustifyH("LEFT")
    r.id:SetWordWrap(false)
    r.count = S.Text(sheet, 12, S.TEXT, nil, "bold")
    r.count:SetJustifyH("RIGHT")
    r.count:SetWordWrap(false)
    r.right = S.Text(frame, 12, S.TEXT)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    local n = CreateFrame("Frame", nil, frame)
    r.note = n
    S.Box(n, S.SURFACE, S.CARD_EDGE, S.R_LG)
    n.label = S.Text(n, 12, S.GOLD_DIM, nil, "bold")
    n.label:SetPoint("TOPLEFT", NOTE_PAD, -6)
    n.label:SetWordWrap(false)
    -- the fold arrow and the role's chip, at the right of the card's head
    n.fold = CreateFrame("Button", nil, n)
    n.fold:SetSize(20, 20)
    n.fold:SetPoint("TOPRIGHT", -3, -2)
    n.fold.tex = n.fold:CreateTexture(nil, "ARTWORK")
    n.fold.tex:SetTexture(ARROW)
    n.fold.tex:SetSize(12, 12)
    n.fold.tex:SetPoint("CENTER")
    if n.fold.tex.SetDesaturated then n.fold.tex:SetDesaturated(true) end
    n.fold:SetScript("OnClick", function()
        ns.Set("runNote", ns.Get("runNote") == false)
        ns.RefreshRun(true)
    end)
    n.fold:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_NOTE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    n.fold:SetScript("OnLeave", hideTip)
    n.role = CreateFrame("Button", nil, n)
    n.role:SetHeight(18)
    n.role:SetPoint("RIGHT", n.fold, "LEFT", -2, 0)
    S.Box(n.role, S.RAISED, S.CARD_EDGE, S.R_MD)
    n.role.text = S.Text(n.role, 12, S.Accent())
    n.role.text:SetPoint("CENTER")
    n.role.text:SetWordWrap(false)
    n.role:SetScript("OnClick", function()
        ns.StepNoteRole()
        ns.RefreshRun(true)
    end)
    n.role:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L.RUN_ROLE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    n.role:SetScript("OnLeave", hideTip)
    n.clip = CreateFrame("Frame", nil, n)
    n.clip:SetPoint("TOPLEFT", 1, -(6 + NOTE_HEAD))
    n.clip:SetPoint("BOTTOMRIGHT", -1, 2)
    if n.clip.SetClipsChildren then n.clip:SetClipsChildren(true) end
    n.sheet = CreateFrame("Frame", nil, n.clip)
    n.sheet:SetSize(W - 2 * PAD, 60)
    n.sheet:SetPoint("TOPLEFT", n, "TOPLEFT", 0, 0)
    if n.EnableMouseWheel then n:EnableMouseWheel(true) end
    n:SetScript("OnMouseWheel", function(_, delta) ns.RunScroll("note", delta > 0 and -1 or 1) end)
    n.bar = n:CreateTexture(nil, "OVERLAY")
    n.bar:SetColorTexture(S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3], 0.8)
    n.bar:SetWidth(2)
    n.bar:Hide()
    n.name = S.Text(n.sheet, 12, S.GOLD, nil, "bold")
    n.name:SetJustifyH("LEFT")
    n.name:SetWordWrap(false)
    return r
end

local function raidLine(i)
    local r = raidUI
    local t = r.lines[i]
    if t then return t end
    t = S.Text(r.note.sheet, 12, S.TEXT)
    t:SetJustifyH("LEFT")
    t:SetJustifyV("TOP")
    t:SetWordWrap(true)
    t.dot = S.Circle(r.note.sheet, 4, S.GOLD_DIM, "ARTWORK", 1)
    r.lines[i] = t
    return t
end

local function raidPart(i)
    local r = raidUI
    local p = r.parts[i]
    if p then return p end
    p = CreateFrame("Frame", nil, sheet)
    p:SetSize(W - 2 * PAD, PART_H)
    p.back = p:CreateTexture(nil, "BACKGROUND")
    p.back:SetAllPoints()
    p.back:SetColorTexture(1, 1, 1, 0.04)
    p.stripe = p:CreateTexture(nil, "BORDER")
    p.stripe:SetPoint("TOPLEFT", 0, -3)
    p.stripe:SetPoint("BOTTOMLEFT", 0, 3)
    p.stripe:SetWidth(3)
    p.tick = p:CreateTexture(nil, "ARTWORK")
    p.tick:SetTexture(CHECK)
    p.tick:SetSize(14, 14)
    p.tick:SetPoint("LEFT", 8, 0)
    p.name = S.Text(p, 12, S.TEXT)
    p.name:SetJustifyH("LEFT")
    p.name:SetWordWrap(true)
    if p.name.SetMaxLines then p.name:SetMaxLines(2) end
    r.parts[i] = p
    return p
end

local function hideRaid()
    local r = raidUI
    if not r then return end
    r.id:Hide(); r.count:Hide(); r.right:Hide(); r.note:Hide()
    for _, t in ipairs(r.segs) do t:Hide() end
    for _, p in ipairs(r.parts) do p:Hide() end
end

local function days(secs)
    local h = math.floor(secs / 3600)
    if h >= 24 then return L.RUN_DH:format(math.floor(h / 24), h % 24) end
    return span(secs)
end

local function height(t)
    local h = tonumber((t:GetStringHeight())) or 0
    return math.max(14, math.ceil(h))
end

-- The panel keeps its top where it is when its height changes: the circles and the secure
-- buttons over them must not move while the note under them grows or folds in a fight.
local function setHeight(h)
    local was = tonumber((frame:GetHeight())) or 0
    if math.abs(was - h) > 0.5 and not ns.movingRun then
        local l, t = frame:GetLeft(), frame:GetTop()
        if type(l) == "number" and type(t) == "number" and (l ~= 0 or t ~= 0) then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        end
    end
    frame:SetHeight(h)
end

-- Puts the scroll places where `view` says. The upper sheet carries the circles, so it moves
-- only out of combat (the secure buttons over them could not follow).
local function applyScroll()
    view.top = math.max(0, math.min(view.top, view.topMax))
    view.note = math.max(0, math.min(view.note, view.noteMax))
    if not combat() or view.topAt == nil then
        view.topAt = view.top
        sheet:ClearAllPoints()
        sheet:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, TOP0 + view.top)
    end
    local seen, all = view.topSeen or 0, view.topAll or 0
    frame.bar:SetShown(view.topMax > 0.5 and all > 0)
    if view.topMax > 0.5 and all > 0 then
        frame.bar:SetHeight(math.max(12, seen * seen / all))
        frame.bar:ClearAllPoints()
        frame.bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2,
            -(TOP0 + (seen - math.max(12, seen * seen / all)) * (view.topAt / view.topMax)))
    end
    local n = raidUI and raidUI.note
    if n then
        n.sheet:ClearAllPoints()
        n.sheet:SetPoint("TOPLEFT", n, "TOPLEFT", 0, view.note)
        local on = view.noteMax > 0.5 and n:IsShown()
        n.bar:SetShown(on and true or false)
        if on then
            local room = math.max(1, (view.noteSeen or 0) - 6 - NOTE_HEAD - 2)
            local all2 = room + view.noteMax
            local bh = math.max(10, room * room / all2)
            n.bar:SetHeight(bh)
            n.bar:ClearAllPoints()
            n.bar:SetPoint("TOPRIGHT", n, "TOPRIGHT", -2, -(6 + NOTE_HEAD + (room - bh) * (view.note / view.noteMax)))
        end
    end
end

-- Cuts the panel to ns.RunHeight(): yTop is where the upper part ends on the sheet, noteH what
-- the note card would take (0 without one), focus = { y1, y2 } what must stay in sight when
-- `key` (the boss the panel is about) changes. Returns the panel's y under the upper part and
-- the note card's height. In a fight the upper part keeps the height it had.
local function fit(yTop, noteH, key, focus)
    local topAll = yTop - TOP0
    local gap = noteH > 0 and 6 or 0
    local fight = combat()
    local held = fight and view.heldKey == (last and last.key) and view.held or nil
    local topSeen, noteSeen = ns.RunFit(ns.RunHeight(), TOP0, topAll, noteH, FOOT_H + gap, held)
    if not fight then view.held, view.heldKey = topSeen, last and last.key end
    clip:SetHeight(topSeen)
    sheet:SetHeight(math.max(topAll + TOP0, 1))
    view.topAll, view.topSeen, view.noteSeen = topAll, topSeen, noteSeen
    view.topMax = math.max(0, topAll - topSeen)
    view.noteMax = math.max(0, noteH - noteSeen)
    if key ~= view.key then
        view.key = key
        view.note = 0
        if focus and not fight then
            local a, b = focus[1] - TOP0, focus[2] - TOP0
            if b - view.top > topSeen then view.top = b - topSeen end
            if a < view.top then view.top = a end
        end
    end
    applyScroll()
    return TOP0 + topSeen, noteSeen
end

-- The mouse wheel: `what` is "top" (the circles, only out of combat) or "note" (any time).
function ns.RunScroll(what, dir)
    if not frame or not frame:IsShown() then return false end
    if what == "top" then
        if combat() or view.topMax <= 0.5 then return false end
        view.top = view.top + dir * TOP_STEP
        applyScroll()
        needAim = true
        ns.AimRun()
        return true
    end
    if view.noteMax <= 0.5 then return false end
    view.note = view.note + dir * NOTE_STEP
    applyScroll()
    return true
end
function ns.RunScrollView() return view end

-- A raid from y down (owner's request of 2026-12-13): when its id runs out, the bosses as a
-- strip, the raid's parts as rows of circles, the note of the player's role, a footer line.
local function drawRaid(v, y)
    local r = raidUI or buildRaid()
    local inner = W - 2 * PAD
    -- the id
    r.id:Show()
    r.id:ClearAllPoints()
    r.id:SetPoint("TOPLEFT", PAD, -y)
    r.id:SetPoint("RIGHT", sheet, "RIGHT", -PAD, 0)
    r.id:SetText(v.idLeft and S.Emph(L.RUN_ID_LEFT:format(days(v.idLeft))) or L.RUN_ID_NONE)
    y = y + ID_H
    -- the strip: a piece per boss, a wider gap between the raid's parts
    r.count:Show()
    r.count:ClearAllPoints()
    r.count:SetPoint("TOPRIGHT", -PAD, -(y - 3))
    r.count:SetText(("%d / %d"):format(v.dead, v.total))
    local parts = v.parts or { { list = v.bosses } }
    local room = inner - 44
    local gaps = (#v.bosses - #parts) * 2 + (#parts - 1) * 6
    local w = math.max(3, math.floor((room - gaps) / math.max(1, #v.bosses)))
    local x, used = PAD, 0
    for pi, part in ipairs(parts) do
        for _, c in ipairs(part.list) do
            used = used + 1
            local t = r.segs[used]
            if not t then
                t = sheet:CreateTexture(nil, "ARTWORK")
                r.segs[used] = t
            end
            local now = v.fight == c or (not v.fight and c.next)
            local col = (c.dead and S.GOOD) or (now and S.GOLD) or S.FAINT
            t:SetColorTexture(col[1], col[2], col[3], (c.dead or now) and 1 or 0.5)
            t:SetSize(w, (c.dead or now) and 6 or 4)
            t:ClearAllPoints()
            t:SetPoint("LEFT", sheet, "TOPLEFT", x, -(y + 5))
            t:Show()
            x = x + w + 2
        end
        if pi < #parts then x = x + 4 end
    end
    for i = used + 1, #r.segs do r.segs[i]:Hide() end
    y = y + STRIP_H + 4
    -- the parts
    local n, shown = 0, 0
    local focus
    if v.parts then
        for i, part in ipairs(v.parts) do
            shown = i
            local p = raidPart(i)
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", PAD, -y)
            p:Show()
            local here, done = part.state == "here", part.state == "done"
            if here and not focus then focus = { y - 2, y + PART_H + 2 } end
            local col = (here and S.GOLD) or (done and S.GOOD) or S.FAINT
            p.stripe:SetColorTexture(col[1], col[2], col[3], (here or done) and 1 or 0.5)
            p.back:SetShown(here)
            p.tick:SetShown(done)
            local cw = #part.list * RAID_SIZE + (#part.list - 1) * RAID_GAP
            local ink = (here and S.GOLD) or (done and S.MUTED) or S.TEXT
            p.name:SetTextColor(ink[1], ink[2], ink[3], 1)
            p.name:ClearAllPoints()
            p.name:SetPoint("LEFT", done and 26 or 9, 0)
            p.name:SetWidth(math.max(40, inner - cw - 10 - (done and 26 or 9)))
            p.name:SetText(part.name)
            for j, c in ipairs(part.list) do
                n = n + 1
                local b = frame.circles[n]
                if not b then b = makeCircle(sheet); frame.circles[n] = b end
                sizeCircle(b, RAID_SIZE)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", W - PAD - 3 - cw + (j - 1) * (RAID_SIZE + RAID_GAP), -(y + (PART_H - RAID_SIZE) / 2))
                paintCircle(b, c, v.key)
                -- in a fight the ring is the fight's boss, not the next one on the way
                if v.fight and not c.dead then
                    local ring = c == v.fight and S.BAD or S.EDGE
                    b.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
                end
                b:Show()
            end
            y = y + PART_H + PART_GAP
        end
        y = y + 3
    else
        n, y = grid(v.bosses, v.key, n, y)
    end
    for i = shown + 1, #r.parts do r.parts[i]:Hide() end
    for i = n + 1, #frame.circles do frame.circles[i].c = nil; frame.circles[i]:Hide() end
    -- the note of the boss in the fight, else of the next one
    local note = v.note
    r.note:SetShown(note ~= nil)
    local ny = 0
    local who = v.fight or nil
    if not who then for _, c in ipairs(v.bosses) do if c.next then who = c break end end end
    local key = tostring(v.key) .. ":" .. tostring(who and who.npc) .. ":" .. (v.fight and "f" or "n")
    if note then
        local nf = r.note
        nf:SetWidth(inner)
        local head = note.fight and L.RUN_NOTE_FIGHT or (note.picked and L.RUN_NOTE_PICK) or L.RUN_NOTE_NEXT
        nf.label:SetText(S.Upper and S.Upper(head) or head)
        local lc = note.fight and S.BAD or S.GOLD_DIM
        nf.label:SetTextColor(lc[1], lc[2], lc[3], 1)
        nf.fold:SetShown(note.has and true or false)
        nf.fold.tex:SetRotation(note.open and -math.pi / 2 or 0)
        nf.role:SetShown(note.has and true or false)
        local rn = L["RUN_ROLE_" .. note.role:upper()]
        nf.role.text:SetText(S.IconTag(ROLE_ICON[note.role], 12) .. " " .. rn)
        nf.role:SetWidth((tonumber((nf.role.text:GetStringWidth())) or 0) + 14)
        ny = 6 + NOTE_HEAD
        nf.name:ClearAllPoints()
        nf.name:SetPoint("TOPLEFT", NOTE_PAD, -ny)
        nf.name:SetWidth(inner - 2 * NOTE_PAD)
        nf.name:SetText(note.name)
        ny = ny + 18
        for i, line in ipairs(note.lines) do
            local t = raidLine(i)
            local kind = line[2]
            local indent = (kind == "mine") and 10 or 0
            local ink = (kind == "none" and S.MUTED) or S.TEXT
            t:SetTextColor(ink[1], ink[2], ink[3], 1)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", NOTE_PAD + indent, -ny)
            t:SetWidth(inner - 2 * NOTE_PAD - indent - 2)
            t:SetText(kind == "mark" and (S.IconTag(ns.MarkIcon(line.icon), 14) .. " " .. line[1]) or line[1])
            t:Show()
            t.dot:SetShown(kind == "mine")
            if kind == "mine" then
                t.dot:ClearAllPoints()
                t.dot:SetPoint("TOPLEFT", NOTE_PAD + 1, -(ny + 6))
            end
            ny = ny + height(t) + 4
        end
        for i = #note.lines + 1, #r.lines do r.lines[i]:Hide(); r.lines[i].dot:Hide() end
        ny = ny + 4
        nf.sheet:SetHeight(ny)
        key = key .. ":" .. tostring(note.role) .. ":" .. tostring(note.open)
    end
    local noteH
    y, noteH = fit(y, ny, key, focus)
    if note then
        r.note:ClearAllPoints()
        r.note:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -y)
        r.note:SetHeight(noteH)
        y = y + noteH + 6
    end
    -- the footer: the time in the raid, and what the run brought
    frame.foot:ClearAllPoints()
    frame.foot:SetPoint("TOPLEFT", PAD, -y)
    frame.foot:SetText(L.RUN_RAID_TIME:format(span(v.secs)))
    r.right:Show()
    r.right:ClearAllPoints()
    r.right:SetPoint("TOPRIGHT", -PAD, -y)
    r.right:SetText(S.MoneyText(v.loot and v.loot.total or v.money))
    setHeight(y + FOOT_H)
    needAim = true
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
        if button == "RightButton" then openBoss(self.c) return end
        -- in a raid the click also makes this boss the next one (plain work, fine in a fight)
        local c = self.c
        if button == "LeftButton" and c and last and last.raid and not c.rare and not c.dead
            and ns.PickNext(last.key, c.npc) then
            ns.RefreshRun()
        end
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
                -- a circle scrolled out of sight (or cut by the edge) has no button
                local ct, cb, vt, vb = c:GetTop(), c:GetBottom(), clip:GetTop(), clip:GetBottom()
                local out = type(ct) == "number" and type(cb) == "number" and type(vt) == "number"
                    and type(vb) == "number" and vt > vb and (ct > vt + 1 or cb < vb - 1)
                if not out then
                n = n + 1
                local b = secureButton(n)
                local own, ui = c:GetEffectiveScale(), UIParent:GetEffectiveScale()
                if type(own) == "number" and type(ui) == "number" and ui > 0 then b:SetScale(own / ui) end
                b:ClearAllPoints()
                if type(x) == "number" then b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y) end
                b:SetSize(c.size or SIZE, c.size or SIZE)
                b:SetAttribute("macrotext", ns.RunMacro(c.c.names))
                b.c = c.c
                b:Show()
                end
            end
        end
    end
    for i = n + 1, #secure do secure[i].c = nil; secure[i]:Hide() end
    needAim = nil
    return true
end

-- Lays the circles of one list out from y down, five in a row; returns the y under them.
function grid(list, key, used, y)
    for i, c in ipairs(list) do
        used = used + 1
        local b = frame.circles[used]
        if not b then b = makeCircle(sheet); frame.circles[used] = b end
        local col, row = (i - 1) % ns.RUN_ROW, math.floor((i - 1) / ns.RUN_ROW)
        sizeCircle(b, SIZE)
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
    local raid = v.raid and not v.sample
    frame.gold:SetShown(not raid)
    frame.bossLabel:SetShown(not raid)
    if raid then
        frame.xp:Hide(); frame.loot:Hide(); frame.rareLabel:Hide(); frame.reals:Hide()
        return drawRaid(v, y)
    end
    hideRaid()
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
    y = fit(y, 0, tostring(v.key))
    frame.foot:ClearAllPoints()
    frame.foot:SetPoint("TOPLEFT", PAD, -y)
    frame.foot:SetText(v.sample and "" or L.RUN_TIME:format(span(v.secs)))
    frame.reals:SetShown(v.reals and true or false)
    if v.reals then
        frame.reals:ClearAllPoints()
        frame.reals:SetPoint("TOPRIGHT", -PAD, -y + 3)
        frame.reals.text:SetText(S.IconTag(ns.REAL_ICON, 14) .. " " .. L.RUN_REALS:format(v.reals.got, v.reals.total))
    end
    setHeight(y + FOOT_H)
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
