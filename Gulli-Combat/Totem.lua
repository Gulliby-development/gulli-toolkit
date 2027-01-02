-- Windfury Totem: who of your party has its effect now. A cell for each of you, with the class's colour
-- over the name; dim while the effect is not there, the game draws the icon when it is. A shaman's own
-- frame. Which effect the totem gives is learned out of a fight by its name, since only the ids of the
-- classic game are known. Follows HIVE Combat (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local S = ns.Skin

local T = { ICON = 28, GAP = 8, TOTEM = 8512, UNITS = { "player", "party1", "party2", "party3", "party4" }, IDS = { 8515, 10609, 10612 } }
ns.Totem = T

function T.Ids()
    local out = {}
    for _, id in ipairs(T.IDS) do out[#out + 1] = id end
    if ns.db.totemBuff > 0 then out[#out + 1] = ns.db.totemBuff end
    return out
end
-- The effect on you under the totem's own name, read only where the game shows it.
function T.Learn()
    if ns.InCombat() or ns.Auras.Closed() or not ns.Knows(T.TOTEM) then return end
    local get, name = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName, ns.SpellNameOf(T.TOTEM)
    if not (get and name) then return end
    local ok, a = pcall(get, "player", name, "HELPFUL")
    local id = ok and type(a) == "table" and ns.Num(a.spellId)
    if not id or id == ns.db.totemBuff then return end
    for _, known in ipairs(T.IDS) do if known == id then return end end
    ns.SetPref("totemBuff", id)
end

local N = #T.UNITS
ns.Frame{ key = "totem", at = { "CENTER", "CENTER", -330, -60 }, size = { N * (T.ICON + T.GAP) - T.GAP, T.ICON + 16 }, quiet = true, step = 0.5,
    there = function() return ns.Class() == "SHAMAN" and ns.Knows(T.TOTEM) end,
    view = function(sample)
        if not (sample or ns.Fighting()) then return nil end
        return { sample = sample }
    end,
    relay = function(f)
        if not f then return end
        local on = ns.Shown("totem") and not ns.paused
        for i, unit in ipairs(T.UNITS) do
            ns.Auras.Watch(f.cells[i], on and { ids = T.Ids(), unit = unit, filter = "HELPFUL", size = T.ICON } or nil)
        end
    end,
    build = function(f)
        f.cells = {}
        for i in ipairs(T.UNITS) do
            local b = CreateFrame("Frame", nil, f)
            S.HudIcon(b, T.ICON)
            b:SetPoint("TOPLEFT", (i - 1) * (T.ICON + T.GAP), 0)
            b:SetIcon(ns.SpellIconOf(T.TOTEM))
            b:SetDone(true)
            b.name = S.Text(b, 12, S.TEXT, "OUTLINE")
            b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
            b.name:SetWidth(T.ICON + T.GAP)
            b.name:SetWordWrap(false)
            f.cells[i] = b
        end
    end,
    paint = function(f, v)
        for i, unit in ipairs(T.UNITS) do
            local b = f.cells[i]
            local there = v.sample or ns.Game.Plain(UnitExists(unit)) == true
            b:SetAlpha(there and 1 or 0)
            if there then
                pcall(b.name.SetText, b.name, (UnitName(unit)))
                local class = ns.Str((select(2, UnitClass(unit))))
                local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                if c then b.name:SetTextColor(c.r, c.g, c.b, 1) end
            end
        end
    end }

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
    if unit ~= "player" or not ns.Shown("totem") then return end
    local name = ns.Num(id) and ns.SpellNameOf(id)
    if name and name == ns.SpellNameOf(T.TOTEM) then C_Timer.After(1.5, T.Learn) end
end)
