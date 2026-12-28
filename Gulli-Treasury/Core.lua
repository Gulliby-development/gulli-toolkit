-- Treasury: a catalog of what the game gives outside the dungeons. Every profession recipe with
-- the slot of what it makes and where it comes from, what each reputation gives at each
-- standing, what is sold for Reals, the rare and epic gear that drops anywhere in the world, and
-- a wish list of them all. It reads the game and sets map pins; it buys only what the player
-- presses Buy for at an open vendor, and never learns or crafts anything.

local ADDON, ns = ...
local L = ns.L

ns.DEFAULTS = { filter = "all", showGone = false, vendorRecipes = true, wishOpen = true }
ns.FILTERS = { "all", "miss", "can" }
ns.ICON = "Interface\\AddOns\\Gulli-Treasury\\icon"
local TI = "Interface\\Icons\\"
ns.LINE_ICON = {
    [171] = TI .. "Trade_Alchemy", [164] = TI .. "Trade_BlackSmithing", [333] = TI .. "Trade_Engraving",
    [202] = TI .. "Trade_Engineering", [165] = TI .. "Trade_LeatherWorking", [197] = TI .. "Trade_Tailoring",
    [185] = TI .. "INV_Misc_Food_15", [129] = TI .. "Spell_Holy_SealOfSacrifice", [186] = TI .. "Trade_Mining",
}
-- The kinds of a recipe's source, as Data.lua numbers them.
ns.KINDS = { "starter", "trainer", "vendor", "rep", "quest", "drop", "other" }
ns.KIND_ICON = {
    starter = TI .. "INV_Misc_Book_09", trainer = TI .. "INV_Misc_Book_11", vendor = TI .. "INV_Misc_Coin_02",
    rep = TI .. "INV_BannerPVP_02", quest = "Interface\\GossipFrame\\AvailableQuestIcon",
    drop = TI .. "INV_Misc_Bag_10", other = TI .. "INV_Misc_QuestionMark",
}
ns.SLOT_ICON = {
    head = TI .. "INV_Helmet_03", neck = TI .. "INV_Jewelry_Necklace_07", shoulder = TI .. "INV_Shoulder_09",
    back = TI .. "INV_Misc_Cape_02", chest = TI .. "INV_Chest_Chain_05", wrist = TI .. "INV_Bracer_07",
    hands = TI .. "INV_Gauntlets_05", waist = TI .. "INV_Belt_03", legs = TI .. "INV_Pants_06",
    feet = TI .. "INV_Boots_05", finger = TI .. "INV_Jewelry_Ring_03", trinket = TI .. "INV_Jewelry_Talisman_07",
    weapon = TI .. "INV_Sword_04", twohand = TI .. "INV_Axe_09", offhand = TI .. "INV_Shield_06",
    ranged = TI .. "INV_Weapon_Bow_07", ammo = TI .. "INV_Ammo_Arrow_02", bag = TI .. "INV_Misc_Bag_08",
    shirt = TI .. "INV_Shirt_White_01", use = TI .. "INV_Potion_54", mat = TI .. "INV_Fabric_Linen_01",
    misc = TI .. "INV_Misc_Gear_01",
}
-- What an enchant gives (Data.fx, written by the generator from its English name): the game
-- shows every enchant with the same picture, so each effect has one here.
ns.ENCHANTING = 333
ns.FX_ICON = {
    agility = TI .. "Spell_Holy_BlessingOfAgility", stamina = TI .. "Spell_Holy_WordFortitude",
    strength = TI .. "Spell_Holy_BlessingOfStrength", intellect = TI .. "Spell_Holy_MagicalSentry",
    spirit = TI .. "Spell_Holy_DivineSpirit", stats = TI .. "Spell_Nature_Regeneration",
    mana = TI .. "Spell_Frost_ManaRecharge", fire_res = TI .. "Spell_Fire_FireArmor",
    frost_res = TI .. "Spell_Frost_FrostWard", nature_res = TI .. "Spell_Nature_ResistNature",
    shadow_res = TI .. "Spell_Shadow_AntiShadow", resist = TI .. "Spell_Frost_WizardMark",
    fire = TI .. "Spell_Fire_FlameBolt", frost = TI .. "Spell_Frost_FrostBolt02",
    shadow = TI .. "Spell_Shadow_ShadowBolt", holy = TI .. "Spell_Holy_HolyBolt",
    arcane = TI .. "Spell_Nature_WispSplode", nature = TI .. "Spell_Nature_Lightning",
    healing = TI .. "Spell_Holy_FlashHeal", spell = TI .. "Spell_Holy_MindVision",
    crusader = TI .. "Spell_Holy_HolySmite", fiery = TI .. "Spell_Fire_Immolation",
    icy = TI .. "Spell_Frost_FrostShock", lifesteal = TI .. "Spell_Shadow_LifeDrain",
    unholy = TI .. "Spell_Shadow_CurseOfMannoroth", slay = TI .. "Ability_Hunter_BeastSoothe",
    crit = TI .. "Ability_CriticalStrike", speed = TI .. "Ability_Rogue_Sprint",
    haste = TI .. "Spell_Nature_BloodLust", skinning = TI .. "INV_Misc_Pelt_Wolf_01",
    mining = TI .. "Trade_Mining", herbalism = TI .. "Trade_Herbalism", fishing = TI .. "Trade_Fishing",
    riding = TI .. "Spell_Nature_Swiftness", threat = TI .. "Spell_Nature_Reincarnation",
    stealth = TI .. "Ability_Stealth", subtlety = TI .. "Ability_Rogue_Feint",
    dodge = TI .. "Spell_Nature_Invisibilty", absorb = TI .. "Spell_Shadow_AntiMagicShell",
    deflect = TI .. "Ability_Parry", block = TI .. "Ability_Defend", armor = TI .. "Ability_Warrior_DefensiveStance",
    strike = TI .. "Ability_Warrior_SavageBlow",
}
-- The skill tiers a slot's recipes are shown in, highest first: { key, the first skill of it }.
ns.TIERS = { { key = "master", from = 301 }, { key = "artisan", from = 226 }, { key = "expert", from = 151 },
             { key = "journeyman", from = 76 }, { key = "apprentice", from = 1 } }
-- The "Artisan and up" filter of the Professions page starts at the Artisan tier.
ns.HIGH_SKILL = 226
-- What a reputation item is (Data.lua's letters).
ns.ITEM_KIND = { r = "recipe", m = "mount", p = "pet", t = "toy", g = "gear", b = "bag", o = "other" }
-- Reputation earned at the start of each standing, counted from Neutral.
ns.REP_AT = { [4] = 0, [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
-- States that mean the character has it already.
ns.GOT = { known = true, have = true }
-- The classes of the game by id (an item's class mask has bit id - 1), with their tokens.
ns.CLASS_TOKEN = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", nil, "SHAMAN", "MAGE", "WARLOCK", nil, "DRUID" }
ns.CLASS_IDS = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }
-- The Tarnished Undermine Real's own picture, until the game gives the currency's.
ns.REAL_ICON = "Interface\\Icons\\INV_Misc_Coin_19"
-- World drops: the item types (item class * 100 + subclass) in window order, armour first, each
-- with a game icon; the level bands a slot's list is cut into, highest first.
ns.TYPE_ORDER = { 401, 402, 403, 404, 406, 400, 407, 408, 409,
                  207, 208, 200, 201, 204, 205, 215, 213, 206, 210, 202, 203, 218, 219, 216 }
ns.TYPE_ICON = {
    [401] = TI .. "INV_Chest_Cloth_17", [402] = TI .. "INV_Chest_Leather_09", [403] = TI .. "INV_Chest_Chain_05",
    [404] = TI .. "INV_Chest_Plate01", [406] = TI .. "INV_Shield_06", [400] = TI .. "INV_Jewelry_Ring_03",
    [407] = TI .. "INV_Relics_LibramofHope", [408] = TI .. "INV_Relics_IdolofFerocity",
    [409] = TI .. "INV_Relics_TotemofRage", [200] = TI .. "INV_Axe_04", [201] = TI .. "INV_Axe_09",
    [202] = TI .. "INV_Weapon_Bow_07", [203] = TI .. "INV_Weapon_Rifle_01", [204] = TI .. "INV_Mace_01",
    [205] = TI .. "INV_Hammer_09", [206] = TI .. "INV_Spear_06", [207] = TI .. "INV_Sword_04",
    [208] = TI .. "INV_Sword_22", [210] = TI .. "INV_Staff_08", [213] = TI .. "INV_Gauntlets_04",
    [215] = TI .. "INV_Weapon_ShortBlade_05", [216] = TI .. "INV_ThrowingKnife_02",
    [218] = TI .. "INV_Weapon_Crossbow_02", [219] = TI .. "INV_Wand_07",
}
ns.LEVEL_BANDS = { 51, 41, 31, 21, 1 }
ns.MAX_LEVEL = 60
ns.QUALITY_ICON = { [3] = TI .. "INV_Misc_Gem_Sapphire_02", [4] = TI .. "INV_Misc_Gem_Amethyst_02" }

-- Game API wrappers -----------------------------------------------------------------------------

local CI = C_Item or {}
local MAP = C_Map or {}

local function readable(v) return not ns.Game.Secret(v) end

local function spellName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then name = GetSpellInfo(id) end
    return (type(name) == "string" and name ~= "") and name or nil
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellTexture then return GetSpellTexture(id) end
end
local function itemCount(id)
    return (CI.GetItemCount and CI.GetItemCount(id, true)) or 0
end
-- skill line -> { rank, cap, name, icon } for the professions the character has.
local function professions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local list = { GetProfessions() } -- may hold gaps
        for i = 1, 6 do
            local p = list[i]
            if p then
                local name, icon, rank, cap, _, _, line = GetProfessionInfo(p)
                if line and (rank or 0) > 0 then out[line] = { rank, cap or rank, name, icon } end
            end
        end
    end
    local T = C_TradeSkillUI
    if T and T.GetProfessionInfoBySkillLineID then
        for _, line in ipairs(ns.Data.lines) do
            if not out[line] then
                local ok, i = pcall(T.GetProfessionInfoBySkillLineID, line)
                if ok and type(i) == "table" and (i.skillLevel or 0) > 0 then
                    out[line] = { i.skillLevel, i.maxSkillLevel or i.skillLevel, i.professionName }
                end
            end
        end
    end
    return out
end
local function lineName(line)
    local T = C_TradeSkillUI
    if T and T.GetTradeSkillDisplayName then
        local ok, name = pcall(T.GetTradeSkillDisplayName, line)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return L["PROF_" .. line]
end
-- Does the game say the character knows this recipe (only asked for a profession it has). The
-- profession list knows a recipe learned since only once its window was open, so a "no" there
-- still asks the spellbook: a recipe learned from a pattern is a spell the character knows.
local function recipeLearned(spell)
    local T = C_TradeSkillUI
    if T and T.GetRecipeInfo then
        local ok, info = pcall(T.GetRecipeInfo, spell)
        if ok and type(info) == "table" and info.learned == true then return true end
    end
    return ns.Game.KnowsSpell(spell) == true
end
-- reaction (1..8), reputation earned, name; nil for a faction the character never met.
local function faction(id)
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, d = pcall(R.GetFactionDataByID, id)
        if ok and type(d) == "table" and type(d.reaction) == "number" and d.reaction > 0 then
            return d.reaction, d.currentStanding or 0, d.name
        end
        return nil
    end
    if GetFactionInfoByID then
        local name, _, standing, _, _, value = GetFactionInfoByID(id)
        if name and standing then return standing, value or 0, name end
    end
end
-- quantity, name, icon, the most a character can hold (nil when the game names no cap)
local function currency(id)
    local C = C_CurrencyInfo
    if C and C.GetCurrencyInfo then
        local ok, i = pcall(C.GetCurrencyInfo, id)
        if ok and type(i) == "table" then
            local have, cap = i.quantity, i.maxQuantity
            if not (type(have) == "number" and readable(have)) then have = 0 end
            if not (type(cap) == "number" and readable(cap) and cap > 0) then cap = nil end
            return have, i.name, i.iconFileID, cap
        end
    end
    return 0
end
local function itemLink(id)
    local _, link
    if CI.GetItemInfo then _, link = CI.GetItemInfo(id)
    elseif GetItemInfo then _, link = GetItemInfo(id) end
    return type(link) == "string" and link or nil
end
local function spellLink(id)
    local link
    if C_Spell and C_Spell.GetSpellLink then link = C_Spell.GetSpellLink(id)
    elseif GetSpellLink then link = GetSpellLink(id) end
    return type(link) == "string" and link or nil
end
local function side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Horde" and "H") or (f == "Alliance" and "A") or ""
end
local function now() return GetTime and GetTime() or 0 end

-- Characters ------------------------------------------------------------------------------------

-- This character (the skin's S.Char): kept by its GUID, since two characters may share a first
-- name; the realm the game gives, else the last one seen.
function ns.Realm() return ns.db and ns.Skin.Char(ns.db).realm or nil end
function ns.CharKey() return ns.Skin.Char(ns.db).key end
-- What an older version saved under this character's name ("Bullet-Realm", "Bullet-") moves to
-- its GUID once, when its class fits: the higher skill and every known recipe of both stay.
function ns.MergeRealmless()
    if not (ns.db and ns.db.chars) then return end
    ns.Skin.CharMove(ns.db.chars, ns.Skin.Char(ns.db), nil, function(c, other)
        other.skills, other.known = other.skills or {}, other.known or {}
        for line, rank in pairs(c.skills or {}) do
            if (other.skills[line] or 0) < rank then other.skills[line] = rank end
        end
        for spell in pairs(c.known or {}) do other.known[spell] = true end
        return other
    end)
end
-- This character's saved entry: its professions and the recipes the game said it knows.
function ns.Me()
    local chars = ns.db.chars
    local key = ns.CharKey()
    local c = chars[key]
    if not c then
        c = { skills = {}, known = {} }
        chars[key] = c
    end
    local me = ns.Skin.Char(ns.db)
    c.name, c.realm = me.full, me.realm
    c.class = me.class
    return c, key
end

-- What the player's file holds may be broken or old: an entry no code can read goes, the rest
-- stays. Runs once, before anything reads the saves.
local function num(v) return type(v) == "number" and v == v and math.abs(v) < math.huge end
local function keep(t, fits)
    for k, v in pairs(t) do
        if not fits(k, v) then t[k] = nil end
    end
    return t
end
function ns.MendData(db, cdb)
    local function sub(t, key)
        if type(t[key]) ~= "table" then t[key] = {} end
        return t[key]
    end
    local known
    for _, f in ipairs(ns.FILTERS) do known = known or f == db.filter end
    if not known then db.filter = ns.DEFAULTS.filter end
    keep(sub(db, "chars"), function(key, c)
        if type(key) ~= "string" or type(c) ~= "table" then return false end
        for _, field in ipairs({ "name", "realm", "class" }) do
            local v = c[field]
            -- an older version kept the class by its number
            if type(v) ~= "string" and not (field == "class" and num(v)) then c[field] = nil end
        end
        keep(sub(c, "skills"), function(line, rank) return num(line) and num(rank) end)
        keep(sub(c, "known"), function(spell, on) return num(spell) and on == true end)
        return true
    end)
    keep(sub(db, "seen"), function(id, v) return num(id) and type(v) == "table" and num(v[1]) and num(v[2]) end)
    if type(db.fav) == "table" then
        keep(db.fav, function(id, on) return num(id) and type(on) == "boolean" end)
    else
        db.fav = nil
    end
    keep(sub(cdb, "want"), function(key, at)
        return type(key) == "string" and key:find("^%a%d+$") ~= nil and num(at)
    end)
end

-- What the game says now, kept until an event says it changed -------------------------------------

-- Each value names the topics that change it (ns.TOPICS: the events of that kind), so a bag
-- update never throws away what was read about recipes. ns.version counts the changes: the
-- window keeps what it built while the number stands.
ns.TOPICS = { "skills", "rep", "currency", "bags", "names", "level", "quests" }
ns.cache, ns.version = {}, 0
local topicKeys = {}   -- topic -> the cached keys it changes
-- topic: one of ns.TOPICS, or nil for everything (a setting, a wish, a reset).
function ns.Invalidate(topic)
    ns.version = ns.version + 1
    if not topic then
        ns.cache, topicKeys = {}, {}
        return
    end
    for _, t in ipairs({ topic, "any" }) do
        local keys = topicKeys[t]
        if keys then
            for key in pairs(keys) do ns.cache[key] = nil end
            topicKeys[t] = nil
        end
    end
end
-- The value of key, read by fn once and kept until one of its topics changes (no topic: any).
function ns.Cached(key, fn, ...)
    if ns.unsure then ns.Settle() end
    local v = ns.cache[key]
    if v == nil then
        v = fn()
        ns.cache[key] = v
        local n = select("#", ...)
        for i = 1, math.max(1, n) do
            local t = n > 0 and select(i, ...) or "any"
            topicKeys[t] = topicKeys[t] or {}
            topicKeys[t][key] = true
        end
    end
    return v
end

-- The game says "reputations changed" and "currencies changed" far more often than ours do
-- (every kill with a faction, every token of any kind). Such an event only sets ns.unsure; the
-- next read compares what was kept with what the game says now and throws away only what moved.
function ns.Settle()
    local unsure = ns.unsure
    ns.unsure = nil
    if not unsure then return end
    local moved = {}
    for key, was in pairs(ns.cache) do
        local kind, id = tostring(key):match("^([fc])(%d+)$")
        id = tonumber(id)
        if kind == "f" and unsure.rep and not moved.rep then
            local reaction, earned = faction(id)
            if (reaction or 4) ~= was.reaction or (earned or 0) ~= was.earned or (reaction ~= nil) ~= was.met then
                moved.rep = true
            end
        elseif kind == "c" and unsure.currency and not moved.currency then
            if currency(id) ~= was.have then moved.currency = true end
        end
    end
    for topic in pairs(moved) do ns.Invalidate(topic) end
    return moved.rep or moved.currency or false
end

function ns.Professions()
    return ns.Cached("profs", function()
        local p = professions()
        if ns.db then
            local me = ns.Me()
            -- no answer at all (a loading screen) says nothing about what was saved
            if next(p) then me.skills = {} end
            for line, v in pairs(p) do me.skills[line] = v[1] end
        end
        return p
    end, "skills")
end
function ns.Rank(line)
    local p = ns.Professions()[line]
    return p and p[1] or 0
end
function ns.LineName(line) return lineName(line) end

function ns.Learned(spell)
    local known = ns.Cached("known", function() return {} end, "skills")
    local v = known[spell]
    if v == nil then
        -- what the game said once stays (it answers only after the profession window was open),
        -- so a recipe noted as known is not asked for again
        local me = ns.db and ns.Me()
        v = (me ~= nil and me.known[spell] == true) or recipeLearned(spell)
        known[spell] = v
        if v and me then me.known[spell] = true end
    end
    return v
end
-- Another character of the account that knows the recipe: its name, or nil.
function ns.AltKnows(spell)
    local mine = ns.CharKey()
    for key, c in pairs(ns.db and ns.db.chars or {}) do
        if key ~= mine and not key:match("%-$") and c.known and c.known[spell] then
            return c.name or key:match("^(.-)%-") or key, c.class
        end
    end
end

-- A faction's standing: { reaction, earned, name, met }.
function ns.Standing(id)
    return ns.Cached("f" .. id, function()
        local reaction, earned, name = faction(id)
        local row = ns.factionRow[id]
        return { reaction = reaction or 4, earned = earned or 0, met = reaction ~= nil,
                 name = name or (row and row[2]) or ("#" .. id) }
    end, "rep")
end
function ns.StandingName(n)
    local g = _G["FACTION_STANDING_LABEL" .. n]
    return (type(g) == "string" and g ~= "") and g or L["ST" .. n]
end
function ns.Currency(id)
    return ns.Cached("c" .. id, function()
        local have, name, icon, cap = currency(id)
        return { have = have, name = name, icon = icon, cap = cap }
    end, "currency")
end

-- Items -----------------------------------------------------------------------------------------

ns.ASK_AGAIN = 30
ns.asked, ns.failed = {}, {}
function ns.Ask(id)
    if not id or id <= 0 or ns.failed[id] or not CI.RequestLoadItemDataByID then return end
    local at = ns.asked[id]
    if at and now() - at < ns.ASK_AGAIN then return end
    ns.asked[id] = now()
    CI.RequestLoadItemDataByID(id)
end
function ns.ItemName(id)
    local name = CI.GetItemNameByID and CI.GetItemNameByID(id)
    if name then return name end
    ns.Ask(id)
    local names = ns.Data.names
    if names[id] then return names[id] end
    if ns.failed[id] then return L.ITEM_ID:format(id) end
    return "..."
end
function ns.OnItemInfo(id, success)
    if not (id and ns.asked[id]) then return false end
    if success == false then ns.failed[id] = true end
    return true
end
function ns.ItemIcon(id)
    return (CI.GetItemIconByID and CI.GetItemIconByID(id)) or TI .. "INV_Misc_QuestionMark"
end
-- An item's quality, white while the client does not have the item yet. Such an item is asked
-- for (its name may be known from the data, so nothing else asks), and the rows are drawn again
-- once the quality is there: on the game's event, or, since the client does not always send one
-- for an item it half knows, on a few looks of our own while the window shows.
ns.QUALITY_LOOKS, ns.QUALITY_WAIT = 6, 1.5
ns.noQuality = {}
local function lookAgain(left)
    if ns.qualityLook or not (C_Timer and C_Timer.After) then return end
    ns.qualityLook = true
    C_Timer.After(ns.QUALITY_WAIT, function()
        ns.qualityLook = nil
        if not (ns.Shown and ns.Shown()) then ns.noQuality = {} return end
        local came, waits = false, false
        for id in pairs(ns.noQuality) do
            if CI.GetItemQualityByID(id) then
                ns.noQuality[id], came = nil, true
            elseif ns.failed[id] then
                ns.noQuality[id] = nil
            else
                waits = true
            end
        end
        if came then
            ns.Invalidate("names")
            if ns.Refresh then ns.Refresh() end
        end
        if (waits or next(ns.noQuality)) and left > 1 then lookAgain(left - 1) end
    end)
end
function ns.ItemQuality(id)
    local q = CI.GetItemQualityByID and CI.GetItemQualityByID(id)
    if q then return q end
    if id and id > 0 and CI.GetItemQualityByID and not ns.failed[id] then
        ns.Ask(id)
        ns.noQuality[id] = true
        lookAgain(ns.QUALITY_LOOKS)
    end
    return 1
end

-- The data, indexed -------------------------------------------------------------------------------

-- Nothing is indexed when the addon loads: each table below makes an entry the first time it is
-- asked for (a recipe, a profession's list, the factions), so a player who never opens the
-- window pays nothing for the 2000 recipes, and one who opens a profession only for its rows.
local function lazy(make)
    return setmetatable({}, { __index = function(t, k)
        local v = make(k)
        if v ~= nil then rawset(t, k, v) end
        return v
    end })
end
local function bySkill(a, b)
    if a.learn ~= b.learn then return a.learn > b.learn end
    return a.spell < b.spell
end
-- recipe spell -> its raw row and its profession: one cheap pass, no tables made
local rawOf, lineOf
local function where()
    rawOf, lineOf = {}, {}
    local D = ns.Data
    for _, line in ipairs(D.lines) do
        for _, raw in ipairs(D.recipes[line] or {}) do
            rawOf[raw[1]], lineOf[raw[1]] = raw, line
        end
    end
end
-- r = { spell, item, count, learn, yellow, grey, slot, kind, ref, line, reagents = { { id, n } } }
ns.bySpell = lazy(function(spell)
    if not rawOf then where() end
    local raw = rawOf[spell]
    if not raw then return nil end
    local D = ns.Data
    local r = { spell = raw[1], item = raw[2], count = raw[3], learn = raw[4], yellow = raw[5],
                grey = raw[6], slot = D.slots[raw[7]], kind = ns.KINDS[raw[8]], ref = raw[9],
                line = lineOf[spell], reagents = {} }
    for i = 10, #raw, 2 do r.reagents[#r.reagents + 1] = { raw[i], raw[i + 1] } end
    return r
end)
-- A profession's recipes, the highest skill first. Line 0: every profession at once, for
-- looking a thing up without knowing who makes it.
ns.lineRows = lazy(function(line)
    local D = ns.Data
    local rows = {}
    if line == 0 then
        -- every list is sorted already: they are merged, not sorted again
        local lists, at = {}, {}
        for i, l in ipairs(D.lines) do lists[i], at[i] = ns.lineRows[l], 1 end
        while true do
            local best, from
            for i, list in ipairs(lists) do
                local r = list[at[i]]
                if r and (not best or bySkill(r, best)) then best, from = r, i end
            end
            if not best then break end
            rows[#rows + 1] = best
            at[from] = at[from] + 1
        end
        return rows
    elseif D.recipes[line] then
        for _, raw in ipairs(D.recipes[line]) do rows[#rows + 1] = ns.bySpell[raw[1]] end
    else
        return nil
    end
    table.sort(rows, bySkill)
    return rows
end)
-- pattern item -> the recipe spell it teaches: one pass over the raw rows, made at the first
-- vendor that is asked about, never at load
local patternOf
function ns.RecipeOfPattern(item)
    if not patternOf then
        if not rawOf then where() end
        patternOf = {}
        for spell, raw in pairs(rawOf) do
            local kind = ns.KINDS[raw[8]]
            if kind ~= "trainer" and kind ~= "starter" and type(raw[9]) == "number" and raw[9] > 0 then
                patternOf[raw[9]] = spell
            end
        end
    end
    local spell = item and patternOf[item]
    return spell and ns.bySpell[spell] or nil
end
-- Has a character's known list been read for a profession: the game tells a character's recipes
-- only after its profession window was open, so an empty list says nothing.
local function readLine(c, line)
    for spell in pairs(c.known or {}) do
        if lineOf[spell] == line then return true end
    end
    return false
end
ns.ReadLine = function(c, line)
    if not rawOf then where() end
    return readLine(c, line)
end

-- The factions: their rows of the data, what each gives, and every entry of an item.
local function factions()
    local D = ns.Data
    local row, rows, all = {}, {}, {}
    for _, f in ipairs(D.factions) do
        row[f[1]] = f
        local list = {}
        for _, raw in ipairs(D.rep[f[1]] or {}) do
            local e = { item = raw[1], standing = raw[2], cost = raw[3], cur = raw[4], npc = raw[5],
                        kind = ns.ITEM_KIND[raw[6]] or "other", slot = D.slots[raw[7]], line = raw[8],
                        spell = raw[9], level = raw[10] or 0, quest = raw[11], more = raw[12], faction = f[1], side = f[3] }
            list[#list + 1] = e
            all[e.item] = all[e.item] or {}
            table.insert(all[e.item], e)
        end
        rows[f[1]] = list
    end
    -- the three tables are whole now: plain tables take the place of the lazy ones
    ns.factionRow, ns.repRows, ns.repAll = row, rows, all
end
ns.factionRow = lazy(function(id) factions(); return ns.factionRow[id] end)
ns.repRows = lazy(function(id) factions(); return ns.repRows[id] end)
ns.repAll = lazy(function(item) factions(); return ns.repAll[item] end)
-- A world drop, shaped like a faction's entry so the list, the panel and the wish list take it
-- as one: { item, quality (3 rare, 4 epic), slot, class, sub, type (class * 100 + sub), ilvl,
-- level, world = true, set (a tier 0 piece: its index in Data.t0.sets) }. Made the first time its
-- item is asked for.
local dropRaw, dropList
ns.dropOf = lazy(function(item)
    local D = ns.Data
    if not dropRaw then
        dropRaw = {}
        for _, raw in ipairs(D.world or {}) do dropRaw[raw[1]] = raw end
    end
    local raw = dropRaw[item]
    if not raw then return nil end
    return { item = raw[1], quality = raw[2], slot = D.slots[raw[3]], class = raw[4], sub = raw[5],
             type = raw[4] * 100 + raw[5], ilvl = raw[6], level = raw[7], world = true, kind = "gear",
             spell = 0, line = 0, cost = 0, cur = 0, standing = 0, set = raw[8] }
end)
function ns.Drop(item) return item and ns.dropOf[item] or nil end

-- Tier 0 (Dungeon Set 1): its belts, bracers and gloves bind when equipped, so they are world
-- drops with a set. ns.T0(d): { name (the set's English name), class (id), size (its pieces),
-- spots = { { area, boss } } } or nil for an item of no set.
ns.T0_SIZE = 8
ns.T0_AREAS = { [1583] = "Blackrock Spire", [2017] = "Stratholme", [2057] = "Scholomance",
                [1584] = "Blackrock Depths", [2557] = "Dire Maul" }
function ns.T0(d)
    local T = ns.Data.t0
    local set = d and d.world and d.set and T and T.sets[d.set]
    if not set then return nil end
    local spots = {}
    for i, s in ipairs(T.drops[d.item] or {}) do spots[i] = { area = s[1], boss = s[2] ~= "" and s[2] or nil } end
    return { name = set[1], class = set[2], size = ns.T0_SIZE, spots = spots }
end
-- A dungeon's name in the client's language, else the data's English one.
function ns.AreaName(area)
    local MAP = C_Map
    local name = MAP and MAP.GetAreaInfo and MAP.GetAreaInfo(area)
    if type(name) == "string" and name ~= "" then return name end
    return ns.T0_AREAS[area] or ""
end
-- Where a tier 0 piece drops, as lines: "Ramstein the Gorger, Stratholme" for a boss, "Ordinary
-- enemies, Stratholme" for the dungeon's trash; a boss first. nil for an item of no set.
function ns.T0Where(d)
    local t = ns.T0(d)
    if not t or #t.spots == 0 then return nil end
    local bosses, trash = {}, {}
    for _, s in ipairs(t.spots) do
        if s.boss then
            bosses[#bosses + 1] = s.boss .. ", " .. ns.AreaName(s.area)
        else
            trash[#trash + 1] = ns.AreaName(s.area)
        end
    end
    if #trash > 0 then bosses[#bosses + 1] = L.SRC_TRASH:format(table.concat(trash, ", ")) end
    return bosses
end
-- Every world drop, in the data's order: the highest level first.
local function drops()
    if not dropList then
        dropList = {}
        for i, raw in ipairs(ns.Data.world or {}) do dropList[i] = ns.dropOf[raw[1]] end
    end
    return dropList
end
-- What a vendor sells for Reals, shaped like a faction's entry too: { item, cost, cur (the
-- Real), slot, class, sub, type, quality, ilvl, level, classes (the class mask, 0 for every
-- class), npc, real = true }. Made the first time its item is asked for.
local realRaw, realList
local fairRaw, fairList      -- the Darkmoon Faire's rows (below)
ns.realOf = lazy(function(item)
    local D = ns.Data
    local R = D.real
    if not R then return nil end
    if not realRaw then
        realRaw = {}
        for _, raw in ipairs(R.rows) do realRaw[raw[1]] = raw end
    end
    local raw = realRaw[item]
    if not raw then return nil end
    return { item = raw[1], cost = raw[2], cur = R.cur, slot = D.slots[raw[3]], class = raw[4], sub = raw[5],
             type = raw[4] * 100 + raw[5], quality = raw[6], ilvl = raw[7], level = raw[8], classes = raw[9],
             npc = raw[10], real = true, kind = raw[4] == 4 and "gear" or "other", spell = 0, line = 0,
             standing = 0 }
end)
function ns.Real(item) return item and ns.realOf[item] or nil end
-- Everything sold for Reals, in the data's order: slot by slot, the dearest first.
local function reals()
    if not realList then
        realList = {}
        local R = ns.Data.real
        for i, raw in ipairs(R and R.rows or {}) do realList[i] = ns.realOf[raw[1]] end
    end
    return realList
end
-- Has anything of the data been indexed yet (the load check reads it).
function ns.Indexed()
    return rawOf ~= nil or dropRaw ~= nil or realRaw ~= nil or fairRaw ~= nil or getmetatable(ns.repRows) == nil
end

-- The faction entry of an item for this character: a faction of its side, the lowest standing
-- first (the two trade camps sell the same patterns, each to its side), and one whose standing
-- the data names before one it does not (standing 0).
function ns.Entry(item)
    local best, mine = nil, side()
    local function rank(e) return e.standing > 0 and e.standing or 99 end
    for _, e in ipairs(ns.repAll[item] or {}) do
        if e.side == "" or mine == "" or e.side == mine then
            if not best or rank(e) < rank(best) then best = e end
        end
    end
    return best
end

-- The level an item asks for: the game's own once the client has the item (WoW Forever lowered
-- some levels of the classic game), else the data's; 0 when neither tells.
function ns.ReqLevel(e)
    local memo = ns.Cached("levels", function() return {} end, "names")
    local level = memo[e.item]
    if level == nil then
        local ok, min = false, nil
        if CI.GetItemInfo then
            local got = { pcall(CI.GetItemInfo, e.item) }
            ok, min = got[1], got[6]      -- the level is the fifth thing the game tells
        end
        level = (ok and type(min) == "number" and min > 0) and min or false
        memo[e.item] = level
    end
    return level or e.level or 0
end

-- A recipe's name. The client's own name never changes, so it is asked for once; a name that
-- is still loading (the data's English one stands in) is asked for again.
function ns.RecipeName(r)
    local name = r.name
    if name then return name end
    name = spellName(r.spell)
    if not name and r.item > 0 then
        name = CI.GetItemNameByID and CI.GetItemNameByID(r.item)
        if not name then return ns.ItemName(r.item) end
    end
    if not name then return "#" .. r.spell end
    r.name = name
    return name
end
-- The name as a search reads it (ns.Fold), kept with the name.
function ns.RecipeFold(r)
    if r.fold then return r.fold end
    local fold = ns.Fold(ns.RecipeName(r))
    if r.name then r.fold = fold end
    return fold
end
function ns.RecipeIcon(r)
    if r.item > 0 then return ns.ItemIcon(r.item) end
    local fx = ns.Data.fx and ns.Data.fx[r.spell]
    return (fx and ns.FX_ICON[fx]) or spellIcon(r.spell) or ns.LINE_ICON[r.line]
end

-- An enchant: a recipe of Enchanting that makes no item.
function ns.IsEnchant(r) return r.item == 0 and r.line == ns.ENCHANTING end

-- "Enchant Bracer - Minor Health" in two parts: what it gives and the words before it, which
-- every enchant of a slot repeats. The client's languages part them with a dash, a colon or
-- brackets; a name with none of them comes back whole.
function ns.NameParts(name)
    name = tostring(name or "")
    local a, b = name:match("^(.-)%s+%-%s+(.+)$")
    if not a then a, b = name:match("^(.-):%s+(.+)$") end
    if not a then a, b = name:match("^(.-)%s*%((.+)%)%s*$") end
    if a and a ~= "" and b ~= "" then return b, a end
    return name, nil
end

-- The beginning most enchants of a list share ("Enchant Bracer"): the list's head says it already.
function ns.MainPrefix(rows)
    local n, best, top = {}, nil, 0
    for _, r in ipairs(rows) do
        if ns.IsEnchant(r) then
            local _, prefix = ns.NameParts(ns.RecipeName(r))
            if prefix then
                n[prefix] = (n[prefix] or 0) + 1
                if n[prefix] > top then best, top = prefix, n[prefix] end
            end
        end
    end
    return best
end

-- A recipe's name for a row: an enchant without the repeated beginning. `main` is the
-- beginning its list shares (ns.MainPrefix): an enchant that begins another way keeps the words
-- that differ as the second value ("Off-Hand" among the shield enchants). Without a list of
-- one slot (main == false) the second value is the slot's name.
function ns.ShortName(r, main)
    local name = ns.RecipeName(r)
    if not ns.IsEnchant(r) then return name, nil end
    local rest, prefix = ns.NameParts(name)
    if not prefix then return name, nil end
    if main == false or main == nil then return rest, L["SLOT_" .. r.slot:upper()] end
    if prefix == main then return rest, nil end
    -- the words of this beginning that the shared one does not start with
    local own, shared = {}, {}
    for w in main:gmatch("%S+") do shared[#shared + 1] = w end
    local i, same = 0, true
    for w in prefix:gmatch("%S+") do
        i = i + 1
        if same and shared[i] == w then else same = false; own[#own + 1] = w end
    end
    return rest, (#own > 0) and table.concat(own, " ") or prefix
end

-- A link for the chat: the made item's, an enchant's spell, a reputation item's own.
function ns.LinkOf(x)
    if x.reagents then
        if x.item > 0 then return itemLink(x.item) end
        return spellLink(x.spell)
    end
    return itemLink(x.item)
end
-- Puts the link into the open chat box (Shift-click on a row).
function ns.LinkToChat(x)
    local link = ns.LinkOf(x)
    if not link then return false end
    return ns.Game.InsertLink(link)
end

-- Lower case for a search in every language of the addon (the game layer).
ns.Fold = ns.Game.Fold
-- The words of a search, folded: nil for an empty one.
function ns.Words(find)
    if not find or find == "" then return nil end
    local out = {}
    for word in ns.Fold(find):gmatch("%S+") do out[#out + 1] = word end
    return out[1] and out or nil
end
-- Every word (ns.Words) is somewhere in the folded text.
function ns.HasWords(fold, words)
    if not words then return true end
    for _, word in ipairs(words) do
        if not fold:find(word, 1, true) then return false end
    end
    return true
end
-- Every word of the search is somewhere in the text.
function ns.Matches(text, find)
    local words = ns.Words(find)
    return words == nil or ns.HasWords(ns.Fold(text), words)
end

-- Recipes ---------------------------------------------------------------------------------------

-- The faction entry a recipe's pattern asks for, or nil.
function ns.RecipeRep(r)
    return r.kind == "rep" and ns.Entry(r.ref) or nil
end

-- Was this quest done? Never for a repeatable one (a negative id): it gives its reward again.
local function questFlagged(id)
    if id < 0 then return false end
    if ns.turnedIn[id] then return true end
    local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if not flagged then return false end
    local ok, done = pcall(flagged, id)
    return ok and ns.Game.Readable(done) and done == true
end
ns.turnedIn = {}   -- handed in just now: the game's own answer may come a moment later
-- The recipe states outlive a bag change, so what was read of the few reward patterns is noted
-- (item -> in the bags), and only a change of one of them drops the states (ns.QuestBags).
ns.questHeld = {}
function ns.QuestBags()
    for item, was in pairs(ns.questHeld) do
        if (itemCount(item) > 0) ~= was then
            ns.questHeld = {}
            return ns.Invalidate("quests")
        end
    end
end
-- The standing a quest's reward asks for now. More than one quest may give it (e.more = standing,
-- quest, ...: the schematic not chosen at Friendly comes at Honored): the first one still to do,
-- and nil once all were done.
function ns.AskStanding(e)
    if not e.quest or not questFlagged(e.quest) then return e.standing end
    for i = 1, #(e.more or {}), 2 do
        if not questFlagged(e.more[i + 1]) then return e.more[i] end
    end
end
-- A quest's reward (e.quest) whose standing is reached: "can" while a quest that gives it is
-- still to do, "rep" while that one asks for a higher standing (ns.AskStanding), "learn" once its
-- pattern is in the bags, "questdone" when they were done and the reward is not there: no one
-- gives it again.
local function questState(e)
    if e.spell > 0 then
        local held = itemCount(e.item) > 0
        ns.questHeld[e.item] = held
        if held then return "learn" end
    end
    local ask = ns.AskStanding(e)
    if not ask then return "questdone" end
    return ns.Standing(e.faction).reaction < ask and "rep" or "can"
end
-- The states that mean "take it now".
ns.NOW = { can = true, learn = true }

-- A recipe for this character: known, alt (the profession is on another character that knows
-- it), noprof, skill (learn), rep (the entry), can (a trainer or a vendor has it now, or a
-- quest gives it: then with the entry), learn or questdone (a quest's reward, see questState)
-- or hunt (a drop, a quest or unknown: nothing to wait for).
function ns.RecipeState(r)
    -- read once per recipe and kept until a skill, a standing or a quest changes
    local states = ns.Cached("states", function() return {} end, "skills", "rep", "quests")
    local s = states[r.spell]
    if not s then
        s = { ns.ReadState(r) }
        states[r.spell] = s
    end
    return s[1], s[2], s[3]
end
function ns.ReadState(r)
    local rank = ns.Rank(r.line)
    if rank <= 0 then
        local who, class = ns.AltKnows(r.spell)
        if who then return "alt", who, class end
        return "noprof"
    end
    if r.kind == "starter" or ns.Learned(r.spell) then return "known" end
    if rank < r.learn then return "skill", r.learn end
    local e = ns.RecipeRep(r)
    if e then
        if ns.Standing(e.faction).reaction < e.standing then return "rep", e end
        if e.quest then return questState(e), e end
        return "can"
    end
    if r.kind == "trainer" or r.kind == "vendor" then return "can" end
    return "hunt"
end

-- What WoW Forever does not have yet (Data.gone, written by the generator from what
-- AllTheThings keeps commented out for sure: a raid or event that is not open, an NPC that is
-- not in the game). 1 closed content, 2 its NPC is not in the game, 3 a Season of Discovery
-- pattern no source gives in WoW Forever (owner, 2026-12-12); nil when it is in the game.
-- Only sure cases are there: anything ATT keeps out "until confirmed" shows as usual (owner's
-- decision of 2026-12-06). Such things stay in the data and in the wish list; the lists hide
-- them while "Show what is not in the game yet" (showGone) is off.
function ns.Gone(x)
    local g = ns.Data.gone
    if not (g and x) then return nil end
    if x.spell and x.spell > 0 and g.s[x.spell] then return g.s[x.spell] end
    return x.item and g.i[x.item] or nil
end
function ns.Hides(x)
    return not (ns.db and ns.db.showGone) and ns.Gone(x) ~= nil
end

-- The filters of the Professions page beside the slot and the state (owner's request of
-- 2026-12-09): only the high-end recipes (every Artisan recipe and up, owner's word of 2026-12-12:
-- learned at ns.HIGH_SKILL, the Artisan tier's first skill, or more), only what WoW
-- Forever added, only one kind of source. A starter recipe comes with the profession, so it
-- counts as the trainer's.
ns.SOURCES = { "trainer", "vendor", "rep", "quest", "drop", "other" }
ns.FOREVER_SPELL, ns.FOREVER_ITEM = 1000000, 245000   -- WoW Forever's own ids start here
function ns.IsHigh(r) return r.learn >= ns.HIGH_SKILL end

-- A recipe WoW Forever added: its spell, or the pattern that teaches it, is one of Forever's own.
function ns.IsForever(r)
    if r.spell >= ns.FOREVER_SPELL then return true end
    return r.kind ~= "trainer" and r.kind ~= "starter" and (r.ref or 0) >= ns.FOREVER_ITEM
end
function ns.SourceOf(r) return r.kind == "starter" and "trainer" or r.kind end

local function passes(state, filter, x)
    if x and ns.Hides(x) then return false end
    if filter == "miss" then return not ns.GOT[state] end
    if filter == "can" then return ns.NOW[state] == true end
    return true
end

-- The recipes of a profession (line 0: of every profession). opts: slot (a key of Data.slots),
-- filter (ns.FILTERS), find, high (only from ns.HIGH_SKILL), forever (only WoW Forever's own),
-- source (a key of ns.SOURCES).
-- Returns the rows (each with state, arg), the count of each slot before the slot filter, the
-- total, and what each of the three filters would show with the others as they are:
-- { high, forever, sources = { key -> count }, any }.
-- The last list asked for is kept (a click on a row asks for the same one again).
function ns.Recipes(line, opts)
    opts = opts or {}
    local memo = ns.Cached("recipes", function() return {} end, "skills", "rep", "names", "quests")
    local sig = table.concat({ line, opts.slot or "", opts.filter or "", opts.find or "",
                              ns.db and ns.db.showGone and "g" or "", opts.high and "h" or "",
                              opts.forever and "f" or "", opts.source or "" }, "|")
    if memo.sig == sig then return memo.out, memo.slots, memo.total, memo.extra end
    local out, slots, total = {}, {}, 0
    local extra = { high = 0, forever = 0, sources = {}, any = 0 }
    local words = ns.Words(opts.find)
    for i, r in ipairs(ns.lineRows[line] or {}) do
        local state, arg, arg2 = ns.RecipeState(r)
        if passes(state, opts.filter, r) and (not words or ns.HasWords(ns.RecipeFold(r), words)) then
            local high, forever, src = ns.IsHigh(r), ns.IsForever(r), ns.SourceOf(r)
            local okH, okF = high or not opts.high, forever or not opts.forever
            local okS = not opts.source or opts.source == src
            if okF and okS and high then extra.high = extra.high + 1 end
            if okH and okS and forever then extra.forever = extra.forever + 1 end
            if okH and okF then
                extra.sources[src] = (extra.sources[src] or 0) + 1
                extra.any = extra.any + 1
            end
            if okH and okF and okS then
                slots[r.slot] = (slots[r.slot] or 0) + 1
                total = total + 1
                if not opts.slot or opts.slot == r.slot then
                    r.state, r.arg, r.arg2 = state, arg, arg2
                    out[#out + 1] = r
                end
            end
        end
    end
    memo.sig, memo.out, memo.slots, memo.total, memo.extra = sig, out, slots, total, extra
    return out, slots, total, extra
end

-- Once the window showed, the rest of the book is read in the background, a slice a frame
-- (S.Job): every profession's list, each recipe's state and its name as a search reads it. A
-- search or "All professions" then finds it done; asked for before that, they read the rest at
-- once. Nothing of this runs before the window was opened.
function ns.Warm()
    local S = ns.Skin
    local states = ns.Cached("states", function() return {} end, "skills", "rep", "quests")
    if states.warm or not (S and S.Job) or S.JobRunning("treasuryWarm") then return end
    S.Job("treasuryWarm", function()
        local lines = ns.Data.lines
        for i, line in ipairs(lines) do
            for j, r in ipairs(ns.lineRows[line]) do
                ns.RecipeState(r)
                ns.RecipeFold(r)
                if j % 20 == 0 then S.JobTick((i - 1 + j / #ns.lineRows[line]) / (#lines + 1)) end
            end
            S.JobTick(i / (#lines + 1))
        end
        local all = ns.lineRows[0]
        return all and ns.cache.states
    end, function(done)
        if done then done.warm = true end
    end)
end

-- How a list of recipes is cut into blocks (owner's OK of 2026-11-29): by slot while every slot
-- shows; one slot of one profession by skill tier; one slot of every profession, and a search
-- (it looks through every profession), by profession.
function ns.BlockMode(line, slot, find)
    if find and find ~= "" then return "line" end
    if not slot then return "slot" end
    return line == 0 and "line" or "tier"
end
function ns.TierOf(learn)
    for _, t in ipairs(ns.TIERS) do
        if learn >= t.from then return t.key end
    end
    return ns.TIERS[#ns.TIERS].key
end
-- The rows in blocks: { { kind (the mode), key, rows, known, from, to (a tier's skills) }, ... }
-- in window order; `first` (a profession) leads the blocks by profession. The rows keep their
-- order inside a block.
function ns.RecipeBlocks(rows, mode, first)
    local by, order = {}, {}
    if mode == "slot" then
        for _, key in ipairs(ns.Data.slots) do order[#order + 1] = key end
    elseif mode == "line" then
        if first and first ~= 0 then order[1] = first end
        for _, line in ipairs(ns.Data.lines) do
            if line ~= first then order[#order + 1] = line end
        end
    else
        for i, t in ipairs(ns.TIERS) do
            order[i] = t.key
            by[t.key] = { kind = mode, key = t.key, rows = {}, known = 0, from = t.from,
                          to = ns.TIERS[i - 1] and ns.TIERS[i - 1].from - 1 or nil }
        end
    end
    for _, r in ipairs(rows) do
        local key = (mode == "slot" and r.slot) or (mode == "line" and r.line) or ns.TierOf(r.learn)
        local b = by[key]
        if not b then
            b = { kind = mode, key = key, rows = {}, known = 0 }
            by[key] = b
        end
        b.rows[#b.rows + 1] = r
        if ns.GOT[r.state] then b.known = b.known + 1 end
    end
    local out = {}
    for _, key in ipairs(order) do
        if by[key] and #by[key].rows > 0 then out[#out + 1] = by[key] end
    end
    return out
end

-- The slots a profession's list has, in window order: { { key, count }, ... }.
function ns.SlotList(slots)
    local out = {}
    for _, key in ipairs(ns.Data.slots) do
        if slots[key] then out[#out + 1] = { key = key, count = slots[key] } end
    end
    return out
end

-- Who sells a pattern to this character: names of the vendors of its side.
function ns.Vendors(pattern)
    local out, mine = {}, side()
    for _, who in ipairs(ns.Data.pat[pattern] or {}) do
        local name, s = who:match("^(.*)|(%a+)$")
        if name and (s == "AH" or mine == "" or s:find(mine, 1, true)) then out[#out + 1] = name end
    end
    return out
end

-- Where a recipe comes from: { kind, who, npc (a key of Data.npc), faction, standing, cost, cur }.
function ns.Source(r)
    local src = { kind = r.kind }
    if r.kind == "trainer" then
        src.cost = r.ref
    elseif r.kind == "vendor" then
        local v = ns.Vendors(r.ref)
        src.who, src.npc = v[1], v[1]
        src.more = #v - 1
    elseif r.kind == "rep" then
        local e = ns.Entry(r.ref)
        if e then
            src.faction, src.standing, src.cost, src.cur, src.npc = e.faction, ns.AskStanding(e) or e.standing, e.cost, e.cur, e.npc
            src.quest = e.quest
            local n = ns.Data.npc[e.npc]
            src.who = n and n[1] ~= "" and n[1] or nil
        end
    end
    if r.kind == "drop" then src.where = ns.RaidWhere(r.ref) end
    if src.npc and not ns.Data.npc[src.npc] then src.npc = nil end
    return src
end

-- Where a pattern drops in a WoW Forever raid (Data.rdrop, from Dungeon Journal's loot), as
-- lines like ns.T0Where: a boss with its raid, then the raid's ordinary enemies. nil when the
-- data names no raid for it.
function ns.RaidWhere(item)
    local R = ns.Data.rdrop
    local spots = R and item and R.drops[item]
    if not spots then return nil end
    local bosses, trash = {}, {}
    local function area(id)
        local name = ns.AreaName(id)
        return name ~= "" and name or (R.areas[id] or "")
    end
    for _, s in ipairs(spots) do
        if s[2] ~= "" then
            bosses[#bosses + 1] = s[2] .. ", " .. area(s[1])
        else
            trash[#trash + 1] = area(s[1])
        end
    end
    if #trash > 0 then bosses[#bosses + 1] = L.SRC_TRASH:format(table.concat(trash, ", ")) end
    return bosses
end

-- The lines under the game's tooltip of a recipe: its skill levels.
function ns.SkillLines(r)
    local out = { { L.TIP_LEARN, tostring(r.learn) } }
    if r.yellow > 0 and r.grey > 0 then
        out[#out + 1] = { L.TIP_COLORS, L.TIP_COLORS_V:format(r.yellow, math.floor((r.yellow + r.grey) / 2), r.grey) }
    end
    local rank = ns.Rank(r.line)
    if rank > 0 then out[#out + 1] = { L.TIP_YOURS, tostring(rank) } end
    return out
end

-- Reputations -----------------------------------------------------------------------------------

-- An item of a faction for this character: known (its recipe), have (in the bags or the bank),
-- rep (the standing is short), noprof (a pattern of a profession the character lacks),
-- cost (the currency is short), sold (the faction's officer sells it and the data does not name
-- the standing, so nobody can say whether this character may buy it), learn or questdone (a
-- quest's reward, see questState) or can.
function ns.RepState(e)
    local states = ns.Cached("repStates", function() return {} end, "skills", "rep", "currency", "bags", "quests")
    local s = states[e]
    if not s then
        s = ns.ReadRepState(e)
        states[e] = s
    end
    return s
end
function ns.ReadRepState(e)
    if e.spell > 0 then
        local r = ns.bySpell[e.spell]
        if ns.Rank(e.line) > 0 and (ns.Learned(e.spell) or (r and r.kind == "starter")) then return "known" end
    elseif itemCount(e.item) > 0 then
        return "have"
    end
    if e.standing == 0 then return "sold" end
    local st = ns.Standing(e.faction)
    if st.reaction < e.standing then return "rep" end
    if e.spell > 0 and ns.Rank(e.line) <= 0 then return "noprof" end
    if e.cur > 0 and e.cost > ns.Currency(e.cur).have then return "cost" end
    if e.quest then
        local state = questState(e)
        local r = state == "learn" and ns.bySpell[e.spell]
        -- the pattern waits in the bags for the skill, as the Professions page says
        return r and ns.Rank(e.line) < r.learn and "skill" or state
    end
    return "can"
end

-- How the factions are grouped and ordered (owner's request of 2026-11-29): the favourites on
-- top with a star (the trade camp is one until the player takes the star away), then the
-- factions that sell recipes, the other ones of the world, the battlegrounds' and the cities';
-- inside a group the one for the highest level first.
ns.FACTION_GROUPS = { "fav", "craft", "world", "raid", "pvp", "city" }
ns.MAIN_FACTIONS = { [2586] = true, [2587] = true }       -- the trade camps (Craftsman's Writs)
ns.PVP_FACTIONS = { [729] = true, [730] = true, [509] = true, [510] = true, [889] = true, [890] = true,
                    [2798] = true, [2799] = true }        -- Alterac, Arathi, Warsong, Darkspear Islands
ns.RAID_FACTIONS = { [2819] = true }                      -- The Watchers (Barrow Deeps)
ns.CRAFT_MIN = 3                                          -- recipes that make a faction a crafting one
-- The level a faction is worked on at, where the data cannot tell (an estimate, only for the order).
ns.FACTION_LEVEL = { [609] = 60, [529] = 60, [576] = 60, [589] = 60, [2765] = 60, [2747] = 60, [2819] = 60,
                     [729] = 60, [730] = 60, [509] = 60, [510] = 60, [889] = 60, [890] = 60, [2798] = 60, [2799] = 60,
                     [2827] = 45, [87] = 45, [21] = 45, [92] = 35, [93] = 35, [470] = 25, [630] = 55, [369] = 45, [577] = 55 }
-- A faction's picture. The game has none per faction, so each one gets a game icon that shows
-- who they are: a city its crest, Timbermaw a furbolg, Booty Bay a goblin. Every icon is in the
-- WoW Forever client (checked against the `forever` branch of wow-ui-textures). A new faction of
-- the data gets its icon here; the test fails on a faction without one.
local FI = "Interface\\Icons\\"
ns.FACTION_ICON = {
    [72] = FI .. "Inv_Misc_Tournaments_Symbol_Human", [47] = FI .. "Inv_Misc_Tournaments_Symbol_Dwarf",
    [54] = FI .. "Inv_Misc_Tournaments_Symbol_Gnome", [69] = FI .. "Inv_Misc_Tournaments_Symbol_NightElf",
    [76] = FI .. "Inv_Misc_Tournaments_Symbol_Orc", [81] = FI .. "Inv_Misc_Tournaments_Symbol_Tauren",
    [530] = FI .. "Inv_Misc_Tournaments_Symbol_Troll", [68] = FI .. "Inv_Misc_Tournaments_Symbol_Scourge",
    [576] = FI .. "Achievement_Reputation_timbermaw", [21] = FI .. "achievement_Goblinhead",
    [470] = FI .. "achievement_FemaleGoblinhead", [87] = FI .. "INV_Helmet_66", [630] = FI .. "Ability_Hunter_Pet_Raptor",
    [92] = FI .. "INV_Misc_Head_Centaur_01", [93] = FI .. "INV_Misc_Foot_Centaur",
    [589] = FI .. "Ability_Mount_PinkTiger", [529] = FI .. "INV_Misc_Token_ArgentDawn",
    [609] = FI .. "INV_Misc_Tabard_GuardiansofHyjal", [2765] = FI .. "Achievement_Reputation_GuardiansofCenarius",
    [2740] = FI .. "Achievement_Reputation_KirinTor", [2787] = FI .. "INV_Misc_Tabard_EarthenRing",
    [2758] = FI .. "Ability_Druid_CatForm", [2747] = FI .. "INV_10_Misc_WinterpeltFurbolg_Totem",
    [2827] = FI .. "INV_Misc_Bomb_05", [2586] = FI .. "Achievement_Faction_Craftsman",
    [2587] = FI .. "Achievement_Faction_Craftsman", [729] = FI .. "INV_Jewelry_FrostwolfTrinket_05",
    [730] = FI .. "INV_Jewelry_StormPikeTrinket_05", [509] = FI .. "Achievement_BG_winAB",
    [510] = FI .. "Achievement_BG_winAB", [889] = FI .. "Achievement_BG_winWSG",
    [890] = FI .. "Achievement_BG_winWSG", [2798] = FI .. "INV_BannerPVP_01", [2799] = FI .. "INV_BannerPVP_02",
    [2819] = FI .. "Ability_Hunter_Pet_Owl", [369] = FI .. "INV_Gizmo_GoblinBoomBox_01",
    [577] = FI .. "INV_Ammo_Snowball",
}
ns.FACTION_ICON_OTHER = FI .. "INV_Misc_Note_02"
function ns.FactionIcon(id) return ns.FACTION_ICON[id] or ns.FACTION_ICON_OTHER end

-- A faction's level for the order: the table's, else from the skill of the recipes it sells
-- (300 is level 60). The client gives no zone levels (C_Map.GetMapLevels is 0 everywhere), so a
-- faction without recipes that is no city needs its row; the test fails on one without a level.
function ns.FactionLevel(id)
    if ns.FACTION_LEVEL[id] then return ns.FACTION_LEVEL[id] end
    local top = 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        local r = e.spell > 0 and ns.bySpell[e.spell]
        if r and r.learn > top then top = r.learn end
    end
    return math.min(60, math.ceil(top / 5))
end

function ns.FactionGroup(id)
    if ns.IsFav(id) then return "fav" end
    if ns.PVP_FACTIONS[id] then return "pvp" end
    if ns.RAID_FACTIONS[id] then return "raid" end
    local row = ns.factionRow[id]
    if row and row[4] == "city" then return "city" end
    local recipes = 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        if e.spell > 0 then recipes = recipes + 1 end
    end
    return (ns.MAIN_FACTIONS[id] or recipes >= ns.CRAFT_MIN) and "craft" or "world"
end

-- The star: the player's own choice, else the trade camp.
function ns.IsFav(id)
    local v = ns.db and ns.db.fav and ns.db.fav[id]
    if v ~= nil then return v end
    return ns.MAIN_FACTIONS[id] == true
end
function ns.SetFav(id, on)
    if type(ns.db.fav) ~= "table" then ns.db.fav = {} end
    ns.db.fav[id] = on and true or false
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

-- The factions of the player's side, in window order (ns.FACTION_GROUPS, the highest level
-- first), each with its standing and how many of its items can be taken now.
function ns.Factions()
    return ns.Cached("factions", function()
        local out, mine = {}, side()
        local place = {}
        for i, g in ipairs(ns.FACTION_GROUPS) do place[g] = i end
        for i, f in ipairs(ns.Data.factions) do
            if f[3] == "" or mine == "" or f[3] == mine then
                local st = ns.Standing(f[1])
                local can, n = 0, 0
                for _, e in ipairs(ns.repRows[f[1]]) do
                    n = n + 1
                    if not ns.Hides(e) and ns.NOW[ns.RepState(e)] then can = can + 1 end
                end
                out[#out + 1] = { id = f[1], name = st.name, group = ns.FactionGroup(f[1]), reaction = st.reaction,
                                  earned = st.earned, met = st.met, count = n, can = can,
                                  level = ns.FactionLevel(f[1]), fav = ns.IsFav(f[1]), at = i,
                                  icon = ns.FactionIcon(f[1]) }
            end
        end
        table.sort(out, function(a, b)
            if a.group ~= b.group then return place[a.group] < place[b.group] end
            if a.level ~= b.level then return a.level > b.level end
            if a.count ~= b.count then return a.count > b.count end
            return a.at < b.at
        end)
        return out
    end, "skills", "rep", "currency", "bags", "quests")
end

-- How far a standing's bar is filled, 0..1.
function ns.StandingShare(reaction, earned)
    local from, to = ns.REP_AT[reaction], ns.REP_AT[reaction + 1]
    if not from then return reaction < 4 and 0 or 1 end
    if not to then return 1 end
    return math.max(0, math.min(1, (earned - from) / (to - from)))
end

-- What a faction gives, standing by standing. opts: filter, find, line (only the patterns of
-- that profession; 0 only what is no pattern). Returns the list for the window (a `head` per
-- standing with its band: open, next with `need` reputation, or closed; then its items; one
-- `here` line after the last open standing; last a head 0 with the band `unknown` for the items
-- whose standing the data does not name), the professions its patterns are of ({ line, count })
-- and the count shown.
function ns.Ladder(id, opts)
    opts = opts or {}
    local st = ns.Standing(id)
    local bands, lines, shown = {}, {}, 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        e.state = ns.RepState(e)
        if passes(e.state, opts.filter, e) and ns.Matches(ns.ItemName(e.item), opts.find) then
            lines[e.line] = (lines[e.line] or 0) + 1
            if opts.line == nil or opts.line == e.line then
                local b = bands[e.standing]
                if not b then
                    b = {}
                    bands[e.standing] = b
                end
                b[#b + 1] = e
                shown = shown + 1
            end
        end
    end
    local out, marked = {}, false
    for standing = 4, 8 do
        local b = bands[standing]
        if standing > st.reaction and not marked then
            marked = true
            out[#out + 1] = { here = true, reaction = st.reaction, earned = st.earned }
        end
        if b then
            local band = (standing <= st.reaction and "open") or (standing == st.reaction + 1 and "next") or "closed"
            local need = math.max(0, (ns.REP_AT[standing] or 0) - st.earned)
            out[#out + 1] = { head = standing, band = band, need = need, count = #b }
            for _, e in ipairs(b) do out[#out + 1] = e end
        end
    end
    if bands[0] then
        out[#out + 1] = { head = 0, band = "unknown", need = 0, count = #bands[0] }
        for _, e in ipairs(bands[0]) do out[#out + 1] = e end
    end
    local profs = {}
    for _, line in ipairs(ns.Data.lines) do
        if lines[line] then profs[#profs + 1] = { line = line, count = lines[line] } end
    end
    if lines[0] and #profs > 0 then profs[#profs + 1] = { line = 0, count = lines[0] } end
    return out, profs, shown
end

-- World drops ------------------------------------------------------------------------------------
-- The rare and epic gear that any monster of its level can drop (owner's request of 2026-11-29).
-- All of it binds when equipped, so it is found, or bought at the auction.

-- An item's name without asking the game for it: the client's once it has the item, else the
-- data's English one. A list of hundreds of items is sorted and searched by it; the items are
-- asked for a few at a time (ns.AskDrops).
function ns.DropName(d)
    if d.name then return d.name end
    local name = CI.GetItemNameByID and CI.GetItemNameByID(d.item)
    if name then
        d.name = name
        return name
    end
    return ns.Data.names[d.item] or ""
end
local function dropFold(d)
    if d.fold then return d.fold end
    local fold = ns.Fold(ns.DropName(d))
    if d.name then d.fold = fold end
    return fold
end

-- Asks the client for the world drops it has not loaded, ns.ASK_STEP at a time, and only while
-- the window shows; a pass that the window's closing cut short goes on when the page shows again.
ns.ASK_STEP = 20
function ns.AskDrops()
    if ns.dropsAsked or ns.dropsAsking then return end
    local list = drops()
    local function step()
        ns.dropsAsking = nil
        if not (ns.Shown and ns.Shown()) then return end
        local at, n = ns.dropAt or 1, 0
        while at <= #list and n < ns.ASK_STEP do
            local d = list[at]
            at = at + 1
            if not d.name and not (CI.GetItemNameByID and CI.GetItemNameByID(d.item)) then
                ns.Ask(d.item)
                n = n + 1
            end
        end
        ns.dropAt = at
        if at > #list then
            ns.dropsAsked = true
        else
            ns.dropsAsking = true
            C_Timer.After(0.3, step)
        end
    end
    step()
end

-- A world drop for this character: have (in the bags or the bank) or hunt.
function ns.DropState(d)
    local states = ns.Cached("dropStates", function() return {} end, "bags")
    local s = states[d.item]
    if not s then
        s = itemCount(d.item) > 0 and "have" or "hunt"
        states[d.item] = s
    end
    return s
end

-- "Cloth", "One-Handed Swords": the game's own name of an item type (class * 100 + subclass).
function ns.TypeName(t)
    local f = CI.GetItemSubClassInfo or GetItemSubClassInfo
    local name = f and f(math.floor(t / 100), t % 100)
    return (type(name) == "string" and name ~= "") and name or L.KIND_GEAR
end
-- "Armor", "Weapon": the game's own name of an item class.
function ns.ClassName(class)
    local f = CI.GetItemClassInfo or GetItemClassInfo
    local name = f and f(class)
    return (type(name) == "string" and name ~= "") and name or L.KIND_GEAR
end
-- "Rare", "Epic": the game's own word, else ours.
function ns.QualityName(q)
    local g = _G["ITEM_QUALITY" .. q .. "_DESC"]
    return (type(g) == "string" and g ~= "") and g or L[q == 4 and "Q_EPIC" or "Q_RARE"]
end

-- The world drops. opts: slot (a key of Data.slots), type (class * 100 + subclass), quality
-- (3 or 4), t0 (only tier 0 pieces), find. Returns the rows (each with its state), the count of
-- each slot before the slot filter, the count of each type before the type filter, the total
-- before the slot filter and the tier 0 pieces among that total, counted as if t0 were on.
-- The last list asked for is kept.
function ns.Drops(opts)
    opts = opts or {}
    local memo = ns.Cached("drops", function() return {} end, "bags", "names")
    local sig = table.concat({ opts.slot or "", opts.type or "", opts.quality or "", opts.t0 and "t0" or "",
                               opts.find or "", ns.db and ns.db.showGone and "g" or "" }, "|")
    if memo.sig == sig then return memo.out, memo.slots, memo.types, memo.total, memo.t0 end
    local out, slots, types, total, t0 = {}, {}, {}, 0, 0
    local words = ns.Words(opts.find)
    for _, d in ipairs(drops()) do
        local fits = (not opts.quality or d.quality == opts.quality) and (not words or ns.HasWords(dropFold(d), words))
            and not ns.Hides(d)
        if fits and d.set and (not opts.type or opts.type == d.type) then t0 = t0 + 1 end
        if fits and (not opts.t0 or d.set) then
            local inSlot = not opts.slot or opts.slot == d.slot
            local inType = not opts.type or opts.type == d.type
            if inType then
                slots[d.slot] = (slots[d.slot] or 0) + 1
                total = total + 1
            end
            if inSlot then types[d.type] = (types[d.type] or 0) + 1 end
            if inSlot and inType then
                d.state = ns.DropState(d)
                out[#out + 1] = d
            end
        end
    end
    memo.sig, memo.out, memo.slots, memo.types, memo.total, memo.t0 = sig, out, slots, types, total, t0
    return out, slots, types, total, t0
end

-- The types a list has, in window order: { { type, count }, ... }.
function ns.DropTypes(types)
    local out, seen = {}, {}
    for _, t in ipairs(ns.TYPE_ORDER) do
        seen[t] = true
        if types[t] then out[#out + 1] = { type = t, count = types[t] } end
    end
    -- a type the table does not know yet still shows, last
    local rest = {}
    for t in pairs(types) do
        if not seen[t] then rest[#rest + 1] = t end
    end
    table.sort(rest)
    for _, t in ipairs(rest) do out[#out + 1] = { type = t, count = types[t] } end
    return out
end

-- How the list of world drops is cut into blocks: by slot while every slot shows (and for a
-- search); one slot by item type; one slot of one type, or a slot whose items are of one type
-- (necks, rings), by level band.
function ns.DropMode(slot, kind, find, rows)
    if (find and find ~= "") or not slot then return "slot" end
    if kind then return "level" end
    local first
    for _, d in ipairs(rows or {}) do
        if first and d.type ~= first then return "type" end
        first = d.type
    end
    return "level"
end
function ns.BandOf(level)
    for _, from in ipairs(ns.LEVEL_BANDS) do
        if level >= from then return from end
    end
    return ns.LEVEL_BANDS[#ns.LEVEL_BANDS]
end
-- The rows in blocks: { { kind (the mode), key, rows, have, from, to (a band's levels) }, ... }
-- in window order. The rows keep their order inside a block.
function ns.DropBlocks(rows, mode)
    local by, order = {}, {}
    if mode == "slot" then
        for _, key in ipairs(ns.Data.slots) do order[#order + 1] = key end
    elseif mode == "type" then
        for _, t in ipairs(ns.TYPE_ORDER) do order[#order + 1] = t end
    else
        for i, from in ipairs(ns.LEVEL_BANDS) do
            order[i] = from
            by[from] = { kind = mode, key = from, rows = {}, have = 0, from = from,
                         to = ns.LEVEL_BANDS[i - 1] and ns.LEVEL_BANDS[i - 1] - 1 or ns.MAX_LEVEL }
        end
    end
    for _, d in ipairs(rows) do
        local key = (mode == "slot" and d.slot) or (mode == "type" and d.type) or ns.BandOf(d.level)
        local b = by[key]
        if not b then
            b = { kind = mode, key = key, rows = {}, have = 0 }
            by[key] = b
            if mode == "type" and not ns.TYPE_ICON[key] then order[#order + 1] = key end
        end
        b.rows[#b.rows + 1] = d
        if d.state == "have" then b.have = b.have + 1 end
    end
    local out = {}
    for _, key in ipairs(order) do
        if by[key] and #by[key].rows > 0 then out[#out + 1] = by[key] end
    end
    return out
end

-- For Reals ---------------------------------------------------------------------------------------
-- What the Undermine Trader sells for Tarnished Undermine Reals (owner's request of 2026-12-01).
-- The bosses of the level 60 dungeons drop the Reals, each boss once a day; the gear is bound
-- when picked up, so the trader is its only source.

-- This character's class id (0 when the game does not tell).
function ns.MyClass()
    local _, token, id = UnitClass("player")
    if type(id) == "number" and ns.CLASS_TOKEN[id] then return id end
    for i, t in pairs(ns.CLASS_TOKEN) do
        if t == token then return i end
    end
    return 0
end
-- A class's name in the client's language: the game's class info, else its list of names.
function ns.PlayerClassName(id)
    local info = C_CreatureInfo and C_CreatureInfo.GetClassInfo and C_CreatureInfo.GetClassInfo(id)
    if info and type(info.className) == "string" and info.className ~= "" then return info.className end
    local token = ns.CLASS_TOKEN[id]
    local names = LOCALIZED_CLASS_NAMES_MALE
    local name = token and names and names[token]
    if type(name) == "string" and name ~= "" then return name end
    return token and (token:sub(1, 1) .. token:sub(2):lower()) or ""
end
function ns.ClassIcon(id)
    local token = ns.CLASS_TOKEN[id]
    return token and ("Interface\\Icons\\ClassIcon_" .. token:sub(1, 1) .. token:sub(2):lower()) or nil
end
-- Is bit (class - 1) set in a class mask. Plain arithmetic: Lua 5.1 has no bit operators.
local function inMask(mask, class)
    return class > 0 and math.floor(mask / 2 ^ (class - 1)) % 2 == 1
end
-- May a class use the item: every class when the item names none.
function ns.RealFits(e, class)
    return e.classes == 0 or inMask(e.classes, class)
end
-- The classes an item is for, by id; empty for every class.
function ns.RealClasses(e)
    local out = {}
    if e.classes > 0 then
        for _, id in ipairs(ns.CLASS_IDS) do
            if inMask(e.classes, id) then out[#out + 1] = id end
        end
    end
    return out
end
-- The Reals the character holds: { have, cap (nil when the game names none), name, icon }.
function ns.Reals()
    local R = ns.Data.real
    local c = ns.Currency(R and R.cur or 0)
    return { have = c.have, cap = c.cap, name = c.name or L.REAL_NAME, icon = c.icon or ns.REAL_ICON }
end
-- Who sells for Reals: the vendor of the first row (one trader today), as ns.Spot gives it.
function ns.RealVendor()
    local first = reals()[1]
    return first and ns.Spot(first.npc) or nil
end

-- An item sold for Reals, for this character: have (in the bags or the bank), class (another
-- class's: the trader sells it, the character cannot wear it), cost (the Reals are short; the
-- second value is how many are missing) or can.
function ns.RealState(e)
    local states = ns.Cached("realStates", function() return {} end, "currency", "bags")
    local s = states[e.item]
    if not s then
        local have = ns.Reals().have
        if itemCount(e.item) > 0 then
            s = { "have" }
        elseif not ns.RealFits(e, ns.MyClass()) then
            s = { "class" }
        elseif e.cost > have then
            s = { "cost", e.cost - have }
        else
            s = { "can" }
        end
        states[e.item] = s
    end
    return s[1], s[2]
end

-- What is sold for Reals. opts: slot (a key of Data.slots), class ("mine": this character's
-- class and what every class can use, the default; 0: every class; a class id: that class's
-- and what every class can use), filter (ns.FILTERS), find. Returns the rows (each with its
-- state), the count of each slot before the slot filter, the count of each class before the
-- class filter ([0]: the items for every class) and the total before the slot filter.
function ns.RealList(opts)
    opts = opts or {}
    local class = opts.class
    if class == nil or class == "mine" then class = ns.MyClass() end
    local words = ns.Words(opts.find)
    local out, slots, classes, total = {}, {}, { [0] = 0 }, 0
    for _, e in ipairs(reals()) do
        local state = ns.RealState(e)
        if passes(state, opts.filter, e) and (not words or ns.HasWords(ns.Fold(ns.ItemName(e.item)), words)) then
            local inSlot = not opts.slot or opts.slot == e.slot
            if inSlot then
                if e.classes == 0 then
                    classes[0] = classes[0] + 1
                else
                    for _, id in ipairs(ns.RealClasses(e)) do classes[id] = (classes[id] or 0) + 1 end
                end
            end
            if class == 0 or ns.RealFits(e, class) then
                slots[e.slot] = (slots[e.slot] or 0) + 1
                total = total + 1
                if inSlot then
                    e.state = state
                    out[#out + 1] = e
                end
            end
        end
    end
    return out, slots, classes, total
end

-- The rows in blocks by slot, in window order: { { key (the slot), rows, have, can, cost (the
-- price when every row of the block costs the same) }, ... }.
function ns.RealBlocks(rows)
    local by, out = {}, {}
    for _, e in ipairs(rows) do
        local b = by[e.slot]
        if not b then
            b = { key = e.slot, rows = {}, have = 0, can = 0, cost = e.cost }
            by[e.slot] = b
        end
        b.rows[#b.rows + 1] = e
        if e.cost ~= b.cost then b.cost = nil end
        if e.state == "have" then b.have = b.have + 1 elseif e.state == "can" then b.can = b.can + 1 end
    end
    for _, key in ipairs(ns.Data.slots) do
        if by[key] then out[#out + 1] = by[key] end
    end
    return out
end

-- The Darkmoon Faire -------------------------------------------------------------------------------
-- What the Darkmoon Faire gives (owner's request of 2026-12-09), in four parts (ns.FAIR_PARTS):
-- `deck` the trinket a deck of eight cards is handed in for, `ticket` what is sold for Darkmoon
-- Prize Tickets, `gold` what its vendors sell for money (and the Jubling's egg), `turnin` the
-- things handed in for tickets, each tier closing at a reputation. Nothing asks for a standing.
-- An entry is shaped like a faction's: { item, part, cost, cur, slot, class, sub, type, quality,
-- ilvl, level, npcs (the same NPC at both sites), npc (at the site chosen), fair = true, mats
-- ({ item, count }: a deck's cards, what a turn-in or a quest takes), and deck, cards, cap, quest
-- (a deck), n, tier, cap, give, quest, ql (a turn-in) }.
ns.FAIR_PARTS = { "deck", "ticket", "gold", "turnin" }
ns.FAIR_ICON = "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01"
-- The faire stands in Elwynn Forest (1) or in Mulgore (2), a month each; the game does not tell
-- an addon which, so the player's pick counts, else the site of the character's side.
function ns.FairSite()
    if ns.fairSite then return ns.fairSite end
    return side() == "H" and 2 or 1
end
ns.fairOf = lazy(function(item)
    local D = ns.Data
    local F = D.fair
    if not F then return nil end
    if not fairRaw then
        fairRaw = {}
        for _, raw in ipairs(F.rows) do fairRaw[raw[1]] = raw end
    end
    local raw = fairRaw[item]
    if not raw then return nil end
    local part = ns.FAIR_PARTS[raw[2]]
    local e = { item = raw[1], part = part, cost = raw[3], cur = raw[3] > 0 and F.cur or 0, slot = D.slots[raw[4]],
                class = raw[5], sub = raw[6], type = raw[5] * 100 + raw[6], quality = raw[7], ilvl = raw[8],
                level = raw[9], npcs = { raw[10], raw[11] }, fair = true, classes = 0,
                kind = (raw[5] == 2 or raw[5] == 4) and "gear" or (raw[5] == 15 and raw[6] == 2 and "pet")
                    or (raw[5] == 1 and "bag") or (raw[5] == 9 and "recipe") or "other",
                spell = 0, line = 0, standing = 0,
                deck = raw.deck, cards = raw.cards, cap = raw.cap, quest = raw.quest, n = raw.n, tier = raw.tier,
                give = raw.give, ql = raw.ql }
    if raw.cards then
        e.mats = {}
        for i, card in ipairs(raw.cards) do e.mats[i] = { card, 1 } end
    elseif part == "turnin" then
        e.mats = { { raw[1], raw.n } }
    else
        e.mats = raw.mats
    end
    e.npc = e.npcs[ns.FairSite()]
    return e
end)
function ns.Fair(item) return item and ns.fairOf[item] or nil end
-- Everything of the faire, in the data's order: part by part.
local function fairs()
    if not fairList then
        fairList = {}
        local F = ns.Data.fair
        for i, raw in ipairs(F and F.rows or {}) do fairList[i] = ns.fairOf[raw[1]] end
    end
    return fairList
end
-- The player says where the faire stands this month: every entry then leads there.
function ns.SetFairSite(i)
    ns.fairSite = (i == 2) and 2 or 1
    for _, e in ipairs(fairs()) do e.npc = e.npcs[ns.fairSite] end
    ns.version = (ns.version or 0) + 1
    if ns.Refresh then ns.Refresh() end
end
-- The two sites: { { map, zone (the client's name, nil when it does not tell), on }, ... }.
function ns.FairSites()
    local F, out = ns.Data.fair, {}
    for i, map in ipairs(F and F.maps or {}) do
        local info = MAP.GetMapInfo and MAP.GetMapInfo(map)
        out[i] = { map = map, zone = info and info.name or nil, on = ns.FairSite() == i }
    end
    return out
end
-- The tickets held: { have, cap, name, icon }.
function ns.FairTickets()
    local F = ns.Data.fair
    local c = ns.Currency(F and F.cur or 0)
    return { have = c.have, cap = c.cap, name = c.name or L.FAIR_TICKETS, icon = c.icon or ns.FAIR_ICON }
end
-- The reputation with the faire, counted from Neutral, and which tier of turn-ins it has open:
-- { earned, reaction, name, met, tier (the lowest tier still open, nil when all closed), tiers }.
function ns.FairRep()
    local F = ns.Data.fair
    local st = ns.Standing(F and F.faction or 0)
    local earned = math.max(0, st.earned or 0)
    local out = { earned = earned, reaction = st.reaction, name = st.name, met = st.met, tiers = F and F.tiers or {} }
    for i, cap in ipairs(out.tiers) do
        if earned < cap then
            out.tier = i
            break
        end
    end
    return out
end
-- How many of a deck's cards the character has (bags and bank), of how many; all of them when
-- the deck itself is there.
function ns.FairCards(e)
    if not e.cards then return 0, 0 end
    if itemCount(e.deck) > 0 then return #e.cards, #e.cards end
    local have = 0
    for _, card in ipairs(e.cards) do
        if itemCount(card) > 0 then have = have + 1 end
    end
    return have, #e.cards
end
-- An entry of the faire for this character, with one more value where it helps:
-- have (in the bags or the bank); for a deck's trinket `can` (the deck or all its cards are
-- there) or `hunt` (the cards had); for the tickets' goods `cost` (the tickets missing) or `can`;
-- for a turn-in `closed` (the reputation passed its tier), `low` (the level it asks for),
-- `can` (the things are in the bags) or `hunt` (how many are there); anything else `can`.
function ns.FairState(e)
    local states = ns.Cached("fairStates", function() return {} end, "currency", "bags", "rep", "level")
    local s = states[e.item]
    if not s then
        if e.part == "turnin" then
            local have = itemCount(e.item)
            if ns.FairRep().earned >= e.cap then
                s = { "closed" }
            elseif (UnitLevel("player") or 0) < (e.ql or 0) then
                s = { "low", e.ql }
            elseif have >= e.n then
                s = { "can" }
            else
                s = { "hunt", have }
            end
        elseif itemCount(e.item) > 0 then
            s = { "have" }
        elseif e.part == "deck" then
            local have, of = ns.FairCards(e)
            s = have >= of and { "can" } or { "hunt", have }
        elseif e.cost > 0 then
            local have = ns.FairTickets().have
            s = e.cost > have and { "cost", e.cost - have } or { "can" }
        else
            s = { "can" }
        end
        states[e.item] = s
    end
    return s[1], s[2]
end
-- What the faire gives. opts: part (a key of ns.FAIR_PARTS), filter, find. Returns the rows
-- (each with its state), the count of each part before the part filter and the total.
function ns.FairList(opts)
    opts = opts or {}
    local words = ns.Words(opts.find)
    local out, parts, total = {}, {}, 0
    for _, e in ipairs(fairs()) do
        local state, arg = ns.FairState(e)
        if passes(state, opts.filter, e) and (not words or ns.HasWords(ns.Fold(ns.ItemName(e.item)), words)) then
            parts[e.part] = (parts[e.part] or 0) + 1
            total = total + 1
            if not opts.part or opts.part == e.part then
                e.state, e.arg = state, arg
                out[#out + 1] = e
            end
        end
    end
    return out, parts, total
end
-- What one ticket of a turn-in costs at the auction (owner's OK of 2026-12-14, after
-- DarkmoonTicketCost): the goods it takes at their auction price, shared over the tickets it
-- gives; nil for anything else, without a price addon or when the goods have no price.
function ns.FairTicketCost(e)
    if not (e and e.part == "turnin" and (e.give or 0) > 0) then return nil end
    local unit = ns.AuctionPrice(e.item)
    if not unit then return nil end
    return math.floor(unit * e.n / e.give + 0.5)
end
-- The cheapest tickets to be had now: the turn-in whose tier is still open, that the level
-- allows, with the lowest price a ticket. Returns the entry and that price, or nil.
function ns.FairCheapest()
    local earned, level = ns.FairRep().earned, UnitLevel("player") or 0
    local best, price
    for _, e in ipairs(fairs()) do
        if e.part == "turnin" and earned < e.cap and level >= (e.ql or 0) then
            local c = ns.FairTicketCost(e)
            if c and (not price or c < price) then best, price = e, c end
        end
    end
    return best, price
end
-- The rows in blocks: a part each, and the turn-ins a block per tier: { { key (the part), tier,
-- rows, have, can, cap, open (a tier the reputation has not passed), give }, ... }. Inside a
-- tier the turn-ins with a price come first, the cheapest ticket first.
function ns.FairBlocks(rows)
    local by, out = {}, {}
    local earned = ns.FairRep().earned
    for _, e in ipairs(rows) do
        local key = e.part .. (e.tier or "")
        local b = by[key]
        if not b then
            b = { key = e.part, tier = e.tier, rows = {}, have = 0, can = 0, cap = e.tier and e.cap or nil,
                  give = e.give }
            if e.tier then b.open = earned < e.cap end
            by[key] = b
            out[#out + 1] = b
        end
        b.rows[#b.rows + 1] = e
        if e.state == "have" then b.have = b.have + 1 elseif e.state == "can" then b.can = b.can + 1 end
    end
    for _, b in ipairs(out) do
        if b.tier then
            local cost, at = {}, {}
            for i, e in ipairs(b.rows) do cost[e], at[e] = ns.FairTicketCost(e), i end
            table.sort(b.rows, function(x, y)
                local a, c = cost[x], cost[y]
                if a and c and a ~= c then return a < c end
                if (a ~= nil) ~= (c ~= nil) then return a ~= nil end
                return at[x] < at[y]
            end)
        end
    end
    return out
end
-- What a deck's missing cards cost at the auction, or the whole deck when that is less or a
-- card has no price; nil without a price.
function ns.FairDeckCost(e)
    if not e.cards or not ns.HasPrices() then return nil end
    local sum, all = 0, true
    for _, card in ipairs(e.cards) do
        if itemCount(card) == 0 then
            local a = ns.AuctionPrice(card)
            if a then sum = sum + a else all = false end
        end
    end
    local deck = ns.AuctionPrice(e.deck)
    if all and (not deck or sum <= deck) then return sum end
    return deck
end

-- PvP ----------------------------------------------------------------------------------------------
-- WoW Forever's Premier PvP gear (owner's request of 2026-12-09): the rare set pieces ask for
-- honor and marks and no rank; a rank opens the seal of a slot, which makes the rare piece the
-- epic one; the weapons ask for rank 14; each rank also opens a reward of its own. The
-- battleground factions live on the same page, beside the gear.

ns.PVP_RANKS = 14
ns.PVP_PARTS = { "set", "weapon", "reward" }
ns.PVP_PART_ICON = { set = TI .. "INV_Chest_Plate03", weapon = TI .. "INV_Sword_39",
                     reward = TI .. "INV_BannerPVP_02" }
ns.HONOR_ICON = TI .. "INV_BannerPVP_02"
-- The rank titles, by side: names of the game, shown in English when the client does not name them.
ns.PVP_TITLES = {
    A = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant",
          "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal",
          "Grand Marshal" },
    H = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard",
          "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
}
ns.PVP_KIND = { m = "mount", g = "gear", o = "other" }

function ns.Side() return side() end

-- The character's PvP rank (0 before the first), or nil when the game does not tell. WoW
-- Forever's ranks are a track that never falls, so the highest rank reached is the rank.
function ns.PvpRank()
    return ns.Cached("pvpRank", function()
        if UnitPVPRank then
            local ok, r = pcall(UnitPVPRank, "player")
            if ok and type(r) == "number" and readable(r) and r >= 0 and r <= 18 then
                return { r >= 5 and r - 4 or 0 }
            end
        end
        if GetPVPLifetimeStats then
            local ok, _, top = pcall(GetPVPLifetimeStats)
            -- only a PvPRanks value (0..18): WoW Forever gave 52 on characters of level 1
            if ok and type(top) == "number" and readable(top) and top >= 0 and top <= 18 then
                return { top >= 5 and top - 4 or 0 }
            end
        end
        return { false }
    end, "currency")[1] or nil
end
-- A rank's title for this character's side: the game's own, else the English one.
function ns.PvpTitle(rank, sd)
    sd = sd or side()
    if rank < 1 then return "" end
    if GetPVPRankInfo then
        local ok, name = pcall(GetPVPRankInfo, rank + 4, sd == "A" and 1 or 0)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return (ns.PVP_TITLES[sd] or ns.PVP_TITLES.H)[rank] or ""
end
-- Honor: { have, cap }; a mark: how many the bags and the bank hold.
function ns.Honor()
    local P = ns.Data.pvp
    local c = ns.Currency(P and P.honor or 0)
    return { have = c.have, cap = c.cap, name = c.name or L.HONOR, icon = c.icon or ns.HONOR_ICON }
end
function ns.Marks(item)
    local memo = ns.Cached("marks", function() return {} end, "bags")
    if memo[item] == nil then memo[item] = itemCount(item) end
    return memo[item]
end

-- Every PvP item, shaped like a faction's entry: { item, pvp = true, role (rare, epic, weapon,
-- reward), side, class (the class of a set piece, 0 for anyone), slot, quality, rank (0: none),
-- honor, mark, marks, copper, npc, set (the index of its set), pair (the other piece of the
-- pair), seal (the seal that makes an epic piece), kind }. Made the first time one is asked for.
local pvpRaw, pvpSets
local function pvpIndex()
    if pvpRaw then return pvpRaw end
    pvpRaw, pvpSets = {}, {}
    local P = ns.Data.pvp
    if not P then return pvpRaw end
    local slots = ns.Data.slots
    local seals = {}
    for _, s in ipairs(P.seals) do seals[s[1]] = { item = s[2], rank = s[3], honor = s[4] } end
    local function add(e)
        e.pvp, e.spell, e.line, e.standing = true, 0, 0, 0
        e.cost, e.cur = e.honor, P.honor
        e.kind = e.kind or "gear"
        pvpRaw[e.item] = pvpRaw[e.item] or e
        return e
    end
    for si, s in ipairs(P.sets) do
        local set = { index = si, side = s[1], class = s[2], rare = s[3], epic = s[4], pieces = {} }
        pvpSets[si] = set
        for _, p in ipairs(s[5]) do
            local slot = slots[p[1]]
            local seal = seals[p[1]]
            local rare = add({ item = p[2], role = "rare", side = s[1], class = s[2], slot = slot, quality = 3,
                               rank = 0, honor = p[4], mark = p[5], marks = p[6], copper = 0, set = si,
                               pair = p[3], npc = P.vendors[s[1]].armor })
            local epic = add({ item = p[3], role = "epic", side = s[1], class = s[2], slot = slot, quality = 4,
                               rank = seal and seal.rank or P.rank, honor = seal and seal.honor or 0, mark = 0,
                               marks = 0, copper = 0, set = si, pair = p[2], seal = seal and seal.item,
                               npc = P.vendors[s[1]].armor })
            set.pieces[#set.pieces + 1] = { rare = rare, epic = epic }
        end
    end
    for _, w in ipairs(P.weapons) do
        add({ item = w[1], role = "weapon", side = w[2], class = 0, slot = slots[w[3]], type = w[4] * 100 + w[5],
              quality = 4, rank = P.rank, honor = w[6], mark = w[7], marks = w[8], copper = 0, ilvl = w[9],
              npc = P.vendors[w[2]:sub(1, 1)].weapon })
    end
    for _, r in ipairs(P.rewards) do
        local sd = r[2]
        local kind = ns.PVP_KIND[r[4]] or "other"
        local v = P.vendors[sd:sub(1, 1)]
        add({ item = r[3], role = "reward", side = sd, class = 0, slot = "misc", quality = 0, rank = r[1],
              honor = r[5], mark = r[6], marks = r[7], copper = r[8], kind = kind,
              npc = kind == "mount" and v.mount or (r[1] == 3 or r[1] == 4) and v.armor or v.acc })
    end
    return pvpRaw
end
function ns.Pvp(item) return item and pvpIndex()[item] or nil end
-- The sets of a side, for the set list: { index, side, class, rare, epic (English names), pieces }.
function ns.PvpSets()
    pvpIndex()
    return pvpSets
end
-- The name of a set: the game's own (through a piece's set id), else the data's English one.
function ns.PvpSetName(set, epic)
    local piece = set.pieces[1]
    local item = piece and (epic and piece.epic.item or piece.rare.item)
    if item and CI.GetItemInfo and GetItemSetInfo then
        local info = { pcall(CI.GetItemInfo, item) }
        local id = info[1] and info[17]
        if type(id) == "number" and id > 0 then
            local ok, name = pcall(GetItemSetInfo, id)
            if ok and type(name) == "string" and name ~= "" then return name end
        end
    end
    return epic and set.epic or set.rare
end
-- Is the item for this character's side.
function ns.PvpMine(e)
    local mine = side()
    return mine == "" or e.side:find(mine, 1, true) ~= nil
end

-- What getting an item still takes from what the character has: { honor, mark, marks, copper,
-- rare (the rare piece to buy first for an epic one) }. An epic piece is its seal, and its rare
-- piece when the bags do not hold it.
function ns.PvpNeeds(e)
    local out = { honor = e.honor, mark = e.mark, marks = e.marks, copper = e.copper }
    if e.role == "epic" then
        local rare = ns.Pvp(e.pair)
        if rare and itemCount(rare.item) == 0 then
            out.rare = rare
            out.honor = out.honor + rare.honor
            out.mark, out.marks = rare.mark, rare.marks
        end
    end
    return out
end

-- An item's state for this character: have (in the bags or the bank; a rare piece also once its
-- epic piece is there), side (the other side's), rank (the rank is not reached: the second value
-- is the rank), cost (honor, marks or money are short: the second value is what is short,
-- { honor, marks, copper }) or can.
function ns.PvpState(e)
    local states = ns.Cached("pvpStates", function() return {} end, "currency", "bags")
    local s = states[e.item]
    if not s then
        local rank = ns.PvpRank() or 0
        if itemCount(e.item) > 0 or (e.role == "rare" and itemCount(e.pair) > 0) then
            s = { "have" }
        elseif not ns.PvpMine(e) then
            s = { "side" }
        elseif e.rank > rank then
            s = { "rank", e.rank }
        else
            local need = ns.PvpNeeds(e)
            local short = { honor = math.max(0, need.honor - ns.Honor().have),
                            marks = need.mark > 0 and math.max(0, need.marks - ns.Marks(need.mark)) or 0,
                            copper = math.max(0, need.copper - ns.Money()), mark = need.mark }
            if short.honor > 0 or short.marks > 0 or short.copper > 0 then s = { "cost", short } else s = { "can" } end
        end
        states[e.item] = s
    end
    return s[1], s[2]
end

-- The PvP gear for the window. opts: part (a key of ns.PVP_PARTS or nil for all), class
-- ("mine", the default, or a class id: the sets of that class; weapons and rank rewards are
-- anyone's), set (a set's index, or nil for every set of the class), rank (only what that rank
-- opens: the epic pieces whose seal it opens, the weapons at 14, its rewards), filter, find.
-- Returns the blocks { key, part, set, rank, rows } in window order (the sets of the class, then
-- the weapons, then the rank rewards by rank), the count of each part before the part filter,
-- and the count of what each rank opens (for the ladder, before the rank filter).
function ns.PvpList(opts)
    opts = opts or {}
    pvpIndex()
    local class = opts.class
    if class == nil or class == "mine" then class = ns.MyClass() end
    local words = ns.Words(opts.find)
    local parts, ranks = {}, {}
    local function keep(e)
        if not ns.PvpMine(e) or ns.Hides(e) then return false end
        local state = ns.PvpState(e)
        if not passes(state, opts.filter, e) then return false end
        if words and not ns.HasWords(ns.Fold(ns.ItemName(e.item)), words) then return false end
        e.state = state
        return true
    end
    local blocks = {}
    local function part(key, e)
        parts[key] = (parts[key] or 0) + 1
        if e.rank > 0 then ranks[e.rank] = (ranks[e.rank] or 0) + 1 end
        return (opts.part == nil or opts.part == key) and (not opts.rank or e.rank == opts.rank)
    end
    for _, set in ipairs(pvpSets) do
        if (set.side == side() or side() == "") and set.class == class and (not opts.set or opts.set == set.index) then
            local rows = {}
            for _, p in ipairs(set.pieces) do
                local r, e = keep(p.rare), keep(p.epic)
                -- a pair stays together: the rare piece and the epic one beside it
                if r or e then
                    local inR = r and part("set", p.rare)
                    local inE = e and part("set", p.epic)
                    if opts.rank then inR = false end
                    if inR or inE then
                        rows[#rows + 1] = inR and p.rare or false
                        rows[#rows + 1] = inE and p.epic or false
                    end
                end
            end
            if rows[1] ~= nil then blocks[#blocks + 1] = { key = "set" .. set.index, part = "set", set = set, rows = rows } end
        end
    end
    local weapons = {}
    for _, w in ipairs(ns.Data.pvp and ns.Data.pvp.weapons or {}) do
        local e = pvpRaw[w[1]]
        if keep(e) and part("weapon", e) then weapons[#weapons + 1] = e end
    end
    if weapons[1] then blocks[#blocks + 1] = { key = "weapon", part = "weapon", rank = ns.Data.pvp.rank, rows = weapons } end
    local byRank = {}
    for _, r in ipairs(ns.Data.pvp and ns.Data.pvp.rewards or {}) do
        local e = pvpRaw[r[3]]
        if keep(e) and part("reward", e) then
            byRank[e.rank] = byRank[e.rank] or {}
            local b = byRank[e.rank]
            b[#b + 1] = e
        end
    end
    for rank = 1, ns.PVP_RANKS do
        if byRank[rank] then blocks[#blocks + 1] = { key = "reward" .. rank, part = "reward", rank = rank, rows = byRank[rank] } end
    end
    return blocks, parts, ranks
end

-- The sets of a class on this character's side, for the set list.
function ns.PvpClassSets(class)
    pvpIndex()
    if class == nil or class == "mine" then class = ns.MyClass() end
    local out = {}
    for _, set in ipairs(pvpSets) do
        if (set.side == side() or side() == "") and set.class == class then out[#out + 1] = set end
    end
    return out
end

-- The ladder: each rank with its title and what it opens ({ rank, title, open (reached), count }).
function ns.PvpLadder(counts)
    local rank = ns.PvpRank() or 0
    local out = {}
    for r = 1, ns.PVP_RANKS do
        out[r] = { rank = r, title = ns.PvpTitle(r), open = r <= rank, here = r == rank, count = counts and counts[r] or 0 }
    end
    return out
end

-- The battleground factions of this character's side, as ns.Factions gives them.
function ns.PvpFactions()
    local out = {}
    for _, f in ipairs(ns.Factions()) do
        if ns.PVP_FACTIONS[f.id] then out[#out + 1] = f end
    end
    return out
end

-- Prices ----------------------------------------------------------------------------------------
-- What a craft costs and what the auction asks (owner's request of 2026-11-29). Prices come only
-- through the skin's reader (S.AuctionPrice), and nothing here shows without a price addon.

function ns.HasPrices()
    local S = ns.Skin
    return (S and S.HasPrices and S.HasPrices()) and true or false
end
local function auction(id)
    local S = ns.Skin
    if not (id and id > 0 and S and S.AuctionPrice) then return nil end
    local price = S.AuctionPrice(id)
    return (type(price) == "number" and price > 0) and price or nil
end
ns.AuctionPrice = auction
-- What a vendor asks for a trade supply (Data.vend): four times what he pays for it.
local function vendorBuy(id)
    if not (ns.Data.vend and ns.Data.vend[id]) then return nil end
    local f = CI.GetItemInfo or GetItemInfo
    if not f then return nil end
    local sell = select(11, f(id))
    return (type(sell) == "number" and sell > 0) and sell * 4 or nil
end
-- One reagent's price in copper and where it is from ("vendor" or "auction"); nil without one.
function ns.ReagentPrice(id)
    local v = vendorBuy(id)
    if v then return v, "vendor" end
    local a = auction(id)
    if a then return a, "auction" end
    return nil
end
-- What one craft of a recipe costs in reagents: { total, priced, missing, rows = { { id, n,
-- unit, how } } }. `missing` counts the reagents nobody has a price for, which the total leaves
-- out. nil without a price addon or for a recipe without reagents.
function ns.CraftCost(r)
    if not (r and r.reagents and r.reagents[1]) or not ns.HasPrices() then return nil end
    local out = { total = 0, priced = 0, missing = 0, rows = {} }
    for i, m in ipairs(r.reagents) do
        local unit, how = ns.ReagentPrice(m[1])
        out.rows[i] = { id = m[1], n = m[2], unit = unit, how = how }
        if unit then
            out.total = out.total + unit * m[2]
            out.priced = out.priced + 1
        else
            out.missing = out.missing + 1
        end
    end
    return out
end
-- What the auction asks for the thing itself: `item` the made item (or the reputation item),
-- `recipe` the pattern that teaches it. nil when the auction has neither, or without a price addon.
function ns.AuctionOf(x)
    -- what is sold for Reals is bound when picked up: the auction never has it
    if not x or x.real or not ns.HasPrices() then return nil end
    local out = {}
    if x.reagents then
        out.item = auction(x.item)
        if x.kind ~= "trainer" and x.kind ~= "starter" and type(x.ref) == "number" then out.recipe = auction(x.ref) end
    elseif x.spell > 0 then
        -- a pattern a faction sells: the pattern, and what its recipe makes
        local r = ns.bySpell[x.spell]
        out.recipe = auction(x.item)
        out.item = r and auction(r.item) or nil
    else
        out.item = auction(x.item)
    end
    if not (out.item or out.recipe) then return nil end
    return out
end

-- Places ----------------------------------------------------------------------------------------

-- Where an NPC of the data stands: { who, map (a uiMapID) or zone (an area's name), x, y }.
function ns.Spot(key)
    local n = key and ns.Data.npc[key]
    if not n then return nil end
    local spot = { who = n[1], x = n[3], y = n[4] }
    if n[2] > 0 then
        spot.map = n[2]
        local info = MAP.GetMapInfo and MAP.GetMapInfo(n[2])
        spot.zone = info and info.name or nil
    else
        local name = MAP.GetAreaInfo and MAP.GetAreaInfo(-n[2])
        spot.zone = (type(name) == "string" and name ~= "") and name or nil
    end
    return spot
end

-- Opens the world map, out of combat only, through the game's own event (an addon's own
-- OpenWorldMap taints the map's pins).
function ns.OpenMap(id)
    if not id or (InCombatLockdown and InCombatLockdown()) then return false end
    if MAP.OpenWorldMap then
        MAP.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    else
        return false
    end
    if ns.BehindMap then ns.BehindMap() end
    return true
end

local KALIMDOR, EASTERN, COSMIC = 1414, 1415, 946
local mapOfZone
function ns.SetPin(spot, open)
    if not (spot and MAP.SetUserWaypoint and UiMapPoint) then return false end
    local id = spot.map
    if not id and spot.zone and MAP.GetMapChildrenInfo then
        if not mapOfZone then
            mapOfZone = {}
            for _, c in ipairs({ KALIMDOR, EASTERN, COSMIC }) do
                for _, m in ipairs(MAP.GetMapChildrenInfo(c, nil, true) or {}) do
                    if m.name and not mapOfZone[m.name] then mapOfZone[m.name] = m.mapID end
                end
            end
        end
        id = mapOfZone[spot.zone]
    end
    if not id then return false end
    MAP.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, spot.x / 100, spot.y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    -- one TomTom waypoint of ours at a time: the one before goes, so its map never fills up
    if ns.tomtom and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtom) end
    ns.tomtom = nil
    if TomTom and TomTom.AddWaypoint then
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, id, spot.x / 100, spot.y / 100,
            { title = spot.who, from = "Gulli-Treasury" })
        if ok then ns.tomtom = uid end
    end
    if open then ns.OpenMap(id) end
    return true
end

function ns.WowheadURL(kind, id)
    return "https://www.wowhead.com/forever/" .. kind .. "=" .. id
end

-- The wish list ---------------------------------------------------------------------------------
-- A wish is a recipe ("s<spell>") or an item ("i<item>": what a faction sells, what is sold for
-- Reals, or a world drop);
-- a pattern a faction sells is the wish of its recipe, so it is one wish from either page.
-- A wish keeps the time it was made; a wish made for something the character had already is
-- kept as a negative time and stays under "You have it". Any other wish leaves the list on its
-- own once the character has it (owner's request of 2026-12-02): an item in the bags or the
-- bank, a recipe learned. A recipe whose pattern is in the bags waits as "learn" until then.

function ns.WishKey(x)
    if x.spell and x.spell > 0 then return "s" .. x.spell end
    return "i" .. x.item
end
function ns.Wished(x) return ns.cdb ~= nil and ns.cdb.want[ns.WishKey(x)] ~= nil end

-- The item that teaches a recipe, when one does (a pattern a vendor, a faction or a drop gives).
function ns.PatternOf(r)
    if r.kind == "trainer" or r.kind == "starter" then return nil end
    return (type(r.ref) == "number" and r.ref > 0) and r.ref or nil
end

-- A wish as the list shows it: { recipe or entry, state, arg, arg2, name, key }, nil for a key
-- the data no longer has.
function ns.WishOf(key)
    local kind, id = key:match("^(%a)(%d+)$")
    id = tonumber(id)
    local w
    if kind == "s" and ns.bySpell[id] then
        local r = ns.bySpell[id]
        local state, arg, arg2 = ns.RecipeState(r)
        local pattern = ns.PatternOf(r)
        if not ns.GOT[state] and state ~= "noprof" and pattern and itemCount(pattern) > 0 then state = "learn" end
        w = { recipe = r, state = state, arg = arg, arg2 = arg2, name = ns.RecipeName(r), key = key }
    elseif kind == "i" and ns.Entry(id) then
        local e = ns.Entry(id)
        w = { entry = e, state = ns.RepState(e), name = ns.ItemName(id), key = key }
    elseif kind == "i" and ns.Pvp(id) then
        local e = ns.Pvp(id)
        local state, arg = ns.PvpState(e)
        w = { entry = e, state = state, arg = arg, name = ns.ItemName(id), key = key }
    elseif kind == "i" and ns.Real(id) then
        local e = ns.Real(id)
        local state, short = ns.RealState(e)
        w = { entry = e, state = state, arg = short, name = ns.ItemName(id), key = key }
    elseif kind == "i" and ns.Fair(id) then
        local e = ns.Fair(id)
        local state, arg = ns.FairState(e)
        w = { entry = e, state = state, arg = arg, name = ns.ItemName(id), key = key }
    elseif kind == "i" and ns.Drop(id) then
        local d = ns.Drop(id)
        w = { entry = d, state = ns.DropState(d), name = ns.ItemName(id), key = key }
    end
    return w
end

function ns.SetWish(x, on)
    local key = ns.WishKey(x)
    if on and not ns.cdb.want[key] then
        local w = ns.WishOf(key)
        -- something the character has already stays on the list: it never leaves by itself
        ns.cdb.want[key] = (w and (ns.GOT[w.state] or w.state == "learn")) and -time() or time()
    elseif not on then
        ns.cdb.want[key] = nil
    end
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

-- Takes the wishes the character has by now off the list, with one chat line each.
local function prune(got)
    for _, w in ipairs(got) do
        ns.cdb.want[w.key] = nil
        print(L.CHAT_GOT:format(w.name))
        if GulliToolkit and GulliToolkit.Notify then pcall(GulliToolkit.Notify, "Treasury", L.CHAT_GOT_FEED:format(w.name)) end
    end
    if got[1] then ns.Invalidate() end
end

ns.WISH_GROUPS = { "can", "grow", "hunt", "got" }
local WISH_GROUP = { can = "can", learn = "can", skill = "grow", rep = "grow", noprof = "grow", cost = "grow",
                     alt = "grow", hunt = "hunt", sold = "hunt", class = "hunt", known = "got", have = "got",
                     rank = "grow", side = "hunt", closed = "hunt", low = "grow",
                     questdone = "hunt" }

-- The wishes page by page (owner's request of 2026-12-09): a `head` per section of
-- ns.WISH_SECTIONS that has wishes, and under it its wishes by what stands in the way (the
-- order of ns.WISH_GROUPS: what can be taken now, what waits for skill, reputation, a rank or
-- a currency, what must be found, what the character had when it was wished), then by name.
-- Each wish has `section` and `group`. Returns the list, the counts by group, the total and the
-- counts by section. A wish the character got since leaves the list here.
-- Each page has its own wish list (owner's request of 2026-12-09): with `only`, a section, the
-- list, the counts by group and the total are that section's alone; the counts by section and
-- the fifth value, the number of all wishes, stay whole.
ns.WISH_SECTIONS = { "prof", "rep", "real", "world", "pvp", "fair" }
function ns.WishSection(w)
    if w.recipe then return "prof" end
    local e = w.entry
    if e.pvp or (e.faction and ns.PVP_FACTIONS[e.faction]) then return "pvp" end
    if e.real then return "real" end
    if e.fair then return "fair" end
    if e.world then return "world" end
    return "rep"
end
function ns.Wishes(only)
    local by, counts, got, sections = {}, {}, {}, {}
    local all = 0
    local rank = {}
    for i, g in ipairs(ns.WISH_GROUPS) do rank[g] = i end
    for key, at in pairs(ns.cdb and ns.cdb.want or {}) do
        local w = ns.WishOf(key)
        -- a recipe whose pattern is in the bags is bought: it leaves the list too
        if w and (ns.GOT[w.state] or w.state == "learn") and at >= 0 then
            got[#got + 1] = w
        elseif w then
            local g, sec = WISH_GROUP[w.state] or "hunt", ns.WishSection(w)
            w.group, w.section = g, sec
            all = all + 1
            sections[sec] = (sections[sec] or 0) + 1
            if not only or only == sec then
                by[sec] = by[sec] or {}
                by[sec][#by[sec] + 1] = w
                counts[g] = (counts[g] or 0) + 1
            end
        end
    end
    table.sort(got, function(a, b) return a.name < b.name end)
    prune(got)
    local out, total = {}, 0
    for _, sec in ipairs(ns.WISH_SECTIONS) do
        if by[sec] then
            table.sort(by[sec], function(a, b)
                if a.group ~= b.group then return rank[a.group] < rank[b.group] end
                if a.name ~= b.name then return a.name < b.name end
                return a.key < b.key
            end)
            out[#out + 1] = { head = sec, count = #by[sec] }
            for _, w in ipairs(by[sec]) do out[#out + 1] = w end
            total = total + #by[sec]
        end
    end
    return out, counts, total, sections, all
end

-- What a wish still costs: cost, cur (a currency's id, 0 for money) and where the price is from
-- ("data": the trainer's or the faction's price, "seen": what its vendor asked, "auction"), or
-- nil when there is nothing to pay (it is got, its pattern is in the bags) or nobody knows.
function ns.WishCost(w)
    if ns.GOT[w.state] or w.state == "learn" then return nil end
    local r, e = w.recipe, w.entry
    if r and r.kind == "trainer" then
        if type(r.ref) == "number" and r.ref > 0 then return r.ref, 0, "data" end
        return nil
    end
    if r and r.kind == "starter" then return nil end
    if e and e.pvp then
        local need = ns.PvpNeeds(e)
        if need.honor > 0 then return need.honor, e.cur, "data" end
        if need.copper > 0 then return need.copper, 0, "data" end
        return nil
    end
    if r then e = ns.RecipeRep(r) end
    if e and e.cur and e.cur > 0 and (e.cost or 0) > 0 then return e.cost, e.cur, "data" end
    if e and e.fair and e.cards then
        local a = ns.FairDeckCost(e)
        if a and a > 0 then return a, 0, "auction" end
        return nil
    end
    -- a turn-in is no thing to buy
    if e and e.fair and e.part == "turnin" then return nil end
    local item = r and ns.PatternOf(r) or (e and e.item)
    if not item then return nil end
    local seen = ns.db and ns.db.seen and ns.db.seen[item]
    if seen and seen[1] > 0 then return seen[1], 0, "seen" end
    -- what is sold for Reals is bound: the auction never has it
    if not (e and e.real) then
        local a = ns.AuctionPrice(item)
        if a then return a, 0, "auction" end
    end
    return nil
end

local money = ns.Game.PlayerMoney
ns.Money = money

-- The whole wish list's price, one row per currency, money first: { cur, need, have, short,
-- n (wishes in it), auction (how many of them by the auction's price) }; and how many wishes
-- still to pay have no price yet.
function ns.WishTotals(list)
    list = list or ns.Wishes()
    local by, unpriced = {}, 0
    for _, w in ipairs(list) do
        if not w.head and not ns.GOT[w.state] and w.state ~= "learn" then
            local cost, cur, how = ns.WishCost(w)
            local function count(key, amount, kind)
                local t = by[key]
                if not t then
                    t = { cur = key, need = 0, n = 0, auction = 0 }
                    by[key] = t
                end
                t.need, t.n = t.need + amount, t.n + 1
                if kind == "auction" then t.auction = t.auction + 1 end
            end
            if cost then
                count(cur, cost, how)
                -- a PvP piece also asks for marks of honor and money beside its honor
                if w.entry and w.entry.pvp then
                    local need = ns.PvpNeeds(w.entry)
                    if need.marks > 0 then count(-need.mark, need.marks) end
                    if need.copper > 0 and cur ~= 0 then count(0, need.copper) end
                end
            else
                unpriced = unpriced + 1
            end
        end
    end
    local rows = {}
    for cur, t in pairs(by) do
        -- a negative key is an item (a mark of honor), counted in the bags and the bank
        t.have = (cur == 0 and money()) or (cur < 0 and ns.Marks(-cur)) or ns.Currency(cur).have
        t.short = math.max(0, t.need - t.have)
        rows[#rows + 1] = t
    end
    table.sort(rows, function(a, b)
        if (a.cur == 0) ~= (b.cur == 0) then return a.cur == 0 end
        if (a.cur > 0) ~= (b.cur > 0) then return a.cur > 0 end
        return math.abs(a.cur) < math.abs(b.cur)
    end)
    return rows, unpriced
end

-- The vendor -------------------------------------------------------------------------------------
-- At an open vendor, the wishes he sells can be bought from the wish list: a click on Buy (or
-- Buy all here) buys them from him. It buys only inside that click, never on its own.

local function merchantCount() return (GetMerchantNumItems and GetMerchantNumItems()) or 0 end
-- id, price (copper), purchasable, extended cost (a currency or items)
local function merchantItem(i)
    local id = GetMerchantItemID and GetMerchantItemID(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, t = pcall(C_MerchantFrame.GetItemInfo, i)
        if not (ok and type(t) == "table") then return id end
        return id, t.price or 0, t.isPurchasable ~= false, t.hasExtendedCost == true,
               type(t.numAvailable) == "number" and t.numAvailable >= 0
    elseif GetMerchantItemInfo then
        local _, _, price, _, avail, _, _, extended = GetMerchantItemInfo(i)
        return id, price or 0, true, extended == true, type(avail) == "number" and avail >= 0
    end
    return id
end

-- The wishes the open vendor sells: { index, item, key, wish, price (copper), extended }.
-- A price he asks in money is noted (db.seen), so the wish list counts it afterwards.
function ns.MerchantOffers()
    if not (ns.merchant and ns.cdb and next(ns.cdb.want)) then return {} end
    local want = {}
    for key, at in pairs(ns.cdb.want) do
        local kind, id = key:match("^(%a)(%d+)$")
        id = tonumber(id)
        local item = (kind == "i" and id) or (kind == "s" and ns.bySpell[id] and ns.PatternOf(ns.bySpell[id]))
        if item then want[item] = key end
    end
    local out = {}
    for i = 1, merchantCount() do
        local id, price, can, extended = merchantItem(i)
        local key = id and want[id]
        if key and can then
            local w = ns.WishOf(key)
            if w and not ns.GOT[w.state] and w.state ~= "learn" then
                if price and price > 0 and not extended then ns.db.seen[id] = { price, time() } end
                out[#out + 1] = { index = i, item = id, key = key, wish = w, price = price or 0, extended = extended }
            end
        end
    end
    return out
end
-- Who of the account can learn a recipe now and does not know it yet: "me", or the name and
-- class of another character (one whose recipes of that profession the game told once), or nil.
function ns.LearnerOf(r)
    if ns.Hides(r) then return nil end
    local state = ns.RecipeState(r)
    if state == "can" then return "me" end
    local mine = ns.CharKey()
    for key, c in pairs(ns.db and ns.db.chars or {}) do
        if key ~= mine and not key:match("%-$") and type(c.skills) == "table"
           and (c.skills[r.line] or 0) >= r.learn and not (c.known and c.known[r.spell])
           and ns.ReadLine(c, r.line) then
            return c.name or key, c.class
        end
    end
end

-- The recipes the open vendor sells that this character or another one can learn now and does
-- not know (a wish is the wish list's offer, not one of these): { index, item, recipe, who,
-- class, mine, wish, price, extended, limited }, this character's first.
function ns.VendorRecipes()
    if not (ns.merchant and ns.db and ns.db.vendorRecipes) then return {} end
    local out = {}
    for i = 1, merchantCount() do
        local id, price, can, extended, limited = merchantItem(i)
        local r = can and id and ns.RecipeOfPattern(id)
        if r and not (ns.cdb and ns.cdb.want[ns.WishKey(r)]) and itemCount(id) == 0 then
            local who, class = ns.LearnerOf(r)
            if who then
                local name = ns.RecipeName(r)
                out[#out + 1] = { index = i, item = id, recipe = r, who = who, class = class, mine = who == "me",
                                  wish = { recipe = r, name = name }, price = price or 0, extended = extended,
                                  limited = limited }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        return a.index < b.index
    end)
    return out
end
-- Buys every recipe of the open vendor this character can learn, and every wish he sells.
-- Only from a click. Returns how many.
function ns.BuyAllHere()
    local spent = {}
    local n = ns.BuyAllWishes(spent)
    for _, o in ipairs(ns.VendorRecipes()) do
        if o.mine and ns.BuyOffer(o, spent) then n = n + 1 end
    end
    return n
end

-- The offer of a wish at the open vendor, or nil.
function ns.OfferOf(key)
    for _, o in ipairs(ns.MerchantOffers()) do
        if o.key == key then return o end
    end
end

-- What an offer takes: 0 -> copper, a currency id -> how many, minus an item id -> how many (the
-- marks of a PvP piece). Every part of a price joins here, so the check and Buy all count alike.
local function priceOf(o)
    local out = { [0] = o.price }
    local e = o.wish.entry or (o.wish.recipe and ns.RecipeRep(o.wish.recipe))
    if o.extended and e then
        if (e.cur or 0) > 0 then out[e.cur] = e.cost or 0 end
        if (e.mark or 0) > 0 then out[-e.mark] = e.marks or 0 end
    end
    return out
end
-- Can the character pay for it now, with what this click has spent already.
local function affords(price, spent)
    for cur, n in pairs(price) do
        local have = (cur == 0 and money()) or (cur < 0 and ns.Marks(-cur)) or ns.Currency(cur).have
        if n > have - (spent[cur] or 0) then return false end
    end
    return true
end
-- The bags answer a moment after a purchase: until then the same item is not bought again.
ns.BUY_WAIT = 5
local askedFor = {}   -- item -> when it was asked for

-- Buys one offer at the open vendor. Only from a click. Returns true when it was asked for.
function ns.BuyOffer(o, spent)
    spent = spent or {}
    if not (o and ns.merchant and BuyMerchantItem) then return false end
    -- the vendor's list may have moved since
    if GetMerchantItemID and GetMerchantItemID(o.index) ~= o.item then return false end
    local asked = askedFor[o.item]
    if asked and now() - asked < ns.BUY_WAIT then return false end
    local price = priceOf(o)
    if not affords(price, spent) then
        print(L.CHAT_NO_MONEY:format(o.wish.name))
        return false
    end
    BuyMerchantItem(o.index, 1)
    askedFor[o.item] = now()
    for cur, n in pairs(price) do spent[cur] = (spent[cur] or 0) + n end
    print(L.CHAT_BOUGHT:format(o.wish.name))
    return true
end
function ns.BuyWish(key) return ns.BuyOffer(ns.OfferOf(key)) end
-- Buys every wish the open vendor sells that the character can pay for. Returns how many.
function ns.BuyAllWishes(spent)
    local n = 0
    spent = spent or {}
    for _, o in ipairs(ns.MerchantOffers()) do
        if ns.BuyOffer(o, spent) then n = n + 1 end
    end
    return n
end

local function closeOffer()
    if ns.offerToast and ns.offerToast:IsShown() then ns.offerToast:Dismiss() end
    ns.offerToast = nil
end
-- At a vendor who sells wishes or recipes for the account: one notice with Buy all. A recipe is
-- told once a session, so a second visit to the same vendor stays quiet.
ns.toldRecipes = {}
function ns.OnMerchant()
    ns.merchant = true
    local offers = ns.MerchantOffers()
    local recipes, fresh = ns.VendorRecipes(), false
    for _, o in ipairs(recipes) do
        if not ns.toldRecipes[o.item] then fresh = true end
        ns.toldRecipes[o.item] = true
    end
    if ns.Shown and ns.Shown() and ns.Refresh then ns.Refresh() end
    local S = ns.Skin
    if not ((offers[1] or fresh) and S and S.Toast) then return end
    local names, mine = {}, #offers
    local function add(text)
        if #names == 3 then names[4] = "..." elseif #names < 3 then names[#names + 1] = text end
    end
    for _, o in ipairs(offers) do add(o.wish.name) end
    for _, o in ipairs(recipes) do
        local text = o.mine and o.wish.name or L.RECIPE_FOR:format(o.wish.name, o.who)
        if o.limited then text = text .. " (" .. L.LIMITED .. ")" end
        add(text)
        if o.mine then mine = mine + 1 end
    end
    local title = offers[1] and L.TOAST_VENDOR:format(#offers) or L.TOAST_RECIPES:format(#recipes)
    local buttons = {}
    if mine > 0 then
        buttons[1] = { text = L.BUY_ALL_SHORT, primary = true, onClick = function() ns.BuyAllHere() end }
    end
    closeOffer()
    ns.offerToast = S.Toast({
        key = "vendor", icon = ns.ICON, title = title, text = table.concat(names, ", "), buttons = buttons,
    })
end
function ns.OnMerchantClosed()
    ns.merchant = nil
    askedFor = {}
    closeOffer()
    if ns.Shown and ns.Shown() and ns.Refresh then ns.Refresh() end
end

-- The hub's home line: what of the wish list can be taken now.
function ns.Summary()
    if not ns.cdb or not next(ns.cdb.want) then return nil end
    local _, counts, total = ns.Wishes()
    local can = counts.can or 0
    if can > 0 then
        return L.SUM_CAN:format(can), ns.ICON, { tone = "good", value = tostring(can), label = L.SUM_CAN_LABEL }
    end
    local left = total - (counts.got or 0)
    if left <= 0 then return nil end
    return L.SUM_WANT:format(left), ns.ICON, { quiet = true }
end

function ns.SetPref(key, value)
    ns.db[key] = value
    if key == "showGone" then ns.Invalidate() end
    if ns.Refresh then ns.Refresh() end
end

function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.cdb.want = {}
    ns.db.fav = nil
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

function ns.Slash(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "reset" then
        ns.Reset()
        print(L.CHAT_RESET)
        return
    end
    ns.Toggle()
    if ns.ShowPage and ns.PAGES and (ns.PAGES[msg] or msg == "wish" or msg == "want") then ns.ShowPage(msg) end
end

-- Events ----------------------------------------------------------------------------------------

-- What each event changes (ns.TOPICS). Events come in bursts: one redraw, a moment after the
-- last one, and only while the window shows; a closed window reads again when it opens.
local TOPIC = { SKILL_LINES_CHANGED = "skills", NEW_RECIPE_LEARNED = "skills", TRADE_SKILL_LIST_UPDATE = "skills",
                LEARNED_SPELL_IN_SKILL_LINE = "skills", PLAYER_LEVEL_UP = "level",
                BAG_UPDATE_DELAYED = "bags", QUEST_TURNED_IN = "quests", GET_ITEM_INFO_RECEIVED = "names" }
local UNSURE = { UPDATE_FACTION = "rep", CURRENCY_DISPLAY_UPDATE = "currency" }
local function later(event)
    if UNSURE[event] then
        ns.unsure = ns.unsure or {}
        ns.unsure[UNSURE[event]] = true
    else
        ns.Invalidate(TOPIC[event])
        if event == "BAG_UPDATE_DELAYED" then ns.QuestBags() end
        ns.redraw = true
    end
    if not (ns.Shown and ns.Shown()) then
        ns.redraw = nil
        return
    end
    if ns.pending then return end
    ns.pending = true
    C_Timer.After(0.5, function()
        ns.pending = nil
        -- a reputation or a currency we do not show moved: nothing to draw
        local moved = ns.Settle()
        if not (moved or ns.redraw) then return end
        ns.redraw = nil
        if ns.Refresh then ns.Refresh() end
    end)
end
ns.Later = later

local EVENTS = { "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_LIST_UPDATE",
                 "UPDATE_FACTION", "CURRENCY_DISPLAY_UPDATE", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED",
                 "MERCHANT_SHOW", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP", "QUEST_TURNED_IN" }

-- A wish the character got (a pattern bought, a recipe learned, an item looted) leaves the list
-- at once, also while the window is closed; at a vendor his offers follow. Nothing to do without
-- wishes.
local WISH_EVENTS = { NEW_RECIPE_LEARNED = true, LEARNED_SPELL_IN_SKILL_LINE = true, BAG_UPDATE_DELAYED = true }
function ns.CheckWishes()
    if not (ns.cdb and next(ns.cdb.want)) then return end
    local before = 0
    for _ in pairs(ns.cdb.want) do before = before + 1 end
    ns.Wishes()
    local after = 0
    for _ in pairs(ns.cdb.want) do after = after + 1 end
    if after < before and ns.merchant then
        if next(ns.cdb.want) then ns.OnMerchant() elseif ns.offerToast then ns.OnMerchantClosed(); ns.merchant = true end
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliTreasuryDB) ~= "table" then GulliTreasuryDB = {} end
        if type(GulliTreasuryCharDB) ~= "table" then GulliTreasuryCharDB = {} end
        ns.db, ns.cdb = GulliTreasuryDB, GulliTreasuryCharDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        ns.MendData(ns.db, ns.cdb)
        for _, e in ipairs(EVENTS) do
            local ok = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
            if ok then pcall(self.RegisterEvent, self, e) end
        end
        -- the vendor's Buy buttons go when he closes, also when the player walks away
        if ns.Skin and ns.Skin.ClosesWith then ns.Skin.ClosesWith("merchant", function() ns.OnMerchantClosed() end) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.MergeRealmless()
        later()
    elseif event == "MERCHANT_SHOW" then
        ns.merchant = true
        if next(ns.cdb.want) or ns.db.vendorRecipes then ns.OnMerchant() end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if ns.OnItemInfo(a1, a2) then later(event) end
    else
        -- the recipe the game names is known from now on, whatever the profession list says
        if event == "NEW_RECIPE_LEARNED" and type(a1) == "number" then
            local me = ns.Me()
            if me then me.known[a1] = true end
        end
        if event == "QUEST_TURNED_IN" and ns.Game.Readable(a1) and type(a1) == "number" then ns.turnedIn[a1] = true end
        later(event)
        if WISH_EVENTS[event] then ns.CheckWishes() end
    end
end)

SLASH_GULLITREASURY1 = "/gtr"
SLASH_GULLITREASURY2 = "/treasury"
SlashCmdList.GULLITREASURY = function(msg) ns.Slash(msg) end

function GulliTreasury_Toggle() ns.Toggle() end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliTreasuryDB", keys = ns.DEFAULTS, also = { "fav" } } } end,
        key = "Treasury",
        icon = ns.ICON,
        slash = "/gtr",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        reset = function() ns.Reset() end,
    })
end
