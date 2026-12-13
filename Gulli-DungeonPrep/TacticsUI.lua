-- The Tactics page of a raid (owner's request of 2026-12-11): the bosses on the left, the
-- fight in plain words in the middle, the raid leader's block on the right (the plan of the
-- room, the marks, the posts to the raid chat). It only draws what Tactics.lua gives; it is
-- built when a raid's Tactics tab first shows.

local _, ns = ...
local S = ns.Skin
local L = ns.L

local page, shownKey
local LEFT_W, RIGHT_W = 190, 284
local ROW, MARK_ROW, HEAD_ROW, HEAD_FIT = 40, 32, 24, 18
local PLAN_K = 256 / ns.PLAN_W -- the plan's sheet drawn 256 wide

-- The plan -------------------------------------------------------------------------------------
local INK = {
    floor = { 0.19, 0.16, 0.12, 1 }, water = { 0.12, 0.21, 0.30, 1 }, wall = { 0.42, 0.36, 0.28, 1 },
    boss = { 0.92, 0.74, 0.26, 1 }, core = { 0.20, 0.14, 0.06, 1 }, tank = { 0.30, 0.56, 0.92, 1 },
    mob = { 0.84, 0.26, 0.22, 1 }, friend = { 0.36, 0.74, 0.36, 1 }, raid = { 0.92, 0.90, 0.84, 1 },
    under = { 0, 0, 0, 0.55 },
}
local ZONE = {
    bad = { 0.84, 0.22, 0.18, 0.34 }, good = { 0.34, 0.74, 0.34, 0.30 }, water = { 0.22, 0.46, 0.70, 0.50 },
    ring = { 1, 1, 1, 0.07 }, dark = { 0, 0, 0, 0.55 },
}
-- where the players of a small group stand around its middle
local SPOTS = { { 0, 0 }, { 9, -5 }, { -9, -4 }, { 6, 8 }, { -7, 8 }, { 15, 5 }, { -15, 4 }, { 0, -11 } }

local function planTex(plan)
    plan.used = plan.used + 1
    local t = plan.pool[plan.used]
    if not t then
        t = plan:CreateTexture(nil, "ARTWORK")
        plan.pool[plan.used] = t
    end
    -- a layer per pass, so the ground never covers who stands on it
    t:SetDrawLayer(plan.layer or "ARTWORK", plan.sub or 0)
    t:SetTexCoord(0, 1, 0, 1)
    t:Show()
    return t
end
local function disc(plan, x, y, w, h, color)
    local t = planTex(plan)
    t:SetTexture(S.ROUND)
    t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    t:SetSize(math.max(2, w * PLAN_K), math.max(2, h * PLAN_K))
    t:ClearAllPoints()
    t:SetPoint("CENTER", plan, "TOPLEFT", x * PLAN_K, -y * PLAN_K)
    return t
end
local function bar(plan, x, y, w, h, color)
    local t = planTex(plan)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    t:SetVertexColor(1, 1, 1, 1)
    t:SetSize(w * PLAN_K, math.max(2, h * PLAN_K))
    t:ClearAllPoints()
    t:SetPoint("CENTER", plan, "TOPLEFT", x * PLAN_K, -y * PLAN_K)
    return t
end
local function icon(plan, x, y, i, size)
    local t = planTex(plan)
    t:SetTexture(ns.MarkIcon(i))
    t:SetVertexColor(1, 1, 1, 1)
    t:SetSize(size, size)
    t:ClearAllPoints()
    t:SetPoint("CENTER", plan, "TOPLEFT", x * PLAN_K, -y * PLAN_K)
    return t
end

local function drawPlan(plan, items)
    plan.used = 0
    local W, H = ns.PLAN_W, ns.PLAN_H
    -- the ground first, then the zones, then who stands on it, the marks on top
    local LAYERS = { "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY" }
    for pass = 1, 4 do
        plan.layer, plan.sub = LAYERS[pass], 0
        for _, p in ipairs(items or {}) do
            local kind = p[1]
            if pass == 1 and kind == "arena" then
                local shape = p[2]
                if shape == "rect" then bar(plan, W / 2, H / 2, 332, 212, INK.floor)
                elseif shape == "narrow" then disc(plan, W / 2, H / 2, 292, 212, INK.floor)
                elseif shape == "water" then disc(plan, W / 2, H / 2, 332, 212, INK.water)
                else disc(plan, W / 2, H / 2, 332, 212, INK.floor) end
            elseif pass == 1 and kind == "zone" and p[6] == "dark" then
                disc(plan, p[2], p[3], p[4] * 2, p[5] * 2, ZONE.dark)
            elseif pass == 2 and kind == "zone" and p[6] ~= "dark" then
                disc(plan, p[2], p[3], p[4] * 2, p[5] * 2, ZONE[p[6]] or ZONE.ring)
            elseif pass == 2 and kind == "wall" then
                bar(plan, W / 2, 14, 250, 7, INK.wall)
            elseif pass == 3 then
                if kind == "boss" then
                    disc(plan, p[2], p[3], 28, 28, INK.boss)
                    plan.sub = 1
                    disc(plan, p[2], p[3], 12, 12, INK.core)
                    plan.sub = 0
                elseif kind == "friend" then
                    disc(plan, p[2], p[3], 24, 24, INK.friend)
                elseif kind == "tank" then
                    disc(plan, p[2], p[3], 16, 16, INK.tank)
                elseif kind == "mob" then
                    disc(plan, p[2], p[3], 16, 16, INK.mob)
                elseif kind == "grp" then
                    for n = 1, math.min(p[4] or 1, #SPOTS) do
                        disc(plan, p[2] + SPOTS[n][1], p[3] + SPOTS[n][2], 6, 6, INK.raid)
                    end
                end
            elseif pass == 4 then
                if kind == "floor" then
                    disc(plan, p[2], p[3], 28, 28, INK.under)
                    plan.sub = 1
                    icon(plan, p[2], p[3], p[4], 16)
                    plan.sub = 0
                elseif (kind == "tank" or kind == "mob") and (p[4] or 0) > 0 then
                    plan.sub = 2
                    icon(plan, p[2] + 10, p[3] - 9, p[4], 14)
                    plan.sub = 0
                end
            end
        end
    end
    for i = plan.used + 1, #plan.pool do plan.pool[i]:Hide() end
end

-- The rows ---------------------------------------------------------------------------------------
local function makeBoss(r)
    S.NavRow(r)
    -- a raid's part: its name over the bosses of that part
    r.head = S.Text(r, 12, S.GOLD_DIM)
    r.head:SetPoint("BOTTOMLEFT", 6, 4)
    r.head:SetPoint("RIGHT", -4, 0)
    r.head:SetJustifyH("LEFT")
    r.head:SetWordWrap(true)
    if r.head.SetMaxLines then r.head:SetMaxLines(2) end
    r.pic = S.IconBox(r, 28)
    r.pic:SetPoint("LEFT", 6, 0)
    r.num = S.Text(r, 13, S.Accent(), nil, "bold")
    r.num:SetPoint("CENTER", r.pic, "CENTER", 0, 0)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", 42, 0)
    r.name:SetPoint("RIGHT", -4, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(true)
    if r.name.SetMaxLines then r.name:SetMaxLines(2) end
    r.sub = S.Text(r, 12, S.FAINT)
    r.sub:SetPoint("BOTTOMLEFT", 42, 4)
    r.sub:SetPoint("RIGHT", -4, 0)
    r.sub:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self)
        local b = self:GetParent().b
        if not b then return end
        if not b.npc then return end
        ns.SetTacticBoss(b.npc)
        ns.FillTactics(shownKey)
    end)
end
local function fillBoss(r, b)
    r.b = b
    local head = b.head ~= nil
    r.head:SetText(head and b.head or "")
    r.pic:SetShown(not head)
    r.click:SetShown(not head)
    if head then
        r.num:SetText("")
        r.name:SetText("")
        r.sub:SetText("")
        r:SetSelected(false)
        return
    end
    local face = ns.BossIcon and shownKey and ns.BossIcon(shownKey, b)
    local portrait = not face and (b.display or 0) > 0 and SetPortraitTextureFromCreatureDisplayID
    r.pic.tex:SetTexture(face or nil)
    if portrait then portrait(r.pic.tex, b.display) end
    r.num:SetText((face or portrait) and "" or tostring(b.n))
    r.name:SetText(b.name)
    -- a boss nobody wrote down says so in words, not only by a dimmer name
    r.name:ClearAllPoints()
    if b.has then
        r.name:SetPoint("LEFT", 42, 0)
        r.name:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
        r.name:SetWordWrap(true)
        r.sub:SetText("")
    else
        r.name:SetPoint("TOPLEFT", 42, -5)
        r.name:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
        r.name:SetWordWrap(false)
        r.sub:SetText(L.TAC_NONE_ROW)
    end
    r.name:SetPoint("RIGHT", -2, 0)
    r:SetSelected(b.npc == ns.tacBoss)
end

local function say(text)
    if page and page.note then page.note:SetText(text or L.TAC_OURS) end
end

local function markTip(self)
    local m = self.owner and self.owner.m or self.m
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(m.text, 1, 1, 1, true)
    GameTooltip:AddLine(m.kind == "floor" and L.TAC_TIP_FLOOR or L.TAC_TIP_TARGET, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end
local function makeMark(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 2, 0)
    r.btn = S.Button(r, 84, 28)
    r.btn:SetPoint("RIGHT", -2, 0)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 26, 0)
    r.text:SetPoint("RIGHT", r.btn, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(true)
    if r.text.SetMaxLines then r.text:SetMaxLines(2) end
    -- the secure button lies over this one while the mouse is on it out of a fight (UI.lua);
    -- its click sets the mark, then runs this click, which only says what to do next
    r.btn:HookScript("OnEnter", function(self)
        if self.m then ns.MarkOver(self, ns.MarkAction(self.m.kind, self.m.icon), markTip) end
        markTip(self)
    end)
    r.btn:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.btn:SetScript("OnClick", function(self)
        if not self.m then return end
        if InCombatLockdown and InCombatLockdown() then return say(L.TAC_N_COMBAT) end
        say(self.m.kind == "floor" and L.TAC_N_FLOOR or L.TAC_N_TARGET)
    end)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self) if self.btn.m then markTip(self.btn) end end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end
local function fillMark(r, m)
    r.btn.m = m
    r.icon:SetTexture(ns.MarkIcon(m.icon))
    r.text:SetText(m.text)
    r.btn:SetText(m.kind == "floor" and L.TAC_PLACE or L.TAC_MARK)
end

local POST_NOTE = { group = "TAC_N_GROUP", combat = "TAC_N_COMBAT", again = "TAC_N_AGAIN", refused = "TAC_N_REFUSED" }
local function post(kind)
    local b = page and page.boss
    if not b then return end
    local ok, why = ns.PostTactic(b.npc, kind, b.name)
    if ok then return say(L.TAC_N_SENT) end
    if POST_NOTE[why] then say(L[POST_NOTE[why]]) end
end

-- The words --------------------------------------------------------------------------------------
local FOLDS = { how = true, tank = true, heal = true }
local BULLET = 14
local SIGN_OPEN, SIGN_SHUT = "Interface\\Buttons\\UI-MinusButton-Up", "Interface\\Buttons\\UI-PlusButton-Up"
local function dotTag(hex)
    local r, g, b = tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16), tonumber(hex:sub(7, 8), 16)
    return S.DOT_MARK:gsub(":%d+:%d+:%d+|t$", ":" .. r .. ":" .. g .. ":" .. b .. "|t"):gsub(":5:5:", ":8:8:")
end
local function makeLine(p, i)
    local inner = p.words.inner
    local line = {}
    line.dot = S.Circle(inner, 5, S.GOLD_DIM, "ARTWORK")
    line.text = S.Note(inner, 13)
    line.text:SetJustifyH("LEFT")
    line.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
    if line.text.SetSpacing then line.text:SetSpacing(2) end
    p.lines[i] = line
    return line
end
-- The tooltip of a spell named in the words: the game's own when we know the spell, and in
-- any case what kind of thing it is, in words.
local function spellTip(owner, link)
    local n = tonumber(tostring(link or ""):match("^gdjtac:(%d+)"))
    local ref = n and page and page.links[n]
    if not (ref and GameTooltip) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    local shown = false
    if ref.id and GameTooltip.SetSpellByID then
        shown = pcall(GameTooltip.SetSpellByID, GameTooltip, ref.id) and (GameTooltip:NumLines() or 0) > 0
    end
    if not shown then
        GameTooltip:ClearLines()
        GameTooltip:AddLine(ref.name, 1, 1, 1)
    end
    GameTooltip:AddLine(ref.kind == "d" and L.TAC_KIND_D or L.TAC_KIND_A, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

-- The page -------------------------------------------------------------------------------------
function ns.BuildTactics(parent)
    local p = CreateFrame("Frame", nil, parent)
    page = p

    local left = S.Card(p)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(LEFT_W)
    p.list = S.List(left.body, ROW, makeBoss, fillBoss)
    -- a long part name takes two lines (the list is narrow)
    p.list.heightOf = function(item)
        if not item.head then return ROW end
        local _, n = item.head:gsub("[^\128-\191]", "")
        return n > HEAD_FIT and HEAD_ROW + 14 or HEAD_ROW
    end
    p.list:SetPoint("TOPLEFT")
    p.list:SetPoint("BOTTOMRIGHT", -8, 0)

    -- the raid leader's block
    local lead = S.Card(p, L.TAC_LEADER, nil, "Interface\\GroupFrame\\UI-Group-LeaderIcon")
    lead:SetPoint("TOPRIGHT")
    lead:SetPoint("BOTTOMRIGHT")
    lead:SetWidth(RIGHT_W)
    p.lead = lead
    -- the way back to the panel of who stands where, once the player closed it
    p.groups = S.Button(lead, 96, 28)
    p.groups:SetText(L.AS_OPEN)
    p.groups:SetPoint("TOPRIGHT", -6, -4)
    p.groups:SetScript("OnClick", function() ns.SetAssignShown(true) end)
    p.groups:Hide()
    p:HookScript("OnHide", function() if ns.FillAssign then ns.FillAssign(nil) end end)
    -- joining or leaving a raid brings or puts away the panel of who stands where
    p:RegisterEvent("GROUP_ROSTER_UPDATE")
    p:RegisterEvent("PARTY_LEADER_CHANGED")
    p:SetScript("OnEvent", function(self) if self:IsShown() and ns.AssignRosterChanged then ns.AssignRosterChanged() end end)
    local b = lead.body
    local plan = CreateFrame("Frame", nil, b)
    plan:SetSize(ns.PLAN_W * PLAN_K, ns.PLAN_H * PLAN_K)
    plan:SetPoint("TOP")
    S.Box(plan, S.INPUT, S.CARD_EDGE, S.R_MD)
    if plan.SetClipsChildren then plan:SetClipsChildren(true) end
    plan.pool, plan.used = {}, 0
    p.plan = plan
    -- what the shapes are, in words
    local key = CreateFrame("Frame", nil, b)
    key:SetPoint("TOPLEFT", plan, "BOTTOMLEFT", 0, -4)
    key:SetPoint("TOPRIGHT", plan, "BOTTOMRIGHT", 0, -4)
    key:SetHeight(16)
    local x = 0
    for _, k in ipairs({ { INK.boss, L.TAC_KEY_BOSS }, { INK.tank, L.TAC_KEY_TANK },
                         { INK.mob, L.TAC_KEY_MOB }, { INK.raid, L.TAC_KEY_RAID } }) do
        local d = S.Circle(key, 8, k[1], "ARTWORK")
        d:SetPoint("LEFT", x, 0)
        local t = S.Text(key, 12, S.FAINT)
        t:SetPoint("LEFT", x + 11, 0)
        t:SetText(k[2])
        x = x + 11 + math.max(24, math.floor(tonumber(t:GetStringWidth()) or 30)) + 10
    end

    p.note = S.Note(b, 12)
    p.note:SetPoint("BOTTOMLEFT")
    p.note:SetPoint("BOTTOMRIGHT")
    p.note:SetHeight(30)
    p.note:SetJustifyH("LEFT")
    if p.note.SetJustifyV then p.note:SetJustifyV("BOTTOM") end
    p.note:SetTextColor(S.FAINT[1], S.FAINT[2], S.FAINT[3], 1)
    p.warn = S.SwitchLabel(b, L.TAC_WARN, function() return ns.Get("tacWarn") == true end,
        function(on) ns.Set("tacWarn", on and true or false) end, RIGHT_W - 2 * S.INSET - 52)
    p.warn:SetPoint("BOTTOMLEFT", p.note, "TOPLEFT", 0, 2)
    p.warn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L.TAC_WARN, 1, 1, 1)
        GameTooltip:AddLine(L.TAC_WARN_TIP, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    p.warn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local half = math.floor((RIGHT_W - 2 * S.INSET - 6) / 2)
    p.post = S.Primary(S.Button(b, half, 28))
    p.post:SetText(L.TAC_POST)
    p.post:SetPoint("BOTTOMLEFT", p.warn, "TOPLEFT", 0, 4)
    p.post:SetScript("OnClick", function() post("tactic") end)
    p.postMarks = S.Button(b, half, 28)
    p.postMarks:SetText(L.TAC_POST_MARKS)
    p.postMarks:SetPoint("LEFT", p.post, "RIGHT", 6, 0)
    p.postMarks:SetScript("OnClick", function() post("marks") end)

    p.marks = S.List(b, MARK_ROW, makeMark, fillMark)
    p.marks:SetPoint("TOPLEFT", key, "BOTTOMLEFT", 0, -6)
    p.marks:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    p.marks:SetPoint("BOTTOM", p.post, "TOP", 0, 6)

    -- the fight in words
    local mid = S.Card(p)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    mid:SetPoint("BOTTOMRIGHT", lead, "BOTTOMLEFT", -S.GAP, 0)
    p.mid = mid
    local textW = S.WIDE_W - 2 * S.PAD - LEFT_W - RIGHT_W - 2 * S.GAP - 2 * S.INSET
    p.words = S.ScrollPage(mid.body, textW)
    p.words:SetAllPoints()
    p.textW = textW - 12
    local inner = p.words.inner
    p.title = ns.Title and ns.Title(inner, 17) or S.Text(inner, 16, S.GOLD, nil, "title")
    -- what the two colours of a name mean, in words
    p.legend = S.Text(inner, 12, S.FAINT)
    p.legend:SetWordWrap(false)
    p.legend:SetText(dotTag(ns.TACTIC_INK.a) .. " " .. L.TAC_KIND_A .. "   " .. dotTag(ns.TACTIC_INK.d) .. " " .. L.TAC_KIND_D)
    p.parts, p.lines, p.links = {}, {}, {}
    for _, k in ipairs({ "why", "how", "all", "tank", "heal" }) do
        local part = { key = k, fold = FOLDS[k] }
        -- a role's part opens and folds by its head
        part.btn = CreateFrame("Button", nil, inner)
        part.btn:SetHeight(part.fold and 28 or 18)
        part.head = S.Text(part.btn, 12, S.GOLD_DIM, nil, "bold")
        part.head:SetWordWrap(false)
        part.tag = S.Text(part.btn, 12, S.Accent())
        part.tag:SetPoint("LEFT", part.head, "RIGHT", 8, 0)
        if part.fold then
            S.Box(part.btn, S.SURFACE, S.CARD_EDGE, S.R_MD)
            part.sign = part.btn:CreateTexture(nil, "ARTWORK")
            part.sign:SetSize(14, 14)
            part.sign:SetPoint("LEFT", 8, 0)
            part.head:SetPoint("LEFT", 28, 0)
            part.btn:SetScript("OnClick", function()
                ns.SetTacticOpen(k, not ns.TacticOpen(k))
                ns.FillTactics(shownKey)
            end)
            part.btn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(L.TAC_FOLD_TIP, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            part.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        else
            part.head:SetPoint("LEFT", 0, 0)
        end
        p.parts[k] = part
    end
    -- a name of a spell in the words is a link: the mouse on it shows the game's tooltip
    if inner.SetHyperlinksEnabled then
        inner:SetHyperlinksEnabled(true)
        inner:SetScript("OnHyperlinkEnter", function(self, link) spellTip(self, link) end)
        inner:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    end

    -- a boss nobody wrote down yet
    p.none = CreateFrame("Frame", nil, p)
    p.none:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    p.none:SetPoint("BOTTOMRIGHT")
    p.none.empty = S.Empty(p.none)
    p.none.empty:Set(L.TAC_NONE, L.TAC_NONE_D)
    p.none:Hide()
    return p
end

local HEADS = { why = "TAC_WHY", how = "TAC_HOW", all = "TAC_ALL", tank = "TAC_TANK", heal = "TAC_HEAL" }

-- Shows a raid's tactics for the boss of ns.TacticPick: the one open on the Bosses page when
-- the player came from there, else the one chosen here, else the first that has a tactic.
function ns.FillTactics(key)
    local p = page
    if not p then return end
    if key ~= shownKey then say(nil) end
    shownKey = key
    local chosen = ns.TacticPick(key, p.seen)
    p.seen = ns.boss
    ns.tacBoss = chosen and chosen.npc or nil
    p.boss = chosen
    p.list:SetData(ns.TacticItems(key))
    local t = chosen and ns.Tactic(chosen.npc)
    p.mid:SetShown(t ~= nil)
    p.lead:SetShown(t ~= nil)
    p.none:SetShown(t == nil)
    -- who stands where, beside the window
    if ns.FillAssign then ns.FillAssign(t and chosen or nil) end
    p.groups:SetShown(t ~= nil and not ns.AssignShown())
    if not t then return end

    local w, y = p.textW, 0
    p.title:ClearAllPoints()
    p.title:SetPoint("TOPLEFT", 0, 0)
    p.title:SetWidth(w)
    p.title:SetText(chosen.name)
    y = y + 28
    p.legend:ClearAllPoints()
    p.legend:SetPoint("TOPLEFT", 0, -y)
    y = y + 24
    local role = ns.TacticRole()
    local order = role == "heal" and { "why", "how", "all", "heal", "tank" } or { "why", "how", "all", "tank", "heal" }
    local used = 0
    for i = #p.links, 1, -1 do p.links[i] = nil end
    for _, k in ipairs(order) do
        local part = p.parts[k]
        local open = not part.fold or ns.TacticOpen(k)
        part.btn:ClearAllPoints()
        part.btn:SetPoint("TOPLEFT", 0, -y)
        part.btn:SetWidth(w)
        part.head:SetText(S.Upper(L[HEADS[k]]))
        part.tag:SetText(role == k and L.TAC_YOU or "")
        if part.sign then part.sign:SetTexture(open and SIGN_OPEN or SIGN_SHUT) end
        y = y + (part.fold and 34 or 20)
        if open then
            -- a sentence a line, each with its dot, so the words are no wall
            for _, sentence in ipairs(ns.TacticSentences(t[k])) do
                used = used + 1
                local line = p.lines[used] or makeLine(p, used)
                line.dot:ClearAllPoints()
                line.dot:SetPoint("TOPLEFT", 3, -y - 6)
                line.dot:Show()
                line.text:ClearAllPoints()
                line.text:SetPoint("TOPLEFT", BULLET, -y)
                line.text:SetWidth(w - BULLET)
                line.text:SetText(ns.TacticMarkup(sentence, chosen.npc, p.links))
                line.text:Show()
                y = y + math.max(16, math.ceil(tonumber(line.text:GetStringHeight()) or 0)) + 7
            end
            y = y + 8
        end
    end
    for i = used + 1, #p.lines do
        p.lines[i].dot:Hide()
        p.lines[i].text:Hide()
    end
    p.words:SetContent(y)
    drawPlan(p.plan, t.plan)
    p.marks:SetData(t.marks)
end

function ns.TacticsPage() return page end
