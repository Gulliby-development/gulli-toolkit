-- HUNTER.lua: what the hunter shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

-- The hawks (Summon Hawk): two at most, 18 seconds each, about a second of flight before the first bite.
-- A plain list on our own clock: R.Hawks(now) -> { seconds left, ... }, the one that ends first in front.
local HAWK = { dur = 18, max = 2 }
R.HAWK = HAWK
function R.Hawks(now)
    local list, out = R.Track.Mem().hawks or {}, {}
    for _, ends in ipairs(list) do if ends > now then table.insert(out, ends - now) end end
    return out
end

-- Seconds until the next Auto Shot, nil before the first one
local function shot(s) return (R.Swings.Left(R.Swings.RANGED, s.now)) end

-- pref "weaveWindow": how late after an Auto Shot an Aimed Shot may still begin (.5 s)
local function ranged(s)
    if s.enemy == false then return "autoShot", "noEnemy", true end
    if s.InRange("autoShot") == false then
        if s.Usable("mongooseBite") == true and s.Hits("mongooseBite") then return "mongooseBite", "close" end
        if s.Hits("raptorStrike") then return "raptorStrike", "close" end
        return "autoShot", "range", true
    end
    if s.Talent("sniperShot") > 0 and not s.moving and s.Hits("sniperShot") then return "sniperShot", "ready" end
    local left, span, since = R.Swings.Left(R.Swings.RANGED, s.now)
    if not s.moving and s.Known("aimedShot") and s.Hits("aimedShot") then
        if not left or not since or since <= (s.Pref("weaveWindow") or .5) or left >= s.CastTime("aimedShot", 3) then
            return "aimedShot", "ready"
        end
        if left <= 1 then return "aimedShot", "afterShot", true end
    end
    if s.Hits("multiShot") then return "multiShot", "ready" end
    if s.Talent("summonHawk") > 0 and s.Hits("summonHawk") and #R.Hawks(s.now) < HAWK.max then return "summonHawk", "ready" end
    if s.Hits("arcaneShot") then return "arcaneShot", "ready" end
    return "autoShot", "wait", true
end

local function melee(s)
    if s.enemy == false then return "raptorStrike", "noEnemy", true end
    if s.Usable("mongooseBite") == true and s.Hits("mongooseBite") then return "mongooseBite", "ready" end
    if s.Hits("raptorStrike") then return "raptorStrike", "ready" end
    if s.Talent("striderKick") > 0 and s.Hits("striderKick") then return "striderKick", "ready" end
    if s.Castable("immolationTrap") then return "immolationTrap", "ready" end
    return "raptorStrike", "wait", true
end
local function survival(s)
    if s.InRange("raptorStrike") == false then return ranged(s) end
    return melee(s)
end

local mark = { key = "huntersMark", everyone = true }
local bite = { key = "mongooseBite" }

R.Class("HUNTER", {
    timers = {
        raptorStrike = { cd = 6 },
        mongooseBite = { cd = 5 },
        striderKick = { cd = 8, share = "aimed" },
        aimedShot = { cd = 6, share = "aimed" },
        multiShot = { cd = 10, share = "aimed" }, -- 10: Classic
        arcaneShot = { cd = 6, share = "arcane" },
        summonHawk = { cd = 6, share = "arcane" },
        sniperShot = { dur = 10, charges = 3, cd = 15 },
        serpentSting = { dur = 15, on = "target" },
        huntersMark = { dur = 120, on = "target" }, -- Classic; the own one only
        immolationTrap = { cd = 30, share = "trap" },
        explosiveTrap = { cd = 30, share = "trap" },
        freezingTrap = { cd = 30, share = "trap" },
        frostTrap = { cd = 30, share = "trap" },
        rapidFire = { dur = 15, cd = 300 }, -- the cooldown is Classic's
        berserking = { dur = 15, cd = 180 }, -- the cooldown is Classic's
        bestialWrath = { dur = 18, cd = 120 }, -- Classic
        feignDeath = { cd = 30 }, -- Classic
        scatterShot = { cd = 30 }, -- Classic
        concussiveShot = { cd = 12 }, -- Classic
    },
    OnCast = function(T, keys, now)
        for _, key in ipairs(keys) do
            if key == "summonHawk" then
                local mem = T.Mem()
                local list = {}
                for _, ends in ipairs(mem.hawks or {}) do if ends > now then table.insert(list, ends) end end
                table.insert(list, now + HAWK.dur)
                while #list > HAWK.max do table.remove(list, 1) end
                mem.hawks = list
            end
        end
    end,
    trees = {
        { key = "beastmastery", tab = 1, mana = true, swing = { 2 }, hawks = true, Next = ranged,
            cooldowns = { { key = "bestialWrath", talent = "bestialWrath", self = true }, "multiShot",
                { key = "rapidFire", self = true } },
            dots = { mark, "serpentSting" }, lit = { bite }, missing = { "trueshotAura" } },
        { key = "marksmanship", tab = 2, mana = true, swing = { 2 }, hawks = true, Next = ranged,
            cooldowns = { "aimedShot", { key = "sniperShot", talent = "sniperShot" }, { key = "rapidFire", self = true } },
            dots = { "serpentSting", mark },
            buffs = { { key = "sniperShot", talent = "sniperShot", quiet = true } }, lit = { bite }, missing = { "trueshotAura" } },
        { key = "survival", tab = 3, mana = true, swing = { 0, 2 }, Next = survival,
            cooldowns = { "raptorStrike", { key = "immolationTrap", self = true }, { key = "striderKick", talent = "striderKick" },
                { key = "feignDeath", self = true } },
            dots = { mark, "serpentSting" }, lit = { bite }, missing = { "trueshotAura" } },
    },
    -- Told on top of every tree: an aspect that dazes in a fight, and a pet with less health than this
    warn = { aspects = { "aspectCheetah", "aspectPack" }, petLow = .20 },
})
