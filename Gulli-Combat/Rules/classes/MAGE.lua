-- MAGE.lua: what the mage shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local MAX = 4 -- charges of Arcane Blast
local MARGIN = .3 -- seconds kept for the lag at the end of the charges

-- pref "wrathNeed": the charges Arcane Wrath is pressed at (4 at first)
local function arcane(s)
    if s.enemy == false then return "arcaneBlast", "noEnemy", true end
    if s.casting == "arcaneWrath" then return "arcaneWrath", "casting", true end
    local wrath = s.Known("arcaneWrath")
    local ready = wrath and s.Castable("arcaneWrath")
    if s.Up("presenceOfMind") and ready then return "arcaneWrath", "instant" end
    local left, rest = s.Left("arcaneCharges"), s.castLeft or 0
    local stacks = left > 0 and s.Stacks("arcaneCharges") or 0
    if s.casting == "arcaneBlast" and (stacks == 0 or rest < left) then
        stacks = math.min(MAX, stacks + 1) -- the one under way lands inside the window
        if left <= 0 then left = rest + R.CHARGES end
    end
    local blast = not s.moving and s.Hits("fireBlast") -- an instant that costs one global cooldown
    local need = rest + s.CastTime("arcaneWrath", 3.5) + MARGIN
    if s.moving then
        if s.Hits("fireBlast") then return "fireBlast", "moving" end
        return "arcaneBlast", "moving", true
    end
    if wrath and stacks >= (s.Pref("wrathNeed") or MAX) then
        if ready then
            if left < need then return "arcaneBlast", "tooLate" end
            if blast and s.casting == nil and left >= need + 1.5 then return "fireBlast", "ready" end
            return "arcaneWrath", "charges"
        end
        if blast then return "fireBlast", "ready" end
        return "arcaneBlast", "ready"
    end
    if not wrath and stacks >= MAX and left > s.CastTime("arcaneBlast", 2.5) then
        return "arcaneMissiles", "charges" -- without the talent the charges go into Missiles or run out
    end
    if blast then return "fireBlast", "ready" end
    return "arcaneBlast", stacks > 0 and "charges" or "ready"
end
R.CHARGES = 18 -- seconds from the FIRST charge on: a later one does not make it longer

-- Procs are drawn by the game in a fight, so Next names only what an own clock can tell
local function fire(s)
    if s.enemy == false then return "fireball", "noEnemy", true end
    if s.Talent("improvedScorch") > 0 and not s.moving and s.Hits("scorch")
        and (s.Stacks("fireVulnerability") < 5 or s.Left("fireVulnerability") < 6) then
        return "scorch", "missing"
    end
    if s.Hits("fireBlast") then return "fireBlast", s.moving and "moving" or "ready" end
    if s.moving then return "fireball", "moving", true end
    return "fireball", "fill"
end

local function frost(s)
    if s.enemy == false then return "frostbolt", "noEnemy", true end
    if s.Known("coneOfCold") and s.Hits("coneOfCold") and s.Stacks("wintersChillDebuff") >= 5 then
        return "coneOfCold", "charges"
    end
    if s.moving then
        if s.Known("iceLance") and s.Hits("iceLance") then return "iceLance", "moving" end
        return "frostbolt", "moving", true
    end
    return "frostbolt", "fill"
end

local armor = { key = "mageArmors" }
local evocation = { key = "evocation", power = "mana", below = .20 }

R.Class("MAGE", {
    timers = {
        arcaneCharges = { dur = 18, stack = MAX, fromFirst = true, window = true },
        arcaneWrath = { cd = 6 },
        arcanePower = { dur = 15, cd = 180 }, -- Classic
        presenceOfMind = { cd = 180 }, -- Classic
        evocation = { cd = 480 }, -- Classic
        fireBlast = { cd = 8, share = "blast" },
        iceLance = { cd = 8, share = "blast" },
        combustion = { cd = 180 }, -- Classic
        fireVulnerability = { dur = 30, stack = 5, on = "target", window = true }, -- own Scorches that were cast; resists unseen
        wintersChillDebuff = { dur = 15, stack = 5, on = "target", window = true }, -- own frost casts; resists unseen
        coneOfCold = { cd = 10 },
        coldSnap = { cd = 600, resets = { "coneOfCold", "iceBarrier", "frostNova", "iceLance" } },
        iceBarrier = { dur = 60, cd = 30 }, -- 60: Classic
        frostNova = { cd = 25 }, -- Classic
        blastWave = { cd = 45 }, -- Classic
        counterspell = { cd = 30 }, -- Classic
    },
    OnCast = function(T, keys, now)
        local G = R.Game
        for _, key in ipairs(keys) do
            if key == "arcaneBlast" then T.Start("arcaneCharges", now)
            elseif key == "arcaneWrath" then T.Stop("arcaneCharges")
            elseif key == "scorch" and G and (G.Talent("improvedScorch") or 0) > 0 then T.Start("fireVulnerability", now)
            elseif (key == "frostbolt" or key == "coneOfCold") and G and (G.Talent("wintersChill") or 0) > 0 then
                T.Start("wintersChillDebuff", now)
            end
        end
    end,
    trees = {
        { key = "arcane", tab = 1, mana = true, Next = arcane,
            cooldowns = { { key = "arcaneWrath", lit = function(s)
                return s.Castable("arcaneWrath") and s.Stacks("arcaneCharges") >= (s.Pref("wrathNeed") or MAX)
            end }, "fireBlast", { key = "arcanePower", talent = "arcanePower", self = true },
                { key = "presenceOfMind", talent = "presenceOfMind", self = true } },
            buffs = { { key = "arcaneCharges", known = "arcaneBlast", quiet = true } },
            procs = { { buff = "missileBarrageBuff", shows = "arcaneMissiles", talent = "missileBarrage" },
                { buff = "heatingUpBuff", atleast = 3, shows = "pyroblast", talent = "heatingUp" } },
            missing = { armor }, gates = { evocation } },
        { key = "fire", tab = 2, mana = true, Next = fire,
            cooldowns = { "fireBlast", { key = "combustion", self = true }, { key = "blastWave", self = true } },
            dots = { { key = "fireVulnerability", talent = "improvedScorch", known = "scorch", low = 6, everyone = true } },
            procs = { { buff = "heatingUpBuff", atleast = 3, shows = "pyroblast", talent = "heatingUp" },
                { buff = "missileBarrageBuff", shows = "arcaneMissiles", talent = "missileBarrage" },
                { buff = "fingersOfFrostBuff", shows = "fireBlast", talent = "fingersOfFrost" } },
            missing = { armor }, gates = { evocation } },
        { key = "frost", tab = 3, mana = true, Next = frost,
            cooldowns = { { key = "coneOfCold", self = true, lit = function(s)
                return s.Castable("coneOfCold") and s.Stacks("wintersChillDebuff") >= 5
            end },
                -- Cold Snap is for a second Cone: only while the first still cools down for a while
                { key = "coldSnap", talent = "coldSnap", self = true, lit = function(s)
                    return s.Castable("coldSnap") and s.CdLeft("coneOfCold") >= 7
                end }, "iceLance" },
            dots = { { key = "wintersChillDebuff", talent = "wintersChill", known = "frostbolt", everyone = true } },
            procs = { { buff = "fingersOfFrostBuff", shows = "iceLance", talent = "fingersOfFrost" },
                { buff = "missileBarrageBuff", shows = "arcaneMissiles", talent = "missileBarrage" } },
            missing = { armor, { key = "iceBarrier", talent = "iceBarrier", when = function(s) return s.Castable("iceBarrier") end } },
            gates = { evocation } },
    },
})
