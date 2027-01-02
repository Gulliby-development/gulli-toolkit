-- The swing line: a thin bar per hand and one for the ranged weapon, filled from one hit to the
-- next. The game tells each hit with its time (PLAYER_SWING), also in a fight. A paladin's line has
-- the copies his seal left (Rules/Seals.lua) as marks. While it shows, the game's own swing bars can rest
-- (the setting hideGame), through the game's setting showSwingTimer.

local _, ns = ...
local S = ns.Skin
local L = ns.L

local W = ns.Rules.Swings
local NAME = { [W.MAIN] = "main", [W.OFF] = "off", [W.RANGED] = "ranged" }
local V = { LINGER = 1.5, MARKS = 3 } -- seconds a full bar waits for a late hit; seal copies to show
ns.Swing = V

-- The kinds of hits this tree watches ({ 0, 1 }), or nil.
function V.Hands()
    local tree = ns.TreeNow()
    return tree and tree.swing
end

local COLOR = { main = S.GOLD, off = S.GOLD_DIM, ranged = { 0.45, 0.68, 0.36, 1 } }

-- { bars = { { kind, frac, left } }, marks = copies of the seal or nil, seal = its icon, sealLeft }, or nil.
function V.View(sample)
    local hands = V.Hands()
    if not hands then return nil end
    local now, bars, live = ns.Now(), {}, false
    for i, kind in ipairs(hands) do
        local name = NAME[kind]
        local left, span, past = W.Left(kind, now)
        if sample then bars[i] = { kind = name, frac = i == 1 and 0.62 or 0.35, left = 1.1 }
        elseif left and past < span + V.LINGER then
            bars[#bars + 1] = { kind = name, frac = math.min(1, past / span), left = left }
            live = true
        elseif i == 1 then bars[1] = { kind = name, frac = 0 } end
    end
    local v = { bars = bars }
    if ns.Class() == "PALADIN" then
        local seal, left, copies, id = ns.Rules.Seal.Now(now)
        -- the copies matter only with Unsealed Wrath; while the game does not tell the talents, a
        -- Retribution paladin is taken to have it
        local counts = ns.Rules.SealCopies(ns.Rules.Game)
        if counts == nil then counts = ns.Tree() == 3 end
        if not counts then copies = nil end
        if sample and not seal then seal, left, copies, id = "command", 21, 2, 20375 end
        if seal then v.marks, v.seal, v.sealLeft = copies, ns.SpellIconOf(id), left end
    end
    if not (sample or live or ns.BlockShows()) then return nil end
    return v
end

local W, H = 200, 10
ns.Frame{ key = "swing", at = { "CENTER", "CENTER", 0, -230 }, size = { W, 24 }, step = 0.02,
    there = function() return V.Hands() ~= nil end,
    view = V.View,
    relay = function()
        if ns.db.hideGame and ns.Shown("swing") and not ns.paused and V.Hands() then
            S.CVar("swing", "showSwingTimer", "0", ns.db.cvars)
        else S.CVarRestore("swing", ns.db.cvars) end
    end,
    build = function(f)
        f.bars = {}
        for i = 1, 2 do
            local b = CreateFrame("Frame", nil, f)
            b:SetPoint("TOPLEFT", 0, -(i - 1) * (H + 4))
            b:SetSize(W, H)
            S.Box(b, S.INPUT, S.EDGE, 4)
            b.fill = b:CreateTexture(nil, "ARTWORK")
            b.fill:SetPoint("TOPLEFT", 1, -1)
            b.fill:SetPoint("BOTTOMLEFT", 1, 1)
            f.bars[i] = b
        end
        f.time = S.Text(f, 12, S.TEXT, "OUTLINE")
        f.time:SetPoint("LEFT", f.bars[1], "RIGHT", 6, 0)
        f.seal = CreateFrame("Frame", nil, f)
        S.HudIcon(f.seal, 26)
        f.seal:SetPoint("RIGHT", f.bars[1], "LEFT", -6, 0)
        f.marks = {}
        for i = 1, V.MARKS do
            f.marks[i] = S.Circle(f, 8, S.GOLD, "ARTWORK", 1)
            f.marks[i]:SetPoint("TOPLEFT", f.bars[1], "BOTTOMLEFT", (i - 1) * 13, -5)
        end
    end,
    paint = function(f, v)
        for i, b in ipairs(f.bars) do
            local x = v.bars[i]
            b:SetShown(x ~= nil)
            if x then
                local c = COLOR[x.kind]
                b.fill:SetShown(x.frac > 0)
                b.fill:SetWidth(math.max(1, (W - 2) * x.frac))
                b.fill:SetColorTexture(c[1], c[2], c[3], 1)
            end
        end
        local left = v.bars[1] and v.bars[1].left
        f.time:SetText(left and L.SEC:format(left) or "")
        f.seal:SetShown(v.seal ~= nil)
        if v.seal then
            f.seal:SetIcon(v.seal)
            f.seal:SetMid(v.sealLeft < 10 and tostring(math.ceil(v.sealLeft)) or "", S.WARN)
            f.seal:SetState(v.sealLeft < 5 and "soon" or nil)
        end
        local full = (v.marks or 0) >= V.MARKS
        for i, m in ipairs(f.marks) do
            m:SetShown(v.marks ~= nil)
            local c = i <= (v.marks or 0) and (full and S.GOOD or S.GOLD) or S.EDGE
            m:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        end
    end }

ns.On("PLAYER_LOGOUT", function() S.CVarRestore("swing", ns.db.cvars) end, true)
