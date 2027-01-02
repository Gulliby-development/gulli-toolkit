-- PRIEST.lua: what the priest shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local EXECUTE = .35 -- Shadow Word: Death only with more health than this (gates: power "health")

local function shadow(s)
    if s.enemy == false then return "mindBlast", "noEnemy", true end
    if s.channel == "mindFlay" then return "mindFlay", "channel", true end
    if not s.moving and s.Hits("mindBlast") then return "mindBlast", "ready" end
    if not s.moving and s.Usable("mindFlay") ~= false and s.InRange("mindFlay") ~= false
        and s.Known("mindFlay") ~= false then
        return "mindFlay", "fill"
    end
    if s.moving and s.Hits("shadowWordPain") and s.Left("shadowWordPain") <= R.LOW then return "shadowWordPain", "moving" end
    return "mindBlast", "wait", true
end

-- What a healer presses on cooldown; the health of the group is no business of these rules
local function firstOf(...)
    local keys = { ... }
    return function(s)
        for _, key in ipairs(keys) do
            if s.Known(key) ~= false and (s.Known(key) or s.Talent(key) > 0) and s.Castable(key) then return key, "ready" end
        end
        for _, key in ipairs(keys) do if s.Known(key) then return key, "wait", true end end
    end
end

local focus = { key = "innerFocus", power = "mana", below = .65, talent = "innerFocus" }
local fire = { key = "innerFire" }

R.Class("PRIEST", {
    timers = {
        shadowWordPain = { dur = 18, on = "target" }, -- Classic
        devouringPlague = { dur = 24, on = "target", cd = 24 },
        mindBlast = { cd = 8 },
        shadowWordDeath = { cd = 18 },
        darkSacrifice = { cd = 600 },
        penance = { cd = 12 },
        prayerOfMending = { cd = 10 },
        powerInfusion = { dur = 15, cd = 180 },
        innerFocus = { cd = 180 },
        powerWordShield = { cd = 4 }, -- Classic
        silence = { cd = 45 }, -- Classic
    },
    trees = {
        { key = "discipline", tab = 1, mana = true, Next = firstOf("penance", "prayerOfMending"),
            cooldowns = { { key = "penance", talent = "penance", self = true },
                { key = "powerInfusion", talent = "powerInfusion", self = true }, { key = "powerWordShield", self = true } },
            buffs = { { key = "powerInfusion", talent = "powerInfusion", quiet = true } },
            missing = { fire }, gates = { focus } },
        { key = "holy", tab = 2, mana = true, Next = firstOf("prayerOfMending", "penance"),
            cooldowns = { { key = "prayerOfMending", self = true }, { key = "innerFocus", talent = "innerFocus", self = true } },
            missing = { fire }, gates = { focus } },
        { key = "shadow", tab = 3, mana = true, Next = shadow,
            cooldowns = { "mindBlast", "shadowWordDeath", { key = "devouringPlague" } },
            -- Devouring Plague cools down as long as it runs, so a missing one is told only while it can be cast
            dots = { "shadowWordPain", { key = "devouringPlague" } },
            missing = { fire, { key = "shadowform", talent = "shadowform" } },
            gates = {
                { key = "shadowWordDeath", power = "health", above = EXECUTE, when = function(s)
                    return s.channel == nil and not s.Ready("mindBlast") and s.Hits("shadowWordDeath")
                end },
                { key = "darkSacrifice", power = "mana", below = .60 },
            } },
    },
})
