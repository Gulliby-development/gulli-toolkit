-- The satchel on the screen: one plain button, and a list that flies out of it while the mouse
-- is on it: an icon per slot whose item is in the bags or whose buff runs. A click on an icon
-- uses its item (a secure item button, so only the player's click uses anything); a running
-- buff shows the time it has left. A click on the satchel itself does nothing, a right click
-- opens the window. The list has secure buttons, which insecure code may not show in a fight:
-- there the satchel opens it through the game's secure handler (its _onenter snippet) and the
-- game's auto hide closes it once the mouse left the satchel and the list, so it works under
-- the mouse as out of a fight and never opens by itself (owner's report of 2026-12-20: it
-- opened at every pull). How it unfolds is the
-- hudLayout setting (a line, a double list, a ring round the satchel, a fan), the side it
-- flies out to hudDir. The time stands outside its icon, on the free side, never over it.
-- With hudAnim the icons fly out of the satchel along the list's shape when it opens.
-- Its show switch and its place are the hub's. Built when first shown.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local MAIN, SIZE, GAP = 40, 30, 4
local CAP_SIDE, CAP_LOW, CAP_H = 46, 30, 14     -- the room of a time beside and under an icon
local AWAY = 0.3     -- seconds off the satchel and its list before the list closes
-- In a fight: the satchel's secure snippet shows the list and lets the game hide it again.
-- Restricted code: only what the restricted environment has (PlayerInCombat, frame handles).
ns.HUD_ENTER = [[
    if not PlayerInCombat() then return end
    local list = self:GetFrameRef("list")
    if not list or (self:GetAttribute("gba-n") or 0) < 1 then return end
    list:Show()
    list:RegisterAutoHide(]] .. AWAY .. [[)
    list:AddToAutoHide(self)
]]
-- A list open when the fight starts goes on the game's auto hide too; after it, back to ours.
ns.HUD_KEEP = [[
    local list = self:GetFrameRef("list")
    if list and list:IsShown() then
        list:RegisterAutoHide(]] .. AWAY .. [[)
        list:AddToAutoHide(self)
    end
]]
ns.HUD_FREE = [[
    local list = self:GetFrameRef("list")
    if list then list:UnregisterAutoHide() end
]]
local hud, main, fly, moving
local icons = {}
local v = { shown = false, n = 0, open = false, away = 0, since = 0, beat = 0, waiting = 0, pulse = {}, fly = nil, cells = nil, box = nil }
function ns.HudWaiting() return v.waiting end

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

-- Under or over an icon there is only the icon's width: the short form.
local function tiny(sec)
    if not sec then return "" end
    if sec >= 3600 then return L.HUD_H:format(math.floor(sec / 3600 + 0.5)) end
    if sec >= 60 then return L.HUD_M:format(math.floor(sec / 60 + 0.5)) end
    return L.HUD_S:format(math.floor(sec))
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
local function plan()
    local d = ns.db and ns.db.hudLayout
    for _, k in ipairs(ns.HUD_LAYOUTS) do if k == d then return d end end
    return "line"
end
function ns.HudLayout() return plan() end

-- The free side of an upright list: toward the middle of the screen.
local function freeSide()
    if ns.hudSide ~= nil then return ns.hudSide end     -- the tests' side
    local x = hud and hud.GetCenter and hud:GetCenter()
    local w = UIParent and UIParent.GetWidth and UIParent:GetWidth()
    if type(x) == "number" and type(w) == "number" and w > 0 and x > w / 2 then return "LEFT" end
    return "RIGHT"
end

-- Where every icon stands, as offsets of its middle from the satchel's, and on which side of
-- it its time is written (cap). Plain numbers, so the tests check that nothing lies over
-- anything. Returns the cells and the box round them all.
local RADIUS = MAIN / 2 + GAP + SIZE / 2
local STEP = SIZE + GAP
local function radial(a)
    local c, s = math.cos(a), math.sin(a)
    if math.abs(c) >= 0.5 then return c > 0 and "RIGHT" or "LEFT" end
    return s > 0 and "TOP" or "BOTTOM"
end
local CENTER = { right = 0, up = math.pi / 2, left = math.pi, down = -math.pi / 2 }
-- The boxes of a cell: its icon and its time.
local function rects(c, out)
    out[#out + 1] = { c.x - SIZE / 2, c.x + SIZE / 2, c.y - SIZE / 2, c.y + SIZE / 2 }
    local h = CAP_H / 2
    local w = c.tiny and CAP_LOW or CAP_SIDE
    if c.cap == "RIGHT" then out[#out + 1] = { c.x + SIZE / 2, c.x + SIZE / 2 + w, c.y - h, c.y + h }
    elseif c.cap == "LEFT" then out[#out + 1] = { c.x - SIZE / 2 - w, c.x - SIZE / 2, c.y - h, c.y + h }
    elseif c.cap == "TOP" then out[#out + 1] = { c.x - CAP_LOW / 2, c.x + CAP_LOW / 2, c.y + SIZE / 2, c.y + SIZE / 2 + CAP_H }
    else out[#out + 1] = { c.x - CAP_LOW / 2, c.x + CAP_LOW / 2, c.y - SIZE / 2 - CAP_H, c.y - SIZE / 2 } end
end
local function clear(cells)
    local all = { { -MAIN / 2, MAIN / 2, -MAIN / 2, MAIN / 2 } }
    for _, c in ipairs(cells) do rects(c, all) end
    for i = 1, #all do
        for j = i + 1, #all do
            local a, b = all[i], all[j]
            if a[1] < b[2] and b[1] < a[2] and a[3] < b[4] and b[3] < a[4] then return false end
        end
    end
    return true
end
-- Icons on a circle: the radius grows until no icon and no time lies over another.
local function circle(n, first, step)
    local r, cells = RADIUS, nil
    for _ = 1, 200 do
        cells = {}
        for i = 1, n do
            local a = first - (i - 1) * step
            cells[i] = { x = r * math.cos(a), y = r * math.sin(a), cap = radial(a), tiny = true }
        end
        if clear(cells) then break end
        r = r + 2
    end
    return cells
end
function ns.HudPlaces(n, layout, d, side)
    local cells = {}
    local up = d == "down" or d == "up"
    local sign = (d == "left" or d == "down") and -1 or 1     -- along the list, in screen terms
    if layout == "ring" then
        cells = circle(n, math.pi / 2, n > 0 and 2 * math.pi / n or 0)     -- from the top, clockwise
    elseif layout == "fan" then
        local step = n > 1 and math.min(math.pi / (n - 1), math.pi / 4) or 0
        cells = circle(n, (CENTER[d] or 0) + (n - 1) / 2 * step, step)
    elseif layout == "double" then
        for i = 1, n do
            local along = RADIUS + math.floor((i - 1) / 2) * STEP
            local first = i % 2 == 1
            if up then
                cells[i] = { x = (first and -1 or 1) * STEP / 2, y = sign * along, cap = first and "LEFT" or "RIGHT" }
            else
                cells[i] = { x = sign * along, y = (first and 1 or -1) * STEP / 2, cap = first and "TOP" or "BOTTOM", tiny = true }
            end
        end
    else
        for i = 1, n do
            local along = RADIUS + (i - 1) * STEP
            if up then cells[i] = { x = 0, y = sign * along, cap = side or "RIGHT" }
            else cells[i] = { x = sign * along, y = 0, cap = "BOTTOM", tiny = true } end
        end
    end
    -- the box: the satchel, every icon and every time, so the mouse never leaves it on its way
    local x0, x1, y0, y1 = -MAIN / 2, MAIN / 2, -MAIN / 2, MAIN / 2
    for _, c in ipairs(cells) do
        local l, r, b, t = c.x - SIZE / 2, c.x + SIZE / 2, c.y - SIZE / 2, c.y + SIZE / 2
        local w = c.tiny and CAP_LOW or CAP_SIDE
        if c.cap == "RIGHT" then r = r + w elseif c.cap == "LEFT" then l = l - w
        elseif c.cap == "TOP" then t = t + CAP_H else b = b - CAP_H end
        x0, x1, y0, y1 = math.min(x0, l - GAP), math.max(x1, r + GAP), math.min(y0, b - GAP), math.max(y1, t + GAP)
    end
    return cells, { x = (x0 + x1) / 2, y = (y0 + y1) / 2, w = x1 - x0, h = y1 - y0 }
end
ns.HUD_BOX = { size = SIZE, side = CAP_SIDE, low = CAP_LOW, h = CAP_H, main = MAIN }

-- The flight of the list when it opens: icon i of the cells at the time t since the opening,
-- as x, y and alpha. Every icon leaves the satchel and goes to its place along the shape of
-- the list: straight out in a line or a double list, round the satchel in a ring (from the
-- top, clockwise) and in a fan (from its middle), one a moment after the other.
local FLY, FLY_GAP = 0.22, 0.03
ns.HUD_FLY, ns.HUD_FLY_GAP = FLY, FLY_GAP
function ns.HudFlightTime(n) return n > 0 and FLY + (n - 1) * FLY_GAP or 0 end
function ns.HudFlight(cells, layout, d, i, t)
    local c = cells[i]
    if not c then return nil end
    local p = math.max(0, math.min(1, (t - (i - 1) * FLY_GAP) / FLY))
    if p >= 1 then return c.x, c.y, 1 end
    local e = 1 - (1 - p) ^ 3
    local r = math.sqrt(c.x * c.x + c.y * c.y)
    local a = math.atan2(c.y, c.x)
    local from = a
    if layout == "ring" then
        from = math.pi / 2
        a = math.pi / 2 - (i - 1) * 2 * math.pi / #cells
    elseif layout == "fan" then
        from = CENTER[d] or 0
        local turn = (a - from + math.pi) % (2 * math.pi) - math.pi
        a = from + turn
    end
    local at, far = from + (a - from) * e, r * (0.35 + 0.65 * e)
    return far * math.cos(at), far * math.sin(at), e
end

-- The time a running buff has left now: read with the kit, counted on from there.
local function leftNow(r)
    if not (r and r.left) or (r.state ~= "on" and r.state ~= "soon") then return nil end
    local now = GetTime and GetTime() or 0
    return math.max(0, r.left - (now - (r.at or now)))
end

-- The seconds a fight potion still waits for its cooldown, counted on from the kit's reading.
local function cdNow(r)
    if not (r and r.fight and r.cd and r.cd > 0) then return nil end
    local now = GetTime and GetTime() or 0
    local left = r.cd - (now - (r.at or now))
    return left > 0 and left or nil
end

-- How an icon looks, as plain values: its ring (a fight potion never asks to be drunk, so it
-- has none), the share of it under the dark shade (a buff: how much of it has run out; a
-- potion: how much of its cooldown is left) and whether it breathes (a buff about to end).
function ns.HudLook(r)
    if not r then return { shade = 0 } end
    local look = { shade = 0 }
    if r.fight then
        local cd = cdNow(r)
        if cd then
            look.cd = cd
            look.shade = math.min(1, cd / math.max(r.cdDur or cd, 1))
        end
        return look
    end
    look.ring = ({ bag = "need", soon = "soon", on = "ok" })[r.state]
    local left = leftNow(r)
    if left then
        local it = ns.Item(r.by or r.use or r.pick)
        local dur = it and tonumber(it.dur) or 0
        if dur > 0 then look.shade = math.max(0, math.min(1, 1 - left / dur)) end
        look.pulse = r.state == "soon"
    end
    return look
end

local function tip(self)
    if not GameTooltip then return end
    local r = self.r
    -- never over the list: beside the whole of it
    GameTooltip:SetOwner(fly and fly:IsShown() and fly or self, "ANCHOR_RIGHT")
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
        local cd = not self.isMain and cdNow(r)
        if cd then GameTooltip:AddLine(L.HUD_TIP_CD:format(short(cd)), 0.9, 0.7, 0.3) end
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
    b.time = S.Text(b, 12, S.TEXT, "OUTLINE")
    b.time:SetWordWrap(false)
    -- the shade of time: dark from the top down over what has run out
    b.shade = b:CreateTexture(nil, "ARTWORK", nil, 6)
    b.shade:SetColorTexture(0, 0, 0, 0.62)
    b.shade:SetPoint("TOPLEFT", 2, -2)
    b.shade:SetPoint("TOPRIGHT", -2, -2)
    b.shade:SetHeight(1)
    b.shade:Hide()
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
    -- a click on the satchel uses nothing; its secure handler opens the list in a fight
    main = CreateFrame("Button", "GulliBuffAdvisorHudMain", hud, "SecureHandlerEnterLeaveTemplate")
    main:RegisterForClicks("RightButtonUp")
    main:SetFrameLevel(hud:GetFrameLevel() + 5)
    dress(main, MAIN)
    main.isMain = true
    main:SetPoint("CENTER", hud, "CENTER", 0, 0)
    main:SetIcon("Interface\\AddOns\\Gulli-BuffAdvisor\\icon")
    -- how many things wait, on a red disc
    main.badge = S.Circle(main, 16, S.BAD, "ARTWORK", 7)
    main.badge:SetPoint("CENTER", main, "BOTTOMRIGHT", -4, 5)
    main.badge:Hide()
    if main.count then
        main.count:ClearAllPoints()
        main.count:SetPoint("CENTER", main.badge, "CENTER", 0, 0)
    end
    main:SetScript("OnClick", function(_, btn)
        if moving or btn ~= "RightButton" then return end
        if ns.Toggle then ns.Toggle() end
    end)
    -- hooked, so the template's secure OnEnter runs first
    main:HookScript("OnEnter", function(self)
        ns.HudOpen(true)
        tip(self)
    end)
    -- explicitly protected, so the secure snippet may show it in a fight
    fly = CreateFrame("Frame", "GulliBuffAdvisorHudList", hud, "SecureFrameTemplate")
    fly:SetSize(SIZE, SIZE)
    fly:Hide()
    main:SetFrameRef("list", fly)
    main:SetAttribute("gba-n", 0)
    main:SetAttribute("_onenter", ns.HUD_ENTER)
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

local function ringAlpha(b, a)
    if type(b.ring) ~= "table" then return end
    for _, t in ipairs(b.ring) do if t.SetAlpha then t:SetAlpha(a) end end
end
-- The shade and the cooldown number of an icon: pictures and texts only.
local function shadeOf(b)
    if not (b and b.shade) then return end
    local look = ns.HudLook(b.r)
    local h = math.floor((SIZE - 4) * look.shade + 0.5)
    b.shade:SetShown(h >= 1)
    if h >= 1 then b.shade:SetHeight(h) end
    b:SetMid(look.cd and tiny(look.cd) or "")
    v.pulse[b] = look.pulse or nil
    if not look.pulse then ringAlpha(b, 1) end
end

-- Pictures and texts only: safe in a fight.
local function paint(b, r)
    b.r = r
    local id = r and (r.use or r.by or r.pick)
    b:SetIcon(r and (r.sample and ns.SLOT_ICON[r.slot] or id and ns.ItemIcon(id)) or nil)
    b:SetState(ns.HudLook(r).ring)
    shadeOf(b)
    ns.HudTime(b)
    b:SetCount(r and r.count and r.count > 1 and tostring(r.count) or "")
    b:SetDone(r and r.state == "on" or false)
end

-- The time a buff has left, written beside its icon: whole words beside an upright list, the
-- short form (a cell's tiny) where there is only an icon's width for it. A buff about to end is in the warning colour (and its ring says so too).
function ns.HudTime(b)
    if not (b and b.time) then return end
    local left = leftNow(b.r)
    b.time:SetText(left and (b.tiny and tiny(left) or short(left)) or "")
    local c = b.r and b.r.state == "soon" and S.WARN or S.TEXT
    b.time:SetTextColor(c[1], c[2], c[3], 1)
end

local function paintMain()
    local nxt = not moving and ns.Next() or nil
    main.r = nxt
    local n = 0
    for _, r in ipairs(ns.Kit()) do
        if r.use and (r.state == "bag" or r.state == "soon") and not ns.NOT_NEXT[r.slot] then n = n + 1 end
    end
    main:SetCount(n > 0 and tostring(n) or "")
    if main.badge then main.badge:SetShown(n > 0) end
    v.waiting = n
    main:SetState(n > 0 and "need" or nil)
    return nxt
end

-- Opens or closes the list. It holds secure buttons, so only out of a fight.
function ns.HudOpen(on)
    if not hud or inCombat() then return end
    on = on and true or false
    if on and not (v.shown and v.n > 0) then on = false end
    local was = v.open and fly:IsShown()
    v.open = on
    v.away = 0
    fly:SetShown(on or (moving and v.n > 0) or false)
    if on and not was and not moving and ns.db.hudAnim ~= false and not S.Calm() and v.cells then
        v.fly = 0
        ns.HudFly(0)
    elseif not on then
        ns.HudLand()
    end
end
function ns.HudFlying() return v.fly ~= nil end
-- Every icon at its place, whole: the end of a flight (also when a fight starts or the list is
-- laid out again, so a secure button never stays half way). Only out of a fight.
function ns.HudLand()
    if not v.fly then return end
    v.fly = nil
    if inCombat() or not (v.cells and v.box) then return end
    for i = 1, v.n do
        local b, c = icons[i], v.cells[i]
        if b and c then
            b:ClearAllPoints()
            b:SetPoint("CENTER", fly, "CENTER", c.x - v.box.x, c.y - v.box.y)
            b:SetAlpha(1); b.fade = 1
        end
    end
end
-- A step of the flight. The icons are secure buttons, so they move only out of a fight; a
-- fight that starts lands them first (ns.HudCombat runs before the lockdown).
function ns.HudFly(elapsed)
    if not v.fly then return end
    if inCombat() then v.fly = nil; return end
    v.fly = v.fly + (elapsed or 0)
    if v.fly >= ns.HudFlightTime(v.n) or S.Calm() then ns.HudLand(); return end
    local layoutNow, d = plan(), dir()
    for i = 1, v.n do
        local b = icons[i]
        local x, y, a = ns.HudFlight(v.cells, layoutNow, d, i, v.fly)
        if b and x then
            b:ClearAllPoints()
            b:SetPoint("CENTER", fly, "CENTER", x - v.box.x, y - v.box.y)
            b:SetAlpha(a); b.fade = a
        end
    end
end
function ns.HudIsOpen() return v.open and fly ~= nil and fly:IsShown() end

-- Where the list flies out to, each icon's place in it and the side its time is written on.
local CAP_AT = {
    RIGHT = { "LEFT", "RIGHT", 4, 0, "LEFT" }, LEFT = { "RIGHT", "LEFT", -4, 0, "RIGHT" },
    TOP = { "BOTTOM", "TOP", 0, 2, "CENTER" }, BOTTOM = { "TOP", "BOTTOM", 0, -2, "CENTER" },
}
local function arrange(n)
    local cells, box = ns.HudPlaces(n, plan(), dir(), freeSide())
    v.fly, v.cells, v.box = nil, cells, box
    fly:ClearAllPoints()
    fly:SetSize(box.w, box.h)
    fly:SetPoint("CENTER", hud, "CENTER", box.x, box.y)
    for i = 1, n do
        local b, c = icons[i], cells[i]
        b:ClearAllPoints()
        b:SetPoint("CENTER", fly, "CENTER", c.x - box.x, c.y - box.y)
        b:SetAlpha(1); b.fade = 1
        b.cap, b.tiny = c.cap, c.tiny
        local at = CAP_AT[c.cap]
        b.time:ClearAllPoints()
        b.time:SetPoint(at[1], b, at[2], at[3], at[4])
        b.time:SetJustifyH(at[5])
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
        b.r = r
        aim(b, not moving and not r.sample and ns.UseAction(r) or nil)
        b:Show()
    end
    for i = #rows + 1, #icons do
        aim(icons[i], nil)
        icons[i].r = nil
        icons[i]:Hide()
    end
    v.n = #rows
    main:SetAttribute("gba-n", not moving and v.n or 0)
    arrange(#rows)
    for i, r in ipairs(rows) do paint(icons[i], r) end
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
    if v.fly then ns.HudFly(elapsed) end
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
        for i = 1, v.n do ns.HudTime(icons[i]); shadeOf(icons[i]) end
    end
    -- a buff about to end breathes softly (never with Reduce motion or in a fight)
    if fly:IsShown() and next(v.pulse) then
        v.beat = (v.beat + elapsed) % 2.4
        local a = S.Calm() and 1 or (0.55 + 0.45 * math.abs(math.cos(v.beat / 2.4 * math.pi)))
        for b in pairs(v.pulse) do ringAlpha(b, a) end
    end
end

-- A fight starts (this runs before the lockdown): the flight lands, and a list that is open
-- because the mouse is on it goes on the game's auto hide; a closed one stays closed, and the
-- satchel's secure snippet opens it under the mouse. After the fight our own close takes over.
function ns.HudCombat(on)
    if on then
        ns.HudLand()
        v.away = 0
        if hud and main.Execute and not inCombat() then main:Execute(ns.HUD_KEEP) end
        return
    end
    if hud then
        if main.Execute then main:Execute(ns.HUD_FREE) end
        v.open = fly:IsShown() and v.n > 0 or false
        v.away = 0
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
