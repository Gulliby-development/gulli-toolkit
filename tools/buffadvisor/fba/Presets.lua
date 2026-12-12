local _, ns = ...

-- Built-in stat weights for every class and spec, used when PawnForever
-- isn't loaded (when it is, its scale wins: it also follows talents and the
-- player's own edits). Stat keys match PawnForever's so either can feed
-- Weights.lua.
--
-- How these were made (Forever Buff Advisor's own model, not a sim):
--   * Each spec's headline stat is 1 (Strength, Agility, spell damage,
--     healing, or Stamina for tanks).
--   * Other stats are converted through the game's formulas at level 60:
--       - Warrior, Paladin, Shaman, Druid: 1 Strength = 2 attack power.
--       - Rogue: 1 Agility = 1 attack power + 1% crit per 29 Agility; 1 Strength = 1 AP.
--       - Hunter: 1 Agility = 2 ranged AP + 1% crit per 53 Agility; melee AP barely matters.
--       - Warrior, Paladin, Shaman: 1% crit per 20 Agility. Druid (cat): 1 Agility = 1 AP + 1% per 20.
--       - 14 attack power = 1 weapon DPS. Off hands hit for half.
--       - 1% melee crit or hit ~ 25 attack power; 1% spell crit ~ 10 spell damage, 1% spell hit ~ 12.
--       - 1 Stamina = 10 health; 1 Intellect = 15 mana.
--   * Mana, Spirit and regen are sized by how much a spec runs out of mana.
--   * The order is checked against the published WoW Forever guides (Icy Veins'
--     Forever section, Warcraft Tavern, wow.gg), all preliminary as of late 2026.
--
-- HIT and CRIT are per 1% and at their level 60 worth (Weights.lua scales
-- them down while leveling; `spell` specs faster, as spell power on gear
-- grows faster than level). MELEE_DPS / OFFHAND_DPS are per point of weapon
-- DPS and MELEE_HIT per point of average hit, which Weights.lua turns into a
-- value for +damage from stones. HP5 is left out: Weights.lua sizes it from
-- Stamina.
--
-- `match` finds the spec in the talent tree's name; `leveling` marks the
-- class's default before any talent points are spent.

local SOURCE = "Forever Buff Advisor's model from the game's stat formulas"

ns.presets = {
    WARRIOR = {
        {
            key = "ARMS", name = "Arms", match = "arms", leveling = true, source = SOURCE,
            weights = {
                STRENGTH = 1, AGILITY = 0.62, STAMINA = 0.2, ATTACK_POWER = 0.5, HIT = 12.5, CRIT = 12.5,
                MELEE_DPS = 7, MELEE_HIT = 0.5, ARMOR = 0.01,
            },
        },
        {
            key = "FURY", name = "Fury", match = "fury", source = SOURCE .. "; dual wield",
            weights = {
                STRENGTH = 1, AGILITY = 0.62, STAMINA = 0.15, ATTACK_POWER = 0.5, HIT = 14, CRIT = 12.5,
                MELEE_DPS = 7, MELEE_HIT = 0.3, OFFHAND_DPS = 3.5, ARMOR = 0.01,
            },
        },
        {
            key = "PROTECTION", name = "Protection", match = "protection", source = SOURCE .. "; tank: Stamina first",
            weights = {
                STAMINA = 1, ARMOR = 0.1, AGILITY = 0.6, STRENGTH = 0.5, ATTACK_POWER = 0.25, HIT = 8, CRIT = 3,
                MELEE_DPS = 2, MELEE_HIT = 0.2,
            },
        },
    },
    PALADIN = {
        {
            key = "HOLY", name = "Holy", match = "holy", spell = true, source = SOURCE .. "; healer",
            weights = { HEALING = 1, INTELLECT = 0.8, MP5 = 2.5, SPIRIT = 0.3, CRIT = 8, STAMINA = 0.15 },
        },
        {
            key = "PROTECTION", name = "Protection", match = "protection", source = SOURCE .. "; tank: Stamina first, holy damage for threat",
            weights = {
                STAMINA = 1, ARMOR = 0.08, SPELL_DAMAGE = 0.5, HOLY_DAMAGE = 0.45, INTELLECT = 0.3, STRENGTH = 0.3,
                AGILITY = 0.4, ATTACK_POWER = 0.15, HIT = 6, MP5 = 0.8,
            },
        },
        {
            key = "RETRIBUTION", name = "Retribution", match = "retribution", leveling = true, source = SOURCE .. "; two-hander",
            weights = {
                STRENGTH = 1, AGILITY = 0.55, STAMINA = 0.2, ATTACK_POWER = 0.5, INTELLECT = 0.25, SPELL_DAMAGE = 0.3,
                HOLY_DAMAGE = 0.25, HIT = 12, CRIT = 12, MELEE_DPS = 7, MELEE_HIT = 0.5, MP5 = 0.5, SPIRIT = 0.1,
            },
        },
    },
    HUNTER = {
        -- Melee attack power (firewater, Lodestone) does little for a ranged attacker.
        {
            key = "BEAST_MASTERY", name = "Beast Mastery", match = "beast", leveling = true, source = SOURCE,
            weights = {
                AGILITY = 1, INTELLECT = 0.15, STAMINA = 0.25, SPIRIT = 0.05, ATTACK_POWER = 0.1, HIT = 10, CRIT = 9,
                MP5 = 0.6, MELEE_DPS = 0.5,
            },
        },
        {
            key = "MARKSMANSHIP", name = "Marksmanship", match = "marksmanship", source = SOURCE,
            weights = {
                AGILITY = 1, INTELLECT = 0.15, STAMINA = 0.2, SPIRIT = 0.05, ATTACK_POWER = 0.1, HIT = 11, CRIT = 10,
                MP5 = 0.6,
            },
        },
        {
            key = "SURVIVAL", name = "Survival", match = "survival", source = SOURCE,
            weights = {
                AGILITY = 1, INTELLECT = 0.15, STAMINA = 0.25, SPIRIT = 0.05, ATTACK_POWER = 0.12, HIT = 10, CRIT = 10,
                MP5 = 0.6, MELEE_DPS = 1,
            },
        },
    },
    ROGUE = {
        {
            key = "ASSASSINATION", name = "Assassination", match = "assassination", source = SOURCE .. "; daggers",
            weights = {
                AGILITY = 1, STRENGTH = 0.54, STAMINA = 0.2, ATTACK_POWER = 0.54, HIT = 13.5, CRIT = 13.5,
                MELEE_DPS = 7.5, MELEE_HIT = 0.8, OFFHAND_DPS = 3.75,
            },
        },
        {
            key = "COMBAT", name = "Combat", match = "combat", leveling = true, source = SOURCE .. "; swords or maces",
            weights = {
                AGILITY = 1, STRENGTH = 0.54, STAMINA = 0.2, ATTACK_POWER = 0.54, HIT = 13.5, CRIT = 12,
                MELEE_DPS = 7.5, MELEE_HIT = 0.6, OFFHAND_DPS = 3.75,
            },
        },
        {
            key = "SUBTLETY", name = "Subtlety", match = "subtlety", source = SOURCE .. "; daggers",
            weights = {
                AGILITY = 1, STRENGTH = 0.54, STAMINA = 0.2, ATTACK_POWER = 0.54, HIT = 13.5, CRIT = 12,
                MELEE_DPS = 7.5, MELEE_HIT = 0.8, OFFHAND_DPS = 3.75,
            },
        },
    },
    PRIEST = {
        {
            key = "DISCIPLINE", name = "Discipline", match = "discipline", spell = true, source = SOURCE .. "; healer",
            weights = { HEALING = 1, INTELLECT = 0.9, SPIRIT = 0.5, MP5 = 2.5, SPELL_DAMAGE = 0.15, CRIT = 6, STAMINA = 0.15 },
        },
        {
            key = "HOLY", name = "Holy", match = "holy", spell = true, source = SOURCE .. "; healer, Spirit-heavy",
            weights = { HEALING = 1, INTELLECT = 0.8, SPIRIT = 0.6, MP5 = 2.5, CRIT = 6, STAMINA = 0.15 },
        },
        {
            key = "SHADOW", name = "Shadow", match = "shadow", spell = true, leveling = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, SHADOW_DAMAGE = 0.95, INTELLECT = 0.35, SPIRIT = 0.35, MP5 = 0.6, HIT = 12, CRIT = 6,
                STAMINA = 0.2,
            },
        },
    },
    SHAMAN = {
        {
            key = "ELEMENTAL", name = "Elemental", match = "elemental", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, NATURE_DAMAGE = 0.95, FIRE_DAMAGE = 0.15, INTELLECT = 0.4, MP5 = 0.6, SPIRIT = 0.1,
                HIT = 12, CRIT = 10, STAMINA = 0.15,
            },
        },
        {
            key = "ENHANCEMENT", name = "Enhancement", match = "enhancement", leveling = true,
            source = SOURCE .. "; two-handed (no dual wield in Forever)",
            weights = {
                STRENGTH = 1, AGILITY = 0.55, STAMINA = 0.2, ATTACK_POWER = 0.5, INTELLECT = 0.2, SPELL_DAMAGE = 0.2,
                HIT = 12, CRIT = 12, MELEE_DPS = 7, MELEE_HIT = 0.5, MP5 = 0.3, SPIRIT = 0.1,
            },
        },
        {
            key = "RESTORATION", name = "Restoration", match = "restoration", spell = true, source = SOURCE .. "; healer",
            weights = { HEALING = 1, INTELLECT = 0.8, MP5 = 2.5, SPIRIT = 0.4, CRIT = 7, STAMINA = 0.15 },
        },
    },
    MAGE = {
        {
            key = "ARCANE", name = "Arcane", match = "arcane", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, ARCANE_DAMAGE = 0.6, FROST_DAMAGE = 0.3, FIRE_DAMAGE = 0.2, INTELLECT = 0.5,
                SPIRIT = 0.2, MP5 = 0.7, HIT = 12, CRIT = 9, STAMINA = 0.15,
            },
        },
        {
            key = "FIRE", name = "Fire", match = "fire", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, FIRE_DAMAGE = 0.95, FROST_DAMAGE = 0.1, ARCANE_DAMAGE = 0.05, INTELLECT = 0.45,
                SPIRIT = 0.15, MP5 = 0.6, HIT = 12, CRIT = 11, STAMINA = 0.15,
            },
        },
        {
            key = "FROST", name = "Frost", match = "frost", spell = true, leveling = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, FROST_DAMAGE = 0.95, FIRE_DAMAGE = 0.05, ARCANE_DAMAGE = 0.05, INTELLECT = 0.45,
                SPIRIT = 0.15, MP5 = 0.6, HIT = 12, CRIT = 9, STAMINA = 0.15,
            },
        },
    },
    WARLOCK = {
        {
            key = "AFFLICTION", name = "Affliction", match = "affliction", spell = true, leveling = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, SHADOW_DAMAGE = 0.95, FIRE_DAMAGE = 0.05, STAMINA = 0.3, INTELLECT = 0.3,
                SPIRIT = 0.1, MP5 = 0.5, HIT = 12, CRIT = 4,
            },
        },
        {
            key = "DEMONOLOGY", name = "Demonology", match = "demonology", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, SHADOW_DAMAGE = 0.9, FIRE_DAMAGE = 0.2, STAMINA = 0.35, INTELLECT = 0.3,
                SPIRIT = 0.1, MP5 = 0.5, HIT = 12, CRIT = 7,
            },
        },
        {
            key = "DESTRUCTION", name = "Destruction", match = "destruction", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, SHADOW_DAMAGE = 0.9, FIRE_DAMAGE = 0.3, STAMINA = 0.25, INTELLECT = 0.3,
                SPIRIT = 0.1, MP5 = 0.5, HIT = 12, CRIT = 10,
            },
        },
    },
    DRUID = {
        {
            key = "BALANCE", name = "Balance", match = "balance", spell = true, source = SOURCE,
            weights = {
                SPELL_DAMAGE = 1, ARCANE_DAMAGE = 0.6, NATURE_DAMAGE = 0.5, INTELLECT = 0.4, SPIRIT = 0.2, MP5 = 0.6,
                HIT = 12, CRIT = 9, STAMINA = 0.15,
            },
        },
        {
            -- In cat or bear form the weapon doesn't swing, so stones and oils do nothing.
            key = "FERAL", name = "Feral", match = "feral", leveling = true, source = SOURCE .. "; cat form",
            weights = {
                AGILITY = 1, STRENGTH = 0.89, STAMINA = 0.3, ATTACK_POWER = 0.44, HIT = 11, CRIT = 11, ARMOR = 0.05,
            },
        },
        {
            key = "RESTORATION", name = "Restoration", match = "restoration", spell = true, source = SOURCE .. "; healer",
            weights = { HEALING = 1, INTELLECT = 0.8, SPIRIT = 0.6, MP5 = 2.5, CRIT = 5, STAMINA = 0.15 },
        },
    },
}
