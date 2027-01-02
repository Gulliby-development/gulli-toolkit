-- WARRIOR.lua: what the warrior shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local BATTLE, DEFENSIVE, BERSERKER = 17, 18, 19 -- GetShapeshiftFormID
local GCD = 1.5
local DRAGONKIN, GIANT = 2, 5

-- Execute is refused for more than rage: the target is above 20 % (true), else maybe (false or nil)
local function noExecute(s)
    local usable, noPower = s.Usable("execute")
    return usable == false and noPower ~= true
end

local function overpower(s) return s.form == BATTLE and s.Usable("overpower") == true and s.Hits("overpower") end
local function spear(s)
    return s.form == BATTLE and s.Talent("spearingStrike") > 0 and s.Usable("spearingStrike") == true
        and s.Hits("spearingStrike")
end

local function arms(s)
    if s.enemy == false then return "mortalStrike", "noEnemy", true end
    if overpower(s) then return "overpower", "dodge" end
    if s.Hits("mortalStrike") then return "mortalStrike", "ready" end
    if s.Usable("execute") == true and s.Hits("execute") then return "execute", "execute" end
    if spear(s) then return "spearingStrike", "ready" end
    -- In Berserker Stance outside of the execute phase: over to Battle Stance while Mortal Strike cools down
    if s.form == BERSERKER and noExecute(s) and s.Talent("spearingStrike") > 0 and s.Ready("spearingStrike")
        and s.CdLeft("mortalStrike") >= GCD then
        return "battleStance", "dance"
    end
    return "mortalStrike", "wait", true
end

-- pref "furyFirst": "ww" (at first) Whirlwind > Execute > Bloodthirst, "bt" Execute > Bloodthirst > Whirlwind
-- (better from about 1500 attack power on)
local function fury(s)
    local ww, bt = s.Castable("whirlwind"), s.Hits("bloodthirst")
    if s.enemy == false then
        if ww and s.enemies > 1 then return "whirlwind", "many" end
        return "bloodthirst", "noEnemy", true
    end
    if s.form == DEFENSIVE then
        if bt then return "bloodthirst", "ready" end
        return "bloodthirst", "wait", true
    end
    local execute = s.Usable("execute") == true and s.Hits("execute")
    if s.enemies > 1 and ww then return "whirlwind", "many" end
    if s.Pref("furyFirst") == "bt" then
        if execute then return "execute", "execute" end
        if bt then return "bloodthirst", "ready" end
        if ww then return "whirlwind", "ready" end
    else
        if ww then return "whirlwind", "ready" end
        if execute then return "execute", "execute" end
        if bt then return "bloodthirst", "ready" end
    end
    if overpower(s) then return "overpower", "dodge" end
    if spear(s) then return "spearingStrike", "ready" end
    if s.CdLeft("whirlwind") < s.CdLeft("bloodthirst") then return "whirlwind", "wait", true end
    return "bloodthirst", "wait", true
end

local function prot(s)
    if s.enemy == false then return "shieldSlam", "noEnemy", true end
    if s.Usable("revenge") == true and s.Hits("revenge") then return "revenge", "ready" end
    if s.Hits("shieldSlam") then return "shieldSlam", "ready" end
    if s.Known("sunderArmor") ~= false and s.InRange("sunderArmor") ~= false then return "sunderArmor", "fill" end
    return "shieldSlam", "wait", true
end

local shout = { key = "battleShout" }
local sunder = { key = "sunderArmor", everyone = true, quiet = true } -- anyone's: the container without "mine only"

R.Class("WARRIOR", {
    timers = {
        rend = { dur = { 9, 12, 15, 18, 21, 21, 21 }, on = "target" }, -- Classic
        sunderArmor = { dur = 30, on = "target", stack = 5 }, -- Classic; the own ones only
        mortalStrike = { cd = 6 },
        overpower = { cd = 5 },
        spearingStrike = { cd = 15 },
        bloodthirst = { cd = 6 },
        whirlwind = { cd = 10 },
        recklessSwings = { dur = 8, charges = 4, cd = 15 },
        shieldSlam = { cd = 6 },
        revenge = { cd = 5 }, -- Classic
        shieldBlock = { dur = 5, charges = 1, cd = 5 }, -- Classic
        shieldWall = { dur = 12, cd = 1800 }, -- Classic
        lastStand = { dur = 20, cd = 600 }, -- Classic
        deathWish = { dur = 30, cd = 180 }, -- Classic
        recklessness = { dur = 15, cd = 1800 }, -- Classic
        berserkerRage = { dur = 10, cd = 30 }, -- Classic
        sweepingStrikes = { dur = 20, cd = 30 }, -- Classic
        bloodrage = { cd = 60 }, -- Classic
        battleShout = { dur = 120 }, -- Classic
        thunderClap = { dur = { 10, 14, 18, 22, 26, 30 }, on = "target", cd = 4 }, -- Classic
        demoralizingShout = { dur = 30, on = "target" }, -- Classic
    },
    -- Reckless Swings: each own melee swing is a charge
    OnSwing = function(T, kind, now)
        if kind == R.Swings.MAIN or kind == R.Swings.OFF then T.Spend("recklessSwings", now) end
    end,
    OnBlock = function(T, now) T.Spend("shieldBlock", now) end,
    trees = {
        { key = "arms", tab = 1, resource = "rage", swing = { 0 }, Next = arms,
            cooldowns = { "mortalStrike", { key = "spearingStrike", talent = "spearingStrike", lit = spear }, "whirlwind",
                { key = "sweepingStrikes", talent = "sweepingStrikes", self = true } },
            dots = { "rend", sunder },
            procs = { { buff = "bloodthrillBuff", shows = "overpower", talent = "bloodthrill" } },
            lit = { { key = "overpower", when = overpower }, "execute" },
            missing = { shout },
            -- Too much rage to change the stance: above it Tactical Mastery loses some
            gates = { { key = "heroicStrike", power = "rage", above = .25, talent = "tacticalMastery", free = true,
                when = function(s) return s.form == BERSERKER end } } },
        { key = "fury", tab = 2, resource = "rage", swing = { 0, 1 }, Next = fury,
            cooldowns = { "bloodthirst", { key = "whirlwind", self = true }, { key = "deathWish", self = true } },
            dots = { sunder },
            buffs = { { key = "recklessSwings", talent = "recklessSwings", quiet = true } },
            procs = { { buff = "flurryWarrior", shows = "flurryWarrior", known = false, talent = "flurry" },
                { buff = "goreDrinkerBuff", shows = "goreDrinkerBuff", known = false, talent = "goreDrinker" } },
            lit = { "execute", { key = "overpower", when = overpower },
                { key = "recklessSwings", talent = "recklessSwings" } },
            missing = { shout } },
        { key = "protection", tab = 3, resource = "rage", swing = { 0 }, Next = prot,
            cooldowns = { "shieldSlam", { key = "shieldWall", self = true }, { key = "lastStand", self = true } },
            -- the two shouts' debuffs are a tank's to keep up when tasked: their time shows, a missing one is not nagged
            dots = { { key = "sunderArmor", everyone = true }, { key = "thunderClap", quiet = true, everyone = true },
                { key = "demoralizingShout", quiet = true, everyone = true } },
            buffs = { { key = "shieldBlock", quiet = true } },
            lit = { "revenge" },
            missing = { shout, { key = "defensiveStance", up = function(s)
                if s.form == nil then return nil end
                return s.form == DEFENSIVE
            end } } },
    },
    -- Spearing Strike hits twice as hard on these
    SpearTwice = function(kind) return kind == DRAGONKIN or kind == GIANT end,
})
