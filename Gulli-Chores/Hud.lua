-- The ready icon on the screen: lit while a crafting cooldown is ready on any character, with
-- how many in its corner and a ring that says whether the character played has one; a click opens the Cooldowns tab, its tooltip names them. Its show
-- switch and its place are the hub's (frames and move in Register). Built when first needed.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local hud, moving

local function save(point, rel, x, y)
    ns.db.hudPoint = { point, rel, x, y }
end

local function place(f)
    f:ClearAllPoints()
    local p = ns.db and ns.db.hudPoint
    if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOP", UIParent, "TOP", 220, -120) end
end

function ns.HudFrame()
    if hud then return hud end
    hud = CreateFrame("Button", "GulliChoresReady", UIParent)
    S.HudIcon(hud, 40)
    hud:SetFrameStrata("MEDIUM")
    place(hud)
    hud:RegisterForClicks("LeftButtonUp")
    hud:SetScript("OnClick", function()
        if moving then return end
        local w = ns.Window()
        if not w:IsShown() then ns.Toggle() end
        if ns.Tabs() then ns.Tabs():Select(2) end
    end)
    hud:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(L.HUD_LABEL, 1, 0.82, 0)
        local lines = ns.TipLines()
        if #lines == 0 then GameTooltip:AddLine(L.HUD_NONE, 0.7, 0.7, 0.7) end
        for _, l in ipairs(lines) do
            local c = l.color and S[l.color] or S.TEXT
            GameTooltip:AddLine(l.text, c[1], c[2], c[3], true)
        end
        GameTooltip:Show()
    end)
    hud:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hud.mover = S.Mover(hud, { label = L.HUD_LABEL, save = save,
        reset = function() ns.db.hudPoint = nil; place(hud) end })
    hud:Hide()
    return hud
end

-- Shows the icon while something is ready and its switch is on (or in the Unlock mode). Its
-- ring says where: green when the character played has something ready (use it now), yellow
-- when only other characters have. A paused module shows nothing.
function ns.UpdateHud()
    if not ns.db then return end
    if ns.paused and not moving then
        if hud then hud:Hide() end
        return
    end
    if not hud and not (ns.Pref("hud") and #ns.ReadyNow() > 0) and not moving then return end
    local f = ns.HudFrame()
    local ready = ns.ReadyNow()
    if moving and #ready == 0 then
        f:SetIcon(ns.CdIcon and ns.CdIcon("CD_TRANSMUTE"))
        f:SetCount("")
        f:SetState("ok")
        f:Show()
        return
    end
    f:SetShown(ns.Pref("hud") and #ready > 0 or moving and true or false)
    if #ready > 0 then
        -- the played character's come first in the list
        f:SetIcon(ns.CdIcon and ns.CdIcon(ready[1].key))
        f:SetCount(#ready > 1 and tostring(#ready) or "")
        f:SetState(ready[1].me and "ok" or "soon")
    end
end

-- The hub's Unlock mode.
function ns.MoveHud(on)
    moving = on and true or false
    local f = ns.HudFrame()
    if f.SetMoving then f:SetMoving(moving) end
    ns.UpdateHud()
    if not moving and not (ns.Pref("hud") and #ns.ReadyNow() > 0) then f:Hide() end
end
