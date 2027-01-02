-- Weapons: two sets the player saved, and one secure button (and key) that puts on the other one, also
-- in a fight, as the game allows. Nothing changes by itself: every change follows a press. The
-- trinkets are in Trinkets.lua.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local R = { SLOTS = { 13, 14 }, ICON = 36 }
ns.Gear = R

local function itemIcon(id)
    return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil
end
local function worn(slot) return ns.Num(GetInventoryItemID("player", slot)) end
R.Worn = worn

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

ns.On("PLAYER_EQUIPMENT_CHANGED", function() ns.RefreshFrame("weapons") end)
