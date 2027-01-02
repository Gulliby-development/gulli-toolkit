-- My BiS List: the best gear for each class, spec and level from the lists of wowtbc.gg, against
-- what the character wears and carries. It only reads the game; it never equips or buys anything.

local ADDON, ns = ...

-- The separator between parts of a line: a dot texture (S.DOT), since the game's fonts lack "·".
function ns.Dot() return ns.Skin and ns.Skin.DOT or ", " end
local L = ns.L
local D = ns.Data

-- ench: the best enchant in item tooltips; enchMine: the player's own enchant picks there (else the
-- site list's); both: notices count the items of both versions of an own list.
ns.DEFAULTS = { tooltip = true, notify = true, real = false, drop = true, dropTop = false,
                ench = true, enchMine = true, both = true }
ns.ICON = "Interface\\AddOns\\Gulli-MyBisList\\icon"
ns.OPT_ICON = {
    tooltip = "Interface\\Icons\\INV_Misc_Note_01", notify = "Interface\\Icons\\INV_Misc_Bell_01",
    real = "Interface\\Icons\\INV_Misc_Coin_02", drop = "Interface\\Icons\\INV_Box_02",
    dropTop = "Interface\\Icons\\INV_Box_01", ench = "Interface\\Icons\\Trade_Engraving",
    enchMine = "Interface\\Icons\\INV_Enchant_EssenceMagicLarge", both = "Interface\\Icons\\INV_Misc_Note_05",
}
ns.TOP = 3              -- a bag item this high on the list is worth a notice
-- The game's inventory slot of each list slot.
ns.INV = { head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7,
           feet = 8, finger1 = 11, finger2 = 12, trinket1 = 13, trinket2 = 14, main = 16, off = 17, ranged = 18 }
-- Two slots that take the same items: what is worn goes where it ranks best.
ns.PAIR = { finger1 = "finger2", trinket1 = "trinket2" }
local PAIR_BACK = { finger2 = "finger1", trinket2 = "trinket1" }
-- The talent tabs of each class, in the game's order, as our spec keys.
ns.TABS = {
    WARRIOR = { "WARRIOR_ARMS", "WARRIOR_FURY", "WARRIOR_PROTECTION" },
    PALADIN = { "PALADIN_HOLY", "PALADIN_PROTECTION", "PALADIN_RETRIBUTION" },
    HUNTER = { "HUNTER_BEASTMASTERY", "HUNTER_MARKSMANSHIP", "HUNTER_SURVIVAL" },
    ROGUE = { "ROGUE_ASSASSINATION", "ROGUE_COMBAT", "ROGUE_SUBTLETY" },
    PRIEST = { "PRIEST_DISCIPLINE", "PRIEST_HOLY", "PRIEST_SHADOW" },
    SHAMAN = { "SHAMAN_ELEMENTAL", "SHAMAN_ENHANCEMENT", "SHAMAN_RESTORATION" },
    MAGE = { "MAGE_ARCANE", "MAGE_FIRE", "MAGE_FROST" },
    WARLOCK = { "WARLOCK_AFFLICTION", "WARLOCK_DEMONOLOGY", "WARLOCK_DESTRUCTION" },
    DRUID = { "DRUID_BALANCE", "DRUID_FERALDPS", "DRUID_RESTORATION" },
}
-- The retail specialization ids, when the client has them.
ns.SPEC_ID = {
    [71] = "WARRIOR_ARMS", [72] = "WARRIOR_FURY", [73] = "WARRIOR_PROTECTION", [65] = "PALADIN_HOLY",
    [66] = "PALADIN_PROTECTION", [70] = "PALADIN_RETRIBUTION", [253] = "HUNTER_BEASTMASTERY",
    [254] = "HUNTER_MARKSMANSHIP", [255] = "HUNTER_SURVIVAL", [259] = "ROGUE_ASSASSINATION",
    [260] = "ROGUE_COMBAT", [261] = "ROGUE_SUBTLETY", [256] = "PRIEST_DISCIPLINE", [257] = "PRIEST_HOLY",
    [258] = "PRIEST_SHADOW", [262] = "SHAMAN_ELEMENTAL", [263] = "SHAMAN_ENHANCEMENT",
    [264] = "SHAMAN_RESTORATION", [62] = "MAGE_ARCANE", [63] = "MAGE_FIRE", [64] = "MAGE_FROST",
    [265] = "WARLOCK_AFFLICTION", [266] = "WARLOCK_DEMONOLOGY", [267] = "WARLOCK_DESTRUCTION",
    [102] = "DRUID_BALANCE", [103] = "DRUID_FERALDPS", [104] = "DRUID_FERALTANK", [105] = "DRUID_RESTORATION",
}
-- Each spec's own icon (the game's talent tree icons), on the spec button and in its picker.
ns.SPEC_ICON = {
    WARRIOR_ARMS = "Ability_Warrior_SavageBlow", WARRIOR_FURY = "Ability_Warrior_InnerRage",
    WARRIOR_PROTECTION = "Ability_Warrior_DefensiveStance", PALADIN_HOLY = "Spell_Holy_HolyBolt",
    PALADIN_PROTECTION = "Spell_Holy_DevotionAura", PALADIN_RETRIBUTION = "Spell_Holy_AuraOfLight",
    HUNTER_BEASTMASTERY = "Ability_Hunter_BeastTaming", HUNTER_MARKSMANSHIP = "Ability_Marksmanship",
    HUNTER_SURVIVAL = "Ability_Hunter_SwiftStrike",
    HUNTER_SURVIVALMELEE = "Ability_MeleeDamage", PALADIN_SHOCKADIN = "Spell_Holy_SearingLight", ROGUE_ASSASSINATION = "Ability_Rogue_Eviscerate",
    ROGUE_COMBAT = "Ability_BackStab", ROGUE_SUBTLETY = "Ability_Stealth",
    PRIEST_DISCIPLINE = "Spell_Holy_PowerWordShield", PRIEST_HOLY = "Spell_Holy_GuardianSpirit",
    PRIEST_SHADOW = "Spell_Shadow_ShadowWordPain", SHAMAN_ELEMENTAL = "Spell_Nature_Lightning",
    SHAMAN_ENHANCEMENT = "Spell_Nature_LightningShield", SHAMAN_RESTORATION = "Spell_Nature_MagicImmunity",
    MAGE_ARCANE = "Spell_Holy_MagicalSentry", MAGE_FIRE = "Spell_Fire_FireBolt02", MAGE_FROST = "Spell_Frost_FrostBolt02",
    WARLOCK_AFFLICTION = "Spell_Shadow_DeathCoil", WARLOCK_DEMONOLOGY = "Spell_Shadow_Metamorphosis",
    WARLOCK_DESTRUCTION = "Spell_Shadow_RainOfFire", DRUID_BALANCE = "Spell_Nature_StarFall",
    DRUID_FERALDPS = "Ability_Druid_CatForm", DRUID_FERALTANK = "Ability_Racial_BearForm",
    DRUID_RESTORATION = "Spell_Nature_HealingTouch",
}
function ns.SpecIcon(key)
    return "Interface\\Icons\\" .. (ns.SPEC_ICON[key] or "INV_Misc_QuestionMark")
end
ns.ROLE_ICON = { tank = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
                 heal = "Interface\\Icons\\Spell_Holy_FlashHeal", dps = "Interface\\Icons\\Ability_DualWield" }
ns.SRC_ICON = {
    boss = "Interface\\Icons\\INV_Misc_Head_Dragon_01", quest = "Interface\\GossipFrame\\AvailableQuestIcon",
    rep = "Interface\\Icons\\INV_Misc_Note_02", craft = "Interface\\Icons\\Trade_BlackSmithing",
    pvp = "Interface\\Icons\\Ability_DualWield", vendor = "Interface\\Icons\\INV_Misc_Coin_02",
    fish = "Interface\\Icons\\Trade_Fishing", rare = "Interface\\Icons\\Ability_Hunter_SniperShot",
    zone = "Interface\\Icons\\INV_Misc_Map_01", world = "Interface\\Icons\\INV_Misc_Bag_10",
    token = "Interface\\Icons\\INV_Misc_Rune_01",
    other = "Interface\\Icons\\INV_Misc_Book_09", unknown = "Interface\\Icons\\INV_Misc_QuestionMark",
}

-- Game API wrappers -----------------------------------------------------------------------------

local CI = C_Item or {}

local function wornItem(slot)
    return GetInventoryItemID and GetInventoryItemID("player", ns.INV[slot]) or nil
end
local function itemCount(id)
    if CI.GetItemCount then return CI.GetItemCount(id, true) or 0 end
    return GetItemCount and GetItemCount(id, true) or 0
end
local function playerClass() local _, c = UnitClass("player"); return c end
local function playerLevel() return UnitLevel("player") or 1 end
local function playerSide()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and "H" or (f == "Alliance" and "A" or nil)
end

-- Asks the client to load an item: once, then again only after ns.ASK_AGAIN seconds. Every redraw
-- asks for what it still lacks and every answer redraws, so an item the server refuses would keep
-- the window redrawing for good; a refused one (ns.failed) is not asked for again.
ns.ASK_AGAIN = 30
ns.asked, ns.failed = {}, {}
function ns.Ask(id)
    if not id or ns.failed[id] then return end
    local ask = C_Item and C_Item.RequestLoadItemDataByID
    if not ask then return end
    local now = GetTime and GetTime() or 0
    if ns.asked[id] and now - ns.asked[id] < ns.ASK_AGAIN then return end
    ns.asked[id] = now
    pcall(ask, id)
end

function ns.ItemName(id)
    local name = CI.GetItemNameByID and CI.GetItemNameByID(id)
    if name then return name end
    ns.Ask(id)
    local it = D.item[id]
    return it and it[7] or (D.names and D.names[id]) or "..."
end
function ns.ItemIcon(id)
    return (CI.GetItemIconByID and CI.GetItemIconByID(id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
function ns.ItemQuality(id)
    local it = D.item[id]
    return it and it[2] or (CI.GetItemQualityByID and CI.GetItemQualityByID(id)) or 1
end
ns.WornItem = wornItem

-- Enchants ----------------------------------------------------------------------------------------

-- Who makes an enchant (the data's kind): the icon of that trade, also the enchant's own icon
-- until the game gives one.
ns.ENCH_ICON = {
    ench = "Interface\\Icons\\Trade_Engraving", kit = "Interface\\Icons\\Trade_LeatherWorking",
    scope = "Interface\\Icons\\Trade_Engineering", arcanum = "Interface\\Icons\\INV_Misc_Book_11",
    other = "Interface\\Icons\\INV_Misc_Note_01",
}
local CS = C_Spell or {}
local SPEC_CLASS        -- a spec's class (set once the specs are read, below)
local function spellName(id)
    if CS.GetSpellName then return CS.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function spellIcon(id)
    if CS.GetSpellTexture then return (CS.GetSpellTexture(id)) end
    if GetSpellTexture then return (GetSpellTexture(id)) end
end
local function wornLink(slot)
    return GetInventoryItemLink and GetInventoryItemLink("player", ns.INV[slot]) or nil
end

-- Whether what is worn in a slot has an enchant: "on", "none", or nil with nothing worn. The item
-- link tells only that there is one, not which.
function ns.EnchantState(slot)
    local link = wornLink(slot)
    if type(link) ~= "string" then return nil end
    local e = link:match("item:%-?%d+:(%d*)")
    if not e then return nil end
    return (e ~= "" and e ~= "0") and "on" or "none"
end

-- The enchant a worn item has, by the game's effect id: 0 for none, nil with nothing worn.
local function wornEffect(slot)
    local link = wornLink(slot)
    if type(link) ~= "string" then return nil end
    local e = link:match("item:%-?%d+:(%d*)")
    return e and (tonumber(e) or 0) or nil
end

-- An enchant of the data ({ spell, English name, kind }) as the window shows it.
-- The spell of an arcanum or a kit has a plain picture in the game, its item a better one: enchant
-- spell -> the item that puts it on (classic items; the five Voracity ones share one picture).
ns.ENCH_ITEM = {
    [22844] = 18330, [22840] = 18329, [15389] = 11642,
    [15397] = 11645, [15400] = 11645, [15402] = 11645, [15404] = 11645, [15406] = 11645,
    [19057] = 15564, [22599] = 18182, [16623] = 12645,
}
-- Enchants the game gives one name: what tells them apart, as the number of the game's stat
-- name (SPELL_STAT<n>_NAME: Strength, Agility, Stamina, Intellect, Spirit).
ns.ENCH_STAT = { [15397] = 1, [15402] = 2, [15400] = 3, [15404] = 4, [15406] = 5 }
local function enchantIcon(id)
    local item = ns.ENCH_ITEM[id]
    local icon = item and CI.GetItemIconByID and CI.GetItemIconByID(item)
    return icon or spellIcon(id)
end
local function enchantOf(e, slot)
    local kind = ns.ENCH_ICON[e[3]] and e[3] or "other"
    local name = spellName(e[1]) or e[2]
    local stat = ns.ENCH_STAT[e[1]] and _G["SPELL_STAT" .. ns.ENCH_STAT[e[1]] .. "_NAME"]
    if type(stat) == "string" and stat ~= "" then name = name .. " - " .. stat end
    return { id = e[1], name = name, english = e[2], icon = enchantIcon(e[1]) or ns.ENCH_ICON[kind],
             kind = kind, state = slot and ns.EnchantState(slot) or nil }
end

-- The list's enchant of a slot: { id, name (the client's, else English), icon, kind, state, mine },
-- or nil. An own list's pick of the player wins (`mine`); `site` asks for the site list's pick.
function ns.Enchant(list, slot, site)
    if not list then return nil end
    local own
    if not site and list.enchOwn then own = list.enchOwn[slot] end
    if own == false then return nil end
    local e = own or (list.ench and list.ench[slot])
    if not e then return nil end
    local out = enchantOf(e, slot)
    out.mine = own and true or nil
    return out
end

-- Whether the player said "no enchant" for a slot of an own list.
function ns.EnchantOff(list, slot)
    return list ~= nil and list.enchOwn ~= nil and list.enchOwn[slot] == false
end

-- What the player can pick for a slot of a list, for its menu: { head = key } rows (REC the list's
-- own pick, CLASS what the other lists of the class pick, ALL everything else the data has for
-- the slot), each enchant { id, name, icon, kind, who (spec names), picked }, and last { none =
-- true, picked }. A query keeps the names that hold it (the client's or the English one).
function ns.EnchantChoices(list, slot, query)
    if not list then return {} end
    local q = ns.Game.Fold(tostring(query or ""))
    local class = SPEC_CLASS(list.spec)
    local now = ns.Enchant(list, slot)
    local seen, rec, cls, all = {}, {}, {}, {}
    local function add(to, e, spec)
        local it = seen[e[1]]
        if not it then
            it = enchantOf(e)
            it.raw, it.specs, it.who = e, {}, ""
            seen[e[1]] = it
            if q == "" or ns.Game.Fold(it.name):find(q, 1, true) or ns.Game.Fold(tostring(e[2])):find(q, 1, true) then
                to[#to + 1] = it
            end
        end
        if spec and not it.specs[spec] then
            it.specs[spec] = true
            it.who = it.who == "" and ns.SpecName(spec) or (it.who .. ", " .. ns.SpecName(spec))
        end
    end
    local site = list.ench and list.ench[slot]
    if site then add(rec, site) end
    local specs = {}
    for spec in pairs(D.ench) do specs[#specs + 1] = spec end
    table.sort(specs)
    for pass = 1, 2 do
        for _, spec in ipairs(specs) do
            local mine = SPEC_CLASS(spec) == class
            if (pass == 1) == mine then
                for _, stage in ipairs({ "PRE", "REAL", "T1" }) do
                    local e = ((D.ench[spec] or {})[stage] or {})[slot]
                    if e then add(mine and cls or all, e, mine and spec or nil) end
                end
            end
        end
    end
    local function byName(a, b) return a.name < b.name end
    table.sort(cls, byName)
    table.sort(all, byName)
    local out = {}
    for _, part in ipairs({ { "REC", rec }, { "CLASS", cls }, { "ALL", all } }) do
        if #part[2] > 0 then
            out[#out + 1] = { head = part[1] }
            for _, it in ipairs(part[2]) do
                it.picked = now ~= nil and now.id == it.id
                out[#out + 1] = it
            end
        end
    end
    out[#out + 1] = { none = true, picked = now == nil }
    return out
end

-- The slots of a list that take an enchant and how many of them have one on the worn item.
function ns.EnchantProgress(list)
    local have, of = 0, 0
    for _, slot in ipairs(D.slots) do
        if ns.Enchant(list, slot) then
            of = of + 1
            if ns.EnchantState(slot) == "on" then have = have + 1 end
        end
    end
    return have, of
end

-- The slots of a list whose enchant is not on the worn item, in the list's order.
function ns.EnchantMissing(list)
    local out = {}
    for _, slot in ipairs(D.slots) do
        if ns.Enchant(list, slot) and ns.EnchantState(slot) ~= "on" then out[#out + 1] = slot end
    end
    return out
end

-- Specs and stages ----------------------------------------------------------------------------------

local SPEC = {}
for _, s in ipairs(D.specs) do SPEC[s[1]] = s end
SPEC_CLASS = function(spec) return SPEC[spec] and SPEC[spec][2] or nil end
function ns.SpecInfo(key) return SPEC[key] end

-- The specs of a class in the data's order.
function ns.Specs(class)
    local out = {}
    for _, s in ipairs(D.specs) do if s[2] == class then out[#out + 1] = s end end
    return out
end

function ns.SpecName(key)
    local s = SPEC[key]
    if not s then return key end
    return L["SPEC_" .. key:sub(#s[2] + 2)]
end
function ns.ClassName(class)
    local t = LOCALIZED_CLASS_NAMES_MALE
    return t and t[class] or (class:sub(1, 1) .. class:sub(2):lower())
end

-- The spec the character plays: the retail specialization, else the talent tab with the most
-- points, else the class's first. A feral druid is a cat until the player picks the bear.
function ns.DetectSpec()
    local class = playerClass()
    local id = ns.Game.SpecId()
    if id and ns.SPEC_ID[id] then return ns.SPEC_ID[id] end
    local tabs = ns.TABS[class]
    local best = tabs and tabs[ns.Game.MainTalentTab() or 0]
    if best then return best end
    local first = ns.Specs(class)[1]
    return first and first[1] or D.specs[1][1]
end

function ns.MySpec()
    local key = ns.cdb and ns.cdb.spec
    if key and SPEC[key] and SPEC[key][2] == playerClass() then return key end
    return ns.DetectSpec()
end

function ns.SetMySpec(key)
    if not ns.cdb or not SPEC[key] then return end
    ns.cdb.spec = key
    if ns.Refresh then ns.Refresh() end
end

-- The list stage for a level: the level lists up to 50, then the pre-raid one.
function ns.AutoStage(level)
    level = level or playerLevel()
    if level <= 20 then return "L20" end
    if level <= 30 then return "L30" end
    if level <= 40 then return "L40" end
    if level <= 50 then return "L50" end
    return "PRE"
end

-- Lists ------------------------------------------------------------------------------------------------

-- A list is named by a ref: "auto" (the spec played, at the level's stage) or "site:SPEC:STAGE".
function ns.Ref(spec, stage) return "site:" .. spec .. ":" .. stage end
function ns.ParseRef(ref)
    if ref == "auto" or not ref then
        local stage = ns.AutoStage()
        if stage == "PRE" and ns.db and ns.db.real then stage = "REAL" end
        return ns.MySpec(), stage, true
    end
    local n = tonumber(ref:match("^own:(%d+)$"))
    if n then
        local own = ns.db and ns.db.own[n]
        if own and SPEC[own.spec] then
            return own.spec, (own.real and own.onReal) and "REAL" or own.stage, false, own, n
        end
        return nil
    end
    local spec, stage = ref:match("^site:([%u_]+):(%u[%u%d]*)$")
    if spec and SPEC[spec] and D.lists[spec] and D.lists[spec][stage] then return spec, stage, false end
    return nil
end

-- What the character can take: the items of the other faction leave the list and the rest move up.
function ns.Filter(ids, side)
    side = side or playerSide()
    local out = {}
    for _, id in ipairs(ids or {}) do
        local it = D.item[id]
        if it and not (side and it[6] and it[6] ~= side) then out[#out + 1] = id end
    end
    return out
end

-- The version of an own list that is shown: the Realistic one while its switch is on.
local function ownSlots(o, other)
    local real = o.real ~= nil and o.onReal == true
    if other then real = not real end
    return real and o.real or o.slots, real
end

-- The list behind a ref: { ref, spec, stage, auto, own, slots = { slot -> ids }, ench }. An own
-- list keeps what the player chose, other faction or not; with two versions (`two`: pre-raid and
-- Realistic, owner's decision of 2026-12-12) it is the one its switch shows, and `other` asks for
-- the other one (nil for a list of one version). enchOwn: the player's own enchant picks.
function ns.Resolve(ref, other)
    local spec, stage, auto, own, n = ns.ParseRef(ref)
    if not spec then return nil end
    if other and not (own and own.real) then return nil end
    local src = (D.lists[spec] or {})[stage] or {}
    if own then
        local real
        src, real = ownSlots(own, other)
        if own.real then stage = real and "REAL" or "PRE" end
    end
    local eall = D.ench[spec] or {}
    local list = { ref = ref or "auto", spec = spec, stage = stage, auto = auto, own = n, name = own and own.name,
                   slots = {}, ench = eall[stage] or (stage == "REAL" and eall.PRE) or {}, simmed = SPEC[spec][5],
                   two = own ~= nil and own.real ~= nil or nil,
                   enchOwn = own and type(own.ench) == "table" and own.ench or nil }
    for _, slot in ipairs(D.slots) do
        if src[slot] then
            if own then
                local copy = {}
                for i, id in ipairs(src[slot]) do copy[i] = id end
                list.slots[slot] = copy
            else
                list.slots[slot] = ns.Filter(src[slot])
            end
        end
    end
    return list
end

-- The site ref of a list, or its own ref.
function ns.RefOf(list)
    if not list then return nil end
    if list.own then return "own:" .. list.own end
    return ns.Ref(list.spec, list.stage)
end

function ns.StageName(stage) return L["STAGE_" .. stage] end
function ns.ListName(list)
    if list.own then return list.name or L.OWN_NAME:format(ns.SpecName(list.spec)) end
    return ns.SpecName(list.spec) .. ns.Dot() .. ns.StageName(list.stage)
end

function ns.MainRef() return ns.cdb and ns.cdb.main or "auto" end
function ns.SetMain(ref)
    if not ns.cdb then return end
    ns.cdb.main = ref or "auto"
    ns.told = nil
    if ns.Refresh then ns.Refresh() end
end
function ns.Main() return ns.Resolve(ns.MainRef()) or ns.Resolve("auto") end
-- The main list's spec at the stage of the character's level (`Wants{ level = true }`, owner's
-- request of 2026-12-02: Dungeon Journal's order follows the level the player is at, whatever stage
-- the main list shows).
function ns.LevelList()
    local main = ns.Main()
    local _, stage = ns.ParseRef("auto")
    if not main or not stage or main.stage == stage then return main end
    return ns.Resolve(ns.Ref(main.spec, stage)) or main
end

-- The raid lists' stages: every stage the data has after the pre-raid ones (T1 today), in its
-- order, so a new kind of list the site adds after them (a T2) joins Dungeon Journal's raids by
-- itself.
function ns.RaidStages()
    local out, after = {}, false
    for _, stage in ipairs(D.stages or {}) do
        if after then out[#out + 1] = stage end
        if stage == "REAL" then after = true end
    end
    return out
end
-- The main list's spec at each raid stage, once the character is at the top level (the stage of
-- the level is the pre-raid one): `Wants{ raids = true }` reads them for the raids' loot.
function ns.RaidLists()
    local out = {}
    if ns.AutoStage() ~= "PRE" then return out end
    local main = ns.Main()
    if not main then return out end
    for _, stage in ipairs(ns.RaidStages()) do
        local list = main.stage == stage and main or ns.Resolve(ns.Ref(main.spec, stage))
        if list then out[#out + 1] = list end
    end
    return out
end

-- The star: favourite lists, for the whole account.
function ns.IsFav(ref) return ns.db ~= nil and ns.db.fav[ref] == true end
function ns.SetFav(ref, on)
    if not ns.db or not ref or ref == "auto" then return end
    ns.db.fav[ref] = on and true or nil
    if ns.Refresh then ns.Refresh() end
end
function ns.Favs()
    local out = {}
    for ref in pairs(ns.db and ns.db.fav or {}) do
        local spec, stage, _, own = ns.ParseRef(ref)
        if spec and not own then out[#out + 1] = { ref = ref, spec = spec, stage = stage } end
    end
    table.sort(out, function(a, b) return a.ref < b.ref end)
    return out
end

-- Own lists -------------------------------------------------------------------------------------------
-- A copy of a site list the player edits, for the whole account: db.own[n] = { name, spec, stage,
-- slots = { slot -> ids }, from = the site ref, snap = { slot -> the site's first item then } }.

ns.OWN_MAX = 12         -- items a slot of an own list holds
ns.COPY_MAX = 10        -- items a copy takes from the site, like the site's own lists

-- Own lists in the order they were made: { ref, n, name, spec, stage }.
function ns.OwnLists()
    local out = {}
    for n, o in pairs(ns.db and ns.db.own or {}) do
        if type(o) == "table" and SPEC[o.spec] then
            out[#out + 1] = { ref = "own:" .. n, n = n, name = o.name, spec = o.spec, stage = o.stage,
                              two = o.real ~= nil or nil, from = o.from }
        end
    end
    table.sort(out, function(a, b) return a.n < b.n end)
    return out
end

local function firsts(list)
    local snap = {}
    for slot, ids in pairs(list.slots) do snap[slot] = ids[1] end
    return snap
end

local function copySlots(slots, max)
    local out = {}
    for slot, ids in pairs(slots or {}) do
        local copy = {}
        for i, id in ipairs(ids) do if not max or i <= max then copy[#copy + 1] = id end end
        out[slot] = copy
    end
    return out
end

-- The number of a new own list: past the counter and past every list there is, since an imported
-- profile brings lists without the counter and a new list must never replace one of them.
local function nextOwn()
    local n = ns.db.ownNext or 1
    for k in pairs(ns.db.own) do if type(k) == "number" and k >= n then n = k + 1 end end
    ns.db.ownNext = n + 1
    return n
end

-- Copies a list (a site list or an own one) into a new own list and returns its ref. A copy of a
-- site's pre-raid or Realistic list takes both versions (owner's decision of 2026-12-12): `slots`
-- the pre-raid one, `real` the Realistic one, `onReal` which of them its switch shows.
function ns.CopyList(ref)
    local list = ns.Resolve(ref)
    if not (list and ns.db) then return nil end
    local n = nextOwn()
    local o
    if list.own then
        local src = ns.db.own[list.own]
        o = { name = L.OWN_NAME:format(list.name or ns.SpecName(list.spec)), spec = src.spec, stage = src.stage,
              slots = copySlots(src.slots), real = src.real and copySlots(src.real) or nil, onReal = src.onReal,
              from = src.from, snap = {}, realSnap = src.real and {} or nil }
        for k, v in pairs(type(src.snap) == "table" and src.snap or {}) do o.snap[k] = v end
        for k, v in pairs(type(src.realSnap) == "table" and src.realSnap or {}) do o.realSnap[k] = v end
        if type(src.ench) == "table" then
            o.ench = {}
            for k, v in pairs(src.ench) do o.ench[k] = v end
        end
    else
        local lists = D.lists[list.spec] or {}
        local two = (list.stage == "PRE" or list.stage == "REAL") and lists.PRE ~= nil and lists.REAL ~= nil
        if two then
            local pre, real = ns.Resolve(ns.Ref(list.spec, "PRE")), ns.Resolve(ns.Ref(list.spec, "REAL"))
            o = { name = L.OWN_NAME:format(ns.SpecName(list.spec)), spec = list.spec, stage = "PRE",
                  slots = copySlots(pre.slots, ns.COPY_MAX), real = copySlots(real.slots, ns.COPY_MAX),
                  onReal = list.stage == "REAL", from = ns.Ref(list.spec, "PRE"),
                  snap = firsts(pre), realSnap = firsts(real) }
        else
            o = { name = L.OWN_NAME:format(ns.ListName(list)), spec = list.spec, stage = list.stage,
                  slots = copySlots(list.slots, ns.COPY_MAX), from = ns.Ref(list.spec, list.stage),
                  snap = firsts(list) }
        end
    end
    ns.db.own[n] = o
    if ns.Refresh then ns.Refresh() end
    return "own:" .. n
end

-- A new empty own list of a spec (the played one), at the stage of the character's level.
function ns.NewList(spec)
    spec = SPEC[spec] and spec or ns.MySpec()
    if not (ns.db and spec) then return nil end
    local n = nextOwn()
    local stage = ns.AutoStage()
    ns.db.own[n] = { name = L.OWN_NEW:format(ns.SpecName(spec)), spec = spec, stage = stage, slots = {}, snap = {} }
    if ns.Refresh then ns.Refresh() end
    return "own:" .. n
end

local function ownOf(ref)
    local n = tonumber(type(ref) == "string" and ref:match("^own:(%d+)$"))
    local o = n and ns.db and ns.db.own[n]
    if type(o) ~= "table" then return nil, n end
    if type(o.slots) ~= "table" then o.slots = {} end
    return o, n
end
-- The slots of the version an own list shows, to edit.
local function shownSlots(o) return (ownSlots(o)) end

-- The Realistic switch of an own list with two versions.
function ns.SetOwnReal(ref, on)
    local o = ownOf(ref)
    if not (o and o.real) then return false end
    o.onReal = on and true or false
    ns.told = nil
    if ns.Refresh then ns.Refresh() end
    return true
end

-- The player's own enchant of a slot: a spell of the data (id), false for "no enchant", nil to
-- follow the list again. A site list takes it into its own copy. Returns the own list's ref.
function ns.SetEnchant(ref, slot, id)
    local list = ns.Resolve(ref)
    if not (list and ns.INV[slot] and ns.db) then return nil end
    if not list.own then
        local mine = ns.OwnFor(ref)
        return mine and ns.SetEnchant(mine, slot, id)
    end
    local o = ownOf(ref)
    if type(o.ench) ~= "table" then o.ench = {} end
    if id == nil then
        o.ench[slot] = nil
    elseif id == false then
        o.ench[slot] = false
    else
        local found
        for _, stages in pairs(D.ench) do
            for _, slots in pairs(stages) do
                local e = slots[slot]
                if e and e[1] == id then found = e end
            end
        end
        if not found then return nil end
        local site = list.ench and list.ench[slot]
        -- the list's own pick needs no note
        if site and site[1] == id then o.ench[slot] = nil else o.ench[slot] = { found[1], found[2], found[3] } end
    end
    if ns.Refresh then ns.Refresh() end
    return ref
end

function ns.RenameOwn(ref, name)
    local o = ownOf(ref)
    name = name and strtrim(name) or ""
    if not o or name == "" then return false end
    o.name = ns.Game.Cut(name, 48)
    if ns.Refresh then ns.Refresh() end
    return true
end

-- Deletes an own list; returns what Undo needs. The star and the main list let go of it.
function ns.DeleteOwn(ref)
    local o, n = ownOf(ref)
    if not o then return nil end
    ns.db.own[n] = nil
    local fav = ns.db.fav[ref]
    ns.db.fav[ref] = nil
    local wasMain = ns.cdb and ns.cdb.main == ref
    if wasMain then ns.cdb.main = "auto" end
    if ns.view == ref then ns.view = nil end
    if ns.Refresh then ns.Refresh() end
    return { n = n, own = o, fav = fav, main = wasMain }
end

function ns.RestoreOwn(undo)
    if not (undo and ns.db) or ns.db.own[undo.n] then return end
    ns.db.own[undo.n] = undo.own
    local ref = "own:" .. undo.n
    ns.db.fav[ref] = undo.fav
    if undo.main and ns.cdb then ns.cdb.main = ref end
    if ns.Refresh then ns.Refresh() end
end

-- Adds an item to a slot (at the end, or at pos). False when the slot is full or has it already.
function ns.OwnAdd(ref, slot, id, pos)
    local o = ownOf(ref)
    if not (o and ns.INV[slot] and id) then return false end
    local slots = shownSlots(o)
    slots[slot] = slots[slot] or {}
    local ids = slots[slot]
    for _, x in ipairs(ids) do if x == id then return false end end
    if #ids >= ns.OWN_MAX then return false end
    table.insert(ids, math.min(pos or #ids + 1, #ids + 1), id)
    if ns.Refresh then ns.Refresh() end
    return true
end

function ns.OwnRemove(ref, slot, id)
    local o = ownOf(ref)
    local ids = o and shownSlots(o)[slot]
    if not ids then return false end
    for i, x in ipairs(ids) do
        if x == id then
            table.remove(ids, i)
            if ns.Refresh then ns.Refresh() end
            return true
        end
    end
    return false
end

-- Moves an item one place up (dir -1) or down (dir 1).
function ns.OwnMove(ref, slot, id, dir)
    local o = ownOf(ref)
    local ids = o and shownSlots(o)[slot]
    if not ids then return false end
    for i, x in ipairs(ids) do
        local j = i + dir
        if x == id and ids[j] then
            ids[i], ids[j] = ids[j], ids[i]
            if ns.Refresh then ns.Refresh() end
            return true
        end
    end
    return false
end

-- The own list to change instead of a site list: the one copied from it, made the first time.
-- It becomes the main list and the one shown.
function ns.OwnFor(ref)
    local list = ns.Resolve(ref)
    if not (list and ns.db) then return nil end
    if list.own then return ref end
    local site = ns.Ref(list.spec, list.stage)
    -- a copy of the pre-raid list holds the Realistic one too
    local pre = list.stage == "REAL" and ns.Ref(list.spec, "PRE") or site
    local mine
    for _, o in ipairs(ns.OwnLists()) do
        local own = ns.db.own[o.n]
        if own.from == site or (own.real and own.from == pre) then mine = o.ref; break end
    end
    mine = mine or ns.CopyList(site)
    if not mine then return nil end
    local own = ownOf(mine)
    if own and own.real then own.onReal = list.stage == "REAL" end
    ns.SetMain(mine)
    if ns.ViewRefSet then ns.ViewRefSet(mine) end
    return mine
end

-- Adds an item at the end of a slot; a site list adds it to its own copy.
function ns.AddTo(ref, slot, id)
    local mine = ns.OwnFor(ref)
    return mine ~= nil and ns.OwnAdd(mine, slot, id), mine
end

-- An item id from what the player typed: a number or an item link.
function ns.ParseId(text)
    text = text or ""
    local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
    if id and id > 0 then return id end
end

-- Makes an item the first of a slot ("My target"). On an own list it moves or comes to the top
-- (the last one leaves when the slot is full). On a site list the item goes into the own list
-- copied from it, made the first time; that list becomes the main one and the one shown.
function ns.SetTarget(ref, slot, id)
    local list = ns.Resolve(ref)
    if not (list and id and ns.INV[slot] and ns.db) then return nil end
    if not list.own then
        local mine = ns.OwnFor(ref)
        return mine and ns.SetTarget(mine, slot, id)
    end
    local o = ownOf(ref)
    local slots = shownSlots(o)
    slots[slot] = slots[slot] or {}
    local ids = slots[slot]
    for i = #ids, 1, -1 do if ids[i] == id then table.remove(ids, i) end end
    table.insert(ids, 1, id)
    while #ids > ns.OWN_MAX do table.remove(ids) end
    if ns.Refresh then ns.Refresh() end
    return ref
end

-- What changed on the site since an own list was copied or last looked at: { slot, stage, was,
-- now } for every slot whose first site item is another one, both versions of a list of two.
function ns.SiteChanges(ref)
    local o = ownOf(ref)
    if not (o and o.from) then return {} end
    local out = {}
    local function look(site, snap, stage)
        if not site then return end
        snap = type(snap) == "table" and snap or {}
        local raw = (D.lists[site.spec] or {})[site.stage] or {}
        for _, slot in ipairs(D.slots) do
            local now, was = (site.slots[slot] or {})[1], snap[slot]
            -- own lists are the account's, and a copy made by a character of the other faction
            -- noted that faction's first item: the same list, so no change
            local same = now == was or (was and (was == ns.Filter(raw[slot], "A")[1] or was == ns.Filter(raw[slot], "H")[1]))
            if now and not same then out[#out + 1] = { slot = slot, stage = stage, was = snap[slot], now = now } end
        end
    end
    local spec, stage = ns.ParseRef(o.from)
    look(ns.Resolve(o.from), o.snap, stage)
    if o.real and spec then look(ns.Resolve(ns.Ref(spec, "REAL")), o.realSnap, "REAL") end
    return out
end

-- The slots whose first site item changed since the own list was copied or last looked at.
function ns.SiteNews(ref)
    local out, seen = {}, {}
    for _, c in ipairs(ns.SiteChanges(ref)) do
        if not seen[c.slot] then seen[c.slot] = true; out[#out + 1] = c.slot end
    end
    return out
end

function ns.AckNews(ref)
    local o = ownOf(ref)
    if not (o and o.from) then return end
    local site = ns.Resolve(o.from)
    if site then o.snap = firsts(site) end
    local spec = ns.ParseRef(o.from)
    local real = o.real and spec and ns.Resolve(ns.Ref(spec, "REAL"))
    if real then o.realSnap = firsts(real) end
    if ns.Refresh then ns.Refresh() end
end

-- What a class can wear and wield (the shield and off-hand weapons by class). The weapons are
-- WoW Forever's, from the class mask of each weapon skill in the client's SkillLineAbility table:
-- rogues learn one-handed axes there, unlike Classic. ns.TWO_HAND names the kinds a class may
-- wield in both hands; any other two-hander is not for it (a rogue's axe or sword is one-handed).
ns.ARMOR = {
    WARRIOR = { plate = 1, mail = 2, leather = 3, cloth = 4 }, PALADIN = { plate = 1, mail = 2, leather = 3, cloth = 4 },
    HUNTER = { mail = 1, leather = 2, cloth = 3 }, SHAMAN = { mail = 1, leather = 2, cloth = 3 },
    ROGUE = { leather = 1, cloth = 2 }, DRUID = { leather = 1, cloth = 2 },
    PRIEST = { cloth = 1 }, MAGE = { cloth = 1 }, WARLOCK = { cloth = 1 },
}
local function set(list) local t = {} for w in list:gmatch("[^,]+") do t[w] = true end return t end
ns.WEAPON = {
    WARRIOR = set("axe,dagger,fist weapon,mace,sword,polearm,staff,shield,bow,crossbow,gun,thrown"),
    PALADIN = set("axe,mace,sword,polearm,shield,libram,held"),
    HUNTER = set("axe,dagger,fist weapon,sword,polearm,staff,bow,crossbow,gun,thrown"),
    ROGUE = set("axe,dagger,fist weapon,mace,sword,bow,crossbow,gun,thrown"),
    PRIEST = set("dagger,mace,staff,wand,held"),
    SHAMAN = set("axe,dagger,fist weapon,mace,staff,shield,totem,held"),
    MAGE = set("dagger,sword,staff,wand,held"),
    WARLOCK = set("dagger,sword,staff,wand,held"),
    DRUID = set("dagger,fist weapon,mace,staff,polearm,idol,held"),
}
ns.DUAL = { WARRIOR = true, ROGUE = true, HUNTER = true }
ns.TWO_HAND = {
    WARRIOR = set("axe,mace,sword,polearm,staff"), PALADIN = set("axe,mace,sword,polearm"),
    HUNTER = set("axe,sword,polearm,staff"), ROGUE = {}, PRIEST = set("staff"),
    SHAMAN = set("axe,mace,staff"), MAGE = set("staff"), WARLOCK = set("staff"),
    DRUID = set("mace,staff,polearm"),
}

-- Whether an item can go into a slot of a class's list.
function ns.Fits(class, slot, id)
    local it = D.item[id]
    if not it then return false end
    local code, kind = it[1], it[8] or ""
    local base = slot:gsub("%d$", "")
    if base == "main" then
        if not (code == "2h" or code == "mh" or code == "1h") then return false end
        if code == "2h" then return (ns.TWO_HAND[class] or {})[kind] == true end
    elseif base == "off" then
        if code == "held" then return ns.WEAPON[class].held == true end
        if code == "oh" and kind == "shield" then return ns.WEAPON[class].shield == true end
        if not (code == "oh" or code == "1h") or not ns.DUAL[class] then return false end
    elseif base == "ranged" then
        if code ~= "ranged" and code ~= "relic" then return false end
    else
        if code ~= base then return false end
        if ns.ARMOR[class][kind] then return true end
        return kind == "" or (base == "back" and kind == "cloth")
    end
    return ns.WEAPON[class][kind] == true
end

-- Lower case in every language, without spaces at the ends.
local function fold(t)
    return (ns.Game.Fold(t):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The items that fit a slot of a list, for its search (what the slot has only for a search, with its
-- place in the second value): the items of the spec's own site lists first, then of the class's other specs, then the rest; the best item level
-- first. Matches the client's name and the English one.
function ns.Candidates(ref, slot, query)
    local list = ns.Resolve(ref)
    if not list then return {} end
    local class = SPEC[list.spec][2]
    local have, weight = {}, {}
    for i, id in ipairs(list.slots[slot] or {}) do have[id] = i end
    for _, s in ipairs(D.specs) do
        if s[2] == class then
            for _, l in pairs(D.lists[s[1]] or {}) do
                for _, ids in pairs(l) do
                    for _, id in ipairs(ids) do
                        local w = s[1] == list.spec and 2 or 1
                        if (weight[id] or 0) < w then weight[id] = w end
                    end
                end
            end
        end
    end
    -- a class or dungeon set's pieces are the class's on either side (the data reads a faction from
    -- the quest that gives them: Soulforge says Alliance, a Horde paladin wears it too)
    local anySide = {}
    for _, r in ipairs(D.sets or {}) do
        if r[3] ~= "pvp" and (r[4] == nil or r[4] == false or r[4] == class) then
            for _, id in ipairs(r[8] or {}) do anySide[id] = true end
        end
    end
    local side = playerSide()
    local out, onList = {}, {}
    -- an id or a link: that item first, whatever list or slot it comes from (the player knows it)
    local typed = ns.ParseId(query)
    if typed then out[1] = typed; onList[typed] = have[typed] end
    if (query or ""):find("|H") then return out, onList end
    query = fold(query)
    for id, it in pairs(D.item) do
        local mineSide = anySide[id] or not (side and it[6] and it[6] ~= side)
        -- what the slot has shows only for a search, marked, so a search never seems to miss it
        if (query ~= "" or not have[id]) and id ~= typed and mineSide and ns.Fits(class, slot, id) then
            local ok = query == "" or fold(it[7]):find(query, 1, true) or fold(ns.ItemName(id)):find(query, 1, true)
                or tostring(id) == query
            if ok then out[#out + 1] = id; onList[id] = have[id] end
        end
    end
    table.sort(out, function(a, b)
        local wa, wb = weight[a] or 0, weight[b] or 0
        if wa ~= wb then return wa > wb end
        local ia, ib = D.item[a][3] or 0, D.item[b][3] or 0
        if ia ~= ib then return ia > ib end
        return a < b
    end)
    return out, onList
end

-- Slots against what is worn and carried ---------------------------------------------------------

local function rankOf(ids, id)
    if not id then return nil end
    for i, x in ipairs(ids) do if x == id then return i end end
end

-- The best item of a list the character has in the bags or the bank and does not wear.
local function owned(ids, wornIds)
    for i, id in ipairs(ids) do
        local n = itemCount(id) - (wornIds[id] or 0)
        if n > 0 then return id, i end
    end
end

-- Whether an item is carried (bags or bank) besides what is worn.
function ns.Carried(id)
    local n = itemCount(id)
    for _, slot in ipairs(D.slots) do if wornItem(slot) == id then n = n - 1 end end
    return n > 0
end

-- Whether an item is worn in any slot. A ring or trinket worn in one slot of a pair is had for
-- the other slot too: a second copy is never wanted (most are Unique-Equipped).
function ns.Worn(id)
    if not id then return false end
    for _, slot in ipairs(D.slots) do if wornItem(slot) == id then return true end end
    return false
end

local function isTwoHand(id) local it = id and D.item[id]; return it ~= nil and it[1] == "2h" end

-- One row per slot: { slot, ids, worn, rank, have, haveRank, counted, state }.
-- topAt: where the first item is ("worn", "bag", "miss"), or "alt" when only another item of the
-- list is worn or carried (alt, altRank, altAt).
-- state: "bis" the first is worn, "bag" a better one is carried, "rank" worn but not the first,
-- "miss" what is worn is not on the list, "none" the list has no such slot, "covered" the
-- weapon is a two-hander.
function ns.SlotRows(list)
    local worn, wornIds = {}, {}
    for _, slot in ipairs(D.slots) do
        local id = wornItem(slot)
        worn[slot] = id
        if id then wornIds[id] = (wornIds[id] or 0) + 1 end
    end
    -- rings and trinkets: what is worn goes to the slot where it ranks best
    for a, b in pairs(ns.PAIR) do
        local la, lb = list.slots[a] or {}, list.slots[b] or {}
        local wa, wb = worn[a], worn[b]
        local function cost(x, y) return (rankOf(la, x) or 99) + (rankOf(lb, y) or 99) end
        if cost(wb, wa) < cost(wa, wb) then worn[a], worn[b] = wb, wa end
    end
    local rows = {}
    local mainTop = (list.slots.main or {})[1]
    for _, slot in ipairs(D.slots) do
        local ids = list.slots[slot] or {}
        local r = { slot = slot, ids = ids, worn = worn[slot], counted = #ids > 0 }
        r.rank = rankOf(ids, r.worn)
        r.have, r.haveRank = owned(ids, wornIds)
        -- where the list's first item is: worn, in the bags or the bank, or not found
        r.top = ids[1]
        if r.top then
            local partner = ns.PAIR[slot] or PAIR_BACK[slot]
            r.topAt = ((r.rank == 1 or (partner and worn[partner] == r.top)) and "worn") or (itemCount(r.top) - (wornIds[r.top] or 0) > 0 and "bag") or "miss"
            -- not the first, but another item of the list is worn or carried: "alt", with the best one
            if r.topAt == "miss" and (r.rank or r.haveRank) then
                if r.rank and (not r.haveRank or r.rank <= r.haveRank) then
                    r.alt, r.altRank, r.altAt = r.worn, r.rank, "worn"
                else
                    r.alt, r.altRank, r.altAt = r.have, r.haveRank, "bag"
                end
                r.topAt = "alt"
            end
        end
        if slot == "off" and isTwoHand(mainTop) then
            r.state, r.counted = "covered", false
        elseif #ids == 0 then
            r.state = "none"
        elseif r.rank == 1 then
            r.state = "bis"
        elseif r.haveRank and (not r.rank or r.haveRank < r.rank) then
            r.state = "bag"
        elseif r.rank then
            r.state = "rank"
        else
            r.state = "miss"
        end
        rows[#rows + 1] = r
    end
    return rows
end

function ns.Progress(list)
    local have, of = 0, 0
    for _, r in ipairs(ns.SlotRows(list)) do
        if r.counted then
            of = of + 1
            if r.state == "bis" then have = have + 1 end
        end
    end
    return have, of
end

-- A trade's name in the client's language (the data names it in English).
local function tradeName(what)
    local t = L["PROF_" .. what]
    return t ~= "PROF_" .. what and t or what
end

-- Where an item comes from, as one short line and the kind of source.
function ns.SourceText(id)
    local it = D.item[id]
    local s = it and D.src[it[5]]
    if not s then return "", "unknown" end
    local kind, what, where = s[1], s[2], s[3]
    if kind == "boss" then
        local dg = where ~= "" and (GulliDungeonJournal and GulliDungeonJournal.Name and GulliDungeonJournal.Name(where)
            or D.dungeons[where]) or L.SRC_DUNGEONS
        return what ~= "" and (what .. ns.Dot() .. dg) or dg, kind
    elseif kind == "quest" then
        return L.SRC_QUEST:format(what), kind
    elseif kind == "rep" then
        return where ~= "" and (what .. ns.Dot() .. where) or what, kind
    elseif kind == "craft" then
        return L.SRC_CRAFT:format(tradeName(what)), kind
    elseif kind == "token" then
        local boss, raid = s[3] or "", s[5] or ""
        local drop = boss ~= "" and L.SRC_TOKEN:format(raid ~= "" and (boss .. ns.Dot() .. raid) or boss)
            or L.SRC_TOKEN_ANY
        return drop .. ns.Dot() .. L.SRC_QUEST:format(what), kind
    elseif kind == "pvp" then
        return L.SRC_PVP, kind
    elseif kind == "vendor" then
        if what == "" then return L.SRC_VENDORS, kind end
        return where ~= "" and (what .. ns.Dot() .. where) or what, kind
    elseif kind == "fish" then
        return L.SRC_FISH, kind
    elseif kind == "rare" then
        return where ~= "" and L.SRC_RARE:format(what, where) or what, kind
    elseif kind == "zone" then
        return what ~= "" and (what .. ns.Dot() .. where) or where, kind
    elseif kind == "world" then
        return L.SRC_WORLD, kind
    elseif kind == "other" then
        return what, kind
    end
    return "", "unknown"
end

-- The short form of a source, for a narrow row: the dungeon, the faction or the trade alone.
function ns.SourcePlace(id)
    local it = D.item[id]
    local s = it and D.src[it[5]]
    if not s then return "" end
    if s[1] == "boss" and s[3] ~= "" then
        return GulliDungeonJournal and GulliDungeonJournal.Name and GulliDungeonJournal.Name(s[3]) or D.dungeons[s[3]] or ""
    elseif s[1] == "craft" then
        return tradeName(s[2])
    elseif s[1] == "token" then
        return (s[5] or "") ~= "" and s[5] or L.SRC_TOKEN_ANY
    elseif s[1] == "rep" then
        return s[2]
    elseif s[1] == "zone" then
        return s[3]
    end
    return (ns.SourceText(id))
end

-- The dungeon an item drops in (a Dungeon Journal key), when it does.
function ns.DungeonOf(id)
    local it = D.item[id]
    local s = it and D.src[it[5]]
    if s and s[1] == "boss" and s[3] ~= "" then return s[3] end
    -- a tier 1 raid piece: the raid whose boss drops its token
    if s and s[1] == "token" and (s[5] or "") ~= "" then
        for key, name in pairs(D.dungeons or {}) do
            if name == s[5] then return key end
        end
    end
end

-- The level the game asks for, when the character has not reached it.
function ns.NeedsLevel(id)
    local it = D.item[id]
    if it and it[4] and it[4] > playerLevel() then return it[4] end
end

-- Item sets ------------------------------------------------------------------------------------------

-- The groups of the Sets tab, in the window's order, and the kinds of the data in each.
-- Only tier 0, tier 0.5 and tier 1 (owner's decision of 2026-12-10).
ns.SET_GROUPS = { { "TIER0", { t0 = true } }, { "TIER05", { t05 = true } }, { "TIER1", { t1 = true } },
    { "TIER1C", { t1c = true } } }
ns.SET_ICON = "Interface\\Icons\\INV_Helmet_08"
ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
-- The game's equip location -> the data's slot code.
local EQUIP = {
    INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
    INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands",
    INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger",
    INVTYPE_TRINKET = "trinket", INVTYPE_2HWEAPON = "2h", INVTYPE_WEAPON = "1h", INVTYPE_WEAPONMAINHAND = "mh",
    INVTYPE_WEAPONOFFHAND = "oh", INVTYPE_SHIELD = "oh", INVTYPE_HOLDABLE = "held", INVTYPE_RANGED = "ranged",
    INVTYPE_RANGEDRIGHT = "ranged", INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "relic",
}
-- The order of the slot codes on a set's page, how many pieces of one code a character wears at
-- once, and the list slots a code goes into.
local CODE_ORDER = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
                     "finger", "trinket", "2h", "mh", "1h", "oh", "held", "ranged", "relic" }
local CODE_CAP = { finger = 2, trinket = 2, ["1h"] = 2 }
local CODE_SLOTS = { finger = { "finger1", "finger2" }, trinket = { "trinket1", "trinket2" }, ["2h"] = { "main" },
                     mh = { "main" }, ["1h"] = { "main", "off" }, oh = { "off" }, held = { "off" },
                     ranged = { "ranged" }, relic = { "ranged" } }
ns.CODE_SLOT = { finger = "finger1", trinket = "trinket1", ["2h"] = "main", mh = "main", ["1h"] = "main", oh = "off",
                 held = "off", relic = "ranged" }

local function itemInstant(id)
    if CI.GetItemInfoInstant then return CI.GetItemInfoInstant(id) end
    if GetItemInfoInstant then return GetItemInfoInstant(id) end
end
local function itemSetId(id)
    if CI.GetItemInfo then return (select(16, CI.GetItemInfo(id))) end
    if GetItemInfo then return (select(16, GetItemInfo(id))) end
end
-- The set of an item: its id, false for an item of no set, nil while the client has not loaded it.
local setIds = {}
function ns.ItemSet(id)
    if setIds[id] ~= nil then return setIds[id] end
    local get = CI.GetItemInfo or GetItemInfo
    if not get or ns.failed[id] then return false end
    if not get(id) then
        ns.Ask(id)
        return nil
    end
    local sid = itemSetId(id)
    setIds[id] = type(sid) == "number" and sid > 0 and sid or false
    return setIds[id]
end
local function setName(id)
    if CI.GetItemSetInfo then return CI.GetItemSetInfo(id) end
    if GetItemSetInfo then return (GetItemSetInfo(id)) end
end
local function tipLines(id)
    local data = C_TooltipInfo and C_TooltipInfo.GetItemByID and C_TooltipInfo.GetItemByID(id)
    return data and data.lines or nil
end
local function wornAll()
    local t = {}
    if GetInventoryItemID then
        for i = 1, 19 do
            local id = GetInventoryItemID("player", i)
            if id then t[id] = true end
        end
    end
    return t
end

-- The slot code of a set piece: the data's, else the game's.
function ns.PieceCode(id)
    local it = D.item[id]
    if it then return it[1] end
    local _, _, _, loc = itemInstant(id)
    return loc and EQUIP[loc] or nil
end

local SETS
-- The sets as the Sets tab lists them. A tier 1 set is two (owner's request of 2026-12-10): its
-- raid pieces (kind `t1`, the set's id) and its crafted pieces (kind `t1c`, minus the id), each in
-- its own group, so the player turns between the class's raid sets and between its crafted ones.
local ROWS, rowsOf, rowsN
local function isCraft(id)
    local it = D.item[id]
    local s = it and D.src and D.src[it[5]]
    return s ~= nil and s[1] == "craft"
end
local function setRows()
    if ROWS and rowsOf == D.sets and rowsN == #(D.sets or {}) then return ROWS end
    ROWS, rowsOf, rowsN, SETS = {}, D.sets, #(D.sets or {}), nil
    local crafted = {}
    for _, r in ipairs(D.sets or {}) do
        if r[3] == "t1" then
            local raid, made = {}, {}
            for _, piece in ipairs(r[8]) do
                if isCraft(piece) then made[#made + 1] = piece else raid[#raid + 1] = piece end
            end
            if #raid > 0 then ROWS[#ROWS + 1] = { r[1], r[2], "t1", r[4], r[5], r[6], r[7], raid, r[9] } end
            if #made > 0 then crafted[#crafted + 1] = { -r[1], r[2], "t1c", r[4], r[5], r[6], r[7], made, r[9] } end
        else
            ROWS[#ROWS + 1] = r
        end
    end
    for _, r in ipairs(crafted) do ROWS[#ROWS + 1] = r end
    return ROWS
end
ns.SetRows = setRows

local function setRow(id)
    local rows = setRows()
    if not SETS then
        SETS = {}
        for _, r in ipairs(rows) do SETS[r[1]] = r end
    end
    return SETS[id]
end

-- The game's name of a set (asked through one of its pieces, so a wrong id never names another
-- set), else the English one.
function ns.SetName(id)
    local r = setRow(id)
    if not r then return "" end
    for _, piece in ipairs(r[8]) do
        local sid = itemSetId(piece)
        if sid and sid > 0 then
            local name = setName(sid)
            if name and name ~= "" then return name end
            break
        end
    end
    return r[2]
end

-- The same by the game's set id, also for a set the Sets tab does not list.
function ns.SetNameOf(sid)
    local name = setName(sid)
    if name and name ~= "" then return name end
    local r = setRow(sid) or setRow(-sid)
    return r and r[2] or L.SET_BONUSES
end

-- Whether a class sees a set: its own class sets, and the sets for anyone of its best armour
-- (or of no armour: rings, weapons), of the player's faction. A dungeon or class set is for the
-- class on either side (the data reads Soulforge as Alliance from its pieces, and the class
-- picker shows every class to both sides). `anySide` lets the other side's PvP sets through.
function ns.SetFits(r, class, anySide)
    local side = playerSide()
    local sided = r[3] == "pvp" or not r[4]
    if sided and not anySide and r[6] and side and r[6] ~= side then return false end
    if r[4] then return r[4] == class end
    return r[5] == "" or (ns.ARMOR[class] or {})[r[5]] == 1
end

-- The sets of a class for the list: { head = group key } and { set = id }, group by group.
-- A class with no PvP set on the player's side (a paladin seen from the Horde) shows the other
-- side's, so its page is never without them.
function ns.SetList(class)
    local out = {}
    local mine = false
    for _, r in ipairs(setRows()) do
        if r[3] == "pvp" and r[4] == class and ns.SetFits(r, class) then mine = true; break end
    end
    for _, g in ipairs(ns.SET_GROUPS) do
        local first = true
        for _, r in ipairs(setRows()) do
            if g[2][r[3]] and ns.SetFits(r, class, r[3] == "pvp" and r[4] == class and not mine) then
                if first then out[#out + 1] = { head = g[1] }; first = false end
                out[#out + 1] = { set = r[1] }
            end
        end
    end
    return out
end

ns.setPick = {}         -- set id .. code -> the variant of a slot the player turned to

-- A set against what is worn and carried: { id, name, kind, class, from, groups, worn, of }.
-- A group is one place of the set: { code, ids (its variants), id (the one shown), at, worn, have,
-- step, from, fromHave }. A set with more pieces of a slot than a character wears has variants
-- (the tier 0.5 sets: one per role); the one shown is the worn one, the carried one, the one the
-- player turned to, the one on the list `on`, else the first.
function ns.SetInfo(id, on)
    local r = setRow(id)
    if not r then return nil end
    local worn = wornAll()
    local by, codes = {}, {}
    for _, piece in ipairs(r[8]) do
        local code = ns.PieceCode(piece) or "?"
        if not by[code] then by[code] = {}; codes[#codes + 1] = code end
        by[code][#by[code] + 1] = piece
    end
    local rank = {}
    for i, c in ipairs(CODE_ORDER) do rank[c] = i end
    table.sort(codes, function(a, b) return (rank[a] or 99) < (rank[b] or 99) end)
    local listed = {}
    if on then
        for _, ids in pairs(on.slots or {}) do
            for _, x in ipairs(ids) do listed[x] = true end
        end
    end
    local from = r[7] and setRow(r[7]) or nil
    local fromBy = {}
    if from then
        for _, piece in ipairs(from[8]) do fromBy[ns.PieceCode(piece) or "?"] = piece end
    end
    local groups = {}
    local function group(code, ids)
        local g = { code = code, ids = ids, at = 1 }
        local pick = ns.setPick[id .. code]
        for i, x in ipairs(ids) do
            if worn[x] then g.at, g.worn = i, true; break end
        end
        if not g.worn then
            for i, x in ipairs(ids) do
                if itemCount(x) > 0 then g.at, g.have = i, true; break end
            end
        end
        if not (g.worn or g.have) then
            if pick and ids[pick] then
                g.at = pick
            else
                for i, x in ipairs(ids) do
                    if listed[x] then g.at = i; break end
                end
            end
        end
        g.id = ids[g.at]
        g.step = D.setStep and D.setStep[g.id] or nil
        g.from = fromBy[code]
        g.fromHave = g.from ~= nil and (worn[g.from] or itemCount(g.from) > 0) or false
        groups[#groups + 1] = g
    end
    for _, code in ipairs(codes) do
        local ids = by[code]
        if #ids <= (CODE_CAP[code] or 1) then
            for _, x in ipairs(ids) do group(code, { x }) end
        else
            group(code, ids)
        end
    end
    local n = 0
    for _, g in ipairs(groups) do if g.worn then n = n + 1 end end
    return { id = id, name = ns.SetName(id), kind = r[3], class = r[4] or nil, armor = r[5], from = r[7] or nil,
             groups = groups, worn = n, of = #groups, counts = r[9] }
end

-- Turns a place of a set to its next variant.
function ns.SetTurn(id, code, n)
    local key = id .. code
    ns.setPick[key] = ((ns.setPick[key] or 1) % n) + 1
    if ns.Refresh then ns.Refresh() end
end

-- The bonuses of a set: { count, text, on }. The texts are the game's (read from a piece's
-- tooltip); until the game gives them, only the piece counts of the data, without a text.
function ns.SetBonuses(info)
    local out = {}
    local grey = ITEM_SET_BONUS_GRAY or "(%d) Set: %s"
    local lit = ITEM_SET_BONUS or "Set: %s"
    -- any piece tells them: the first one whose tooltip the client has
    for _, g in ipairs(info.groups) do
        for _, line in ipairs(tipLines(g.id) or {}) do
            local text = line.leftText
            if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
                text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                local n, what = ns.Skin.FormatMatch(grey, text)
                if not n then what = ns.Skin.FormatMatch(lit, text) end
                if what then out[#out + 1] = { count = tonumber(n), text = what } end
            end
        end
        if #out > 0 then break end
    end
    -- What the game told once is kept for the account (per client language), so the texts are
    -- there after a login before the client has loaded the pieces again; the game's own win.
    local db = ns.db
    local lang = GetLocale and GetLocale() or "enUS"
    if db and (type(db.bonus) ~= "table" or db.bonusLang ~= lang) then db.bonus, db.bonusLang = {}, lang end
    if #out > 0 then
        if db and info.id then
            local keep = {}
            for i, b in ipairs(out) do keep[i] = { b.count or false, b.text } end
            db.bonus[info.id] = keep
        end
        if ns.bonusWait == info.id then ns.bonusWait = nil end
    else
        for _, k in ipairs(db and info.id and db.bonus[info.id] or {}) do
            out[#out + 1] = { count = k[1] or nil, text = k[2] }
        end
        -- still unknown: ask the client for the pieces; TOOLTIP_DATA_UPDATE, GET_ITEM_INFO_RECEIVED
        -- or the mouse on a piece draw the page again
        ns.bonusWait = info.id
        for _, g in ipairs(info.groups) do ns.Ask(g.id) end
    end
    if ns.ListenTips then ns.ListenTips(ns.bonusWait ~= nil) end
    if #out == 0 then
        for _, n in ipairs(info.counts or {}) do out[#out + 1] = { count = n } end
    end
    for i, b in ipairs(out) do
        b.count = b.count or (info.counts or {})[i]
        b.on = b.count ~= nil and info.worn >= b.count
    end
    return out
end

-- The source of a tier 1 raid piece: { "token", quest, boss, dungeon key, raid }, else nil.
function ns.TokenOf(id)
    local it = D.item[id]
    local s = it and D.src[it[5]]
    if s and s[1] == "token" then return s end
end

-- The step of the tier 0.5 chain a set is at: the first quest whose pieces the character lacks,
-- { step, of, quest, codes }. A tier 1 set: the first place whose piece is missing and comes from
-- a token, { token = true, quest, boss, raid, dungeon, codes, crafted (the place can be crafted
-- too) }. Nil for another set, or when every piece is there.
function ns.SetChain(info)
    if info.kind == "t1" then
        -- the places the set's crafted twin has (shoulders, hands, legs, feet)
        local made = {}
        for _, piece in ipairs((setRow(-info.id) or {})[8] or {}) do made[ns.PieceCode(piece) or "?"] = true end
        for _, g in ipairs(info.groups) do
            if not (g.worn or g.have) then
                for _, x in ipairs(g.ids) do
                    local s = ns.TokenOf(x)
                    if s then
                        return { token = true, quest = s[2], boss = s[3] or "", dungeon = s[4] or "",
                                 raid = s[5] or "", codes = { g.code }, crafted = #g.ids > 1 or made[g.code] == true }
                    end
                end
            end
        end
        return nil
    end
    if info.kind ~= "t05" or not D.setSteps then return nil end
    for step, quest in ipairs(D.setSteps) do
        local codes = {}
        for _, g in ipairs(info.groups) do
            if g.step == step and not (g.worn or g.have) then codes[#codes + 1] = g.code end
        end
        if #codes > 0 then return { step = step, of = #D.setSteps, quest = quest, codes = codes } end
    end
end

-- Whether the character's class can wear a set (so its pieces can go on a list).
function ns.SetMine(info)
    local r = setRow(info.id)
    return r ~= nil and ns.SetFits(r, playerClass())
end

-- Puts the shown piece of every place of a set on a list (a site list: its own copy). Returns
-- how many were added.
function ns.SetAdd(info, ref)
    local n, used = 0, {}
    for _, g in ipairs(info.groups) do
        if not g.worn then
            for _, slot in ipairs(CODE_SLOTS[g.code] or { g.code }) do
                if ns.INV[slot] and not used[slot] then
                    used[slot] = true
                    local ok, mine = ns.AddTo(ref, slot, g.id)
                    ref = mine or ref
                    if ok then n = n + 1 end
                    break
                end
            end
        end
    end
    return n
end

-- Tooltip, notices, the hub ---------------------------------------------------------------------------

local function S_cap(t) return ns.Skin and ns.Skin.Cap and ns.Skin.Cap(t) or t end

-- Lines for an item's tooltip: its place on the main list and the place of what is worn there,
-- and the list's enchant of its slot (also for what is worn there and not on the list).
function ns.TipLines(id)
    if not ns.db or not ns.db.tooltip or ns.paused or not id then return nil end
    if not D.item[id] then
        local worn = false
        for slot in pairs(ns.INV) do if wornItem(slot) == id then worn = true; break end end
        if not worn then return nil end
    end
    local list = ns.Main()
    if not list then return nil end
    local S = ns.Skin
    local out = {}
    for _, r in ipairs(ns.SlotRows(list)) do
        local rank = rankOf(r.ids, id)
        local shown = false
        if rank and r.counted then
            local right
            if r.worn == id or ns.Worn(id) then right = L.TIP_WORN
            elseif r.rank then right = L.TIP_YOURS:format(r.rank)
            else right = L.TIP_YOURS_OFF end
            out[#out + 1] = { group = "note", icon = ns.ICON, left = S_cap(L.TIP_RANK:format(L["SLOT_" .. r.slot], rank, #r.ids)),
                              right = right, color = rank == 1 and S.GOLD or S.TEXT,
                              rcolor = (r.worn == id or ns.Worn(id)) and S.GOOD or S.MUTED, sub = #out > 0 }
            shown = true
        end
        local e = (shown or r.worn == id) and r.counted and ns.db.ench ~= false
            and ns.Enchant(list, r.slot, ns.db.enchMine == false) or nil
        if e and not ns.tipNoEnch then
            for _, l in ipairs(ns.EnchantTipLines(e, r.worn == id)) do out[#out + 1] = l end
        end
    end
    return #out > 0 and out or nil
end

-- The game writes an enchant on an item in this green, so a player knows the colour.
ns.ENCH_TEXT = { 0.118, 1, 0, 1 }
ns.ENCH_MARK = { on = "Interface\\RaidFrame\\ReadyCheck-Ready", none = "Interface\\RaidFrame\\ReadyCheck-NotReady" }

-- The enchant's own block at the end of the Gulli block: a big icon with the head and, for the
-- worn item, a mark and a word for what it has; the enchant's name; who makes it.
function ns.EnchantTipLines(e, worn)
    local S = ns.Skin
    local state = worn and e.state or nil
    local right
    if state then
        right = "|T" .. ns.ENCH_MARK[state] .. ":0|t " .. (state == "on" and L.ENCH_HAS or L.ENCH_MISSING)
    end
    local out = {
        { group = "enchant", icon = e.icon, big = true, left = S.Upper and S.Upper(L.TIP_ENCH) or L.TIP_ENCH,
          right = right, state = state, color = S.GOLD, rcolor = state == "on" and S.GOOD or S.BAD },
        { group = "enchant", big = true, sub = true, left = e.name, color = ns.ENCH_TEXT },
    }
    if e.kind ~= "other" then
        out[#out + 1] = { group = "enchant", big = true, sub = true, left = L["ENCH_SRC_" .. e.kind:upper()], color = S.FAINT }
    end
    return out
end

-- The lists the notices follow (a drop, a better item in the bags): the main list and, with
-- `both` on, the other version of an own list of two (owner's decision of 2026-12-12).
function ns.NoticeLists()
    local main = ns.Main()
    local out = { main }
    if main and main.two and ns.db and ns.db.both ~= false then out[2] = ns.Resolve(main.ref, true) end
    return out
end

local function toast(o)
    local S = ns.Skin
    if S and S.Toast then S.Toast(o) end
end

-- The items that came into the bags and beat what is worn, each told once.
local NEW_NAMES = 2 -- the names one notice has room for
function ns.CheckBags(first)
    if not ns.cdb or ns.paused then return 0 end
    local lists = ns.NoticeLists()
    if #lists == 0 then return 0 end
    local fresh = {}
    for _, list in ipairs(lists) do
        for _, r in ipairs(ns.SlotRows(list)) do
            if r.counted and r.state == "bag" and r.haveRank <= ns.TOP and not ns.cdb.told[r.have] then
                ns.cdb.told[r.have] = true
                fresh[#fresh + 1] = r
            end
        end
    end
    if first or #fresh == 0 then return 0 end
    -- several at once (a quest's rewards, the mail): a line each in the hub, one notice for all
    local r, names, text = fresh[1], {}, nil
    for i, f in ipairs(fresh) do
        local line = L.NEW_BAG:format(ns.ItemName(f.have), f.haveRank, L["SLOT_" .. f.slot])
        text = text or line
        if i <= NEW_NAMES then names[i] = ns.ItemName(f.have) end
        if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("MyBisList", line) end
    end
    if #fresh > 1 then
        text = L.NEW_BAGS:format(table.concat(names, ", ") .. (#fresh > NEW_NAMES and ", ..." or ""))
    end
    if ns.db.notify then
        toast({ key = "bag", icon = ns.ItemIcon(r.have), title = L.TITLE, text = text, seconds = 10,
                buttons = { { text = L.OPEN, onClick = function() ns.Show(r.slot) end } } })
    end
    return #fresh
end

-- A wanted item: on the main list, better than what is worn there and not carried yet.
-- Returns the slot and its place, the best place when it is on two slots (rings, trinkets). With
-- `both`, an own list's other version counts too (the best place of the two).
function ns.Wanted(id)
    if not id then return nil end
    local lists = ns.NoticeLists()
    if #lists == 0 or ns.Carried(id) or ns.Worn(id) then return nil end
    local slot, best
    for _, list in ipairs(lists) do
        for _, r in ipairs(ns.SlotRows(list)) do
            local rank = rankOf(r.ids, id)
            if rank and r.state ~= "covered" and (not r.rank or rank < r.rank) and (not best or rank < best) then
                slot, best = r.slot, rank
            end
        end
    end
    return slot, best
end

-- The item level of an item: the data's, else the game's (nil when neither knows it).
local function itemLevel(id)
    local it = id and D.item[id]
    if it and (it[3] or 0) > 0 then return it[3] end
    if id and CI.GetDetailedItemLevelInfo then
        local ok, lvl = pcall(CI.GetDetailedItemLevelInfo, id)
        if ok and type(lvl) == "number" and lvl > 0 then return lvl end
    end
end

-- Every wanted item of the main list (ns.Wanted), best place first: { item, slot, rank }.
-- Only what beats what the character has in that slot (owner's request of 2026-12-02): the worn
-- item's place on the list, or a better one in the bags or the bank; when what is worn is not on
-- the list, an item of a lower item level than it does not beat it. With `all` the other items of
-- the list come too, marked `worse` (the character has better), so a reader can show them apart.
function ns.Wants(list, all)
    list = list or ns.Main()
    local out, at = {}, {}
    if not list then return out end
    for _, r in ipairs(ns.SlotRows(list)) do
        if r.state ~= "covered" then
            local limit = r.rank
            if r.haveRank and (not limit or r.haveRank < limit) then limit = r.haveRank end
            local wornLevel = not r.rank and r.worn and itemLevel(r.worn) or nil
            for rank, id in ipairs(r.ids or {}) do
                local worse = (limit and rank >= limit) or false
                if not worse and wornLevel then
                    local lvl = itemLevel(id)
                    worse = lvl ~= nil and lvl < wornLevel
                end
                if (all or not worse) and not ns.Worn(id) and not ns.Carried(id) then
                    local w = at[id]
                    if not w then
                        w = { item = id, slot = r.slot, rank = rank, worse = worse or nil }
                        at[id] = w
                        out[#out + 1] = w
                    elseif (w.worse and not worse) or (not w.worse == not worse and rank < w.rank) then
                        -- an upgrade anywhere wins over a place where the character has better
                        w.slot, w.rank, w.worse = r.slot, rank, worse or nil
                    end
                end
            end
        end
    end
    table.sort(out, function(x, y)
        if not x.worse ~= not y.worse then return not x.worse end
        if x.rank ~= y.rank then return x.rank < y.rank end
        return x.item < y.item
    end)
    return out
end

-- Whether an item can be bought at the auction house now: its price (copper) and age in days,
-- read through the skin's price reader (every price addon), else nil. An item the game says binds
-- when picked up never counts, and neither does one the character wears or carries.
local function bindsOnPickup(id)
    local info = CI.GetItemInfo or GetItemInfo
    if not info then return false end
    local ok, bind = pcall(function() return select(14, info(id)) end)
    return ok and bind == 1
end
function ns.OnAuction(id)
    if not id or not (ns.Skin and ns.Skin.AuctionPrice) then return nil end
    if ns.Worn(id) or ns.Carried(id) or bindsOnPickup(id) then return nil end
    local ok, price, age = pcall(ns.Skin.AuctionPrice, id)
    if not ok or type(price) ~= "number" or price <= 0 then return nil end
    return price, age
end

-- The wanted items of a list (ns.Wants: upgrades only) that are on sale at the auction house:
-- { item, slot, rank, price, age }, the cheapest first.
function ns.AuctionWants(list)
    local out = {}
    for _, w in ipairs(ns.Wants(list)) do
        local price, age = ns.OnAuction(w.item)
        if price then
            out[#out + 1] = { item = w.item, slot = w.slot, rank = w.rank, price = price, age = age }
        end
    end
    table.sort(out, function(x, y)
        if x.price ~= y.price then return x.price < y.price end
        return x.item < y.item
    end)
    return out
end

-- For other addons (Dungeon Journal orders its dungeons by it): the wanted items of the main
-- list with the slot's name, and that list's name. A new field is optional for a reader.
-- opts (optional): `level` the main list's spec at the character's stage, `all` also the items of
-- the list the character has better than, marked `worse`, `raids` also the items of the main
-- spec's raid lists at the top level (ns.RaidLists), those on no other list marked `raid`. A tier 1
-- raid piece carries `token`, the token item its boss drops for this class.
GulliMyBisList = GulliMyBisList or {}
GulliMyBisList.api = 1
function GulliMyBisList.Wants(opts)
    if not ns.db or ns.paused then return {} end
    opts = type(opts) == "table" and opts or {}
    local all = opts.all == true
    local out = ns.Wants(opts.level and ns.LevelList() or nil, all)
    if opts.raids then
        -- The raid lists add their items (Dungeon Journal's raids, owner's report of 2026-12-15):
        -- one marked `raid` (with its `stage`) is on a raid list only, not on the list above.
        local at = {}
        for _, w in ipairs(out) do at[w.item] = w end
        for _, list in ipairs(ns.RaidLists()) do
            for _, w in ipairs(ns.Wants(list, all)) do
                local had = at[w.item]
                if not had then
                    w.raid, w.stage = true, list.stage
                    at[w.item] = w
                    out[#out + 1] = w
                elseif had.raid and ((had.worse and not w.worse) or (not had.worse == not w.worse and w.rank < had.rank)) then
                    had.slot, had.rank, had.worse, had.stage = w.slot, w.rank, w.worse, list.stage
                elseif had.worse and not w.worse then
                    -- better than what is worn on a raid list: an upgrade all the same
                    had.worse = nil
                end
            end
        end
        table.sort(out, function(x, y)
            if not x.worse ~= not y.worse then return not x.worse end
            if x.rank ~= y.rank then return x.rank < y.rank end
            return x.item < y.item
        end)
    end
    for _, w in ipairs(out) do
        w.slotName = L["SLOT_" .. w.slot]
        -- a tier 1 raid piece comes from a token: the token item a boss drops for it
        w.token = D.token and D.token[w.item] or nil
    end
    return out
end
function GulliMyBisList.ListName()
    local list = ns.db and ns.Main()
    return list and ns.ListName(list) or nil
end

local function linkId(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- Which drop notice an item gets: "mine" for the first item of its slot on the main list (the
-- player's pick, `drop`), "top" for any other item of that slot's list that beats what is worn
-- (`dropTop`, off by default; owner's decision of 2026-11-26). Nil when its switch is off.
function ns.DropKind(id)
    local slot, rank = ns.Wanted(id)
    if not slot then return nil end
    if rank == 1 then
        if ns.db.drop then return "mine", slot, rank end
    elseif ns.db.dropTop then
        return "top", slot, rank
    end
end

-- A wanted item in the loot window (also master loot) or in a roll: a sound and a notice, once a
-- minute per item.
function ns.CheckDrop(links)
    if not ns.db or not (ns.db.drop or ns.db.dropTop) or ns.paused then return 0 end
    ns.dropAt = ns.dropAt or {}
    local now, n = GetTime and GetTime() or 0, 0
    for _, link in ipairs(links) do
        local id = linkId(link)
        local kind, slot, rank = ns.DropKind(id)
        if kind and not (ns.dropAt[id] and now - ns.dropAt[id] < 60) then
            ns.dropAt[id] = now
            n = n + 1
            if n == 1 then
                if PlaySound then PlaySound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
                local text = kind == "mine" and L.DROP_MINE:format(ns.ItemName(id), L["SLOT_" .. slot])
                    or L.DROP:format(ns.ItemName(id), rank, L["SLOT_" .. slot])
                if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("MyBisList", text) end
                toast({ key = "drop", icon = ns.ItemIcon(id), title = L.TITLE, text = text, seconds = 12 })
            end
        end
    end
    return n
end

local function lootLinks()
    local out = {}
    local count = GetNumLootItems and GetNumLootItems() or 0
    for i = 1, count do
        local link = GetLootSlotLink and GetLootSlotLink(i)
        if link then out[#out + 1] = link end
    end
    return out
end

-- The hub's home line: "BiS 6/17 · Protection", with the number for its tile.
function ns.Summary()
    if not ns.db or ns.paused then return nil end
    local list = ns.Main()
    if not list then return nil end
    local have, of = ns.Progress(list)
    if of == 0 then return nil end
    return L.SUM:format(have, of, ns.SpecName(list.spec)), ns.ICON,
        { value = have .. "/" .. of, label = ns.SpecName(list.spec), pips = { have, of }, quiet = have == of }
end

-- Settings ----------------------------------------------------------------------------------------

function ns.SetPref(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if ns.Refresh then ns.Refresh() end
end

function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    if ns.Refresh then ns.Refresh() end
end

-- The hub's switch: a paused module adds no tooltip line and tells nothing.
function ns.Pause(on)
    ns.paused = on and true or false
    if ns.Refresh then ns.Refresh() end
end

-- Slash command -------------------------------------------------------------------------------------

function ns.Slash(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "reset" then
        ns.Reset()
        print(L.TITLE .. ": " .. L.RESET_DONE)
    elseif cmd:find("^stats") then
        -- the raw stat keys of an item, to check how the client names them
        local id = tonumber(msg:match("item:(%d+)") or msg:match("(%d+)"))
        local ok, t = pcall(C_Item.GetItemStats, id and ("item:" .. id) or "")
        if ok and type(t) == "table" then
            for k, v in pairs(t) do print(L.TITLE .. ": " .. tostring(k) .. " = " .. tostring(v) .. " -> " .. tostring(ns.StatOfKey(k))) end
        end
    elseif cmd == "help" then
        print(L.TITLE .. ": " .. L.HELP)
    else
        ns.Toggle()
    end
end

-- Stats ----------------------------------------------------------------------------------------------
-- Hit, crit, attack power, spell damage and healing: what the character has now and what the
-- shown list's first items would change. The game converts strength, agility and intellect for
-- the class and level itself (GetAttackPowerForStat, GetCritChanceFromStat,
-- GetSpellCritChanceFromStat), so no class formula lives here.

-- Which stats a list shows: by its spec.
ns.STAT_KIND = {
    HUNTER_BEASTMASTERY = "ranged", HUNTER_MARKSMANSHIP = "ranged", HUNTER_SURVIVAL = "ranged",
    MAGE_ARCANE = "spell", MAGE_FIRE = "spell", MAGE_FROST = "spell",
    WARLOCK_AFFLICTION = "spell", WARLOCK_DEMONOLOGY = "spell", WARLOCK_DESTRUCTION = "spell",
    PRIEST_SHADOW = "spell", SHAMAN_ELEMENTAL = "spell", DRUID_BALANCE = "spell", PALADIN_SHOCKADIN = "spell",
}
-- The stats of each kind, in order; heal joins a kind only when it says more (see ns.StatSummary).
ns.STAT_ORDER = {
    melee = { "hit", "crit", "ap" }, ranged = { "hit", "crit", "ap" },
    spell = { "hit", "crit", "sd" }, heal = { "crit", "heal", "sd" },
}
-- Specs with an order of their own. A Protection paladin's threat comes from Holy damage: spell
-- damage in place of attack power (owner's request of 2026-12-28).
ns.SPEC_ORDER = { PALADIN_PROTECTION = { "hit", "crit", "sd" } }
-- The schools of a caster spec's main spells, the main one first: its spell damage is the best of
-- them (GetSpellBonusDamage), and an item's "+X Frost damage" counts as spell damage for a Frost
-- mage. From the WoW Forever class guides: Destruction is a Fire caster there, Demonology casts
-- Shadow or Fire, Balance Arcane (Starfire) and Nature (Wrath). A spec not listed counts generic damage.
ns.SPEC_SCHOOL = {
    MAGE_ARCANE = { 7 }, MAGE_FIRE = { 3 }, MAGE_FROST = { 5 },
    WARLOCK_AFFLICTION = { 6 }, WARLOCK_DEMONOLOGY = { 6, 3 }, WARLOCK_DESTRUCTION = { 3, 6 },
    PRIEST_SHADOW = { 6 }, SHAMAN_ELEMENTAL = { 4, 3 }, DRUID_BALANCE = { 7, 4 }, PALADIN_SHOCKADIN = { 2 },
    PALADIN_PROTECTION = { 2 },
}
-- Hit a raid boss three levels up asks for in WoW Forever: 8% for attacks, 17% for spells (its
-- client tables, as the Forever guides of Method, ConquestCapped and MmonsteR give them; not the
-- classic 9% and 16%). One Hit Chance on gear counts for both.
ns.HIT_CAP = { melee = 8, ranged = 8, spell = 17 }
-- The hit talent each spec takes in the Forever guides: { percent, school }. A talent for every
-- spell or attack is in the game's own hit number (GetHitModifier, GetSpellHitModifier); one for a
-- single school is not, so for those the cap shown is what gear must give (17 - the talent),
-- counted as learned. Healers are left out: a heal never misses.
ns.SPEC_HIT = {
    MAGE_ARCANE = { 6 }, MAGE_FIRE = { 6 }, MAGE_FROST = { 6 },           -- Precision, 3 points in Frost
    WARLOCK_AFFLICTION = { 5 }, WARLOCK_DESTRUCTION = { 5 },             -- Suppression
    DRUID_BALANCE = { 4 },                                               -- Nature's Reach
    PRIEST_SHADOW = { 5, 6 },                                            -- Shadow Focus, Shadow only
    PALADIN_SHOCKADIN = { 8, 2 },                                        -- Divine Precision, Holy only
    PALADIN_PROTECTION = { 3 }, PALADIN_RETRIBUTION = { 3 },             -- Precision
    ROGUE_COMBAT = { 3 }, HUNTER_SURVIVAL = { 3 }, HUNTER_SURVIVALMELEE = { 3 },
}
-- Specs that fight with two weapons: their specials need the 8%, the white hits far more.
ns.DUAL_WIELD = {
    WARRIOR_FURY = true, ROGUE_ASSASSINATION = true, ROGUE_COMBAT = true, ROGUE_SUBTLETY = true,
    SHAMAN_ENHANCEMENT = true,
}
ns.DUAL_CAP = 27
-- Feral attack power on a weapon counts only in cat and bear form.
ns.FERAL = { DRUID_FERALDPS = true, DRUID_FERALTANK = true }
-- Tanks see their defense skill first (owner's request of 2026-12-04), then expertise; healing never
-- joins their row, which is full with five stats. Expertise is a percent off the enemy's dodge and off
-- its parry; the window gives no number to reach (owner's request of 2026-12-28).
ns.TANK = { WARRIOR_PROTECTION = true, PALADIN_PROTECTION = true, DRUID_FERALTANK = true }
-- Defense a tank needs so that a raid boss three levels up never lands a critical hit: 140
-- points over the 300 of level 60 (0.04% each), as the WoW Forever tank guides give it.
ns.DEF_CAP = 440

function ns.StatKind(spec)
    local info = spec and SPEC[spec]
    if info and info[3] == "heal" then return "heal" end
    return ns.STAT_KIND[spec] or "melee"
end

-- C_Item.GetItemStats keys -> our stat names. Hit and crit "ratings" are percent on a client
-- without ratings (see ratingPct). A key not listed is read by its words (statOfKey).
local STAT_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_MELEE_ATTACK_POWER_SHORT = "map",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_SPELL_POWER_SHORT = "sp", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sd",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_HIT_MELEE_RATING_SHORT = "hitm",
    ITEM_MOD_HIT_RANGED_RATING_SHORT = "hitr", ITEM_MOD_HIT_SPELL_RATING_SHORT = "hits",
    ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "critm",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "critr", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crits",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def", ITEM_MOD_EXPERTISE_RATING_SHORT = "exp",
}

local SCHOOLS = { HOLY = 2, FIRE = 3, NATURE = 4, FROST = 5, SHADOW = 6, ARCANE = 7 }
-- A stat key by its words, for the keys the client names its own way (WoW Forever's "Shadow
-- Damage", "Critical Strike Chance"): nil for what the line does not show.
function ns.StatOfKey(k)
    if STAT_KEYS[k] then return STAT_KEYS[k] end
    if type(k) ~= "string" then return nil end
    local u = k:upper()
    if u:find("FERAL") then return "fap" end
    if u:find("RESIST") or u:find("HEALTH") then return nil end
    for word, school in pairs(SCHOOLS) do
        if u:find(word) and (u:find("DAMAGE") or u:find("POWER")) then return "school" .. school end
    end
    if u:find("DEFENSE") then return "def" end
    if u:find("EXPERTISE") then return "exp" end
    if u:find("HEAL") then return "heal" end
    if u:find("SPELL_POWER") then return "sp" end
    if u:find("SPELL_DAMAGE") or u:find("BONUS_DAMAGE") then return "sd" end
    if u:find("CRIT") then return "crit" end
    if u:find("HIT") then return "hit" end
    if u:find("RANGED_ATTACK_POWER") then return "rap" end
    if u:find("ATTACK_POWER") then return "ap" end
    return nil
end

local secret = ns.Game.Secret
-- A number from the game, or nil when it gives none or hides it.
local function num(f, ...)
    if not f then return nil end
    local ok, v = pcall(f, ...)
    if not ok or type(v) ~= "number" or secret(v) then return nil end
    return v
end

ns.itemStats = {}
-- The stats of an item by id, or nil while the client has not loaded it.
function ns.ItemStats(id)
    if not id then return {} end
    local cached = ns.itemStats[id]
    if cached then return cached end
    local get = C_Item and C_Item.GetItemStats
    if not get then return {} end
    local loaded = not (C_Item.IsItemDataCachedByID) or C_Item.IsItemDataCachedByID(id)
    -- an item the client has not loaded gives an empty table: keeping that counted the item as
    -- nothing until a reload, so the sums jumped from one look to the next
    if not loaded then
        ns.Ask(id)
        return nil
    end
    local ok, t = pcall(get, "item:" .. id)
    if not ok then return {} end
    if type(t) ~= "table" then ns.itemStats[id] = {} return ns.itemStats[id] end
    local s = {}
    for k, v in pairs(t) do
        local key = ns.StatOfKey(k)
        if key and type(v) == "number" then s[key] = (s[key] or 0) + v end
    end
    ns.itemStats[id] = s
    return s
end

-- A rating on gear as what it gives: WoW Forever's items carry real ratings ("+1% critical
-- strike" is 14 crit rating at 60, "+1% hit" 10 hit rating), so the game converts them
-- (GetCombatRatingBonusForCombatRatingValue); else through the character's own rating when it
-- has some, else the number is the percent itself (an item of the classic rules).
local function ratingPct(crName, n)
    if not n or n == 0 then return 0 end
    local cr = _G[crName]
    local direct = cr and num(GetCombatRatingBonusForCombatRatingValue, cr, n)
    if direct then return direct end
    local rating = cr and num(GetCombatRating, cr)
    local bonus = cr and num(GetCombatRatingBonus, cr)
    if rating and bonus and rating > 0 then return n * bonus / rating end
    return n
end

-- The game's conversion of a stat amount, for a gain or a loss.
local function conv(f, stat, v)
    if not v or v == 0 then return 0 end
    local r = num(f, stat, math.abs(v))
    if not r then return 0 end
    return v > 0 and r or -r
end

-- Set bonuses, enchants and armor kits (owner's request of 2026-12-28): what they give comes from
-- the data, since GetItemStats knows only the items. "hit", "crit", "exp" and "def" there are percent and
-- points, not ratings, so they stay apart in `pct`.
local PLAIN = { hit = true, shit = true, rhit = true, crit = true, pcrit = true, scrit = true, rcrit = true, def = true, exp = true }
local function readStats(text)
    local s = {}
    for k, v in text:gmatch("(%a%w*)=([%d%.]+)") do
        if PLAIN[k] then
            s.pct = s.pct or {}
            s.pct[k] = tonumber(v)
        else
            s[k] = tonumber(v)
        end
    end
    return s
end
local SET_BONUS, ENCH_GIVES    -- read from the data's text at first use
local function setBonusOf(sid)
    if not SET_BONUS then
        SET_BONUS = {}
        for id, rows in (D.setBonus or ""):gmatch("(%d+):([^|]*)") do SET_BONUS[tonumber(id)] = rows end
    end
    local rows = SET_BONUS[sid]
    if type(rows) == "string" then
        local t = {}
        for n, text in rows:gmatch("(%d+) ([^;]+)") do t[#t + 1] = { tonumber(n), readStats(text) } end
        SET_BONUS[sid], rows = t, t
    end
    return rows
end
-- What an enchant gives by its effect id: a table (empty for one that gives none of our stats), or
-- nil for one the data does not know.
function ns.EnchantStats(effect)
    if effect == 0 then return {} end
    if not ENCH_GIVES then
        ENCH_GIVES = {}
        for id, text in (D.enchGives or ""):gmatch("(%d+):([^|]*)") do ENCH_GIVES[tonumber(id)] = text end
    end
    local s = ENCH_GIVES[effect]
    if type(s) == "string" then
        s = readStats(s)
        ENCH_GIVES[effect] = s
    end
    return s
end
-- What so many pieces of a set give: the stats of every bonus reached.
function ns.SetBonusStats(sid, pieces)
    local out = {}
    for _, b in ipairs(setBonusOf(sid) or {}) do
        if pieces >= b[1] then
            for k, v in pairs(b[2]) do
                if k == "pct" then
                    out.pct = out.pct or {}
                    for pk, pv in pairs(v) do out.pct[pk] = (out.pct[pk] or 0) + pv end
                else
                    out[k] = (out[k] or 0) + v
                end
            end
        end
    end
    return out
end

-- What a set of item stats is worth in the shown stats of a kind. In WoW Forever one Hit Chance
-- and one Critical Strike Chance on gear count for spells and attacks alike, so every hit and
-- crit key adds to every kind; school damage counts only for the spec's school. `s.pct` is what a
-- set bonus or an enchant gives in percent and points of defense.
local NOTHING = {}
function ns.StatValue(kind, s, schools, feral, tank)
    local out = {}
    local p = s.pct or NOTHING
    if tank then
        out.def = ratingPct("CR_DEFENSE_SKILL", s.def) + (p.def or 0)
        out.exp = ratingPct("CR_EXPERTISE", s.exp) + (p.exp or 0)
    end
    local hit = (s.hit or 0) + (s.hitm or 0) + (s.hitr or 0) + (s.hits or 0)
    local crit = (s.crit or 0) + (s.critm or 0) + (s.critr or 0) + (s.crits or 0)
    if kind == "melee" or kind == "ranged" then
        local ranged = kind == "ranged"
        out.hit = ratingPct(ranged and "CR_HIT_RANGED" or "CR_HIT_MELEE", hit)
            + (p.hit or 0) + (ranged and p.rhit or 0)
        out.crit = conv(GetCritChanceFromStat, 2, s.agi) * 100
            + ratingPct(ranged and "CR_CRIT_RANGED" or "CR_CRIT_MELEE", crit)
            + (p.crit or 0) + (p.pcrit or 0) + (ranged and p.rcrit or 0)
        if ranged then
            out.ap = conv(GetRangedAttackPowerForStat, 1, s.str) + conv(GetRangedAttackPowerForStat, 2, s.agi)
                + (s.ap or 0) + (s.rap or 0)
        else
            out.ap = conv(GetAttackPowerForStat, 1, s.str) + conv(GetAttackPowerForStat, 2, s.agi)
                + (s.ap or 0) + (s.map or 0) + (feral and s.fap or 0)
        end
    else
        out.hit = ratingPct("CR_HIT_SPELL", hit) + (p.hit or 0) + (p.shit or 0)
        out.crit = conv(GetSpellCritChanceFromStat, 4, s.int) * 100 + ratingPct("CR_CRIT_SPELL", crit)
            + (p.crit or 0) + (p.scrit or 0)
    end
    -- school damage: the best of the spec's schools
    local best = 0
    for _, sc in ipairs(schools or NOTHING) do best = math.max(best, s["school" .. sc] or 0) end
    out.sd = (s.sp or 0) + (s.sd or 0) + best
    out.heal = (s.sp or 0) + (s.heal or 0)
    return out
end

-- What the character has now, as the game's character window says it.
function ns.StatNow(kind, schools, tank)
    local now = {}
    if tank then
        -- the character window's defense: the skill and what gear and talents add
        local ok, base, mod = pcall(UnitDefenseSkill or function() end, "player")
        if ok and type(base) == "number" and not secret(base) and not secret(mod) then
            now.def = base + (type(mod) == "number" and mod or 0)
        end
        now.exp = num(GetExpertise) -- in percent, as the character window shows it
    end
    local function rating(cr) return _G[cr] and num(GetCombatRatingBonus, _G[cr]) or 0 end
    if kind == "melee" then
        local m = num(GetHitModifier)
        now.hit = m and (m + rating("CR_HIT_MELEE"))
        now.crit = num(GetCritChance)
    elseif kind == "ranged" then
        local m = num(GetRangedHitModifier)
        now.hit = m and (m + rating("CR_HIT_RANGED"))
        now.crit = num(GetRangedCritChance)
    else
        local m = num(GetSpellHitModifier)
        now.hit = m and (m + rating("CR_HIT_SPELL"))
        now.crit = num(GetSpellCritChance)
    end
    if kind == "melee" or kind == "ranged" then
        local ok, base, pos, neg = pcall(kind == "ranged" and UnitRangedAttackPower or UnitAttackPower, "player")
        if ok and type(base) == "number" and not secret(base) and not secret(pos) and not secret(neg) then
            now.ap = base + (pos or 0) + (neg or 0)
        end
    end
    -- spell damage: the best of the spec's schools, else of all
    local best
    for _, i in ipairs(schools or { 2, 3, 4, 5, 6, 7 }) do
        local v = num(GetSpellBonusDamage, i)
        if v and (not best or v > best) then best = v end
    end
    now.sd = best
    now.heal = num(GetSpellBonusHealing)
    return now
end

-- What decides which weapon enchant an item can take: "2h", "1h", "shield" or "held", nil for the rest.
local WEAPON_KIND = {
    INVTYPE_2HWEAPON = "2h", INVTYPE_WEAPON = "1h", INVTYPE_WEAPONMAINHAND = "1h", INVTYPE_WEAPONOFFHAND = "1h",
    INVTYPE_SHIELD = "shield", INVTYPE_HOLDABLE = "held",
}
local function weaponKind(id)
    if not id then return nil end
    local _, _, _, loc = itemInstant(id)
    return WEAPON_KIND[loc or ""]
end
-- Whether an enchant, by its English name, fits an item; an item whose kind is not known takes it.
local function enchantFits(name, id)
    local kind = weaponKind(id)
    if not kind or type(name) ~= "string" then return true end
    if name:find("^Enchant 2H Weapon") then return kind == "2h" end
    if name:find("^Enchant Weapon") then return kind == "2h" or kind == "1h" end
    if name:find("^Enchant Shield") or name:find("Shield Spike") then return kind == "shield" end
    if name:find("^Enchant Off%-Hand") then return kind == "held" end
    return true
end

-- The stats of the shown list against what is worn: { kind, stats = { { key, now, gain, cap } },
-- items = key -> { { id, gain } }, wait = true while an item is not loaded yet }. What the sets and
-- the enchants change are rows of their own there, first: { set, was, pieces, gain } a set, { ench =
-- true, gain } all enchants and armor kits together. What is worn keeps its enchant on the list's
-- item of that slot unless the list names another one.
function ns.StatSummary(list)
    if not list then return nil end
    local kind = ns.StatKind(list.spec)
    local schools = ns.SPEC_SCHOOL[list.spec]
    local feral = ns.FERAL[list.spec]
    local tank = ns.TANK[list.spec]
    local gains, items, wait = {}, {}, false
    local function add(id, sign)
        local s = ns.ItemStats(id)
        if not s then wait = true; return end
        for key, v in pairs(ns.StatValue(kind, s, schools, feral, tank)) do
            if v ~= 0 then
                gains[key] = (gains[key] or 0) + sign * v
                items[key] = items[key] or {}
                items[key][#items[key] + 1] = { id = id, gain = sign * v }
            end
        end
    end
    -- what a set or an enchant gives after (`new`) and gave before (`old`)
    local function change(row, new, old)
        local a, b = ns.StatValue(kind, new, schools, feral, tank), ns.StatValue(kind, old, schools, feral, tank)
        for key, v in pairs(a) do
            local d = v - (b[key] or 0)
            if math.abs(d) > 1e-6 then
                gains[key] = (gains[key] or 0) + d
                items[key] = items[key] or {}
                local r
                if row.ench then for _, it in ipairs(items[key]) do if it.ench then r = it end end end
                if r then
                    r.gain = r.gain + d
                else
                    items[key][#items[key] + 1] = { set = row.set, was = row.was, pieces = row.pieces, ench = row.ench, gain = d }
                end
            end
        end
    end
    -- pieces of each set worn now and with the list, an item counted once
    local before, after, seenB, seenA = {}, {}, {}, {}
    local function piece(id, counts, seen)
        if not id or seen[id] then return end
        seen[id] = true
        local sid = ns.ItemSet(id)
        if sid == nil then wait = true end
        if sid then counts[sid] = (counts[sid] or 0) + 1 end
    end
    local rows, taken = ns.SlotRows(list), {}
    -- one copy of an item: the first of two lists of a pair that is worn, or already counted for
    -- the other slot, leaves this slot as it is (rings and trinkets are mostly Unique-Equipped)
    for _, r in ipairs(rows) do if r.worn then taken[r.worn] = true end end
    for _, r in ipairs(rows) do
        local top = r.top
        if r.state == "covered" then top = nil end
        if top and top ~= r.worn and taken[top] then top = r.worn end
        if top then taken[top] = true end
        -- a slot the list has nothing for keeps what is worn
        if (top or r.state == "covered") and top ~= r.worn then
            if top then add(top, 1) end
            if r.worn then add(r.worn, -1) end
        end
        local keeps = r.state ~= "covered" and (top or r.worn) or nil
        piece(r.worn, before, seenB)
        piece(keeps, after, seenA)
        local worn = r.worn and wornEffect(r.slot) or 0
        local pick = keeps and ns.Enchant(list, r.slot)
        local want = worn
        if not keeps or ns.EnchantOff(list, r.slot) then
            want = 0
        elseif pick and enchantFits(pick.english, keeps) then
            want = (D.enchEffect or {})[pick.id]
        elseif weaponKind(keeps) ~= weaponKind(r.worn) then
            want = 0 -- a weapon's enchant does not go over to a shield, nor a two-hander's to a one-hander
        end
        if want and want ~= worn then
            local new, old = ns.EnchantStats(want), ns.EnchantStats(worn)
            -- one the data does not know: the slot stays as it is
            if new and old then change({ ench = true }, new, old) end
        end
    end
    local sets = {}
    for sid in pairs(before) do sets[sid] = true end
    for sid in pairs(after) do sets[sid] = true end
    for sid in pairs(sets) do
        local was, will = before[sid] or 0, after[sid] or 0
        if was ~= will then
            change({ set = sid, was = was, pieces = will }, ns.SetBonusStats(sid, will), ns.SetBonusStats(sid, was))
        end
    end
    local now = ns.StatNow(kind, schools, tank)
    local keys = {}
    if tank then keys[1], keys[2] = "def", "exp" end
    for _, k in ipairs(ns.SPEC_ORDER[list.spec] or ns.STAT_ORDER[kind]) do keys[#keys + 1] = k end
    local heal = now.heal or 0
    if kind == "heal" then
        -- a healer sees spell damage only when there is some
        if (now.sd or 0) <= 0 and (gains.sd or 0) <= 0 then table.remove(keys) end
    elseif not tank and heal > 0 and (kind ~= "spell" or heal > (now.sd or 0)) then
        keys[#keys + 1] = "heal"
    end
    local stats = {}
    for _, k in ipairs(keys) do
        local st = { key = k, now = now[k], gain = gains[k] or 0 }
        if k == "def" then st.cap = ns.DEF_CAP end
        if k == "hit" and ns.HIT_CAP[kind] then
            st.cap = ns.HIT_CAP[kind]
            local t = ns.SPEC_HIT[list.spec]
            if t then
                st.talent, st.talentSchool = t[1], t[2]
                -- a talent for one school is not in the game's number: gear must give the rest
                if t[2] then st.cap = st.cap - t[1] end
            end
            if ns.DUAL_WIELD[list.spec] then st.dual = ns.DUAL_CAP end
        end
        stats[#stats + 1] = st
    end
    -- in the tooltip the sets first, then the enchants, then the items; the biggest changes first
    local function rank(it) return it.set and 1 or it.ench and 2 or 3 end
    for _, t in pairs(items) do
        for i = #t, 1, -1 do if t[i].ench and math.abs(t[i].gain) < 1e-6 then table.remove(t, i) end end
        table.sort(t, function(a, b)
            if rank(a) ~= rank(b) then return rank(a) < rank(b) end
            if math.abs(a.gain) ~= math.abs(b.gain) then return math.abs(a.gain) > math.abs(b.gain) end
            return (a.id or a.set or 0) < (b.id or b.set or 0)
        end)
    end
    return { kind = kind, stats = stats, items = items, wait = wait }
end

-- Events ----------------------------------------------------------------------------------------------

-- Bag, gear and item news come in bursts: one refresh a moment later.
local function later()
    if ns.pending then return end
    ns.pending = true
    C_Timer.After(0.5, function()
        ns.pending = nil
        if ns.paused then return end
        if ns.Refresh then ns.Refresh() end
        ns.CheckBags(not ns.looked)
        ns.looked = true
    end)
end
ns.Later = later

-- An item's data came (for any addon's question): only what the open window shows can change, so a
-- burst of them (an auction scan) never looks through the bags and the list.
local function repaintSoon()
    if ns.repaint or not (ns.WindowOpen and ns.WindowOpen()) then return end
    ns.repaint = true
    C_Timer.After(0.5, function()
        ns.repaint = nil
        if not ns.paused and ns.Refresh then ns.Refresh() end
    end)
end

-- What the player's file holds may be broken, old or edited by hand: an entry of another kind than
-- it should be goes, so one bad list never stops the window.
local function idList(ids)
    local out = {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do if type(id) == "number" then out[#out + 1] = id end end
    return out
end
local function mendSlots(slots)
    local out = {}
    for slot, ids in pairs(type(slots) == "table" and slots or {}) do
        if type(slot) == "string" and type(ids) == "table" then out[slot] = idList(ids) end
    end
    return out
end
local function mendSnap(snap)
    if type(snap) ~= "table" then return nil end
    for slot, id in pairs(snap) do if type(id) ~= "number" then snap[slot] = nil end end
    return snap
end
function ns.Mend()
    local db, cdb = ns.db, ns.cdb
    if type(db.fav) ~= "table" then db.fav = {} end
    for ref in pairs(db.fav) do if type(ref) ~= "string" then db.fav[ref] = nil end end
    if type(db.own) ~= "table" then db.own = {} end
    if type(db.ownNext) ~= "number" or not (db.ownNext >= 1 and db.ownNext < 1e9) or db.ownNext % 1 ~= 0 then
        db.ownNext = nil
    end
    for n, o in pairs(db.own) do
        if type(n) ~= "number" or type(o) ~= "table" then
            db.own[n] = nil
        else
            if type(o.name) ~= "string" then o.name = nil end
            if type(o.spec) ~= "string" then o.spec = nil end -- a list without its spec is not listed
            if type(o.stage) ~= "string" then o.stage = "PRE" end
            if type(o.from) ~= "string" then o.from = nil end
            o.slots = mendSlots(o.slots)
            if o.real ~= nil then o.real = mendSlots(o.real) end
            o.snap, o.realSnap = mendSnap(o.snap), mendSnap(o.realSnap)
            if type(o.ench) ~= "table" then o.ench = nil end
            for slot, e in pairs(o.ench or {}) do
                if e ~= false and not (type(e) == "table" and type(e[1]) == "number") then o.ench[slot] = nil end
            end
        end
    end
    if type(db.bonus) ~= "table" then db.bonus = nil end
    for id, rows in pairs(db.bonus or {}) do
        local ok = type(rows) == "table"
        for _, b in pairs(ok and rows or {}) do ok = ok and type(b) == "table" and type(b[2]) == "string" end
        if not ok then db.bonus[id] = nil end
    end
    if type(cdb.told) ~= "table" then cdb.told = {} end
    if type(cdb.main) ~= "string" then cdb.main = "auto" end
    if type(cdb.spec) ~= "string" then cdb.spec = nil end
end

local f = CreateFrame("Frame")

-- TOOLTIP_DATA_UPDATE comes for every tooltip the game draws, so the module listens only while a
-- set waits for its bonus texts (ns.bonusWait).
local tipsOn = false
function ns.ListenTips(on)
    on = on and true or false
    if on == tipsOn then return end
    if on and C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid("TOOLTIP_DATA_UPDATE") then
        return
    end
    tipsOn = on
    if on then pcall(f.RegisterEvent, f, "TOOLTIP_DATA_UPDATE") else pcall(f.UnregisterEvent, f, "TOOLTIP_DATA_UPDATE") end
end
function ns.ListeningTips() return tipsOn end
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if a1 and a2 == false then ns.failed[a1] = true end
        if not ns.paused then repaintSoon() end
        return
    end
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliMyBisListDB) ~= "table" then GulliMyBisListDB = {} end
        if type(GulliMyBisListCharDB) ~= "table" then GulliMyBisListCharDB = {} end
        ns.db, ns.cdb = GulliMyBisListDB, GulliMyBisListCharDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        ns.Mend()
        for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
                             "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "GET_ITEM_INFO_RECEIVED", "LOOT_READY",
                             "START_LOOT_ROLL" }) do
            self:RegisterEvent(e)
        end
        -- other talents, or the other set of them: the automatic list may be another one now
        for _, e in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do pcall(self.RegisterEvent, self, e) end
        return
    end
    if event == "PLAYER_LOGIN" then
        local S = ns.Skin
        if S and S.TipProvider then S.TipProvider("item", "MyBisList", function(id) return ns.TipLines(id) end) end
        return
    end
    if event == "TOOLTIP_DATA_UPDATE" then
        if not ns.bonusWait then ns.ListenTips(false); return end
        if ns.bonusWait and not ns.paused and ns.SetsShown and ns.SetsShown() then later() end
        return
    end
    -- a spec picked in an older version was for the set of talents played until now
    if event == "ACTIVE_TALENT_GROUP_CHANGED" and type(a2) == "number" and a1 ~= a2 then ns.cdb.spec = nil end
    if ns.paused then return end
    if event == "LOOT_READY" then ns.CheckDrop(lootLinks()); return end
    if event == "START_LOOT_ROLL" then
        ns.CheckDrop({ GetLootRollItemLink and GetLootRollItemLink(a1) or nil })
        return
    end
    -- a list of other talents: what the bags hold already is no news
    if event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE" then ns.looked = false end
    later()
end)

SLASH_GULLIMYBISLIST1 = "/gbis"
SLASH_GULLIMYBISLIST2 = "/mybislist"
SlashCmdList.GULLIMYBISLIST = function(msg) ns.Slash(msg) end

function GulliMyBisList_Toggle() ns.Toggle() end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    local function opt(key)
        local up = key:upper()
        return { label = L["OPT_" .. up], tip = L["OPT_" .. up .. "_TIP"], icon = ns.OPT_ICON[key],
                 get = function() return ns.db ~= nil and ns.db[key] == true end,
                 set = function(v) ns.SetPref(key, v) end }
    end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliMyBisListDB", keys = ns.DEFAULTS, also = { "fav", "own" } } } end,
        key = "MyBisList",
        icon = ns.ICON,
        slash = "/gbis",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.Reset() end,
        options = { opt("tooltip"), opt("notify"), opt("drop"), opt("dropTop"), opt("real"), opt("both") },
    })
end
