-- A panel of icons on screen for what is missing before a fight: the class's own long buffs (each
-- one switched on or off), a weapon poison or imbue, the pet, arrows and bullets, soul shards.
-- Checked out of combat only. UI.lua draws the panel and the settings.

local ADDON, ns = ...
local L = ns.L

-- Long buffs per class: any of the spells counts (ranks share a name; a group spell counts
-- for the single one). Rank 1 ids, only spells the player casts, never a passive. on = false: off until the player switches it on.
ns.BUFFS = {
    MAGE = {
        { key = "INTELLECT", ids = { 1459, 23028 } },
        { key = "ARMOR", ids = { 168, 7302, 6117 } },
        { key = "MAGIC", ids = { 1008, 604 }, on = false },
    },
    PRIEST = {
        { key = "FORTITUDE", ids = { 1243, 21562 } },
        { key = "INNER_FIRE", ids = { 588 } },
        { key = "SPIRIT", ids = { 14752, 27681 } },
        { key = "SHADOW_PROT", ids = { 976, 27683 }, on = false },
        { key = "TOUCH", ids = { 2652 }, race = "Scourge" },      -- Touch of Weakness (Undead)
        { key = "SHADOWGUARD", ids = { 18137 }, race = "Troll" },
        { key = "FEAR_WARD", ids = { 6346 }, race = "Dwarf", on = false },
        { key = "SHADOWFORM", ids = { 15473 }, on = false, stance = true }, -- a form: readable in a fight
    },
    DRUID = {
        { key = "WILD", ids = { 1126, 21849 } },
        { key = "THORNS", ids = { 467 }, on = false },
    },
    WARLOCK = {
        { key = "DEMON_ARMOR", ids = { 687, 706 } },
    },
    PALADIN = {
        { key = "BLESSING", ids = { 19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25890, 25899, 25895 } },
        { key = "AURA", ids = { 465, 7294, 19746, 19876, 19888, 19891, 20218 }, stance = true },
        { key = "FURY", ids = { 25780 }, on = false, tank = true }, -- on by default for a tank
    },
    HUNTER = {
        { key = "ASPECT", ids = { 13165, 13163, 5118, 13159, 13161, 20043 } },
        { key = "TRUESHOT", ids = { 19506 } },
    },
    SHAMAN = {
        { key = "SHIELD", ids = { 324, 408510 } }, -- Lightning or Water Shield (a talent, with its own id)
    },
    WARRIOR = {
        { key = "SHOUT", ids = { 6673 }, on = false }, -- two minutes: off unless asked
        { key = "STANCE", ids = { 2457, 71, 2458 }, stance = true }, -- no stance, as after a resurrection
    },
}
ns.PET_SPELL = { HUNTER = 883, WARLOCK = 688 } -- Call Pet, Summon Imp
-- The pets a warlock can pick to be summoned by a click: Imp, Voidwalker, Succubus, Felhunter.
ns.WARLOCK_PETS = { 688, 697, 712, 691 }
local REVIVE_PET = 982
local FEED_PET, FEED_PET_EFFECT = 6991, 1539
local WELL_FED = 19705 -- any Well Fed buff has this name
-- Buff foods, best first; the food the player set comes before them. Every item of these lists
-- is one WoW Forever gives (tools/items/check.py).
ns.FOOD = { 20452, 13928, 13931, 18254, 12218, 18045, 12216, 21217, 13929, 21072 }
-- Weapon items, best first. Rogue poisons: Instant, Deadly, Wound, Crippling, Mind-numbing.
ns.POISONS = { 8928, 8927, 8926, 6950, 6949, 6947, 8985, 8984, 2893, 2892,
               10922, 10921, 10920, 10918, 3776, 3775, 9186, 6951, 5237 }
ns.SHARP = { 18262, 12404, 7964, 2871, 2863, 2862 }  -- sharpening stones: blades
ns.WEIGHT = { 12643, 7965, 3241, 3240, 3239 }        -- weightstones: maces and staves
ns.WIZARD_OIL = { 20750, 20746, 20744 }
ns.MANA_OIL = { 20747, 20745 }
-- Shaman weapon imbues, best first: Windfury, Flametongue, Frostbrand, Rockbiter.
ns.IMBUES = { 8232, 8024, 8033, 8017 }
-- What each class puts on its weapons. kind names the texts and the icon; lists are the item
-- lists in the order they are tried ("STONES" by the weapon's kind); spells are imbues the
-- player casts instead; off: the off hand too, when it holds a weapon; on: the start value;
-- level: the item lists start at this level (poisons); consumable: bought, not cast (every
-- weapon supply follows the Class row of the place table). A new class item goes here with a test.
ns.KITS = {
    ROGUE = { kind = "POISON", lists = { "POISONS", "STONES" }, off = true, on = true, level = 20 },
    WARRIOR = { kind = "STONE", lists = { "STONES" }, off = true, on = false, consumable = true },
    PALADIN = { kind = "STONE_OIL", lists = { "STONES", "MANA_OIL", "WIZARD_OIL" }, on = false, consumable = true },
    HUNTER = { kind = "STONE_OIL", lists = { "STONES", "MANA_OIL", "WIZARD_OIL" }, off = true, on = false, consumable = true },
    SHAMAN = { kind = "IMBUE", spells = ns.IMBUES, on = true },
    DRUID = { kind = "OIL", lists = { "MANA_OIL", "WIZARD_OIL", "STONES" }, on = false, consumable = true },
    PRIEST = { kind = "OIL", lists = { "MANA_OIL", "WIZARD_OIL" }, on = false, consumable = true },
    MAGE = { kind = "OIL", lists = { "WIZARD_OIL", "MANA_OIL" }, on = false, consumable = true },
    WARLOCK = { kind = "OIL", lists = { "WIZARD_OIL", "MANA_OIL" }, on = false, consumable = true },
}
ns.KIT_ICON = {
    POISON = "Interface\\Icons\\Trade_BrewPoison", STONE = "Interface\\Icons\\INV_Stone_02",
    STONE_OIL = "Interface\\Icons\\INV_Stone_02", OIL = "Interface\\Icons\\INV_Potion_100",
    IMBUE = "Interface\\Icons\\Spell_Nature_RockBiter",
}
-- The short caption under an icon ("MH: poison"), so every caption fits under its own icon.
local function inList(list, id)
    for _, x in ipairs(list) do if x == id then return true end end
end
local KIT_WORD = { POISON = "CAP_POISON", STONE = "CAP_STONE", STONE_OIL = "CAP_STONE", OIL = "CAP_OIL", IMBUE = "CAP_IMBUE" }
function ns.KitCaption(hand, item, spell, kind)
    local w = KIT_WORD[kind] or "CAP_STONE"
    if spell then w = "CAP_IMBUE"
    elseif item then
        w = inList(ns.POISONS, item) and "CAP_POISON"
            or (inList(ns.SHARP, item) or inList(ns.WEIGHT, item)) and "CAP_STONE" or "CAP_OIL"
    end
    return L[hand == "off" and "CAP_OH" or "CAP_MH"]:format(L[w])
end
ns.CAPS = { PET = "CAP_PET", AMMO = "CAP_AMMO", SHARDS = "CAP_SHARDS", GEM = "CAP_GEM", HEALTHSTONE = "CAP_HEALTHSTONE",
            DURABILITY = "CAP_REPAIR", BAGS = "CAP_BAGS" }
function ns.Caption(m)
    return m.cap or (ns.CAPS[m.key] and L[ns.CAPS[m.key]]) or m.text or ""
end
-- Items a class makes for itself: missing from the bags, a click casts the best spell it knows.
ns.CLASS_ITEMS = {
    MAGE = { { key = "GEM", items = { 8008, 8007, 5513, 5514 },            -- Mana Ruby .. Agate
               spells = { 10054, 10053, 3552, 759 } } },                   -- Conjure Mana Ruby .. Agate
    WARLOCK = { { key = "HEALTHSTONE",
                  items = { 9421, 19013, 19012, 5510, 19011, 19010, 5509, 19009, 19008,
                            5511, 19007, 19006, 5512, 19005, 19004 },      -- Major .. Minor Healthstone
                  spells = { 11730, 11729, 5699, 6202, 6201 } } },         -- Create Healthstone, best first
}
-- Group buffs other classes give: when one of them is in the group and you lack it, it is shown
-- with their name (the "others" switch). mana: only worth asking for with a mana bar.
ns.OTHERS = {
    { key = "FORTITUDE", class = "PRIEST", ids = { 1243, 21562 } },
    { key = "WILD", class = "DRUID", ids = { 1126, 21849 } },
    { key = "INTELLECT", class = "MAGE", ids = { 1459, 23028 }, mana = true },
    { key = "SPIRIT", class = "PRIEST", ids = { 14752, 27681 }, mana = true },
    { key = "BLESSING", class = "PALADIN", ids = { 19740, 19742, 20217, 20911, 25782, 25894, 25898, 25899 } },
}
-- Gear for the moment: an item the bags hold that helps only somewhere or in some state.
-- A click puts it on (in a trinket slot), and once the moment is over a second icon puts back what
-- was there (the carrot and the commission take different slots, so both can be on). when: "mounted", or "place" with maps (uiMapIDs) and instances (instance ids).
-- `items` (best first) are items that do the same job: any one worn counts, the first in the bags is offered.
ns.SWAPS = {
    { key = "CARROT", item = 11122, slot = 14, when = "mounted" },                    -- Carrot on a Stick
    -- The Scourge drop Scourgestones only while one of these is worn: Rune of the Dawn (19812),
    -- Seal of the Dawn (13209), Argent Dawn Commission (12846).
    { key = "COMMISSION", item = 12846, items = { 19812, 13209, 12846 }, slot = 13, when = "place",
      maps = { [1422] = true, [1423] = true }, instances = { [329] = true, [289] = true } },
}
-- WoW Forever's Motes of Unstable Magic drop only with Magical Awareness, which these quest
-- items give (Elemental Attractor for the Horde's Unstable Magic, Arcane Censer for the
-- Alliance's; both cast spell 1297774, ItemXItemEffect of the 1.60.1 client).
ns.ATTRACTORS = { 281371, 275730 }
ns.ATTRACT_BUFF = 1297774
local MAIN_HAND = 16
local SOUL_SHARD = 6265
local AMMO_SLOT, OFF_HAND = 0, 17
local ITEM_WEAPON = 2

ns.DEFAULTS = {
    show = false, track = {}, ammo = true, shards = true, pet = true,
    ammoMin = 200, shardsMin = 3, soonMin = 3,
    size = 40, alpha = 100, labels = true, vertical = false, classes = {},
    food = true,
    -- What is reminded where: a group of ns.GROUPS -> a spot of ns.SPOTS -> true or false; unset
    -- is ns.PLACE_DEFAULT. The one place setting: the Where tab's table.
    places = {},
    durability = true, durMin = 20, bags = true, bagsMin = 2, weaponSkill = true, skillGap = 25, others = false, custom = {},
    -- A hunter's pet: hints for a higher rank of its skills (Pets.lua), and the skills turned off.
    petSkills = true, petOff = {},
    -- A hunter's pet that is not happy (yellow or red, less than full damage): a click feeds it.
    petFeed = true,
    -- Inside a dungeon or raid: the Elemental Attractor (or the Arcane Censer) is in the bags and
    -- its buff, Magical Awareness, is not on: a click uses it.
    attractor = true,
    kit = true,
    -- Of that kit: the kinds of slot (ns.KIT_KINDS) and the single items the player wants no reminder for.
    kitOff = {}, kitItemOff = {},
    gear = true,
    -- A hunter's hawk bar (Hawks.lua): how many hawks fly and their time left. A frame on the
    -- screen, so off at first; the hub's Unlock mode shows and places it.
    hawks = false,
}
ns.PANEL_POINT = { "TOP", 0, -190 }

-- Game API wrappers.
local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellInfo and select(3, GetSpellInfo(id)) or nil
end
-- Known by id, or by name in the spellbook (a client may know a higher rank only). The
-- spellbook also lists spells still to learn (a level 7 hunter's Aspect of the Hawk): such a
-- slot is never known, whatever else says so, or the click would cast a spell the player lacks.
local FUTURE = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell or 2
local function bookSlot(id)
    if not (C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell) then return nil end
    local ok, slot, bank = pcall(C_SpellBook.FindSpellBookSlotForSpell, id, false, true, true)
    if not ok or not slot or (issecretvalue and issecretvalue(slot)) then return nil end
    if C_SpellBook.GetSpellBookItemType then
        local ok2, kind = pcall(C_SpellBook.GetSpellBookItemType, slot, bank)
        if ok2 and kind == FUTURE then return "future" end
    end
    return "known"
end
-- A spell the client calls passive (WoW Forever's Omen of Clarity) works by itself: nothing to cast.
local function passive(id)
    if not (C_Spell and C_Spell.IsSpellPassive) then return false end
    local ok, yes = pcall(C_Spell.IsSpellPassive, id)
    return ok and not ns.Game.Secret(yes) and yes == true
end
local function knowsId(id)
    local book = bookSlot(id)
    if book == "future" then return false end
    return (ns.Game.KnowsSpell(id) or book == "known") and not passive(id)
end
-- WoW Forever keeps the ranks apart: once rank 2 is learned, rank 1's id is no longer known
-- (a level 14 warrior's Battle Shout). The name gives the rank the player has.
local function knows(id)
    if not id then return false end
    if knowsId(id) then return true end
    if bookSlot(id) == "future" then return false end
    local name = spellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        local other = ok and type(info) == "table" and info.spellID
        if other and not (issecretvalue and issecretvalue(other)) and other ~= id then return knowsId(other) end
    end
    return false
end
ns.Knows = knows
ns.SpellNameOf, ns.SpellIconOf = spellName, spellIcon
-- The player's buffs: name -> seconds left (false for a buff that does not run out), and
-- whether the game hid some of them. In a fight the game may refuse an aura (a secret one
-- raises an error for a tainted addon), so each read is its own pcall and one refused aura
-- never stops the rest.
local function buffs()
    local have, hidden = {}, false
    local now = GetTime()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return have, hidden end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if ok and not a then break end
        local n = ok and a.name
        if not ok or not n or (issecretvalue and issecretvalue(n)) then
            hidden = true
        else
            local left = false
            local e = a.expirationTime
            if e and not (issecretvalue and issecretvalue(e)) and e > 0 then left = e - now end
            local old = have[n]
            if old == nil or (old ~= false and (left == false or left > old)) then have[n] = left end
        end
    end
    return have, hidden
end
local secret = ns.Game.Secret
local function now() return GetTime and GetTime() or 0 end
-- A buff the game would not show: neither there nor missing, so nothing is asked for.
local UNSURE = "?"
ns.UNSURE = UNSURE
-- One buff of the player by name, as buffs() gives it; UNSURE when the game may be hiding it.
-- While the game hides auras (a boss fight) it can leave them out of the list without a sign, so
-- there a buff that does not show is never taken as gone: only a found buff counts.
local function lookup(have, hidden, name, fight)
    if not name or name == "" then return nil end
    local v = have[name]
    if v ~= nil or not (hidden or fight) then return v end
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and a then
            local e = a.expirationTime
            if e and not secret(e) and e > 0 then return e - now() end
            return false
        end
        if ok and not fight then return nil end
    end
    return UNSURE
end

---- Camp Benefits and other auras that block a weaker buff ------------------------

-- Forever's camp gives stats in one aura (spell CAMP_SPELL, lines such as "First Aid Kit:
-- Stamina increased by 34."). Since the hotfix of 2026-12-18 a class buff of the same stat
-- always lands and holds the camp's part at 0 until it ends, even a weaker rank, so a buff
-- the camp already covers is not missing: casting it would only lower the stat.
ns.CAMP_SPELL = 1229741
-- Rank 1 id -> the stat it raises (1 Strength .. 5 Spirit) and { spell id, amount, level } per rank.
ns.STAT_BUFFS = {
    [1243] = { stat = 3, ranks = { { 1243, 3, 1 }, { 1244, 8, 12 }, { 1245, 20, 24 }, { 2791, 32, 36 },
                                   { 10937, 43, 48 }, { 10938, 54, 60 } } },       -- Fortitude
    [21562] = { stat = 3, ranks = { { 21562, 43, 48 }, { 21564, 54, 60 } } },   -- Prayer of Fortitude
    [14752] = { stat = 5, ranks = { { 14752, 17, 30 }, { 14818, 23, 40 }, { 14819, 33, 50 },
                                    { 27841, 40, 60 } } },                        -- Divine Spirit
    [27681] = { stat = 5, ranks = { { 27681, 40, 60 } } },                      -- Prayer of Spirit
    [1459] = { stat = 4, ranks = { { 1459, 2, 1 }, { 1460, 7, 14 }, { 1461, 15, 28 }, { 10156, 22, 42 },
                                   { 10157, 31, 56 } } },                         -- Arcane Intellect
    [23028] = { stat = 4, ranks = { { 23028, 31, 56 } } },                      -- Arcane Brilliance
}
local STAT_EN = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
local BLOCK_SECONDS = 600

local function statOf(text)
    local low = ns.Game.Fold(text)
    for i = 1, 5 do
        for _, n in ipairs({ _G["SPELL_STAT" .. i .. "_NAME"], STAT_EN[i] }) do
            if type(n) == "string" and n ~= "" and (text:find(n, 1, true) or low:find(ns.Game.Fold(n), 1, true)) then
                return i
            end
        end
    end
end

-- The unit's camp aura: stat -> amount, and the seconds it has left; nil without one.
function ns.CampStats(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or not a then return nil end
        if not secret(a.spellId) and a.spellId == ns.CAMP_SPELL then
            local e = a.expirationTime
            local left = (e and not secret(e) and e > 0) and (e - now()) or math.huge
            local stats = {}
            -- the game may refuse the tooltip or hide the aura's number: then no stat is known
            local tip
            if C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID and ns.Game.Readable(a.auraInstanceID) then
                local fine, t = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, unit, a.auraInstanceID)
                if fine and type(t) == "table" and not secret(t) then tip = t end
            end
            for _, line in ipairs(tip and tip.lines or {}) do
                local t = line.leftText
                if type(t) == "string" and not secret(t) then
                    local s, n = statOf(t), nil
                    for d in t:gmatch("%d+") do n = tonumber(d) end
                    if s and n then stats[s] = math.max(stats[s] or 0, n) end
                end
            end
            return stats, left
        end
    end
end

-- What the buff of this rank 1 id gives: the best rank the player knows, else (asking
-- someone else) the best rank for the player's level.
function ns.BuffAmount(id)
    local e = ns.STAT_BUFFS[id]
    if not e then return nil end
    local best
    for _, r in ipairs(e.ranks) do
        if ns.Game.KnowsSpell(r[1]) then best = r[2] end
    end
    if not best then
        local level = UnitLevel and UnitLevel("player") or 60
        for _, r in ipairs(e.ranks) do
            if r[3] <= level then best = r[2] end
        end
    end
    return best, e.stat
end

-- True when the unit already has an equal or stronger effect of this buff's stat.
function ns.Covered(unit, id, low)
    local amount, stat = ns.BuffAmount(id)
    if not amount then return false end
    local stats, left = ns.CampStats(unit)
    return stats ~= nil and (stats[stat] or 0) >= amount and left > (low or 0)
end

-- A buff the game refused after a click ("A more powerful spell is already active") is left
-- alone while the camp aura lasts, or BLOCK_SECONDS when it is something else.
local bounced, lastClick = {}, {}

function ns.NoteClick(key)
    lastClick.key, lastClick.t = key, now()
end

function ns.Bounced(key)
    if not key then return end
    local _, left = ns.CampStats("player")
    bounced[key] = now() + ((left and left < math.huge) and left or BLOCK_SECONDS)
end

function ns.IsBounced(key)
    local t = bounced[key]
    if t and t > now() then return true end
    bounced[key] = nil
    return false
end

-- Called with each UI error; a refused cast right after a click blocks that reminder.
function ns.OnError(msg)
    if type(msg) ~= "string" or secret(msg) then return false end
    if msg == _G.SPELL_FAILED_AURA_BOUNCED and lastClick.key and now() - (lastClick.t or 0) < 1.5 then
        ns.Bounced(lastClick.key)
        lastClick.key = nil
        return true
    end
    return false
end

-- An item with charges (a weapon oil) counts by its charges: three oils of five are 15.
local function itemCount(id) return ((C_Item and C_Item.GetItemCount) or GetItemCount)(id, false, true) or 0 end
local function offHandWeapon()
    local id = GetInventoryItemID("player", OFF_HAND)
    if not id then return false end
    local classID = select(12, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id))
    return classID == ITEM_WEAPON
end
local function playerClass() return select(2, UnitClass("player")) end
local function itemName(id)
    local n = ((C_Item and C_Item.GetItemNameByID) or GetItemInfo or function() end)(id)
    return n
end
local function itemIcon(id)
    return ((C_Item and C_Item.GetItemIconByID) or GetItemIcon or function() end)(id)
end
ns.ItemName, ns.ItemIcon = itemName, itemIcon
-- The name of the buff an item gives (its use spell), or nil.
local function itemSpell(id)
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    return f and (f(id)) or nil
end
ns.ItemSpell = itemSpell
-- The first item of the list that is in the bags.
local function firstInBags(list, preferred)
    if preferred and itemCount(preferred) > 0 then return preferred end
    for _, id in ipairs(list) do
        if itemCount(id) > 0 then return id end
    end
end

ns.FirstInBags = firstInBags

-- The settings of the player's class (the saves are account-wide): weapon (on/off), main and off
-- (the item set for each hand), imbue (the shaman's pick), and one switch per class item (gem,
-- healthstone). Unset: the kit's start value, class items on.
function ns.ClassPref(key, class)
    class = class or playerClass()
    local t = ns.db and ns.db.classes and ns.db.classes[class]
    local v = t and t[key]
    if v ~= nil then return v end
    if key == "weapon" then
        local kit = ns.KITS[class]
        return kit and kit.on or false
    end
    if key == "main" or key == "off" or key == "imbue" then return nil end
    return true
end

function ns.SetClassPref(key, value)
    local class = playerClass()
    ns.db.classes[class] = ns.db.classes[class] or {}
    ns.db.classes[class][key] = value
    if ns.Refresh then ns.Refresh() end
end

-- Sharpening stones for a blade, weightstones for a mace or staff, both for anything else.
local BLADE = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }
local BLUNT = { [4] = true, [5] = true, [10] = true }
local function stonesFor(slot)
    local id = GetInventoryItemID("player", slot)
    local sub = id and select(13, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id))
    if BLADE[sub] then return ns.SHARP end
    if BLUNT[sub] then return ns.WEIGHT end
    local both = {}
    for _, id2 in ipairs(ns.SHARP) do both[#both + 1] = id2 end
    for _, id2 in ipairs(ns.WEIGHT) do both[#both + 1] = id2 end
    return both
end

-- What a hand ("main" or "off") gets: an item id, or as the second value an imbue spell. The
-- player's own pick comes first while it is in the bags (or known); auto = true skips it.
function ns.WeaponPick(hand, auto, class)
    class = class or playerClass()
    local kit = ns.KITS[class]
    if not kit then return nil end
    if kit.spells then
        local want = not auto and ns.ClassPref("imbue", class)
        if want and knows(want) then return nil, want end
        for _, id in ipairs(kit.spells) do
            if knows(id) then return nil, id end
        end
        return nil
    end
    local want = not auto and ns.ClassPref(hand, class)
    if want and itemCount(want) > 0 then return want end
    local level = UnitLevel("player") or 60
    for i, name in ipairs(kit.lists) do
        -- The first list waits for the kit's level (poisons at 20); stones are there before.
        if not (i == 1 and kit.level and level < kit.level) then
            local list = name == "STONES" and stonesFor(hand == "off" and OFF_HAND or MAIN_HAND) or ns[name]
            local id = firstInBags(list)
            if id then return id end
        end
    end
end

-- The food a click eats: the one the player set while it is in the bags, else the best one.
function ns.FoodPick(auto)
    return firstInBags(ns.FOOD, not auto and ns.db.foodItem or nil)
end

-- The class item reminders this character can use: { key, items, spells, spell (best known) }.
function ns.ClassItems(class)
    local out = {}
    for _, c in ipairs(ns.CLASS_ITEMS[class or playerClass()] or {}) do
        local spell
        for _, id in ipairs(c.spells) do
            if knows(id) then spell = id; break end
        end
        out[#out + 1] = { key = c.key, items = c.items, spells = c.spells, spell = spell }
    end
    return out
end

local function role()
    return UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") or "NONE"
end

function ns.Tracked(b)
    local v = ns.db and ns.db.track[b.key]
    if v == nil then
        if b.tank and role() == "TANK" then return true end
        return b.on ~= false
    end
    return v
end

-- The kind of place the character is in: world, dungeon, raid or pvp (a battleground or an arena).
ns.PLACE_KINDS = { "world", "dungeon", "raid", "pvp" }
function ns.PlaceKind()
    if not IsInInstance then return "world" end
    local inside, kind = IsInInstance()
    if not inside then return "world" end
    if kind == "raid" then return "raid" end
    if kind == "pvp" or kind == "arena" then return "pvp" end
    if kind == "party" or kind == "scenario" then return "dungeon" end
    return "world"
end

-- What is reminded where (owner's OK of 2026-12-13): one table. Its rows are the groups, its
-- columns the spots: the four kinds of place and, for the open world while the character rests,
-- cities and inns.
ns.GROUPS = { "class", "items", "kit", "checks", "alert" }
ns.SPOTS = { "world", "dungeon", "raid", "pvp", "city" }
local ALL = { world = true, dungeon = true, raid = true, pvp = true, city = true }
local INSIDE = { world = false, dungeon = true, raid = true, pvp = false, city = false }
ns.PLACE_DEFAULT = {
    class = ALL, checks = ALL, items = INSIDE, alert = INSIDE,
    kit = { world = false, dungeon = false, raid = true, pvp = false, city = false },
}
-- The spot the character is in now.
function ns.SpotNow()
    local kind = ns.PlaceKind()
    if kind == "world" and IsResting and IsResting() then return "city" end
    return kind
end
local function placeRow(group)
    if type(ns.db.places) ~= "table" then ns.db.places = {} end
    if type(ns.db.places[group]) ~= "table" then ns.db.places[group] = {} end
    return ns.db.places[group]
end
-- Is this group reminded in this spot? A broken or missing value is the default.
function ns.PlaceOn(group, spot)
    local def = ns.PLACE_DEFAULT[group]
    if not def or def[spot] == nil then return false end
    local v = placeRow(group)[spot]
    if type(v) ~= "boolean" then v = def[spot] end
    return v
end
function ns.SetPlace(group, spot, on)
    local def = ns.PLACE_DEFAULT[group]
    if not def or def[spot] == nil then return end
    placeRow(group)[spot] = on and true or false
    if ns.Refresh then ns.Refresh() end
end
function ns.GroupHere(group) return ns.PlaceOn(group, ns.SpotNow()) end
-- The spots a group is on in, in table order, and whether that is all of them.
function ns.PlacesOf(group)
    local out = {}
    for _, spot in ipairs(ns.SPOTS) do
        if ns.PlaceOn(group, spot) then out[#out + 1] = spot end
    end
    return out, #out == #ns.SPOTS
end
-- "Works in: Dungeons, Raids", for the line on each tab.
function ns.PlacesText(group)
    local list, all = ns.PlacesOf(group)
    if all then return L.WORKS_ALL end
    if #list == 0 then return L.WORKS_NONE end
    local names = {}
    for i, spot in ipairs(list) do names[i] = L["SPOT_" .. spot:upper()] end
    return L.WORKS_IN:format(table.concat(names, ", "))
end

-- Inside a dungeon or a raid?
local function inInstance()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid") or false
end

-- Older saves asked "where" six times (inWorld..inPvp, inRest, where, whereItems, kitIn, alert);
-- once, before the defaults are filled in, they become the table. A value the old save lacked
-- counts as its old default; "in a group" becomes everywhere.
local OLD_PLACE = { "inWorld", "inDungeon", "inRaid", "inPvp", "inRest", "where", "whereItems", "kitIn", "alert" }
function ns.MigratePlaces(db)
    local any = false
    for _, k in ipairs(OLD_PLACE) do if db[k] ~= nil then any = true end end
    if any and type(db.places) ~= "table" then
        local glob = { world = db.inWorld ~= false, dungeon = db.inDungeon ~= false, raid = db.inRaid ~= false,
                       pvp = db.inPvp ~= false }
        local function by(w, spot)
            if w == "instance" then return spot == "dungeon" or spot == "raid" end
            return true
        end
        local kitIn = type(db.kitIn) == "table" and db.kitIn or {}
        local whereItems = db.whereItems == nil and "instance" or db.whereItems
        local alert = db.alert == nil and "instance" or db.alert
        local t = { class = {}, items = {}, kit = {}, checks = {}, alert = {} }
        for spot, on in pairs(glob) do
            t.class[spot] = on and by(db.where, spot)
            t.checks[spot] = t.class[spot]
            t.items[spot] = on and by(whereItems, spot)
            local k = kitIn[spot]
            if type(k) ~= "boolean" then k = ns.PLACE_DEFAULT.kit[spot] end
            t.kit[spot] = on and k
            t.alert[spot] = alert ~= "off" and by(alert, spot)
        end
        local rest = db.inRest ~= false
        for _, g in ipairs({ "class", "items", "kit", "checks" }) do t[g].city = rest and t[g].world end
        t.alert.city = t.alert.world
        db.places = t
    end
    for _, k in ipairs(OLD_PLACE) do db[k] = nil end
end

-- What Gulli Buff Advisor says to use now, as reminders, in the spots of the kit's row of the
-- place table (raids at first); read through its public answer with every field checked.
-- Nothing without that addon.
-- (weapon slots, the camp and the fight slots never: a weapon needs its hand, the rest is for
-- the fight)
local KIT_SKIP = { main = true, off = true, imbue = true, imbue2 = true, camp = true, combat = true, health = true,
                   resource = true, prepot = true, rune = true, bomb = true }
-- The short word under a kit icon: what kind of thing it is, not "Kit".
local KIT_CAP = { flask = "CAP_KIT_FLASK", elixir1 = "CAP_KIT_ELIXIR", elixir2 = "CAP_KIT_ELIXIR",
                  elixir3 = "CAP_KIT_ELIXIR", elixir4 = "CAP_KIT_ELIXIR", elixir5 = "CAP_KIT_ELIXIR",
                  elixir6 = "CAP_KIT_ELIXIR", elixir7 = "CAP_KIT_ELIXIR", elixir8 = "CAP_KIT_ELIXIR", chili = "CAP_KIT_FOOD", blasted = "CAP_KIT_ELIXIR", drink = "CAP_KIT_DRINK", drink2 = "CAP_KIT_DRINK",
                  food = "CAP_KIT_FOOD", boss = "CAP_KIT_BOSS" }
-- The kinds the player can switch off one by one, in window order, and the kind of each kit slot.
ns.KIT_KINDS = { "flask", "elixir", "drink", "food", "boss" }
ns.KIT_KIND_ICON = {
    flask = "Interface\\Icons\\INV_Potion_62", elixir = "Interface\\Icons\\INV_Potion_32",
    drink = "Interface\\Icons\\INV_Drink_03", food = "Interface\\Icons\\INV_Misc_Food_15",
    boss = "Interface\\Icons\\INV_Potion_24",
}
local KIT_KIND = { flask = "flask", elixir1 = "elixir", elixir2 = "elixir", elixir3 = "elixir", elixir4 = "elixir",
                   elixir5 = "elixir", elixir6 = "elixir", elixir7 = "elixir", elixir8 = "elixir",
                   blasted = "elixir", chili = "food", drink = "drink", drink2 = "drink", food = "food", boss = "boss" }
local function kitSet(key)
    if type(ns.db[key]) ~= "table" then ns.db[key] = {} end
    return ns.db[key]
end
-- Is Buff Advisor there to ask? Its settings show only then.
function ns.HasKit()
    return type(GulliBuffAdvisor) == "table" and type(GulliBuffAdvisor.Missing) == "function"
end
function ns.KitKindOn(kind) return kitSet("kitOff")[kind] ~= true end
function ns.SetKitKind(kind, on)
    kitSet("kitOff")[kind] = (not on) and true or nil
    if ns.Refresh then ns.Refresh() end
end
function ns.KitItemOn(id) return kitSet("kitItemOff")[id] ~= true end
function ns.SetKitItem(id, on)
    if type(id) ~= "number" then return end
    kitSet("kitItemOff")[id] = (not on) and true or nil
    if ns.Refresh then ns.Refresh() end
end
-- The items switched off one by one, by id, for the window's list.
function ns.KitItemsOff()
    local out = {}
    for id, off in pairs(kitSet("kitItemOff")) do
        if type(id) == "number" and off == true then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

function ns.KitMissing()
    local out = {}
    local api = GulliBuffAdvisor
    if type(api) ~= "table" or type(api.Missing) ~= "function" then return out end
    if not ns.GroupHere("kit") then return out end
    local ok, list = pcall(api.Missing)
    if not ok or type(list) ~= "table" then return out end
    for _, m in ipairs(list) do
        if type(m) == "table" and type(m.slot) == "string" and type(m.item) == "number" and not KIT_SKIP[m.slot]
            and not (m.slot == "food" and ns.db.food) and not (m.optional and m.slot ~= "boss")
            and ns.KitKindOn(KIT_KIND[m.slot] or m.slot) and ns.KitItemOn(m.item) then
            local name = type(m.name) == "string" and m.name or ("item:" .. m.item)
            out[#out + 1] = { key = "KIT_" .. m.slot:upper(), text = L.KIT:format(name), cap = L[KIT_CAP[m.slot] or "CAP_KIT"],
                              icon = type(m.icon) == "string" and m.icon or itemIcon(m.item),
                              left = type(m.left) == "number" and m.left or nil,
                              act = { type = "item", item = "item:" .. m.item }, unsure = m.unsure == true,
                              kitItem = m.item, kitName = name }
        end
    end
    return out
end

-- The weakest equipped item, in percent of its durability; nil when nothing can break.
function ns.Durability()
    if not GetInventoryItemDurability then return nil end
    local low
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            local pct = cur / max * 100
            if not low or pct < low then low = pct end
        end
    end
    return low
end

-- Weapon subclass -> its skill line, for the weapon skill check (fishing poles have none).
ns.WEAPON_SKILL = { [0] = 44, [1] = 172, [2] = 45, [3] = 46, [4] = 54, [5] = 160, [6] = 229, [7] = 43,
                    [8] = 55, [10] = 136, [13] = 473, [15] = 173, [16] = 176, [18] = 226, [19] = 228 }
-- The slots whose weapon skill a class needs: casters fight with a wand, hunters at range,
-- druids in forms (no weapon skill); the melee classes only in their hands.
ns.MELEE_SLOTS = { 16, 17 }
ns.SKILL_SLOTS = { PRIEST = { 18 }, MAGE = { 18 }, WARLOCK = { 18 }, HUNTER = { 18 }, DRUID = {} }

local function skillLine(id)
    if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
    local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
    return ok and type(info) == "table" and info or nil
end

-- The equipped weapons the class fights with whose skill is more than `gap` points under its cap for the level:
-- { slot, item, skill, name, rank, max }, each skill once.
function ns.LowSkills(gap, class)
    local out, seen = {}, {}
    for _, slot in ipairs(ns.SKILL_SLOTS[class or playerClass()] or ns.MELEE_SLOTS) do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then
            local _, _, _, _, _, _, _, _, _, _, _, classID, sub = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
            local line = classID == ITEM_WEAPON and ns.WEAPON_SKILL[sub]
            local info = line and not seen[line] and skillLine(line)
            if info and info.maxRank and info.maxRank > 0 then
                seen[line] = true
                local rank = info.rank or 0
                if info.maxRank - rank > gap then
                    out[#out + 1] = { slot = slot, item = id, skill = line, name = info.name, rank = rank, max = info.maxRank }
                end
            end
        end
    end
    return out
end

-- Free slots in the general bags (not in a quiver, a soul bag or a herb bag).
function ns.FreeSlots()
    local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not get then return nil end
    local free = 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local n, kind = get(bag)
        if n and (kind == nil or kind == 0) then free = free + n end
    end
    return free
end

-- The spell a click on the pet icon casts: revive a dead hunter pet, else the pet the player picked.
local function petAction(class)
    if class == "HUNTER" and UnitExists("pet") and UnitIsDead("pet") and knows(REVIVE_PET) then
        return REVIVE_PET
    end
    if class == "WARLOCK" then
        local want = ns.db and ns.db.lockPet
        if want and knows(want) then return want end
    end
    return ns.PET_SPELL[class]
end

-- Applies a weapon item to the main hand.
local function weaponMacro(id)
    return { type = "macro", macrotext = "/use item:" .. id .. "\n/use " .. MAIN_HAND }
end

-- The class's buffs for the settings: { key, ids, on, known (a spell id or nil), name, icon }.
-- A racial buff (race = the second value of UnitRace) is listed only for that race or when known.
function ns.ClassBuffs(class)
    local out = {}
    local race = UnitRace and select(2, UnitRace("player"))
    for _, b in ipairs(ns.BUFFS[class or playerClass()] or {}) do
        local known
        for _, id in ipairs(b.ids) do
            if knows(id) then known = id; break end
        end
        if not b.race or known or b.race == race then out[#out + 1] = { key = b.key, ids = b.ids, on = b.on, tank = b.tank, stance = b.stance, known = known, name = L["BUFF_" .. b.key],
                          icon = spellIcon(known or b.ids[1]) } end
    end
    return out
end

-- The class checks besides buffs that this character can use.
function ns.Extras(class)
    class = class or playerClass()
    local e = {}
    if ns.KITS[class] then e.weapon = ns.KITS[class] end
    if ns.CLASS_ITEMS[class] then e.items = true end
    if class == "HUNTER" then e.ammo = true end
    if class == "WARLOCK" then e.shards = true end
    if ns.PET_SPELL[class] then e.pet = true end
    if class == "HUNTER" then e.petSkills = true; e.petFeed = true; e.hawks = not ns.HawksMoved() end
    return e
end

-- Is one of these spells the active form? true or false when the stance bar holds one of
-- them; nil when it does not, since then the bar says nothing about the buff.
function ns.FormOn(ids)
    if not GetShapeshiftForm then return nil end
    local n = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    if GetShapeshiftFormInfo then
        local names = {}
        for _, id in ipairs(ids) do
            local s = spellName(id)
            if s then names[s] = true end
        end
        -- The form the game names as active, when it says so plainly.
        local cur = GetShapeshiftForm()
        if secret(cur) then cur = nil end
        local onBar, blind
        for i = 1, n do
            local ok, _, active, _, sid = pcall(GetShapeshiftFormInfo, i)
            if not ok or secret(sid) then
                blind = true -- the game hides this slot: it may be the form
            elseif sid and names[spellName(sid) or ""] then
                onBar = true
                if cur == i then return true end
                if secret(active) then blind = true elseif active then return true end
            end
        end
        -- A hidden answer (a boss fight) is no proof that the form is off.
        if blind then return nil end
        if onBar then return false end
        return nil
    end
    -- An old client without the form's spell: any form counts.
    if n == 0 then return nil end
    return (GetShapeshiftForm() or 0) > 0
end

-- The player's own casts in this fight by spell name, so a buff cast while the game hides
-- auras is known to be on.
local fightCasts = {}
function ns.NoteCast(id)
    if not id or secret(id) or not InCombatLockdown() then return end
    local n = spellName(id)
    if n then fightCasts[n] = true end
end
function ns.CastInFight(ids)
    for _, id in ipairs(ids) do
        local n = spellName(id)
        if n and fightCasts[n] then return true end
    end
    return false
end
function ns.FightEnded() fightCasts = {} end

-- Is the moment of this swap now?
function ns.SwapMoment(w)
    if w.when == "mounted" then return (IsMounted and IsMounted()) and true or false end
    if w.instances and GetInstanceInfo then
        local id = select(8, GetInstanceInfo())
        if id and w.instances[id] then return true end
    end
    if w.maps and C_Map and C_Map.GetBestMapForUnit then
        local map = C_Map.GetBestMapForUnit("player")
        local seen = {}
        while map and not seen[map] do
            if w.maps[map] then return true end
            seen[map] = true
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            map = info and info.parentMapID
        end
    end
    return false
end

local function worn(id)
    local f = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
    if f then return f(id) and true or false end
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == id then return true end
    end
    return false
end
ns.Worn = worn

-- Whether `id` is one of a swap entry's items.
function ns.SwapOf(w, id)
    if not id then return false end
    for _, i in ipairs(w.items or { w.item }) do
        if i == id then return true end
    end
    return false
end

-- A swap entry's item: the one worn (and true), else the first of its items in the bags.
function ns.SwapItem(w)
    local list = w.items or { w.item }
    for _, i in ipairs(list) do
        if worn(i) then return i, true end
    end
    for _, i in ipairs(list) do
        if itemCount(i) > 0 then return i, false end
    end
    return nil, false
end

-- What this character's swaps took the place of: swap key -> { slot, item }. The saves are
-- account-wide, so it is kept per character: another one's login never drops it. What an older
-- version kept for the whole account goes to the first character that asks.
local function swapBack()
    local db = ns.db
    if type(db.swapBack) ~= "table" then db.swapBack = {} end
    local all = db.swapBack
    local guid = ns.Game.Plain(UnitGUID and UnitGUID("player") or nil) or "?"
    if type(all[guid]) ~= "table" then all[guid] = {} end
    local mine = all[guid]
    for _, w in ipairs(ns.SWAPS) do
        if all[w.key] ~= nil then
            if mine[w.key] == nil then mine[w.key] = all[w.key] end
            all[w.key] = nil
        end
        local b = mine[w.key]
        if b ~= nil and not (type(b) == "table" and type(b.item) == "number" and type(b.slot) == "number") then
            mine[w.key] = nil
        end
    end
    return mine
end
ns.SwapBack = swapBack

-- The swap entries: put the item on while its moment lasts, and what it took the place of back
-- after. The slot's item is noted when the icon shows, and kept once the swap item is worn.
function ns.Swaps()
    local out = {}
    local back = swapBack()
    for _, w in ipairs(ns.SWAPS) do
        local item, wearing = ns.SwapItem(w)
        local on = ns.SwapMoment(w)
        local b = back[w.key]
        if on and not wearing and item then
            local was = GetInventoryItemID("player", w.slot)
            ns.swapFrom = ns.swapFrom or {}
            ns.swapFrom[w.key] = not ns.SwapOf(w, was) and was or nil
            out[#out + 1] = { key = "SWAP_" .. w.key, text = L.SWAP_ON:format(itemName(item) or ("#" .. item)),
                              cap = L.CAP_SWAP, icon = itemIcon(item),
                              act = { type = "macro", macrotext = "/equipslot " .. w.slot .. " item:" .. item } }
        elseif wearing and not b and ns.swapFrom and ns.swapFrom[w.key] then
            back[w.key] = { slot = w.slot, item = ns.swapFrom[w.key] }
            ns.swapFrom[w.key] = nil
            b = back[w.key]
        end
        if b and not wearing then
            back[w.key] = nil -- taken off by hand: nothing to give back
        elseif b and not on and worn(b.item) then
            back[w.key] = nil
        elseif b and not on and itemCount(b.item) > 0 then
            out[#out + 1] = { key = "BACK_" .. w.key, text = L.SWAP_BACK:format(itemName(b.item) or ("#" .. b.item)),
                              cap = L.CAP_BACK, icon = itemIcon(b.item),
                              act = { type = "macro", macrotext = "/equipslot " .. b.slot .. " item:" .. b.item } }
        end
    end
    return out
end

-- What is missing now: { { key, text, icon, left } }, and as the second value why nothing is
-- checked ("off", "combat", "dead", "rest", "place") when that is so.
function ns.Missing()
    local out = {}
    local db = ns.db
    if not db.show then return out, "off" end
    -- In a fight the check still runs (a buff, form or weapon oil can be put on in combat), but
    -- the panel's secure icons cannot change; the second value tells the panel so.
    local fight = InCombatLockdown() and "combat" or nil
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return out, "dead" end
    if UnitOnTaxi and UnitOnTaxi("player") then return out, "taxi" end
    -- The place table: which groups are reminded in this spot. None of them: nothing to check.
    local here, items, checks = ns.GroupHere("class"), ns.GroupHere("items"), ns.GroupHere("checks")
    if not (here or items or checks or (db.kit and ns.HasKit() and ns.GroupHere("kit"))) then return out, "place" end
    local class = playerClass()
    local level = UnitLevel("player")
    local soon = (db.soonMin or 0) * 60
    local have, hidden = buffs()
    -- The game says when it hides auras (C_Secrets, a boss fight); a client without the call is
    -- taken as hiding them in every fight.
    -- It turns true at a boss pull before the fight starts, so it is asked out of a fight too.
    local hiding = fight and true
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and secret(v) then hiding = true
        elseif ok and v == true then hiding = true
        elseif ok and v == false and fight then hiding = false end
    end
    local told = hiding and C_Secrets and C_Secrets.ShouldAurasBeSecret and true
    local function look(name) return lookup(have, hidden, name, hiding) end
    local function cast(id) return { type = "spell", spell = spellName(id) } end
    for _, b in ipairs(here and ns.ClassBuffs(class) or {}) do
        if b.known and ns.Tracked(b) then
            local best, unsure
            for _, id in ipairs(b.ids) do
                local left = look(spellName(id))
                if left == UNSURE then unsure = true
                elseif left == false then best = false; break
                elseif left and (not best or left > best) then best = left end
            end
            if b.stance and best == nil then
                -- A stance is a form, not always an aura, and the game always tells the forms on the
                -- stance bar, so there no form is sure even in a fight. A buff that is not on the bar
                -- (Shadowform on some clients) is left to its aura.
                local on = ns.FormOn(b.ids)
                -- While the game says it hides auras, a form that reads as off is not sure either:
                -- Shadowform showed as gone on bosses although it was on.
                if on then best = false elseif on == false and not told then unsure = nil end
            end
            if best == nil and unsure and ns.CastInFight(b.ids) then
                best = false -- cast in this fight and the game hides the aura: it is on
            end
            local id1 = b.ids[1]
            if best ~= false and (ns.IsBounced(b.key) or ns.Covered("player", id1, soon)) then
                best = false -- a stronger effect is on: nothing to cast
            end
            if best == nil then
                out[#out + 1] = { key = b.key, text = b.name, icon = spellIcon(b.known), act = cast(b.known), unsure = unsure }
            elseif best and best < soon then
                out[#out + 1] = { key = b.key, text = b.name, icon = spellIcon(b.known), left = best, act = cast(b.known) }
            end
        end
    end
    local hasMain, mainLeft, _, _, hasOff, offLeft = GetWeaponEnchantInfo()
    local limit = math.max(60, soon) * 1000
    -- An answer the game hides is not a missing buff.
    local function weak(has, left)
        if secret(has) or secret(left) then return false end
        return not has or (left or 0) < limit
    end
    local kit = ns.KITS[class]
    if kit and ns.ClassPref("weapon", class) and here then
        local hands = { { "main", MAIN_HAND, hasMain, mainLeft, "WEAPON" } }
        if kit.off and offHandWeapon() then hands[2] = { "off", OFF_HAND, hasOff, offLeft, "WEAPON_OFF" } end
        for _, h in ipairs(hands) do
            local hand, slot, has, msLeft, key = h[1], h[2], h[3], h[4], h[5]
            if GetInventoryItemID("player", slot) and weak(has, msLeft) then
                local item, spell = ns.WeaponPick(hand, false, class)
                -- Nothing to ask for: an imbue not learned yet, poisons before their level.
                local fits = item or spell or not (kit.spells or (kit.level and level < kit.level))
                if fits then
                    local act = spell and cast(spell)
                        or item and { type = "macro", macrotext = "/use item:" .. item .. "\n/use " .. slot } or nil
                    out[#out + 1] = { key = key, text = L[key], left = has and msLeft and msLeft > 0 and msLeft / 1000 or nil,
                                      icon = spell and spellIcon(spell) or item and itemIcon(item) or ns.KIT_ICON[kit.kind],
                                      act = act, none = not (item or spell),
                                      cap = ns.KitCaption(hand, item, spell, kit.kind) }
                end
            end
        end
    end
    for _, c in ipairs(here and ns.ClassItems(class) or {}) do
        if c.spell and ns.ClassPref(c.key:lower(), class) and not firstInBags(c.items) then
            out[#out + 1] = { key = c.key, text = L[c.key], icon = spellIcon(c.spell), act = cast(c.spell) }
        end
    end
    local pet = ns.PET_SPELL[class]
    if db.pet and here and pet and knows(pet) and not (IsMounted and IsMounted())
        and (not UnitExists("pet") or UnitIsDead("pet")) then
        local id = petAction(class)
        out[#out + 1] = { key = "PET", text = L.PET, icon = spellIcon(id), act = cast(id) }
    end
    -- A hunter's pet that is not happy: a click casts Feed Pet with the food that suits it
    -- (the game layer's G.PetFood, the same as Simple Macros' feed macro). Feeding waits for the
    -- end of a fight, and a pet that is eating now is left alone.
    local hungry = class == "HUNTER" and db.petFeed and here and not fight and ns.PetHungry()
    if hungry then out[#out + 1] = hungry end
    -- A higher rank the hunter's pet can learn now: to teach, or its beast or trainer in this zone.
    if class == "HUNTER" and db.petSkills and here and ns.PetHints then
        for _, m in ipairs(ns.PetHints()) do out[#out + 1] = m end
    end
    if db.ammo and here and class == "HUNTER" then
        local n = GetInventoryItemCount("player", AMMO_SLOT) or 0
        if n < db.ammoMin then
            out[#out + 1] = { key = "AMMO", text = L.AMMO:format(n), icon = "Interface\\Icons\\INV_Ammo_Arrow_02",
                              buy = GetInventoryItemID("player", AMMO_SLOT), want = db.ammoMin - n }
        end
    end
    if db.shards and here and class == "WARLOCK" then
        local n = itemCount(SOUL_SHARD)
        if n < db.shardsMin then
            out[#out + 1] = { key = "SHARDS", text = L.SHARDS:format(n), icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02" }
        end
    end
    if db.food and items then
        local left = look(spellName(WELL_FED))
        local unsure = left == UNSURE
        if unsure then left = nil end
        if left == nil or (left and left < soon) then
            local id = ns.FoodPick()
            out[#out + 1] = { key = "FOOD", text = L.FOOD, icon = id and itemIcon(id) or "Interface\\Icons\\INV_Misc_Food_14",
                              left = left or nil, act = id and { type = "item", item = "item:" .. id } or nil, none = not id,
                              unsure = unsure }
        end
    end
    local attract = db.attractor and inInstance() and firstInBags(ns.ATTRACTORS)
    local aura = attract and spellName(ns.ATTRACT_BUFF)
    if aura then
        local left = look(aura)
        local unsure = left == UNSURE
        if unsure then left = nil end
        if left == nil or (left and left < soon) then
            out[#out + 1] = { key = "ATTRACTOR", text = L.ATTRACTOR:format(aura), cap = L.CAP_ATTRACTOR, icon = itemIcon(attract),
                              left = left or nil, act = { type = "item", item = "item:" .. attract }, unsure = unsure }
        end
    end
    -- Where the player wants the kit: what Gulli Buff Advisor's kit wants used now and the bags hold (flask, elixirs,
    -- firewater, the boss's protection). Weapons and food are this module's own reminders.
    if db.kit then
        for _, m in ipairs(ns.KitMissing()) do out[#out + 1] = m end
    end
    for i, c in ipairs(items and db.custom or {}) do
        local key = "CUSTOM" .. i
        if c.spell then
            local name = spellName(c.spell)
            local left = look(name)
            local unsure = left == UNSURE
            if unsure then left = nil end
            if name and knows(c.spell) and (left == nil or (left and left < soon)) then
                out[#out + 1] = { key = key, text = name, icon = spellIcon(c.spell), left = left or nil, act = cast(c.spell),
                                  unsure = unsure }
            end
        elseif c.kind == "count" then
            local n = itemCount(c.id)
            if n < (c.min or 1) then
                out[#out + 1] = { key = key, text = L.COUNT:format(itemName(c.id) or ("#" .. c.id), n, c.min or 1),
                                  cap = itemName(c.id) or ("#" .. c.id),
                                  icon = itemIcon(c.id), buy = c.id, want = (c.min or 1) - n }
            end
        else
            local buff = itemSpell(c.id)
            local left = look(buff)
            local unsure = left == UNSURE
            if unsure then left = nil end
            if left == nil or (left and left < soon) then
                local n = itemCount(c.id)
                out[#out + 1] = { key = key, text = itemName(c.id) or ("#" .. c.id), icon = itemIcon(c.id), left = left or nil,
                                  act = n > 0 and { type = "item", item = "item:" .. c.id } or nil, none = n == 0, unsure = unsure }
            end
        end
    end
    if checks and db.durability then
        local pct = ns.Durability()
        if pct and pct < db.durMin then
            out[#out + 1] = { key = "DURABILITY", text = L.DURABILITY:format(math.floor(pct)),
                              icon = "Interface\\Icons\\Trade_BlackSmithing" }
        end
    end
    if checks and db.weaponSkill then
        for _, w in ipairs(ns.LowSkills(db.skillGap or 25)) do
            out[#out + 1] = { key = "SKILL" .. w.skill, text = L.WEAPON_SKILL:format(w.name or "?", w.rank, w.max),
                              cap = L.CAP_SKILL, icon = itemIcon(w.item) }
        end
    end
    -- Equipping waits for the end of a fight, so a swap shows only out of one.
    if checks and db.gear and not fight then
        for _, m in ipairs(ns.Swaps()) do out[#out + 1] = m end
    end
    if checks and db.bags then
        local free = ns.FreeSlots()
        if free and free < db.bagsMin then
            out[#out + 1] = { key = "BAGS", text = L.BAGS:format(free), icon = "Interface\\Icons\\INV_Misc_Bag_08" }
        end
    end
    if db.others and here and IsInGroup and IsInGroup() then
        for _, o in ipairs(ns.OTHERS) do
            local mine = class == o.class
            local manaOK = not o.mana or not UnitPowerType or UnitPowerType("player") == 0
            if not mine and manaOK then
                local got
                for _, id in ipairs(o.ids) do
                    if look(spellName(id)) ~= nil then got = true; break end -- unsure: do not ask
                end
                if not got and (ns.IsBounced("ASK_" .. o.key) or ns.Covered("player", o.ids[1], soon)) then got = true end
                local who = not got and ns.GroupMember(o.class)
                if who then
                    out[#out + 1] = { key = "ASK_" .. o.key, text = L.ASK:format(L["BUFF_" .. o.key], who), cap = L["BUFF_" .. o.key],
                                      icon = spellIcon(o.ids[1]) }
                end
            end
        end
    end
    -- Out of a fight an unsure buff is never asked for; in a fight the panel keeps its icon as it was.
    if not fight then
        local sure = {}
        for _, m in ipairs(out) do if not m.unsure then sure[#sure + 1] = m end end
        out = sure
    end
    return out, fight
end

-- The pet's feed entry when the hunter's pet is out, alive, known to be content or unhappy and
-- not eating: { key = "PETFEED", text, icon, act, none, cap }; else nil.
function ns.PetHungry()
    if not knows(FEED_PET) or not (UnitExists and UnitExists("pet")) or (UnitIsDead and UnitIsDead("pet")) then return nil end
    local happy, dmg = ns.Game.PetHappiness()
    if not happy or happy >= 3 then return nil end
    local eating = spellName(FEED_PET_EFFECT)
    if eating and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "pet", eating)
        if ok and a then return nil end
    end
    if not dmg then dmg = happy == 2 and 100 or 75 end
    local food = ns.Game.PetFood()
    local feed = spellName(FEED_PET)
    return { key = "PETFEED", text = L.PETFEED:format(dmg), cap = L.CAP_PETFEED,
             icon = food and itemIcon(food) or spellIcon(FEED_PET), none = not food,
             act = food and feed and { type = "macro", macrotext = "/cast " .. feed .. "\n/use item:" .. food } or nil }
end

-- The name of a living, online group member of this class, or nil.
function ns.GroupMember(class)
    local raid = IsInRaid and IsInRaid()
    local n = raid and GetNumGroupMembers() or (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0)
    for i = 1, n do
        local unit = (raid and "raid" or "party") .. i
        local _, c = UnitClass(unit)
        local name = UnitName(unit)
        if name and not (secret(c) or secret(name)) and c == class then
            local me, there, dead = UnitIsUnit(unit, "player"), UnitIsConnected(unit), UnitIsDeadOrGhost(unit)
            if not (secret(me) or secret(there) or secret(dead)) and there and not me and not dead then return name end
        end
    end
end

-- The reminders that were not there at the last call, for the sound and the line on screen.
local seen = {}
function ns.NewOnes(list)
    local now, out = {}, {}
    for _, m in ipairs(list) do
        now[m.key] = true
        if not seen[m.key] and not m.sample then out[#out + 1] = m end
    end
    seen = now
    return out
end

-- Custom reminders: an item (its buff, or a count to keep in the bags) or a spell, by id.
function ns.AddItem(id)
    id = tonumber(id)
    if not id then return false end
    for _, c in ipairs(ns.db.custom) do if c.id == id then return false end end
    local kind = itemSpell(id) and "buff" or "count"
    table.insert(ns.db.custom, { id = id, kind = kind, min = kind == "count" and 5 or nil })
    if ns.Refresh then ns.Refresh() end
    return true
end

function ns.AddSpell(id)
    id = tonumber(id)
    if not id or not spellName(id) or passive(id) then return false end
    for _, c in ipairs(ns.db.custom) do if c.spell == id then return false end end
    table.insert(ns.db.custom, { spell = id })
    if ns.Refresh then ns.Refresh() end
    return true
end

function ns.RemoveCustom(i)
    table.remove(ns.db.custom, i)
    if ns.Refresh then ns.Refresh() end
end

function ns.SetCustom(i, field, value)
    local c = ns.db.custom[i]
    if not c then return end
    c[field] = value
    if field == "kind" and value == "count" and not c.min then c.min = 5 end
    if ns.Refresh then ns.Refresh() end
end

-- At an open vendor, buys what a count reminder lacks: only for money, never more than the money
-- pays or the vendor has. Something sold in fixed stacks (arrows) goes by whole stacks, one per
-- call. Returns how many it bought.
function ns.Buy(m)
    if not (m and m.buy and m.want and m.want > 0) then return 0 end
    if not (MerchantFrame and MerchantFrame:IsShown()) or not GetMerchantNumItems then return 0 end
    for i = 1, GetMerchantNumItems() do
        if GetMerchantItemID(i) == m.buy then
            local price, per, has, other
            if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                local t = C_MerchantFrame.GetItemInfo(i)
                if t then price, per, has, other = t.price, t.stackCount, t.numAvailable, t.hasExtendedCost end
            elseif GetMerchantItemInfo then
                local _
                _, _, price, per, has, _, _, other = GetMerchantItemInfo(i)
            end
            if other or not price or price <= 0 then return 0 end -- another currency: the player's own click
            per = math.max(1, per or 1)
            local lots = math.min(math.ceil(m.want / per), math.floor(ns.Game.PlayerMoney() / price))
            if has and has >= 0 then lots = math.min(lots, has) end
            if per > 1 then
                for _ = 1, lots do BuyMerchantItem(i) end
                return math.max(0, lots) * per
            end
            local want = lots
            local stack = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or want
            local bought = 0
            while want > 0 do
                local n = math.min(want, math.max(1, stack))
                BuyMerchantItem(i, n)
                bought, want = bought + n, want - n
            end
            return bought
        end
    end
    return 0
end

-- The icon of the class's pet summon, from the game.
function ns.PetIcon()
    local id = ns.PET_SPELL[playerClass()]
    return id and spellIcon(id) or nil
end

-- Every icon the panel can show for this character, for the unlocked panel to place it.
function ns.Sample()
    local out = {}
    local class = playerClass()
    for _, b in ipairs(ns.ClassBuffs(class)) do
        if b.known and ns.Tracked(b) then out[#out + 1] = { key = b.key, text = b.name, icon = b.icon, sample = true } end
    end
    local e = ns.Extras(class)
    if e.weapon and ns.ClassPref("weapon", class) then
        local item, spell = ns.WeaponPick("main", false, class)
        out[#out + 1] = { key = "WEAPON", text = L.WEAPON, sample = true,
                          cap = ns.KitCaption("main", item, spell, e.weapon.kind),
                          icon = spell and spellIcon(spell) or item and itemIcon(item) or ns.KIT_ICON[e.weapon.kind] }
        if e.weapon.off and offHandWeapon() then
            item = ns.WeaponPick("off", false, class)
            out[#out + 1] = { key = "WEAPON_OFF", text = L.WEAPON_OFF, sample = true,
                              cap = ns.KitCaption("off", item, nil, e.weapon.kind),
                              icon = item and itemIcon(item) or ns.KIT_ICON[e.weapon.kind] }
        end
    end
    for _, c in ipairs(ns.ClassItems(class)) do
        if c.spell and ns.ClassPref(c.key:lower(), class) then
            out[#out + 1] = { key = c.key, text = L[c.key], icon = spellIcon(c.spell), sample = true }
        end
    end
    if e.pet and ns.db.pet then out[#out + 1] = { key = "PET", text = L.PET, icon = spellIcon(ns.PET_SPELL[class]), sample = true } end
    if e.petSkills and ns.db.petSkills then
        out[#out + 1] = { key = "PETSKILL", text = L.OPT_PETSKILLS, icon = ns.OPT_ICON.petSkills, sample = true }
    end
    if e.petFeed and ns.db.petFeed then
        out[#out + 1] = { key = "PETFEED", text = L.OPT_PETFEED, cap = L.CAP_PETFEED, icon = spellIcon(FEED_PET), sample = true }
    end
    if e.ammo and ns.db.ammo then out[#out + 1] = { key = "AMMO", text = L.OPT_AMMO, icon = "Interface\\Icons\\INV_Ammo_Arrow_02", sample = true } end
    if e.shards and ns.db.shards then out[#out + 1] = { key = "SHARDS", text = L.OPT_SHARDS, icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02", sample = true } end
    if ns.db.food then
        local id = ns.FoodPick()
        out[#out + 1] = { key = "FOOD", text = L.FOOD, icon = id and itemIcon(id) or "Interface\\Icons\\INV_Misc_Food_14", sample = true }
    end
    for i, c in ipairs(ns.db.custom) do
        out[#out + 1] = { key = "CUSTOM" .. i, text = c.spell and spellName(c.spell) or itemName(c.id) or "?",
                          icon = c.spell and spellIcon(c.spell) or itemIcon(c.id), sample = true }
    end
    if #out == 0 then out[1] = { key = "SAMPLE", text = L.TITLE, icon = "Interface\\AddOns\\Gulli-Reminders\\icon", sample = true } end
    return out
end

-- "12m", "45s": time left on an icon.
function ns.Short(sec)
    if not sec then return "" end
    if sec >= 60 then return math.floor(sec / 60 + 0.5) .. "m" end
    return math.max(0, math.floor(sec)) .. "s"
end

-- Every setting changes here, so the panel and the window follow at once.
function ns.SetPref(key, value)
    ns.db[key] = value
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshHawks then ns.RefreshHawks() end
end

function ns.SetTracked(key, on)
    ns.db.track[key] = on and true or false
    if ns.Refresh then ns.Refresh() end
end

local pending, quick = false, false
local function soon()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        if ns.Refresh then ns.Refresh() end
    end)
end

-- A buff of yours came or went: show it on the next frame (one refresh for a burst of auras).
local function atOnce()
    if quick then return end
    quick = true
    C_Timer.After(0, function()
        quick = false
        if ns.Refresh then ns.Refresh() end
    end)
end

-- What a broken or an older save may hold where the code reads it as something else (the skin's
-- FillDefaults looks only at the top of the table): a setting of another kind is its default
-- again, an entry nothing can use goes, the rest stays.
local ANCHOR = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
                 BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local function number(v) return type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function keepOnly(t, fits)
    for k, v in pairs(t) do if not fits(v, k) then t[k] = nil end end
end
local HAND_PICK = { main = true, off = true, imbue = true }
function ns.Mend(db)
    for k, v in pairs(ns.DEFAULTS) do
        if type(db[k]) ~= type(v) then db[k] = type(v) == "table" and {} or v end
    end
    for _, k in ipairs({ "track", "petOff", "kitOff", "kitItemOff" }) do
        keepOnly(db[k], function(v) return type(v) == "boolean" end)
    end
    keepOnly(db.classes, function(t) return type(t) == "table" end)
    for _, t in pairs(db.classes) do
        keepOnly(t, function(v, k)
            if HAND_PICK[k] then return number(v) end
            return type(v) == "boolean"
        end)
    end
    local list = {}
    for _, c in ipairs(db.custom) do
        if type(c) == "table" and (number(c.spell) or number(c.id)) then
            if not number(c.spell) then
                c.spell = nil
                if c.kind ~= "count" then c.kind = "buff" end
                if not number(c.min) then c.min = c.kind == "count" and 5 or nil end
            end
            list[#list + 1] = c
        end
    end
    db.custom = list
    if not number(db.foodItem) then db.foodItem = nil end
    local p = db.point
    if not (type(p) == "table" and ANCHOR[p[1]] and number(p[2]) and number(p[3]) and (p[4] == nil or ANCHOR[p[4]])) then
        db.point = nil
    end
    local h = db.hawkPoint
    if not (type(h) == "table" and ANCHOR[h[1]] and ANCHOR[h[2]] and number(h[3]) and number(h[4])) then
        db.hawkPoint = nil
    end
end

local function migrate(db)
    if db.buffs == false and next(db.track) == nil then
        for _, list in pairs(ns.BUFFS) do
            for _, b in ipairs(list) do db.track[b.key] = false end
        end
    end
    -- The old "not in towns" switch hid every icon in a capital; the new default shows them.
    db.buffs, db.notResting = nil, nil
    -- Frames on the screen start hidden: older saves hide the panel once. The hub's Unlock
    -- mode places it now, so the panel has no lock of its own.
    if not db.hudHidden then db.show, db.hudHidden = false, true end
    db.locked = nil
    -- The weapon switches became class settings: poisons and imbues kept their switch, the
    -- old "oils and stones for any class" switch turns the other classes' weapon check on.
    if db.weapon ~= nil or db.anyWeapon ~= nil or db.imbue ~= nil then
        local function set(class, key, v)
            db.classes[class] = db.classes[class] or {}
            if db.classes[class][key] == nil then db.classes[class][key] = v end
        end
        if db.weapon == false then set("ROGUE", "weapon", false); set("SHAMAN", "weapon", false) end
        if db.anyWeapon == true then
            for class in pairs(ns.KITS) do
                if class ~= "ROGUE" and class ~= "SHAMAN" then set(class, "weapon", true) end
            end
        end
        if type(db.imbue) == "number" or type(db.imbue) == "string" then set("SHAMAN", "imbue", db.imbue) end
        db.weapon, db.anyWeapon, db.imbue = nil, nil, nil
    end
end

-- The hub's Unlock mode: the panel shows every icon it can show, to be placed.
ns.moving = false
function ns.Move(on)
    ns.moving = on and true or false
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshHawks then ns.RefreshHawks() end
end

-- Opens the hub's Unlock mode, when the hub is there.
function ns.Unlock()
    if GulliToolkit and GulliToolkit.Unlock then return GulliToolkit.Unlock() end
    return false
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2, a3)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliRemindersDB) ~= "table" then GulliRemindersDB = {} end
        ns.db = GulliRemindersDB
        ns.MigratePlaces(ns.db)
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        ns.Mend(ns.db)
        migrate(ns.db)
        if ns.PetInit then ns.PetInit() end
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UNIT_AURA", "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_DELAYED",
                             "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_UPDATE_RESTING", "UNIT_PET",
                             "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_ALIVE", "SPELLS_CHANGED",
                             "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA", "UPDATE_INVENTORY_DURABILITY",
                             "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_ROLES_ASSIGNED", "UI_ERROR_MESSAGE",
                             "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "ZONE_CHANGED",
                             "UNIT_SPELLCAST_SUCCEEDED", "UNIT_HAPPINESS" }) do
            self:RegisterEvent(e)
        end
        -- The hawks sit in the totem slots; a client without the event still has the casts.
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid("PLAYER_TOTEM_UPDATE") then
            pcall(self.RegisterEvent, self, "PLAYER_TOTEM_UPDATE")
        end
        -- Buffs and weapon buffs run out without an event.
        C_Timer.NewTicker(10, soon)
        return
    end
    if event == "PLAYER_TOTEM_UPDATE" then
        if ns.OnHawkTotem then ns.OnHawkTotem() end
        if ns.RefreshHawks then ns.RefreshHawks() end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" and a1 == "player" and ns.OnHawkCast and ns.OnHawkCast(a3, a2) then
        if ns.RefreshHawks then ns.RefreshHawks() end
    end
    if event == "PLAYER_DEAD" and ns.HawksGone then ns.HawksGone() end
    if event == "PLAYER_REGEN_DISABLED" and ns.HawksFightStart then ns.HawksFightStart() end
    if event == "PLAYER_ENTERING_WORLD" then ns.DropHawkFrame() end
    if (event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD")
        and ns.RefreshHawks then ns.RefreshHawks() end
    if (event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" or event == "UNIT_SPELLCAST_SUCCEEDED")
        and a1 ~= "player" then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not InCombatLockdown() then return end
        ns.NoteCast(a3)
        atOnce()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then ns.FightEnded() end
    if event == "UI_ERROR_MESSAGE" then
        if not ns.OnError(a2) then return end
    end
    if event == "PLAYER_REGEN_DISABLED" then
        if ns.Refresh then ns.Refresh() end -- the last layout before the lockdown
        return
    end
    if event == "UNIT_AURA" then atOnce(); return end
    soon()
end)

SLASH_GULLIREMINDERS1 = "/grm"
SLASH_GULLIREMINDERS2 = "/gullireminders"
SlashCmdList.GULLIREMINDERS = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "unlock" or msg == "move" then
        if not ns.Unlock() then print("|cff9ad0ffGulli-Reminders|r: " .. L.NEEDS_HUB) end
    elseif msg == "reset" then
        ns.SetPref("point", nil)
    elseif msg:match("^item%s") or msg:match("^spell%s") then
        -- /grm item <id or link>, /grm spell <id>
        local kind, rest = msg:match("^(%a+)%s+(.+)$")
        local id = tonumber(rest:match("item:(%d+)") or rest:match("spell:(%d+)") or rest:match("(%d+)"))
        local ok = id and (kind == "item" and ns.AddItem(id) or kind == "spell" and ns.AddSpell(id))
        print("|cff9ad0ffGulli-Reminders|r: " .. (ok and L.ADDED or L.NOT_ADDED))
    else
        ns.Toggle()
    end
end

function GulliReminders_Toggle() ns.Toggle() end

-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    show = "Interface\\Icons\\Spell_Holy_MindVision",
    mainHand = "Interface\\Icons\\INV_Sword_04",
    offHand = "Interface\\Icons\\INV_Weapon_ShortBlade_05",
    foodItem = "Interface\\Icons\\INV_Misc_Food_15",
    food = "Interface\\Icons\\INV_Misc_Food_14",
    durability = "Interface\\Icons\\Trade_BlackSmithing",
    bags = "Interface\\Icons\\INV_Misc_Bag_08",
    weaponSkill = "Interface\\Icons\\Ability_MeleeDamage",
    gear = "Interface\\Icons\\Ability_Mount_RidingHorse",
    others = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
    where = "Interface\\Icons\\INV_Misc_Map_01",
    alert = "Interface\\Icons\\INV_Misc_Bell_01",
    ammo = "Interface\\Icons\\INV_Ammo_Arrow_02",
    petSkills = "Interface\\Icons\\Ability_Hunter_BeastCall02",
    petFeed = "Interface\\Icons\\Ability_Hunter_BeastTraining",
    attractor = "Interface\\Icons\\Spell_Arcane_ArcanePotency",
    kit = "Interface\\Icons\\INV_Potion_97",
    shards = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02",
    soonMin = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    size = "Interface\\Icons\\INV_Misc_Spyglass_03",
    alpha = "Interface\\Icons\\Spell_Magic_LesserInvisibilty",
    labels = "Interface\\Icons\\INV_Misc_Note_01",
    vertical = "Interface\\Icons\\Ability_Rogue_Sprint",
    hawks = "Interface\\Icons\\Ability_Hunter_Pet_Owl",
}

-- The same switches as in the window, so the Gulli Toolkit hub can show them.
local function option(key, label)
    return { label = label, icon = ns.OPT_ICON[key], get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) if ns.db then ns.SetPref(key, on and true or false) end end }
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    local frames = { { key = "panel", label = ns.L.FR_PANEL, icon = ns.OPT_ICON.show,
                       get = function() return ns.db ~= nil and ns.db.show == true end,
                       set = function(on) if ns.db then ns.SetPref("show", on and true or false) end end,
                       frame = function() return ns.PanelFrame and ns.PanelFrame() end } }
    -- A hunter's hawk bar: only a hunter gets it in the Unlock mode.
    local _, class = UnitClass("player")
    if class == "HUNTER" then
        frames[2] = { key = "hawks", label = ns.L.FR_HAWKS, icon = ns.OPT_ICON.hawks,
                      get = function() return ns.db ~= nil and ns.db.hawks == true end,
                      set = function(on) if ns.db then ns.SetPref("hawks", on and true or false) end end,
                      frame = function() return ns.HawkFrame and ns.HawkFrame() end }
    end
    -- With Gulli Combat its bar is the one to place. Combat may load after this file.
    function ns.DropHawkFrame() if ns.HawksMoved() then frames[2] = nil end end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliRemindersDB", keys = ns.DEFAULTS, also = { "columnMax" } } } end,
        key = "Reminders",
        icon = "Interface\\AddOns\\Gulli-Reminders\\icon",
        slash = "/grm",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = {
            option("food", ns.L.OPT_FOOD),
            option("durability", ns.L.OPT_DURABILITY),
        },
        frames = frames,
        move = function(on) ns.Move(on) end,
        reset = function()
            if not ns.db then return end
            for k in pairs(ns.db) do ns.db[k] = nil end
            for k, v in pairs(ns.DEFAULTS) do ns.db[k] = type(v) == "table" and {} or v end
            ns.db.hudHidden = true
            if ns.PetDirty then ns.PetDirty() end
            if ns.Refresh then ns.Refresh() end
            if ns.PlaceHawks then ns.PlaceHawks() end
            if ns.RefreshHawks then ns.RefreshHawks() end
            if ns.RebuildWindow then ns.RebuildWindow() end
        end,
        summary = function()
            if not ns.db then return nil end
            local list, why = ns.Missing()
            if why then return nil end
            if #list == 0 then return ns.L.STATUS_NONE end
            return ns.L.SUMMARY:format(#list)
        end,
    })
end

-- What other addons may ask (api 1): the hawk bar's switch and place, which Gulli Combat takes over
-- once. A copy; nil before the settings are there.
GulliReminders = { api = 1, HawkBar = function()
    if not ns.db then return nil end
    local p = ns.db.hawkPoint
    return { shown = ns.db.hawks == true, point = type(p) == "table" and { p[1], p[2], p[3], p[4] } or nil }
end }
