-- Gulli-BuffAdvisor: what to drink, eat and put on the weapon for the character's spec, for
-- levelling, a dungeon or a raid boss. This file holds the rules and the game calls; UI.lua
-- and Hud.lua only show them. It never uses an item itself: only the player's click on a
-- secure button does.

local addon, ns = ...
local L = ns.L
local secret = ns.Game.Secret

-- WoW Forever: one flask; elixirs (and Juju) stack unless they give the same stat; one Blasted
-- Lands buff; two drinks of different stats; one food plus Dragonbreath Chili; a weapon holds an imbue (poison,
-- scroll) and an oil or stone at once; potions share one cooldown, runes and tea another, and
-- explosives a third.
ns.SLOTS = { "flask", "elixir1", "elixir2", "elixir3", "elixir4",
             "elixir5", "elixir6", "elixir7", "elixir8", "blasted", "drink", "drink2", "food", "chili",
             "imbue", "main", "imbue2", "off", "camp", "boss", "health", "resource", "rune", "prepot", "bomb" }
-- The kit list's parts, in the order of ns.SLOTS: each starts with a head (KIT_GROUP_<KEY>).
ns.KIT_GROUPS = {
    { key = "flask", slots = { "flask" } },
    { key = "elixirs", slots = { "elixir1", "elixir2", "elixir3", "elixir4", "elixir5", "elixir6", "elixir7", "elixir8" } },
    { key = "table", slots = { "blasted", "drink", "drink2", "food", "chili" } },
    { key = "weapon", slots = { "imbue", "main", "imbue2", "off" } },
    { key = "other", slots = { "camp", "boss" } },
    { key = "fight", slots = { "health", "resource", "rune", "prepot", "bomb" } },
}
local GROUP_OF = {}
for _, g in ipairs(ns.KIT_GROUPS) do for _, slot in ipairs(g.slots) do GROUP_OF[slot] = g.key end end
function ns.SlotGroup(slot) return GROUP_OF[slot] end
-- The kit's rows with a { head = key, n = count } row before each part that has any. The
-- elixirs under the threshold (extra) follow the elixir part as one { more = n, open } row and,
-- while it is open, their own rows.
function ns.KitBlocks(rows, extra, open)
    local out, last, head = {}, nil, nil
    local more = type(extra) == "table" and #extra > 0 and extra or nil
    local function tail()
        if last ~= "elixirs" or not more then return end
        out[#out + 1] = { more = #more, open = open and true or false }
        if open then for _, r in ipairs(more) do out[#out + 1] = r end end
        more = nil
    end
    for _, r in ipairs(rows or {}) do
        local g = GROUP_OF[r.slot] or "other"
        if g ~= last then
            tail()
            head = { head = g, n = 0 }
            out[#out + 1] = head
            last = g
        end
        head.n = head.n + 1
        out[#out + 1] = r
    end
    tail()
    return out
end
-- The elixir block, in order: a later one never gives a stat an earlier one gives.
ns.ELIXIR_SLOTS = { "elixir1", "elixir2", "elixir3", "elixir4", "elixir5", "elixir6", "elixir7", "elixir8" }
-- The elixir block of a spec as the stat each place gives, in order (the stacking report of
-- 2026-12-16, from Method's guides): "CLASS:SPEC", else the class. A place takes the best elixir
-- that gives its stat and clashes with no earlier one; with none at the character's level it takes
-- the best one that clashes with nothing. Every place of the block is filled while an elixir that
-- helps the spec and clashes with nothing is left (owner's word of 2026-12-16: as many buffs as
-- stack, never cut by strength); the plan only sets the order.
local MELEE3 = { "AGILITY", "STRENGTH", "ATTACK_POWER" }
local HEALER3 = { "MP5", "HEALING" }
ns.ELIXIR_PLAN = {
    WARRIOR = MELEE3, ROGUE = MELEE3, DRUID = MELEE3,
    ["WARRIOR:PROTECTION"] = { "HEALTH", "AGILITY", "STRENGTH", "HP5" },
    HUNTER = { "AGILITY", "MP5" },
    PALADIN = { "STRENGTH", "AGILITY", "ATTACK_POWER" },
    ["PALADIN:PROTECTION"] = { "HEALTH", "SPELL_DAMAGE", "HOLY_DAMAGE", "MP5" },
    ["PALADIN:HOLY"] = HEALER3, ["PRIEST:HOLY"] = HEALER3, ["PRIEST:DISCIPLINE"] = HEALER3,
    ["DRUID:RESTORATION"] = HEALER3, ["SHAMAN:RESTORATION"] = HEALER3,
    PRIEST = { "SPELL_DAMAGE", "SHADOW_DAMAGE" },
    WARLOCK = { "SPELL_DAMAGE", "SHADOW_DAMAGE" },
    MAGE = { "SPELL_DAMAGE", "MP5" },
    ["MAGE:FROST"] = { "SPELL_DAMAGE", "FROST_DAMAGE" },
    ["MAGE:FIRE"] = { "SPELL_DAMAGE", "FIRE_DAMAGE" },
    ["DRUID:BALANCE"] = { "SPELL_DAMAGE", "NATURE_DAMAGE" },
    SHAMAN = { "STRENGTH", "AGILITY", "ATTACK_POWER" },
    ["SHAMAN:ELEMENTAL"] = { "SPELL_DAMAGE", "NATURE_DAMAGE" },
}
function ns.ElixirPlan(class, spec)
    return ns.ELIXIR_PLAN[(class or "") .. ":" .. (spec or "")] or ns.ELIXIR_PLAN[class or ""]
end
-- The weapon slots: the hand and the imbue that goes on it beside the oil or stone.
ns.HAND_OF = { main = "main", imbue = "main", off = "off", imbue2 = "off" }
-- The profiles: Auto follows where the character is, the other four are the player's to edit
-- (a pick of their own per slot, a slot switched off). There are no profiles of the player's own.
ns.CONTEXTS = { "auto", "raid", "dungeon", "farm", "pvp" }
ns.PROFILES = { "raid", "dungeon", "farm", "pvp" }
-- Potions for the fight: used by a click, shown with their cooldown, never asked for.
ns.FIGHT = { health = true, resource = true, rune = true, prepot = true, bomb = true }
ns.WELL_FED = 19705 -- any Well Fed buff has this spell's name
ns.CAMP_SPELL = 1229741 -- Forever's Camp Benefits aura
ns.POST_GAP = 10
ns.CHAT_MAX = 255
ns.HUD_MAX = 17
ns.SOON_MAX = 15 -- minutes, the most of the "about to end" setting
ns.DEFAULTS = {
    context = "auto", notify = true, tooltip = true, hud = false, soonMin = 2,
    needFlask = false, onlyNew = false, hudDir = "right", hudLayout = "line", hudAnim = true,
    readyCard = true, readyPost = false, autoBoss = true, deathNote = true,
}
-- Settings of older versions (budgeting, the stock for an evening): dropped on load.
ns.GONE = { "budget", "budgetGold", "evening", "protBoss" }
-- Where the satchel's list flies out to.
ns.HUD_DIRS = { "right", "left", "down", "up" }
ns.HUD_LAYOUTS = { "line", "double", "ring", "fan" }
ns.OPT_ICON = {
    notify = "Interface\\Icons\\INV_Misc_Bell_01",
    tooltip = "Interface\\Icons\\INV_Misc_Note_01",
    hud = "Interface\\Icons\\INV_Misc_Bag_10",
    soonMin = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    needFlask = "Interface\\Icons\\INV_Potion_62",
    hudDir = "Interface\\Icons\\Ability_Hunter_Pathfinding",
    hudLayout = "Interface\\Icons\\INV_Misc_Bag_10",
    hudAnim = "Interface\\Icons\\Ability_Rogue_Sprint",
    readyCard = "Interface\\Icons\\INV_Misc_Note_01",
    readyPost = "Interface\\Icons\\INV_Misc_GroupLooking",
    autoBoss = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    deathNote = "Interface\\Icons\\Spell_Holy_Resurrection",
}
-- What a stat looks like in "What the kit gives": one game picture per stat.
ns.STAT_ICON = {
    STRENGTH = "Interface\\Icons\\Spell_Nature_Strength",
    AGILITY = "Interface\\Icons\\Spell_Holy_BlessingOfAgility",
    STAMINA = "Interface\\Icons\\Spell_Holy_WordFortitude",
    INTELLECT = "Interface\\Icons\\Spell_Holy_MagicalSentry",
    SPIRIT = "Interface\\Icons\\Spell_Holy_DivineSpirit",
    ATTACK_POWER = "Interface\\Icons\\Ability_Warrior_BattleShout",
    SPELL_DAMAGE = "Interface\\Icons\\Spell_Nature_Lightning",
    HEALING = "Interface\\Icons\\Spell_Holy_FlashHeal",
    ARMOR = "Interface\\Icons\\INV_Chest_Plate06",
    HEALTH = "Interface\\Icons\\INV_Potion_54",
    MANA = "Interface\\Icons\\INV_Potion_76",
    MP5 = "Interface\\Icons\\Spell_Magic_ManaGain",
    HP5 = "Interface\\Icons\\Spell_Nature_Rejuvenation",
    CRIT = "Interface\\Icons\\Ability_CriticalStrike",
    HIT = "Interface\\Icons\\Ability_Marksmanship",
    WEAPON_DAMAGE = "Interface\\Icons\\INV_Sword_27",
    FIRE_DAMAGE = "Interface\\Icons\\Spell_Fire_FireBolt02",
    FROST_DAMAGE = "Interface\\Icons\\Spell_Frost_FrostBolt02",
    SHADOW_DAMAGE = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
    NATURE_DAMAGE = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    HOLY_DAMAGE = "Interface\\Icons\\Spell_Holy_HolyBolt",
    ARCANE_DAMAGE = "Interface\\Icons\\Spell_Nature_StarFall",
    MELEE_DPS = "Interface\\Icons\\INV_Sword_27",
    OFFHAND_DPS = "Interface\\Icons\\INV_Sword_27",
    MELEE_HIT = "Interface\\Icons\\Ability_Marksmanship",
    HASTE = "Interface\\Icons\\Spell_Nature_Bloodlust",
    EXPERTISE = "Interface\\Icons\\Ability_Warrior_Disarm",
}
ns.STAT_ICON_ANY = "Interface\\Icons\\Spell_Nature_Strength"
-- Tabs and tracks: one picture per context and per library type.
ns.CTX_ICON = {
    auto = "Interface\\Icons\\INV_Misc_Map_01", farm = "Interface\\Icons\\INV_Misc_Herb_07",
    dungeon = "Interface\\Icons\\INV_Misc_Key_03", raid = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    pvp = "Interface\\Icons\\INV_Sword_27",
}
ns.TYPE_ICON = {
    all = "Interface\\Icons\\INV_Misc_Bag_10", elixir = "Interface\\Icons\\INV_Potion_32",
    flask = "Interface\\Icons\\INV_Potion_62", food = "Interface\\Icons\\INV_Misc_Food_14",
    weapon = "Interface\\Icons\\INV_Stone_SharpeningStone_05", potion = "Interface\\Icons\\INV_Potion_24",
    scroll = "Interface\\Icons\\INV_Scroll_02", camp = "Interface\\Icons\\Spell_Fire_Fire",
}
ns.SLOT_ICON = {
    flask = "Interface\\Icons\\INV_Potion_62", elixir1 = "Interface\\Icons\\INV_Potion_32",
    elixir2 = "Interface\\Icons\\INV_Potion_25", drink = "Interface\\Icons\\INV_Drink_04",
    food = "Interface\\Icons\\INV_Misc_Food_14", main = "Interface\\Icons\\INV_Stone_SharpeningStone_05",
    off = "Interface\\Icons\\INV_Stone_WeightStone_05", camp = "Interface\\Icons\\Spell_Fire_Fire",
    boss = "Interface\\Icons\\INV_Potion_24", health = "Interface\\Icons\\INV_Potion_54",
    resource = "Interface\\Icons\\INV_Potion_76", prepot = "Interface\\Icons\\INV_Potion_41",
    elixir3 = "Interface\\Icons\\INV_Potion_45", elixir4 = "Interface\\Icons\\INV_Potion_43",
    elixir5 = "Interface\\Icons\\INV_Potion_40", elixir6 = "Interface\\Icons\\INV_Potion_25",
    elixir7 = "Interface\\Icons\\INV_Potion_32", elixir8 = "Interface\\Icons\\INV_Potion_45",
    blasted = "Interface\\Icons\\INV_Potion_61", chili = "Interface\\Icons\\Spell_Fire_Fireball02",
    imbue = "Interface\\Icons\\Ability_Poisons", imbue2 = "Interface\\Icons\\Ability_Rogue_DualWeild",
    rune = "Interface\\Icons\\INV_Misc_Rune_04", bomb = "Interface\\Icons\\INV_Misc_Bomb_08",
    drink2 = "Interface\\Icons\\INV_Drink_03",
}
-- The pools the slots pick from: data slot names.
-- Distilled Firewater gives attack power like Juju Might, so it is one of the elixirs (the two
-- never stack); its attack power is melee only (Raidfold's stack checker), so a hunter or a caster
-- never gets it. The drink slots are alcohol only: the second one holds a drink of another stat
-- than the first (ns.Picks).
local POOL = {
    -- no scrolls: they never stack with a priest's or mage's buff, which a raid always has (owner, 2026-12-17)
    flask = { flask = true }, elixir1 = { elixir = true, familiar = true, misc = true, firewater = true },
    drink = { drink = true }, drink2 = { drink = true }, food = { food = true }, camp = { camp = true },
    blasted = { blasted = true },
    chili = { chili = true },
}
for i = 2, 8 do POOL["elixir" .. i] = POOL.elixir1 end
-- WoW Forever counts each stat once among elixirs, Juju and class buffs, and three class buffs give
-- more than any elixir: Power Word: Fortitude (Stamina), Arcane Intellect (Intellect) and Divine
-- Spirit (Spirit), with their group forms. Sources: Wowhead's Forever consumables guide, whose
-- table names all three for elixirs and Juju; Raidfold's stack checker, whose note on raid buffs
-- is about elixirs and names only Arcane Intellect and Prayer of Spirit; and the owner's reports
-- of 2026-12-18, Greater Intellect, and 2026-12-20, Elixir of the Brute Force beside Fortitude.
-- A raid always has them, so in the kit an elixir's share of these stats counts for nothing: the
-- plain Intellect line gives nothing at all, the Brute Force only its Strength. The Library still
-- lists them whole. Only the elixir pool is covered. A Blasted Lands buff stacks with elixirs and
-- Jujus of the same stat (Raidfold) and with every other category (Wowhead), alcohol with raid
-- buffs of the same stat (Wowhead), and food and flasks were never in question, so they keep
-- every stat: no other slot goes into COVERED_POOL without a source that says so (#1325). The
-- value is the spell the stat comes from; a stat of the kind gets a row here.
ns.COVERED = { STAMINA = 1243, INTELLECT = 1459, SPIRIT = 14752 }
ns.COVERED_NAME = { STAMINA = "Power Word: Fortitude", INTELLECT = "Arcane Intellect", SPIRIT = "Divine Spirit" }
local COVERED_POOL = { elixir = true, familiar = true, misc = true, firewater = true }
-- The stats of an item that count in the kit, and the covered stats it gives (nil when none).
function ns.Counted(it)
    if type(it) ~= "table" or type(it.stats) ~= "table" or not COVERED_POOL[it.slot] then
        return it and it.stats, nil
    end
    local out, lost = {}, nil
    for stat, v in pairs(it.stats) do
        if ns.COVERED[stat] then
            lost = lost or {}
            lost[#lost + 1] = stat
        else
            out[stat] = v
        end
    end
    if lost then table.sort(lost) end
    return out, lost
end
-- The name of the raid buff that gives a covered stat, in the client's language.
function ns.CoveredBy(stat)
    local id = ns.COVERED[stat]
    local n = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if type(n) == "string" and n ~= "" then return n end
    return ns.COVERED_NAME[stat] or stat
end
-- Weapon subclasses a stone or oil fits (the game's item subclass ids).
local FITS = {
    edged = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [13] = true, [15] = true },
    blunt = { [4] = true, [5] = true, [10] = true, [13] = true },
    staff = { [10] = true }, dagger = { [15] = true }, sword = { [7] = true, [8] = true },
}
FITS.melee = {}
for _, k in ipairs({ "edged", "blunt" }) do for sub in pairs(FITS[k]) do FITS.melee[sub] = true end end
local MAIN_HAND, OFF_HAND = 16, 17
-- The raids with what a boss hurts with, where a guide or our tactics say it (hand-made; a boss
-- without a school has no protection slot). Names stay English, like the tactics' boss names.
-- The fourth value is the boss's display id, for its face, and the fifth its creature type
-- (Wowhead's id: 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead, 7 Humanoid),
-- for a potion against that type; both the same as Dungeon Journal's data, which the test checks.
ns.BOSS_ANY_ICON = "Interface\\Icons\\INV_Misc_Head_Dragon_01"
ns.RAIDS = {
    { key = "ONYXIA", bosses = { { 10184, "Onyxia", "fire", 8570, 2 } } },
    { key = "HYJAL", bosses = {
        { 249790, "Bandalar", "nature", 136071, 7 }, { 250076, "Ancient of Decay", nil, 137771, 4 }, { 250081, "Time-Lost Battalion", nil, 136165, 7 },
        { 257638, "Sylvestris Dusksong", nil, 140306, 7 }, { 250070, "Old Gloomlurker", nil, 140148, 4 }, { 250075, "Gharalis the Abyssal", nil, 138177, 6 },
        { 250077, "Kathris the Haunted", nil, 136184, 6 }, { 249787, "Anara Chillwind", nil, 136065, 7 }, { 253861, "Elder Minderel", nil, 138023, 7 },
        { 250074, "Tracker Stillwind", nil, 136167, 7 }, { 250082, "Council of Thorns", nil, 136168, 7 }, { 250078, "Nythus the Dreambound", nil, 137726, 2 },
        { 256409, "The Wild King", "nature", 139553, 7 } } },
    { key = "BARROW", bosses = {
        { 259867, "Chillhowl", nil, 141938, 1 }, { 259904, "Elder Tangleclaw", nil, 145087, 7 }, { 259902, "Khalith the Dreadspinner", nil, 144154, 1 },
        { 259866, "Well of Sorrow", nil, 144287, 4 }, { 259907, "Amethrax", nil, 144670, 5 },
        -- Umbrinoth, the hidden pit lord behind Sonya's door: fire (Infernal Slash, Rain of Chaos,
        -- Hellfire; Icy Veins and Wowhead's news advise fire protection). No source has his
        -- display id yet, so his row shows the plain boss icon.
        { 259913, "Umbrinoth", "fire", nil, 3 } } },
}
ns.SCHOOLS = { "fire", "frost", "nature", "shadow", "arcane", "holy" }

local function now() return GetTime and GetTime() or 0 end
ns.Now = now

---- Game wrappers ---------------------------------------------------------------------

-- How many uses of an item the character holds: an item with charges (a weapon oil) counts
-- by its charges, so three oils of five charges are 15. `plain` counts the items themselves.
local function itemCount(id, bank, plain)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and tonumber((f(id, bank and true or false, not plain))) or 0
end
-- The uses one new item gives: read from the items held, else a weapon oil has ns.OIL_CHARGES.
ns.OIL_CHARGES = 5
function ns.PerItem(id)
    local items = itemCount(id, true, true)
    if items > 0 then return math.max(1, math.ceil(itemCount(id, true) / items)) end
    local it = ns.Item and ns.Item(id)
    if it and it.slot == "weapon" and type(it.name) == "string" and it.name:find(" Oil$") then return ns.OIL_CHARGES end
    return 1
end
local function itemIcon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return f and f(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- The name of the buff an item gives (its use spell), kept once the client told it.
local spellOf = {}
local function itemSpell(id)
    if spellOf[id] then return spellOf[id] end
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local n = f and (f(id)) or nil
    if type(n) == "string" and n ~= "" then spellOf[id] = n end
    return spellOf[id]
end
local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function weaponSubclass(slot)
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if not id then return nil end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local _, _, _, _, _, class, sub = f(id)
    if class == 2 then return sub end
end
local function inInstance()
    if not IsInInstance then return nil end
    local inside, kind = IsInInstance()
    if inside and (kind == "party" or kind == "raid") then return kind end
end
ns.InInstance = inInstance
local function inPvp()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "pvp" or kind == "arena") or false
end
-- Seconds until an item can be used again and the cooldown's whole length; 0 when it is ready.
local function itemCooldown(id)
    local f = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if not f then return 0, 0 end
    local ok, start, dur = pcall(f, id)
    if not ok or type(start) ~= "number" or type(dur) ~= "number" or secret(start) or secret(dur) then return 0, 0 end
    if start <= 0 or dur <= 1.5 then return 0, 0 end
    local left = start + dur - (GetTime and GetTime() or 0)
    if left <= 0 then return 0, 0 end
    return left, dur
end
ns.ItemCooldown = itemCooldown
local function playerClass() return (select(2, UnitClass("player"))) end
local function playerLevel() return tonumber((UnitLevel("player"))) or 1 end
local combat = ns.Game.InCombat

function ns.Data()
    if not ns.data then ns.data = ns.DataLoad() end
    return ns.data
end
function ns.Item(id) return ns.Data().items[id] end
function ns.ItemName(id)
    local f = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    local n = f and (f(id))
    if type(n) == "string" and n ~= "" then return n end
    local it = ns.Item(id)
    return it and it.name or ("#" .. tostring(id))
end
ns.ItemIcon, ns.ItemCount, ns.ItemSpell = itemIcon, itemCount, itemSpell

---- What is read is kept until its event ----------------------------------------------------

ns.version = 0
local cache = {}
-- fn's answer, kept until one of its topics is dropped.
function ns.Cached(key, fn, ...)
    local c = cache[key]
    if c then return c.v, c.w end
    local v, w = fn()
    cache[key] = { v = v, w = w, topics = { ... } }
    return v, w
end
function ns.Invalidate(topic)
    ns.version = ns.version + 1
    for key, c in pairs(cache) do
        if not topic then cache[key] = nil
        else
            for _, t in ipairs(c.topics) do
                if t == topic then cache[key] = nil; break end
            end
        end
    end
end

---- Spec, context, boss ----------------------------------------------------------------------

-- Retail specialization id -> talent tab (the guardian druid is feral).
local SPEC_TAB = {
    [71] = 1, [72] = 2, [73] = 3, [65] = 1, [66] = 2, [70] = 3, [102] = 1, [103] = 2, [104] = 2,
    [105] = 3, [262] = 1, [263] = 2, [264] = 3, [256] = 1, [257] = 2, [258] = 3, [253] = 1, [254] = 2,
    [255] = 3, [259] = 1, [260] = 2, [261] = 3, [62] = 1, [63] = 2, [64] = 3, [265] = 1, [266] = 2, [267] = 3,
}
-- class + talent tab -> the retail specialization id (for the game's own name and picture).
local TAB_SPEC = {
    WARRIOR = { 71, 72, 73 }, PALADIN = { 65, 66, 70 }, DRUID = { 102, 103, 105 }, SHAMAN = { 262, 263, 264 },
    PRIEST = { 256, 257, 258 }, HUNTER = { 253, 254, 255 }, ROGUE = { 259, 260, 261 }, MAGE = { 62, 63, 64 },
    WARLOCK = { 265, 266, 267 },
}
local SPEC_ICON = {
    WARRIOR = { "Ability_Warrior_SavageBlow", "Ability_Warrior_InnerRage", "Ability_Warrior_DefensiveStance" },
    PALADIN = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" },
    DRUID = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" },
    SHAMAN = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" },
    PRIEST = { "Spell_Holy_WordFortitude", "Spell_Holy_GuardianSpirit", "Spell_Shadow_ShadowWordPain" },
    HUNTER = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" },
    ROGUE = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" },
    MAGE = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" },
    WARLOCK = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" },
}
ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
-- What a class is taken to hold when its kit is only looked at (the game's weapon subclasses).
local VIEW_HANDS = {
    WARRIOR = { 7, 7 }, PALADIN = { 5 }, HUNTER = { 1 }, ROGUE = { 7, 15 }, PRIEST = { 10 }, SHAMAN = { 4 },
    MAGE = { 10 }, WARLOCK = { 10 }, DRUID = { 10 },
}
ns.VIEW_LEVEL = 60
ns.VIEW_ENG = 0 -- a class only looked at is shown without Engineering

function ns.PlayerClass() return playerClass() end
function ns.ClassName(class)
    local t = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    local n = type(t) == "table" and t[class]
    if type(n) == "string" and n ~= "" then return n end
    return class:sub(1, 1) .. class:sub(2):lower()
end
function ns.ClassIcon(class)
    return "Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()
end

-- The specs of a class (the character's own when none is named).
function ns.Specs(class)
    return ns.Data().weights[class or playerClass() or ""] or {}
end
-- The talent tab the game says the character plays, else the one with the most points, else
-- the class's levelling one.
function ns.DetectSpec()
    local specs = ns.Specs()
    if GetSpecialization and GetSpecializationInfo then
        local ok, i = pcall(GetSpecialization)
        local id = ok and i and select(2, pcall(GetSpecializationInfo, i))
        if SPEC_TAB[id] then return SPEC_TAB[id] end
    end
    local tab, most = nil, 0
    if GetNumTalentTabs and GetTalentTabInfo then
        for i = 1, math.min(tonumber((GetNumTalentTabs())) or 0, 3) do
            local r = { pcall(GetTalentTabInfo, i) }
            if r[1] then
                local points = type(r[6]) == "number" and r[6] or (type(r[4]) == "number" and r[4]) or 0
                if points > most then tab, most = i, points end
            end
        end
    end
    if tab then return tab end
    for i, s in ipairs(specs) do if s.start then return i end end
    return 1
end
function ns.SpecIndex()
    local pick = ns.cdb and tonumber(ns.cdb.spec)
    if pick and ns.Specs()[pick] then return pick end
    return ns.Cached("spec", ns.DetectSpec, "spec")
end
function ns.Spec() return ns.Specs()[ns.SpecIndex()] end
-- The game's own name and picture of a specialization, when it tells them.
local function specInfo(class, i)
    local id = TAB_SPEC[class] and TAB_SPEC[class][i]
    local f = rawget(_G, "GetSpecializationInfoByID")
    if not (id and f) then return nil end
    local ok, _, name, _, icon = pcall(f, id)
    if not ok then return nil end
    return type(name) == "string" and name ~= "" and name or nil, icon
end
function ns.SpecName(i, class)
    local mine = not class or class == playerClass()
    if mine and GetTalentTabInfo then
        local r = { pcall(GetTalentTabInfo, i) }
        -- classic gives the name first, the retail engine an id first
        local n = r[1] and (type(r[2]) == "string" and r[2] or (type(r[3]) == "string" and r[3]))
        if n and n ~= "" then return n end
    end
    local n = specInfo(class or playerClass() or "", i)
    if n then return n end
    local s = ns.Specs(class)[i]
    return s and s.name or "?"
end
function ns.SpecIcon(i, class)
    class = class or playerClass() or ""
    -- the game's own picture of the specialization first
    local _, icon = specInfo(class, i)
    if icon and icon ~= 0 and icon ~= "" then return icon end
    local t = SPEC_ICON[class]
    return t and t[i] and ("Interface\\Icons\\" .. t[i]) or ns.ClassIcon(class)
end
function ns.SetSpec(i)
    ns.cdb.spec = i
    ns.view = nil
    ns.Invalidate()
    ns.Refresh()
end

-- Another class's kit is only looked at: { class, spec }, in memory. The satchel, the reminders
-- and the tooltips keep the character's own kit.
function ns.SetView(class, i)
    if not class or class == playerClass() then
        if i then ns.SetSpec(i) else ns.view = nil; ns.Invalidate(); ns.Refresh() end
        return
    end
    if not ns.Specs(class)[i] then return end
    ns.view = { class = class, spec = i }
    ns.Invalidate()
    ns.Refresh()
end
function ns.View() return ns.view end

-- raid | dungeon | farm | pvp: the player's pick, else where the character is.
function ns.Context()
    local c = ns.db and ns.db.context
    if c and c ~= "auto" then return c end
    local kind = inInstance()
    if kind == "raid" then return "raid" end
    if kind == "party" then return "dungeon" end
    if inPvp() then return "pvp" end
    if (IsInRaid and IsInRaid()) then return "raid" end
    return "farm"
end

-- A profile's own picks: { pins = { slot = item }, off = { slot = true } }, per character. The
-- save may be broken, so every part is made sure.
function ns.Profile(context)
    context = context or ns.Context()
    local cdb = ns.cdb
    if not cdb then return { pins = {} } end
    if type(cdb.profiles) ~= "table" then cdb.profiles = {} end
    local p = cdb.profiles[context]
    if type(p) ~= "table" then p = {}; cdb.profiles[context] = p end
    if type(p.pins) ~= "table" then p.pins = {} end
    -- a slot is never taken out of the kit any more (owner's word of 2026-12-17)
    p.off = nil
    return p
end
-- The player's own item in a slot of the profile shown (nil takes it away).
function ns.PinItem(slot, id)
    local p = ns.Profile()
    p.pins[slot] = tonumber(id) or nil
    ns.Invalidate("picks")
    ns.Refresh()
end
function ns.ProfileEdited(context)
    local p = ns.Profile(context)
    return next(p.pins) ~= nil
end
-- Back to the advice: returns what was there, for Undo (ns.RestoreProfile).
function ns.ResetProfile(context)
    local p = ns.Profile(context)
    local was = { pins = p.pins }
    p.pins = {}
    ns.Invalidate("picks")
    ns.Refresh()
    return was
end
function ns.RestoreProfile(context, was)
    if type(was) ~= "table" then return end
    local p = ns.Profile(context)
    p.pins = type(was.pins) == "table" and was.pins or {}
    ns.Invalidate("picks")
    ns.Refresh()
end

function ns.BossRow(npc)
    for _, raid in ipairs(ns.RAIDS) do
        for _, b in ipairs(raid.bosses) do
            if b[1] == npc then return b, raid end
        end
    end
end
-- The boss the kit is for: { npc, name, school } or nil (only in the raid context).
function ns.Boss()
    if ns.Context() ~= "raid" then return nil end
    local b = ns.cdb and ns.cdb.boss and ns.BossRow(ns.cdb.boss)
    return b or nil
end
function ns.SetBoss(npc)
    ns.cdb.boss = npc or nil
    ns.Invalidate()
    ns.Refresh()
end
-- A raid boss in the target becomes the kit's boss (its GUID's npc id; never a secret one).
function ns.TargetBoss()
    if not (UnitGUID and ns.cdb) then return end
    local guid = UnitGUID("target")
    if not guid or secret(guid) then return end
    local npc = tonumber((guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")))
    if npc and ns.BossRow(npc) and ns.cdb.boss ~= npc then
        ns.cdb.boss = npc
        ns.Invalidate("picks")
        ns.RefreshSoon()
    end
end

---- Scores and picks ----------------------------------------------------------------------------

-- What an item is worth for the weights: its stats times their weights. hand is "main" or "off"
-- for something that goes on a weapon.
function ns.Score(it, w, hand)
    local s = 0
    for stat, v in pairs(it.stats or {}) do
        local k = w[stat]
        if stat == "HEALTH" then k = (w.STAMINA or 0) / 10
        elseif stat == "MANA" then k = (w.INTELLECT or 0) / 15
        elseif stat == "HP5" then k = (w.STAMINA or 0) / 4
        -- the weights have no haste or expertise: an estimate from crit and hit
        elseif stat == "HASTE" then k = (w.CRIT or 0) * 0.7
        elseif stat == "EXPERTISE" then k = (w.HIT or 0) * 0.6
        elseif stat == "WEAPON_DAMAGE" then
            k = hand == "off" and (w.OFFHAND_DPS or 0) / 2 or ((w.MELEE_HIT or 0) + (w.MELEE_DPS or 0) / 2.6)
        end
        s = s + v * (k or 0)
    end
    if it.pct then s = s + 15 end
    return s
end

-- Items whose price is another item's: Witch Doctor Mau'ari in Everlook gives 3 Juju for 3 E'ko
-- (Winterfall E'ko -> Juju Power, Frostmaul E'ko -> Juju Might), so a Juju costs what its E'ko
-- does at the auction, or its own price when that is lower.
ns.PRICE_AS = { [12451] = 12431, [12460] = 12436 }
function ns.Price(id)
    local S = ns.Skin
    if not (S and S.AuctionPrice) then return nil end
    local p = tonumber((S.AuctionPrice(id)))
    p = p and p > 0 and p or nil
    -- an item a quest gives one for one for another item costs what that item does
    local from = ns.PRICE_AS[id]
    local q = from and tonumber((S.AuctionPrice(from)))
    if q and q > 0 and (not p or q < p) then return q end
    return p
end
-- What the auction asks for one, short (no copper from 1 gold on), or nil without a price.
function ns.PriceText(id)
    local p = id and ns.Price(id)
    return p and ns.Skin.MoneyText(p, true) or nil
end

-- Do two items clash (one buff wins)? The same group, or a stat both give. With elixirs the 2%
-- crit some of them add counts once but does not keep the elixir off (crit = true).
local function shares(a, b, crit)
    if a.group and a.group == b.group then return true end
    for stat in pairs(a.stats or {}) do
        if b.stats and b.stats[stat] and not (crit and stat == "CRIT") then return true end
    end
    return false
end
ns.Shares = shares

local function better(a, b)
    if math.abs(a.score - b.score) > 1e-6 then return a.score > b.score end
    if a.it.level ~= b.it.level then return a.it.level > b.it.level end
    return a.id < b.id
end

-- The candidates of a slot, best first: { id, it, score }.
local function candidates(slot, env)
    local out = {}
    local w, class, level = env.w, env.class, env.level
    local function add(id, it, score)
        -- a class list is "WARRIOR,DRUID"
        if (it.level or 0) <= level and (not it.class or (class and it.class:find(class, 1, true))) and score > 0 then
            out[#out + 1] = { id = id, it = it, score = score }
        end
    end
    local items = ns.Data().items
    local hand = ns.HAND_OF[slot]
    if slot == "boss" then
        local school = env.school
        for id, it in pairs(school and items or {}) do
            if it.kind == "protection" and (it.school == school or it.school == "all") then add(id, it, it.absorbs or 1) end
        end
    elseif slot == "prepot" then
        for id, it in pairs(items) do
            -- a potion against the boss's creature type lasts the whole pull and gives more
            if it.kind == "combat" or (it.kind == "slaying" and env.ctype and it.vs == env.ctype) then
                add(id, it, ns.Score(it, w))
            end
        end
    elseif slot == "health" then
        for id, it in pairs(items) do
            if it.kind == "restore" and it.restores and it.restores.health then add(id, it, it.restores.health) end
        end
    elseif slot == "rune" then
        -- the second cooldown: a rune for mana, tea for energy, a root for a warrior's health
        local want = (class == "ROGUE" or env.spec == "FERAL") and "energy" or (class == "WARRIOR" and "health") or "mana"
        for id, it in pairs(items) do
            local r = it.kind == "rune" and it.restores
            if r and r[want] then add(id, it, r[want]) end
        end
    elseif slot == "bomb" then
        -- explosives: for every role (one at a time, its own cooldown); an engineer's own ones
        -- only with the skill they ask for
        for id, it in pairs(items) do
            if it.kind == "bomb" and (not it.eng or (env.eng or 0) >= it.eng) then
                add(id, it, (it.damage or 1) + (it.eng and 1 or 0))
            end
        end
    elseif slot == "chili" then
        if env.melee then
            for id, it in pairs(items) do
                if it.slot == "chili" then add(id, it, 1) end
            end
        end
    elseif slot == "resource" then
        -- mana for who has it, rage for a warrior and a bear or cat; nothing for a rogue
        local rage = class == "WARRIOR" or env.spec == "FERAL"
        for id, it in pairs(items) do
            if rage then
                if it.kind == "rage" then add(id, it, 100 + (it.level or 0)) end
            elseif class ~= "ROGUE" and it.kind == "restore" and it.restores and it.restores.mana then
                add(id, it, it.restores.mana)
            end
        end
    elseif hand then
        -- an imbue (a class's own: poisons, a mage's scrolls) and an oil or stone go on one
        -- weapon together; oils only on the main hand, and a hunter's melee weapon takes a stone
        local sub = env[hand]
        local imbue = slot == "imbue" or slot == "imbue2"
        if sub and not env.noWeapon then
            for id, it in pairs(items) do
                if it.slot == "weapon" and (it.class ~= nil) == imbue
                    and (it.fits == "any" or (FITS[it.fits] and FITS[it.fits][sub]))
                    and not (it.oil and (hand == "off" or class == "HUNTER")) then
                    if it.own then
                        local want = hand == "main" and "Instant" or "Deadly"
                        add(id, it, 1000 + (it.level or 0) + (it.family == want and 100 or 0))
                    else
                        add(id, it, ns.Score(it, w, hand))
                    end
                end
            end
        end
    else
        local pool = POOL[slot]
        for id, it in pairs(items) do
            if pool[it.slot] and not (it.melee and env.spell) and not (it.slot == "firewater" and not env.melee) then
                local s = ns.Score({ stats = (ns.Counted(it)), pct = it.pct }, w)
                -- Hyjal's and Barrow Deeps' flasks give their second stat only there
                if it.zone and not env.zoneRaid then s = ns.Score({ stats = { STAMINA = (it.stats or {}).STAMINA } }, w) end
                if slot == "food" and env.context == "farm" and level < 60 and it.xp and s > 0 then s = s * 1.05 end
                add(id, it, s)
            end
        end
    end
    table.sort(out, better)
    return out
end

-- The character's Engineering skill (0 without it). A profession slot the character lacks is
-- nil in GetProfessions, so every slot is looked at.
ns.ENGINEERING = 202
local function readEngineering()
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for k = 1, select("#", GetProfessions()) do
            local i = slots[k]
            if i then
                local ok, _, _, rank, _, _, _, line = pcall(GetProfessionInfo, i)
                if ok and line == ns.ENGINEERING then return tonumber(rank) or 0 end
            end
        end
    end
    return 0
end
function ns.Engineering() return ns.Cached("eng", readEngineering, "skills") end

-- The raids where the zone flasks give their second stat (Forever's Hyjal and Barrow Deeps).
ns.ZONE_RAIDS = { HYJAL = true, BARROW = true }
-- Do they here: in the raid profile, for no boss picked or a boss of such a raid.
function ns.ZoneRaid(boss)
    if ns.Context() ~= "raid" then return false end
    if not boss then return true end
    local _, raid = ns.BossRow(boss[1])
    return raid and ns.ZONE_RAIDS[raid.key] or false
end

-- A spec's part in a group: heal, tank or dps.
local HEAL = { RESTORATION = true, HOLY = true, DISCIPLINE = true }
function ns.Role(spec)
    if HEAL[spec] then return "heal" end
    if spec == "PROTECTION" then return "tank" end
    return "dps"
end

-- What the picks are made for: weights, class, level, context, the hands, the boss's school.
function ns.Env()
    local spec = ns.Spec() or { w = {}, key = "?" }
    local class = playerClass()
    local boss = ns.Boss()
    local profile = ns.Profile()
    return {
        pins = profile.pins,
        w = spec.w, spec = spec.key, class = class, level = playerLevel(), context = ns.Context(),
        main = weaponSubclass(MAIN_HAND), off = weaponSubclass(OFF_HAND), school = boss and boss[3] or nil,
        ctype = boss and boss[5] or nil,
        role = ns.Role(spec.key), spell = spec.spell and true or false, eng = ns.Engineering(),
        zoneRaid = ns.ZoneRaid(boss), price = ns.Price,
        melee = ns.Melee(class, spec),
        -- a cat's weapon does not swing (a shaman's imbue is a spell, but an oil or stone still goes on)
        noWeapon = spec.key == "FERAL",
    }
end

-- Does the spec fight in melee? Hunters shoot, but a Survival hunter fights in melee (owner, 2026-12-20).
function ns.Melee(class, spec)
    if spec.spell then return false end
    return class ~= "HUNTER" or spec.key == "SURVIVAL"
end

-- Is the slot only a suggestion here (never counted as missing)?
-- Everything that stacks is asked for (owner's word of 2026-12-16); only farming goes light.
local EXTRA = { elixir2 = true, elixir3 = true, elixir4 = true, elixir5 = true, elixir6 = true, elixir7 = true, elixir8 = true, blasted = true, chili = true, drink = true, drink2 = true }
function ns.Optional(slot, context)
    if ns.FIGHT[slot] or slot == "camp" then return true end
    if slot == "flask" then return context ~= "raid" end
    if EXTRA[slot] then return context == "farm" end
    return false
end

-- The 2% crit some elixirs add counts once for the whole block (crit does not stack), so only
-- one elixir, the carrier, is worth its crit: the one no plain elixir matches (Sages: 25 Spirit
-- and crit against Greater Spirit's 18). Every other place then takes, among the elixirs that
-- give it the same, the one without a wasted crit or the cheaper one at the auction (Greater
-- Intellect for the Owl). Only equals are swapped, never a stronger elixir for a cheaper one,
-- and never the player's own pick. block: { e = the kit entry, pick, full, want } per place.
local EPS = 1e-6
local function settleElixirs(block, env)
    local price = type(env.price) == "function" and env.price or function() return nil end
    local function plain(it)
        local stats = ns.Counted(it)
        if not (stats and stats.CRIT) then return ns.Score({ stats = stats, pct = it.pct }, env.w) end
        local copy = {}
        for k, v in pairs(stats) do if k ~= "CRIT" then copy[k] = v end end
        return ns.Score({ stats = copy, pct = it.pct }, env.w)
    end
    local function hasCrit(c) return c.it.stats and c.it.stats.CRIT and true or false end
    local function fits(b, c)
        if b.want and b.pick.it.stats and b.pick.it.stats[b.want] and not (c.it.stats and c.it.stats[b.want]) then return false end
        for _, o in ipairs(block) do
            if o ~= b and shares(c.it, o.pick.it, true) then return false end
        end
        return true
    end
    -- the carrier: the player's own crit elixir, else the one that loses the most without it
    local carrier, most, premium
    for _, b in ipairs(block) do
        if hasCrit(b.pick) then
            if b.e.pinned then carrier = b; break end
            local alt
            for _, c in ipairs(b.full) do
                if not hasCrit(c) and fits(b, c) and (not alt or better(c, alt)) then alt = c end
            end
            local loss = alt and (plain(b.pick.it) - plain(alt.it)) or math.huge
            local pp, pa = price(b.pick.id), alt and price(alt.id)
            local extra = pp and pa and (pp - pa) or nil
            if not carrier or loss > most + EPS
                or (math.abs(loss - most) <= EPS and extra and premium and extra < premium) then
                carrier, most, premium = b, loss, extra
            end
        end
    end
    for _, b in ipairs(block) do
        if not b.e.pinned then
            local counts = carrier == nil or carrier == b
            -- scored afresh: a list of a later place already counts its crit as given
            local function eff(c) return counts and ns.Score({ stats = (ns.Counted(c.it)), pct = c.it.pct }, env.w) or plain(c.it) end
            local top, now = eff(b.pick), b.pick
            for _, c in ipairs(b.full) do
                if c.id ~= b.pick.id and math.abs(eff(c) - top) <= EPS and fits(b, c) then
                    local pc, pn = price(c.id), price(now.id)
                    local take
                    if pc and pn and pc ~= pn then take = pc < pn
                    else
                        -- no prices: the one without a wasted crit, then the lower, simpler elixir
                        local wc, wn = not counts and hasCrit(c), not counts and hasCrit(now)
                        if wc ~= wn then take = wn
                        else take = (c.it.level or 0) < (now.it.level or 0) end
                    end
                    if take then now = c end
                end
            end
            if now ~= b.pick then
                local e = b.e
                -- say why only when a crit elixir gave way to a plain one
                e.critOnce = hasCrit(b.pick) and not hasCrit(now) and carrier and carrier.pick.id or nil
                local list = { { id = now.id, it = now.it, score = top } }
                for _, c in ipairs(e.list) do if c.id ~= now.id then list[#list + 1] = c end end
                e.list, e.pick, e.best = list, now.id, now.id
                b.pick = now
            end
        end
    end
end

-- The second drink place. Raidfold's stack checker (Food and alcohol): one Stamina drink, Rumsey
-- Rum or Gordok Green Grog, and Kreeg's Stout Beatdown are apart buffs that stack with each other
-- and with food, while Rum beside Grog is only "likely" no stack, both being Stamina. Wowhead's
-- Forever guide allows one alcohol buff; the owner took Raidfold's reading (2026-12-20, #1326).
-- So the second place takes a drink that shares no stat with the first place's. A drink that
-- takes a stat away (Kreeg's: 5 Intellect) is never the second place by itself: it is in the kit
-- only as the first place, where it is the spec's strongest drink or the player's own pick.
local function secondDrinks(list, first)
    local out = {}
    for _, c in ipairs(first and list or {}) do
        local loses = false
        for _, v in pairs(c.it.stats or {}) do if v < 0 then loses = true; break end end
        if c.id ~= first.id and not loses and not shares(c.it, first.it) then out[#out + 1] = c end
    end
    return out
end

-- The kit: one entry per slot that has a candidate, { slot, pick, best, list, optional }.
-- pick is the item of the slot (the strongest, or the player's own), best the strongest. Plain
-- rules: env is given, so the tests run it without a game.
-- The player's own elixirs are placed first, so the other places keep clear of their stats: an
-- Agility and Intellect elixir takes the place of the one that gave only Intellect, and a pick
-- that frees a stat lets another elixir in (owner's request of 2026-12-17). An elixir place that
-- gives less than ns.PLACE_MIN of the strongest place is no place of the kit (extra = true:
-- it stacks, but gives the spec next to nothing, such as attack power to a priest), unless the
-- player picked it.
ns.PLACE_MIN = 0.05
function ns.Picks(env)
    local lists = {}
    for _, slot in ipairs(ns.SLOTS) do lists[slot] = candidates(slot, env) end
    local out, before, block = {}, {}, {}
    local firstDrink
    local elixirAt = {}
    for i, slot in ipairs(ns.ELIXIR_SLOTS) do elixirAt[slot] = i end
    local plan = ns.ElixirPlan(env.class, env.spec)
    local pins = type(env.pins) == "table" and env.pins or {}
    -- the player's own elixirs, the earlier place first when two of them clash
    local reserved, kept = {}, {}
    for _, slot in ipairs(ns.ELIXIR_SLOTS) do
        local pin = tonumber(pins[slot])
        for _, c in ipairs(pin and lists[slot] or {}) do
            if c.id == pin then
                local ok = true
                for _, k in ipairs(kept) do
                    if shares(c.it, k.it, true) then ok = false; break end
                end
                if ok then reserved[slot] = c; kept[#kept + 1] = c end
                break
            end
        end
    end
    local function clashesOthers(c, slot)
        for s, k in pairs(reserved) do
            if s ~= slot and k.id ~= c.id and shares(c.it, k.it, true) then return true end
            if s ~= slot and k.id == c.id then return true end
        end
        return false
    end
    for _, slot in ipairs(ns.SLOTS) do
        local list = lists[slot]
        local at = elixirAt[slot]
        if at and at > 1 then
            -- the plan's stat first, then the rest that clashes with nothing before
            local want, crit = plan and plan[at], false
            for _, b in ipairs(before) do if b.it.stats and b.it.stats.CRIT then crit = true end end
            local hit, rest = {}, {}
            for _, c in ipairs(list) do
                local ok = #before == at - 1 and not clashesOthers(c, slot)
                for _, b in ipairs(before) do
                    if shares(c.it, b.it, true) then ok = false; break end
                end
                if ok then
                    local score = c.score
                    if crit and c.it.stats and c.it.stats.CRIT then
                        local copy = {}
                        for k, v in pairs((ns.Counted(c.it))) do if k ~= "CRIT" then copy[k] = v end end
                        score = ns.Score({ stats = copy, pct = c.it.pct }, env.w)
                    end
                    local e = { id = c.id, it = c.it, score = score }
                    if want and c.it.stats and c.it.stats[want] then hit[#hit + 1] = e
                    elseif score > 0 then rest[#rest + 1] = e end
                end
            end
            table.sort(hit, better)
            table.sort(rest, better)
            for _, e in ipairs(rest) do hit[#hit + 1] = e end
            list = hit
        elseif at then
            -- the first place: the plan's stat first, never what another own pick holds
            local hit, rest = {}, {}
            for _, c in ipairs(list) do
                if not clashesOthers(c, slot) then
                    if plan and plan[1] and c.it.stats and c.it.stats[plan[1]] then hit[#hit + 1] = c else rest[#rest + 1] = c end
                end
            end
            for _, c in ipairs(rest) do hit[#hit + 1] = c end
            list = hit
        elseif slot == "drink2" then
            list = secondDrinks(list, firstDrink)
        end
        if at and reserved[slot] then
            -- the own pick stays in its place's list, whatever came before it
            local has = false
            for _, c in ipairs(list) do if c.id == reserved[slot].id then has = true; break end end
            if not has then table.insert(list, 1, reserved[slot]) end
        end
        if list[1] then
            local pick = list[1]
            -- the player's own item wins while the slot can still hold it
            local pin = tonumber(pins[slot])
            local pinned = false
            for _, c in ipairs(pin and list or {}) do
                if c.id == pin then pick, pinned = c, true; break end
            end
            if at then
                before[#before + 1] = pick
                block[#block + 1] = { pick = pick, full = lists[slot], want = plan and plan[at] }
            end
            if slot == "drink" then firstDrink = pick end
            out[#out + 1] = { slot = slot, pick = pick.id, best = list[1].id, list = list, pinned = pinned,
                              optional = ns.Optional(slot, env.context) }
            if at then block[#block].e = out[#out] end
        end
    end
    settleElixirs(block, env)
    for _, b in ipairs(block) do
        if b.e then b.e.aim = ns.Aim(ns.Item(b.e.pick), b.want, env.w, b.e.critOnce) end
    end
    -- what each place gives the spec (a second crit counts for nothing), against the strongest
    local top = 0
    for _, b in ipairs(block) do
        local e = b.e
        local v = 0
        for _, c in ipairs(e and e.list or {}) do
            if c.id == e.pick then v = c.score or 0; break end
        end
        b.value = v
        if v > top then top = v end
    end
    for _, b in ipairs(block) do
        if b.e and not b.e.pinned and top > 0 and b.value < top * ns.PLACE_MIN - 1e-9 then b.e.extra = true end
        if b.e then b.e.value = b.value end
    end
    return out
end

-- The stat an elixir place aims for: the plan's stat when the item gives it, else the stat of
-- the item that weighs most for the spec. The 2% crit counts only on the place that carries it.
function ns.Aim(it, want, w, critOnce)
    local stats = it and (ns.Counted(it))
    if type(stats) ~= "table" then return nil end
    if want and stats[want] then return want end
    local best, top = nil, 0
    for stat, v in pairs(stats) do
        if stat ~= "CRIT" or critOnce then
            local s = ns.Score({ stats = { [stat] = v } }, w or {})
            if s > top or (s == top and best and stat < best) then best, top = stat, s end
        end
    end
    if not best and stats.CRIT then best = "CRIT" end
    return best
end
-- What a slot is called: an elixir place by the stat it aims for, every other slot by its name.
-- A stat whose full name is long has a short one (AIM_<KEY>).
local AIM_SHORT = { MP5 = true, HP5 = true }
function ns.SlotLabel(r)
    local L = ns.L
    if r and r.aim then return L[(AIM_SHORT[r.aim] and "AIM_" or "STAT_") .. r.aim] end
    return L["SLOT_" .. (r and r.slot or "")] or ""
end

---- The player's buffs ---------------------------------------------------------------------------

-- name -> when it ends (false for one that does not run out), and whether the game hid some.
-- Each aura is read in its own pcall: in a fight a secret one raises an error.
local function readAuras()
    local have, hidden = {}, false
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return have, hidden end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if ok and not a then break end
        local n = ok and a.name
        if not ok or not n or secret(n) then
            hidden = true
        else
            local e = a.expirationTime
            local ends = false
            if e and not secret(e) and e > 0 then ends = e end
            local old = have[n]
            if old == nil or (old ~= false and (ends == false or ends > old)) then have[n] = ends end
        end
    end
    return have, hidden
end
-- Does the game hide auras now (a boss fight; every fight on a client that cannot tell)?
function ns.AurasHidden()
    local hiding = combat()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        -- an answer the game hides counts as hiding
        if ok and secret(v) then hiding = true
        elseif ok and v == true then hiding = true
        elseif ok and v == false then hiding = false end
    end
    return hiding
end
-- One buff by name: seconds left, false (does not run out), nil (not on) or "?" (cannot tell).
ns.UNSURE = "?"
local function look(name)
    if not name then return nil end
    local have, hidden = ns.Cached("auras", readAuras, "auras")
    local e = have[name]
    if e == false then return false end
    if e then return math.max(0, e - now()) end
    if hidden or ns.AurasHidden() then return ns.UNSURE end
    return nil
end
ns.Look = look

-- The weapon buffs: seconds left per hand, nil (none) or "?" (the game hides it).
local function weaponLeft(slot)
    if not GetWeaponEnchantInfo then return nil end
    local hasMain, mainLeft, _, _, hasOff, offLeft = GetWeaponEnchantInfo()
    local has, left = hasOff, offLeft
    if slot == "main" then has, left = hasMain, mainLeft end
    if secret(has) then return ns.UNSURE end
    if not has then return nil end
    if secret(left) then return ns.UNSURE end
    return (tonumber(left) or 0) / 1000
end

-- The temporary enchants a weapon's tooltip names ("Instant Poison VI (30 min)"): their names,
-- or nil when the game does not tell. A hand can hold an imbue and an oil or stone at once, and
-- GetWeaponEnchantInfo tells only one of them.
local TIME_LEFT = { "ITEM_ENCHANT_TIME_LEFT_HOURS", "ITEM_ENCHANT_TIME_LEFT_MIN", "ITEM_ENCHANT_TIME_LEFT_SEC",
                    "ITEM_ENCHANT_TIME_LEFT_DAYS" }
local function enchantNames(inv)
    local S = ns.Skin
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem and S and S.FormatMatch) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", inv)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local out = {}
    for _, line in ipairs(data.lines) do
        local t = type(line) == "table" and line.leftText
        if type(t) == "string" and not secret(t) then
            for _, key in ipairs(TIME_LEFT) do
                local fmt = rawget(_G, key)
                local name = type(fmt) == "string" and S.FormatMatch(fmt, t)
                if type(name) == "string" and name ~= "" then out[#out + 1] = name; break end
            end
        end
    end
    return out
end
ns.EnchantNames = enchantNames
-- Does an enchant line name an item of the list (its name in the client's language, else the
-- data's English one)?
local function names(list, line)
    local low = line:lower()
    for _, c in ipairs(list or {}) do
        for _, n in ipairs({ ns.ItemName(c.id), c.it and c.it.name }) do
            if type(n) == "string" and n ~= "" and low:find(n:lower(), 1, true) then return c.id end
        end
    end
end

---- The state of each slot -----------------------------------------------------------------------

-- What each slot uses from the bags. One unit serves one slot only: the picks that are in the
-- bags go first. A buff slot asks for its best item until the player picks another one (owner's
-- word of 2026-12-16: a Protection paladin's health place showed Winterfall Firewater from the
-- bags); only a fight slot whose items all do the same job (a healing or mana potion, a rune,
-- an explosive) takes the best one the bags still hold.
ns.STAND_IN = { health = true, resource = true, rune = true, bomb = true }
local function assignUse(kit)
    local held = {}
    for _, e in ipairs(kit) do e.use = nil end
    local function free(id) return id and itemCount(id) - (held[id] or 0) > 0 end
    local function take(e, id) e.use = id; held[id] = (held[id] or 0) + 1 end
    for _, e in ipairs(kit) do
        if free(e.pick) then take(e, e.pick) end
    end
    for _, e in ipairs(kit) do
        if not e.use and not e.pinned and ns.STAND_IN[e.slot] then
            for _, c in ipairs(e.list) do
                if c.id ~= e.pick and free(c.id) then take(e, c.id); break end
            end
        end
    end
end
ns.AssignUse = assignUse

-- Is the slot's buff on? left (seconds or false), the item whose buff it is; "?" when the game
-- hides it.
-- bySlot: the kit by slot, to see the other half of a hand.
local function weaponBuff(e, bySlot)
    local hand = ns.HAND_OF[e.slot]
    local left = weaponLeft(hand)
    if not left or left == ns.UNSURE then return left end
    local imbue = e.slot == "imbue" or e.slot == "imbue2"
    local partner = bySlot[imbue and hand or (hand == "main" and "imbue" or "imbue2")]
    -- one thing on the hand, or a shaman's spell beside the oil or stone: read the tooltip
    if not partner and not (not imbue and playerClass() == "SHAMAN") then return left end
    local lines = enchantNames(hand == "main" and MAIN_HAND or OFF_HAND)
    if not lines or #lines == 0 then return left end
    if #lines >= 2 then return left end
    if names(e.list, lines[1]) then return left end
    if partner and names(partner.list, lines[1]) then return nil end
    -- the one line names neither: the game cannot tell which of the two it is
    return ns.UNSURE
end

local function slotBuff(e, bySlot)
    local slot = e.slot
    if ns.HAND_OF[slot] then
        return weaponBuff(e, bySlot or {})
    elseif slot == "rune" or slot == "bomb" then
        return nil
    elseif slot == "food" then
        return look(spellName(ns.WELL_FED))
    elseif slot == "camp" then
        return look(spellName(ns.CAMP_SPELL))
    elseif slot == "health" or slot == "resource" then
        return nil
    elseif slot == "prepot" then
        -- a short buff: on only while the potion of the slot runs
        local left = look(itemSpell(e.use or e.pick))
        if left == ns.UNSURE then return nil end
        return left
    end
    local shown = ns.Item(e.pick)
    local unsure
    for _, c in ipairs(e.list) do
        -- any flask, any potion of the school; for an elixir or a drink only what would clash
        -- (the other drink place holds a drink of another stat)
        local same = slot == "flask" or slot == "boss" or slot == "blasted" or c.id == e.pick
            or shares(c.it, shown, true)
        if same then
            local left = look(itemSpell(c.id))
            if left == ns.UNSURE then unsure = true
            elseif left ~= nil then return left, c.id end
        end
    end
    if unsure then return ns.UNSURE end
    return nil
end

-- The kit with its states: each entry of ns.Picks plus state, left, use (the item a click
-- uses: the pick, else the best candidate in the bags), count (of use) and by.
--   on    the buff is on             soon  it ends within the player's minutes
--   bag   not on, use is in the bags none  not on and nothing in the bags
--   idle  an optional slot nobody carries anything for
--   unsure the game hides the player's buffs
function ns.Kit()
    return ns.Cached("kit", function()
        local env = ns.Env()
        local all = ns.Cached("picks", function() return ns.Picks(env) end, "picks", "spec")
        local soon = (tonumber(ns.db.soonMin) or 0) * 60
        local out = {}
        -- the elixirs under the threshold are no part of the kit: only shown on the Kit page
        local kit, extras = {}, {}
        for _, e in ipairs(all) do
            if e.extra then extras[#extras + 1] = e else kit[#kit + 1] = e end
        end
        assignUse(kit)
        local bySlot = {}
        for _, e in ipairs(kit) do bySlot[e.slot] = e end
        out.extra = {}
        for _, e in ipairs(extras) do
            local left = slotBuff(e, bySlot)
            local on = left ~= nil and left ~= ns.UNSURE
            out.extra[#out.extra + 1] = { slot = e.slot, pick = e.pick, best = e.best, list = e.list, aim = e.aim,
                critOnce = e.critOnce, extra = true, fight = false, count = itemCount(e.pick),
                state = on and "on" or "extra", left = on and left or nil, at = GetTime and GetTime() or 0 }
        end
        for _, e in ipairs(kit) do
            local r = { slot = e.slot, pick = e.pick, best = e.best, list = e.list, optional = e.optional, critOnce = e.critOnce,
                        aim = e.aim, pinned = e.pinned, fight = ns.FIGHT[e.slot] or false }
            r.use = e.use
            r.count = r.use and itemCount(r.use) or 0
            if r.fight and r.use then r.cd, r.cdDur = itemCooldown(r.use) end
            local left, by = slotBuff(e, bySlot)
            r.by = by
            r.at = GetTime and GetTime() or 0
            if left == ns.UNSURE then r.state = "unsure"
            elseif left ~= nil then
                r.left = left or nil
                r.state = (left and left < soon) and "soon" or "on"
            elseif r.use then r.state = "bag"
            elseif e.optional then r.state = "idle"
            else r.state = "none" end
            out[#out + 1] = r
        end
        -- what was on while the character lived, for the notice after a death
        if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
            local was = {}
            for _, r in ipairs(out) do
                if r.fight or r.slot == "camp" then -- nothing a death note names
                elseif r.state == "on" or r.state == "soon" then was[r.slot] = r.by or r.use or r.pick
                -- a boss fight hides the buffs: what was on before it still counts
                elseif r.state == "unsure" then was[r.slot] = ns.wasOn and ns.wasOn[r.slot] end
            end
            ns.wasOn = was
        end
        return out, env
    end, "picks", "prices", "spec", "auras", "bags", "cooldown")
end

-- What the Kit page shows: the character's kit, or the picks of the class that is looked at
-- (level 60, the weapons such a class holds; state "view", nothing to use).
function ns.ShownKit()
    local view = ns.view
    local spec = view and ns.Specs(view.class)[view.spec]
    if not spec then return ns.Kit() end
    return ns.Cached("viewKit", function()
        local own = ns.Env()
        local hands = VIEW_HANDS[view.class] or {}
        local env = {
            w = spec.w, spec = spec.key, class = view.class, level = ns.VIEW_LEVEL, context = own.context,
            main = hands[1], off = hands[2], school = own.school, ctype = own.ctype, pins = {},
            role = ns.Role(spec.key), spell = spec.spell and true or false, eng = ns.VIEW_ENG, zoneRaid = own.zoneRaid,
            melee = ns.Melee(view.class, spec),
            noWeapon = spec.key == "FERAL", view = true,
        }
        local out = { extra = {} }
        for _, e in ipairs(ns.Picks(env)) do
            local r = { slot = e.slot, pick = e.pick, best = e.best, list = e.list, optional = e.optional, critOnce = e.critOnce,
                        aim = e.aim, state = "view", count = 0, extra = e.extra }
            if e.extra then out.extra[#out.extra + 1] = r else out[#out + 1] = r end
        end
        return out, env
    end, "picks", "spec")
end

function ns.KitEntry(slot)
    for _, r in ipairs(ns.Kit()) do
        if r.slot == slot then return r end
    end
end

-- on/of over the slots that count, how many slots have nothing in the bags, and those items.
function ns.KitTotals()
    local on, of, missing, items = 0, 0, 0, {}
    for _, r in ipairs(ns.Kit()) do
        if not r.fight and (not r.optional or r.state == "on" or r.state == "soon") then
            of = of + 1
            if r.state == "on" or r.state == "soon" then on = on + 1 end
        end
        if r.state == "none" then
            missing = missing + 1
            items[#items + 1] = r.pick
        end
    end
    return on, of, missing, items
end

-- Slots a click never suggests by itself: a potion is for the fight and a camp is placed.
local NOT_NEXT = { boss = true, health = true, resource = true, prepot = true, camp = true, rune = true, bomb = true }
ns.NOT_NEXT = NOT_NEXT
-- The next thing to use: the first slot in order whose buff is off (or ends soon) with its
-- item in the bags. { slot, item }.
function ns.Next()
    for _, r in ipairs(ns.Kit()) do
        if not NOT_NEXT[r.slot] and r.use and (r.state == "bag" or r.state == "soon") then
            return r
        end
    end
end

-- The click that uses a slot's item: an item use, and for a weapon slot onto that hand.
function ns.UseAction(r)
    if not (r and r.use) then return nil end
    local hand = ns.HAND_OF[r.slot]
    if hand then
        return { type = "macro", macrotext = "/use item:" .. r.use .. "\n/use " .. (hand == "main" and MAIN_HAND or OFF_HAND) }
    end
    return { type = "item", item = "item:" .. r.use }
end

-- What an item gives, in words: "+25 Agility", "Absorbs 2600 fire", "Heals 1040".
function ns.Effect(it)
    local parts = {}
    local keys = {}
    for stat in pairs(it.stats or {}) do keys[#keys + 1] = stat end
    table.sort(keys)
    for _, stat in ipairs(keys) do
        local v = it.stats[stat]
        local name = L["STAT_" .. stat]
        if stat == "CRIT" or stat == "HIT" or stat == "HASTE" or stat == "EXPERTISE" then parts[#parts + 1] = "+" .. v .. "% " .. name
        else parts[#parts + 1] = "+" .. v .. " " .. name end
    end
    if it.pct then parts[#parts + 1] = L.FX_PCT end
    if it.vs and #parts > 0 then parts[#parts] = parts[#parts] .. " " .. (L["VS_" .. it.vs] or "") end
    if it.absorbs then parts[#parts + 1] = L.FX_ABSORB:format(it.absorbs, L["SCHOOL_" .. (it.school or "all")]) end
    if it.restores then
        if it.restores.health then parts[#parts + 1] = L.FX_HEALTH:format(it.restores.health) end
        if it.restores.mana then parts[#parts + 1] = L.FX_MANA:format(it.restores.mana) end
        if it.restores.energy then parts[#parts + 1] = L.FX_ENERGY:format(it.restores.energy) end
    end
    if it.damage then parts[#parts + 1] = L.FX_BOMB:format(it.damage) end
    if it.slot == "chili" then parts[#parts + 1] = L.FX_CHILI end
    if it.zone then parts[#parts + 1] = L.FX_ZONE end
    if it.heals then parts[#parts + 1] = L.FX_HEALTH:format(it.heals) end
    if it.family then parts[#parts + 1] = it.family end
    if #parts == 0 then return L["KIND_" .. (it.kind or it.slot)] or "" end
    return table.concat(parts, ", ")
end

-- Why the slot holds this item: one line for the "Why" card.
function ns.Why(r, env)
    local it = ns.Item(r.pick)
    local view = ns.View and ns.View()
    local spec = view and ns.SpecName(view.spec, view.class) or ns.SpecName(ns.SpecIndex())
    if r.slot == "boss" then
        local b = ns.Boss()
        return L.WHY_BOSS:format(b and b[2] or "?", L["SCHOOL_" .. (b and b[3] or "all")])
    end
    if ns.HAND_OF[r.slot] then
        if it.own then return L.WHY_POISON end
        return L.WHY_WEAPON:format(ns.Effect(it), spec)
    end
    if it.kind == "slaying" then
        local b = ns.Boss()
        return L.WHY_SLAYING:format(b and b[2] or "?", L["CTYPE_" .. it.vs] or "?", ns.Effect(it))
    end
    local line
    if r.critOnce then line = L.WHY_CRIT_ONCE:format(ns.Effect(it), ns.ItemName(r.critOnce))
    else line = L.WHY_STATS:format(ns.Effect(it), spec) end
    local _, lost = ns.Counted(it)
    for _, stat in ipairs(lost or {}) do
        line = line .. " " .. L.WHY_COVERED:format(L["STAT_" .. stat] or stat, ns.CoveredBy(stat))
    end
    return line
end

---- The library ------------------------------------------------------------------------------------

ns.TYPES = { "all", "elixir", "flask", "food", "weapon", "potion", "scroll", "camp" }
local TYPE_OF = { familiar = "scroll", misc = "elixir", firewater = "elixir", drink = "food", blasted = "elixir",
                  rune = "potion", chili = "food", bomb = "potion" }
local function fold(s)
    s = tostring(s or ""):lower()
    return s
end
-- The items of a type as rows under heads by effect: { head = text, n } then { id, it }.
-- opts: type, new (only what Forever added), find. Also the count per type before the type
-- filter and the total.
function ns.Library(opts)
    opts = opts or {}
    local find = opts.find and fold(opts.find) or ""
    local counts, groups, order, total = { all = 0 }, {}, {}, 0
    for id, it in pairs(ns.Data().items) do
        local t = TYPE_OF[it.slot] or it.slot
        local ok = (not opts.new or it.new)
        if ok and find ~= "" then
            ok = fold(ns.ItemName(id)):find(find, 1, true) or fold(it.name):find(find, 1, true)
                or fold(ns.Effect(it)):find(find, 1, true)
        end
        if ok then
            counts[t] = (counts[t] or 0) + 1
            counts.all = counts.all + 1
            if not opts.type or opts.type == "all" or opts.type == t then
                local key = it.group or (it.kind == "slaying" and "slaying") or nil
                if not key then
                    local first
                    for stat in pairs(it.stats or {}) do if not first or stat < first then first = stat end end
                    key = first or it.kind or it.slot
                end
                if not groups[key] then groups[key] = {}; order[#order + 1] = key end
                table.insert(groups[key], { id = id, it = it })
                total = total + 1
            end
        end
    end
    local function title(key)
        return rawget(ns.T.en, "STAT_" .. key) and L["STAT_" .. key] or L["KIND_" .. key] or key
    end
    table.sort(order, function(a, b) return title(a) < title(b) end)
    local rows = {}
    for _, key in ipairs(order) do
        local g = groups[key]
        table.sort(g, function(a, b)
            if a.it.level ~= b.it.level then return a.it.level > b.it.level end
            return a.id < b.id
        end)
        rows[#rows + 1] = { head = title(key), n = #g, key = key }
        for _, x in ipairs(g) do rows[#rows + 1] = x end
    end
    return rows, counts, total
end

---- The raid ---------------------------------------------------------------------------------------

-- The buff names the raid check looks for: flask, elixir (name -> the item that gives it), food
-- (one name) and prot[school] (name -> item). Names the client has not told yet are left out.
-- Of two items with one buff name the higher one stands for it.
function ns.AuraNames()
    return ns.Cached("names", function()
        local n = { flask = {}, elixir = {}, prot = {}, food = spellName(ns.WELL_FED), missing = 0, of = 0 }
        local ask = C_Item and C_Item.RequestLoadItemDataByID
        for id, it in pairs(ns.Data().items) do
            local wanted = it.slot == "flask" or it.slot == "elixir" or it.kind == "protection"
            local name = wanted and itemSpell(id)
            if wanted then n.of = n.of + 1 end
            if wanted and not name then
                -- not told yet: asked for, and the check runs again when it comes
                n.missing = n.missing + 1
                if ask then pcall(ask, id) end
            end
            if name then
                local t
                if it.slot == "flask" then t = n.flask
                elseif it.slot == "elixir" then t = n.elixir
                else
                    local s = it.school or "all"
                    n.prot[s] = n.prot[s] or {}
                    t = n.prot[s]
                end
                local was = t[name] and ns.Data().items[t[name]]
                local higher = not was or (it.level or 0) > (was.level or 0)
                    or ((it.level or 0) == (was.level or 0) and id < t[name])
                if higher then t[name] = id end
            end
        end
        ns.namesPending = n.missing > 0 and n.missing or nil
        return n
    end, "names")
end
-- The raid check again, now: the buff names read anew, then the group.
function ns.RaidCheck()
    ns.Invalidate("names")
    ns.raidStale = true
    ns.raidCheckedAt = now()
    ns.Refresh()
    -- the "checked" line goes back to the plain status after a moment
    if C_Timer then C_Timer.After(3.1, function() if ns.RaidShown and ns.RaidShown() then ns.Refresh() end end) end
end
-- Redraws the Raid page at most once a second while it shows (auras come in bursts).
function ns.RaidSoon()
    ns.raidStale = true
    if ns.raidWait or not (ns.RaidShown and ns.RaidShown()) then return end
    if not C_Timer then ns.Refresh(); return end
    ns.raidWait = true
    C_Timer.After(1, function()
        ns.raidWait = nil
        if ns.RaidShown and ns.RaidShown() then ns.Refresh() end
    end)
end

-- Can the client know this member's buffs? One who is offline or out of sight has an empty list,
-- which says nothing: false. nil: the game hides the answer, so only a list with buffs counts.
local function inSight(unit)
    local sure = true
    for _, ask in ipairs({ UnitIsConnected or false, UnitIsVisible or false }) do
        if ask then
            local ok, v = pcall(ask, unit)
            if not ok or secret(v) then sure = nil
            elseif not v then return false end
        end
    end
    return sure
end
local function isPlayer(unit)
    if unit == "player" then return true end
    if not UnitIsUnit then return false end
    local ok, same = pcall(UnitIsUnit, unit, "player")
    return ok and not secret(same) and same and true or false
end

-- One member's buffs: { flask, elixirs, food, prot, hidden, buffs }. buffs lists each one found:
-- { kind = food | flask | prot | elixir, id = the item that gives it (none for food), name,
-- icon, ends = when it runs out by the game's clock (nil: it does not, or the game hides it) }.
local function unitBuffs(unit, names, school)
    local r = { flask = false, elixirs = 0, food = false, prot = false, hidden = false, buffs = {} }
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then r.hidden = true; return r end
    local function add(kind, id, a, n)
        local icon, ends = a.icon, a.expirationTime
        if secret(icon) or (type(icon) ~= "string" and type(icon) ~= "number") then icon = nil end
        if secret(ends) or type(ends) ~= "number" or ends <= 0 then ends = nil end
        r.buffs[#r.buffs + 1] = { kind = kind, id = id, name = n, icon = icon, ends = ends }
    end
    local sight = isPlayer(unit) or inSight(unit)
    if sight == false then r.hidden = true; return r end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if ok and not a then
            if i == 1 and not sight then r.hidden = true end
            break
        end
        local n = ok and a.name
        if not ok or not n or secret(n) then r.hidden = true
        else
            if names.flask[n] then r.flask = true; add("flask", names.flask[n], a, n) end
            if names.elixir[n] then r.elixirs = r.elixirs + 1; add("elixir", names.elixir[n], a, n) end
            if n == names.food then r.food = true; add("food", nil, a, n) end
            local p = school and names.prot[school]
            local pid = (p and p[n]) or (names.prot.all and names.prot.all[n])
            if pid then r.prot = true; add("prot", pid, a, n) end
        end
    end
    return r
end

-- Is a member ready: food and an elixir or a flask (a flask only with the player's switch),
-- and the boss's protection when the kit's boss has a school.
function ns.MemberVerdict(r, school, needFlask)
    if r.hidden then return "hidden" end
    if not r.food then return "no" end
    if needFlask and not r.flask then return "no" end
    if not r.flask and r.elixirs == 0 then return "no" end
    if school and not r.prot then return "no" end
    return "ready"
end

-- Reads the group: { rows = { { name, class, group, me, flask, elixirs, food, prot, buffs, verdict } },
-- ready, total, noFood, noProt, hidden, school, at }. Never in a fight (the last reading stays,
-- and so does ns.raidStale: the page reads the group again once it can).
function ns.RaidScan()
    if combat() or ns.AurasHidden() then return ns.raid end
    local names = ns.AuraNames()
    local boss = ns.Boss()
    local school = boss and boss[3] or nil
    local out = { rows = {}, ready = 0, total = 0, noFood = 0, noProt = 0, hidden = 0, school = school, at = now() }
    local units = {}
    local n = GetNumGroupMembers and tonumber((GetNumGroupMembers())) or 0
    if IsInRaid and IsInRaid() then
        for i = 1, n do units[#units + 1] = { unit = "raid" .. i, index = i } end
    else
        units[1] = { unit = "player" }
        for i = 1, math.max(0, n - 1) do units[#units + 1] = { unit = "party" .. i } end
    end
    for _, u in ipairs(units) do
        local name, class, group = nil, nil, 1
        if u.index and GetRaidRosterInfo then
            local rn, _, sub, _, _, file = GetRaidRosterInfo(u.index)
            if rn and not secret(rn) then name, group, class = rn, tonumber(sub) or 1, file end
        else
            local un = UnitName(u.unit)
            if un and not secret(un) then name = un end
            class = select(2, UnitClass(u.unit))
        end
        if secret(group) then group = 1 end
        if name and (not UnitExists or UnitExists(u.unit)) then
            local r = unitBuffs(u.unit, names, school)
            r.name, r.class, r.group = name, (not secret(class)) and class or nil, group
            -- a whisper goes to the whole name (WoW Forever surnames, another realm)
            local nu = rawget(_G, "NameUtil")
            if not u.index and nu and nu.GetUnmodifiedUnitFullName then
                local ok, full = pcall(nu.GetUnmodifiedUnitFullName, u.unit)
                if ok and type(full) == "string" and not secret(full) and full ~= "" then r.whisper = full end
            end
            r.me = isPlayer(u.unit)
            r.verdict = ns.MemberVerdict(r, school, ns.db.needFlask)
            out.total = out.total + 1
            if r.verdict == "ready" then out.ready = out.ready + 1 end
            if r.verdict == "hidden" then out.hidden = out.hidden + 1
            else
                if not r.food then out.noFood = out.noFood + 1 end
                if school and not r.prot then out.noProt = out.noProt + 1 end
            end
            out.rows[#out.rows + 1] = r
        end
    end
    table.sort(out.rows, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return a.name < b.name
    end)
    ns.raid, ns.raidStale = out, nil
    return out
end

-- The rows of a filter: all | no (not ready) | mine (the player's group).
function ns.RaidRows(filter)
    local raid = ns.raid
    local out = {}
    if not raid then return out end
    local mine
    for _, r in ipairs(raid.rows) do if r.me then mine = r.group end end
    for _, r in ipairs(raid.rows) do
        if filter == "no" then
            if r.verdict == "no" then out[#out + 1] = r end
        elseif filter == "mine" then
            if r.group == mine then out[#out + 1] = r end
        else out[#out + 1] = r end
    end
    return out
end

-- Cuts "Head: a, b, c" into lines of at most max bytes, between names.
local function lines(head, list, max, out)
    if #list == 0 then return end
    local S = ns.Skin
    local line = head .. ": "
    local start = #line
    for _, name in ipairs(list) do
        name = S and S.Plain and S.Plain(name, 40) or name
        local add = (#line > start and ", " or "") .. name
        if #line + #add > max and #line > start then
            out[#out + 1] = line
            line = head .. ": " .. name
        else
            line = line .. add
        end
    end
    out[#out + 1] = line
end

-- What the raid lacks, as chat lines.
function ns.RaidLines(raid, needFlask)
    local out = {}
    if not raid then return out end
    local food, buff, flask, prot = {}, {}, {}, {}
    for _, r in ipairs(raid.rows) do
        if not r.hidden then
            if not r.food then food[#food + 1] = r.name end
            if needFlask and not r.flask then flask[#flask + 1] = r.name
            elseif not r.flask and r.elixirs == 0 then buff[#buff + 1] = r.name end
            if raid.school and not r.prot then prot[#prot + 1] = r.name end
        end
    end
    lines(L.POST_FOOD, food, ns.CHAT_MAX, out)
    lines(L.POST_FLASK, flask, ns.CHAT_MAX, out)
    lines(L.POST_ELIXIR, buff, ns.CHAT_MAX, out)
    if raid.school then lines(L.POST_PROT:format(L["SCHOOL_" .. raid.school]), prot, ns.CHAT_MAX, out) end
    return out
end

-- Says what the raid lacks: to the group (only from the player's click, out of a fight, in a
-- group, at most once in POST_GAP seconds) or only to the player. Returns the lines sent.
function ns.Post(toGroup)
    if ns.paused or combat() then return nil, "combat" end
    local list = ns.RaidLines(ns.RaidScan(), ns.db.needFlask)
    if #list == 0 then list = { L.POST_ALL_READY } end
    if not toGroup then
        for _, t in ipairs(list) do print("|cffffd100" .. L.TITLE .. "|r: " .. t) end
        return list
    end
    if not (IsInGroup and IsInGroup()) then return nil, "alone" end
    if ns.postAt and now() - ns.postAt < ns.POST_GAP then return nil, "wait" end
    ns.postAt = now()
    local channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    -- a group the game put together (a battleground, a queued dungeon) talks on its own channel
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then channel = "INSTANCE_CHAT" end
    for _, t in ipairs(list) do ns.Game.Chat(t, channel, nil, true) end
    return list
end

---- Auction shopping list --------------------------------------------------------------------------

local function auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end
function ns.CanList() local a = auctionator(); return a and a.CreateShoppingList and true or false end
-- An Auctionator shopping list of what the kit still lacks; the number of items, or nil.
function ns.ExportList()
    local api = auctionator()
    if not (api and api.CreateShoppingList) then return nil end
    local terms = {}
    for _, r in ipairs(ns.Kit()) do
        if r.state == "none" then
            local name = ns.ItemName(r.pick)
            local term = name
            if api.ConvertToSearchString then
                local ok, text = pcall(api.ConvertToSearchString, "Gulli-BuffAdvisor", { searchString = name, isExact = true })
                if ok and type(text) == "string" then term = text end
            end
            terms[#terms + 1] = term
        end
    end
    if #terms == 0 then return 0 end
    local ok = pcall(api.CreateShoppingList, "Gulli-BuffAdvisor", L.LIST_NAME, terms)
    return ok and #terms or nil
end

---- For other addons -------------------------------------------------------------------------------

-- Gulli Reminders reads what the kit wants used now; copies only. A new field is optional for
-- readers, a breaking change raises api.
GulliBuffAdvisor = {
    api = 1,
    -- { { slot, item, name, icon, count, left, optional, unsure } }: the slots whose buff is off
    -- (or ends soon) while their item is in the bags. Nothing while paused or before the login.
    Missing = function()
        local out = {}
        if ns.paused or not ns.db then return out end
        local ok, kit = pcall(ns.Kit)
        if not ok or type(kit) ~= "table" then return out end
        for _, r in ipairs(kit) do
            if r.use and (r.state == "bag" or r.state == "soon" or r.state == "unsure") then
                out[#out + 1] = { slot = r.slot, item = r.use, name = ns.ItemName(r.use), icon = itemIcon(r.use),
                                  count = r.count, left = r.left, optional = r.optional or NOT_NEXT[r.slot] or false,
                                  unsure = r.state == "unsure", aim = r.aim }
            end
        end
        return out
    end,
    Context = function() return ns.db and ns.Context() or nil end,
    Open = function() if not ns.paused and ns.Toggle and ns.Window and not ns.Window():IsShown() then ns.Toggle() end end,
}

---- Notices -------------------------------------------------------------------------------------------

-- A buff of the kit that ends soon while its item is in the bags: one notice per buff run, only
-- in a dungeon or raid and out of a fight.
function ns.CheckSoon()
    if ns.paused or not ns.db or not ns.db.notify or combat() or not inInstance() then return end
    ns.told = ns.told or {}
    for _, r in ipairs(ns.Kit()) do
        if r.state == "soon" and r.use and not NOT_NEXT[r.slot] then
            local ends = math.floor((now() + (r.left or 0)) / 30)
            if ns.told[r.slot] ~= ends and ns.told[r.slot] ~= ends - 1 and ns.told[r.slot] ~= ends + 1 then
                ns.told[r.slot] = ends
                local S = ns.Skin
                if S and S.Toast then
                    S.Toast({ key = "soon" .. r.slot, icon = itemIcon(r.use), title = ns.SlotLabel(r),
                              text = L.SOON_TEXT:format(ns.ItemName(r.use), math.max(1, math.ceil((r.left or 0) / 60))),
                              kind = "warn", seconds = 12 })
                end
            end
        end
    end
end

-- Looks again when the next buff of the kit enters its last minutes.
function ns.PlanCheck()
    if ns.paused or not ns.db or not ns.db.notify or not inInstance() or not C_Timer then return end
    local soon = (tonumber(ns.db.soonMin) or 0) * 60
    local wait
    for _, r in ipairs(ns.Kit()) do
        if r.state == "on" and r.left and r.use then
            local w = r.left - soon + 1
            if w > 0 and (not wait or w < wait) then wait = w end
        end
    end
    ns.planned = (ns.planned or 0) + 1
    local mine = ns.planned
    if wait then
        C_Timer.After(wait, function()
            if mine ~= ns.planned then return end
            -- in a fight nothing is told: the end of the fight looks again (ns.WatchSoon)
            if combat() then return end
            ns.Invalidate("auras")
            ns.CheckSoon()
            ns.PlanCheck()
            ns.RefreshSoon()
        end)
    end
end
-- Looks at the buffs that end soon once, a moment after a burst of aura events; in a fight not at
-- all (the end of the fight looks).
function ns.WatchSoon()
    if ns.watchWait or ns.paused or not ns.db or not ns.db.notify or combat() or not inInstance() then return end
    if not C_Timer then ns.CheckSoon(); return end
    ns.watchWait = true
    C_Timer.After(0.5, function()
        ns.watchWait = nil
        if combat() then return end
        ns.CheckSoon()
        ns.PlanCheck()
    end)
end

---- Tooltip -------------------------------------------------------------------------------------------

-- Lines of the Gulli block for a consumable of the data: its place in the kit and what it gives.
function ns.TipLines(id)
    if ns.paused or not ns.db or not ns.db.tooltip then return nil end
    local it = ns.Data().items[id]
    if not it then return nil end
    local out = {}
    for _, r in ipairs(ns.Kit()) do
        if r.pick == id or r.use == id then
            out[#out + 1] = { group = "note", left = L.TIP_KIT:format(ns.SlotLabel(r)), color = "GOLD",
                              icon = "Interface\\AddOns\\Gulli-BuffAdvisor\\icon" }
            break
        end
    end
    if #out == 0 then
        out[#out + 1] = { group = "note", left = L.TITLE, right = ns.Effect(it), color = "MUTED",
                          icon = "Interface\\AddOns\\Gulli-BuffAdvisor\\icon" }
    end
    return out
end

---- Settings, events, the hub -----------------------------------------------------------------------

-- What a broken save may hold where the code reads something else: a setting of another kind is
-- its default again, a place nothing can stand at goes.
local ANCHOR = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
                 BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local function number(v) return type(v) == "number" and v == v and v < math.huge and v > -math.huge end
function ns.Mend(db)
    for k, v in pairs(ns.DEFAULTS) do
        if type(db[k]) ~= type(v) then db[k] = v end
    end
    local known = false
    for _, c in ipairs(ns.CONTEXTS) do if db.context == c then known = true end end
    if not known then db.context = ns.DEFAULTS.context end
    if not number(db.soonMin) or db.soonMin < 0 or db.soonMin > ns.SOON_MAX then db.soonMin = ns.DEFAULTS.soonMin end
    local p = db.hudPoint
    if not (type(p) == "table" and ANCHOR[p[1]] and ANCHOR[p[2]] and number(p[3]) and number(p[4])) then
        db.hudPoint = nil
    end
end

function ns.SetPref(key, value)
    ns.db[key] = value
    ns.Invalidate()
    if (key == "hud" or key == "hudDir" or key == "hudLayout") and ns.ShowHud then ns.ShowHud() end
    ns.Refresh()
end

function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.Invalidate()
    if ns.ShowHud then ns.ShowHud() end
    ns.Refresh()
end

function ns.Pause(on)
    ns.paused = on and true or false
    ns.Invalidate()
    if ns.ShowHud then ns.ShowHud() end
end

-- Draws once, a moment after the last change, and only what shows.
function ns.RefreshSoon()
    if ns.refreshWait then return end
    local shown = (ns.Shown and ns.Shown()) or (ns.HudShown and ns.HudShown())
    if not shown then return end
    if not C_Timer then ns.Refresh(); return end
    ns.refreshWait = true
    C_Timer.After(0.3, function()
        ns.refreshWait = nil
        ns.Refresh()
    end)
end
function ns.Refresh()
    if ns.RefreshWindow and ns.Shown and ns.Shown() then ns.RefreshWindow() end
    if ns.RefreshHud and ns.HudShown and ns.HudShown() then ns.RefreshHud() end
end

function ns.HubSummary()
    if not ns.db or ns.paused then return nil end
    local on, of, missing = ns.KitTotals()
    if of == 0 then return nil end
    local nxt = ns.Next()
    local tone = nxt and "warn" or (on >= of and "good" or nil)
    return L.SUM:format(on, of), ns.SLOT_ICON.flask,
        { tone = tone, value = on .. "/" .. of, label = L.SUM_LABEL, pips = { on, of }, quiet = not nxt and missing == 0 }
end

local EVENTS = {
    "PLAYER_ENTERING_WORLD", "UNIT_AURA", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "GROUP_ROSTER_UPDATE",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_TARGET_CHANGED", "UNIT_INVENTORY_CHANGED", "PLAYER_LEVEL_UP",
    "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_COOLDOWN", "READY_CHECK", "ENCOUNTER_START", "ENCOUNTER_END",
    "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "SKILL_LINES_CHANGED",
}
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f
local function listen(event)
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then return end
    pcall(f.RegisterEvent, f, event)
end
f:SetScript("OnEvent", function(_, event, a, ...)
    if event == "ADDON_LOADED" then
        if a ~= addon then return end
        if type(GulliBuffAdvisorDB) ~= "table" then GulliBuffAdvisorDB = {} end
        if type(GulliBuffAdvisorCharDB) ~= "table" then GulliBuffAdvisorCharDB = {} end
        ns.db, ns.cdb = GulliBuffAdvisorDB, GulliBuffAdvisorCharDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        if ns.db.context == "level" then ns.db.context = "farm" end -- the Levelling kit of 0.3
        for _, k in ipairs(ns.GONE) do ns.db[k] = nil end
        if type(ns.cdb.profiles) ~= "table" then ns.cdb.profiles = {} end
        ns.Mend(ns.db)
        for _, e in ipairs(EVENTS) do listen(e) end
        local S = ns.Skin
        if S.OnBags then
            S.OnBags("BuffAdvisor", function()
                if ns.paused then return end
                ns.Invalidate("bags")
                ns.RefreshSoon()
            end)
        end
        if S.TipProvider then S.TipProvider("item", "BuffAdvisor", function(id) return ns.TipLines(id) end) end
        return
    end
    if ns.paused or not ns.db then return end
    if event == "UNIT_AURA" then
        if a ~= "player" then
            if ns.raid and not combat() then ns.RaidSoon() end
            return
        end
        ns.Invalidate("auras")
        ns.WatchSoon()
        ns.RefreshSoon()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if a ~= "player" then return end
        ns.Invalidate("picks")
        ns.RefreshSoon()
    elseif event == "PLAYER_TARGET_CHANGED" then
        if inInstance() == "raid" and ns.db.autoBoss then ns.TargetBoss() end
    elseif event == "SKILL_LINES_CHANGED" then
        -- an Engineering rank opens an engineer's explosives
        local before = ns.Engineering()
        ns.Invalidate("skills")
        if ns.Engineering() ~= before then ns.Invalidate("picks"); ns.RefreshSoon() end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        ns.Invalidate("cooldown")
        ns.RefreshSoon()
    elseif event == "READY_CHECK" then
        ns.OnReadyCheck(a)
    elseif event == "ENCOUNTER_START" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        ns.EngagedBoss()
    elseif event == "ENCOUNTER_END" then
        ns.OnEncounterEnd((select(4, ...)))
    elseif event == "PLAYER_DEAD" then
        ns.OnDeath()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        ns.Invalidate("auras")
        ns.OnAlive()
        ns.RefreshSoon()
    elseif event == "GROUP_ROSTER_UPDATE" then
        ns.raidStale = true
        ns.Invalidate("picks")
        ns.RefreshSoon()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if ns.namesPending then
            -- a buff name came in: the raid check reads the group again
            ns.Invalidate("names")
            ns.RaidSoon()
        end
        if ns.Shown and ns.Shown() then ns.Invalidate("names"); ns.RefreshSoon() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.HudCombat then ns.HudCombat(true) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.Invalidate("auras")
        if ns.HudCombat then ns.HudCombat(false) end
        ns.raidStale = true
        ns.WatchSoon()
        ns.OnAlive()
        ns.RefreshSoon()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.Invalidate()
        if ns.ShowHud then ns.ShowHud() end
        ns.WatchSoon()
        ns.RefreshSoon()
    else
        ns.Invalidate()
        ns.RefreshSoon()
    end
end)

SLASH_GULLIBUFFADVISOR1 = "/gba"
SlashCmdList.GULLIBUFFADVISOR = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "hud" then
        ns.SetPref("hud", not ns.db.hud)
        print("|cffffd100" .. L.TITLE .. "|r: " .. (ns.db.hud and L.HUD_ON or L.HUD_OFF))
        return
    end
    if msg == "raid" then
        if ns.Toggle and not (ns.Shown and ns.Shown()) then ns.Toggle() end
        if ns.ShowPage then ns.ShowPage(2) end
        return
    end
    if ns.Toggle then ns.Toggle() end
end
function GulliBuffAdvisor_Toggle() if ns.Toggle then ns.Toggle() end end

do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    local function opt(key)
        return { label = L["OPT_" .. key:upper()], tip = L["TIP_" .. key:upper()], icon = ns.OPT_ICON[key],
                 get = function() return ns.db and ns.db[key] end, set = function(v) ns.SetPref(key, v and true or false) end }
    end
    register({
        export = function() return { { db = "GulliBuffAdvisorDB", keys = ns.DEFAULTS } } end,
        key = "BuffAdvisor", icon = "Interface\\AddOns\\Gulli-BuffAdvisor\\icon", slash = "/gba",
        category = "Group",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.HubSummary() end,
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.Reset() end,
        move = function(on) if ns.MoveHud then ns.MoveHud(on) end end,
        frames = { { key = "hud", icon = ns.OPT_ICON.hud,
                     get = function() return ns.db and ns.db.hud end,
                     set = function(v) ns.SetPref("hud", v and true or false) end,
                     frame = function() return ns.HudFrame and ns.HudFrame() end } },
        options = { opt("notify"), opt("tooltip") },
    })
end
