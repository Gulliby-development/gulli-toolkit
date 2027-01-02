-- Extra.lua: spells the class rules name that Spells.lua lacks. Loads right after Spells.lua.
-- Where only rank 1 stands here the adapter finds the known rank by the spell's name (R.LearnNames).
-- Taken from HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local more = {
    -- Paladin (Hammer of Wrath, Exorcism and Holy Wrath: Hammer.lua; the rest: rank 1)
    hammerOfWrath = { 24275, 24274, 24239 },
    exorcism = { 879, 5614, 5615, 10312, 10313, 10314 },
    holyWrath = { 2812, 10318 },
    consecration = { 26573, 20116, 20922, 20923, 20924 },
    hammerOfJustice = { 853 },
    holyLight = { 635 },
    -- Warrior (Thunder Clap and Demoralizing Shout: rank 1, the known rank is found by the name)
    thunderClap = { 6343 },
    demoralizingShout = { 1160 },
    deathWish = { 12328 }, -- Fury; 12292 is Sweeping Strikes here as in Classic (HIVE has the two the other way round)
    recklessness = { 1719 },
    berserkerRage = { 18499 },
    sweepingStrikes = { 12292 },
    sunderArmor = { 7386, 7405, 8380, 11596, 11597 },
    -- Rogue
    coldBlood = { 14177 },
    vanish = { 1856, 1857 },
    -- Druid
    demoralizingRoar = { 99 },
    tigersFury = { 5217, 6793, 9845, 9846 },
    maul = { 6807 },
    swipe = { 779 },
    enrage = { 5229 },
    bash = { 5211, 6798, 8983 },
    -- Paladin: what a Judgement leaves on the target (Light, Wisdom, the Crusader, Justice; ids from BossData.lua)
    judgementDebuff = { 20185, 20344, 20345, 20346, 25752, 28775, 20186, 20354, 20355, 25757,
        20188, 20300, 20301, 20302, 20303, 21183, 25942, 456496, 20184, 25944, 25945 },
    -- Hunter
    trueshotAura = { 19506 },
    bestialWrath = { 19574 },
    feignDeath = { 5384 },
    -- Mage
    combustion = { 11129 },
    -- Shaman
    chainHeal = { 1064 },
    -- Priest
    renew = { 139 },
}
for key, ids in pairs(more) do R.RANKS[key] = R.RANKS[key] or ids end

-- The paladin's seals: every rank by family, and the buff ("copy") a swing under the seal leaves (Twist.lua).
R.SEALS = {
    command = { copy = 1311703, 20375, 20915, 20918, 20919, 20920 },
    righteousness = { copy = 1311704, 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },
    fury = { copy = 1311701, 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },
    justice = { copy = 1311705, 20164 },
    light = { copy = 1328198, 20165, 20347, 20348, 20349 },
    wisdom = { copy = 1328206, 20166, 20356, 20357 },
    crusader = { 21082, 20162, 20305, 20306, 20307, 20308 },
    martyrdom = { 407798 },
}
