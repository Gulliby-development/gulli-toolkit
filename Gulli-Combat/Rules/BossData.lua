-- BossData.lua: the debuffs a raid wants on a boss, by the spell ids that give them.
-- Taken from HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

-- kind: group (any member fills the slot), raid, personal (only the own one counts). classes: who can put it up.
R.BOSS = {
    -- A. 5 Non-Stacking Groups (each renders as 1 slot by default, optionally splittable)
    {
        key = "majorArmor", kind = "group", default = true,
        nameEn = "Major Armor",
        subEn = "Sunder, Expose Armor",
        spell = 7386, icon = 132363, stackable = true, maxStacks = 5,
        classSpell = { WARRIOR = 7386, ROGUE = 8647 },
        -- From 1.60.2 on (PTR 71567) Sunder and Expose Armor carry no aura of their own: both set one shared debuff,
        -- Sundered Armor (1334481-1334485, 30 s, 5 stacks), Expose by its combo points. It stands in both lists, so that
        -- split up neither slot calls the other's armor missing. Unknown to the live client (71542) and without effect.
        members = {
            {
                key = "sunderArmor", kind = "member", parentKey = "majorArmor",
                nameEn = "Sunder Armor",
                spell = 7386, icon = 132363, stackable = true, maxStacks = 5,
                classes = { WARRIOR = true },
                idList = {
                    7386, 7405, 8380, 11596, 11597, 11971, 13444, 15502,
                    15572, 16145, 21081, 24317, 25051, 27991, 365663,
                    1334481, 1334482, 1334483, 1334484, 1334485,
                },
            },
            {
                key = "exposeArmor", kind = "member", parentKey = "majorArmor",
                nameEn = "Expose Armor",
                spell = 8647, icon = 132354, stackable = false,
                classes = { ROGUE = true },
                idList = {
                    8647, 8648, 8649, 8650, 8651, 8652, 11197, 11198,
                    1334481, 1334482, 1334483, 1334484, 1334485,
                },
            },
        },
    },
    {
        key = "minorArmor", kind = "group", default = true,
        nameEn = "Minor Armor",
        subEn = "Faerie Fire, CoR, Dust, Procs",
        spell = 770, icon = 136033, stackable = true, maxStacks = 3,
        classSpell = { DRUID = 770, WARLOCK = 704, HUNTER = 1265904 },
        members = {
            {
                key = "faerieFire", kind = "member", parentKey = "minorArmor",
                nameEn = "Faerie Fire",
                spell = 770, icon = 136033, stackable = false,
                classes = { DRUID = true },
                idList = {
                    770, 778, 784, 1070, 6950, 9749, 9907, 13424, 13752, 16498,
                    16857, 17390, 17391, 17392, 20656, 21670, 1286041, 1288561, 1289452,
                },
            },
            {
                key = "curseOfRecklessness", kind = "member", parentKey = "minorArmor",
                nameEn = "Curse of Recklessness",
                spell = 704, icon = 136225, stackable = false,
                classes = { WARLOCK = true },
                idList = { 704, 7658, 7659, 11717, 16231, 1225841 },
            },
            {
                key = "dustCloud", kind = "member", parentKey = "minorArmor",
                nameEn = "Dust Cloud",
                spell = 1265904, icon = 136018, stackable = false,
                classes = { HUNTER = true },
                idList = { 1265899, 1265901, 1265902, 1265903, 1265904 },
            },
            {
                key = "armorShatter", kind = "member", parentKey = "minorArmor",
                nameEn = "Armor Shatter (Annihilator)",
                spell = 16928, icon = 132357, stackable = true, maxStacks = 3,
                idList = { 16928 },
            },
            {
                key = "punctureArmor", kind = "member", parentKey = "minorArmor",
                nameEn = "Puncture Armor",
                spell = 17315, icon = 132340, stackable = true, maxStacks = 3,
                idList = { 11791, 17315, 434837, 1293005 },
            },
        },
    },
    {
        key = "attackPower", kind = "group", default = true,
        nameEn = "Attack Power",
        subEn = "Demo Shout, Roar, Screech +2",
        spell = 1160, icon = 132366, stackable = false,
        classSpell = { WARRIOR = 1160, DRUID = 99, HUNTER = 24579, PALADIN = 440667, PRIEST = 19285 },
        members = {
            {
                key = "demoralizingShout", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Shout",
                spell = 1160, icon = 132366, stackable = false,
                classes = { WARRIOR = true },
                idList = { 1160, 6190, 11554, 11555, 11556, 13730, 16244, 19778, 23511, 27579 },
            },
            {
                key = "demoralizingRoar", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Roar",
                spell = 99, icon = 132121, stackable = false,
                classes = { DRUID = true },
                idList = { 99, 1735, 9490, 9747, 9898, 10968, 15727, 15971, 20753, 27551 },
            },
            {
                key = "demoralizingScreech", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Screech",
                spell = 24579, icon = 132182, stackable = false,
                classes = { HUNTER = true },
                idList = { 24423, 24424, 24577, 24578, 24579, 24580, 24581, 24582 },
            },
            {
                key = "vindication", kind = "member", parentKey = "attackPower",
                nameEn = "Vindication",
                spell = 440667, icon = 135985, stackable = false,
                classes = { PALADIN = true },
                idList = { 440667, 440668 },
            },
            {
                key = "hexOfWeakness", kind = "member", parentKey = "attackPower",
                nameEn = "Hex of Weakness",
                spell = 19285, icon = 136153, stackable = false,
                classes = { PRIEST = true },
                idList = { 9035, 19281, 19282, 19283, 19284, 19285, 19325, 25816, 459710 },
            },
        },
    },
    {
        key = "attackSpeed", kind = "group", default = true,
        nameEn = "Attack Speed",
        subEn = "Thunder Clap, Thunderfury",
        spell = 6343, icon = 136105, stackable = false,
        classSpell = { WARRIOR = 6343 },
        members = {
            {
                key = "thunderClap", kind = "member", parentKey = "attackSpeed",
                nameEn = "Thunder Clap",
                spell = 6343, icon = 136105, stackable = false,
                classes = { WARRIOR = true },
                idList = {
                    6343, 8198, 8204, 8205, 11580, 11581, 11582, 13532,
                    413589, 461810, 461826, 461827, 461828, 461829, 461830,
                },
            },
            {
                key = "thunderfurySlow", kind = "member", parentKey = "attackSpeed",
                nameEn = "Thunderfury (Attack Speed)",
                spell = 27648, icon = 136018, stackable = false,
                idList = { 27648, 468156, 468157 },
            },
        },
    },
    {
        key = "hitReduction", kind = "group", default = false,
        nameEn = "Hit Reduction",
        subEn = "Insect Swarm, Scorpid Sting",
        spell = 5570, icon = 136045, stackable = false,
        classSpell = { DRUID = 5570, HUNTER = 3043 },
        members = {
            {
                key = "insectSwarm", kind = "member", parentKey = "hitReduction",
                nameEn = "Insect Swarm",
                spell = 5570, icon = 136045, stackable = false,
                classes = { DRUID = true },
                idList = { 5570, 24974, 24975, 24976, 24977 },
            },
            {
                key = "scorpidSting", kind = "member", parentKey = "hitReduction",
                nameEn = "Scorpid Sting",
                spell = 3043, icon = 132169, stackable = false,
                classes = { HUNTER = true },
                idList = { 3043, 18545 },
            },
        },
    },

    -- B. 12 Independent Raid Debuffs
    {
        key = "curseOfElements", kind = "raid", default = true,
        nameEn = "Curse of the Elements",
        subEn = "All 6 magic schools in Forever",
        spell = 1311680, icon = 136130, stackable = false,
        classes = { WARLOCK = true },
        idList = { 11723, 11724, 402792, 440892, 1311676, 1311677, 1311680 },
    },
    {
        key = "huntersMark", kind = "raid", default = true,
        nameEn = "Hunter's Mark",
        subEn = "Ranged attack power",
        spell = 1130, icon = 132212, stackable = false,
        classes = { HUNTER = true },
        idList = { 1130, 14323, 14324, 14325, 1213268 },
    },
    {
        key = "judgementOfWisdom", kind = "raid", default = true,
        nameEn = "Judgement of Wisdom",
        subEn = "Mana restore on hit",
        spell = 20186, icon = 135960, stackable = false,
        classes = { PALADIN = true },
        idList = { 20186, 20354, 20355, 25757 },
    },
    {
        key = "judgementOfLight", kind = "raid", default = true,
        nameEn = "Judgement of Light",
        subEn = "Healing on melee hits",
        spell = 20185, icon = 135917, stackable = false,
        classes = { PALADIN = true },
        idList = { 20185, 20344, 20345, 20346, 25752, 28775 },
    },
    {
        key = "judgementOfCrusader", kind = "raid", default = false,
        nameEn = "Judgement of the Crusader",
        subEn = "Holy damage taken",
        spell = 20188, icon = 135924, stackable = false,
        classes = { PALADIN = true },
        idList = { 20188, 20300, 20301, 20302, 20303, 21183, 25942, 456496 },
    },
    {
        key = "curseOfWeakness", kind = "raid", default = false,
        nameEn = "Curse of Weakness",
        subEn = "Stacks with Demo Shout in Forever",
        spell = 702, icon = 136138, stackable = false,
        classes = { WARLOCK = true },
        idList = { 702, 1108, 1109, 6205, 7646, 8552, 11707, 11708, 11980, 12493, 12741, 17227, 18267, 21007 },
    },
    {
        key = "curseOfTongues", kind = "raid", default = false,
        nameEn = "Curse of Tongues",
        subEn = "Slower enemy spell casts",
        spell = 1714, icon = 136140, stackable = false,
        classes = { WARLOCK = true },
        idList = { 1714, 11719, 12889, 13338, 15470, 25195, 402794, 444046 },
    },
    {
        key = "spellVulnerability", kind = "raid", default = false,
        nameEn = "Spell Vulnerability (Nightfall)",
        subEn = "+15% spell damage taken",
        spell = 23605, icon = 135900, stackable = false,
        idList = { 23605 },
    },
    {
        key = "giftOfArthas", kind = "raid", default = false,
        nameEn = "Gift of Arthas",
        subEn = "+8 physical damage taken",
        spell = 11374, icon = 136066, stackable = false,
        idList = { 11374 },
    },
    {
        key = "vampiricEmbrace", kind = "raid", default = false,
        nameEn = "Vampiric Embrace",
        subEn = "Party healing from shadow damage",
        spell = 15286, icon = 136230, stackable = false,
        classes = { PRIEST = true },
        idList = { 15286, 15290, 461966, 1237618 },
    },
    {
        key = "thunderfuryNR", kind = "raid", default = false,
        nameEn = "Thunderfury (Nature Resist)",
        subEn = "-25 Nature Resist (independent)",
        spell = 21992, icon = 135358, stackable = false,
        idList = { 21992 },
    },
    {
        key = "judgementOfJustice", kind = "raid", default = false,
        nameEn = "Judgement of Justice",
        subEn = "Prevents fleeing / limits speed",
        spell = 20184, icon = 135971, stackable = false,
        classes = { PALADIN = true },
        idList = { 20184, 25944, 25945 },
    },

    -- C. 5 Personal (FromCaster in Forever) Debuffs — all default off and HARMFUL|PLAYER
    {
        key = "stormstrike", kind = "personal", default = false, personal = true,
        nameEn = "Stormstrike",
        subEn = "Own Nature spells",
        spell = 17364, icon = 132314, stackable = false,
        classes = { SHAMAN = true },
        idList = { 17364, 410156 },
    },
    {
        key = "fireVulnerability", kind = "personal", default = false, personal = true,
        nameEn = "Fire Vulnerability",
        subEn = "Improved Scorch",
        spell = 22959, icon = 135827, stackable = true, maxStacks = 5,
        classes = { MAGE = true },
        idList = { 22959 },
    },
    {
        key = "wintersChill", kind = "personal", default = false, personal = true,
        nameEn = "Winter's Chill",
        subEn = "Cone of Cold stacks",
        spell = 12579, icon = 135836, stackable = true, maxStacks = 5,
        classes = { MAGE = true },
        idList = { 11180, 12579 },
    },
    {
        key = "shadowWeaving", kind = "personal", default = false, personal = true,
        nameEn = "Shadow Weaving",
        subEn = "5 Shadow stacks",
        spell = 15258, icon = 136123, stackable = true, maxStacks = 5,
        classes = { PRIEST = true },
        idList = { 15257, 15258 },
    },
    {
        key = "shadowVulnerability", kind = "personal", default = false, personal = true,
        nameEn = "Shadow Vulnerability",
        subEn = "Improved Shadow Bolt",
        spell = 17794, icon = 136197, stackable = false,
        classes = { WARLOCK = true },
        idList = { 17794 },
    },
}
