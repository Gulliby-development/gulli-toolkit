-- Trinkets and weapons. Trinkets: the two worn ones with their cooldowns; a left click uses one (the
-- game's secure button), a right click opens the others in the bags. The game changes a trinket out
-- of a fight only, so a pick in a fight waits for its end. Weapons: two sets the player saved, and
-- one secure button (and key) that puts on the other one, also in a fight, as the game allows.
-- Nothing changes by itself: every change follows a click.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local R = { SLOTS = { 13, 14 }, ICON = 36, MENU = 30, ACROSS = 6 }
ns.Gear = R

local function itemIcon(id)
    return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil
end
local function worn(slot) return ns.Num(GetInventoryItemID("player", slot)) end
R.Worn = worn

local function equip(id, slot)
    if C_Item and C_Item.EquipItemByName then C_Item.EquipItemByName(id, slot) elseif EquipItemByName then EquipItemByName(id, slot) end
end

-- Trinkets ----------------------------------------------------------------------------------------------

-- The trinkets in the bags, by name of the item id: { id, icon }.
function R.Trinkets()
    local out, seen = {}, {}
    for id in pairs(S.Bags().count) do
        local loc = C_Item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id))
        if loc == "INVTYPE_TRINKET" and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, icon = itemIcon(id) }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- The player's pick for a slot: at once, or after the fight. The same pick again takes it back.
function R.Pick(slot, id)
    ns.queue = ns.queue or {}
    if ns.InCombat() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        if ns.queue[slot] == id then ns.queue[slot] = nil else ns.queue[slot] = id end
        -- one trinket never waits for both slots
        local other = slot == 13 and 14 or 13
        if ns.queue[other] == id then ns.queue[other] = nil end
    else
        ns.queue[slot] = nil
        equip(id, slot)
    end
    ns.RefreshFrame("trinkets")
end

function R.RunQueue()
    if not ns.queue or ns.InCombat() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
    local have = S.Bags(true).count
    for slot, id in pairs(ns.queue) do
        if have[id] and worn(slot) ~= id then equip(id, slot) end
        ns.queue[slot] = nil
    end
    ns.RefreshFrame("trinkets")
end

local menu
local function hideMenu() if menu then menu:Hide() end end
local function openMenu(owner, slot)
    if menu and menu:IsShown() and menu.slot == slot then return hideMenu() end
    if not menu then
        menu = CreateFrame("Frame", "GulliCombatTrinketMenu", UIParent)
        menu:SetFrameStrata("DIALOG")
        S.HudPanel(menu)
        menu.cells = {}
        menu.none = S.Text(menu, 12, S.MUTED)
        menu.none:SetPoint("CENTER")
        menu.none:SetText(L.TRINKETS_NONE)
    end
    local list = R.Trinkets()
    menu.slot = slot
    menu.none:SetShown(#list == 0)
    for i, x in ipairs(list) do
        local b = menu.cells[i]
        if not b then
            b = CreateFrame("Button", nil, menu)
            S.HudIcon(b, R.MENU)
            b:SetPoint("TOPLEFT", 6 + (i - 1) % R.ACROSS * (R.MENU + 4), -6 - math.floor((i - 1) / R.ACROSS) * (R.MENU + 4))
            b:SetScript("OnClick", function(self) R.Pick(menu.slot, self.id); hideMenu() end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.id)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            menu.cells[i] = b
        end
        b.id = x.id
        b:SetIcon(x.icon)
        b:SetState(ns.queue and ns.queue[slot] == x.id and "soon" or nil)
        b:Show()
    end
    for i = #list + 1, #menu.cells do menu.cells[i]:Hide() end
    local cols, rows = math.max(1, math.min(R.ACROSS, #list)), math.max(1, math.ceil(#list / R.ACROSS))
    menu:SetSize(#list == 0 and 200 or cols * (R.MENU + 4) + 8, rows * (R.MENU + 4) + 8)
    -- beside the button by the numbers, never anchored to it: it is a secure frame
    local x, y = owner:GetCenter()
    local k = (tonumber((owner:GetEffectiveScale())) or 1) / (tonumber((UIParent:GetEffectiveScale())) or 1)
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", (tonumber(x) or 0) * k, (tonumber(y) or 0) * k + R.ICON * k / 2 + 6)
    menu:Show()
end
ns.TrinketMenu = openMenu
function ns.TrinketMenuFrame() return menu end

ns.Frame{ key = "trinkets", at = { "CENTER", "CENTER", 180, -140 }, size = { 2 * R.ICON + 6, R.ICON }, secure = true,
    there = function() return true end,
    view = function(sample)
        local v = { slots = {} }
        for i, slot in ipairs(R.SLOTS) do
            local id = worn(slot)
            local wait = ns.queue and ns.queue[slot]
            v.slots[i] = { icon = itemIcon(id), id = id, wait = wait and itemIcon(wait) }
        end
        return v
    end,
    build = function(f)
        f.cells = {}
        for i, slot in ipairs(R.SLOTS) do
            local b = CreateFrame("Button", "GulliCombatTrinket" .. i, f, "SecureActionButtonTemplate")
            S.HudIcon(b, R.ICON)
            b:SetPoint("LEFT", (i - 1) * (R.ICON + 6), 0)
            b:RegisterForClicks("AnyUp")
            b:SetAttribute("useOnKeyDown", false)
            b:SetAttribute("type1", "macro")
            b:SetAttribute("macrotext1", "/use " .. slot)
            b:HookScript("OnClick", function(self, mouse) if mouse == "RightButton" then openMenu(self, slot) end end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetInventoryItem("player", slot)
                GameTooltip:AddLine(L.TRINKET_TIP, 0.7, 0.7, 0.7, true)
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
    end,
    paint = function(f, v)
        for i, x in ipairs(v.slots) do
            local b = f.cells[i]
            b:SetIcon(x.icon or ns.OPT_ICON.trinkets)
            b:SetDone(x.id == nil)
            b.next:SetShown(x.wait ~= nil and x.wait ~= false)
            if x.wait then b.next:SetIcon(x.wait) end
            -- where the game hides the numbers it refuses the call, and the sweep before stays
            pcall(function()
                local start, len = GetInventoryItemCooldown("player", R.SLOTS[i])
                b.cd:SetCooldown(start, len)
            end)
        end
    end }

-- Weapons -------------------------------------------------------------------------------------------------

local HANDS = { 16, 17 }

-- A set as the player saved it: { main, off } item ids (off may be missing), or nil.
function R.Set(i)
    local w = type(ns.cdb.weapons) == "table" and ns.cdb.weapons[i]
    if type(w) ~= "table" or not ns.Num(w[1]) then return nil end
    return { w[1], ns.Num(w[2]) }
end
-- Saves what is in the hands now as set i.
function R.SaveSet(i)
    local main = worn(16)
    if not main then return false end
    if type(ns.cdb.weapons) ~= "table" then ns.cdb.weapons = {} end
    ns.cdb.weapons[i] = { main, worn(17) }
    ns.Relay()
    return true
end
function R.ClearSets() ns.cdb.weapons = nil; ns.Relay() end

-- The set in the hands now, 1 or 2; nil for neither.
function R.InHands()
    for i = 1, 2 do
        local w = R.Set(i)
        if w and worn(16) == w[1] and (not w[2] or worn(17) == w[2]) then return i end
    end
end

function R.Macro(w)
    local t = { "/equipslot 16 item:" .. w[1] }
    if w[2] then t[2] = "/equipslot 17 item:" .. w[2] end
    return table.concat(t, "\n")
end

-- The press takes the set that waits and turns the button to the other one, also in a fight.
ns.WEAPON_SNIPPET = [[
    local at = self:GetAttribute("gc-next") or 1
    self:SetAttribute("macrotext", self:GetAttribute("gc-set" .. at))
    self:SetAttribute("gc-next", at == 1 and 2 or 1)
]]

function R.AimWeapons(b)
    if not b or ns.InCombat() then return end
    local one, two = R.Set(1), R.Set(2)
    b:SetAttribute("gc-set1", one and R.Macro(one) or "")
    b:SetAttribute("gc-set2", two and R.Macro(two) or "")
    b:SetAttribute("gc-next", R.InHands() == 1 and 2 or 1)
end

function R.ApplyKey(b)
    if not b then return end
    if ns.InCombat() then return S.AfterCombat("combat-weaponkey", function() R.ApplyKey(b) end) end
    if ClearOverrideBindings then ClearOverrideBindings(b) end
    if ns.cdb.weaponKey and R.Set(1) and R.Set(2) and ns.Shown("weapons") and not ns.paused then S.BindKey(b, false, ns.cdb.weaponKey, b:GetName()) end
end
function R.SetKey(key)
    ns.cdb.weaponKey = key and S.KeyBase(key) or nil
    ns.Relay()
end

ns.Frame{ key = "weapons", at = { "CENTER", "CENTER", 180, -186 }, size = { R.ICON, R.ICON }, secure = true,
    there = function() return true end,
    view = function(sample)
        local one, two = R.Set(1), R.Set(2)
        if not (sample or (one and two)) then return nil end
        local at = R.InHands()
        local next = at == 1 and two or one
        return { icon = next and itemIcon(next[1]) or ns.OPT_ICON.weapons, off = next and next[2] and itemIcon(next[2]), key = ns.cdb.weaponKey }
    end,
    relay = function(f)
        if not f then return end
        R.AimWeapons(f.button)
        R.ApplyKey(f.button)
    end,
    build = function(f)
        local b = CreateFrame("Button", "GulliCombatWeapons", f, "SecureActionButtonTemplate")
        S.HudIcon(b, R.ICON)
        b:SetPoint("CENTER")
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "macro")
        f.header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        f.header:WrapScript(b, "OnClick", ns.WEAPON_SNIPPET)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.Text("FR_WEAPONS"))
            GameTooltip:AddLine(L.WEAPONS_TIP, 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b.off = CreateFrame("Frame", nil, b)
        S.HudIcon(b.off, 18)
        b.off:SetPoint("CENTER", b, "BOTTOMRIGHT", -2, 2)
        f.button = b
        R.AimWeapons(b)
        R.ApplyKey(b)
    end,
    paint = function(f, v)
        f.button:SetIcon(v.icon)
        f.button:SetKey(v.key)
        f.button.off:SetShown(v.off and true or false)
        if v.off then f.button.off:SetIcon(v.off) end
        R.AimWeapons(f.button)
    end }

ns.On("PLAYER_EQUIPMENT_CHANGED", function() ns.RefreshFrame("trinkets"); ns.RefreshFrame("weapons") end)
ns.On("BAG_UPDATE_COOLDOWN", function() ns.RefreshFrame("trinkets") end)
ns.On("PLAYER_REGEN_DISABLED", hideMenu, true)
ns.On("PLAYER_REGEN_ENABLED", function() C_Timer.After(0.2, function() R.RunQueue() end) end)
ns.On("PLAYER_ALIVE", function() R.RunQueue() end)
ns.On("PLAYER_UNGHOST", function() R.RunQueue() end)
table.insert(ns.onPause, function() ns.queue = nil; hideMenu() end)
