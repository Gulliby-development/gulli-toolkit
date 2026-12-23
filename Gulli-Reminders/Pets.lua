-- Hunter pet skills: once the pet's level allows a higher rank of a skill it has, say so and
-- say who teaches it: Beast Training when the hunter knows the rank, a pet trainer, or a beast
-- to tame, with a pin on the map. It only reads the game and sets map pins.
-- The ranks, the pet levels and the beasts are PetData.lua (generated, built at first use).

local _, ns = ...
local L = ns.L

ns.BEAST_TRAINING = 5149
ns.PET_OTHERS = 4   -- other beasts named in a row's tooltip
ns.PET_FRESH = 30   -- seconds a list is kept before the game is read again
ns.PET_WAIT = 2     -- seconds after a pet event before the hints are checked, so a burst checks once

local secret = ns.Game.Secret
local function clock() return GetTime and GetTime() or 0 end

-- Data ---------------------------------------------------------------------------------------

local data
function ns.PetData()
    if data then return data end
    data = ns.PetDataLoad()
    local by = {}
    for key, ranks in pairs(data.skills) do
        for n, r in ipairs(ranks) do by[r[1]] = { key, n } end
    end
    data.bySpell = by -- a rank's spell -> { skill, rank }
    return data
end

-- The skills by the name the client gives their rank 1 spell, for the places where the game
-- tells a name and no id (a trainer row, a chat line).
local names, namesFull
local function byName()
    if namesFull then return names end
    names = {}
    local full = true
    for key in pairs(ns.PetData().skills) do
        local n = ns.SpellNameOf(key)
        if type(n) == "string" and not secret(n) and n ~= "" then names[n] = key else full = false end
    end
    namesFull = full
    return names
end

local function rankIn(text)
    if type(text) ~= "string" or secret(text) then return nil end
    return tonumber(text:match("%d+"))
end

-- A beast's name: the client's own once it has the creature, else the data's English one.
local beastNames = {}
function ns.BeastName(id)
    if beastNames[id] then return beastNames[id] end
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if get then
        local ok, t = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
        local line = ok and type(t) == "table" and type(t.lines) == "table" and t.lines[1]
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not secret(text) and text ~= "" and text ~= UNKNOWNOBJECT
            and text ~= RETRIEVING_DATA then
            beastNames[id] = text
            return text
        end
    end
    local b = ns.PetData().npc[id]
    return b and b[1] or ("#" .. id)
end

-- What the pet knows ---------------------------------------------------------------------------

local PET_BANK = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet or 1

-- The pet's skills from its spellbook: skill -> rank. nil without a living pet, or when the game
-- does not tell. The rank is the number the game shows beside the name; else the spell's own.
function ns.PetRanks()
    if not (UnitExists and UnitExists("pet")) or (UnitIsDead and UnitIsDead("pet")) then return nil end
    local book = C_SpellBook
    if not (book and book.HasPetSpells and book.GetSpellBookItemInfo) then return nil end
    local ok, count = pcall(book.HasPetSpells)
    if not ok or type(count) ~= "number" or secret(count) then return nil end
    local d = ns.PetData()
    local out = {}
    for i = 1, count do
        local ok2, info = pcall(book.GetSpellBookItemInfo, i, PET_BANK)
        if ok2 and type(info) == "table" then
            local id = info.spellID
            if (type(id) ~= "number" or secret(id)) and info.actionID and not secret(info.actionID)
                and C_PetInfo and C_PetInfo.GetSpellForPetAction then
                local ok3, v = pcall(C_PetInfo.GetSpellForPetAction, info.actionID)
                id = ok3 and v or nil
            end
            local at = type(id) == "number" and not secret(id) and d.bySpell[id]
            local key = at and at[1]
            if not key and type(info.name) == "string" and not secret(info.name) then key = byName()[info.name] end
            if key then
                local ranks = d.skills[key]
                local shown = rankIn(info.subName)
                local n = shown and ranks[shown] and shown or at and at[2] or (#ranks == 1 and 1) or nil
                if n and n > (out[key] or 0) then out[key] = n end
            end
        end
    end
    return out
end

-- What the hunter knows ----------------------------------------------------------------------

-- Notes a rank the hunter can teach. Returns true when it is new.
function ns.PetLearned(key, n)
    local c = ns.cdb
    local skill = ns.PetData().skills[key]
    if not (c and skill and skill[n]) then return false end
    c.petKnown[key] = c.petKnown[key] or {}
    if c.petKnown[key][n] then return false end
    c.petKnown[key][n] = true
    ns.PetDirty()
    return true
end

local function knownRank(key, n)
    local c = ns.cdb
    if c and c.petKnown[key] and c.petKnown[key][n] then return true end
    local id = ns.PetData().skills[key][n][1]
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    return false
end

-- The trainer window: Beast Training lists what the hunter can teach (every row is known), a
-- pet trainer shows the ranks already bought as "used". Returns how many ranks were new.
function ns.ReadPetTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceInfo and ns.cdb) then return 0 end
    local beast = C_Trainer and C_Trainer.GetTrainerType and Enum and Enum.TrainerType
        and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet
    if not beast and IsTradeskillTrainer and IsTradeskillTrainer() then return 0 end
    local d, found = ns.PetData(), 0
    for i = 1, GetNumTrainerServices() or 0 do
        -- The retail order: name, type, texture, required level, the rank's text.
        local name, kind, _, _, sub = GetTrainerServiceInfo(i)
        local key = type(name) == "string" and not secret(name) and byName()[name]
        if key and (beast or kind == "used") then
            local n = rankIn(sub) or (#d.skills[key] == 1 and 1) or nil
            if n and ns.PetLearned(key, n) then found = found + 1 end
        end
    end
    return found
end

-- "You have learned a new ability: Bite (Rank 5)." in the client's own words.
local patterns
local function learnPatterns()
    if patterns then return patterns end
    patterns = {}
    for _, text in ipairs({ ERR_LEARN_SPELL_S or false, ERR_LEARN_ABILITY_S or false, ERR_LEARN_PASSIVE_S or false }) do
        if type(text) == "string" then
            patterns[#patterns + 1] = text
        end
    end
    return patterns
end

-- A system chat line: a pet skill the hunter just learned (from a tamed beast or a trainer).
function ns.OnPetChat(msg)
    if type(msg) ~= "string" or secret(msg) then return false end
    -- The retail client writes the spell as a link: its id says the skill and the rank.
    local id = tonumber(msg:match("|Hspell:(%d+)"))
    local at = id and ns.PetData().bySpell[id]
    if at then return ns.PetLearned(at[1], at[2]) end
    for _, p in ipairs(learnPatterns()) do
        local what = ns.Skin.FormatMatch(p, msg)
        if what then
            local key, len = nil, 0
            for name, k in pairs(byName()) do
                if #name > len and what:sub(1, #name) == name then key, len = k, #name end
            end
            if not key then return false end
            local n = rankIn(what:sub(len + 1)) or (#ns.PetData().skills[key] == 1 and 1) or nil
            return n and ns.PetLearned(key, n) or false
        end
    end
    return false
end

-- Where to get a rank ----------------------------------------------------------------------------

local function side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end

-- The player's map and the map above it.
local function playerMap()
    local MAP = C_Map
    local m = MAP and MAP.GetBestMapForUnit and MAP.GetBestMapForUnit("player")
    if type(m) ~= "number" or secret(m) then return nil, nil end
    local info = MAP.GetMapInfo and MAP.GetMapInfo(m)
    return m, type(info) == "table" and info.parentMapID or nil
end

local function zoneName(area, map)
    local MAP = C_Map
    local n = area and area > 0 and MAP and MAP.GetAreaInfo and MAP.GetAreaInfo(area)
    if type(n) == "string" and n ~= "" then return n end
    local info = map and MAP and MAP.GetMapInfo and MAP.GetMapInfo(map)
    return type(info) == "table" and info.name or ""
end

-- How far a place is, roughly: 0 the player's zone, 1 the same continent, 2 elsewhere; a place
-- with no spot a little farther, a dungeon after every open place.
local function far(d, area, x, dungeon, pm, pp)
    local m = d.map[area]
    local s = 2
    if m and pm and m[1] == pm then s = 0
    elseif m and pp and (m[2] == pp or m[2] == pm) then s = 1 end
    if not x or x <= 0 then s = s + 0.5 end
    if dungeon then s = s + 3 end
    return s
end

local function levels(b)
    return b[2] == b[3] and tostring(b[2]) or (b[2] .. "-" .. b[3])
end

-- Who gives rank n of a skill to this hunter, or nil when nobody can yet.
local function source(d, key, n, level, pm, pp)
    local skill = d.skills[key]
    if knownRank(key, n) then return { how = "teach" } end
    if skill.t then
        local mine, best, score = side(), nil, nil
        for _, t in ipairs(d.trainers) do
            if t[2] == "AH" or not mine or t[2] == mine then
                local s = far(d, t[3], t[4], false, pm, pp)
                if not best or s < score then best, score = t, s end
            end
        end
        if not best then return nil end
        return { how = "trainer", who = best[1], area = best[3], x = best[4], y = best[5] }
    end
    -- A beast the hunter can tame: its lowest level is not above the hunter's.
    local list = {}
    for i, id in ipairs(d.teach[skill[n][1]] or {}) do
        local b = d.npc[id]
        if b and b[2] <= level then
            list[#list + 1] = { id = id, b = b, s = far(d, b[4], b[5], b[7] == 1, pm, pp) + i / 1000 }
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.s < b.s end)
    local first = list[1]
    local others = {}
    for i = 2, math.min(#list, ns.PET_OTHERS + 1) do
        local o = list[i]
        others[#others + 1] = { who = ns.BeastName(o.id), levels = levels(o.b), zone = zoneName(o.b[4], nil) }
    end
    return { how = "tame", npc = first.id, who = ns.BeastName(first.id), levels = levels(first.b),
             area = first.b[4], x = first.b[5], y = first.b[6], dungeon = first.b[7] == 1,
             others = others, more = #list - 1 - #others }
end

local ORDER = { teach = 1, tame = 2, trainer = 2, later = 4 }

local last, lastAt, dirty, lastWhy = nil, 0, true, nil
function ns.PetDirty() dirty = true end

local function build()
    local ranks = ns.PetRanks()
    if not ranks then return {}, "nopet" end
    local level, petLevel = UnitLevel("player"), UnitLevel("pet")
    if type(petLevel) ~= "number" or secret(petLevel) or type(level) ~= "number" then return {}, "nopet" end
    local d = ns.PetData()
    local pm, pp = playerMap()
    local here = GetRealZoneText and GetRealZoneText() or nil
    local off = ns.db.petOff or {}
    local out = {}
    for key, have in pairs(ranks) do
        local skill = d.skills[key]
        local name = ns.SpellNameOf(key) or ("#" .. key)
        local function entry(n, src)
            local spell = skill[n][1]
            local m = src.area and d.map[src.area]
            local e = { key = key, spell = spell, rank = n, have = have, name = name,
                        label = #skill > 1 and (name .. " " .. n) or name,
                        icon = ns.SpellIconOf(spell) or ns.SpellIconOf(key),
                        how = src.how, npc = src.npc, who = src.who, levels = src.levels, level = src.level,
                        area = src.area, map = m and m[1] or nil, x = src.x, y = src.y, dungeon = src.dungeon,
                        others = src.others, more = src.more, off = off[key] and true or false }
            e.zone = src.area and zoneName(src.area, e.map) or ""
            e.here = src.how == "teach" or (e.map ~= nil and e.map == pm)
                or (e.zone ~= "" and e.zone == here) or false
            return e
        end
        -- The highest rank the pet's level allows that somebody can give now.
        local got
        for n = #skill, have + 1, -1 do
            if skill[n][2] <= petLevel then
                local src = source(d, key, n, level, pm, pp)
                if src then got = entry(n, src); break end
            end
        end
        if got then
            out[#out + 1] = got
        else
            -- Nothing now: the next rank and the pet level it waits for.
            for n = have + 1, #skill do
                if skill[n][2] > petLevel then
                    out[#out + 1] = entry(n, { how = "later", level = skill[n][2] })
                    break
                end
            end
        end
    end
    table.sort(out, function(a, b)
        local x, y = ORDER[a.how] + (a.here and 0 or 1), ORDER[b.how] + (b.here and 0 or 1)
        if x ~= y then return x < y end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out, nil
end

-- The hints for the pet that is out: { key, spell, rank, have, name, label, icon, how ("teach",
-- "trainer", "tame"), who, levels, zone, map, x, y, here, others }. With `all` also the skills
-- the player turned off (off = true) and, as how = "later", the next rank a skill waits for.
-- The second value is "nopet" without a living pet.
function ns.PetSkills(all)
    if not (ns.db and ns.cdb) then return {}, "nopet" end
    local fight = InCombatLockdown and InCombatLockdown()
    -- In a fight the game may hide the pet's level and spells: the last list stays.
    if not last or (not fight and (dirty or clock() - lastAt >= ns.PET_FRESH)) then
        local ok, list, why = pcall(build)
        if not ok then
            ns.petError = list
            list, why = last or {}, lastWhy or "nopet"
        end
        last, lastWhy, lastAt, dirty = list, why, clock(), false
    end
    if all then return last, lastWhy end
    local out = {}
    for _, e in ipairs(last) do
        if e.how ~= "later" and not e.off then out[#out + 1] = e end
    end
    return out, lastWhy
end

-- The line under a hint: what to do for it.
function ns.PetWhere(e)
    if e.how == "teach" then return L.PS_TEACH:format(ns.SpellNameOf(ns.BEAST_TRAINING) or "Beast Training") end
    if e.how == "later" then return L.PS_LATER:format(e.level or 0) end
    local text = e.how == "trainer" and L.PS_TRAINER:format(e.who or "?") or L.PS_TAME:format(e.who or "?", e.levels or "?")
    if e.zone and e.zone ~= "" then text = text .. ", " .. e.zone end
    return text
end

-- A skill the player does not want hints for (on = false), or wants again.
function ns.SetPetSkill(key, on)
    if type(ns.db.petOff) ~= "table" then ns.db.petOff = {} end
    ns.db.petOff[key] = (not on) and true or nil
    ns.PetDirty()
    if ns.Refresh then ns.Refresh() end
end

-- The map -----------------------------------------------------------------------------------------

-- Opens the world map on a map id, out of combat only. C_Map.OpenWorldMap lets the game open it
-- from its own event; an addon's call of OpenWorldMap or SetMapID taints the map's pins.
function ns.OpenMap(id)
    if not id or (InCombatLockdown and InCombatLockdown()) then return false end
    if C_Map and C_Map.OpenWorldMap then
        C_Map.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    elseif WorldMapFrame and WorldMapFrame.SetMapID and ShowUIPanel then
        ShowUIPanel(WorldMapFrame)
        WorldMapFrame:SetMapID(id)
    else
        return false
    end
    if ns.BehindMap then ns.BehindMap() end
    return true
end

-- A pin on the beast or the trainer of a hint (and TomTom's arrow when it is loaded), then the
-- world map on its zone. A place with no known spot only opens its zone's map.
function ns.PetShowOnMap(e)
    if not (e and e.map) then return false end
    local MAP = C_Map
    if e.x and e.x > 0 and MAP and MAP.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and (not MAP.CanSetUserWaypointOnMap or MAP.CanSetUserWaypointOnMap(e.map)) then
        pcall(MAP.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(e.map, e.x / 100, e.y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
        if TomTom and TomTom.AddWaypoint then
            -- one arrow of ours at a time, so TomTom's map never fills up
            if ns.tomtom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtom) end
            local ok, uid = pcall(TomTom.AddWaypoint, TomTom, e.map, e.x / 100, e.y / 100,
                { title = e.who, from = "Gulli-Reminders" })
            ns.tomtom = ok and uid or nil
        end
    end
    return ns.OpenMap(e.map)
end

-- The panel and the notice ---------------------------------------------------------------------

-- The hints as panel icons: a rank to teach now, and a beast or trainer in the player's zone.
function ns.PetHints()
    local out = {}
    if not (ns.db and ns.db.petSkills and ns.cdb) then return out end
    for _, e in ipairs(ns.PetSkills()) do
        if e.here then
            local m = { key = "PETSKILL" .. e.key, text = e.label, cap = e.label, icon = e.icon, hint = ns.PetWhere(e) }
            if e.how == "teach" then
                if ns.Knows(ns.BEAST_TRAINING) then
                    m.act = { type = "spell", spell = ns.SpellNameOf(ns.BEAST_TRAINING) }
                end
            elseif e.map then
                m.pin = e
            end
            out[#out + 1] = m
        end
    end
    return out
end

-- The pet the told ranks are kept for: its name (two pets of one name share them).
local function petKey()
    local ok, name = pcall(UnitName, "pet")
    if not ok or type(name) ~= "string" or secret(name) or name == "" then return "?" end
    return name
end

-- Tells each new hint once: one notice for all of them. Returns the hints it told.
function ns.CheckPetSkills()
    local told = {}
    if not (ns.db and ns.db.petSkills and ns.cdb) then return told end
    if InCombatLockdown and InCombatLockdown() then
        ns.petWait = true
        return told
    end
    local list, why = ns.PetSkills()
    if why then return told end
    local pet = petKey()
    local seen = ns.cdb.petTold[pet] or {}
    ns.cdb.petTold[pet] = seen
    for _, e in ipairs(list) do
        -- A rank told with its beast or trainer is told once more when the hunter has learned it
        -- and can teach it.
        local mark = e.rank + (e.how == "teach" and 0.5 or 0)
        if (seen[e.key] or 0) < mark then
            seen[e.key] = mark
            told[#told + 1] = e
        end
    end
    if #told == 0 then return told end
    local S = ns.Skin
    local first = told[1]
    local labels = {}
    for _, e in ipairs(told) do labels[#labels + 1] = e.label end
    local title = #told == 1 and L.PS_NEW:format(first.label) or L.PS_NEW_N:format(#told)
    local text = #told == 1 and ns.PetWhere(first) or table.concat(labels, ", ")
    local button
    if #told == 1 and first.how ~= "teach" and first.map then
        button = { text = L.PS_MAP, primary = true, onClick = function() ns.PetShowOnMap(first) end }
    else
        button = { text = L.PS_SHOW, onClick = function()
            if ns.Window and not ns.Window():IsShown() then ns.Toggle() end
        end }
    end
    if S and S.Toast then
        S.Toast({ key = "petskills", icon = first.icon, title = title, text = text, seconds = 14, buttons = { button } })
    else
        print("|cff9ad0ffGulli-Reminders|r: " .. title .. ". " .. text)
    end
    if GulliToolkit and GulliToolkit.Notify then
        GulliToolkit.Notify("Reminders", title .. ". " .. text)
    end
    return told
end

-- Events ------------------------------------------------------------------------------------------

local waiting = false
local function later()
    if waiting then return end
    waiting = true
    C_Timer.After(ns.PET_WAIT, function()
        waiting = false
        ns.CheckPetSkills()
        if ns.Refresh then ns.Refresh() end
    end)
end

function ns.OnPetEvent(event, a1)
    if event == "UNIT_PET" and a1 ~= "player" then return end
    if event == "UNIT_LEVEL" and a1 ~= "pet" then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if not ns.petWait then return end
        ns.petWait = nil
    elseif event == "CHAT_MSG_SYSTEM" then
        if not ns.OnPetChat(a1) then return end
    elseif event == "LEARNED_SPELL_IN_SKILL_LINE" then
        local at = type(a1) == "number" and not secret(a1) and ns.PetData().bySpell[a1]
        if not (at and ns.PetLearned(at[1], at[2])) then return end
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        if ns.ReadPetTrainer() == 0 then return end
    end
    ns.PetDirty()
    later()
end

-- Only a hunter listens, keeps anything per character or builds the data.
function ns.PetInit()
    if not UnitClass or select(2, UnitClass("player")) ~= "HUNTER" then return end
    if type(GulliRemindersCharDB) ~= "table" then GulliRemindersCharDB = {} end
    ns.cdb = GulliRemindersCharDB
    -- petKnown: skill -> rank -> true, what the hunter can teach
    -- petTold: pet name -> skill -> the rank told (and a half once told as teachable)
    for _, k in ipairs({ "petKnown", "petTold" }) do
        if type(ns.cdb[k]) ~= "table" then ns.cdb[k] = {} end
        for key, t in pairs(ns.cdb[k]) do
            if type(t) ~= "table" then ns.cdb[k][key] = nil end
        end
    end
    for _, t in pairs(ns.cdb.petTold) do
        for skill, rank in pairs(t) do if type(rank) ~= "number" then t[skill] = nil end end
    end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UNIT_PET", "UNIT_LEVEL", "PLAYER_LEVEL_UP", "SPELLS_CHANGED",
                         "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "CHAT_MSG_SYSTEM",
                         "LEARNED_SPELL_IN_SKILL_LINE", "TRAINER_SHOW", "TRAINER_UPDATE" }) do
        f:RegisterEvent(e)
    end
    f:SetScript("OnEvent", function(_, event, a1) ns.OnPetEvent(event, a1) end)
end
