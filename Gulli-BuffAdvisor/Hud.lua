-- The satchel on the screen: one button that uses the next thing of the kit, and beside it an
-- icon per slot whose item is in the bags or whose buff runs. Every button is a secure item
-- button, so only the player's click uses anything; they are placed and aimed only out of a
-- fight, and in a fight only their pictures and texts change. Its show switch and its place
-- are the hub's (frames and move in Register). Built when first shown.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local MAIN, SIZE, GAP = 40, 30, 4
local hud, main, moving
local icons = {}
local v = { shown = false, n = 0 }

local inCombat = ns.Game.InCombat
local function keyDown() return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and true or false end

local function save(point, rel, x, y)
    ns.db.hudPoint = { point, rel, x, y }
end
local function place(f)
    f:ClearAllPoints()
    local p = ns.db and ns.db.hudPoint
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, -220) end
end

local function short(sec)
    if not sec then return "" end
    if sec >= 3600 then return L.SPAN_H:format(math.floor(sec / 3600 + 0.5)) end
    if sec >= 60 then return L.SPAN_M:format(math.floor(sec / 60 + 0.5)) end
    return L.SPAN_S:format(math.floor(sec))
end

local function aim(b, act)
    b:SetAttribute("type1", act and act.type or nil)
    b:SetAttribute("item1", act and act.item or nil)
    b:SetAttribute("macrotext1", act and act.macrotext or nil)
end

local function tip(self)
    if not GameTooltip then return end
    local r = self.r
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local id = r and (r.use or r.by or r.pick)
    if self.isMain or not id then
        GameTooltip:SetText(L.TITLE, 1, 0.82, 0)
    else
        local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)
        if not ok then GameTooltip:SetText(ns.ItemName(id), 1, 0.82, 0) end
    end
    if moving then
        GameTooltip:AddLine(L.HUD_MOVE, 0.7, 0.7, 0.7)
    else
        if r and r.use then GameTooltip:AddLine(L.HUD_TIP_USE:format(ns.ItemName(r.use)), 0.4, 0.9, 0.4, true)
        elseif self.isMain then GameTooltip:AddLine(L.HUD_TIP_NONE, 0.7, 0.7, 0.7) end
        GameTooltip:AddLine(L.HUD_TIP_OPEN, 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

local function postClick(self, button, down)
    if down ~= keyDown() then return end
    if moving then return end
    if button == "RightButton" or not (self.r and self.r.use) then
        if ns.Toggle then ns.Toggle() end
        return
    end
    -- the buff comes a moment later: look again then
    ns.Invalidate("auras")
    ns.RefreshSoon()
end

local function button(name, size)
    local b = CreateFrame("Button", name, hud, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetFrameLevel(hud:GetFrameLevel() + 5)
    S.HudIcon(b, size)
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetColorTexture(1, 1, 1, 0.15)
    S.RoundMask(b, h, S.ROUND_SQ)
    b:SetScript("PostClick", postClick)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end

function ns.HudFrame()
    if hud then return hud end
    hud = CreateFrame("Frame", "GulliBuffAdvisorHud", UIParent)
    hud:SetSize(MAIN, MAIN)
    hud:SetFrameStrata("MEDIUM")
    place(hud)
    main = button("GulliBuffAdvisorHudMain", MAIN)
    main.isMain = true
    main:SetPoint("LEFT", hud, "LEFT", 0, 0)
    main:SetIcon("Interface\\AddOns\\Gulli-BuffAdvisor\\icon")
    hud.main = main
    hud.icons = icons
    hud.mover = S.Mover(hud, { label = L.TITLE, hint = L.HUD_MOVE, save = save,
        reset = function() ns.db.hudPoint = nil; place(hud) end })
    hud:Hide()
    return hud
end

-- What the row shows: the slots with an item in the bags or a buff that runs. In the Unlock
-- mode an empty kit shows sample icons, so the frame can be placed.
function ns.HudRows()
    local out = {}
    for _, r in ipairs(ns.Kit()) do
        if r.use or r.state == "on" or r.state == "soon" then
            out[#out + 1] = r
            if #out >= ns.HUD_MAX then break end
        end
    end
    if moving and #out == 0 then
        for i = 1, 3 do out[i] = { slot = ns.SLOTS[i], sample = true, state = "idle" } end
    end
    return out
end

local RING = { bag = "need", soon = "soon", on = "ok" }

-- Pictures and texts only: safe in a fight.
local function paint(b, r)
    b.r = r
    local id = r and (r.use or r.by or r.pick)
    b:SetIcon(r and (r.sample and ns.SLOT_ICON[r.slot] or id and ns.ItemIcon(id)) or nil)
    b:SetState(r and RING[r.state] or nil)
    b:SetMid(r and r.left and r.state == "soon" and short(r.left) or "")
    b:SetCount(r and r.count and r.count > 1 and tostring(r.count) or "")
    b:SetDone(r and r.state == "on" or false)
end

local function paintMain()
    local nxt = not moving and ns.Next() or nil
    main.r = nxt
    local n = 0
    for _, r in ipairs(ns.Kit()) do
        if r.use and (r.state == "bag" or r.state == "soon") and r.slot ~= "boss" and r.slot ~= "combat"
            and r.slot ~= "camp" then n = n + 1 end
    end
    main:SetCount(n > 0 and tostring(n) or "")
    main:SetState(n > 0 and "need" or nil)
    return nxt
end

-- Places and aims every button; only out of a fight.
local function layout()
    if inCombat() then return end
    local want = (moving or (ns.db and ns.db.hud and not ns.paused)) and true or false
    if not want then
        if hud then hud:Hide() end
        v.shown = false
        return
    end
    ns.HudFrame()
    local rows = ns.HudRows()
    local nxt = paintMain()
    aim(main, not moving and ns.UseAction(nxt) or nil)
    for i, r in ipairs(rows) do
        local b = icons[i]
        if not b then
            b = button("GulliBuffAdvisorHudIcon" .. i, SIZE)
            icons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("LEFT", hud, "LEFT", MAIN + GAP + (i - 1) * (SIZE + GAP), 0)
        paint(b, r)
        aim(b, not moving and not r.sample and ns.UseAction(r) or nil)
        b:Show()
    end
    for i = #rows + 1, #icons do
        aim(icons[i], nil)
        icons[i].r = nil
        icons[i]:Hide()
    end
    v.n = #rows
    hud:SetSize(MAIN + #rows * (SIZE + GAP), MAIN)
    hud:Show()
    v.shown = true
end

function ns.HudShown() return v.shown and hud ~= nil end

-- Shows or hides the satchel by its switch; in a fight it waits for the fight's end.
function ns.ShowHud()
    if not ns.db then return end
    if not hud and not moving and not (ns.db.hud and not ns.paused) then return end
    S.AfterCombat("BuffAdvisorHud", layout)
end

-- Draws again. In a fight the buttons stay where they are and keep their items: a button whose
-- slot is still in the kit gets its new state, the others wait for the fight's end.
function ns.RefreshHud()
    if not hud then return end
    if not inCombat() then layout(); return end
    local bySlot = {}
    for _, r in ipairs(ns.Kit()) do bySlot[r.slot] = r end
    for i = 1, v.n do
        local b = icons[i]
        local old = b and b.r
        local r = old and bySlot[old.slot]
        -- the button still uses the item it was aimed at, so it keeps that item's picture
        if b and r and r.use == old.use then paint(b, r) end
    end
    S.AfterCombat("BuffAdvisorHud", layout)
end

function ns.HudCombat(on)
    if on then
        if GameTooltip and hud and GameTooltip.IsOwned and (GameTooltip:IsOwned(main)) then GameTooltip:Hide() end
        return
    end
    if hud or (ns.db and ns.db.hud) then ns.ShowHud() end
end

-- The hub's Unlock mode.
function ns.MoveHud(on)
    if inCombat() then return end
    moving = on and true or false
    local f = ns.HudFrame()
    if f.SetMoving then f:SetMoving(moving) end
    layout()
end
