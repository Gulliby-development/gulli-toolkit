local _, ns = ...

-- The buffs each class can give, by rank 1 spell id. The game gives the names in the
-- client's language, so nothing here needs a translation. A spell the client does not
-- know (an id Forever lacks, or a talent not taken) is left out at run time.
--   who:   "all" (everyone), "mana" (classes with mana), "self", "thorns" (a setting),
--          "blessing" (a setting per class and role)
--   also:  other spells whose buff counts as this one (the group versions, Greater Blessings)
--   group: the spell that buffs a whole party at once (its rank 1). Its buff counts as the
--          single one on everybody, also when you cannot cast it yourself (another player gave it)
--   groupRanks: the group spell's higher rank ids, cast when you know one
--   race:  a racial spell, shown only for that race
--   ranks: the higher rank ids, for a client that knows only the rank it taught
--   anyOf: one at a time and each a choice of the moment (paladin auras, shields): any one of
--          the choice's list that is on counts, so the player is never asked to swap
local B = {}
ns.Buffs = B

B.CLASS = {
    PRIEST = {
        { key = "fort", id = 1243, group = 21562, groupRanks = { 21564 }, who = "all" },
        { key = "spirit", id = 14752, group = 27681, who = "mana" },
        { key = "shadow", id = 976, group = 27683, who = "all", off = true },
        { key = "innerfire", id = 588, who = "self" },
        -- Racial self buffs: listed only for that race (UnitRace's second value) or when known.
        { key = "touch", id = 2652, who = "self", race = "Scourge",
          ranks = { 19261, 19262, 19264, 19265, 19266 } },
        { key = "shadowguard", id = 18137, who = "self", race = "Troll",
          ranks = { 19308, 19309, 19310, 19311, 19312 } },
    },
    MAGE = {
        { key = "int", id = 1459, group = 23028, who = "mana" },
        { key = "armor", who = "self", choice = "magearmor" },
    },
    DRUID = {
        { key = "motw", id = 1126, group = 21849, groupRanks = { 21850 }, who = "all" },
        { key = "thorns", id = 467, who = "thorns" },
        { key = "omen", id = 16864, who = "self" },
    },
    PALADIN = {
        { key = "blessing", who = "blessing" },
        { key = "aura", who = "self", choice = "aura", anyOf = true },
        { key = "fury", id = 25780, who = "self", off = true },
    },
    WARRIOR = {
        { key = "shout", id = 6673, who = "self" },
    },
    WARLOCK = {
        { key = "armor", who = "self", choice = "lockarmor" },
    },
    HUNTER = {
        { key = "aspect", who = "self", choice = "aspect" },
    },
    SHAMAN = {
        { key = "shield", who = "self", choice = "shield", anyOf = true },
        { key = "weapon", who = "self", choice = "weapon", weapon = true },
    },
}

-- Blessings: the plain spell and its Greater version, which counts as the same buff.
-- alsoRanks: the Greater version's higher rank ids. Forever has no Blessing of Salvation or Light.
B.BLESSINGS = {
    { key = "might", id = 19740, also = { 25782 }, alsoRanks = { 25916 } },
    { key = "wisdom", id = 19742, also = { 25894 }, alsoRanks = { 25918 } },
    { key = "kings", id = 20217, also = { 25898 } },
    { key = "sanctuary", id = 20911, also = { 25899 } },
}

-- Self buffs picked in the settings, one of each list. "auto" takes the last one the
-- player knows (the lists go from the low level spell to the high level one).
B.CHOICES = {
    magearmor = {
        { key = "frost", id = 168 },
        { key = "ice", id = 7302 },
        { key = "mage", id = 6117 },
    },
    lockarmor = {
        { key = "skin", id = 687 },
        { key = "demon", id = 706 },
    },
    aura = {
        { key = "devotion", id = 465 },
        { key = "retribution", id = 7294 },
        { key = "concentration", id = 19746 },
        { key = "shadowres", id = 19876 },
        { key = "frostres", id = 19888 },
        { key = "fireres", id = 19891 },
        { key = "sanctity", id = 20218 },
    },
    aspect = {
        { key = "monkey", id = 13163 },
        { key = "hawk", id = 13165 },
        { key = "cheetah", id = 5118 },
        { key = "pack", id = 13159 },
        { key = "wild", id = 20043 },
    },
    shield = {
        { key = "lightning", id = 324 },
        { key = "water", id = 24398 },
    },
    weapon = {
        { key = "rockbiter", id = 8017 },
        { key = "flametongue", id = 8024 },
        { key = "frostbrand", id = 8033 },
        { key = "windfury", id = 8232 },
    },
}

-- The start value of each choice; "auto" is offered only where it is the default.
B.CHOICE_DEFAULT = {
    shield = "lightning", weapon = "off", magearmor = "auto", lockarmor = "auto",
    aura = "devotion", aspect = "off",
}

-- Your next blessing when another paladin gave the one you would cast: Kings, then the
-- class's own (Might or Wisdom), then Sanctuary for a tank. Never Wisdom without mana,
-- never Might on a caster.
B.BLESS_NEXT = { "kings", "own", "might", "wisdom", "sanctuary" }
B.CASTERS = { MAGE = true, WARLOCK = true, PRIEST = true }

-- Classes without mana get no Intellect or Spirit.
B.NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true }

B.CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN" }

-- Blessing defaults: Might for melee, Wisdom for casters and hunters, Kings for tanks.
B.BLESS_DEFAULT = {
    WARRIOR = "might", ROGUE = "might", HUNTER = "wisdom", MAGE = "wisdom", WARLOCK = "wisdom",
    PRIEST = "wisdom", DRUID = "might", SHAMAN = "might", PALADIN = "might",
    TANK = "kings", HEALER = "wisdom",
}
