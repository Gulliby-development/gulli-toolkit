-- The "next" panel: what the loop leads to now, which way and how far, what comes after it, and the skills.
-- It shows only while a loop leads the player (and in the hub's Unlock mode), so it has no show switch.
local _, ns = ...
local L, S = ns.L, ns.Skin
local floor = math.floor

local W, PAD = 276, 12
local THEN = 4          -- the stops shown after the next one
local SKILL_H = 28
local TURN_EVERY = 0.05 -- the arrow turns this often
local HEAD_H = 76       -- the next stop and the ones after it
local NEAR = 40         -- yards from which a node that stands there is "near"

local panel, moving

function ns.PlacePanel()
    if not panel then return end
    panel:ClearAllPoints()
    local p = ns.db and ns.db.panelPoint
    if p then panel:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else panel:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 140) end
end

-- How far and which way, from the loop's last look and where the player faces now.
local function aim()
    local yards, turn = ns.NextBearing()
    panel.far:SetText(yards and L.YARDS:format(floor(yards + 0.5)) or "")
    panel.arrow:SetShown(turn ~= nil)
    if turn then panel.arrow:SetRotation(turn) end
end

local function skillRow(i)
    local r = CreateFrame("Frame", nil, panel)
    r:SetSize(W - 2 * PAD, SKILL_H)
    r:SetPoint("TOPLEFT", PAD, -(HEAD_H + 8 + (i - 1) * SKILL_H))
    r.icon = S.IconBox(r, 20)
    r.icon:SetPoint("LEFT", 0, 0)
    r.value = S.Text(r, 12, S.FAINT)
    r.value:SetPoint("TOPRIGHT", 0, -3)
    r.name = S.Text(r, 12, S.MUTED)
    r.name:SetPoint("TOPLEFT", 28, -3)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.bar = S.Progress(r, 5)
    r.bar:SetPoint("BOTTOMLEFT", 28, 4)
    r.bar:SetPoint("BOTTOMRIGHT", 0, 4)
    r.bar:SetWidth(W - 2 * PAD - 28)
    return r
end

local function tipOf(self)
    local stop = self.stop
    if not (GameTooltip and stop) then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    ns.PlaceTip(stop.place, stop, false)
    GameTooltip:Show()
end
local function tipOff() if GameTooltip then GameTooltip:Hide() end end

local function build()
    panel = CreateFrame("Frame", "GulliGatheringNext", UIParent)
    panel:SetSize(W, HEAD_H + 8 + 2 * SKILL_H + 8)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    S.HudPanel(panel)

    panel.icon = CreateFrame("Button", nil, panel)
    panel.icon:SetSize(38, 38)
    panel.icon:SetPoint("TOPLEFT", PAD, -10)
    panel.icon.box = S.IconBox(panel.icon, 38)
    panel.icon.box:SetAllPoints()
    panel.icon:RegisterForClicks("RightButtonUp")
    panel.icon:SetScript("OnClick", function(self) if self.stop then ns.PassStop() end end)
    panel.icon:SetScript("OnEnter", function(self)
        tipOf(self)
        if GameTooltip and self.stop then
            GameTooltip:AddLine(L.TIP_PASS, S.FAINT[1], S.FAINT[2], S.FAINT[3])
            GameTooltip:Show()
        end
    end)
    panel.icon:SetScript("OnLeave", tipOff)

    panel.close = S.Close(panel, function() ns.StopLoop() end)
    panel.close:SetSize(22, 22)
    panel.close:SetPoint("TOPRIGHT", -2, -2)

    panel.arrow = panel:CreateTexture(nil, "ARTWORK")
    panel.arrow:SetTexture(ns.ARROW)
    panel.arrow:SetSize(24, 24)
    panel.arrow:SetPoint("TOPRIGHT", -30, -8)
    panel.arrow:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    panel.far = S.Text(panel, 12, S.TEXT, nil, "bold")
    panel.far:SetPoint("TOP", panel.arrow, "BOTTOM", 0, -2)

    panel.name = S.Text(panel, 14, S.GOLD)
    panel.name:SetPoint("TOPLEFT", panel.icon, "TOPRIGHT", 9, -3)
    panel.name:SetPoint("RIGHT", panel, "RIGHT", -66, 0)
    panel.name:SetJustifyH("LEFT")
    panel.name:SetWordWrap(false)
    panel.line = S.Text(panel, 12, S.MUTED)
    panel.line:SetPoint("TOPLEFT", panel.name, "BOTTOMLEFT", 0, -3)
    panel.line:SetPoint("RIGHT", panel, "RIGHT", -66, 0)
    panel.line:SetJustifyH("LEFT")
    panel.line:SetWordWrap(false)

    panel.after = S.Text(panel, 12, S.MUTED)
    panel.after:SetPoint("TOPLEFT", PAD, -55)
    panel.after:SetText(L.NEXT_THEN)
    panel.thens = {}
    for i = 1, THEN do
        local b = CreateFrame("Frame", nil, panel)
        b:SetSize(20, 20)
        if i == 1 then b:SetPoint("LEFT", panel.after, "RIGHT", 7, 0)
        else b:SetPoint("LEFT", panel.thens[i - 1], "RIGHT", 5, 0) end
        b.box = S.IconBox(b, 20)
        b.box:SetAllPoints()
        b:EnableMouse(true)
        b:SetScript("OnEnter", tipOf)
        b:SetScript("OnLeave", tipOff)
        panel.thens[i] = b
    end
    panel.count = S.Text(panel, 12, S.MUTED)
    panel.count:SetPoint("TOPRIGHT", -PAD, -55)

    panel.rule = S.Divider(panel)
    panel.rule:SetPoint("TOPLEFT", PAD, -HEAD_H - 2)
    panel.rule:SetPoint("TOPRIGHT", -PAD, -HEAD_H - 2)
    panel.rule:SetHeight(1)
    panel.skills = {}

    local since = 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < TURN_EVERY then return end
        since = 0
        if ns.Following() then aim() end
    end)
    S.Mover(panel, { label = L.NEXT_TITLE,
        save = function(p, rp, x, y) if ns.db then ns.db.panelPoint = { p, rp, x, y } end end,
        reset = function() if ns.db then ns.db.panelPoint = nil end; ns.PlacePanel() end })
    panel:Hide()
end

-- What the panel says: icon, name, line, stop (the next one), thens (the stops after it), done, all.
-- Away from the loop's zones it names the zone to go to; without a loop (Unlock mode) an example.
function ns.PanelView()
    local run = ns.Following() and ns.Loop()
    if not run then
        local h = 9
        return { icon = ns.NodeIcon(h), name = ns.NodeName(h), line = ns.BandText("always"), thens = {}, done = 3, all = 10 }
    end
    local done, all = ns.LoopProgress()
    local v = { thens = {}, done = done, all = all }
    local stop = run.next
    if run.away or not run.along then
        v.icon, v.name, v.line = ns.ICON, ns.MapName(run.route.map), L.NEXT_GO
        return v
    elseif not stop then
        v.icon, v.name, v.line = ns.ICON, ns.MapName(run.route.map), L.NEXT_EMPTY
        return v
    end
    local node = stop.place.node
    v.stop, v.icon, v.name = stop, ns.NodeIcon(node), ns.NodeName(node)
    v.live = ns.StopGrows(stop)
    if (run.off or 0) > 60 then v.line = L.NEXT_BACK
    elseif v.live then v.line = (ns.NextBearing() or NEAR + 1) <= NEAR and L.GROWS_NEAR or L.GROWS_NOW
    else v.line = ns.BandText(ns.Band(node)) end
    for _, s in ipairs(ns.StopsAhead(THEN + 1)) do
        if s ~= ns.Loop().next and #v.thens < THEN then v.thens[#v.thens + 1] = s end
    end
    return v
end

-- The skills under it: the kinds the character has.
function ns.PanelSkills()
    local out = {}
    for _, kind in ipairs({ "herb", "ore" }) do
        local s = ns.KindOn(kind) and ns.Skill(kind)
        if s then out[#out + 1] = { kind = kind, name = ns.KindName(kind), rank = s.rank, cap = s.cap } end
    end
    return out
end

function ns.RefreshPanel()
    if not ns.db then return end
    if not ((ns.Following() and not ns.paused) or moving) then
        if panel then panel:SetMoving(false); panel:Hide() end
        return
    end
    if not panel then build() end
    ns.PlacePanel()
    local v = ns.PanelView()
    panel.icon.stop = v.stop
    panel.icon.box:SetIcon(v.icon)
    panel.name:SetText(v.name)
    panel.line:SetText(v.line)
    local c = v.live and S.GOOD or S.MUTED
    panel.line:SetTextColor(c[1], c[2], c[3])
    for i, b in ipairs(panel.thens) do
        local s = v.thens[i]
        b.stop = s
        b:SetShown(s ~= nil)
        if s then b.box:SetIcon(ns.NodeIcon(s.place.node)) end
    end
    panel.after:SetShown(#v.thens > 0)
    panel.count:SetText(L.OF:format(S.Emph(v.done), v.all))
    local skills = ns.PanelSkills()
    for i, s in ipairs(skills) do
        local r = panel.skills[i] or skillRow(i)
        panel.skills[i] = r
        r:Show()
        r.icon:SetIcon(ns.KINDS[s.kind].icon)
        r.name:SetText(s.name)
        r.value:SetText(S.Emph(s.rank) .. " / " .. s.cap)
        r.bar:Set(s.cap > 0 and s.rank / s.cap or 0, S.FILL_EDGE)
    end
    for i = #skills + 1, #panel.skills do panel.skills[i]:Hide() end
    panel.rule:SetShown(#skills > 0)
    panel:SetHeight(HEAD_H + (#skills > 0 and 8 + #skills * SKILL_H + 6 or 4))
    aim()
    panel:Show()
    panel:SetMoving(moving and true or false)
end

-- For the hub's Unlock mode.
function ns.PanelFrame()
    if not panel then build(); ns.PlacePanel() end
    return panel
end
function ns.MovePanel(on)
    moving = on and true or nil
    ns.RefreshPanel()
end
