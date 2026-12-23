local _, ns = ...
local L = ns.L
local S = ns.Skin
local B = ns.Buffs

-- The Quick Buff bar: one big secure button (also on the key) that casts the next
-- missing buff, and small secure buttons for the ones after it. Out of combat every
-- change in the group re-aims them. In combat the game forbids that, so the big button
-- walks through the list made just before the fight, in restricted code (COMBAT_SNIPPET),
-- and the small buttons keep the target they had.

local MAIN, MINI, GAP = 52, 28, 4
local MINIS = 10
local BUTTON = "GulliGroupBuffsButton"

local bar, main, label, header
local moving = false
local minis = {}
local plan, far, list, byUnit = {}, {}, {}, {}
local built, dirty, pendingKey = false, true, false
local urgent = false      -- a buff came or went: rebuild on the next frame, not the next tick
local layout
local lastCast = {}       -- the unit the last press aimed at, and when
local landed = {}         -- in combat: unit GUID .. spell -> true for our casts that went through
local readyUntil = 0      -- a ready check shows the bar until then
local faded = {}          -- in combat: your own buffs that fell off (spell -> true, told once)
local fadedLine           -- in combat: the caption line naming them
local selfCheck = false   -- in combat: your auras changed, look for a buff that fell off

-- Runs in the game's restricted environment on every click of the big button, before
-- the cast. Outside combat it does nothing (the button is already aimed). In combat it
-- aims the button at the next living unit of the list and moves on, wrapping at the end.
-- It stays on one unit for a global cooldown (gb-held, gb-at), so presses spammed while
-- the cast cannot happen yet do not walk past people nobody buffed.
ns.HOLD = 1.5
ns.COMBAT_SNIPPET = [[
    if not PlayerInCombat() then return end
    if down ~= self:GetAttribute("gb-down") then return end
    local n = self:GetAttribute("gb-count") or 0
    local now = GetTime and GetTime()
    local held, at = self:GetAttribute("gb-held"), self:GetAttribute("gb-at")
    if now and held and at and now - at < ]] .. ns.HOLD .. [[ then
        local unit = self:GetAttribute("gb-unit" .. held)
        if unit and SecureCmdOptionParse("[@" .. unit .. ",exists,nodead] ok") == "ok" then
            self:SetAttribute("spell", self:GetAttribute("gb-spell" .. held))
            self:SetAttribute("unit", unit)
            return
        end
    end
    local i = self:GetAttribute("gb-index") or 1
    for _ = 1, n do
        if i > n then i = 1 end
        local unit = self:GetAttribute("gb-unit" .. i)
        if unit and SecureCmdOptionParse("[@" .. unit .. ",exists,nodead] ok") == "ok" then
            self:SetAttribute("spell", self:GetAttribute("gb-spell" .. i))
            self:SetAttribute("unit", unit)
            self:SetAttribute("gb-index", i + 1)
            self:SetAttribute("gb-held", i)
            self:SetAttribute("gb-at", now)
            return
        end
        i = i + 1
    end
    return false
]]

local function keyDown()
    return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and true or false
end

-- A unit's name, or the unit token while the game hides the name.
local function nameOf(unit)
    return ns.Ask(UnitName, unit) or unit
end

local function who(e)
    local name = e.name or nameOf(e.unit)
    if e.group and e.covers and e.covers > 1 then
        return L.NEXT_GROUP:format(e.spell, name, e.covers - 1)
    end
    return L.NEXT:format(e.spell, name)
end

local function guidOf(unit)
    return unit and ns.Ask(UnitGUID, unit) or nil
end

local function done(e)
    if not e then return false end
    -- In combat the game may hide other players' auras: trust our own cast that went through.
    local g = e.guid or guidOf(e.unit)
    if g and landed[g .. "|" .. (e.spell or "")] then return true end
    if not e.names then return false end
    local auras = ns.Auras(e.unit, e.names)
    return auras and ns.Present(e.names, auras, 0) or false
end

---- Building --------------------------------------------------------------------

local function iconOn(b, size)
    S.HudIcon(b, size)
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetColorTexture(1, 1, 1, 0.15)
    S.RoundMask(b, h, S.ROUND_SQ)
end

local function tooltip(b, text)
    if not GameTooltip or not text then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:SetText(text)
    GameTooltip:Show()
end

local function now() return GetTime and GetTime() or 0 end

-- Remembers where a press went, so a failed cast can skip that unit for a while.
local function noteCast(self)
    lastCast.unit, lastCast.t = self:GetAttribute("unit"), now()
    lastCast.spell = self:GetAttribute("spell")
    lastCast.guid = guidOf(lastCast.unit)
end

local function savePoint()
    if not bar then return end
    local p, _, rel, x, y = bar:GetPoint()
    ns.DB().point = { p, x, y, rel }
end

local function build()
    local d = ns.DB()
    bar = CreateFrame("Frame", "GulliGroupBuffsBar", UIParent)
    bar:SetSize(MAIN + 160, MAIN)
    local p = d.point or { "CENTER", 0, -180 }
    bar:SetPoint(p[1], UIParent, p[4] or p[1], p[2], p[3])
    S.Mover(bar, { label = L.TITLE, hint = L.DRAG,
        save = function() savePoint() end,
        reset = function()
            if InCombatLockdown() then return end
            ns.DB().point = nil
            bar:ClearAllPoints()
            bar:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
        end })

    header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    main = CreateFrame("Button", BUTTON, bar, "SecureActionButtonTemplate")
    iconOn(main, MAIN)
    main:SetPoint("TOPLEFT")
    main:RegisterForClicks("AnyUp", "AnyDown")
    main:SetAttribute("type", "spell")
    header:WrapScript(main, "OnClick", ns.COMBAT_SNIPPET)
    main:HookScript("OnClick", function(self) dirty = true; noteCast(self) end)
    main:SetScript("OnEnter", function(self)
        local e = self.entry
        tooltip(self, (e and who(e) or L.ALL_DONE) .. "\n|cff8c8c94" .. L.TIP_MAIN .. "|r")
    end)
    main:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- What the big button casts and on whom, in a panel beside it.
    label = S.HudCaption(bar, MAIN)
    label:SetPoint("TOPLEFT", main, "TOPRIGHT", -1, 0)

    built = true
end

-- One small button, built when a buff first needs it (layout() runs only out of combat).
local function mini(i)
    local m = minis[i]
    if m then return m end
    m = CreateFrame("Button", BUTTON .. "Mini" .. i, bar, "SecureActionButtonTemplate")
    iconOn(m, MINI)
    m:SetPoint("TOPLEFT", main, "BOTTOMLEFT", (i - 1) * (MINI + GAP), -GAP - 1)
    m:RegisterForClicks("AnyUp", "AnyDown")
    m:SetAttribute("type", "spell")
    m:HookScript("OnClick", function(self) dirty = true; noteCast(self) end)
    m:SetScript("OnEnter", function(self) tooltip(self, self.entry and who(self.entry)) end)
    m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    m:Hide()
    minis[i] = m
    return m
end

-- The hub's Unlock mode: the mover over the bar, and the bar shows so it can be placed. The
-- bar is built here when it was not yet (a login in a fight), so the first Unlock places it too.
function ns.Move(on)
    moving = on and true or false
    -- The bar's buttons are secure: in a fight layout() would change their attributes, so the
    -- bar waits for PLAYER_REGEN_ENABLED, which lays it out again.
    if InCombatLockdown() then return end
    if not built then build(); ns.ApplyKey() end
    layout()
end

-- The bar for the hub's Unlock mode.
function ns.BarFrame()
    if not built and not InCombatLockdown() then build(); ns.ApplyKey() end
    return bar
end

---- Keybind ---------------------------------------------------------------------

function ns.ApplyKey()
    if not built then return end
    if InCombatLockdown() then pendingKey = true; return end
    pendingKey = false
    ClearOverrideBindings(bar)
    local key = ns.DB().key
    if key then S.BindKey(bar, true, key, BUTTON, "LeftButton") end
end

---- Showing the plan ------------------------------------------------------------

local function aim(b, e)
    b.entry = e
    b:SetAttribute("spell", e and e.spell or nil)
    b:SetAttribute("unit", e and e.unit or nil)
end

local function paint(b, e, fallback)
    b:SetIcon(e and e.icon or fallback)
    b:SetDone(done(e))
end

-- The marks on the party and raid frames: the icon of the first buff a unit misses.
-- Only textures of our own on top of those frames; nothing of theirs changes.
local marks = setmetatable({}, { __mode = "k" })

-- Party and raid frames of other addons (HealKit, ElvUI, ...): any frame whose "unit"
-- attribute is a party or raid unit. Finding them walks every frame of the game, so it runs
-- only in a group: a second after the group changed or the world loaded, and once more
-- SCAN_GAP seconds later for frames built late. Never on a clock.
local others, SCAN_GAP = setmetatable({}, { __mode = "k" }), 5
local scannedAt, scanAt, scanAgain

local function groupUnit(unit)
    return type(unit) == "string" and (unit:match("^party%d+$") or unit:match("^raid%d+$")) and true or false
end

local function scanFrames()
    for k in pairs(others) do others[k] = nil end
    if not EnumerateFrames or ns.Size() == "solo" then return end
    scannedAt = now()
    local f, n = EnumerateFrames(), 0
    while f and n < 50000 do
        n = n + 1
        local forbidden = f.IsForbidden and f:IsForbidden()
        if not forbidden and f.GetAttribute then
            local ok, unit = pcall(f.GetAttribute, f, "unit")
            if ok and groupUnit(unit) then others[f] = true end
        end
        f = EnumerateFrames(f)
    end
end
ns.ScanFrames = scanFrames

-- Look again in a second: after a roster change the other addons build or reuse their frames.
function ns.RescanFrames()
    scanAt = math.max(now() + 1, (scannedAt or -SCAN_GAP) + SCAN_GAP)
    scanAgain = true
end

local function eachGroupFrame(fn)
    local blizz = {}
    local function add(f) if f then blizz[f] = true; fn(f, f.displayedUnit or f.unit, "TOPRIGHT") end end
    for i = 1, 5 do add(_G["CompactPartyFrameMember" .. i]) end
    for i = 1, 40 do add(_G["CompactRaidFrame" .. i]) end
    for g = 1, 8 do
        for m = 1, 5 do add(_G["CompactRaidGroup" .. g .. "Member" .. m]) end
    end
    for f in pairs(others) do
        if not blizz[f] then
            local ok, unit = pcall(f.GetAttribute, f, "unit")
            -- Their own icons often sit top right: ours goes bottom right.
            fn(f, ok and groupUnit(unit) and unit or nil, "BOTTOMRIGHT")
        end
    end
end

local function paintMarks()
    local on = ns.DB().marks
    if on and scanAt and now() >= scanAt and not InCombatLockdown() then
        scanFrames()
        scanAt, scanAgain = scanAgain and now() + SCAN_GAP or nil, false
    end
    on = on and next(byUnit) ~= nil
    eachGroupFrame(function(f, unit, corner)
        local icon
        if on and type(unit) == "string" and ns.Ask(UnitExists, unit) then
            for u, ic in pairs(byUnit) do
                if ns.Ask(UnitIsUnit, u, unit) then icon = ic; break end
            end
        end
        local t = marks[f]
        if icon and not t and not InCombatLockdown() then
            t = f:CreateTexture(nil, "OVERLAY", nil, 7)
            t:SetSize(14, 14)
            t:SetPoint(corner, -2, corner == "TOPRIGHT" and -2 or 2)
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            S.RoundMask(f, t)
            marks[f] = t
        end
        if t then
            t:SetTexture(icon)
            t:SetShown(icon ~= nil)
        end
    end)
end
ns.PaintMarks = paintMarks

-- Red: something to cast now; yellow: only out of reach or skipped; green: all done.
local function state()
    local n = #plan + #far
    main:SetCount(n > 1 and ("+" .. (n - 1)) or "")
    local st = "ok"
    if #plan > 0 then st = "need" elseif n > 0 or ((ns.info or {}).skipped or 0) > 0 then st = "soon" end
    main:SetState(st)
    main:SetKey(ns.DB().key)
end

function layout()
    local d = ns.DB()
    local shown = 0
    for i = 1, MINIS do
        local e = d.show ~= "never" and plan[i + 1] or nil
        if e then
            local m = mini(i)
            shown = i
            aim(m, e)
            paint(m, e)
            m:Show()
        elseif minis[i] then
            aim(minis[i], nil)
            minis[i]:Hide()
        end
    end
    label:SetShown(d.labels ~= false)
    local cap = label:IsShown() and (label:GetWidth() or 120) - 1 or 0
    bar:SetWidth(math.max(MAIN + cap, shown * (MINI + GAP)))
    bar:SetHeight(MAIN + (shown > 0 and (GAP + 1 + MINI) or 0))
    local move = moving
    bar:SetMoving(move and not InCombatLockdown())
    local show = move
    if not show and d.who ~= "off" and d.show ~= "never" then
        if readyUntil > now() and #plan + #far > 0 then show = true
        elseif ns.PlaceOK() then show = d.show == "always" or #plan > 0 end
    end
    bar:SetShown(show)
end

-- The first reason why there is nothing to cast, as a line.
local function reason()
    local st = ns.Status(plan, far)[1]
    if not st then return nil end
    return st[2] and L[st[1]]:format(st[2]) or L[st[1]]
end

-- The caption beside the big button: the spell, then on whom (in the class colour) and the
-- extra line (out of range, the combat list).
local function caption(e, extra)
    if fadedLine then extra = extra and (extra .. "  " .. fadedLine) or fadedLine end
    local sub
    if e then
        local name = e.name or nameOf(e.unit)
        local _, class = ns.Ask(UnitClass, e.unit)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then name = S.Hex({ c.r, c.g, c.b }) .. name .. "|r" end
        if e.group and e.covers and e.covers > 1 then name = name .. " +" .. (e.covers - 1) end
        sub = name
    end
    if extra then sub = sub and (sub .. "  " .. S.Hex(S.FAINT) .. extra .. "|r") or extra end
    label:Set(e and e.spell or reason() or L.ALL_DONE, sub)
end

function ns.Refresh()
    if not built then return end
    dirty = false
    if InCombatLockdown() then
        -- Only the look may change now: dim what got buffed, show where the key is.
        local n = main:GetAttribute("gb-count") or 0
        local i = main:GetAttribute("gb-index") or 1
        -- Within a global cooldown of the last aim, the next press goes to the same unit.
        local held, at = main:GetAttribute("gb-held"), main:GetAttribute("gb-at")
        if held and at and now() - at < ns.HOLD then i = held end
        if i > n then i = 1 end
        local e = list[i]
        if selfCheck then
            selfCheck = false
            ns.CheckFaded()
        end
        paint(main, e, "Interface\\Icons\\INV_Misc_QuestionMark")
        for _, m in ipairs(minis) do
            if m.entry then paint(m, m.entry) end
        end
        -- Everything on the list got its buff: say so instead of naming someone who has it.
        local left = 0
        for _, x in ipairs(list) do if not done(x) then left = left + 1 end end
        if n > 0 and left == 0 then
            main:SetState("ok")
            caption(nil, L.COMBAT_N:format(n, n))
        else
            caption(e, n > 0 and L.COMBAT_N:format(i, n) or L.COMBAT_OFF)
        end
        paintMarks()
        return
    end
    plan, far, byUnit = ns.Plan()
    byUnit = byUnit or {}
    local e = plan[1]
    aim(main, e)
    main:SetAttribute("gb-down", keyDown())
    main:SetAttribute("gb-count", 0)
    paint(main, e, "Interface\\RaidFrame\\ReadyCheck-Ready")
    caption(e, #far > 0 and L.FAR:format(#far) or nil)
    state()
    layout()
    paintMarks()
end

-- In a fight the key keeps the list from before it, so a buff of yours that falls off
-- cannot be cast by it: say so once (a notice and the caption), to cast it by hand.
function ns.CheckFaded()
    if not ns.DB().fadeAlert then fadedLine = nil; return end
    local names = {}
    for _, e in ipairs(ns.SelfFaded(list)) do
        names[#names + 1] = e.spell
        if not faded[e.spell] then
            faded[e.spell] = true
            ns.ShowFaded(e)
        end
    end
    fadedLine = #names > 0 and (S.Hex(S.BAD) .. L.FADED:format(table.concat(names, ", ")) .. "|r") or nil
end

function ns.ShowFaded(e)
    if not S.Toast then return end
    S.Toast({ key = "faded", icon = e.icon, kind = "warn", title = L.FADED_TITLE:format(e.spell),
        text = L.FADED_TEXT, seconds = 8 })
end

-- The last moment before the lockdown: hand the list to the big button.
local function enterCombat()
    if not built then return end
    ns.Refresh()
    local d = ns.DB()
    list = d.combat and ns.CombatList(plan, far) or {}
    for i, e in ipairs(list) do
        -- Who it was when the fight began: "target" may point at someone else later.
        e.guid = guidOf(e.unit)
        e.name = ns.Ask(UnitName, e.unit)
        main:SetAttribute("gb-spell" .. i, e.spell)
        main:SetAttribute("gb-unit" .. i, e.unit)
    end
    main:SetAttribute("gb-count", #list)
    main:SetAttribute("gb-index", 1)
    main:SetAttribute("gb-held", nil)
    main:SetAttribute("gb-at", nil)
    for k in pairs(faded) do faded[k] = nil end
    fadedLine, selfCheck = nil, false
end
ns.EnterCombat = enterCombat

---- Events ----------------------------------------------------------------------

local GROUP_UNIT = { player = true, target = true }

local driver = CreateFrame("Frame")
local events = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "UNIT_AURA",
    "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_INVENTORY_CHANGED", "CVAR_UPDATE", "PLAYER_ROLES_ASSIGNED",
    "UI_ERROR_MESSAGE", "READY_CHECK", "UPDATE_MOUSEOVER_UNIT", "PLAYER_UPDATE_RESTING",
    "ZONE_CHANGED_NEW_AREA", "UNIT_PET", "UNIT_POWER_UPDATE" }

-- Errors after a press that mean "not this unit for now". Out of range is not here:
-- the range check already handles it.
local function failMessages()
    local set = {}
    for _, k in ipairs({ "SPELL_FAILED_LINE_OF_SIGHT", "SPELL_FAILED_AURA_BOUNCED", "SPELL_FAILED_BAD_TARGETS",
        "SPELL_FAILED_TARGET_AURASTATE", "SPELL_FAILED_BAD_IMPLICIT_TARGETS", "ERR_INVALID_ATTACK_TARGET" }) do
        if _G[k] then set[_G[k]] = true end
    end
    return set
end
for _, ev in ipairs(events) do driver:RegisterEvent(ev) end
if driver.RegisterUnitEvent then driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
else driver:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end

driver:SetScript("OnEvent", function(_, event, unit, ...)
    if ns.broken then return end
    if event == "PLAYER_LOGIN" then
        if InCombatLockdown() then return end
        build()
        ns.ApplyKey()
        ns.Refresh()
    elseif event == "PLAYER_REGEN_DISABLED" then
        enterCombat()
    elseif event == "PLAYER_REGEN_ENABLED" then
        for k in pairs(landed) do landed[k] = nil end   -- out of combat the auras tell
        for k in pairs(faded) do faded[k] = nil end
        fadedLine, selfCheck = nil, false
        if not built then build(); pendingKey = true end
        if pendingKey then ns.ApplyKey() end
        ns.Refresh()
    elseif event == "UI_ERROR_MESSAGE" then
        local msg = ...
        if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then msg = nil end
        -- A stronger buff is already on (Camp Benefits and the like): not that buff there for now.
        if lastCast.unit and lastCast.spell and now() - (lastCast.t or 0) < 1.5
            and msg ~= nil and msg == _G.SPELL_FAILED_AURA_BOUNCED then
            ns.Bounced(lastCast.unit, lastCast.spell)
            dirty = true
        end
        if lastCast.unit and lastCast.unit ~= "player" and now() - (lastCast.t or 0) < 1.5
            and type(msg) == "string" and failMessages()[msg] then
            ns.Skip(lastCast.unit)
            lastCast.unit = nil
            dirty = true
        end
    elseif event == "READY_CHECK" then
        if ns.DB().readyCheck and not InCombatLockdown() then
            ns.Refresh()
            if #plan + #far > 0 then
                readyUntil = now() + 40
                if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
                layout()
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- Our own press that went through: that unit has the buff now, even if its auras are hidden.
        local spellID = select(2, ...)
        if unit == "player" and lastCast.guid and lastCast.spell and now() - (lastCast.t or 0) < 1.5
            and spellID and not (issecretvalue and issecretvalue(spellID))
            and ns.SpellName(spellID) == lastCast.spell then
            landed[lastCast.guid .. "|" .. lastCast.spell] = true
            ns.Thanked(lastCast.guid)
            dirty = true
        end
    elseif event == "UNIT_POWER_UPDATE" then
        if unit == "player" and (ns.DB().mana or 0) > 0 then dirty = true end
    elseif event == "UNIT_AURA" then
        if unit == "player" and not InCombatLockdown() then ns.NoteBuffs((...)) end
        if unit and (GROUP_UNIT[unit] or unit:find("^party%d") or unit:find("^raid%d")) then
            dirty = true
            -- Out of combat a new or lost buff shows at once; in combat the plan is fixed anyway.
            if not InCombatLockdown() then urgent = true
            elseif unit == "player" then selfCheck, urgent = true, true end
        end
    else
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then ns.RescanFrames() end
        dirty = true
    end
end)

-- Events mark the plan dirty; it is rebuilt at most five times a second, and on the next
-- frame when a buff came or went out of combat (many auras in one frame: one rebuild). Once a second
-- it is rebuilt anyway, for range and for buffs that run low without an event.
local since, tick = 0, 0
driver:SetScript("OnUpdate", function(_, elapsed)
    since, tick = since + elapsed, tick + elapsed
    if urgent and dirty then
        urgent, since = false, 0
        ns.Refresh()
        return
    end
    if since < 0.2 then return end
    since = 0
    if tick >= 1 then
        tick = 0
        dirty = true      -- in combat too: the shown unit moves on when a hold ends
    end
    if dirty then ns.Refresh() end
end)

---- Settings window -------------------------------------------------------------

local W, H = S.NARROW_W, 580
local I = "Interface\\Icons\\"
local win, scroll, keyButton
local grids = {}

-- The settings are small cells in two columns (S.SettingGrid), so most of them show at once.
-- icon: a game icon path, or a function of the current value that gives one (or nil).
-- refill: the other cells show something else after a change of this one.
-- label: a key of the texts (then the cell has its short name and its tooltip), or a text.
local function option(label, get, values, text, icon, refill)
    return { key = L[label] ~= label and label or nil, label = L[label], get = function() return get() end, set = function(v) get(v) end, values = values,
             text = text, icon = icon, valueIcon = type(icon) == "function" and icon or nil, refill = refill }
end

-- An on/off setting: a switch, never a Yes/No button.
local function toggle(label, get, icon, refill)
    return { key = L[label] ~= label and label or nil, label = L[label], get = function() return get() end, set = function(v) get(v) end, icon = icon,
             refill = refill }
end

local function spellIcon(id) return id and ns.SpellIcon(id) end

local function dbValue(key)
    return function(v)
        local d = ns.DB()
        if v ~= nil then d[key] = v end
        return d[key]
    end
end

-- When the bar shows: missing or always. Hiding it is the hub's switch (Frames on screen); while
-- it is hidden the choice is kept for when it comes back.
local function showValue(v)
    local d = ns.DB()
    if v ~= nil then
        if d.show == "never" then d.showWas = v else d.show = v end
    end
    if d.show == "never" then return d.showWas or "missing" end
    return d.show
end

local function blessValue(key)
    return function(v)
        local d = ns.DB()
        if v ~= nil then d.bless[key] = v end
        local cur = d.bless[key]
        if cur == nil then cur = B.BLESS_DEFAULT[key] end
        return cur
    end
end

local function blessingName(key)
    if key == "off" then return L.NONE end
    if key == "class" then return L.BY_CLASS end
    for _, b in ipairs(B.BLESSINGS) do
        if b.key == key then return ns.SpellName(b.id) or key end
    end
    return key
end

local function className(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[class] or class
end

local CHOICE_LABEL = { shield = "SHIELD", weapon = "WEAPON", magearmor = "ARMOR", lockarmor = "ARMOR",
    aura = "AURA", aspect = "ASPECT" }

local function famLabel(f)
    if f.who == "blessing" then return L.BLESSINGS end
    if f.choice then return L[CHOICE_LABEL[f.choice]] end
    return ns.SpellName(f.id) or f.key
end

-- The group size whose settings the window edits (perSize on); the current one at first.
local editSize

local function sizeValue(key)
    return function(v)
        local d = ns.DB()
        if not d.perSize then
            if v ~= nil then d[key] = v end
            return d[key]
        end
        local t = d.size[editSize or ns.Size()]
        if v ~= nil then t[key] = v end
        local cur = t[key]
        if cur == nil then cur = d[key] end
        return cur
    end
end

local function rowList()
    local list = {
        { kind = "header", label = L.QUICK },
        option("WHO", dbValue("who"), ns.WHO, function(v) return L["WHO_" .. v] end,
            I .. "Spell_Holy_PrayerOfHealing02"),
        option("SHOW", showValue, ns.SHOW_PICK, function(v) return L["SHOW_" .. v] end,
            I .. "INV_Misc_Spyglass_02"),
        toggle("COMBAT", dbValue("combat"), I .. "Ability_Warrior_OffensiveStance"),
        toggle("FADE_ALERT", dbValue("fadeAlert"), I .. "Spell_Shadow_DeadofNight"),
        { kind = "key", key = "KEY", label = L.KEY, icon = I .. "INV_Gizmo_01" },
        option("WHERE", dbValue("where"), ns.WHERE, function(v) return L["WHERE_" .. v] end,
            I .. "INV_Misc_Map_01"),
        toggle("READY", dbValue("readyCheck"), I .. "INV_Misc_Bell_01"),
        toggle("MARKS", dbValue("marks"), I .. "Ability_Hunter_MarkedForDeath"),
        toggle("LABELS", dbValue("labels"), I .. "INV_Misc_Note_01"),
        { kind = "header", label = L.TARGETS },
        toggle("PETS", dbValue("pets"), I .. "Ability_Hunter_BeastCall"),
        toggle("FOCUS", dbValue("focus"), I .. "Ability_Hunter_SniperShot"),
        toggle("THANK", dbValue("thank"), I .. "Spell_Holy_SealOfSalvation"),
        option("RAID_GROUPS", dbValue("raidGroups"), ns.RAID_GROUPS,
            function(v) return v == "all" and L.RAID_ALL or L.RAID_N:format(v) end, I .. "INV_Banner_02"),
        option("MANA", dbValue("mana"), ns.MANA,
            function(v) return v == 0 and L.MANA_OFF or L.MANA_N:format(v) end, I .. "INV_Potion_76"),
        { kind = "header", label = L.TIMING },
        toggle("PER_SIZE", dbValue("perSize"), I .. "Spell_Nature_TimeStop", true),
        option("SIZE_EDIT", function(v)
            if v ~= nil then editSize = v end
            return editSize or ns.Size()
        end, ns.SIZES, function(v) return L["SIZE_" .. v] end, I .. "Achievement_GuildPerk_EverybodysFriend", true),
        option("LOW", sizeValue("low"), ns.LOW,
            function(v) return v == 0 and L.LOW_GONE or L.LOW_MIN:format(v / 60) end,
            I .. "INV_Misc_PocketWatch_01"),
        option("GROUP", sizeValue("groupMin"), ns.GROUP_MIN,
            function(v) return v == 0 and L.GROUP_NEVER or L.GROUP_N:format(v) end,
            I .. "Spell_Holy_PrayerOfFortitude"),
    }
    -- which size is edited matters only while each size has its own settings
    for _, o in ipairs(list) do
        if o.key == "SIZE_EDIT" then o.when = function() return ns.DB().perSize == true end end
    end
    local _, class = UnitClass("player")
    local fams = B.CLASS[class]
    list[#list + 1] = { kind = "header", label = L.WATCH }
    if not fams then
        list[#list + 1] = { kind = "note", label = L.NO_BUFFS }
        return list
    end
    local race = UnitRace and select(2, UnitRace("player"))
    for _, f in ipairs(fams) do
        local id = f.id
        local shown = not f.race or f.race == race or ns.Known(f.id)
        for _, r in ipairs(f.ranks or {}) do shown = shown or ns.Known(r) end
        if shown then
            if f.who == "blessing" then id = B.BLESSINGS[1].id
            elseif f.choice then id = B.CHOICES[f.choice][1].id end
            list[#list + 1] = toggle(famLabel(f), function(v)
                local d = ns.DB()
                if v ~= nil then d.watch[f.key] = v end
                local on = d.watch[f.key]
                if on == nil then on = not f.off end
                return on
            end, spellIcon(id))
        end
    end
    local opts = false
    local function classHeader()
        if not opts then list[#list + 1] = { kind = "header", label = L.CLASS_OPTS } end
        opts = true
    end
    -- One row per pick-one family: "auto" (where it is the default), each spell, none.
    for _, f in ipairs(fams) do
        if f.choice then
            classHeader()
            local keys, byKey = {}, {}
            if B.CHOICE_DEFAULT[f.choice] == "auto" then keys[1] = "auto" end
            for _, c in ipairs(B.CHOICES[f.choice]) do keys[#keys + 1] = c.key; byKey[c.key] = c end
            keys[#keys + 1] = "off"
            list[#list + 1] = option(famLabel(f), dbValue(f.choice), keys,
                function(v)
                    if v == "auto" then return L.AUTO end
                    if v == "off" then return L.NONE end
                    return byKey[v] and ns.SpellName(byKey[v].id) or v
                end,
                function(v) return byKey[v] and spellIcon(byKey[v].id) end)
        end
    end
    if class == "DRUID" then
        classHeader()
        list[#list + 1] = option("THORNS", dbValue("thorns"), ns.THORNS,
            function(v) return L["THORNS_" .. v] end, spellIcon(467))
    end
    return list
end

-- A paladin's assignment, first on the page (owner, 2026-12-13: raids give each paladin a
-- blessing per class): one row per class, then the roles, which win over the class.
local function assignRows()
    local plain = { "off" }
    for _, b in ipairs(B.BLESSINGS) do plain[#plain + 1] = b.key end
    local roleValues = { "class" }
    for _, k in ipairs(plain) do roleValues[#roleValues + 1] = k end
    local function blessIcon(v)
        for _, b in ipairs(B.BLESSINGS) do if b.key == v then return spellIcon(b.id) end end
    end
    local list = { { kind = "header", label = L.ASSIGN } }
    for _, c in ipairs(B.CLASSES) do
        list[#list + 1] = option(className(c), blessValue(c), plain, blessingName, blessIcon)
    end
    list[#list + 1] = option("TANKS", blessValue("TANK"), roleValues, blessingName, blessIcon)
    list[#list + 1] = option("HEALERS", blessValue("HEALER"), roleValues, blessingName, blessIcon)
    return list
end

local fillRows

local function keyText()
    local key = ns.DB().key
    return key and (GetBindingText and GetBindingText(key) or key) or L.KEY_NONE
end

local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }

-- The mouse buttons a key can be: the wheel and the extra buttons, never left or right, which
-- click the button itself (a player asked for the wheel).
local MOUSE_KEY = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function capture(b, on)
    -- In a fight the game refuses SetPropagateKeyboardInput, so the button would swallow every key.
    if on and InCombatLockdown() then return end
    b.capturing = on
    b:EnableKeyboard(on)
    if b.EnableMouseWheel then b:EnableMouseWheel(on) end
    if b.SetPropagateKeyboardInput and not InCombatLockdown() then b:SetPropagateKeyboardInput(not on) end
    b:SetText(on and L.KEY_PRESS or keyText())
end

-- Saves a captured key with the modifiers held, then binds it (after a fight when in one).
local function takeKey(b, key)
    local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
    ns.DB().key = S.KeyBase(mods .. key)
    ns.ApplyKey()
    if InCombatLockdown() then print("|cff9ad0ffGulli-GroupBuffs|r: " .. L.AFTER_COMBAT) end
    capture(b, false)
end

local function makeKeyButton(parent)
    local b = S.Button(parent, 130, 24)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    b:SetScript("OnClick", function(self, mouse)
        if self.capturing and MOUSE_KEY[mouse] then
            takeKey(self, MOUSE_KEY[mouse])
        elseif MOUSE_KEY[mouse] then
            return
        elseif mouse == "RightButton" then
            ns.DB().key = nil
            capture(self, false)
            ns.ApplyKey()
        else
            capture(self, not self.capturing)
        end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.capturing then return end
        takeKey(self, delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    -- An OnMouseWheel script turns the wheel on; off again, so the page still scrolls over it.
    if b.EnableMouseWheel then b:EnableMouseWheel(false) end
    b:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIER[key] then return end
        if key ~= "ESCAPE" then takeKey(self, key) else capture(self, false) end
    end)
    b:RegisterEvent("PLAYER_REGEN_DISABLED")
    b:SetScript("OnEvent", function(self) if self.capturing then capture(self, false) end end)
    ns.keyButton = b
    return b
end

-- Shows each cell's current value.
function fillRows()
    for _, g in ipairs(grids) do g:Refresh() end
    if keyButton then capture(keyButton, false) end
end

-- A cell's short name (S_<KEY>, when the full one is long) and what the setting does (TIP_<KEY>).
local function words(key)
    local short, tip = L["S_" .. key], L["TIP_" .. key]
    return short ~= "S_" .. key and short or L[key], tip ~= "TIP_" .. key and tip or nil
end

-- Every setting in one grid of small cells, section by section; the class does not change, so
-- this runs once.
local function buildRows()
    local child = scroll.child
    local width = child:GetWidth()
    local card = S.Card(child)
    card:SetPoint("TOPLEFT")
    card:SetWidth(width)
    local opts, note = {}, nil
    local rows = rowList()
    local _, myClass = UnitClass("player")
    if myClass == "PALADIN" then
        local first = assignRows()
        for _, r in ipairs(rows) do first[#first + 1] = r end
        rows = first
    end
    for _, data in ipairs(rows) do
        if data.kind == "header" then
            opts[#opts + 1] = { head = data.label }
        elseif data.kind == "note" then
            note = data.label
        else
            if data.kind == "key" then
                keyButton = makeKeyButton(card.body)
                data.control = keyButton
            end
            if data.key then data.label, data.tip = words(data.key) end
            local refill = data.refill
            data.onChange = function()
                if refill then fillRows() end
                dirty = true
            end
            opts[#opts + 1] = data
        end
    end
    local g, h = S.SettingGrid(card.body, width - 2 * S.INSET, opts)
    g:SetPoint("TOPLEFT")
    grids[#grids + 1] = g
    -- under the cells: that the class has nothing to watch, and the macro for a bar button
    for _, text in ipairs({ note or false, L.MACRO }) do
        if text then
            local t = S.Note(card.body, 12)
            t:SetPoint("TOPLEFT", 4, -(h + 8))
            t:SetPoint("RIGHT", -4, 0)
            t:SetText(text)
            h = h + 24
        end
    end
    local total = card:Fit(h)
    child:SetHeight(total)
    scroll:Update(total)
    return total
end

local function buildWindow()
    win = S.Window("GulliGroupBuffsSettings", L.TITLE, W, H)
    scroll = S.Scroll(win.body)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    scroll.child:SetWidth(win.inner[1] - 12)
    -- as high as its settings, up to the height the hub gives a module
    S.FitWindow(win, math.min(buildRows(), S.DOCK_H - S.HEADER_H - 2 * S.PAD))
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then
        fillRows()
        scroll:Top()
    end
end

-- The settings window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not win then
        buildWindow()
        -- In the hub the window is shown by the hub, not by ns.Toggle.
        win:HookScript("OnShow", function(self)
            if not self.docked then return end
            fillRows()
            scroll:Top()
        end)
    end
    return win
end
