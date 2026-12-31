-- Sounds.lua: which effects are worth a sound. The game plays it itself (C_UnitAuras.AddAuraSound), also for an effect
-- it hides from addons. To be registered out of a fight; a chosen number of stacks cannot be asked for.
-- Follows HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

-- class -> { key = the effect (R.RANKS), unit, on = "added" | "stacks" | "removed", tab = only with that tree }
R.SOUNDS = {
    WARRIOR = { { key = "bloodthrillBuff", unit = "player", on = "added", tab = 1 },
        { key = "goreDrinkerBuff", unit = "player", on = "added", tab = 2 } },
    PALADIN = { { key = "infusionOfLightBuff", unit = "player", on = "added", tab = 1 },
        { key = "holyShield", unit = "player", on = "removed", tab = 2 } },
    HUNTER = { { key = "exposePreyWindow", unit = "player", on = "added", tab = 3 } },
    ROGUE = { { key = "sliceAndDice", unit = "player", on = "removed" } },
    PRIEST = {},
    SHAMAN = { { key = "maelstromBuff", unit = "player", on = "stacks", tab = 2 },
        { key = "elementalFocusBuff", unit = "player", on = "added", tab = 1 } },
    MAGE = { { key = "missileBarrageBuff", unit = "player", on = "added", tab = 1 },
        { key = "heatingUpBuff", unit = "player", on = "stacks", tab = 2 },
        { key = "fingersOfFrostBuff", unit = "player", on = "added", tab = 3 } },
    WARLOCK = { { key = "nightfallBuff", unit = "player", on = "added", tab = 1 },
        { key = "decimationBuff", unit = "player", on = "added", tab = 2 } },
    DRUID = { { key = "clearcastingBuff", unit = "player", on = "added" },
        { key = "eclipseBuff", unit = "player", on = "added", tab = 1 } },
}
-- The rows for a character: { ids, unit, on, key }
function R.SoundsFor(class, tab)
    local out = {}
    for _, x in ipairs(R.SOUNDS[class] or {}) do
        if not x.tab or x.tab == tab then
            table.insert(out, { key = x.key, ids = R.RANKS[x.key], unit = x.unit, on = x.on })
        end
    end
    return out
end
