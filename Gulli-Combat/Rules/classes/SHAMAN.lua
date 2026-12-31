-- SHAMAN.lua: what the shaman shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local STACKS = 5 -- Maelstrom Weapon: the bolt is instant with these

-- A fire totem stands: the first totem slot, read by the adapter (G.FireTotem), nil when nobody can tell
local function fireTotem(s) return s.game.FireTotem and s.game.FireTotem() end
local function nova(s) return fireTotem(s) and s.Castable("fireNova") end

local function elemental(s)
    if s.enemy == false then return "lightningBolt", "noEnemy", true end
    if s.Hits("flameShock") and s.Left("flameShock") <= 0 then return "flameShock", "missing" end
    if not s.moving and s.Hits("chainLightning") then return "chainLightning", "ready" end
    if s.moving then
        if s.Hits("earthShock") then return "earthShock", "moving" end
        return "lightningBolt", "moving", true
    end
    return "lightningBolt", "fill"
end

local function enhancement(s)
    if s.enemies > 1 and nova(s) then return "fireNova", "many" end
    if s.enemy == false then return "stormstrike", "noEnemy", true end
    if s.Talent("stormstrike") > 0 and s.Hits("stormstrike") then return "stormstrike", "ready" end
    if s.Hits("flameShock") and s.Left("flameShock") <= 0 then return "flameShock", "missing" end
    if s.Hits("earthShock") then return "earthShock", "ready" end
    if nova(s) then return "fireNova", "ready" end
    return "stormstrike", "wait", true
end

local function restoration(s)
    local left = s.Left("riptide")
    if left > 0 and not s.moving and s.Known("chainHeal") and s.Usable("chainHeal") ~= false
        and (s.castLeft or 0) + s.CastTime("chainHeal", 2.5) < left then
        return "chainHeal", "riptide"
    end
    if s.Talent("riptide") > 0 and s.Castable("riptide") then return "riptide", "ready" end
    return "riptide", "wait", true
end

local tide = { key = "manaTideTotem", power = "mana", below = .50, talent = "manaTideTotem" }
local shield = { key = "lightningShield", any = { "lightningShield", "waterShield" } }
local flame = { key = "flameShock" }

R.Class("SHAMAN", {
    timers = {
        flameShock = { dur = 12, on = "target", cd = 6, share = "shock" }, -- 12: Classic
        earthShock = { cd = 6, share = "shock" },
        frostShock = { cd = 6, share = "shock" },
        stormstrike = { cd = 8 },
        fireNova = { cd = 10 },
        chainLightning = { cd = 6 },
        lightningMastery = { dur = 15, cd = 120 },
        riptide = { dur = 15, cd = 8 }, -- on whoever was healed: the last one counts
        manaTideTotem = { dur = 12, cd = 300 }, -- 12: Classic
    },
    trees = {
        { key = "elemental", tab = 1, mana = true, Next = elemental,
            cooldowns = { "chainLightning", { key = "lightningMastery", talent = "lightningMastery", self = true },
                { key = "fireNova", self = true, lit = nova } },
            dots = { flame },
            buffs = { { key = "lightningMastery", talent = "lightningMastery", quiet = true } },
            procs = { { buff = "elementalFocusBuff", shows = "lightningBolt", talent = "elementalFocus" } },
            missing = { shield },
            -- Chain Lightning is too dear below a fifth of the mana: the bolt instead
            gates = { { key = "lightningBolt", power = "mana", below = .20, free = true }, tide } },
        { key = "enhancement", tab = 2, mana = true, swing = { 0 }, Next = enhancement,
            cooldowns = { { key = "stormstrike", talent = "stormstrike" }, "earthShock",
                { key = "fireNova", self = true, lit = nova } },
            dots = { flame },
            procs = { { buff = "maelstromBuff", atleast = STACKS, shows = "lightningBolt", talent = "maelstromWeapon",
                hide = function(s) return s.Hits("stormstrike") end } },
            missing = { shield } },
        { key = "restoration", tab = 3, mana = true, Next = restoration,
            cooldowns = { { key = "riptide", talent = "riptide", self = true },
                { key = "manaTideTotem", talent = "manaTideTotem", self = true } },
            buffs = { { key = "riptide", talent = "riptide", quiet = true } },
            missing = { shield }, gates = { tide } },
    },
})
