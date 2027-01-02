-- PALADIN.lua: what the paladin shows and presses, tree by tree. Rules only: the format is in README.md.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
-- "Classic" marks a duration or cooldown taken from Classic: not checked in WoW Forever.
local _, ns = ...
local R = ns.Rules

local DEMON, UNDEAD = 3, 6 -- UnitCreatureType's second value
local function unholy(s) return s.kind == DEMON or s.kind == UNDEAD end
local function sealUp(s) return R.Seal.Now(s.now) ~= nil end
-- The seal to put up when none is: each tree its own, then what the character has. Any seal that is up counts.
local function seals(...)
    local list = {}
    for _, key in ipairs({ ... }) do list[#list + 1] = { key = key, up = sealUp } end
    return list
end
-- The copies of a seal count only with Unsealed Wrath, Retribution's last talent: true, false, or nil for not told
local function copies(s)
    local rank = s.game.Talent and s.game.Talent("unsealedWrath")
    if rank == nil then return nil end
    return rank > 0
end
R.SealCopies = function(game)
    local rank = game and game.Talent and game.Talent("unsealedWrath")
    if rank == nil then return nil end
    return rank > 0
end

-- pref "sealCopies": how many copies of the seal to gather before the Judgement (3 at first)
-- Without the talent there is nothing to wait for: Judgement is pressed when it is ready
local function judge(s)
    if copies(s) == false then
        if s.Hits("judgement") then return "now", "ready" end
        return nil, "cooling"
    end
    return R.Seal.Judge(s.now, s.Pref("sealCopies"), s.Hits("judgement"), s.CdLeft("judgement"))
end

local function ret(s)
    if s.Talent("holyShock") > 0 then -- the Shock build
        if s.enemy == false then return "holyShock", "noEnemy", true end
        if s.Hits("holyShock") then
            if s.Talent("divineFavor") > 0 and s.Castable("divineFavor") then return "divineFavor", "ready" end
            return "holyShock", "ready"
        end
    end
    if s.enemy == false then return "judgement", "noEnemy", true end
    if not sealUp(s) then return s.Known("sealOfCommand") == false and "sealOfRighteousness" or "sealOfCommand", "noSeal" end
    local now, why = judge(s)
    if now == "now" then return "judgement", why end
    if s.Usable("hammerOfWrath") == true and s.Hits("hammerOfWrath") then return "hammerOfWrath", "execute" end
    if s.Hits("holyStrike") then return "holyStrike", "ready" end
    if unholy(s) and s.Hits("exorcism") then return "exorcism", "ready" end
    return "judgement", now or why, true
end

local function prot(s)
    if s.Talent("holyShield") > 0 and s.combat and s.Castable("holyShield") and s.Left("holyShield") < 1 then
        return "holyShield", "missing"
    end
    if s.enemy == false then return "judgement", "noEnemy", true end
    if not sealUp(s) then return s.Known("sealOfFury") == false and "sealOfRighteousness" or "sealOfFury", "noSeal" end
    if s.Hits("holyStrike") then return "holyStrike", "ready" end
    if s.Hits("judgement") then return "judgement", "ready" end
    if s.Talent("swiftJudgement") > 0 and s.Hits("swiftJudgement") then return "swiftJudgement", "ready" end
    if s.Castable("consecration") then return "consecration", "ready" end
    return "holyStrike", "wait", true
end

local function holy(s)
    local vigil = s.Talent("lightsVigil") > 0
    if s.Castable("holyShock") then
        if vigil and not s.Up("lightsVigil") and s.Castable("lightsVigil") then return "lightsVigil", "ready" end
        return "holyShock", vigil and s.Up("lightsVigil") and "window" or "ready"
    end
    return "holyShock", "wait", true
end

local unholyLit = { key = "exorcism", when = function(s) return unholy(s) and s.Hits("exorcism") end }

R.Class("PALADIN", {
    timers = {
        judgement = { cd = 10 }, -- less by Improved Judgement and five pieces of Justice: Cut below
        swiftJudgement = { cd = 60 },
        holyStrike = { cd = 10 },
        holyShield = { dur = 10, charges = 4, cd = 10 },
        consecration = { dur = 8, cd = 8 },
        exorcism = { cd = 15 },
        holyWrath = { cd = 60 },
        hammerOfWrath = { cd = 6 },
        hammerOfJustice = { cd = 60 }, -- Classic
        holyShock = { cd = 10 },
        divineFavor = { cd = 120 }, -- Classic
        lightsVigil = { dur = 30 },
        righteousFury = { dur = 1800 },
    },
    Cut = function(key, game)
        if key == "judgement" then
            return 10 - R.Seal.JudgeCd(game.Talent("improvedJudgement"), game.Set("justice"))
        end
        if key == "holyStrike" and (game.Talent("shieldsworn") or 0) > 0 then return 4 end
        return 0
    end,
    OnBlock = function(T, now) T.Spend("holyShield", now) end,
    trees = {
        { key = "holy", tab = 1, mana = true, Next = holy,
            cooldowns = { { key = "holyShock", talent = "holyShock", self = true },
                { key = "divineFavor", talent = "divineFavor", self = true },
                { key = "lightsVigil", talent = "lightsVigil", self = true } },
            buffs = { { key = "lightsVigil", talent = "lightsVigil", quiet = true } },
            procs = { { buff = "infusionOfLightBuff", shows = "holyLight", talent = "infusionOfLight" } } },
        { key = "protection", tab = 2, mana = true, swing = { 0 }, Next = prot,
            cooldowns = { "holyStrike", { key = "judgement", lit = function(s) return sealUp(s) and s.Hits("judgement") end },
                { key = "consecration", self = true }, { key = "holyShock", talent = "holyShock" },
                { key = "swiftJudgement", talent = "swiftJudgement", self = true } },
            buffs = { { key = "holyShield", talent = "holyShield", when = function(s) return s.combat end } },
            procs = { { buff = "reckoningBuff", shows = "reckoningBuff", known = false, talent = "reckoning" },
                { buff = "redoubtBuff", shows = "redoubtBuff", known = false, talent = "redoubt" } },
            lit = { { key = "hammerOfWrath" }, unholyLit },
            missing = { "righteousFury", unpack(seals("sealOfFury", "sealOfRighteousness", "sealOfCommand")) } },
        { key = "retribution", tab = 3, mana = true, swing = { 0 }, seal = true, Next = ret,
            -- Judgement lights up only once the seal copies are there
            cooldowns = { "holyStrike", { key = "judgement", lit = function(s) return judge(s) == "now" end },
                { key = "holyShock", talent = "holyShock" }, { key = "consecration", self = true } },
            dots = { { key = "judgementDebuff", known = "judgement", game = true, everyone = true } },
            procs = { { buff = "vengeanceBuff", shows = "vengeanceBuff", known = false, talent = "vengeance" } },
            lit = { { key = "hammerOfWrath" }, unholyLit,
                { key = "holyWrath", when = function(s) return unholy(s) and s.Castable("holyWrath") end } },
            missing = seals("sealOfCommand", "sealOfRighteousness", "sealOfFury") },
    },
})
