-- Four tabs. Plan: the Progress Track with its rewards, the goal, and the next steps fastest
-- first. Characters: each saved character with its fastest step. Challenges: every Legacy
-- challenge and how far it is. Settings: what the plan may suggest and the tracker.
-- On screen: a Gulli HUD list of the pinned (or first) steps, and a notice for a new point.
-- Beside the game's Legacy window: the compact window (the short track, five steps, settings).

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, tabs, footer, gameBtn
local compact
local pages = {}
local track, goalText, goalSub, goalBtn, stepList, stepsCard, emptySteps
local charList, chalList, switchRows = nil, nil, {}
local tracker
local detail, detailID, partList, partEmpty, sortTabs
local layoutGuide
local TRACK_W = 520
local GUIDE_STEPS, GUIDE_NOTES = 5, 2
local MAP_ICON = "Interface\\Icons\\INV_Misc_Map_01"
local TIME_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
local LEVEL_ICON = "Interface\\Icons\\Spell_Holy_SurgeOfLight"
local DEFAULT_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local ACTIVITY_ICON = {
    level = "Interface\\Icons\\Spell_Holy_SurgeOfLight", skill = "Interface\\Icons\\INV_Misc_Note_01",
    dungeon = "Interface\\Icons\\INV_Misc_Key_14", raid = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    pvp = "Interface\\Icons\\INV_BannerPVP_02", solo = "Interface\\Icons\\INV_Misc_Map_01",
}

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or ""
end

local function tagColor(s)
    if s.new then return S.Accent() end
    local a = s.ch.activity
    if a == "dungeon" or a == "raid" then return S.WARN end
    if a == "pvp" then return S.BAD end
    return S.GOOD
end

local function stepIcon(s)
    return s.ch.icon or ACTIVITY_ICON[s.ch.kind] or DEFAULT_ICON
end

-- A row of a step list may be a head ({ head = text }): the "more ideas" line between the plan
-- to the goal and the other steps. It hides the row's parts and shows only its text.
local HEAD_H = 24
local function headHeight(item) return item and item.head and HEAD_H or nil end
local function setHead(r, item)
    local t = rawget(r, "headText")
    if not t then
        t = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
        t:SetPoint("LEFT", 6, -2)
        t:SetPoint("RIGHT", -6, -2)
        t:SetWordWrap(false)
        rawset(r, "headText", t)
    end
    local head = item.head ~= nil
    t:SetShown(head)
    for _, k in ipairs({ "click", "icon", "helper", "game", "pin", "eta", "etaSub", "name", "tag", "sub", "bar" }) do
        local part = rawget(r, k)
        if part and part.SetShown then part:SetShown(not head) end
    end
    if head then
        t:SetText(S.Upper(item.head))
        r.step = nil
        S.Fill(r, S.CLEAR)
    end
    return head
end

-- The plan's steps and, under a head, more ideas beside them.
local function withIdeas(plan, ideas)
    if #ideas == 0 then return plan end
    local out = {}
    for _, s in ipairs(plan) do out[#out + 1] = s end
    out[#out + 1] = { head = L.IDEAS }
    for _, s in ipairs(ideas) do out[#out + 1] = s end
    return out
end

-- The Progress Track ------------------------------------------------------------------------

local function buildTrack(parent)
    local c = S.Card(parent, L.TRACK, nil, "Interface\\AddOns\\Gulli-Legacy\\icon")
    c.bar = S.Progress(c.body, 8)
    c.bar:SetPoint("TOPLEFT", 0, -26)
    c.bar:SetWidth(TRACK_W)
    c.marks = {}
    for i in ipairs(ns.REWARDS) do
        local m = CreateFrame("Frame", nil, c.body)
        m:SetSize(30, 30)
        m.icon = S.IconBox(m, 22)
        m.icon:SetPoint("TOP", 0, 0)
        m.level = S.Text(m, 12, S.MUTED)
        m.level:SetPoint("TOP", m.icon, "BOTTOM", 0, -14)
        m:EnableMouse(true)
        m:SetScript("OnEnter", function(self)
            if not GameTooltip or not self.reward then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.reward.name or "")
            GameTooltip:AddLine(L.REWARD_AT:format(self.reward.level), S.MUTED[1], S.MUTED[2], S.MUTED[3])
            GameTooltip:Show()
        end)
        m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c.marks[i] = m
    end
    c.next = S.Text(c.body, 12)
    c.next:SetPoint("TOPLEFT", TRACK_W + 24, 2)
    c.next:SetPoint("RIGHT", 0, 0)
    c.next:SetWordWrap(false)
    c.spent = S.Text(c.body, 12, S.MUTED)
    c.spent:SetPoint("TOPLEFT", c.next, "BOTTOMLEFT", 0, -6)
    c.spent:SetPoint("RIGHT", 0, 0)
    c.spent:SetWordWrap(false)
    c.avail = S.Text(c.body, 12, S.MUTED)
    c.avail:SetPoint("TOPLEFT", c.spent, "BOTTOMLEFT", 0, -4)
    c.avail:SetPoint("RIGHT", 0, 0)
    c.avail:SetWordWrap(false)
    return c
end

local function fillTrack(p)
    local rewards = ns.Rewards(p.earned)
    local top = ns.REWARDS[#ns.REWARDS]
    track:SetTitle(L.TRACK, L.EARNED_OF:format(p.earned, ns.TOTAL))
    track.bar:Set(p.earned / top)
    local nextR
    for i, r in ipairs(rewards) do
        local m = track.marks[i]
        m.reward = r
        m:ClearAllPoints()
        m:SetPoint("TOP", track.body, "TOPLEFT", math.floor(TRACK_W * r.level / top) - (i == #rewards and 12 or 0), 0)
        m.icon:SetIcon(r.icon)
        m.icon.tex:SetDesaturated(not r.got)
        m.icon:SetAlpha(r.got and 1 or 0.75)
        if not r.got and not nextR then nextR = r end
        m.level:SetText(r.level)
        local c = r.got and S.GOOD or (r == nextR and S.GOLD or S.MUTED)
        m.level:SetTextColor(c[1], c[2], c[3], 1)
        S.SetBorder(m.icon, r.got and S.GOOD or (r == nextR and S.GOLD or S.BORDER))
    end
    track.next:SetText(nextR and L.TO_REWARD:format(nextR.level - p.earned, nextR.name) or L.ALL_REWARDS)
    track.spent:SetText(p.spent and L.SPENT:format(p.spent, ns.MAX_SPEND) or L.SPENT_UNKNOWN)
    if p.avail and p.avail > 0 then
        track.avail:SetText(S.Hex(S.GOOD) .. L.AVAIL:format(p.avail) .. "|r")
    else
        track.avail:SetText("")
    end
end

-- Steps -------------------------------------------------------------------------------------

local function makeStep(r)
    -- A click on the row (outside its buttons) shows how to do the step.
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self) ns.ShowDetail(self:GetParent().step.ch.id) end)
    r.icon = S.IconBox(r, 34)
    r.icon:SetPoint("LEFT", 4, 0)
    r.helper = S.Button(r, 108, 26)
    r.helper:SetPoint("RIGHT", -6, 0)
    r.helper:SetScript("OnClick", function(self) ns.OpenHelper(self:GetParent().helperKey or nil) end)
    r.game = S.Ghost(S.FitButton(r, L.IN_GAME, 26, 64))
    r.game:SetPoint("RIGHT", r.helper, "LEFT", -4, 0)
    r.game:SetScript("OnClick", function(self) ns.ToGame(self:GetParent().step.ch.id) end)
    r.pin = S.FitButton(r, L.PIN, 26, 64)
    r.pin:SetPoint("RIGHT", r.game, "LEFT", -4, 0)
    r.pin:SetScript("OnClick", function(self) ns.Pin(self:GetParent().step.ch.id) end)
    r.eta = S.Text(r, 13)
    r.eta:SetPoint("TOPRIGHT", r.pin, "TOPLEFT", -12, 2)
    r.eta:SetJustifyH("RIGHT")
    r.eta:SetWidth(90)
    r.etaSub = S.Text(r, 12, S.FAINT)
    r.etaSub:SetPoint("TOPRIGHT", r.eta, "BOTTOMRIGHT", 0, -3)
    r.etaSub:SetJustifyH("RIGHT")
    r.etaSub:SetWidth(110)
    r.etaSub:SetWordWrap(false)
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0)
    r.name:SetWordWrap(false)
    r.tag = S.Badge(r)
    r.tag:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r.eta, "LEFT", -12, 0)
    r.sub:SetWordWrap(false)
    r.bar = S.Progress(r, 4)
    r.bar:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
    r.bar:SetPoint("RIGHT", r.eta, "LEFT", -12, 0)
    local lvl = (tonumber((r:GetFrameLevel())) or 0) + 3
    for _, b in ipairs({ r.helper, r.game, r.pin }) do b:SetFrameLevel(lvl) end
end

-- A pin button in its pinned or normal look.
local function paintPin(b, pinned)
    b:SetText(pinned and L.UNPIN or L.PIN)
    if pinned then
        S.Primary(b)
    elseif b.kind ~= "normal" then
        b.kind = "normal"
        b.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
        b.text:SetShadowColor(0, 0, 0, 1)
        b:GetScript("OnLeave")(b)
    end
end

-- The helper button of a step: the other module that helps, with its icon.
local function paintHelper(b, s)
    local helper = s and ns.Helper(s)
    b.helperKey = helper or false
    b:SetShown(helper ~= nil)
    if helper then
        local mods = GulliToolkit and GulliToolkit.modules
        local info = mods and mods[helper]
        b:SetText(L["HELP_" .. helper])
        if info and info.icon then S.SetButtonIcon(b, info.icon, 14) end
    end
end

-- How far a step is: the levels or skill of its character, else the open parts.
local function stepFraction(s)
    if s.from and s.to and s.to > 0 then return (s.new and 0 or s.from) / s.to end
    return 1 - s.ch.open / math.max(1, s.ch.total)
end

local function fillStep(r, s)
    if setHead(r, s) then return end
    r.step = s
    r.icon:SetIcon(stepIcon(s))
    r.name:SetText(s.ch.name)
    r.name:SetWidth(math.min(300, math.max(60, (tonumber(r.name:GetStringWidth()) or 0) + 4)))
    r.tag:Set(ns.Tag(s), tagColor(s))
    r.sub:SetText(ns.Detail(s))
    r.bar:Set(stepFraction(s), S.Accent())
    r.eta:SetText(s.eta and ("~" .. ns.Span(s.eta)) or ns.Span(nil))
    r.etaSub:SetText(s.new and L.ETA_NEW or (not s.me and s.char) and (classColor(s.char.class) .. (s.char.name or "") .. "|r")
        or (s.others and s.others > 0) and L.ETA_OTHERS:format(s.others) or "")
    paintPin(r.pin, ns.db.pins[s.ch.id])
    paintHelper(r.helper, s)
    r.helperKey = r.helper.helperKey
end

-- Characters --------------------------------------------------------------------------------

local function makeChar(r)
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", 10, -7)
    r.name:SetWidth(170)
    r.name:SetWordWrap(false)
    r.points = S.Text(r, 12, S.FAINT)
    r.points:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.points:SetWidth(170)
    r.points:SetWordWrap(false)
    r.profs = S.Text(r, 12, S.MUTED)
    r.profs:SetPoint("LEFT", 190, 0)
    r.profs:SetWidth(200)
    r.profs:SetWordWrap(false)
    r.forget = S.Ghost(S.FitButton(r, L.FORGET, 26, 64))
    r.forget:SetPoint("RIGHT", -6, 0)
    r.forget:SetScript("OnClick", function(self) ns.Forget(self:GetParent().entry.key) end)
    r.best = S.Text(r, 12)
    r.best:SetPoint("TOPLEFT", 400, -7)
    r.best:SetPoint("RIGHT", r.forget, "LEFT", -10, 0)
    r.best:SetWordWrap(false)
    r.bestSub = S.Text(r, 12, S.MUTED)
    r.bestSub:SetPoint("TOPLEFT", r.best, "BOTTOMLEFT", 0, -3)
    r.bestSub:SetPoint("RIGHT", r.forget, "LEFT", -10, 0)
    r.bestSub:SetWordWrap(false)
end

local function fillChar(r, e)
    r.entry = e
    local c = e.char
    r.name:SetText(classColor(c.class) .. (c.name or "?") .. "|r  " .. S.Hex(S.LevelColor(c.level or 1)) .. (c.level or "?") .. "|r"
        .. (e.me and ("  " .. S.Hex(S.FAINT) .. L.YOU .. "|r") or ""))
    r.points:SetText(c.spent and L.SPENT:format(c.spent, ns.MAX_SPEND) or "")
    local profs = {}
    for id, rank in pairs(c.skills or {}) do
        if ns.PRIMARY[id] then profs[#profs + 1] = ns.SkillName(id) .. " " .. rank end
    end
    table.sort(profs)
    r.profs:SetText(#profs > 0 and table.concat(profs, ", ") or S.Hex(S.FAINT) .. L.NO_PROFS .. "|r")
    local best = ns.BestFor(e.key)
    if best then
        r.best:SetText(best.ch.name .. "  " .. S.Hex(S.FAINT) .. "~" .. ns.Span(best.eta) .. "|r")
        r.bestSub:SetText(ns.Detail(best))
    else
        r.best:SetText(S.Hex(S.FAINT) .. L.NOTHING .. "|r")
        r.bestSub:SetText("")
    end
    r.forget:SetShown(not e.me)
end

-- Challenges --------------------------------------------------------------------------------

local function makeChal(r)
    r.icon = S.IconBox(r, 24)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.name:SetWidth(330)
    r.name:SetWordWrap(false)
    r.tag = S.Badge(r)
    r.tag:SetPoint("LEFT", 380, 0)
    r.state = S.Text(r, 12)
    r.state:SetPoint("RIGHT", -10, 0)
    r.state:SetJustifyH("RIGHT")
    r.state:SetWidth(120)
    r.bar = S.Progress(r, 4)
    r.bar:SetPoint("LEFT", 480, 0)
    r.bar:SetPoint("RIGHT", r.state, "LEFT", -12, 0)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self) ns.ShowDetail(self:GetParent().ch.id) end)
end

local KIND_TAG = { level = "TAG_LEVEL", skill = "TAG_SKILL", dungeon = "TAG_GROUP", raid = "TAG_RAID",
                   pvp = "TAG_PVP", solo = "TAG_SOLO" }

local function fillChal(r, ch)
    r.ch = ch
    r.icon:SetIcon(ch.icon or ACTIVITY_ICON[ch.kind] or DEFAULT_ICON)
    r.icon.tex:SetDesaturated(ch.done)
    r.name:SetText(ch.name)
    local c = ch.done and S.MUTED or S.TEXT
    r.name:SetTextColor(c[1], c[2], c[3], 1)
    r.tag:Set(L[KIND_TAG[ch.kind] or "TAG_SOLO"], ch.done and S.FAINT or S.MUTED)
    if ch.done then
        r.state:SetText(S.Hex(S.GOOD) .. L.DONE .. "|r")
        r.bar:Set(1, S.GOOD)
    else
        local off = not ns.Allowed(ch)
        r.state:SetText((off and (S.Hex(S.FAINT) .. L.OFF .. "  |r") or "") .. (ch.total - ch.open) .. "/" .. ch.total)
        r.bar:Set(1 - ch.open / math.max(1, ch.total), S.Accent())
    end
end

local ORDER = { level = 1, skill = 2, dungeon = 3, raid = 4, solo = 5, pvp = 6 }
ns.SORTS = { "progress", "kind", "name" }
local function share(ch) return ch.done and 1 or (ch.total - ch.open) / math.max(1, ch.total) end
local function byKind(a, b)
    local oa, ob = ORDER[a.kind] or 9, ORDER[b.kind] or 9
    if oa ~= ob then return oa < ob end
    return a.id < b.id
end
local SORT = {
    -- Done first, then the most finished: what is closest to a point comes right after.
    progress = function(a, b)
        local sa, sb = share(a), share(b)
        if sa ~= sb then return sa > sb end
        return byKind(a, b)
    end,
    kind = function(a, b)
        if a.done ~= b.done then return not a.done end
        return byKind(a, b)
    end,
    name = function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end,
}
function ns.Challenges()
    local out = {}
    for _, ch in ipairs(ns.list or {}) do out[#out + 1] = ch end
    table.sort(out, SORT[ns.db.sort] or SORT.progress)
    return out
end
local challenges = ns.Challenges

-- The detail page ---------------------------------------------------------------------------

local EXPLORE_TIP_MAX = 30

local function makePart(r)
    r.icon = S.IconBox(r, 22)
    r.icon:SetPoint("LEFT", 4, 0)
    r.count = S.Text(r, 12, S.MUTED)
    r.count:SetPoint("TOPRIGHT", -8, -7)
    r.count:SetJustifyH("RIGHT")
    r.count:SetWidth(70)
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 3)
    r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r.name:SetWordWrap(false)
    r.lvl = S.Text(r, 12, S.MUTED)
    r.lvl:SetPoint("BOTTOMRIGHT", -8, 7)
    r.lvl:SetJustifyH("RIGHT")
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r.lvl, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        local part = self.part
        if not GameTooltip or not part or #part.left == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(part.text)
        local spots = ns.ExploreHas(part.id) and ns.ExploreSpots(part.id)
        if spots and #spots > 0 then
            -- every dark area with where to stand (map percent of the zone)
            local any = false
            for i, s in ipairs(spots) do
                if i > EXPLORE_TIP_MAX then
                    GameTooltip:AddLine(L.EXPLORE_MORE:format(#spots - EXPLORE_TIP_MAX), S.FAINT[1], S.FAINT[2], S.FAINT[3])
                    break
                end
                local at = ns.ExploreCoords(s)
                any = any or at ~= nil
                GameTooltip:AddDoubleLine(s.name, at or L.EXPLORE_INSIDE, S.MUTED[1], S.MUTED[2], S.MUTED[3],
                    S.TEXT[1], S.TEXT[2], S.TEXT[3])
            end
            if any then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(ns.ExploreLeads(part.id) and L.EXPLORE_CLICK_STOP or L.EXPLORE_CLICK,
                    S.GOOD[1], S.GOOD[2], S.GOOD[3], true)
            end
        else
            for _, t in ipairs(part.left) do GameTooltip:AddLine(t, S.MUTED[1], S.MUTED[2], S.MUTED[3]) end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- A click on a zone leads to its nearest dark area; again stops.
    r:SetScript("OnMouseUp", function(self)
        local part = self.part
        if not part or part.done or not ns.ExploreHas(part.id) then return end
        if ns.ExploreLeads(part.id) then ns.ExploreStop() else ns.ExploreLead(part.id) end
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
end

local function fillPart(r, part)
    r.part = part
    local ch = detailID and ns.byID and ns.byID[detailID]
    r.icon:SetIcon(part.icon or (part.type == 8 and MAP_ICON) or (ch and ch.icon) or MAP_ICON)
    if r.icon.tex and r.icon.tex.SetDesaturated then r.icon.tex:SetDesaturated(part.done) end
    r.icon:SetAlpha(part.done and 0.55 or 1)
    r.name:SetText(part.text)
    if part.minLevel then
        local mine = UnitLevel and UnitLevel("player")
        local range = part.maxLevel and part.maxLevel ~= part.minLevel and (part.minLevel .. "-" .. part.maxLevel)
            or tostring(part.minLevel)
        local c = part.done and S.FAINT or S.LevelColor(part.minLevel, mine)
        r.lvl:SetText(S.Hex(c) .. L.LEVEL_RANGE:format(range) .. "|r")
    else
        r.lvl:SetText("")
    end
    local c = part.done and S.MUTED or S.TEXT
    r.name:SetTextColor(c[1], c[2], c[3], 1)
    if part.total then
        local col = part.done and S.GOOD or S.MUTED
        r.count:SetText(S.Hex(col) .. L.PARTS_N:format(part.got or 0, part.total) .. "|r")
    else
        r.count:SetText(part.done and (S.Hex(S.GOOD) .. L.DONE .. "|r") or "")
    end
    local lead = not part.done and ns.ExploreLeads(part.id) and ns.explore
    if lead then
        r.sub:SetText(S.Hex(S.GOLD) .. L.EXPLORE_NOW:format(lead.name, ns.ExploreCoords(lead)) .. "|r")
    else
        r.sub:SetText(#part.left > 0 and L.LEFT_N:format(table.concat(part.left, ", "))
            or part.whole and L.WHOLE_PART or "")
    end
end

local function buildDetail(p)
    local d = {}
    d.head = S.Card(p)
    d.head:SetPoint("TOPLEFT")
    d.head:SetPoint("TOPRIGHT")
    d.head:SetHeight(72)
    local hb = d.head.body
    d.icon = S.IconBox(hb, 40)
    d.icon:SetPoint("LEFT", 0, 0)
    d.back = S.FitButton(hb, L.BACK, 30, 80)
    d.back:SetPoint("RIGHT", 0, 0)
    d.back:SetScript("OnClick", function() ns.ShowTab(d.from or 1) end)
    d.game = S.Ghost(S.FitButton(hb, L.IN_GAME, 30, 80))
    d.game:SetPoint("RIGHT", d.back, "LEFT", -6, 0)
    d.game:SetScript("OnClick", function() if detailID then ns.ToGame(detailID) end end)
    d.pin = S.FitButton(hb, L.PIN, 30, 70)
    d.pin:SetPoint("RIGHT", d.game, "LEFT", -6, 0)
    d.pin:SetScript("OnClick", function() if detailID then ns.Pin(detailID) end end)
    d.helper = S.Button(hb, 118, 30)
    d.helper:SetPoint("RIGHT", d.pin, "LEFT", -6, 0)
    d.helper:SetScript("OnClick", function(self) ns.OpenHelper(self.helperKey or nil) end)
    d.name = S.Text(hb, 15)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 12, -2)
    d.name:SetPoint("RIGHT", d.helper, "LEFT", -12, 0)
    d.name:SetWordWrap(false)
    d.sub = S.Text(hb, 12, S.MUTED)
    d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -6)
    d.sub:SetPoint("RIGHT", d.helper, "LEFT", -12, 0)
    d.sub:SetWordWrap(false)

    -- Left: how to do it.
    d.how = S.Card(p, L.HOW)
    d.how:SetPoint("TOPLEFT", d.head, "BOTTOMLEFT", 0, -S.GAP)
    d.how:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -S.GAP / 2, 0)
    local body = d.how.body
    d.desc = S.Text(body, 12, S.TEXT)
    d.desc:SetPoint("TOPLEFT", 0, 0)
    d.desc:SetPoint("RIGHT", 0, 0)
    d.desc:SetJustifyH("LEFT")
    d.desc:SetWordWrap(true)
    -- The steps: a raised block each, with its number on an accent disc.
    d.steps = {}
    for i = 1, GUIDE_STEPS do
        local b = CreateFrame("Frame", nil, body)
        S.Box(b, S.RAISED, S.EDGE, S.R_MD)
        b.disc = S.Circle(b, 20, S.Accent(), "ARTWORK")
        b.disc:SetPoint("TOPLEFT", 8, -7)
        b.num = S.Text(b, 12, S.BG)
        b.num:SetPoint("CENTER", b.disc, "CENTER", 0, 0)
        b.num:SetText(tostring(i))
        b.text = S.Text(b, 12, S.TEXT)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(true)
        d.steps[i] = b
    end
    -- The notes under them: the level needed first and the time, each with its icon.
    d.notes = {}
    for i = 1, GUIDE_NOTES do
        local n = CreateFrame("Frame", nil, body)
        n.icon = S.IconBox(n, 18)
        n.icon:SetPoint("TOPLEFT", 0, 0)
        n.text = S.Text(n, 12, S.MUTED)
        n.text:SetPoint("TOPLEFT", n.icon, "TOPRIGHT", 8, -2)
        n.text:SetJustifyH("LEFT")
        n.text:SetWordWrap(true)
        d.notes[i] = n
    end
    -- Right: what is left, part by part, and under it the Wowhead link to copy.
    d.left = S.Card(p, L.WHAT_LEFT, "")
    d.left:SetPoint("TOPLEFT", d.head, "BOTTOM", S.GAP / 2, -S.GAP)
    d.left:SetPoint("BOTTOMRIGHT")
    body = d.left.body
    d.url = S.Edit(body, 200, 28)
    d.url:SetPoint("BOTTOMLEFT", 0, 0)
    d.url:SetPoint("BOTTOMRIGHT", 0, 0)
    d.url:SetJustifyH("LEFT")
    S.SetFont(d.url, 12)
    -- The text stays the link: a key press puts it back, a focus selects it for Ctrl+C.
    d.url:SetScript("OnTextChanged", function(self, user)
        if user and self.link and self:GetText() ~= self.link then self:SetText(self.link); self:HighlightText() end
    end)
    d.url:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    d.urlHint = S.Text(body, 12, S.FAINT)
    d.urlHint:SetPoint("BOTTOMLEFT", d.url, "TOPLEFT", 0, 6)
    d.urlHint:SetPoint("RIGHT", 0, 0)
    d.urlHint:SetJustifyH("LEFT")
    d.urlHint:SetWordWrap(true)
    d.urlHint:SetText(L.WOWHEAD_D)
    d.urlTitle = S.Text(body, 12, S.TEXT)
    d.urlTitle:SetPoint("BOTTOMLEFT", d.urlHint, "TOPLEFT", 0, 4)
    d.urlTitle:SetText(L.WOWHEAD)

    partList = S.List(body, 40, makePart, fillPart)
    partList:SetPoint("TOPLEFT")
    partList:SetPoint("RIGHT", -10, 0)
    partList:SetPoint("BOTTOM", d.urlTitle, "TOP", 0, 10)
    partEmpty = S.Empty(d.left.body)
    return d
end

local function stepOf(id)
    for _, s in ipairs((ns.Steps())) do if s.ch.id == id then return s end end
end

local function height(t, fallback)
    return tonumber((t:GetStringHeight())) or fallback
end

-- Lays the step blocks and notes out from the top; the text widths are set by hand, so the
-- heights are known before the frame is drawn.
layoutGuide = function(d, ch, step)
    local body = d.how.body
    local w = tonumber((body:GetWidth())) or 0
    if w < 100 then w = 380 end
    local steps, _, notes = ns.Guide(ch, step)
    if ch.done then steps = {} end
    local y = ch.desc and -(height(d.desc, 14) + 10) or 0
    local numbered = #steps > 1
    for i, b in ipairs(d.steps) do
        local text = steps[i]
        b:SetShown(text ~= nil)
        if text then
            b.disc:SetShown(numbered)
            b.num:SetShown(numbered)
            local left = numbered and 36 or 10
            b.text:ClearAllPoints()
            b.text:SetPoint("TOPLEFT", left, -9)
            b.text:SetWidth(w - left - 10)
            b.text:SetText(text)
            local h = math.max(height(b.text, 14) + 18, 34)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
            b:SetPoint("RIGHT", body, "RIGHT", 0, 0)
            b:SetHeight(h)
            y = y - h - 6
        end
    end
    y = y - 4
    for i, n in ipairs(d.notes) do
        local text = notes and notes[i]
        n:SetShown(text ~= nil)
        if text then
            local first = step and step.needLevel and i == 1 and #notes > 1
            n.icon:SetIcon(first and LEVEL_ICON or TIME_ICON)
            n.text:SetWidth(w - 26)
            n.text:SetText(text)
            local c = first and S.WARN or S.TIME
            n.text:SetTextColor(c[1], c[2], c[3], 1)
            local h = math.max(height(n.text, 12) + 4, 20)
            n:ClearAllPoints()
            n:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
            n:SetPoint("RIGHT", body, "RIGHT", 0, 0)
            n:SetHeight(h)
            y = y - h - 4
        end
    end
end

local function fillDetail()
    local ch = detailID and ns.byID and ns.byID[detailID]
    if not ch then return end
    local d = detail
    local step = stepOf(ch.id)
    d.icon:SetIcon(ch.icon or ACTIVITY_ICON[ch.kind] or DEFAULT_ICON)
    d.name:SetText(ch.name)
    local state = ch.done and (S.Hex(S.GOOD) .. L.DONE .. "|r")
        or L.PARTS_N:format(ch.total - ch.open, ch.total)
    local tag = L[KIND_TAG[ch.kind] or "TAG_SOLO"]
    d.sub:SetText(tag .. S.DOT .. state
        .. (step and step.eta and (S.DOT .. "~" .. ns.Span(step.eta)) or ""))
    paintPin(d.pin, ns.db.pins[ch.id])
    d.pin:SetShown(not ch.done)
    paintHelper(d.helper, step)
    d.desc:SetText(ch.desc or "")
    d.desc:SetShown(ch.desc ~= nil)
    layoutGuide(d, ch, step)
    d.url.link = ns.WowheadURL(ch)
    d.url:SetText(d.url.link)
    d.url:SetCursorPosition(0)
    local parts = ns.Parts(ch)
    local done = 0
    for _, x in ipairs(parts) do if x.done then done = done + 1 end end
    d.left:SetTitle(L.WHAT_LEFT, #parts > 0 and L.PARTS_N:format(done, #parts) or "")
    partList:SetData(parts)
    partEmpty:SetShown(#parts == 0)
    partEmpty:Set(L.ALL_DONE_PARTS, "")
end

-- Shows how to do one challenge (from a step or the Challenges list); Back returns to the tab.
function ns.ShowDetail(id)
    ns.Window()
    if not (ns.byID and ns.byID[id]) then return end
    detail.from = detailID and detail.from or tabs.selected
    detailID = id
    for j, p in ipairs(pages) do p:SetShown(j == #pages) end
    fillDetail()
end
function ns.DetailID() return detailID end

-- The tracker -------------------------------------------------------------------------------

local function placeTracker()
    tracker:ClearAllPoints()
    local p = ns.db.point
    if p then tracker:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else tracker:SetPoint("RIGHT", -60, 120) end
end

local function buildTracker()
    tracker = S.HudList("GulliLegacyTracker", 380, 4)
    tracker:SetFrameStrata("MEDIUM")
    tracker:SetScript("OnClick", function() ns.Toggle() end)
    S.Mover(tracker, { label = L.TITLE, save = function(point, rel, x, y) ns.db.point = { point, rel, x, y } end,
        reset = function() ns.db.point = nil; placeTracker() end })
end

function ns.TrackerFrame() return tracker end

function ns.Tracker(steps, p)
    local d = ns.db
    if not d then return end
    -- In the hub's Unlock mode the tracker shows even when it is off, to be placed.
    local moving = ns.moving
    if (not d.tracker or ns.paused or not ns.list or #ns.list == 0) and not moving then
        if tracker then tracker:SetMoving(false); tracker:Hide() end
        return
    end
    if not tracker then buildTracker() end
    placeTracker()
    tracker:SetAlpha(moving and 1 or (d.alpha or 80) / 100)
    tracker:SetMoving(moving and not (InCombatLockdown and InCombatLockdown()))
    local list, pinned = ns.Tracked(steps or {})
    local rows = {}
    for i, s in ipairs(list) do
        if i > 4 then break end
        rows[i] = { tag = ns.Tag(s), tagColor = tagColor(s), text = s.ch.name .. "  " .. S.Hex(S.MUTED) .. ns.Detail(s) .. "|r",
                    right = s.eta and ("~" .. ns.Span(s.eta)) or "" }
    end
    tracker:SetRows(rows, L.TRACKER_EMPTY)
    local r = p and ns.NextReward(p.earned)
    tracker.title:SetText(L.TITLE .. "  " .. S.Hex(S.MUTED) .. (p and p.earned or 0) .. "/" .. ns.TOTAL .. "|r")
    tracker.right:SetText(r and L.TO_REWARD_SHORT:format(r.level - p.earned) or (pinned and L.PINNED or ""))
    tracker:Show()
end

-- A new point.
function ns.Announce(title, name, text, icon)
    return S.Toast({ key = "earned", icon = icon or "Interface\\AddOns\\Gulli-Legacy\\icon", kind = "good",
        title = title .. ": " .. name, text = text, seconds = 12 })
end

-- The window --------------------------------------------------------------------------------

-- Whether anything of ours is on the screen now: a window or the tracker.
function ns.Shown()
    return (ns.db.tracker or ns.moving or frame and frame:IsVisible() or compact and compact:IsVisible()) and true or false
end

function ns.Refresh()
    if ns.paused or not ns.Shown() then ns.Tracker(); return end
    local steps, hidden = ns.Steps()
    local p = ns.Points()
    ns.Tracker(steps, p)
    if compact and compact:IsShown() then compact.Fill(steps, p, hidden) end
    if not frame or not frame:IsShown() then return end
    local ready = ns.list and #ns.list > 0
    local page = tabs.selected
    if detailID then
        fillDetail()
    elseif page == 1 then
        fillTrack(p)
        local plan, need, total = ns.GoalPlan(steps, p.earned)
        local goal = tonumber(ns.db.goal) or 0
        if goal > 0 then
            local r
            for _, x in ipairs(ns.Rewards(p.earned)) do if x.level == goal then r = x end end
            goalText:SetText(L.GOAL:format(goal, r and r.name or ""))
            if need == 0 then goalSub:SetText(S.Hex(S.GOOD) .. L.GOAL_DONE .. "|r")
            else goalSub:SetText(L.GOAL_LEFT:format(need, #plan, ns.Span(total))) end
            stepsCard:SetTitle(L.GOAL_STEPS, L.BY_TIME)
            -- the plan reaches the goal; more ideas under it let the player pick what suits
            stepList:SetData(need > 0 and withIdeas(plan, ns.Ideas(steps, plan, ns.IDEAS_FULL)) or {})
        else
            goalText:SetText(L.NO_GOAL)
            goalSub:SetText(L.NO_GOAL_D)
            stepsCard:SetTitle(L.NEXT_STEPS, L.BY_TIME)
            stepList:SetData(steps)
        end
        emptySteps:SetShown(#steps == 0)
        if not ready then emptySteps:Set(L.LOADING, L.LOADING_D)
        else emptySteps:Set(L.NO_STEPS, hidden > 0 and L.NO_STEPS_HIDDEN or L.NO_STEPS_D) end
    elseif page == 2 then
        charList:SetData(ns.Chars())
    elseif page == 3 then
        for i, k in ipairs(ns.SORTS) do if k == (ns.db.sort or "progress") then sortTabs:Select(i, true) end end
        chalList:SetData(challenges())
    else
        for _, g in ipairs(switchRows) do g:Refresh() end
    end
    footer:SetStatus(not ready and L.LOADING or hidden > 0 and L.HIDDEN:format(hidden) or "")
end

local function page(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    p:SetPoint("BOTTOMRIGHT")
    p:Hide()
    pages[#pages + 1] = p
    return p
end

local function showTab(i)
    detailID = nil
    for j, p in ipairs(pages) do p:SetShown(j == i) end
    ns.Refresh()
end

-- Opens a tab: 1 plan, 2 characters, 3 challenges, 4 settings.
function ns.ShowTab(i)
    ns.Window()
    tabs:Select(i)
end

local function build()
    frame = S.Window("GulliLegacyFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    footer = S.Footer(frame)
    gameBtn = footer:Add(S.FitButton(frame, L.OPEN_GAME, 30, 120))
    gameBtn:SetScript("OnClick", function() ns.ToGame() end)
    local body = frame.body
    tabs = S.PageTabs(body, { L.TAB_PLAN, L.TAB_CHARS, L.TAB_ALL, L.TAB_SETTINGS }, nil, showTab, nil,
        { S.TAB.overview, S.TAB.char, S.TAB.list, S.TAB.settings })

    -- Plan
    local p1 = page(body)
    local st = S.Stack(p1)
    track = buildTrack(p1)
    st:Add(track, 104)
    local goal = S.Card(p1)
    st:Add(goal, 56)
    goalBtn = S.FitButton(goal.body, L.CHANGE_GOAL, 30, 110)
    goalBtn:SetPoint("RIGHT", 0, 0)
    goalBtn:SetScript("OnClick", function() ns.SetGoal(ns.NextGoal()) end)
    goalText = S.Text(goal.body, 12)
    goalText:SetPoint("TOPLEFT", 0, 0)
    goalText:SetPoint("RIGHT", goalBtn, "LEFT", -12, 0)
    goalText:SetWordWrap(false)
    goalSub = S.Text(goal.body, 12, S.MUTED)
    goalSub:SetPoint("TOPLEFT", goalText, "BOTTOMLEFT", 0, -4)
    goalSub:SetPoint("RIGHT", goalBtn, "LEFT", -12, 0)
    goalSub:SetWordWrap(false)
    stepsCard = S.Card(p1, L.NEXT_STEPS, L.BY_TIME)
    stepsCard:SetPoint("TOPLEFT", 0, -st.y)
    stepsCard:SetPoint("BOTTOMRIGHT")
    stepList = S.List(stepsCard.body, 48, makeStep, fillStep)
    rawset(stepList, "heightOf", function(item) return headHeight(item) or 48 end)
    stepList:SetPoint("TOPLEFT")
    stepList:SetPoint("BOTTOMRIGHT", -10, 0)
    emptySteps = S.Empty(stepsCard.body)

    -- Characters
    local p2 = page(body)
    local cc = S.Card(p2, L.CHARS, L.CHARS_HINT)
    cc:SetPoint("TOPLEFT")
    cc:SetPoint("BOTTOMRIGHT")
    charList = S.List(cc.body, 44, makeChar, fillChar)
    charList:SetPoint("TOPLEFT")
    charList:SetPoint("BOTTOMRIGHT", -10, 0)

    -- Challenges
    local p3 = page(body)
    local ac = S.Card(p3, L.ALL)
    ac:SetPoint("TOPLEFT")
    ac:SetPoint("BOTTOMRIGHT")
    local sortLabels = {}
    for i, k in ipairs(ns.SORTS) do sortLabels[i] = L["SORT_" .. k:upper()] end
    sortTabs = S.Tabs(ac, sortLabels, 92, function(i) ns.SetPref("sort", ns.SORTS[i]) end, 26)
    sortTabs.frame:ClearAllPoints()
    sortTabs.frame:SetPoint("TOPRIGHT", -S.INSET, -6)
    local hint = S.Text(ac, 12, S.MUTED)
    hint:SetPoint("RIGHT", sortTabs.frame, "LEFT", -10, 0)
    hint:SetText(L.ALL_HINT)
    chalList = S.List(ac.body, 34, makeChal, fillChal)
    chalList:SetPoint("TOPLEFT")
    chalList:SetPoint("BOTTOMRIGHT", -10, 0)

    -- Settings
    local p4 = page(body)
    local function rows(list)
        local out = {}
        for _, o in ipairs(list) do
            local key = o[1]
            out[#out + 1] = { o[2], o[3], function() return ns.db[key] == true end, function(v) ns.SetPref(key, v) end,
                              icon = ns.OPT_ICON[key] }
        end
        return out
    end
    local suggest = rows({ { "dungeon", L.OPT_DUNGEON, L.OPT_DUNGEON_D }, { "raid", L.OPT_RAID, L.OPT_RAID_D },
                           { "pvp", L.OPT_PVP, L.OPT_PVP_D }, { "alts", L.OPT_ALTS, L.OPT_ALTS_D },
                           { "newClass", L.OPT_NEW, L.OPT_NEW_D } })
    local screen = rows({ { "beside", L.OPT_BESIDE, L.OPT_BESIDE_D }, { "announce", L.OPT_ANNOUNCE, L.OPT_ANNOUNCE_D } })
    local alpha = S.Stepper(p4, function() return ns.db.alpha end, function(v) ns.SetPref("alpha", v) end,
        10, 20, 100, function(v) return v .. "%" end)
    screen[#screen + 1] = { L.OPT_ALPHA, L.OPT_ALPHA_D, control = alpha, icon = ns.OPT_ICON.alpha }
    local c1, h1, g1 = S.CompactCard(p4, S.WIDE_W - 2 * S.PAD, { { L.SUGGEST, suggest }, { L.ON_SCREEN, screen } }, 2)
    c1:SetPoint("TOPLEFT")
    c1:SetPoint("TOPRIGHT")
    c1:SetHeight(h1)
    switchRows[1] = g1

    -- The detail page: not a tab, the last page; a step or a challenge opens it.
    detail = buildDetail(page(body))

    tabs.frame:SetPoint("TOPLEFT")
    pages[1]:Show()
    -- The hub shows the window itself, so the scan runs on show, not only from Toggle.
    frame:SetScript("OnShow", function()
        alpha:Refresh()
        ns.Refresh()
        -- the last scan shows at once; an old one is read again over a few frames
        if not ns.paused and not ns.ScanFresh() then
            ns.ScanJob(function() ns.Snapshot(); ns.Refresh() end)
        end
    end)
end

function ns.Toggle()
    S.ToggleWindow(ns.Window())
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- The compact window --------------------------------------------------------------------------
-- Beside the game's Legacy window stands a narrow window as high as it: the track up to the
-- next reward, the goal, five steps (pinned first) and the plan's switches. The full window
-- opens from its footer, in the middle of the screen.

local function makeShort(r)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self)
        local id = self:GetParent().step.ch.id
        ns.shownInGame = id
        ns.OpenInGame(id)
        ns.Refresh()
    end)
    r.icon = S.IconBox(r, 28)
    r.icon:SetPoint("LEFT", 4, 0)
    r.pin = S.Button(r, 28, 28)
    r.pin:SetPoint("RIGHT", -4, 0)
    S.SetButtonIcon(r.pin, ns.OPT_ICON.tracker, 16)
    r.pin:SetScript("OnClick", function(self) ns.Pin(self:GetParent().step.ch.id) end)
    r.pin:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.db.pins[self:GetParent().step.ch.id] and L.UNPIN or L.PIN)
        GameTooltip:Show()
    end)
    r.pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.pin:SetFrameLevel((tonumber((r:GetFrameLevel())) or 0) + 3)
    r.eta = S.Text(r, 12)
    r.eta:SetPoint("RIGHT", r.pin, "LEFT", -8, 0)
    r.eta:SetJustifyH("RIGHT")
    r.eta:SetWidth(78)
    r.eta:SetWordWrap(false)
    r.name = S.Text(r, 12, S.GOLD)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 3)
    r.name:SetWordWrap(false)
    r.tag = S.Badge(r)
    r.tag:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.sub:SetPoint("RIGHT", r.eta, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    r.bar = S.Progress(r, 4)
    r.bar:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -4)
    r.bar:SetPoint("RIGHT", r.eta, "LEFT", -8, 0)
end

local function fillShort(r, s)
    if setHead(r, s) then return end
    r.step = s
    r.icon:SetIcon(stepIcon(s))
    r.name:SetText(s.ch.name)
    r.name:SetWidth(math.min(150, math.max(40, (tonumber(r.name:GetStringWidth()) or 0) + 4)))
    r.tag:Set(ns.Tag(s), tagColor(s))
    r.sub:SetText(ns.Detail(s))
    r.bar:Set(stepFraction(s), S.Accent())
    r.eta:SetText(s.eta and ("~" .. ns.Span(s.eta)) or ns.Span(nil))
    local pinned = ns.db.pins[s.ch.id]
    if pinned then S.Primary(r.pin) else S.Ghost(r.pin) end
    -- The step the game's window shows now is the chosen row.
    S.Fill(r, ns.shownInGame == s.ch.id and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
end

-- The compact window takes the game window's height and stands to its right, clear of the
-- game's side tabs and inside the screen.
local function placeCompact(w)
    local game = LegacySystemFrame
    if type(game) ~= "table" or not game.GetHeight then
        S.ApplyScale(w, S.FitScale(ns.COMPACT_W, ns.COMPACT_H))
        return
    end
    local num = function(m) return tonumber((game[m] and game[m](game))) end
    local sw = UIParent and tonumber((UIParent:GetWidth())) or 0
    local sh = UIParent and tonumber((UIParent:GetHeight())) or 0
    local gs = num("GetScale") or 1
    local k, gap, fits = ns.BesidePlace(num("GetHeight"), gs, num("GetRight"), sw)
    S.ApplyScale(w, k)
    w:ClearAllPoints()
    local top = num("GetTop")
    if fits or not top or sh <= 0 then
        w:SetPoint("TOPLEFT", game, "TOPRIGHT", gap, 0)
    else
        w:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -4 / k, (top * gs - sh) / k)
    end
end

local function buildCompact()
    local w = S.Window("GulliLegacyCompact", L.TITLE, ns.COMPACT_W, ns.COMPACT_H)
    S.TrackScale(w, placeCompact)
    local ft = S.Footer(w)
    local full = S.Primary(ft:Add(S.FitButton(w, L.FULL_WINDOW, 30, 110)))
    full:SetScript("OnClick", function() ns.OpenFull() end)
    local gear = w:AddHeaderButton(S.Button(w.bar, 28, 28))
    S.SetButtonIcon(gear, S.TAB.settings, 16)
    local plan = CreateFrame("Frame", nil, w.body)
    plan:SetAllPoints()
    local set = S.ScrollPage(w.body, ns.COMPACT_W - 2 * S.PAD)
    set:SetAllPoints()
    set:Hide()
    w.plan, w.settings, w.gear, w.full, w.footer = plan, set, gear, full, ft
    gear:SetScript("OnClick", function() w.ShowSettings(not set:IsShown()) end)
    gear:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(set:IsShown() and L.TAB_PLAN or L.TAB_SETTINGS)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- The short track: the points now, a bar up to the next reward, that reward.
    local st = S.Stack(plan, 8)
    local tr = S.Card(plan, L.TRACK, "")
    st:Add(tr, 118)
    tr.now = S.Text(tr.body, 20, S.TEXT, nil, "title")
    tr.now:SetPoint("TOPLEFT", 0, -3)
    tr.now:SetWidth(34)
    tr.now:SetJustifyH("CENTER")
    tr.reward = CreateFrame("Frame", nil, tr.body)
    tr.reward:SetSize(64, 28)
    tr.reward:SetPoint("TOPRIGHT", 0, 0)
    tr.icon = S.IconBox(tr.reward, 28)
    tr.icon:SetPoint("LEFT", 0, 0)
    tr.level = S.Text(tr.reward, 13, S.GOLD, nil, "bold")
    tr.level:SetPoint("LEFT", tr.icon, "RIGHT", 6, 0)
    tr.reward:EnableMouse(true)
    tr.reward:SetScript("OnEnter", function(self)
        if not GameTooltip or not self.reward then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.reward.name or "")
        GameTooltip:AddLine(L.REWARD_AT:format(self.reward.level), S.MUTED[1], S.MUTED[2], S.MUTED[3])
        GameTooltip:Show()
    end)
    tr.reward:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    tr.bar = S.Progress(tr.body, 8)
    tr.bar:SetPoint("LEFT", tr.now, "RIGHT", 8, 0)
    tr.bar:SetPoint("RIGHT", tr.reward, "LEFT", -10, 0)
    tr.next = S.Text(tr.body, 12)
    tr.next:SetPoint("TOPLEFT", 0, -36)
    tr.next:SetPoint("RIGHT", 0, 0)
    tr.next:SetWordWrap(false)
    tr.more = S.Text(tr.body, 12, S.FAINT)
    tr.more:SetPoint("TOPLEFT", tr.next, "BOTTOMLEFT", 0, -4)
    tr.more:SetPoint("RIGHT", 0, 0)
    tr.more:SetWordWrap(false)

    local goal = S.Card(plan)
    st:Add(goal, 54)
    goal.btn = S.FitButton(goal.body, L.CHANGE_GOAL, 28, 90)
    goal.btn:SetPoint("RIGHT", 0, 0)
    goal.btn:SetScript("OnClick", function() ns.SetGoal(ns.NextGoal()) end)
    goal.text = S.Text(goal.body, 12)
    goal.text:SetPoint("TOPLEFT", 0, 1)
    goal.text:SetPoint("RIGHT", goal.btn, "LEFT", -10, 0)
    goal.text:SetWordWrap(false)
    goal.sub = S.Text(goal.body, 12, S.MUTED)
    goal.sub:SetPoint("TOPLEFT", goal.text, "BOTTOMLEFT", 0, -3)
    goal.sub:SetPoint("RIGHT", goal.btn, "LEFT", -10, 0)
    goal.sub:SetWordWrap(false)

    local sc = S.Card(plan, L.NEXT_STEPS, "")
    sc:SetPoint("TOPLEFT", 0, -st.y)
    sc:SetPoint("BOTTOMRIGHT")
    local list = S.List(sc.body, 42, makeShort, fillShort)
    rawset(list, "heightOf", function(item) return headHeight(item) or 42 end)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT")
    local empty = S.Empty(sc.body)

    -- Settings: only what the plan may suggest and the two switches of this window.
    local function rows(keys)
        local out = {}
        for _, o in ipairs(keys) do
            local key = o[1]
            out[#out + 1] = { o[2], nil, function() return ns.db[key] == true end, function(v) ns.SetPref(key, v) end,
                              icon = ns.OPT_ICON[key] }
        end
        return out
    end
    local scard, sh, sgrid = S.CompactCard(set.inner, ns.COMPACT_W - 2 * S.PAD, {
        { L.SUGGEST, rows({ { "dungeon", L.OPT_DUNGEON }, { "raid", L.OPT_RAID }, { "pvp", L.OPT_PVP },
                            { "alts", L.OPT_ALTS }, { "newClass", L.OPT_NEW } }) },
        { L.ON_SCREEN, rows({ { "beside", L.OPT_BESIDE }, { "announce", L.OPT_ANNOUNCE } }) } }, 1)
    scard:SetPoint("TOPLEFT")
    scard:SetPoint("TOPRIGHT")
    scard:SetHeight(sh)
    set:SetContent(sh)

    function w.ShowSettings(on)
        set:SetShown(on)
        plan:SetShown(not on)
        if on then S.Primary(gear) else S.Ghost(gear) end
        ns.Refresh()
    end

    function w.Fill(steps, p, hidden)
        sgrid:Refresh()
        local nextR, later = nil, {}
        for _, r in ipairs(ns.Rewards(p.earned)) do
            if not r.got then
                if nextR then later[#later + 1] = tostring(r.level) else nextR = r end
            end
        end
        tr:SetTitle(L.TRACK, L.EARNED_OF:format(p.earned, ns.TOTAL))
        tr.now:SetText(p.earned)
        tr.reward.reward = nextR
        tr.reward:SetShown(nextR ~= nil)
        if nextR then
            tr.icon:SetIcon(nextR.icon)
            tr.level:SetText(nextR.level)
            tr.bar:Set(p.earned / nextR.level)
        else
            tr.bar:Set(1)
        end
        tr.next:SetText(nextR and S.Emph(L.TO_REWARD:format(nextR.level - p.earned, nextR.name)) or L.ALL_REWARDS)
        local more = {}
        if #later > 0 then more[1] = L.THEN:format(table.concat(later, ", ")) end
        more[#more + 1] = p.spent and L.SPENT:format(p.spent, ns.MAX_SPEND) or nil
        tr.more:SetText(table.concat(more, S.DOT))

        local plan5, need, total = ns.GoalPlan(steps, p.earned)
        local g = tonumber(ns.db.goal) or 0
        local pool = steps
        if g > 0 then
            goal.text:SetText(S.Emph(L.GOAL_SHORT:format(g)))
            if need == 0 then goal.sub:SetText(S.Hex(S.GOOD) .. L.GOAL_DONE .. "|r")
            else goal.sub:SetText(S.Emph(L.GOAL_LEFT_SHORT:format(#plan5, ns.Span(total)))); pool = plan5 end
        else
            goal.text:SetText(L.NO_GOAL_SHORT)
            goal.sub:SetText(L.NO_GOAL_SHORT_D)
        end
        local shown, pinned = ns.CompactSteps(steps, pool)
        w.shown = shown
        -- With a goal of few steps the free rows show more ideas, so the player picks.
        -- (the head takes a row; at least two ideas, the list scrolls for them when it must)
        local room = math.max(2, ns.COMPACT_STEPS - #shown - 1)
        local ideas = (g > 0 and need > 0) and ns.Ideas(steps, shown, room) or {}
        w.ideas = ideas
        sc:SetTitle(L.NEXT_STEPS, pinned > 0 and L.PINNED_FASTEST:format(pinned, #shown - pinned) or L.BY_TIME)
        list:SetData(withIdeas(shown, ideas))
        local ready = ns.list and #ns.list > 0
        empty:SetShown(#shown == 0)
        if not ready then empty:Set(L.LOADING, L.LOADING_D)
        else empty:Set(L.NO_STEPS, (hidden or 0) > 0 and L.NO_STEPS_HIDDEN or L.NO_STEPS_D) end
        ft:SetStatus(not ready and L.LOADING or set:IsShown() and "" or #shown > 0 and L.STEPS_OF:format(#shown, #pool) or "")
    end

    w:HookScript("OnShow", function()
        ns.Refresh()
        if not ns.paused and not ns.ScanFresh() then
            ns.ScanJob(function() ns.Snapshot(); ns.Refresh() end)
        end
    end)
    S.Ghost(gear)
    compact = w
    return w
end

function ns.Compact()
    return compact or buildCompact()
end

-- The full window in the middle of the screen, over the game's window.
function ns.OpenFull()
    local w = ns.Window()
    if w.docked then S.ToggleWindow(w) end
    if not w.docked then
        w:ClearAllPoints()
        w:SetPoint("CENTER")
    end
    w:Show()
    if w.Raise then w:Raise() end
    return w
end

-- The game's Legacy window from the full window: the full window steps aside for it, since the
-- compact one stands beside the game's. In the hub, or with `beside` off, it stays.
function ns.ToGame(id)
    ns.shownInGame = id or ns.shownInGame
    ns.OpenInGame(id)
    local game = LegacySystemFrame
    if frame and not frame.docked and ns.db.beside and type(game) == "table" and game.IsShown and game:IsShown() then
        frame:Hide()
    end
end

-- While the game's Legacy window is open the compact window stands to its right (`beside`),
-- and it closes with it.
local function standBeside()
    if ns.paused or not ns.db or not ns.db.beside then return end
    local w = ns.Compact()
    placeCompact(w)
    w:Show()
end

local function leaveBeside()
    if compact then compact:Hide() end
end

-- The game's window loads on demand: Core calls this when Blizzard_LegacySystem loads and
-- at login, and it hooks the frame once.
local hooked
function ns.HookGameWindow()
    local game = LegacySystemFrame
    if hooked or type(game) ~= "table" or not game.HookScript then return false end
    hooked = true
    game:HookScript("OnShow", standBeside)
    game:HookScript("OnHide", leaveBeside)
    if game:IsShown() then standBeside(game) end
    return true
end
