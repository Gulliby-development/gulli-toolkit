-- DRUID.lua: what the druid shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local CAT, BEAR, DIRE_BEAR, MOONKIN = 1, 5, 8, 31 -- GetShapeshiftFormID

-- Starfire while the eclipse is up; its charges are hidden in a fight, so only an own count is used, when there is one
local function balance(s)
    if s.enemy == false then return "wrath", "noEnemy", true end
    if s.Hits("insectSwarm") and s.Known("insectSwarm") and s.Left("insectSwarm") <= 0 then return "insectSwarm", "missing" end
    if s.Hits("moonfire") and s.Left("moonfire") <= 0 then return "moonfire", s.moving and "moving" or "missing" end
    if s.moving then return "wrath", "moving", true end
    if s.Up("eclipseBuff") then
        local charges = s.Stacks("eclipseBuff")
        if s.casting == "starfire" then charges = charges - 1 end
        if charges > 0 then return "starfire", "charges" end
    end
    return "wrath", "fill"
end

local function cat(s)
    if s.enemy == false then return "shred", "noEnemy", true end
    if s.Known("faerieFire") and s.Hits("faerieFire") and s.Left("faerieFire") <= 0 then return "faerieFire", "missing" end
    -- Points are hidden: the game refuses Rip without them
    if s.Known("rip") and s.Usable("rip") == true and s.Hits("rip") and s.Left("rip") <= 0 then return "rip", "missing" end
    if s.Known("rake") and s.Hits("rake") and s.Left("rake") <= 0 then return "rake", "missing" end
    if s.Hits("shred") then return "shred", "fill" end
    return "shred", "wait", true
end

local function bear(s)
    if s.enemy == false then return "maul", "noEnemy", true end
    if s.Talent("primalBite") > 0 and s.Hits("primalBite") then return "primalBite", "ready" end
    if s.Known("faerieFire") and s.Hits("faerieFire") and s.Left("faerieFire") <= 0 then return "faerieFire", "missing" end
    if s.Talent("lacerate") > 0 and s.Hits("lacerate")
        and (s.Stacks("lacerate") < 5 or s.Left("lacerate") <= R.LOW) then return "lacerate", "missing" end
    if s.enemies > 1 and s.Castable("swipe") then return "swipe", "many" end
    if s.Usable("maul") ~= false then return "maul", "fill" end
    return "maul", "wait", true
end

local function healer(s)
    if s.Talent("wildGrowth") > 0 and s.Castable("wildGrowth") then return "wildGrowth", "ready" end
    if s.Talent("swiftmend") > 0 and s.Usable("swiftmend") == true and s.Castable("swiftmend") then
        return "swiftmend", "ready"
    end
    return s.Talent("wildGrowth") > 0 and "wildGrowth" or "swiftmend", "wait", true
end

local innervate = { key = "innervate", power = "mana", below = .45 }
local faerie = { key = "faerieFire", everyone = true }

R.Class("DRUID", {
    timers = {
        moonfire = { dur = { 9, 12, 12, 12, 12, 12, 12, 12, 12, 12 }, on = "target" }, -- Classic
        insectSwarm = { dur = 12, on = "target" }, -- Classic
        faerieFire = { dur = 40, on = "target" }, -- Classic
        rake = { dur = 9, on = "target" }, -- Classic
        rip = { dur = 12, on = "target" }, -- Classic
        lacerate = { dur = 15, stack = 5, on = "target" }, -- Classic (from a later game)
        demoralizingRoar = { dur = 30, on = "target" }, -- Classic
        eclipseBuff = { dur = 15, stack = 4, window = true },
        shiftingPower = { cd = 8 },
        tigersFury = { dur = 6 }, -- Classic
        primalBite = { cd = 6 },
        growl = { cd = 10 }, -- Classic
        challengingRoar = { cd = 600 }, -- Classic
        barkskin = { dur = 15, cd = 60 }, -- Classic
        frenziedRegen = { dur = 10, cd = 180 }, -- Classic
        enrage = { dur = 10, cd = 60 }, -- Classic
        bash = { cd = 60 }, -- Classic
        feralCharge = { cd = 15 }, -- Classic
        innervate = { dur = 20, cd = 360 }, -- 20: Classic
        wildGrowth = { cd = 6 },
        swiftmend = { cd = 15 },
    },
    -- Eclipse: a Wrath gives two charges, a Starfire takes one
    OnCast = function(T, keys, now)
        if not (R.Game and (R.Game.Talent("eclipse") or 0) > 0) then return end
        for _, key in ipairs(keys) do
            if key == "wrath" then
                T.Start("eclipseBuff", now)
                T.Start("eclipseBuff", now)
            elseif key == "starfire" then T.Spend("eclipseBuff", now) end
        end
    end,
    trees = {
        { key = "balance", tab = 1, mana = true, Next = balance,
            cooldowns = { { key = "innervate", self = true }, { key = "barkskin", self = true } },
            dots = { "moonfire", "insectSwarm" },
            procs = { { buff = "eclipseBuff", shows = "starfire", talent = "eclipse" },
                { buff = "clearcastingBuff", shows = "wrath", talent = "omenOfClarity" } },
            missing = { { key = "moonkinForm", talent = "moonkinForm", up = function(s)
                if s.form == nil then return nil end
                return s.form == MOONKIN
            end } },
            gates = { innervate } },
        -- Two trees of one tab: the form decides, else the first
        { key = "cat", tab = 2, form = { [CAT] = true }, resource = "energy", points = "combo", swing = { 0 }, Next = cat,
            cooldowns = { { key = "shiftingPower", talent = "shiftingPower", self = true }, "faerieFire" },
            dots = { "rip", "rake" },
            procs = { { buff = "clearcastingBuff", shows = "shred", talent = "omenOfClarity" } },
            gates = { { key = "shiftingPower", power = "energy", below = .50, talent = "shiftingPower" } } },
        { key = "bear", tab = 2, form = { [BEAR] = true, [DIRE_BEAR] = true }, resource = "rage", swing = { 0 }, Next = bear,
            cooldowns = { { key = "primalBite", talent = "primalBite" }, "growl", { key = "barkskin", self = true },
                { key = "frenziedRegen", self = true } },
            dots = { { key = "lacerate", talent = "lacerate" }, faerie, { key = "demoralizingRoar", quiet = true, everyone = true } },
            procs = { { buff = "clearcastingBuff", shows = "maul", talent = "omenOfClarity" } } },
        { key = "restoration", tab = 3, mana = true, Next = healer,
            cooldowns = { { key = "wildGrowth", talent = "wildGrowth", self = true },
                { key = "swiftmend", talent = "swiftmend", self = true }, { key = "innervate", self = true } },
            procs = { { buff = "clearcastingBuff", shows = "rejuvenation", talent = "omenOfClarity" } },
            gates = { innervate } },
    },
})
