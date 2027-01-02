-- WARLOCK.lua: what the warlock shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

-- Keeps the own damage over time up, then fills
local function dots(s, keys)
    for _, key in ipairs(keys) do
        if s.Known(key) and s.Hits(key) and s.Left(key) <= 0
            and not (s.moving and s.CastTime(key, 0) > 0) then return key end
    end
end

local function affliction(s)
    if s.enemy == false then return "shadowBolt", "noEnemy", true end
    if s.channel == "wrack" then return "wrack", "channel", true end
    -- One bane at a time: Doom counts as the bane too
    local bane = s.Up("baneOfDoom") and "corruption" or "baneOfAgony"
    local key = dots(s, { "corruption", bane, "siphonLife" })
    if key then return key, "missing" end
    if s.moving then return "corruption", "moving", true end
    if s.Talent("wrack") > 0 and s.Hits("wrack") then return "wrack", "ready" end
    return "shadowBolt", "fill"
end

local function demonology(s)
    if s.enemy == false then return "shadowBolt", "noEnemy", true end
    local key = dots(s, { "corruption" })
    if key then return key, "missing" end
    if s.moving then return "shadowBolt", "moving", true end
    if s.Talent("demonicBrand") > 0 and s.Hits("searingPain") and s.Left("demonicBrandDebuff") <= 0 then
        return "searingPain", "missing"
    end
    return "shadowBolt", "fill"
end

local function destruction(s)
    if s.enemy == false then return "shadowBolt", "noEnemy", true end
    if s.Talent("conflagrate") > 0 and s.Hits("conflagrate") and s.Usable("conflagrate") == true then
        return "conflagrate", "ready"
    end
    local key = dots(s, { "immolate" })
    if key then return key, "missing" end
    if s.Talent("shadowAndFlame") > 0 and s.Hits("shadowburn") then return "shadowburn", "ready" end
    if s.moving then return "shadowBolt", "moving", true end
    if s.Hits("soulFire") then return "soulFire", "ready" end
    -- pref "fireFill": Incinerate in place of Shadow Bolt
    if s.Pref("fireFill") and s.Known("incinerate") then return "incinerate", "fill" end
    return "shadowBolt", "fill"
end

local armor = { key = "demonArmor" }
local coil = { key = "deathCoil" }

R.Class("WARLOCK", {
    timers = {
        corruption = { dur = { 12, 15, 18, 18, 18, 18, 18 }, on = "target" }, -- Classic
        baneOfAgony = { dur = 24, on = "target", stops = { "baneOfDoom" } }, -- Classic
        baneOfDoom = { dur = 60, on = "target", cd = 60, stops = { "baneOfAgony" } }, -- Classic
        siphonLife = { dur = 30, on = "target" }, -- Classic
        immolate = { dur = 15, on = "target" }, -- Classic
        wrack = { dur = 6, on = "target", window = true },
        demonicBrandDebuff = { dur = 15, on = "target", window = true }, -- the length is a guess: put right out of a fight
        conflagrate = { cd = 10 },
        shadowburn = { cd = 15 },
        soulFire = { cd = 60 }, -- Decimation makes it 45 % shorter a rank: Cut below
        deathCoil = { cd = 120 }, -- Classic
    },
    Cut = function(key, game)
        if key == "soulFire" then return 60 * math.min(1, .45 * (game.Talent("decimation") or 0)) end
        return 0
    end,
    OnCast = function(T, keys, now)
        for _, key in ipairs(keys) do
            if key == "searingPain" and R.Game and (R.Game.Talent("demonicBrand") or 0) > 0 then
                T.Start("demonicBrandDebuff", now)
            end
        end
    end,
    -- Soul shards: warn below this many
    warn = { shardsLow = 3 },
    trees = {
        { key = "affliction", tab = 1, mana = true, Next = affliction,
            cooldowns = { coil },
            dots = { "corruption", { key = "baneOfAgony", alt = "baneOfDoom" },
                { key = "siphonLife", talent = "siphonLife" }, "immolate" },
            procs = { { buff = "nightfallBuff", shows = "shadowBolt", talent = "nightfall" } },
            missing = { armor } },
        { key = "demonology", tab = 2, mana = true, Next = demonology,
            cooldowns = { "soulFire", coil },
            dots = { { key = "demonicBrandDebuff", talent = "demonicBrand", known = "searingPain" }, "corruption",
                { key = "baneOfDoom", alt = "baneOfAgony" }, "immolate" },
            procs = { { buff = "decimationBuff", shows = "soulFire", talent = "decimation" } },
            missing = { armor } },
        { key = "destruction", tab = 3, mana = true, Next = destruction,
            cooldowns = { { key = "conflagrate", talent = "conflagrate" }, "shadowburn", "soulFire" },
            dots = { "immolate", "corruption", { key = "baneOfDoom", alt = "baneOfAgony" } },
            procs = { { buff = "shadowAndFlameFireBuff", shows = "shadowburn", talent = "shadowAndFlame" },
                { buff = "shadowAndFlameShadowBuff", shows = "shadowburn", talent = "shadowAndFlame" } },
            missing = { armor } },
    },
})
