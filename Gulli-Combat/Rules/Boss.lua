-- Boss.lua: which debuffs to watch on a boss for this role and this group.
-- Follows HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local B = { PRESETS = {
    tank = { "majorArmor", "attackPower", "attackSpeed", "minorArmor", "judgementOfLight", "hitReduction" },
    melee = { "majorArmor", "minorArmor", "huntersMark", "judgementOfLight", "judgementOfWisdom" },
    caster = { "curseOfElements", "judgementOfWisdom", "judgementOfCrusader", "spellVulnerability", "vampiricEmbrace" },
    healer = { "attackPower", "attackSpeed", "hitReduction", "judgementOfWisdom", "judgementOfLight", "vampiricEmbrace" },
    raidlead = { "majorArmor", "minorArmor", "attackPower", "attackSpeed", "hitReduction", "curseOfElements",
        "huntersMark", "judgementOfWisdom", "judgementOfLight", "judgementOfCrusader" },
} }
R.Boss = B

function B.Entry(key)
    for _, e in ipairs(R.BOSS) do if e.key == key then return e end end
end
-- Every id that fills the slot (a group: any member's)
function B.Ids(e)
    local ids, seen = {}, {}
    local function add(list)
        for _, id in ipairs(list or {}) do if not seen[id] then seen[id] = true table.insert(ids, id) end end
    end
    add(e.idList)
    for _, m in ipairs(e.members or {}) do add(m.idList) end
    return ids
end
local function can(e, classes)
    local function any(list)
        for k, v in pairs(list or {}) do if classes[type(k) == "number" and v or k] then return true end end
        return false
    end
    if any(e.classes) then return true end
    for _, m in ipairs(e.members or {}) do if any(m.classes) then return true end end
    return false
end
-- The slots to show. preset: a key of PRESETS, or nil for the ones on by default. classes: { WARRIOR = true, ... } of
-- the group (nil: all). Each: { key, entry, ids, icon, spell, stacks }. The game's aura container draws them.
function B.Slots(preset, classes)
    local out = {}
    local function add(e)
        if e and (not classes or can(e, classes)) then
            table.insert(out, { key = e.key, entry = e, ids = B.Ids(e), icon = e.icon, spell = e.spell,
                stacks = e.stackable and e.maxStacks or nil })
        end
    end
    if preset then
        for _, key in ipairs(B.PRESETS[preset] or {}) do add(B.Entry(key)) end
    else
        for _, e in ipairs(R.BOSS) do if e.default then add(e) end end
    end
    return out
end
