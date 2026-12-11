-- The panel beside the journal on a raid's Tactics tab (owner's request of 2026-12-11): who
-- stands where for the boss shown, as Assign.lua suggests it. A click on a player, then on a
-- place, moves them. It is built when it first shows and only draws what Assign.lua gives.

local _, ns = ...
local S = ns.Skin
local L = ns.L

local panel
local st = {} -- the boss shown, the player picked, how many people
local W, ROW, HEAD = 236, 28, 28
local KIND_ICON = {
    tank = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
    melee = "Interface\\Icons\\Ability_MeleeDamage",
    ranged = "Interface\\Icons\\Ability_Marksmanship",
}
local ROLE_ICON = {
    tank = "Interface\\Icons\\Ability_Warrior_DefensiveStance", heal = "Interface\\Icons\\Spell_Holy_FlashHeal",
    melee = "Interface\\Icons\\Ability_MeleeDamage", ranged = "Interface\\Icons\\Ability_Marksmanship",
}

local function shown() return not (ns.db and ns.db.tacPanel == false) end
local function refill() if panel and st.boss then ns.FillAssign(st.boss) end end

local function note(text)
    if not panel then return end
    if text then panel.hint:SetText(text) return end
    panel.hint:SetText(st.pick and L.AS_PICKED:format(st.pick) or (st.count == 0 and L.AS_NO_GROUP or L.AS_HINT))
end

local function click(r)
    local it = rawget(r, "it")
    if not (it and panel and st.boss) then return end
    if st.pick and (it.slot or it.m.name ~= st.pick) then
        -- the second click: the place of the row clicked
        local key = it.slot and it.slot.key or it.at.key
        ns.AssignMove(st.boss.npc, st.pick, key)
        st.pick = nil
    elseif it.m then
        st.pick = st.pick ~= it.m.name and it.m.name or nil
    end
    refill()
end
local function tip(self, r)
    local it = rawget(r, "it")
    if not (it and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if it.slot then
        GameTooltip:AddLine(it.slot.label, 1, 1, 1)
        GameTooltip:AddLine(st.pick and L.AS_TIP_HERE:format(st.pick) or L.AS_HINT, 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine(it.m.name, 1, 1, 1)
        GameTooltip:AddLine(L["AS_ROLE_" .. it.m.role:upper()], 0.8, 0.8, 0.8)
        if it.m.own then GameTooltip:AddLine(L.AS_MOVED, 0.8, 0.8, 0.8, true) end
    end
    GameTooltip:Show()
end
local function makeRow(r)
    S.NavRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.count = S.Text(r, 12, S.FAINT)
    r.count:SetPoint("RIGHT", -6, 0)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 28, 0)
    r.text:SetPoint("RIGHT", r.count, "LEFT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function() click(r) end)
    r.click:SetScript("OnEnter", function(self) tip(self, r) end)
    r.click:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function fillRow(r, it)
    rawset(r, "it", it)
    if it.slot then
        r.icon:SetTexture(KIND_ICON[it.slot.kind])
        r.text:SetText(it.slot.label)
        r.text:SetTextColor(S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3], 1)
        r.count:SetText(it.slot.one and (#it.slot.people == 0 and L.AS_FREE or "") or tostring(#it.slot.people))
        r:SetSelected(false)
        return
    end
    local m = it.m
    local c = m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
    r.icon:SetTexture(ROLE_ICON[m.role])
    r.text:SetText(m.name)
    if c then r.text:SetTextColor(c.r, c.g, c.b, 1) else r.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1) end
    -- a player the leader moved says so in a word, not only by a tooltip
    r.count:SetText(m.own and L.AS_OWN or "")
    r:SetSelected(m.name == st.pick)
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
    f.title = S.Text(f, 16, S.GOLD, nil, "title")
    f.title:SetPoint("TOPLEFT", S.INSET, -10)
    f.title:SetText(L.AS_TITLE)
    f.close = S.Button(f, 28, 28)
    f.close:SetText("x")
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f.close:SetScript("OnClick", function() ns.SetAssignShown(false) end)
    f.title:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.name = S.Text(f, 12, S.MUTED)
    f.name:SetPoint("TOPLEFT", S.INSET, -34)
    f.name:SetPoint("RIGHT", -S.INSET, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.hint = S.Note(f, 12)
    f.hint:SetPoint("TOPLEFT", S.INSET, -52)
    f.hint:SetPoint("RIGHT", -S.INSET, 0)
    f.hint:SetHeight(44)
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

    f.list = S.List(f, ROW, makeRow, fillRow)
    f.list:SetPoint("TOPLEFT", S.INSET - 4, -100)
    f.list:SetPoint("BOTTOMRIGHT", -8, 46)
    f.list.heightOf = function(it) return it.slot and HEAD or ROW end

    -- the group changed: the suggestion is made again
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", function(self) if self:IsShown() then refill() end end)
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
    local gap = ns.IsBook and ns.IsBook() and ns.ASSIGN_GAP_BOOK or S.GAP
    if ns.AssignFits(win, gap) then
        f:SetPoint("TOPLEFT", win, "TOPRIGHT", gap, 0)
        f:SetPoint("BOTTOMLEFT", win, "BOTTOMRIGHT", gap, 0)
    else
        -- no room beside the window on this screen: it lies over the window's right edge
        f:SetPoint("TOPRIGHT", win, "TOPRIGHT", -S.PAD, -S.PAD)
        f:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -S.PAD, S.PAD)
    end
    if st.boss and st.boss.npc ~= boss.npc then st.pick = nil end
    st.boss = boss
    f.name:SetText(boss.name)
    local slots, n = ns.Assign(boss.npc)
    st.count = n
    local items, here = {}, false
    for _, s in ipairs(slots) do
        items[#items + 1] = { slot = s }
        for _, m in ipairs(s.people) do
            items[#items + 1] = { m = m, at = s }
            if m.name == st.pick then here = true end
        end
    end
    if not here then st.pick = nil end
    f:Show()
    f.list:SetData(items)
    f.post:SetEnabled(n > 0)
    note()
end
ns.ASSIGN_GAP_BOOK = 34

function ns.AssignShown() return shown() end
-- The player opens or closes the panel; the choice is kept.
function ns.SetAssignShown(on)
    if ns.db then ns.db.tacPanel = on and true or false end
    local page = ns.TacticsPage and ns.TacticsPage()
    if on and page and page:IsShown() and page.boss and ns.Tactic(page.boss.npc) then
        ns.FillAssign(page.boss)
    elseif panel then
        panel:Hide()
    end
    if page and page.groups then page.groups:SetShown(not on) end
end
function ns.AssignFrame() return panel end
function ns.AssignState() return st end
