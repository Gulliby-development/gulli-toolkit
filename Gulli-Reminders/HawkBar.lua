-- The hawk bar on the screen (a hunter's Summon Hawk): an icon per hawk with its seconds left and a
-- thin bar that drains under it, and how many fly of the most. Hawks.lua says what it shows; this
-- file only draws it. Off at first; the hub's Unlock mode shows and places it.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local ICON, GAP, PAD = 36, 6, 8
local COUNT_W = 68
local W = PAD + ICON * 2 + GAP + 10 + COUNT_W + PAD
local H = PAD + ICON + 4 + 4 + PAD
local STEP = 0.1 -- seconds between two repaints while a hawk flies

local bar

function ns.PlaceHawks()
    if not bar then return end
    bar:ClearAllPoints()
    local p = ns.db and ns.db.hawkPoint
    if p then bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else bar:SetPoint("CENTER", UIParent, "CENTER", 0, -160) end
end

local function build()
    bar = CreateFrame("Frame", "GulliRemindersHawks", UIParent)
    bar:SetSize(W, H)
    bar:SetFrameStrata("MEDIUM")
    S.HudPanel(bar)
    bar.slots = {}
    for i = 1, ns.HAWK_MAX do
        local b = CreateFrame("Frame", nil, bar)
        S.HudIcon(b, ICON)
        b:SetPoint("TOPLEFT", PAD + (i - 1) * (ICON + GAP), -PAD)
        b:SetIcon(ns.HawkIcon())
        local track = CreateFrame("Frame", nil, bar)
        track:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4)
        track:SetSize(ICON, 4)
        S.Box(track, S.INPUT, S.EDGE, 2)
        local fill = track:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMLEFT", 1, 1)
        fill:SetColorTexture(S.GOOD[1], S.GOOD[2], S.GOOD[3], 1)
        b.track, b.fill = track, fill
        bar.slots[i] = b
    end
    bar.count = S.Text(bar, 20, S.TEXT, "OUTLINE", "bold")
    bar.count:SetPoint("TOPRIGHT", -PAD, -PAD - 2)
    bar.count:SetWidth(COUNT_W)
    bar.count:SetJustifyH("CENTER")
    bar.label = S.Text(bar, 12, S.MUTED)
    bar.label:SetPoint("TOP", bar.count, "BOTTOM", 0, -2)
    bar.label:SetWidth(COUNT_W + 4)
    bar.label:SetJustifyH("CENTER")
    bar.label:SetWordWrap(false)
    bar.label:SetText(L.HAWKS)
    S.Mover(bar, { label = L.FR_HAWKS,
        save = function(p, rp, x, y) ns.db.hawkPoint = { p, rp, x, y } end,
        reset = function() ns.db.hawkPoint = nil; ns.PlaceHawks() end })
    local wait = 0
    bar:SetScript("OnUpdate", function(_, dt)
        wait = wait - (dt or 0)
        if wait > 0 then return end
        wait = STEP
        ns.RefreshHawks()
    end)
    bar:Hide()
    ns.PlaceHawks()
end

local function paint(v)
    for i, b in ipairs(bar.slots) do
        local h = v.slots[i]
        b:SetIcon(ns.HawkIcon())
        b:SetDone(not h)
        if h then
            local low = h.left <= 5
            b:SetMid(tostring(math.ceil(h.left)), low and S.WARN or S.TEXT)
            b:SetState(low and "soon" or "ok")
            local frac = math.max(0, math.min(1, h.frac))
            b.fill:SetShown(frac > 0)
            b.fill:SetWidth(math.max(1, (ICON - 2) * frac))
            local c = low and S.WARN or S.GOOD
            b.fill:SetColorTexture(c[1], c[2], c[3], 1)
        else
            b:SetMid("")
            b:SetState(nil)
            b.fill:SetShown(false)
        end
    end
    bar.count:SetText(v.count .. "/" .. v.max)
    local c = v.count > 0 and S.TEXT or S.MUTED
    bar.count:SetTextColor(c[1], c[2], c[3], 1)
end

-- Shows, hides and repaints the bar: on a cast, a totem change, a setting, the Unlock mode, and
-- ten times a second while it shows.
function ns.RefreshHawks()
    if not ns.db then return end
    local show = ns.HawkBarShown()
    if show and not bar then build() end
    if not bar then return end
    if show then
        paint(ns.HawkView())
        if not bar:IsShown() then bar:Show() end
    elseif bar:IsShown() then
        bar:Hide()
    end
    if bar.SetMoving then bar:SetMoving(ns.moving and not (InCombatLockdown and InCombatLockdown())) end
end

-- The bar for the hub's Unlock mode, built hidden when it is asked for.
function ns.HawkFrame()
    if not bar and ns.db then build() end
    return bar
end
