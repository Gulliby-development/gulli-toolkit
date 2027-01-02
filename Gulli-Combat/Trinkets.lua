-- Trinkets: the two worn ones with their cooldowns and the time their effect runs. A left click (or a
-- key) uses one through the game's secure button, a right click opens the others in the bags. The game
-- changes a trinket out of a fight only, so a pick in a fight waits for its end.
--
-- Each talent tab has its own lists: a priority list per slot, saved pairs, favourites and hidden ones.
-- With `autoTrinket13`/`autoTrinket14` (off at first) the first ready one of the slot's list goes on by
-- itself, out of a fight and never while the worn one still works. What a trinket's use does is in
-- Rules/TrinketData.lua. The rules follow HIVE Combat (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local L = ns.L
local S = ns.Skin
local R = ns.Gear
local USE, MOUNT = ns.Rules.TRINKET_USE, ns.Rules.TRINKET_MOUNT

local T = { ICON = 36, MENU = 30, ACROSS = 6, LOCK = 30, STOP = 0, LIST_MAX = 8, PAIRS = 4,
            STEP = 2, SETTLE = 5, TRIES = 3, REST = 30, MARGIN = 2, UNKNOWN = 90 }
ns.Trinkets = T

local function itemIcon(id)
    return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil
end
local worn = R.Worn
local function other(slot) return slot == 13 and 14 or 13 end
function T.Name(id)
    return id and C_Item and C_Item.GetItemNameByID and ns.Str(C_Item.GetItemNameByID(id)) or "..."
end
local asked = {} -- slot -> what we asked the game to put there
local function equip(id, slot)
    asked[slot] = id
    if worn(other(slot)) == id then asked[other(slot)] = worn(slot) end -- the two trade places
    if C_Item and C_Item.EquipItemByName then C_Item.EquipItemByName(id, slot) elseif EquipItemByName then EquipItemByName(id, slot) end
end
local function gone() return UnitIsDeadOrGhost ~= nil and ns.Game.Plain(UnitIsDeadOrGhost("player")) == true end

-- The lists of a talent tab -------------------------------------------------------------------------

-- cdb.trinkets[tab] = { [13] = { ids }, [14] = { ids }, pairs, fav, hide }; T.STOP in a list ends the
-- search there. Read as a save that may be broken.
local function ids(t)
    local out, seen = {}, {}
    for _, id in ipairs(type(t) == "table" and t or {}) do
        id = ns.Num(id)
        if id and id >= 0 and not seen[id] and #out < T.LIST_MAX then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    return out
end
local function marks(t)
    local out = {}
    for id, on in pairs(type(t) == "table" and t or {}) do if ns.Num(id) and on == true then out[id] = true end end
    return out
end
function T.Mend()
    local was = type(ns.cdb.trinkets) == "table" and ns.cdb.trinkets or {}
    local all = {}
    for tab = 0, 3 do
        local w = type(was[tab]) == "table" and was[tab] or {}
        local twos = {}
        for i = 1, T.PAIRS do
            local p = type(w.pairs) == "table" and w.pairs[i]
            twos[i] = type(p) == "table" and ns.Num(p[1]) and ns.Num(p[2]) and { p[1], p[2] } or false
        end
        all[tab] = { [13] = ids(w[13]), [14] = ids(w[14]), pairs = twos, fav = marks(w.fav), hide = marks(w.hide) }
    end
    ns.cdb.trinkets = all
    local back = ns.cdb.mountBack
    if type(back) ~= "table" or (back[1] ~= 13 and back[1] ~= 14) or not ns.Num(back[2]) then ns.cdb.mountBack = nil end
    for _, k in ipairs({ "trinketKey13", "trinketKey14" }) do if not ns.Str(ns.cdb[k]) then ns.cdb[k] = nil end end
end
table.insert(ns.onStart, T.Mend)
function T.Tab() return ns.Tree() or 0 end
function T.Lists(tab) return ns.cdb.trinkets[tab or T.Tab()] end

local function changed()
    T.tries = {}
    if ns.Refresh then ns.Refresh() end
    T.Watch()
end
function T.Add(slot, id)
    local list = T.Lists()[slot]
    for _, x in ipairs(list) do if x == id then return false end end
    if #list >= T.LIST_MAX then return false end
    list[#list + 1] = id
    changed()
    return true
end
function T.Remove(slot, i) table.remove(T.Lists()[slot], i); changed() end
function T.Shift(slot, i, by)
    local list = T.Lists()[slot]
    if not (list[i] and list[i + by]) then return end
    list[i], list[i + by] = list[i + by], list[i]
    changed()
end
-- Takes over everything of another talent tab.
function T.Copy(from)
    if from == T.Tab() or not ns.cdb.trinkets[from] then return end
    ns.cdb.trinkets[T.Tab()] = CopyTable and CopyTable(ns.cdb.trinkets[from]) or ns.cdb.trinkets[from]
    T.Mend()
    changed()
end
function T.Mark(kind, id)
    local m = T.Lists()[kind]
    m[id] = not m[id] or nil
    changed()
end

-- What a trinket does now ---------------------------------------------------------------------------

-- Seconds until its use is ready, 0 for a passive one; nil when the game does not tell.
function T.Left(id)
    local get = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown
    if not get then return nil end
    local ok, start, len = pcall(get, id)
    start, len = ok and ns.Num(start), ok and ns.Num(len)
    if not (start and len) then return nil end
    return len > 0 and math.max(0, start + len - ns.Now()) or 0
end
-- Has it a use at all?
function T.Active(id)
    if USE[id] then return true end
    if not (C_Item and C_Item.GetItemSpell) then return false end
    local ok, _, spell = pcall(C_Item.GetItemSpell, id)
    return ok and ns.Num(spell) ~= nil
end

local used = {} -- item -> when it was used; in the character's save, since a /reload leaves it running
T.used = used
table.insert(ns.onStart, function()
    local was, now = type(ns.cdb.trinketUsed) == "table" and ns.cdb.trinketUsed or {}, ns.Now()
    for id, at in pairs(was) do
        -- the clock starts anew with the computer
        if ns.Num(id) and ns.Num(at) and at <= now and now - at < 600 then used[id] = at end
    end
    ns.cdb.trinketUsed = used
end)
-- How long its effect shows, and how long it must stay on: a helper or a later effect may outlast it.
local function spans(id)
    local u = USE[id]
    if not u then return 0, T.UNKNOWN end
    if u.d < 0 then return 0, 0 end
    return u.q and 0 or u.d, math.max(u.d, u.h or 0, u.fd or 0) + T.MARGIN
end
function T.Running(id)
    local at = id and used[id]
    local left = at and at + spans(id) - ns.Now() or 0
    return left > 0 and left or nil
end
function T.Holds(id)
    local at = id and used[id]
    return at ~= nil and at + select(2, spans(id)) > ns.Now()
end
-- The player's own cast says which worn trinket was used: its spell is in our list, else the game names it.
local function onCast(unit, _, spell)
    spell = ns.Num(spell)
    if unit ~= "player" or not spell then return end
    for _, slot in ipairs(R.SLOTS) do
        local id = worn(slot)
        local u = id and USE[id]
        local hit = u and u.b == spell
        if id and not u and C_Item and C_Item.GetItemSpell then
            local ok, _, s = pcall(C_Item.GetItemSpell, id)
            hit = ok and ns.Num(s) == spell
        end
        if hit then
            used[id] = ns.Now()
            if T.mine[slot] == id then T.mine[slot] = nil end
            ns.RefreshFrame("trinkets")
        end
    end
end

-- The trinkets in the bags: { id, icon, fav, left }, the favourites first; the hidden ones only when
-- asked for, and how many of them there are.
function R.Trinkets(hidden)
    local out, lists, away = {}, T.Lists(), 0
    for id in pairs(S.Bags().count) do
        local loc = C_Item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
        if loc == "INVTYPE_TRINKET" then
            if lists.hide[id] then away = away + 1 end
            if hidden or not lists.hide[id] then
                out[#out + 1] = { id = id, icon = itemIcon(id), fav = lists.fav[id] == true, hide = lists.hide[id] == true, left = T.Left(id) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.fav ~= b.fav then return a.fav end
        return a.id < b.id
    end)
    return out, away
end

-- The player's pick ---------------------------------------------------------------------------------

-- slot -> the trinket the player put there, by our menu, the character window or another addon: nothing
-- changes that slot by itself until it was used or is taken off.
T.mine = {}
local mineAt = {}
local function keep(slot, id) T.mine[slot], mineAt[slot] = id, ns.Now() end
function T.OnEquipped(slot)
    if slot ~= 13 and slot ~= 14 then return end
    local on = worn(slot)
    if asked[slot] == on then asked[slot] = nil
    elseif ns.Now() - (T.world or 0) >= T.SETTLE and on and T.mine[slot] ~= on then keep(slot, on) end
    ns.RefreshFrame("trinkets")
end
-- At once, or after the fight. The same pick again takes it back.
function R.Pick(slot, id)
    ns.queue = ns.queue or {}
    if ns.InCombat() or gone() then
        if ns.queue[slot] == id then ns.queue[slot] = nil else ns.queue[slot] = id end
        -- one trinket never waits for both slots
        if ns.queue[other(slot)] == id then ns.queue[other(slot)] = nil end
    else
        ns.queue[slot] = nil
        keep(slot, id)
        equip(id, slot)
    end
    ns.RefreshFrame("trinkets")
end
function R.RunQueue()
    if not ns.queue or ns.InCombat() or gone() then return end
    local have, q = S.Bags(true).count, ns.queue
    ns.queue = {}
    local a, b = worn(13), worn(14)
    for _, slot in ipairs(R.SLOTS) do if q[slot] then keep(slot, q[slot]) end end
    if a and b and q[13] == b and q[14] == a then equip(b, 13) -- one call trades both
    else
        for slot, id in pairs(q) do
            if worn(slot) ~= id and (have[id] or worn(other(slot)) == id) then equip(id, slot) end
        end
    end
    ns.RefreshFrame("trinkets")
end
-- The two trade places.
function T.Trade()
    local a, b = worn(13), worn(14)
    if not (a and b) then return end
    if ns.InCombat() or gone() then ns.queue = { [13] = b, [14] = a } else keep(14, a); R.Pick(13, b) end
    ns.RefreshFrame("trinkets")
end
function T.SavePair(i)
    local a, b = worn(13), worn(14)
    if not (a and b) then return end
    T.Lists().pairs[i] = { a, b }
    changed()
end
function T.WearPair(i)
    local p = T.Lists().pairs[i]
    if not p then return end
    -- worn the other way round is the same pair
    if worn(13) == p[2] and worn(14) == p[1] then return end
    for k, slot in ipairs(R.SLOTS) do if worn(slot) ~= p[k] then R.Pick(slot, p[k]) end end
end

-- By itself -----------------------------------------------------------------------------------------

T.pause = {} -- slot -> true: paused by the player until the next one
T.tries = {} -- slot -> { item, n, at }: what the game did not take is not asked for again and again
function T.Auto(slot) return ns.db ~= nil and ns.db["autoTrinket" .. slot] == true end

-- The trinket the list of a slot wants now, nil for no change. have: the bags' counts. The worn one is
-- locked for 30 seconds after it went on, which never counts against it.
function T.Wants(slot, have)
    local on, off = worn(slot), worn(other(slot))
    local limit = ns.db.trinketEarly and T.LOCK or 0 -- a new one is locked for 30 seconds anyway
    for _, id in ipairs(T.Lists()[slot]) do
        if id == T.STOP then return nil end
        if id ~= off and (id == on or have[id]) then
            local left = T.Left(id)
            if left and left <= (id == on and T.LOCK or limit) then return id ~= on and id or nil end
        end
    end
end
local function busy()
    if ns.InCombat() or gone() or ns.paused then return true end
    if ns.Now() - (T.world or 0) < T.SETTLE then return true end
    if CursorHasItem and CursorHasItem() then return true end
    local P = ns.Game.Plain
    return UnitCastingInfo and P((UnitCastingInfo("player"))) ~= nil or UnitChannelInfo and P((UnitChannelInfo("player"))) ~= nil or false
end
function T.Step()
    if busy() or ns.cdb.mountBack then return end
    local have = S.Bags().count
    for _, slot in ipairs(R.SLOTS) do
        local on = worn(slot)
        -- a pick the game did not take in all this time
        if T.mine[slot] and T.mine[slot] ~= on and ns.Now() - (mineAt[slot] or 0) > 5 then T.mine[slot] = nil end
        if T.Auto(slot) and not T.pause[slot] and not T.mine[slot] and not T.Holds(on) then
            local id = T.Wants(slot, have)
            local t = T.tries[slot]
            if t and t.item ~= id then t, T.tries[slot] = nil, nil end
            if id and (not t or t.n < T.TRIES or ns.Now() - t.at > T.REST) then
                T.tries[slot] = { item = id, n = t and t.n + 1 or 1, at = ns.Now() }
                equip(id, slot)
                return -- one at a time: the bags answer a moment later
            end
        end
    end
end
-- It looks only while a slot changes by itself, and never in a fight.
local ticker
function T.Watch()
    local want = not ns.paused and not ns.InCombat() and (T.Auto(13) or T.Auto(14))
    if want and not ticker then
        ticker = C_Timer.NewTicker(T.STEP, function() T.Step() end)
    elseif not want and ticker then
        ticker:Cancel()
        ticker = nil
    end
end
function T.TogglePause(slot)
    T.pause[slot] = not T.pause[slot] or nil
    T.mine[slot] = nil
    ns.RefreshFrame("trinkets")
end

-- The riding trinket goes on when the character mounts and off when they dismount (trinketMount).
function T.OnMount()
    if ns.InCombat() or gone() then return end -- PLAYER_REGEN_ENABLED looks again
    local up = IsMounted ~= nil and ns.Game.Plain(IsMounted()) == true
    local back = ns.cdb.mountBack
    if back and not (up and ns.db.trinketMount and not ns.paused) then
        if MOUNT[worn(back[1]) or 0] then
            ns.cdb.mountBack = nil
            equip(back[2], back[1])
        elseif ns.Now() - (T.mountAt or 0) < 3 then
            -- off the mount before the game had put the trinket on: it still comes
            C_Timer.After(1, T.OnMount)
        else ns.cdb.mountBack = nil end
    elseif up and not back and ns.db.trinketMount and not ns.paused and not (IsInInstance and ns.Game.Plain((IsInInstance())) == true) then
        local slot = ns.db.trinketMountSlot
        local on = worn(slot)
        if not on or T.Holds(on) or MOUNT[on] or MOUNT[worn(other(slot)) or 0] then return end
        local have = S.Bags().count
        for id in pairs(MOUNT) do
            if have[id] then
                ns.cdb.mountBack, T.mountAt = { slot, on }, ns.Now()
                equip(id, slot)
                return
            end
        end
    end
end

-- The menu --------------------------------------------------------------------------------------------

local menu
local function hideMenu() if menu then menu:Hide() end end
local function tip(owner, id, line)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(id)
    if line then GameTooltip:AddLine(line, 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
end
local function small(parent, text, w, fn)
    local b = S.Button(parent, w, 24)
    b:SetText(text)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, mouse) fn(mouse) end)
    return b
end
local openMenu
local function buildMenu()
    menu = CreateFrame("Frame", "GulliCombatTrinketMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    S.HudPanel(menu)
    menu.cells, menu.pairs = {}, {}
    menu.none = S.Text(menu, 12, S.MUTED)
    menu.none:SetPoint("TOP", 0, -14)
    menu.none:SetText(L.TRINKETS_NONE)
    menu.trade = small(menu, "1 - 2", 44, function() T.Trade(); hideMenu() end)
    menu.trade:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.TRINKET_TRADE)
        GameTooltip:Show()
    end)
    menu.trade:HookScript("OnLeave", function() GameTooltip:Hide() end)
    for i = 1, T.PAIRS do
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(38, 24)
        S.Box(b, S.INPUT, S.EDGE, S.R_SM)
        b.pics = {}
        for k = 1, 2 do
            b.pics[k] = b:CreateTexture(nil, "ARTWORK")
            b.pics[k]:SetSize(16, 16)
            b.pics[k]:SetPoint("LEFT", 2 + (k - 1) * 18, 0)
            b.pics[k]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        b.num = S.Text(b, 12, S.MUTED)
        b.num:SetPoint("CENTER")
        b.num:SetText(i)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" then T.SavePair(i); openMenu(menu.owner, menu.slot, true)
            else T.WearPair(i); hideMenu() end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local p = T.Lists().pairs[i]
            GameTooltip:SetText(p and T.Name(p[1]) .. "\n" .. T.Name(p[2]) or L.TRINKET_PAIR_NONE)
            GameTooltip:AddLine(L.TRINKET_PAIR_TIP, 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        menu.pairs[i] = b
    end
    menu.more = small(menu, "", 90, function() menu.hidden = not menu.hidden; openMenu(menu.owner, menu.slot, true) end)
    -- opened by the mouse alone it goes when the mouse leaves it
    local away = 0
    menu:SetScript("OnUpdate", function(self, dt)
        if not self.hover then return end
        if self:IsMouseOver() or self.owner:IsMouseOver() then away = 0 return end
        away = away + (dt or 0)
        if away > 0.4 then away = 0; self:Hide() end
    end)
end
openMenu = function(owner, slot, stay, hover)
    if menu and menu:IsShown() and menu.slot == slot and not stay then
        if not hover then hideMenu() end
        return
    end
    if not menu then buildMenu() end
    menu.owner, menu.slot = owner, slot
    if not stay then menu.hover, menu.hidden = hover and true or false, false end
    local list, away = R.Trinkets(menu.hidden)
    local names = ns.db.trinketNames
    local cols = names and 1 or math.max(1, math.min(T.ACROSS, #list))
    local cw = names and 220 or T.MENU + 4
    menu.none:SetShown(#list == 0)
    for i, x in ipairs(list) do
        local b = menu.cells[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            S.HudIcon(b, T.MENU)
            b.name = S.Text(b, 12, S.TEXT)
            b.name:SetPoint("LEFT", b, "RIGHT", 6, 0)
            b.name:SetWidth(180)
            b.name:SetJustifyH("LEFT")
            b.name:SetWordWrap(false)
            b.star = b:CreateTexture(nil, "OVERLAY")
            b.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
            b.star:SetSize(12, 12)
            b.star:SetPoint("TOPLEFT", 1, -1)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(self, mouse)
                if IsControlKeyDown() or IsAltKeyDown() then
                    T.Mark(IsControlKeyDown() and "fav" or "hide", self.id)
                    return openMenu(menu.owner, menu.slot, true)
                end
                R.Pick(mouse == "RightButton" and other(menu.slot) or menu.slot, self.id)
                hideMenu()
            end)
            b:SetScript("OnEnter", function(self) tip(self, self.id, L.TRINKET_MENU_TIP) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            menu.cells[i] = b
        end
        b.id = x.id
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6 + (i - 1) % cols * cw, -6 - math.floor((i - 1) / cols) * (T.MENU + 4))
        b:SetIcon(x.icon)
        b:SetState(ns.queue and ns.queue[slot] == x.id and "soon" or nil)
        b:SetDone((x.left or 0) > T.LOCK)
        b:SetAlpha(x.hide and 0.45 or 1)
        b.star:SetShown(x.fav)
        b.name:SetShown(names)
        b.name:SetText(T.Name(x.id) .. ((x.left or 0) > 0 and "  |cffb0a890" .. T.Span(x.left) .. "|r" or ""))
        b:Show()
    end
    for i = #list + 1, #menu.cells do menu.cells[i]:Hide() end
    local rows = math.max(1, math.ceil(#list / cols))
    local w = math.max(#list == 0 and 220 or cols * cw + 8, 44 + T.PAIRS * 42 + 16)
    local y = -rows * (T.MENU + 4) - 10
    menu.trade:ClearAllPoints()
    menu.trade:SetPoint("TOPLEFT", 6, y)
    for i, b in ipairs(menu.pairs) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 54 + (i - 1) * 42, y)
        local p = T.Lists().pairs[i]
        for k = 1, 2 do
            b.pics[k]:SetShown(p and true or false)
            if p then b.pics[k]:SetTexture(itemIcon(p[k])) end
        end
        b.num:SetShown(not p)
    end
    menu.more:SetShown(away > 0)
    menu.more:SetText(L.TRINKET_HIDDEN:format(away))
    menu.more:ClearAllPoints()
    menu.more:SetPoint("TOPLEFT", 6, y - 28)
    menu:SetSize(w, -y + 30 + (away > 0 and 28 or 0))
    -- beside the button by the numbers, never anchored to it: it is a secure frame
    local cx, cy = owner:GetCenter()
    local k = (tonumber((owner:GetEffectiveScale())) or 1) / (tonumber((UIParent:GetEffectiveScale())) or 1)
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", (tonumber(cx) or 0) * k, (tonumber(cy) or 0) * k + T.ICON * k / 2 + 6)
    menu:Show()
end
ns.TrinketMenu = openMenu
function ns.TrinketMenuFrame() return menu end

-- "45", "3m", "1h"
function T.Span(s)
    if s < 90 then return ("%d"):format(math.ceil(s)) end
    if s < 5400 then return L.SPAN_M:format(math.ceil(s / 60)) end
    return L.SPAN_H:format(math.ceil(s / 3600))
end

-- The frame -------------------------------------------------------------------------------------------

function T.ApplyKeys(f)
    if not f then return end
    if ns.InCombat() then return S.AfterCombat("combat-trinketkeys", function() T.ApplyKeys(f) end) end
    for i, slot in ipairs(R.SLOTS) do
        local b = f.cells[i]
        if ClearOverrideBindings then ClearOverrideBindings(b) end
        local key = ns.cdb["trinketKey" .. slot]
        if key and ns.Shown("trinkets") and not ns.paused then S.BindKey(b, false, key, b:GetName()) end
    end
end
function T.SetKey(slot, key)
    ns.cdb["trinketKey" .. slot] = key and S.KeyBase(key) or nil
    ns.Relay()
end

local function layTwo(f)
    if ns.InCombat() then return S.AfterCombat("combat-traylay", function() layTwo(f) end) end
    local step = T.ICON + ns.db.trinketGap
    f:SetSize(ns.db.trinketColumn and T.ICON or step + T.ICON, ns.db.trinketColumn and step + T.ICON or T.ICON)
    for i, b in ipairs(f.cells) do
        b:ClearAllPoints()
        if ns.db.trinketColumn then b:SetPoint("TOP", 0, -(i - 1) * step) else b:SetPoint("LEFT", (i - 1) * step, 0) end
    end
end

ns.Frame{ key = "trinkets", at = { "CENTER", "CENTER", 180, -140 }, size = { 2 * T.ICON + 6, T.ICON }, secure = true, step = 0.25,
    there = function() return true end,
    view = function()
        local v = { slots = {} }
        for i, slot in ipairs(R.SLOTS) do
            local id = worn(slot)
            local wait = ns.queue and ns.queue[slot]
            v.slots[i] = { icon = itemIcon(id), id = id, wait = wait and itemIcon(wait), run = T.Running(id),
                key = ns.cdb["trinketKey" .. slot], pause = T.Auto(slot) and T.pause[slot] }
        end
        return v
    end,
    relay = function(f)
        T.Watch()
        if ns.cdb.mountBack then T.OnMount() end
        if not f then return end
        layTwo(f)
        T.ApplyKeys(f)
    end,
    build = function(f)
        f.cells = {}
        for i, slot in ipairs(R.SLOTS) do
            local b = CreateFrame("Button", "GulliCombatTrinket" .. i, f, "SecureActionButtonTemplate")
            S.HudIcon(b, T.ICON)
            b:RegisterForClicks("AnyUp")
            b:SetAttribute("useOnKeyDown", false)
            b:SetAttribute("type1", "macro")
            b:SetAttribute("macrotext1", "/use " .. slot)
            b:HookScript("OnClick", function(self, mouse)
                if mouse ~= "RightButton" then return end
                if IsAltKeyDown() then T.TogglePause(slot)
                elseif IsShiftKeyDown() and ns.queue and ns.queue[slot] then ns.queue[slot] = nil; ns.RefreshFrame("trinkets")
                else openMenu(self, slot) end
            end)
            b:SetScript("OnEnter", function(self)
                if ns.db.trinketOpen == "hover" or ns.db.trinketOpen == "shift" and IsShiftKeyDown() then openMenu(self, slot, false, true) end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetInventoryItem("player", slot)
                GameTooltip:AddLine(L.TRINKET_TIP, 0.7, 0.7, 0.7, true)
                if T.Auto(slot) then GameTooltip:AddLine(T.pause[slot] and L.TRINKET_PAUSED or L.TRINKET_AUTO_ON, 0.7, 0.7, 0.7, true) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
            b.cd:SetPoint("TOPLEFT", 1, -1)
            b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
            b.next = CreateFrame("Frame", nil, b)
            S.HudIcon(b.next, 18)
            b.next:SetPoint("CENTER", b, "TOPRIGHT", -2, -2)
            b.next:SetState("soon")
            f.cells[i] = b
        end
        layTwo(f)
        T.ApplyKeys(f)
    end,
    paint = function(f, v)
        for i, x in ipairs(v.slots) do
            local b = f.cells[i]
            b:SetIcon(x.icon or ns.OPT_ICON.trinkets)
            b:SetDone(x.id == nil)
            b:SetKey(x.key)
            b.next:SetShown(x.wait ~= nil and x.wait ~= false)
            if x.wait then b.next:SetIcon(x.wait) end
            b:SetMid(x.run and T.Span(x.run) or "", S.GOOD)
            b:SetCount(x.pause and "II" or "")
            -- where the game hides the numbers it refuses the call, and the sweep before stays
            pcall(function()
                local start, len = GetInventoryItemCooldown("player", R.SLOTS[i])
                b.cd:SetCooldown(start, len)
            end)
            local left = ns.db.trinketReady and x.id and T.Active(x.id) and T.Left(x.id)
            b:SetState(x.run and "ok" or left and (left == 0 and "ok" or left <= T.LOCK and "soon") or nil)
        end
    end }

-- Events ------------------------------------------------------------------------------------------------

ns.On("UNIT_SPELLCAST_SUCCEEDED", onCast)
ns.On("PLAYER_EQUIPMENT_CHANGED", function(slot) T.OnEquipped(ns.Num(slot)) end)
ns.On("BAG_UPDATE_COOLDOWN", function() ns.RefreshFrame("trinkets") end)
ns.On("PLAYER_MOUNT_DISPLAY_CHANGED", function() T.OnMount() end, true)
ns.On("PLAYER_ENTERING_WORLD", function() T.world = ns.Now(); hideMenu() end, true)
ns.On("PLAYER_REGEN_DISABLED", function() hideMenu(); if ticker then ticker:Cancel(); ticker = nil end end, true)
ns.On("PLAYER_REGEN_ENABLED", function()
    T.Watch()
    C_Timer.After(0.2, function() R.RunQueue(); T.OnMount() end)
end, true) -- also paused: what the riding trinket stood in for comes back
ns.On("PLAYER_ALIVE", function() R.RunQueue(); T.OnMount() end, true)
ns.On("PLAYER_UNGHOST", function() R.RunQueue(); T.OnMount() end, true)
table.insert(ns.onPause, function() ns.queue = nil; hideMenu(); T.Watch(); T.OnMount() end)
