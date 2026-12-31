-- The boss row: the debuffs a raid keeps on a boss, whoever put them there. A dim picture says it is
-- missing, the game's own icon with its time and count that it is on. Which spells do not stack with
-- each other is after HIVE Combat's list (MIT, Copyright (c) 2026 HIVE Guild): one cell for a group.
-- A damage dealer sees his target, everybody else the boss of the first boss frame.

local _, ns = ...
local S = ns.Skin

-- { key, icon spell, ids }
ns.BOSS_EFFECTS = {
    { "armor", 7386, { 7386, 7405, 8380, 11596, 11597, 8647, 8649, 8650, 11197, 11198,
                       1334481, 1334482, 1334483, 1334484, 1334485 } }, -- Sunder Armor, Expose Armor
    { "minor", 770, { 770, 778, 9749, 9907, 16857, 17390, 17391, 17392, 1286041, 1288561, 1289452,
                      704, 7658, 7659, 11717, 1225841, 16928, 17315 } }, -- Faerie Fire, Curse of Recklessness, Armor Shatter, Puncture Armor
    { "elements", 1311680, { 11723, 11724, 1311676, 1311677, 1311680 } }, -- Curse of the Elements
    { "vulnerable", 23605, { 23605 } }, -- Spell Vulnerability
    { "power", 1160, { 1160, 6190, 11554, 11555, 11556, 99, 1735, 9490, 9747, 9898, 24423, 24577, 24578, 24579, 440667, 440668 } }, -- Demoralizing Shout, Roar, Screech, Vindication
    { "speed", 6343, { 6343, 8198, 8204, 8205, 11580, 11581, 27648 } }, -- Thunder Clap, Thunderfury
    { "mark", 1130, { 1130, 14323, 14324, 14325 } }, -- Hunter's Mark
}

local B = { ICON = 30, GAP = 4 }
ns.Boss = B

local function plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not ns.Game.Secret(v) then return v end
end

function B.IsBoss(unit)
    return plain(UnitClassification, unit) == "worldboss" or plain(UnitIsUnit, unit, "boss1") == true or plain(UnitLevel, unit) == -1
end

-- The unit whose row shows now: your target when it is a boss, else the boss frame's; nil for none.
function B.Unit()
    if plain(UnitExists, "target") and plain(UnitCanAttack, "player", "target") and B.IsBoss("target") then return "target" end
    if plain(UnitExists, "boss1") then return "boss1" end
end

local N = #ns.BOSS_EFFECTS
ns.Frame{ key = "boss", at = { "TOP", "TOP", 0, -210 }, size = { N * B.ICON + (N - 1) * B.GAP, B.ICON }, quiet = true,
    there = function() return true end,
    view = function(sample)
        local unit = B.Unit()
        if unit or sample then return { unit = unit or "target" } end
    end,
    relay = function(f)
        if not f then return end
        local on = ns.Shown("boss") and not ns.paused
        for unit, r in pairs(f.rows) do
            for i, e in ipairs(ns.BOSS_EFFECTS) do
                ns.Auras.Watch(r.cells[i], on and { ids = e[3], unit = unit, filter = "HARMFUL", size = B.ICON } or nil)
            end
        end
    end,
    build = function(f)
        f.rows = {}
        -- a container keeps its unit in a fight, so there is a row for each unit it may be
        for _, unit in ipairs({ "target", "boss1" }) do
            local r = CreateFrame("Frame", nil, f)
            r:SetAllPoints(f)
            r.cells = {}
            for i, e in ipairs(ns.BOSS_EFFECTS) do
                local b = CreateFrame("Frame", nil, r)
                S.HudIcon(b, B.ICON)
                b:SetPoint("LEFT", (i - 1) * (B.ICON + B.GAP), 0)
                b:SetIcon(ns.SpellIconOf(e[2]))
                b:SetDone(true)
                r.cells[i] = b
            end
            f.rows[unit] = r
        end
    end,
    paint = function(f, v)
        for unit, r in pairs(f.rows) do r:SetAlpha(unit == v.unit and 1 or 0) end
    end }

ns.On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() ns.RefreshFrame("boss") end)
