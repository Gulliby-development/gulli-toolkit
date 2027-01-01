-- The card at the end of a run (on at first, the switch `runCard`): how long it took, what it
-- brought, and how that compares with the usual run of the same kind. ns.FinishRun calls
-- ns.OnResult.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local K = ns.Kit

local W, H = 420, 150
local KEY = "Interface\\Icons\\INV_Misc_Key_03"
local STAY = 60
local POINT = { "TOP", "TOP", 0, -230 } -- under the first notice of the shared stack
local card, shown, at

-- "faster by 8%": a share against the usual run in words and colour; low says that less is better.
local function against(d, low, more, less)
    if not d then return nil end
    if d == 0 then return S.Hex(S.MUTED) .. L.RS_SAME .. "|r" end
    local good = (d > 0) ~= (low == true)
    return S.Hex(good and S.GOOD or S.WARN) .. (d > 0 and more or less):format(math.floor(math.abs(d) * 100 + 0.5)) .. "|r"
end

-- What the card says of a result of ns.KeepRun, for the card and the tests.
function ns.ResultTexts(r)
    local out = { name = r.name or "", sub = L.RS_SUB:format(r.group and L.RS_GROUP or L.RS_SOLO, r.runs or 1),
                  badge = r.record and L.RS_RECORD or nil,
                  time = ns.Clock(r.sec or 0), gold = S.MoneyText(r.copper or 0, true), hour = S.MoneyText(r.hour or 0, true) }
    out.timeSub = against(r.dSec, true, L.RS_LONGER, L.RS_FASTER) or L.RS_TIME
    out.goldSub = against(r.dCopper, false, L.RS_MORE, L.RS_LESS) or L.RS_GOLD
    out.hourSub = L.RS_HOUR
    if r.dHour and r.dHour ~= 0 then
        out.hourSub = L.RS_HOUR .. ", " .. S.Hex(r.dHour > 0 and S.GOOD or S.WARN)
            .. ("%+d%%"):format(math.floor(r.dHour * 100 + 0.5)) .. "|r"
    end
    if r.usual then out.foot = L.RS_USUAL:format(ns.Clock(r.usual.sec), S.MoneyText(r.usual.copper, true))
    else out.foot = L.RS_LATER:format(ns.USUAL_MIN + 1) end
    return out
end

local function place()
    local p = ns.db.resultPoint
    if not (type(p) == "table" and type(p[1]) == "string") then p = POINT end
    card:ClearAllPoints()
    card:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
end

local function build()
    card = CreateFrame("Frame", "GulliFarmTrackResult", UIParent)
    card:SetSize(W, H)
    card:SetFrameStrata("MEDIUM")
    S.HudPanel(card)
    card.icon = S.IconBox(card, 32, KEY)
    card.icon:SetPoint("TOPLEFT", 12, -10)
    card.close = S.Close(card, function() shown = nil; card:Hide() end)
    card.close:ClearAllPoints()
    card.close:SetPoint("TOPRIGHT", -4, -4)
    card.badge = S.Badge(card, L.RS_RECORD, S.GOOD)
    card.badge.text:SetWordWrap(false)
    card.badge:SetPoint("RIGHT", card.close, "LEFT", -4, 0)
    card.name = S.Text(card, 14, S.GOLD, nil, "title")
    card.name:SetPoint("TOPLEFT", 54, -11)
    card.name:SetWordWrap(false)
    card.name:SetJustifyH("LEFT")
    card.sub = S.Text(card, 12, S.MUTED)
    card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
    card.cols = {}
    local w = (W - 24) / 3
    for i = 1, 3 do
        local c = { big = S.Text(card, 20, i == 1 and S.TIME or S.TEXT), low = S.Text(card, 12, S.MUTED) }
        c.big:SetPoint("TOPLEFT", 12 + (i - 1) * w, -54)
        c.low:SetPoint("TOPLEFT", 12 + (i - 1) * w, -80)
        for _, t in pairs(c) do t:SetWidth(w - 6); t:SetWordWrap(false); t:SetJustifyH("LEFT") end
        card.cols[i] = c
    end
    local line = S.Divider(card)
    line:SetPoint("TOPLEFT", 12, -104)
    line:SetPoint("TOPRIGHT", -12, -104)
    line:SetHeight(1)
    card.more = S.FitButton(card, L.RS_DETAILS, 28, 90)
    card.more:SetPoint("BOTTOMRIGHT", -10, 9)
    card.more:SetScript("OnClick", function()
        local r = shown
        shown = nil
        card:Hide()
        local st = ns.PlaceState()
        st.part, st.filter, st.pick = 1, 1, r and r.key or st.pick
        ns.ShowTab(4)
    end)
    card.foot = S.Text(card, 12, S.MUTED)
    card.foot:SetPoint("LEFT", card, "BOTTOMLEFT", 12, 23)
    card.foot:SetPoint("RIGHT", card.more, "LEFT", -8, 0)
    card.foot:SetJustifyH("LEFT")
    S.Mover(card, { label = L.OPT_RUNCARD, hint = L.TIP_MOVE,
        save = function(p, rp, x, y) ns.db.resultPoint = { p, rp, x, y } end,
        reset = function() ns.db.resultPoint = nil; place() end })
    card:Hide()
    place()
end

local function sample()
    return { name = L.RS_SAMPLE, runs = 4, sec = 1040, copper = 412000, hour = 1426000, record = true,
             usual = { sec = 1130, copper = 368000 }, dSec = -0.08, dCopper = 0.12, dHour = 0.22 }
end

local function paint(r)
    local x = ns.ResultTexts(r)
    card.name:SetText(x.name)
    card.sub:SetText(S.IconTag(r.group and K.GROUP or K.SOLO, 14) .. " " .. x.sub)
    card.badge:SetShown(x.badge ~= nil)
    card.name:SetWidth(W - 54 - 34 - (x.badge and (tonumber((card.badge:GetWidth())) or 100) + 8 or 0))
    for i, k in ipairs({ "time", "gold", "hour" }) do
        card.cols[i].big:SetText(x[k])
        card.cols[i].low:SetText(x[k .. "Sub"])
    end
    card.foot:SetText(x.foot)
end

-- The card as things stand: the last result while it shows, a sample while frames are placed.
function ns.RefreshResult()
    local on = ns.db.runCard == true
    local moving = ns.Unlocked() and not (InCombatLockdown and InCombatLockdown())
    if not card and not (on and shown) and not moving then return end
    if not card then build() end
    local r = on and shown or moving and sample()
    if r then paint(r) end
    card:SetShown(r and true or false)
    card:SetMoving(moving)
end

function ns.OnResult(r)
    if not (ns.db and ns.db.runCard and type(r) == "table") then return end
    -- Its mover's grip is made with a call the game refuses in a fight, so the first card waits.
    if not card and S.InCombat() then
        S.AfterCombat("farmResult", function() ns.OnResult(r) end)
        return
    end
    shown, at = r, GetTime()
    local mine = at
    ns.RefreshResult()
    if S.MotionIn and card then S.MotionIn(card, 0, S.BASE) end
    if C_Timer and C_Timer.After then
        C_Timer.After(STAY, function()
            if at == mine and shown then shown = nil; ns.RefreshResult() end
        end)
    end
end

function ns.PlaceResult() if card then place() end end

-- For the hub's Unlock mode and the tests.
function ns.ResultFrame()
    if not card and ns.db then build() end
    return card
end
