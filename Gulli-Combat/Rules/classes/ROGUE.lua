-- ROGUE.lua: what the rogue shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

-- Shank gives energy: it is a waste near the cap. The gate shows it only at or below this share of the energy.
local function shankCap(low) return { key = "shank", power = "energy", below = low } end
local function shankCd(game) return (game.Talent("flashOfSteel") or 0) > 0 and 7.5 or 10 end

local function finish(s, order)
    for _, key in ipairs(order) do
        if s.Known(key) and s.Left(key) <= R.LOW and s.Usable(key) ~= false then return key, "missing" end
    end
end
-- The builder of the tree with the long ones kept up. Points and energy are hidden in a fight: the game refuses a
-- finisher without points (Usable false), so a key told here can be pressed as far as anyone may know.
local function rogue(builder, order)
    return function(s)
        local builder = s.Known(builder) == false and "sinisterStrike" or builder
        if s.enemy == false then return builder, "noEnemy", true end
        if s.Usable("riposte") == true and s.Hits("riposte") then return "riposte", "parry" end
        local key, why = finish(s, order)
        if key then return key, why end
        if s.Talent("ghostlyStrike") > 0 and s.Hits("ghostlyStrike") then return "ghostlyStrike", "ready" end
        return builder, "fill"
    end
end

local poison = { key = "poisonDebuffs", known = false, game = true }
-- Garrote goes on from stealth or through Vanish: its time shows, a missing one is not nagged
local garrote = { key = "garrote", quiet = true }
local slice = { key = "sliceAndDice", when = function(s) return s.combat end }

R.Class("ROGUE", {
    timers = {
        shank = { cd = 10 }, -- 7.5 with Flash of Steel: Cut below
        venomBuff = { dur = 6, window = true }, -- starts with the own Shank once Venom is learned
        deathMark = { dur = 6, on = "target" },
        ghostlyStrike = { dur = 7, cd = 20 }, -- the cooldown is Classic's
        adrenalineRush = { dur = 15, cd = 300 },
        bladeFlurry = { dur = 15, cd = 120 },
        riposte = { cd = 6 },
        sliceAndDice = { dur = 6, perPoint = 3 }, -- Classic: 9 to 21 s; longer with Improved Slice and Dice, which is not in it
        rupture = { dur = 6, perPoint = 2, on = "target" }, -- Classic: 8 to 16 s
        garrote = { dur = 18, on = "target" }, -- Classic
        hemorrhage = { dur = 15, on = "target" }, -- Classic
        coldBlood = { cd = 180 }, -- Classic
        vanish = { dur = 10, cd = 300 }, -- Classic
        preparation = { cd = 600, resets = { "shank", "coldBlood", "vanish", "ghostlyStrike", "adrenalineRush", "bladeFlurry" } }, -- Classic
    },
    Cut = function(key, game)
        if key == "shank" then return 10 - shankCd(game) end
        return 0
    end,
    OnCast = function(T, keys, now)
        for _, key in ipairs(keys) do
            if key == "shank" and R.Game and (R.Game.Talent("venom") or 0) > 0 then T.Start("venomBuff", now) end
        end
    end,
    trees = {
        { key = "assassination", tab = 1, resource = "energy", points = "combo", swing = { 0, 1 },
            Next = rogue("mutilate", { "sliceAndDice", "rupture" }),
            cooldowns = { "shank", { key = "coldBlood", self = true }, { key = "vanish", self = true } },
            dots = { garrote, "rupture", poison },
            buffs = { slice, { key = "venomBuff", talent = "venom", quiet = true, known = "shank" } },
            gates = { shankCap(.70) } },
        { key = "combat", tab = 2, resource = "energy", points = "combo", swing = { 0, 1 },
            Next = rogue("shank", { "sliceAndDice" }),
            cooldowns = { "shank", { key = "adrenalineRush", talent = "adrenalineRush", self = true },
                { key = "bladeFlurry", talent = "bladeFlurry", self = true } },
            dots = { garrote, poison },
            buffs = { slice, { key = "bladeFlurry", quiet = true }, { key = "adrenalineRush", quiet = true } },
            lit = { "riposte" },
            gates = { { key = "shank", power = "energy", below = .60, talent = "flashOfSteel" },
                { key = "shank", power = "energy", below = .80, when = function(s) return s.Talent("flashOfSteel") == 0 end },
                { key = "adrenalineRush", power = "energy", below = .50, talent = "adrenalineRush",
                    when = function(s) return s.Up("sliceAndDice") end } } },
        { key = "subtlety", tab = 3, resource = "energy", points = "combo", swing = { 0, 1 },
            Next = rogue("hemorrhage", { "sliceAndDice", "rupture" }),
            cooldowns = { "shank", { key = "ghostlyStrike", talent = "ghostlyStrike" }, { key = "vanish", self = true } },
            dots = { "rupture", garrote, { key = "hemorrhage", talent = "hemorrhage" } },
            buffs = { slice, { key = "ghostlyStrike", talent = "ghostlyStrike", quiet = true } },
            gates = { shankCap(.70) } },
    },
})
