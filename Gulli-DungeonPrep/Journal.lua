-- The journal part: each dungeon's bosses and rares (from JournalData.lua, collected from
-- Wowhead's WoW Forever pages), their loot with drop chances, the wishlist with its alert, the
-- player's own kills and drops (which add loot the table lacks; the chances are always
-- Wowhead's, owner's word of 2026-12-15), the notes, the warning on entering a dungeon with quests not taken,
-- and the guide that pins one stop of the quest route after another.

local ADDON, ns = ...
local L = ns.L

local function data() return ns.Data or {} end

-- Boss names in the client's language (owner's request of 2026-12-19): JournalNames_<lang>.lua
-- holds the game's own names and titles, read from Wowhead's WoW Forever pages in that language
-- (Polish is ours, since the game has no Polish client). `boss` is the name of the journal's entry
-- ("A and B" for two bosses fought as one), `npc` the creature's own name where the entry's
-- differs, `tag` the title under the name. Anything missing is the data's English one.
local function names(kind)
    local l10n = data().L
    local t = type(l10n) == "table" and l10n[kind]
    return type(t) == "table" and t or nil
end

function ns.BossName(npc, english)
    local t = names("boss")
    local v = t and t[npc]
    return type(v) == "string" and v ~= "" and v or english
end

-- The creature's own name (a partner of a merged entry, the target macro's fallback).
function ns.BossCreatureName(npc, english)
    local t = names("npc")
    local v = t and t[npc]
    if type(v) == "string" and v ~= "" then return v end
    -- the entry's name is the creature's own unless the data names the entry apart
    local also = (data().also or {})[npc]
    if also then return english end
    return ns.BossName(npc, english)
end

function ns.BossTag(npc, english)
    if not english or english == "" then return english or "" end
    local t = names("tag")
    local v = t and t[npc]
    return type(v) == "string" and v ~= "" and v or english
end

local function db(field)
    if not ns.db then return {} end
    ns.db[field] = ns.db[field] or {}
    return ns.db[field]
end

-- Game API wrappers.
local function itemInfo(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, link, quality, ilvl, _, _, _, _, equipLoc, icon = get(id)
    if not name then ns.AskItem(id) end
    return name, link, quality, ilvl, equipLoc, icon
end
local function itemInstant(id)
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not get then return nil end
    local _, _, _, equipLoc, icon, classID, subclassID = get(id)
    return classID, subclassID, equipLoc, icon
end
local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id) or nil
end
local secret = ns.Game.Secret

-- The npc id inside a creature GUID ("Creature-0-1-2-3-<npc>-<spawn>"), or nil.
function ns.NpcOf(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

-- Every boss and rare by npc id: { key (dungeon), row }.
local byNpc
local function npcIndex()
    if byNpc then return byNpc end
    byNpc = {}
    for key, list in pairs(data().boss or {}) do
        for _, b in ipairs(list) do byNpc[b[1]] = { key = key, row = b } end
    end
    return byNpc
end
function ns.BossDungeon(npc)
    local x = npcIndex()[npc]
    return x and x.key
end

-- Two bosses the list shows as one entry (D.also): the npc that entry is named by, for either.
-- Creatures of a fight that the data does not list, which stand for its boss: the spirits that
-- rise from Jarien and Sothos (16103, 16104), so a spirit's corpse or a look at it counts too.
-- By AllTheThings' WoW Forever raids (2026-12-30): Astraea of the Time-Lost Battalion, Stormwraith
-- beside Sylvestris, and Sonya Darkhallow's other id.
ns.KILL_ALIAS = { [16103] = 16102, [16104] = 16102,
                  [261790] = 250081, [250071] = 257638, [259912] = 278397 }
-- Objects that hold a boss's loot: the chest that comes after Jarien and Sothos both died
-- (Sothos and Jarien's Heirlooms, 181083, owner's report of 2026-12-09). Opening it is the kill.
-- By AllTheThings too: Nythus' Dreambound Cache, Del'lynar's Effects, Sonya's Cache of the Warden.
ns.LOOT_OBJECTS = { [181083] = 16102, [673725] = 250078, [665113] = 259911, [651023] = 278397 }
function ns.ObjectBoss(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "GameObject" then return nil end
    return ns.LOOT_OBJECTS[tonumber(id) or 0]
end
local mainOf
function ns.BossMain(npc)
    if not mainOf then
        mainOf = {}
        for alias, main in pairs(ns.KILL_ALIAS) do mainOf[alias] = main end
        for main, list in pairs(data().also or {}) do
            for _, a in ipairs(list) do mainOf[a[1]] = main end
        end
    end
    return mainOf[npc] or npc
end

-- Small bosses the list folds into one row (D.group): { dungeon, key, npcs, reals, one } of the
-- group a boss is in. reals: -1 each gives its Real, 1 one for the whole group, 0 none; `one`:
-- the group is one stop of a run (the arena, the balcony), not a boss each.
local groupOf
function ns.BossGroup(npc)
    if not groupOf then
        groupOf = {}
        for key, list in pairs(data().group or {}) do
            for _, g in ipairs(list) do
                local x = { dungeon = key, key = g[1], npcs = g[2], reals = g[3], one = g[3] ~= -1 }
                for _, n in ipairs(g[2]) do groupOf[n] = x end
            end
        end
    end
    return groupOf[npc]
end
function ns.GroupName(g) return ns.L["GROUP_" .. g.key] end

-- The model of a boss the data has none for: the display id the game showed for that unit,
-- read once through a hidden model (SetUnit, then GetDisplayInfo) and kept in `models`, so
-- the boss shows its model from then on, and the ids can go into the data for everyone.
function ns.SeenModel(npc) return ns.db and ns.db.models and ns.db.models[npc] end
function ns.DisplayOf(row)
    local d = row[6] or 0
    if d > 0 then return d end
    return ns.SeenModel(row[1]) or 0
end

-- The hidden model sits on the screen (a model off the screen never loads), and the game loads
-- a unit's model a moment after SetUnit: GetDisplayInfo is 0 until then, so it is asked again
-- after ns.MODEL_WAIT seconds, up to ns.MODEL_TRIES times, while the unit is still that NPC.
ns.MODEL_WAIT, ns.MODEL_TRIES = 0.4, 6
local reader
local function newReader()
    if reader then return reader end
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent)
    if not ok or type(m) ~= "table" then return nil end
    reader = m
    if m.SetSize then m:SetSize(4, 4) end
    if m.SetAlpha then m:SetAlpha(0) end
    if m.EnableMouse then m:EnableMouse(false) end
    if m.SetPoint then m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0) end
    return m
end
local function displayNow()
    if not (reader and reader.GetDisplayInfo) then return nil end
    local fine, id = pcall(reader.GetDisplayInfo, reader)
    if not fine or type(id) ~= "number" or secret(id) or id <= 0 then return nil end
    return id
end

local function npcIn(unit)
    local guid = UnitGUID(unit)
    if secret(guid) then return nil end
    return ns.NpcOf(guid)
end

local reading   -- the NPC the hidden model is loading now
local function keep(npc, id)
    db("models")[npc] = id
    reading = nil
    if reader and reader.ClearModel then pcall(reader.ClearModel, reader) end
    if ns.Refresh then ns.Refresh() end
end

-- Notes the model of a boss in `unit` (target, mouseover, a nameplate, boss1..) once, when the
-- data lacks it. Behind the learn switch, like the kills.
function ns.NoteModel(unit)
    if type(unit) ~= "string" or not ns.Get("learn") or not UnitGUID then return end
    local npc = npcIn(unit)
    local x = npc and npcIndex()[npc]
    if not x or (x.row[6] or 0) > 0 or ns.SeenModel(npc) or reading == npc then return end
    local m = newReader()
    if not (m and m.SetUnit and m.GetDisplayInfo) then return end
    if m.Show then m:Show() end
    if not pcall(m.SetUnit, m, unit) then return end
    local id = displayNow()
    if id then keep(npc, id) return end
    if not (C_Timer and C_Timer.After) then return end
    reading = npc
    local tries = 0
    local function again()
        if reading ~= npc then return end
        id = displayNow()
        if id then keep(npc, id) return end
        tries = tries + 1
        if tries >= ns.MODEL_TRIES then reading = nil return end
        -- The model may have been dropped: set it again while the unit still is that NPC.
        if npcIn(unit) == npc then pcall(m.SetUnit, m, unit) end
        C_Timer.After(ns.MODEL_WAIT, again)
    end
    C_Timer.After(ns.MODEL_WAIT, again)
end

-- A boss's health (owner's request of 2026-12-12): what the game itself showed on the boss
-- (`health` by npc, noted by ns.NoteHealth), else the data's D.health[npc] = { health, source }:
-- "w" Wowhead's WoW Forever page (the classic number where WoW Forever kept the boss), "l" the
-- damage the boss took in a kill on Warcraft Logs (a raid hides its bosses' health from addons,
-- so only a log can tell; an estimate, shown with "about"). Returns health, source ("seen",
-- "w", "l") and the data's extra (the raid size of a log, its kills).
function ns.Health(npc)
    local all = ns.db and ns.db.health
    local seen = type(all) == "table" and all[npc]
    if type(seen) == "number" and seen > 0 then return seen, "seen" end
    local h = (data().health or {})[npc]
    if type(h) == "table" and type(h[1]) == "number" and h[1] > 0 then return h[1], h[2], h end
    return nil
end

-- The health as the page's line: digits in groups (the game's own BreakUpLargeNumbers, in the
-- client's way), a log's number rounded to thousands and said as "about".
function ns.HealthText(hp, src)
    if type(hp) ~= "number" or hp <= 0 then return nil end
    if src == "l" then hp = math.floor(hp / 1000 + 0.5) * 1000 end
    hp = math.floor(hp)
    local s
    if BreakUpLargeNumbers then s = BreakUpLargeNumbers(hp) end
    if type(s) ~= "string" then
        s = tostring(hp)
        repeat
            local n
            s, n = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        until n == 0
    end
    return (src == "l" and ns.L.HP_ABOUT or ns.L.HP):format(s)
end

-- What the health line's tooltip says about where the number comes from. A log's row may name
-- the raid size and the kills it was read from (D.health's third and fourth values) and a note
-- (fifth, a HP_NOTE_<KEY> text) where the number is not the plain health bar.
function ns.HealthTip(src, row)
    local L = ns.L
    if src == "seen" then return L.HP_SEEN end
    if src == "l" then
        local text = L.HP_LOG:format((row and row[3]) or 20, (row and row[4]) or 1)
        local note = row and row[5] and L["HP_NOTE_" .. row[5]]
        if note then text = text .. "\n\n" .. note end
        local cut = row and tonumber(row[6])
        if cut and cut > 0 and cut < 100 then text = text .. "\n\n" .. L.HP_CUT:format(cut) end
        return text
    end
    return L.HP_WOWHEAD
end

-- A boss's creature type (owner's request of 2026-12-12), Wowhead's id that the game uses too:
-- 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead, 7 Humanoid, 8 Critter,
-- 9 Mechanical, 10 not specified, 11 Totem, 12 Non-combat Pet, 13 Gas Cloud, 14 Wild Pet,
-- 15 Aberration. A picture for each; a type without one shows nothing.
ns.CREATURE_ICON = {
    [1] = "Interface\\Icons\\Ability_Hunter_Pet_Wolf",
    [2] = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    [3] = "Interface\\Icons\\Spell_Shadow_Metamorphosis",
    [4] = "Interface\\Icons\\Spell_Frost_SummonWaterElemental",
    [5] = "Interface\\Icons\\Ability_Racial_Avatar",
    [6] = "Interface\\Icons\\Spell_Shadow_RaiseDead",
    [7] = "Interface\\Icons\\Achievement_Character_Human_Male",
    [8] = "Interface\\Icons\\INV_Box_PetCarrier_01",
    [9] = "Interface\\Icons\\INV_Gizmo_02",
    [11] = "Interface\\Icons\\Spell_Nature_StoneSkinTotem",
    [12] = "Interface\\Icons\\INV_Box_PetCarrier_01",
    [13] = "Interface\\Icons\\Spell_Nature_Cyclone",
    [14] = "Interface\\Icons\\INV_Box_PetCarrier_01",
    [15] = "Interface\\Icons\\Spell_Shadow_ShadesOfDarkness",
}

-- The type's name in the client's language: the game's own, else ours (CT_<id>).
function ns.CreatureTypeName(id)
    if type(id) ~= "number" or not ns.CREATURE_ICON[id] then return nil end
    if C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo then
        local ok, info = pcall(C_CreatureInfo.GetCreatureTypeInfo, id)
        local name = ok and type(info) == "table" and info.name
        if type(name) == "string" and not secret(name) and name ~= "" then return name end
    end
    return ns.L["CT_" .. id]
end

-- A boss's type: what the game showed on the boss (`ctype` by npc, ns.NoteCreatureType), else the
-- data's D.ctype[npc] (Wowhead's WoW Forever pages). Returns the id and "seen" or "w".
function ns.CreatureType(npc)
    local all = ns.db and ns.db.ctype
    local seen = type(all) == "table" and all[npc]
    if type(seen) == "number" and ns.CREATURE_ICON[seen] then return seen, "seen" end
    local t = (data().ctype or {})[npc]
    if type(t) == "number" and ns.CREATURE_ICON[t] then return t, "w" end
    return nil
end

-- The id of a type the game names in the client's language (UnitCreatureType gives the name; a
-- newer client also the id as its second value).
local function typeIdOf(name, id)
    if type(id) == "number" and not secret(id) then return id end
    if type(name) ~= "string" or secret(name) or name == "" then return nil end
    for t in pairs(ns.CREATURE_ICON) do
        if ns.CreatureTypeName(t) == name then return t end
    end
    return nil
end

-- Notes the type the game shows on a boss of the journal in `unit`. Behind the learn switch.
function ns.NoteCreatureType(unit)
    if type(unit) ~= "string" or not ns.Get("learn") or not (UnitGUID and UnitCreatureType) then return end
    local npc = npcIn(unit)
    if not (npc and npcIndex()[npc]) then return end
    local ok, name, id = pcall(UnitCreatureType, unit)
    local t = ok and typeIdOf(name, id)
    if not (t and ns.CREATURE_ICON[t]) or not ns.db then return end
    if type(ns.db.ctype) ~= "table" then ns.db.ctype = {} end
    if ns.db.ctype[npc] == t then return end
    ns.db.ctype[npc] = t
    return true
end

-- Notes the health the game shows on a boss of the journal in `unit`, when it is a plain number
-- (in a raid, and in a fight, the game may give a secret value: left alone). The full health
-- only: a unit already hurt still says its maximum. Behind the learn switch, like the models.
function ns.NoteHealth(unit)
    if type(unit) ~= "string" or not ns.Get("learn") or not (UnitGUID and UnitHealthMax) then return end
    local npc = npcIn(unit)
    if not (npc and npcIndex()[npc]) then return end
    local ok, max = pcall(UnitHealthMax, unit)
    if not ok or secret(max) or type(max) ~= "number" or max <= 1 then return end
    if not ns.db then return end
    if type(ns.db.health) ~= "table" then ns.db.health = {} end
    local all = ns.db.health
    if all[npc] == max then return end
    all[npc] = max
    return true
end

-- The player's own numbers for one boss: kills, and drops by item.
-- The corpses of a boss the player looted: the base of the player's own drop chances.
function ns.Kills(npc) return db("kills")[npc] or 0 end

-- How often the player killed each boss, kept for good (owner's request of 2026-12-11, in
-- place of the old bar of ten kills): every kill counts once, whatever told us of it (the
-- encounter's end, the game's kill event, a corpse seen or looted, a member of the group), not
-- only a corpse the player looted. Counted in ns.NoteRunKill (Map.lua) through ns.CountSlain.
function ns.Slain(npc) return db("slain")[npc] or 0 end
-- Bosses that always die in the fight of another one, so a kill of that one is theirs too:
-- Gyth, Rend Blackhand's mount, falls before Rend gets down (owner's report of 2026-12-11).
ns.DIES_WITH = { [10429] = { 10339 } }
-- The creatures already counted, newest first, so a corpse seen again later, looted, or told
-- of by the kill event never counts twice; at most ns.SLAIN_GUIDS.
ns.SLAIN_GUIDS = 300
-- `count` false only notes the creature (a boss the run has as dead already).
function ns.CountSlain(npc, guid, count)
    if not ns.db then return false end
    if type(guid) == "string" and not secret(guid) then
        local seen = db("slainSeen")
        for _, g in ipairs(seen) do if g == guid then return false end end
        table.insert(seen, 1, guid)
        while #seen > ns.SLAIN_GUIDS do table.remove(seen) end
    end
    if count == false then return false end
    local s = db("slain")
    s[npc] = (s[npc] or 0) + 1
    return true
end
-- Once, from the loot counts of older versions: a boss keeps at least the kills counted
-- before, and a boss that dies with another one at least that one's.
function ns.MigrateSlain()
    if not ns.db or ns.db.slainV then return end
    local s, k = db("slain"), db("kills")
    for npc, n in pairs(k) do
        if type(n) == "number" and n > (s[npc] or 0) then s[npc] = n end
    end
    for main, list in pairs(ns.DIES_WITH) do
        for _, other in ipairs(list) do
            local n = math.max(s[main] or 0, s[other] or 0)
            if n > 0 then s[main], s[other] = n, n end
        end
    end
    ns.db.slainV = 1
end

-- The game's kill event (PARTY_KILL: the player or a member of the group killed a creature):
-- a boss of the journal died, also one no encounter tells of (Solakar Flamewreath, whom the
-- Father Flame calls) and whose corpse nobody looks at. Only inside a party or raid instance.
function ns.OnPartyKill(guid)
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    if kind ~= "party" and kind ~= "raid" then return false end
    local npc = ns.NpcOf(guid)
    if not npc or not ns.BossDungeon(ns.BossMain(npc)) then return false end
    return ns.NoteRunKill and ns.NoteRunKill(npc, nil, guid) or false
end

-- Items the server refused to describe (GET_ITEM_INFO_RECEIVED with success false): a loot line
-- of the data that the game does not name is left out then, never shown as its id.
local refused = {}
function ns.ItemRefused(item, value)
    if value ~= nil then refused[item] = value or nil end
    return refused[item] == true
end
local function ownDrops(npc) return db("drops")[npc] or {} end

-- The chance of an item from a boss: always the table's, Wowhead's, never one counted from the
-- player's own loot (owner's word of 2026-12-15: a few kills made wild numbers). 0 is no known
-- chance, shown as a dash.
function ns.Chance(npc, item, pct)
    return pct or 0
end

function ns.Wished(item) return db("wish")[item] == true end
function ns.SetWish(item, on)
    db("wish")[item] = on and true or nil
    if ns.Refresh then ns.Refresh() end
end
function ns.WishCount()
    local n = 0
    for _ in pairs(db("wish")) do n = n + 1 end
    return n
end

function ns.Note(key) return db("notes")[key] or "" end
function ns.SetNote(key, text)
    text = text and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
    db("notes")[key] = text ~= "" and ns.Game.Cut(text, 300) or nil
end

-- One loot line: { item, npc, boss, pct, quality, name, link, icon, fits, better,
-- wish, seen }. `seen` marks an item only the player's own loot showed.
-- An item with a copy per faction (D.side: the Head of Onyxia) shows only as the player's own.
function ns.SideItem(item)
    local side = (data().side or {})[item]
    if not side then return true end
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    mine = mine == "Alliance" and "A" or mine == "Horde" and "H" or nil
    return mine == nil or mine == side
end

local function lootLine(npc, bossName, item, quality, pct, seen)
    local chance = ns.Chance(npc, item, pct)
    local name, link, q, _, equipLoc, icon = itemInfo(item)
    local classID, subclassID, eloc, iconI = itemInstant(item)
    local line = { item = item, npc = npc, boss = bossName, pct = chance,
                   quality = q or quality, name = name, link = link, icon = icon or iconI,
                   wish = ns.Wished(item), seen = seen, equipLoc = equipLoc or eloc,
                   classID = classID, subclassID = subclassID }
    if ns.ItemFor then line.fits, line.better = ns.ItemFor(item) end
    return line
end

-- The Encounter Journal's round boss pictures of a classic dungeon (ns.ART), read once: creature
-- display id -> icon, and the creature's name -> icon for a boss the data gives another display.
local bossIcons = {}
function ns.BossIcons(key)
    if bossIcons[key] then return bossIcons[key] end
    local map, a = {}, ns.ART and ns.ART[key]
    if a and EJ_GetEncounterInfoByIndex and EJ_GetCreatureInfo then
        for i = 1, 40 do
            local ok, _, _, encounter = pcall(EJ_GetEncounterInfoByIndex, i, a[1])
            if not ok or not encounter then break end
            for j = 1, 8 do
                local fine, _, name, _, display, icon = pcall(EJ_GetCreatureInfo, j, encounter)
                if not fine or not name then break end
                if icon and icon ~= 0 and icon ~= "" then
                    if display and display ~= 0 then map[display] = map[display] or icon end
                    map[name] = map[name] or icon
                end
            end
        end
    end
    bossIcons[key] = map
    return map
end

-- A boss's picture: the journal's when it has one, else nil (the window then draws the
-- creature's portrait or its number).
function ns.BossIcon(key, b)
    local map = ns.BossIcons(key)
    return map[b.display] or map[b.name] or (b.en and map[b.en])
end

-- What the player's class can use first, then the better item, then the likelier one.
local function lootOrder(a, c)
    local fa, fc = a.fits ~= false, c.fits ~= false
    if fa ~= fc then return fa end
    if (a.quality or 0) ~= (c.quality or 0) then return (a.quality or 0) > (c.quality or 0) end
    if a.pct ~= c.pct then return a.pct > c.pct end
    return a.item < c.item
end

-- Why a boss is off the way (D.off: { kind, detail }): a short tag for its row and page.
function ns.OffTag(off)
    if not off then return nil end
    if off[1] == "SET" then return L.OFF_SET end
    if off[1] == "SMITH" then return L.OFF_SMITH end
    if off[1] == "CLASS" then
        local names = LOCALIZED_CLASS_NAMES_MALE or {}
        local class = names[off[2]] or (off[2]:sub(1, 1) .. off[2]:sub(2):lower())
        return L.OFF_CLASS:format(class)
    end
    return L.OFF_QUEST
end

-- How many of a dungeon's bosses (not its rares, nor the ones off the way) the player has
-- killed: killed, all.
function ns.BossProgress(key)
    local killed, all = 0, 0
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 0 then
            all = all + 1
            if ns.Slain(b[1]) > 0 then killed = killed + 1 end
        end
    end
    return killed, all
end

-- A dungeon's bosses in the order a group meets them (the data's), then its rares, with their
-- loot, the player's class first:
-- { npc, name, tag, min, max, display, rare, wing, n, of, spells = { {id, name, icon} }, kills, loot }.
function ns.Bosses(key)
    local out = {}
    for i, b in ipairs((data().boss or {})[key] or {}) do
        local x = { npc = b[1], name = ns.BossName(b[1], b[2]), en = b[2], tag = ns.BossTag(b[1], b[3] or ""), min = b[4] or 0, max = b[5] or 0,
                    display = ns.DisplayOf(b), rare = b[7] == 1, n = i, wing = b[10] or "", spells = {}, loot = {} }
        -- a boss summoned for a quest: off the way, with why (rare flag 2)
        if b[7] == 2 then x.off = (data().off or {})[b[1]] or { "QUEST", "" } end
        x.kills = ns.Slain(x.npc)
        x.hp, x.hpSrc, x.hpData = ns.Health(x.npc)
        x.ctype, x.ctypeSrc = ns.CreatureType(x.npc)
        -- dead in this run (Map.lua): what the list marks; `kills` is the lifetime count
        x.run = ns.RunKilled and ns.RunKilled(key, x.npc) or false
        x.group = ns.BossGroup(x.npc)
        x.also = (data().also or {})[x.npc]
        -- One line per name: the data has a spell's ranks under several ids.
        local named = {}
        for _, s in ipairs(b[8] or {}) do
            local name = spellName(s)
            if name and not named[name] then
                named[name] = true
                x.spells[#x.spells + 1] = { id = s, name = name, icon = spellIcon(s) }
            end
        end
        local known = {}
        for _, l in ipairs(b[9] or {}) do
            known[l[1]] = true
            if ns.SideItem(l[1]) then
                local line = lootLine(x.npc, x.name, l[1], l[2], l[3], false)
                -- Quality 0: the data does not know it (an ATT item); a white one the game names stays out.
                if l[2] > 0 or (not line.name and not ns.ItemRefused(l[1])) or (line.quality or 0) >= 2 then x.loot[#x.loot + 1] = line end
            end
        end
        -- A boss of D.only shows only what the table lists: world drops fall from it too (Onyxia).
        if not (data().only or {})[x.npc] then
            for item in pairs(ownDrops(x.npc)) do
                if not known[item] then x.loot[#x.loot + 1] = lootLine(x.npc, x.name, item, 2, 0, true) end
            end
        end
        table.sort(x.loot, lootOrder)
        out[#out + 1] = x
    end
    -- Bosses in the order of the data, then the ones off the way, rares last.
    local bosses, offs, rares = {}, {}, {}
    for _, x in ipairs(out) do
        if x.rare then rares[#rares + 1] = x elseif x.off then offs[#offs + 1] = x else bosses[#bosses + 1] = x end
    end
    -- a group is one place in the order
    local n, at = 0, {}
    for _, x in ipairs(bosses) do
        if x.group and at[x.group] then
            x.n = at[x.group]
        else
            n = n + 1
            x.n = n
            if x.group then at[x.group] = n end
        end
    end
    for _, x in ipairs(bosses) do x.of = n end
    for _, x in ipairs(offs) do bosses[#bosses + 1] = x end
    for _, x in ipairs(rares) do bosses[#bosses + 1] = x end
    return bosses
end

-- What the ordinary mobs of a dungeon drop (D.zone), uncommon or better and no quest items;
-- an item the game does not know yet waits until it does. Lines like a boss's, with zone = true.
function ns.ZoneLoot(key)
    local out = {}
    for _, z in ipairs((data().zone or {})[key] or {}) do
        local l = lootLine(0, "", z[1], z[2], 0, false)
        l.zone = true
        if l.name and (l.quality or 0) >= 2 and l.classID ~= 12 then out[#out + 1] = l end
    end
    table.sort(out, lootOrder)
    return out
end

-- What the dungeon's chests hold (D.chest: the Gordok Tribute of Dire Maul North), chest by
-- chest; uncommon or better, an item the game does not know yet waits. Lines with chest = key.
function ns.ChestLoot(key)
    local out = {}
    for _, c in ipairs((data().chest or {})[key] or {}) do
        local lines = {}
        for _, z in ipairs(c[3] or {}) do
            local l = lootLine(0, "", z[1], z[2], 0, false)
            l.chest = c[1]
            if l.name and (l.quality or 0) >= 2 then lines[#lines + 1] = l end
        end
        table.sort(lines, lootOrder)
        for _, l in ipairs(lines) do out[#out + 1] = l end
    end
    return out
end

-- Whether a dungeon has a chest whose loot shows apart.
function ns.HasChest(key)
    local c = (data().chest or {})[key]
    return c ~= nil and #c > 0
end

-- The loot of a dungeon in one list. Filter "mobs": what the ordinary mobs drop. "chest": what
-- its chests hold. "mine": what the bosses drop for this class, boss by boss in their order.
-- "wish": the wishlist, bosses, then chests, then mobs. "all": every boss drop, wished first,
-- then the best chance. `text` finds a name or a boss.
function ns.Loot(key, filter, text)
    local out = {}
    text = text and text ~= "" and ns.Game.Fold(text) or nil
    local function add(l, boss)
        local keep = true
        if filter == "mine" then keep = l.fits ~= false end
        if filter == "wish" then keep = l.wish end
        if keep and text then
            keep = (ns.Game.Fold(l.name or ""):find(text, 1, true) or ns.Game.Fold(boss):find(text, 1, true)) ~= nil
        end
        if keep then out[#out + 1] = l end
    end
    if filter ~= "mobs" and filter ~= "chest" then
        for _, b in ipairs(ns.Bosses(key)) do
            for _, l in ipairs(b.loot) do
                l.bossN, l.rare, l.off = b.n, b.rare, b.off
                add(l, b.name)
            end
        end
    end
    if filter == "chest" or filter == "wish" then
        for _, l in ipairs(ns.ChestLoot(key)) do add(l, L["CHEST_" .. l.chest]) end
    end
    if filter == "mobs" or filter == "wish" then
        for _, l in ipairs(ns.ZoneLoot(key)) do add(l, "") end
    end
    if filter == "all" then
        table.sort(out, function(a, c)
            if a.wish ~= c.wish then return a.wish end
            if a.pct ~= c.pct then return a.pct > c.pct end
            return a.item < c.item
        end)
    end
    return out
end

-- The Loot page lays its lines out as blocks in columns (owner's request of 2026-12-12, like
-- Atlas Treasury): the mobs' loot in blocks by kind, the bosses' loot a block per boss.
-- The kinds of item in their order; a recipe is a block per profession, after all the others.
ns.LOOT_KINDS = { "weapon", "plate", "mail", "leather", "cloth", "gear", "token", "mat", "other", "recipe" }
local ARMOR_KIND = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate" }
-- Armour that is no cloth, leather, mail or plate to wear: jewelry, cloaks, shields, relics.
local GEAR_LOC = { INVTYPE_CLOAK = true, INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true,
                   INVTYPE_HOLDABLE = true, INVTYPE_SHIELD = true, INVTYPE_RELIC = true, INVTYPE_TABARD = true,
                   INVTYPE_BODY = true }
-- What kind of item a loot line is, and for a recipe its profession (the recipe subclass).
function ns.LootKind(l)
    local c, s = l.classID, l.subclassID
    if c == 2 then return "weapon" end
    if c == 4 then
        if GEAR_LOC[l.equipLoc or ""] or not ARMOR_KIND[s] then return "gear" end
        return ARMOR_KIND[s]
    end
    if c == 9 then return "recipe", s or 0 end
    if c == 15 and (s or 0) == 0 then return "token" end
    if c == 7 or c == 3 or c == 5 then return "mat" end
    return "other"
end

local KIND_ORDER = {}
for i, k in ipairs(ns.LOOT_KINDS) do KIND_ORDER[k] = i end

-- The blocks of a list of loot lines. by "kind": a block per kind of ns.LOOT_KINDS, the recipes
-- a block per profession (by its subclass, the game's order). by "boss": a block per boss, chest
-- or the mobs, in the list's order. A block is { key, kind, prof, lines, l = its first line }.
function ns.LootBlocks(lines, by)
    local out, index = {}, {}
    for _, l in ipairs(lines) do
        local key, kind, prof
        if by == "kind" then
            kind, prof = ns.LootKind(l)
            key = prof and (kind .. prof) or kind
        else
            key = (l.zone and "mobs") or (l.chest and ("chest" .. l.chest)) or l.npc
        end
        local b = index[key]
        if not b then
            b = { key = key, kind = kind, prof = prof, lines = {}, l = l }
            index[key] = b
            out[#out + 1] = b
        end
        b.lines[#b.lines + 1] = l
    end
    if by == "kind" then
        for i, b in ipairs(out) do b.at = i end
        table.sort(out, function(a, b)
            local x, y = KIND_ORDER[a.kind], KIND_ORDER[b.kind]
            if x ~= y then return x < y end
            if a.prof ~= b.prof then return (a.prof or 0) < (b.prof or 0) end
            return a.at < b.at
        end)
    end
    return out
end

-- The loot under a boss on the Bosses page (owner's pick of 2026-12-16): what the class can
-- use as one list, the most wanted first (an upgrade of My BiS List, a wished item, a set
-- token, then the likelier drop), and the rest as blocks by kind (ns.LootBlocks).
-- Returns the list, the blocks and how many items the blocks hold.
local function mineOrder(a, c)
    local ba, bc = a.better == true, c.better == true
    if ba ~= bc then return ba end
    local wa, wc = not not a.wish, not not c.wish
    if wa ~= wc then return wa end
    local ta, tc = ns.LootKind(a) == "token", ns.LootKind(c) == "token"
    if ta ~= tc then return ta end
    local pa, pc = tonumber(a.pct) or 0, tonumber(c.pct) or 0
    if pa ~= pc then return pa > pc end
    return (a.item or 0) < (c.item or 0)
end
function ns.BossLoot(lines)
    local mine, rest = {}, {}
    for _, l in ipairs(lines or {}) do
        if l.fits ~= false then mine[#mine + 1] = l else rest[#rest + 1] = l end
    end
    table.sort(mine, mineOrder)
    return mine, ns.LootBlocks(rest, "kind"), #rest
end

-- The blocks as one list of text entries, a head per kind and a row per item, and the part of it
-- a column height high shows from the entry offset on (the wheel moves it an entry at a time):
-- the shown entries { head = block } or { line = l, first = bool }, each with its y, then the
-- offset as it counts, the highest offset and how many entries there are. Nothing is ever cut,
-- no head stands last without a row of its own:
-- at the highest offset the list's end stands in sight.
function ns.BossLootView(blocks, offset, height, head, row)
    local flat = {}
    for _, b in ipairs(blocks) do
        flat[#flat + 1] = { head = b, h = head }
        for j, l in ipairs(b.lines) do flat[#flat + 1] = { line = l, first = j == 1, h = row } end
    end
    local max, tail = #flat, 0
    while max > 0 and tail + flat[max].h <= height do
        tail = tail + flat[max].h
        max = max - 1
    end
    if #flat > 0 and max == #flat then max = #flat - 1 end
    offset = math.max(0, math.min(max, math.floor(tonumber(offset) or 0)))
    local shown, y = {}, 0
    for i = offset + 1, #flat do
        local e = flat[i]
        if y + e.h > height and #shown > 0 then break end
        e.y = y
        shown[#shown + 1] = e
        y = y + e.h
    end
    -- a head whose rows all wait behind the wheel waits with them
    if #shown > 1 and shown[#shown].head and offset + #shown < #flat then shown[#shown] = nil end
    return shown, offset, max, #flat
end

-- Lays blocks into cols columns: each block goes under the shortest column (the left one of
-- equals), so the columns end near one another. heightOf(block) its height, gap between two.
-- Sets b.col and b.y, returns the height of the tallest column.
function ns.LootColumns(blocks, cols, heightOf, gap)
    local h = {}
    for i = 1, cols do h[i] = 0 end
    for _, b in ipairs(blocks) do
        local c = 1
        for i = 2, cols do if h[i] < h[c] then c = i end end
        b.col, b.y = c, h[c]
        h[c] = h[c] + heightOf(b) + (gap or 0)
    end
    local top = 0
    for i = 1, cols do top = math.max(top, h[i] - (h[i] > 0 and (gap or 0) or 0)) end
    return top
end

-- A recipe's name without the word before its colon ("Plans: Dark Iron Pulverizer"), since
-- its block already names the profession. Any language: the colon, or the wide one.
function ns.RecipeShort(name)
    if type(name) ~= "string" then return name end
    local s, e = name:find(": ", 1, true)
    if not s then s, e = name:find("\239\188\154", 1, true) end
    if s and s > 1 and e < #name then return (name:sub(e + 1):gsub("^%s+", "")) end
    return name
end

-- Where an item drops: { key, boss, pct } for every boss that has it (for the item tooltip).
function ns.DropsOf(item)
    local out = {}
    for npc, x in pairs(npcIndex()) do
        for _, l in ipairs(x.row[9] or {}) do
            if l[1] == item then
                out[#out + 1] = { key = x.key, boss = ns.BossName(npc, x.row[2]), pct = (ns.Chance(npc, item, l[3])) }
            end
        end
    end
    table.sort(out, function(a, b) return a.pct > b.pct end)
    return out
end

-- The dungeon whose bosses or name match a search text, for the search box: the first match.
function ns.FindDungeon(text)
    if not text or text == "" then return nil end
    text = ns.Game.Fold(text)
    for key, list in pairs(data().boss or {}) do
        for _, b in ipairs(list) do
            local own = ns.BossName(b[1], b[2])
            if ns.Game.Fold(b[2]):find(text, 1, true) or ns.Game.Fold(own):find(text, 1, true) then return key, b[1] end
            for _, l in ipairs(b[9] or {}) do
                local name = itemInfo(l[1])
                if name and ns.Game.Fold(name):find(text, 1, true) then return key, b[1], l[1] end
            end
        end
    end
end

-- Loot from a corpse: counts the kill of a known boss once per corpse, keeps what dropped, and
-- tells about a wished item. Called on LOOT_READY.
local looted, runSeen = {}, {}
-- Bosses fought as one entry (D.also) die together, and only one corpse may hold the loot
-- (Jarien, not Sothos, when she dies last): the first of them looted counts the entry's kill,
-- the others looted within ns.PAIR_GAP seconds are the same fight.
ns.PAIR_GAP = 300
local entryAt = {}
function ns.CountsKill(npc, raw)
    if raw == npc and not (data().also or {})[npc] then return true end
    local t, last = time(), entryAt[npc]
    if last and last.raw ~= raw and t - last.at < ns.PAIR_GAP then return false end
    entryAt[npc] = { at = t, raw = raw }
    return true
end
local realSeen = {}
function ns.OnLoot()
    if not (GetNumLootItems and GetLootSlotLink) then return end
    local counted, joined = {}, false
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local item = type(link) == "string" and not secret(link) and tonumber(link:match("item:(%d+)"))
        local quality
        if GetLootSlotInfo then quality = select(5, GetLootSlotInfo(slot)) end
        local sources = GetLootSourceInfo and { GetLootSourceInfo(slot) } or {}
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if ns.SawCopy then ns.SawCopy(guid) end
            -- the second boss of a merged entry counts for that entry, but is one kill with it
            local raw = ns.NpcOf(guid)
            local npc = raw and ns.BossMain(raw)
            -- a boss's chest: the boss died; its own key in CountsKill keeps it apart from a corpse
            local chest = not raw and ns.ObjectBoss(guid)
            if chest then raw, npc = -chest, chest end
            -- its Real of today (Contents.lua), whatever the counting switch says
            if npc and npcIndex()[npc] and not realSeen[guid] then
                realSeen[guid] = true
                if ns.NoteReal then ns.NoteReal(chest or raw) end
            end
            -- The map's run counts every boss corpse once, also without learn.
            if npc and not runSeen[guid] and ns.NoteRunKill and ns.NoteRunKill(chest or raw, nil, guid) then runSeen[guid] = true; joined = true end
            if npc and npcIndex()[npc] and ns.Get("learn") then
                if not looted[guid] then
                    looted[guid] = true
                    counted[guid] = true
                    if ns.CountsKill(npc, raw) then db("kills")[npc] = ns.Kills(npc) + 1 end
                end
                if item and counted[guid] and (quality or 0) >= 2 then
                    local d = db("drops")
                    d[npc] = d[npc] or {}
                    d[npc][item] = (d[npc][item] or 0) + 1
                end
            end
        end
        if item and ns.Wished(item) and ns.Get("wishAlert") then ns.WishDropped(item, link) end
    end
    return joined
end

function ns.WishDropped(item, link)
    local name = itemInfo(item) or link or ("item:" .. item)
    print("|cff9ad0ffGulli-DungeonPrep|r: " .. L.WISH_DROPPED:format(link or name))
    if PlaySound then pcall(PlaySound, 8959) end
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("DungeonPrep", L.WISH_DROPPED:format(name)) end
    if ns.Skin and ns.Skin.Toast then
        local _, _, _, _, _, icon = itemInfo(item)
        ns.Skin.Toast({ key = "wish" .. item, icon = icon, title = L.WISH_TITLE, text = link or name, kind = "ok", seconds = 12 })
    end
end

-- The dungeon the player is in (by the instance's name, for an instance of wings also by its
-- id), or nil. The wings of one instance (ns.WINGS) share its name; what tells the wing, the
-- newest sign first: the boss killed last in this run or what was seen since (a boss, a rare
-- or an ordinary mob of one wing, the room walked into: Run.lua), then the room the player
-- stands in, the floor's map, the wing opened last, else the first wing. The second value
-- says how it is known: "name", "kill", "seen", "room", "floor", "gate", "manual" or "guess".
-- A wing the player picked on the tracker (ns.StepWing, Run.lua: ns.manualWing, in memory only)
-- stands until a sign newer than the pick comes, a kill or what was seen since (owner's
-- request of 2026-12-05): the tracker then follows that sign again.
ns.WING_MAPS = { [229] = "Blackrock Spire", [429] = "Dire Maul", [329] = "Stratholme" }
function ns.CurrentDungeon()
    if not (IsInInstance and GetInstanceInfo) then return nil end
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    local name, _, _, _, _, _, _, mapId = GetInstanceInfo()
    local byId = type(mapId) == "number" and ns.WING_MAPS[mapId] or nil
    if (type(name) ~= "string" or name == "") and not byId then return nil end
    local MAP = C_Map or {}
    local floor = MAP.GetBestMapForUnit and MAP.GetBestMapForUnit("player")
    local info = floor and MAP.GetMapInfo and MAP.GetMapInfo(floor)
    local floorName = info and info.name
    local wing
    local saved = ns.db or {}
    local run = saved.run
    local killedIn, killedAt = ns.RunWing(run)
    local all = ns.Dungeons(UnitLevel("player") or 1)
    local function here(d)
        local inst = ns.WINGS[d.key]
        return inst and (inst == byId or ns.AreaName(d.areas and d.areas[1]) == name or inst == name)
    end
    local function find(key)
        for _, d in ipairs(all) do
            if key and key == d.key and here(d) then return d end
        end
    end
    -- A kill and what was seen since the player came in: the newer of the two.
    local seen = find(ns.seenWing)
    local killed = find(killedIn)
    local manual = find(ns.manualWing)
    if ns.manualWing then
        local at = ns.manualAt or 0
        if manual and not ((seen and (ns.seenAt or 0) > at) or (killed and (killedAt or 0) > at)) then
            return manual, "manual"
        end
        ns.manualWing, ns.manualAt = nil, nil
    end
    if seen and killed and (ns.seenAt or 0) > (killedAt or 0) then return seen, ns.seenHow or "seen" end
    if killed then return killed, "kill" end
    if seen then return seen, ns.seenHow or "seen" end
    -- The room the player stands in (after a reload nothing was seen yet).
    local room = find(ns.RoomWing and ns.RoomWing())
    if room then return room, "room" end
    local picked
    for _, d in ipairs(all) do
        if not byId and (ns.DungeonName(d) == name or d.en == name) then return d, "name" end
        if here(d) then
            -- nothing tells the wing: the one the player opened last (ns.NoteWing)
            if saved.wing and saved.wing[ns.WINGS[d.key]] == d.key then picked = d end
            local m = ns.Data and ns.Data.map and ns.Data.map[d.key]
            for _, id in ipairs((m and m.also) or {}) do
                if floor and id == floor then return d, "floor" end
            end
            for _, names in ipairs((m and m.alsoNames) or {}) do
                for _, n in pairs(names) do
                    if floorName and n == floorName then return d, "floor" end
                end
            end
            for f, id in ipairs((m and m.maps) or {}) do
                if floor and id == floor then return d, "floor" end
                for _, n in pairs((m.names and m.names[f]) or {}) do
                    if floorName and n == floorName then return d, "floor" end
                end
            end
            wing = wing or d
        end
    end
    -- nothing told the wing: a guess, until a kill, a mob seen, the room or the floor says more
    return picked or wing, (picked or wing) and "guess" or nil
end

-- The player opened a dungeon: for a wing, it is the one to show inside its instance while
-- neither a kill nor the floor tells which wing the player is in.
function ns.NoteWing(key)
    local inst = key and ns.WINGS[key]
    if not (inst and ns.db) then return end
    if type(ns.db.wing) ~= "table" then ns.db.wing = {} end
    ns.db.wing[inst] = key
end

-- Entering a dungeon whose quests wait to be taken outside it: one line in chat and a notice
-- that name them, once per entry.
local warnedFor
function ns.CheckEnter()
    local d = ns.CurrentDungeon()
    if not d then warnedFor = nil return end
    if warnedFor == d.key then return end
    warnedFor = d.key
    ns.selected, ns.openQuest, ns.home = d.key, nil, false
    if not ns.Get("warnEnter") then return end
    local q = ns.Quests(d.key, UnitLevel("player") or 1)
    -- Only what is taken outside: a quest a giver inside the dungeon offers is not missed yet.
    local outside, names = 0, {}
    for _, x in ipairs(q.take) do
        if x.area and x.area > 0 and not ns.Inside(d.key, x.id).take then
            outside = outside + 1
            if #names < 3 then names[#names + 1] = x.name end
        end
    end
    if outside == 0 then return end
    local text = L.ENTER_WARN:format(ns.DungeonName(d), outside) .. " " .. table.concat(names, ", ")
        .. (outside > #names and ", ..." or "")
    print("|cff9ad0ffGulli-DungeonPrep|r: " .. text)
    if ns.Skin and ns.Skin.Toast then
        ns.Skin.Toast({ key = "enter", icon = ns.Icon(d.key), title = ns.DungeonName(d), text = text, kind = "warn",
                        seconds = 10 })
    end
end

-- The guide: pins the first stop of the dungeon's quest route and, as quests are taken, the
-- next one; with nothing left to take, who takes back a finished quest, one after another as
-- they are handed in; then the entrance. ns.guide = { key, last }.
function ns.StartGuide(key)
    -- One guide leads at a time, whatever module it is of (GulliHUD.guide = { owner, stop }).
    GulliHUD = GulliHUD or {}
    local other = GulliHUD.guide
    if type(other) == "table" and other.owner ~= "DungeonPrep" and type(other.stop) == "function" then pcall(other.stop) end
    GulliHUD.guide = { owner = "DungeonPrep", stop = function() ns.StopGuide() end }
    ns.guide = { key = key }
    if ns.ShowTracker then ns.ShowTracker(key) end
    return ns.StepGuide()
end

function ns.StopGuide()
    ns.guide = nil
    -- the guide's pin goes too, but never one the player set since
    local p = ns.pinned
    ns.pinned = nil
    if p then ns.Game.ClearWaypoint(p[1], p[2], p[3]) end
    if ns.ClearTomTom then ns.ClearTomTom() end
    if GulliHUD and GulliHUD.guide and GulliHUD.guide.owner == "DungeonPrep" then GulliHUD.guide = nil end
    if ns.Refresh then ns.Refresh() end
end

function ns.StepGuide()
    local g = ns.guide
    if not g then return false end
    local d
    for _, x in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do if x.key == g.key then d = x end end
    if not d then ns.guide = nil return false end
    local q = ns.GuideQuests(g.key, UnitLevel("player") or 1)
    local route = ns.Route(q.take, ns.Here(), d)
    -- The stop the guide leads to stays while it is still on the route, so walking nearer to
    -- another one never moves the pin back and forth.
    local stop
    for _, s in ipairs(route) do
        if not s.inside then
            stop = stop or s
            if (s.who or "") .. "@" .. (s.area or 0) == g.last then stop = s break end
        end
    end
    if not stop then ns.guide = nil return false end
    if stop.entrance then
        for _, it in ipairs(ns.TrackerItems(g.key, UnitLevel("player") or 1)) do
            local p = it.pin
            if it.state == "ready" and p then
                stop = { who = p.who, area = p.area, x = p.x, y = p.y, turnin = true }
                break
            end
        end
    end
    local id = (stop.who or "") .. "@" .. (stop.area or 0)
    if id ~= g.last then
        g.last = id
        g.stop = stop
        if stop.turnin then ns.PinAt(stop.who, stop.area, stop.x, stop.y) else ns.SetPin(stop) end
    end
    -- At the entrance the guide is done.
    if stop.entrance then ns.guide = nil end
    if ns.Refresh then ns.Refresh() end
    return true
end
