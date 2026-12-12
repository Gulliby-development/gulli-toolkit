-- The satchel on the screen: one plain button, and a list that flies out of it while the mouse
-- is on it: an icon per slot whose item is in the bags or whose buff runs. A click on an icon
-- uses its item (a secure item button, so only the player's click uses anything); a running
-- buff shows the time it has left. A click on the satchel itself does nothing, a right click
-- opens the window. The list has secure buttons, so it opens and closes only out of a fight:
-- it is opened when a fight starts and stays open until its end. The side it flies out to is
-- the hudDir setting. Its show switch and its place are the hub's. Built when first shown.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local MAIN, SIZE, GAP = 40, 30, 4
local AWAY = 0.3     -- seconds off the satchel and its list before the list closes
local hud, main, fly, moving
local icons = {}
local v = { shown = false, n = 0, open = false, away = 0, since = 0 }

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

local function dir()
    local d = ns.db and ns.db.hudDir
    for _, k in ipairs(ns.HUD_DIRS) do if k == d then return d end end
    return "right"
end
function ns.HudDir() return dir() end
local function upright() local d = dir(); return d == "down" or d == "up" end

-- The time a running buff has left now: read with the kit, counted on from there.
local function leftNow(r)
    if not (r and r.left) or (r.state ~= "on" and r.state ~= "soon") then return nil end
    local now = GetTime and GetTime() or 0
    return math.max(0, r.left - (now - (r.at or now)))
end

local function tip(self)
    if not GameTooltip then return end
    local r = self.r
    -- never over the list: above a row, beside a column
    GameTooltip:SetOwner(self, upright() and "ANCHOR_RIGHT" or "ANCHOR_TOP")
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
        local left = not self.isMain and leftNow(r)
        if left then GameTooltip:AddLine(L.HUD_TIP_LEFT:format(short(left)), 0.7, 0.7, 0.7) end
        if not self.isMain and r and r.use then
            GameTooltip:AddLine(L.HUD_TIP_USE:format(ns.ItemName(r.use)), 0.4, 0.9, 0.4, true)
        end
        GameTooltip:AddLine(L.HUD_TIP_OPEN, 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

local function postClick(self, button, down)
    if down ~= keyDown() then return end
    if moving then return end
    if button == "RightButton" then
        if ns.Toggle then ns.Toggle() end
        return
    end
    if not (self.r and self.r.use) then return end
    -- the buff comes a moment later: look again then
    ns.Invalidate("auras")
    ns.RefreshSoon()
end

local function dress(b, size)
    S.HudIcon(b, size)
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetColorTexture(1, 1, 1, 0.15)
    S.RoundMask(b, h, S.ROUND_SQ)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function button(name, size)
    local b = CreateFrame("Button", name, fly, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetFrameLevel(fly:GetFrameLevel() + 5)
    dress(b, size)
    b:SetScript("PostClick", postClick)
    b:SetScript("OnEnter", tip)
    return b
end

local function mouseOn()
    if ns.hudMouse ~= nil then return ns.hudMouse end     -- the tests' mouse
    if main and main.IsMouseOver and main:IsMouseOver() then return true end
    return fly and fly:IsShown() and fly.IsMouseOver and fly:IsMouseOver() and true or false
end

function ns.HudFrame()
    if hud then return hud end
    hud = CreateFrame("Frame", "GulliBuffAdvisorHud", UIParent)
    hud:SetSize(MAIN, MAIN)
    hud:SetFrameStrata("MEDIUM")
    place(hud)
    -- a plain button: a click on the satchel uses nothing
    main = CreateFrame("Button", "GulliBuffAdvisorHudMain", hud)
    main:RegisterForClicks("RightButtonUp")
    main:SetFrameLevel(hud:GetFrameLevel() + 5)
    dress(main, MAIN)
    main.isMain = true
    main:SetPoint("CENTER", hud, "CENTER", 0, 0)
    main:SetIcon("Interface\\AddOns\\Gulli-BuffAdvisor\\icon")
    main:SetScript("OnClick", function(_, btn)
        if moving or btn ~= "RightButton" then return end
        if ns.Toggle then ns.Toggle() end
    end)
    main:SetScript("OnEnter", function(self)
        ns.HudOpen(true)
        tip(self)
    end)
    fly = CreateFrame("Frame", "GulliBuffAdvisorHudList", hud)
    fly:SetSize(SIZE, SIZE)
    fly:Hide()
    hud.main = main
    hud.list = fly
    hud.icons = icons
    hud:SetScript("OnUpdate", function(_, elapsed) ns.HudTick(elapsed) end)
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
    local left = leftNow(r)
    b:SetMid(left and short(left) or "")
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

-- Opens or closes the list. It holds secure buttons, so only out of a fight.
function ns.HudOpen(on)
    if not hud or inCombat() then return end
    on = on and true or false
    if on and not (v.shown and v.n > 0) then on = false end
    v.open = on
    v.away = 0
    fly:SetShown(on or (moving and v.n > 0) or false)
end
function ns.HudIsOpen() return v.open and fly ~= nil and fly:IsShown() end

-- Where the list flies out to, and each icon's place in it. The list reaches the satchel's
-- edge, so the mouse never leaves both on its way.
local function arrange(n)
    local d = dir()
    local long = GAP + n * (SIZE + GAP)
    fly:ClearAllPoints()
    if d == "left" then
        fly:SetSize(long, MAIN); fly:SetPoint("RIGHT", hud, "LEFT", 0, 0)
    elseif d == "down" then
        fly:SetSize(MAIN, long); fly:SetPoint("TOP", hud, "BOTTOM", 0, 0)
    elseif d == "up" then
        fly:SetSize(MAIN, long); fly:SetPoint("BOTTOM", hud, "TOP", 0, 0)
    else
        fly:SetSize(long, MAIN); fly:SetPoint("LEFT", hud, "RIGHT", 0, 0)
    end
    for i = 1, n do
        local b, off = icons[i], GAP + (i - 1) * (SIZE + GAP)
        b:ClearAllPoints()
        if d == "left" then b:SetPoint("RIGHT", fly, "RIGHT", -off, 0)
        elseif d == "down" then b:SetPoint("TOP", fly, "TOP", 0, -off)
        elseif d == "up" then b:SetPoint("BOTTOM", fly, "BOTTOM", 0, off)
        else b:SetPoint("LEFT", fly, "LEFT", off, 0) end
    end
end

-- Places and aims every button; only out of a fight.
local function layout()
    if inCombat() then return end
    local want = (moving or (ns.db and ns.db.hud and not ns.paused)) and true or false
    if not want then
        if hud then hud:Hide(); fly:Hide() end
        v.shown, v.open = false, false
        return
    end
    ns.HudFrame()
    local rows = ns.HudRows()
    paintMain()
    for i, r in ipairs(rows) do
        local b = icons[i]
        if not b then
            b = button("GulliBuffAdvisorHudIcon" .. i, SIZE)
            icons[i] = b
        end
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
    arrange(#rows)
    hud:Show()
    v.shown = true
    if v.n == 0 then v.open = false end
    fly:SetShown((moving or v.open) and v.n > 0 or false)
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

-- Every frame while the satchel shows: the list closes once the mouse left it and the satchel,
-- and the times of running buffs count down (texts only, so also in a fight).
function ns.HudTick(elapsed)
    if not (hud and v.shown) then return end
    elapsed = elapsed or 0
    if v.open and not moving and not inCombat() then
        if mouseOn() then v.away = 0
        else
            v.away = v.away + elapsed
            if v.away >= AWAY then ns.HudOpen(false) end
        end
    end
    v.since = v.since + elapsed
    if v.since >= 1 and fly:IsShown() then
        v.since = 0
        for i = 1, v.n do
            local b = icons[i]
            local left = b and leftNow(b.r)
            if b then b:SetMid(left and short(left) or "") end
        end
    end
end

-- A fight starts: the list cannot open in it, so it opens now and stays for the whole fight
-- (this runs before the lockdown). After the fight it closes again once the mouse is away.
function ns.HudCombat(on)
    if on then
        if hud and v.shown and v.n > 0 and not moving then
            fly:Show()
            v.open, v.away = true, 0
        end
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
    if not moving then v.open = false end
    layout()
end
