-- Interrupt.lua: did the own kick stop the cast, did it miss, was there nothing to stop.
-- Follows HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local I = { WAIT = .6, KEYS = { "kick", "pummel", "shieldBash", "earthShock", "counterspell", "feralCharge", "silence" },
    -- ABSORB and BLOCK still stop the cast, so they are no miss
    MISS = { MISS = true, DODGE = true, PARRY = true, RESIST = true, IMMUNE = true, DEFLECT = true, EVADE = true, REFLECT = true } }
R.Interrupt = I
local press
function I.Clear() press = nil end
-- The own cast went through; casting = the target was casting then (true, false or nil for not known)
function I.Cast(id, now, casting, name)
    local keys = R.KeysFor(id, name)
    if not keys then return nil end
    for i = 1, #keys do
        for _, key in ipairs(I.KEYS) do
            if keys[i] == key then press = { key = key, at = now, casting = casting } return key end
        end
    end
end
-- The target's cast was cut (UNIT_SPELLCAST_INTERRUPTED of the target)
function I.Cut(now)
    if press and now - press.at <= I.WAIT then press = nil return "stopped" end
end
-- The game said the blow did not land (a miss kind it shows, readable)
function I.Miss(kind, now)
    if press and I.MISS[kind] and now - press.at <= I.WAIT then press = nil return "missed" end
end
-- Once WAIT is over with no answer: "late" when the target was not casting, else nil: nobody knows, so say nothing
function I.Tick(now)
    if not press or now - press.at <= I.WAIT then return nil end
    local late = press.casting == false and press.key ~= "earthShock" -- Earth Shock is also plain damage
    press = nil
    return late and "late" or nil
end
