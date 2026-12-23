-- Attunements and dungeon keys: the quest chains each character must finish before a raid or
-- a dungeon door lets them in.
-- Each character saves its progress when it plays, so the window shows every character.

local ADDON, ns = ...
local L = ns.L

-- Steps: quest id, English quest name (the game's own name is used when it knows the quest),
-- who starts it (English name) and the area id of where (the game names it in your language).
-- anyOf: one of these quests is enough. after: the steps that must be done first (by quest
-- id); without it a step follows the one above it, so steps with the same `after` run side by
-- side. tag: "elite", "dungeon" or "raid" (a step whose area is a dungeon is "dungeon" anyway).
-- Ids and names come from the QuestieDB Forever data.
-- Only what WoW Forever has: a raid or dungeon that is not in Forever does not belong here.
-- Order is the order in the window: by `level`, the level the dungeon or raid opens at, lowest first.
local BRD, LBRS, SW, BURNING = 1584, 1583, 1519, 46
local WPL, TIRISFAL, TANARIS, DESOLACE, MARAUDON = 28, 85, 440, 405, 2100
local HILLSBRAD, ALTERAC, DALARAN = 267, 36, 16544
ns.RAIDS = {
    -- Keys that only drop (Key to the City, Crescent Key) need no tracking.
    -- City of Dalaran (Forever): the Dalaran Sewer Key comes with Heart of Disruption.
    { key = "DALARAN", level = 28, area = DALARAN, faction = "Alliance", item = 277507, steps = {
        { 92432, "An Alarming Request", "Emissary Jacques", HILLSBRAD },
        { 92458, "Heart of Disruption", "Image of Archmage Modera", ALTERAC, tag = "dungeon" },
    } },
    { key = "DALARAN", level = 28, area = DALARAN, faction = "Horde", item = 277507, steps = {
        { 544, "Prison Break In", "Magus Wordeen Voidglare", HILLSBRAD },
        { 93680, "Key to the City", "Magus Wordeen Voidglare", HILLSBRAD },
        { 545, "Dalaran Patrols", "Magus Wordeen Voidglare", HILLSBRAD },
        { 92434, "Blood in the Streets", "Magus Wordeen Voidglare", HILLSBRAD },
        { 96984, "Heart of Disruption", "Image of Archmage Modera", ALTERAC, tag = "dungeon" },
    } },
    { key = "MARA", level = 46, area = MARAUDON, item = 17191, steps = {
        { 7044, "Legends of Maraudon", "Cavindra", DESOLACE },
        { 7046, "The Scepter of Celebras", "Celebras the Redeemed", MARAUDON },
    } },
    { key = "BRD", level = 52, area = BRD, item = 11000, steps = {
        { 3801, "Dark Iron Legacy", "Franclorn Forgewright", BRD },
        { 3802, "Dark Iron Legacy", "Franclorn Forgewright", BRD },
    } },
    { key = "SCHOLO", level = 58, area = 2057, faction = "Alliance", item = 13704, steps = {
        { 5092, "Clear the Way", "Commander Ashlam Valorfist", WPL },
        { 5097, "All Along the Watchtowers", "Commander Ashlam Valorfist", WPL },
        { 5533, "Scholomance", "Commander Ashlam Valorfist", WPL },
        { 5537, "Skeletal Fragments", "Alchemist Arbington", WPL },
        { 5538, "Mold Rhymes With...", "Alchemist Arbington", WPL },
        { 5801, "Fire Plume Forged", "Krinkle Goodsteel", TANARIS },
        { 5803, "Araj's Scarab", "Alchemist Arbington", WPL },
        { 5505, "The Key to Scholomance", "Alchemist Arbington", WPL },
    } },
    { key = "SCHOLO", level = 58, area = 2057, faction = "Horde", item = 13704, steps = {
        { 5096, "Scarlet Diversions", "High Executor Derrington", TIRISFAL },
        { 5098, "All Along the Watchtowers", "High Executor Derrington", TIRISFAL },
        { 838, "Scholomance", "High Executor Derrington", TIRISFAL },
        { 964, "Skeletal Fragments", "Apothecary Dithers", TIRISFAL },
        { 5514, "Mold Rhymes With...", "Apothecary Dithers", TIRISFAL },
        { 5802, "Fire Plume Forged", "Krinkle Goodsteel", TANARIS },
        { 5804, "Araj's Scarab", "Apothecary Dithers", TIRISFAL },
        { 5511, "The Key to Scholomance", "High Executor Derrington", TIRISFAL },
    } },
    { key = "UBRS", level = 58, area = 1583, item = 12344, steps = {
        { 4742, "Seal of Ascension", "Vaelan", LBRS },
        { 4743, "Seal of Ascension", "Vaelan", LBRS, tag = "raid" },
    } },
    { key = "ONY", level = 60, area = 2159, faction = "Alliance", item = 16309, steps = {
        { 4182, "Dragonkin Menace", "Helendis Riverhorn", BURNING },
        { 4183, "The True Masters", "Helendis Riverhorn", BURNING },
        { 4184, "The True Masters", "Magistrate Solomon", 44 },
        { 4185, "The True Masters", "Highlord Bolvar Fordragon", SW },
        { 4186, "The True Masters", "Highlord Bolvar Fordragon", SW },
        { 4223, "The True Masters", "Magistrate Solomon", 44 },
        { 4224, "The True Masters", "Marshal Maxwell", BURNING },
        { 4241, "Marshal Windsor", "Marshal Maxwell", BURNING },
        { 4242, "Abandoned Hope", "Marshal Windsor", BRD },
        { 4264, "A Crumpled Up Note", "A Crumpled Up Note", BRD },
        { 4282, "A Shred of Hope", "Marshal Windsor", BRD },
        { 4322, "Jail Break!", "Marshal Windsor", BRD },
        { 6402, "Stormwind Rendezvous", "Marshal Maxwell", BURNING },
        { 6403, "The Great Masquerade", "Reginald Windsor", SW },
        { 6501, "The Dragon's Eye", "Highlord Bolvar Fordragon", SW },
        { 6502, "Drakefire Amulet", "Haleh", 618, tag = "raid" },
    } },
    { key = "ONY", level = 60, area = 2159, faction = "Horde", item = 16309, steps = {
        { 4903, "Warlord's Command", "Warlord Goretooth", 3 },
        { 4941, "Eitrigg's Wisdom", "Warlord Goretooth", 3 },
        { 4974, "For The Horde!", "Thrall", 1637 },
        { 6566, "What the Wind Carries", "Thrall", 1637 },
        { 6567, "The Champion of the Horde", "Thrall", 1637 },
        { 6568, "The Testament of Rexxar", "Rexxar", 357 },
        { 6569, "Oculus Illusions", "Myranda the Hag", 28 },
        { 6570, "Emberstrife", "Myranda the Hag", 28, tag = "elite" },
        { 6582, "The Test of Skulls, Scryer", "Emberstrife", 15, after = { 6570 }, tag = "elite" },
        { 6583, "The Test of Skulls, Somnus", "Emberstrife", 15, after = { 6570 }, tag = "elite" },
        { 6584, "The Test of Skulls, Chronalis", "Emberstrife", 15, after = { 6570 }, tag = "elite" },
        { 6585, "The Test of Skulls, Axtroz", "Emberstrife", 15, after = { 6570 }, tag = "elite" },
        { 6601, "Ascension...", "Emberstrife", 15, after = { 6582, 6583, 6584, 6585 }, tag = "elite" },
        { 6602, "Blood of the Black Dragon Champion", "Rexxar", 357, tag = "raid" },
    } },
}

-- Generated by tools/attune/check_data.py --info: quest -> { level, x, y, items asked for (id, count) }.
ns.INFO = {
    [544] = { 30, 61.6, 20.9, { 3691, 1, 3689, 1, 3690, 1, 3688, 1 } },
    [545] = { 30, 61.6, 20.9, {  } },
    [838] = { 55, 83.1, 68.9, {  } },
    [964] = { 55, 83.3, 69.2, { 14619, 1 } },
    [3801] = { 48, 0, 0, {  } },
    [3802] = { 48, 0, 0, { 10999, 1 } },
    [4182] = { 48, 85.8, 69, {  } },
    [4183] = { 48, 85.8, 69, {  } },
    [4184] = { 48, 24.9, 44.5, {  } },
    [4185] = { 48, 80.2, 38.4, {  } },
    [4186] = { 48, 80.2, 38.4, {  } },
    [4223] = { 48, 24.9, 44.5, {  } },
    [4224] = { 48, 84.7, 69, {  } },
    [4241] = { 48, 84.7, 69, {  } },
    [4242] = { 48, 0, 0, {  } },
    [4264] = { 50, 0, 0, {  } },
    [4282] = { 50, 0, 0, { 11464, 1, 11465, 1 } },
    [4322] = { 50, 0, 0, {  } },
    [4742] = { 57, 0, 0, { 12336, 1, 12335, 1, 12337, 1, 12219, 1 } },
    [4743] = { 57, 0, 0, { 12324, 1 } },
    [4903] = { 55, 5.8, 47.5, { 12562, 1 } },
    [4941] = { 55, 5.8, 47.5, {  } },
    [4974] = { 55, 31.7, 37.8, { 12630, 1 } },
    [5092] = { 50, 42.7, 84, {  } },
    [5096] = { 50, 83.1, 68.9, {  } },
    [5097] = { 50, 42.7, 84, {  } },
    [5098] = { 50, 83.1, 68.9, {  } },
    [5505] = { 55, 42.7, 83.8, {  } },
    [5511] = { 55, 83.1, 68.9, {  } },
    [5514] = { 55, 83.3, 69.2, {  } },
    [5533] = { 55, 42.7, 84, {  } },
    [5537] = { 55, 42.7, 83.8, { 14619, 1 } },
    [5538] = { 55, 42.7, 83.8, {  } },
    [5801] = { 55, 51.5, 28.8, { 14645, 1 } },
    [5802] = { 55, 51.5, 28.8, { 14645, 1 } },
    [5803] = { 55, 42.7, 83.8, { 14610, 1 } },
    [5804] = { 55, 83.3, 69.2, { 14610, 1 } },
    [6402] = { 50, 84.7, 69, {  } },
    [6403] = { 50, 0, 0, {  } },
    [6501] = { 50, 80.2, 38.4, {  } },
    [6502] = { 50, 54.5, 51.2, { 16663, 1 } },
    [6566] = { 55, 31.7, 37.8, {  } },
    [6567] = { 55, 31.7, 37.8, {  } },
    [6568] = { 55, 46.4, 18.2, {  } },
    [6569] = { 55, 50.8, 77.8, { 16786, 1 } },
    [6570] = { 55, 50.8, 77.8, {  } },
    [6582] = { 55, 56.7, 87.7, { 16869, 1 } },
    [6583] = { 55, 56.7, 87.7, { 16870, 1 } },
    [6584] = { 55, 56.7, 87.7, { 16871, 1 } },
    [6585] = { 55, 56.7, 87.7, { 16872, 1 } },
    [6601] = { 55, 56.7, 87.7, {  } },
    [6602] = { 55, 46.4, 18.2, { 16663, 1 } },
    [7044] = { 41, 32.1, 64, { 17703, 1, 17702, 1 } },
    [7046] = { 41, 0, 0, {  } },
    [92432] = { 30, 48.3, 60, {  } },
    [92434] = { 30, 61.6, 20.9, {  } },
    [92458] = { 24, 14.3, 59.6, { 251961, 1 } },
    [93680] = { 30, 61.6, 20.9, { 279469, 1 } },
    [96984] = { 24, 14.3, 59.6, { 251961, 1 } },
}

-- Areas that are dungeons: a step there is a dungeon step.
local INSTANCE = { [BRD] = true, [LBRS] = true, [MARAUDON] = true, [2057] = true, [2017] = true }

-- Settings; each change through ns.Set.
ns.DEFAULTS = { groupMsg = true, tooltip = true, announce = false, onlyAvail = false, hideEmpty = false }

function ns.Get(key)
    local v = ns.db and ns.db.settings and ns.db.settings[key]
    if type(v) ~= type(ns.DEFAULTS[key]) then return ns.DEFAULTS[key] end
    return v
end

function ns.Set(key, value)
    if not ns.db then return end
    if type(ns.db.settings) ~= "table" then ns.db.settings = {} end
    ns.db.settings[key] = value
    if ns.Refresh then ns.Refresh() end
end

function ns.Reset()
    if not ns.db then return end
    ns.db.settings = {}
    if ns.Refresh then ns.Refresh() end
end

-- What a step needs: { level, tag, items = { { id, count } }, x, y }.
function ns.Needs(step)
    local i = ns.INFO[step[1]] or { 0, 0, 0, {} }
    local items = {}
    for k = 1, #(i[4] or {}), 2 do items[#items + 1] = { id = i[4][k], count = i[4][k + 1] or 1 } end
    return { level = i[1] or 0, tag = step.tag or (INSTANCE[step[4]] and "dungeon") or nil, items = items,
             x = i[2] or 0, y = i[3] or 0 }
end

-- Every quest id the module checks.
local function allIds()
    local ids = {}
    for _, r in ipairs(ns.RAIDS) do
        for _, s in ipairs(r.steps) do
            for _, id in ipairs(s.anyOf or { s[1] }) do ids[#ids + 1] = id end
        end
    end
    return ids
end

-- Game API wrappers.
local Q = C_QuestLog or {}
local function questDone(id)
    if Q.IsQuestFlaggedCompleted then return Q.IsQuestFlaggedCompleted(id) end
    return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(id) or false
end
local function onQuest(id)
    if Q.IsOnQuest then return Q.IsOnQuest(id) end
    return Q.GetLogIndexForQuestID and Q.GetLogIndexForQuestID(id) ~= nil or false
end
local function itemCount(id)
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    return count and count(id, true) or 0
end
local function areaName(id)
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
    return (type(name) == "string" and name ~= "") and name or nil
end
function ns.QuestName(step)
    local t = Q.GetTitleForQuestID and Q.GetTitleForQuestID(step[1])
    return (t and t ~= "") and t or step[2]
end
function ns.RaidName(raid)
    return areaName(raid.area) or L["RAID_" .. raid.key]
end
function ns.Where(step)
    local zone = areaName(step[4])
    return zone and L.WHERE:format(step[3], zone) or step[3]
end

-- The realm the game gives now, or nil: some WoW Forever sessions give an empty realm name.
-- This character's key: its GUID (the skin's S.Char), since two characters may share a first
-- name; an empty realm name changes nothing.
function ns.CharKey() return ns.Skin.Char(ns.db).key end

-- What an older version saved under this character's name ("Bullet-Realm", "Bullet-") moves to
-- its GUID once, when its class fits; the newer entry wins.
function ns.MergeRealmless()
    if not (ns.db and ns.db.chars) then return end
    ns.Skin.CharMove(ns.db.chars, ns.Skin.Char(ns.db))
end

-- What a broken or old save holds instead of a character goes; a field of another kind is put right.
function ns.MendChars()
    for key, c in pairs(ns.db.chars) do
        if type(key) ~= "string" or type(c) ~= "table" then
            ns.db.chars[key] = nil
        else
            for _, field in ipairs({ "done", "active", "items" }) do
                if type(c[field]) ~= "table" then c[field] = {} end
            end
            if type(c.name) ~= "string" then c.name = key:match("^[^-]+") or key end
            for _, field in ipairs({ "full", "realm", "class", "faction" }) do
                if c[field] ~= nil and type(c[field]) ~= "string" then c[field] = nil end
            end
            if type(c.level) ~= "number" then c.level = 0 end
        end
    end
end

-- Saves this character's progress.
function ns.Scan()
    local done, active = {}, {}
    for _, id in ipairs(allIds()) do
        if questDone(id) then done[id] = true elseif onQuest(id) then active[id] = true end
    end
    local items = {}
    for _, r in ipairs(ns.RAIDS) do
        if r.item and itemCount(r.item) > 0 then items[r.item] = true end
    end
    ns.MergeRealmless()
    local me = ns.Skin.Char(ns.db)
    local old = ns.db.chars[me.key]
    ns.db.chars[me.key] = { name = me.full, realm = me.realm, class = me.class, level = UnitLevel("player"),
                            faction = UnitFactionGroup("player"), done = done, active = active,
                            items = items, t = time() }
    if old then ns.Announce(old, ns.db.chars[me.key]) end
    if ns.Refresh then ns.Refresh() end
end

-- Progress of one character on one raid: { raid, steps = { { step, state, open } }, done,
-- total, pct, next (the first open step), nexts (every open step), ready }. state: "done",
-- "active" or "todo"; open: not done and every step before it is.
function ns.Progress(char, raid)
    local out = { raid = raid, steps = {}, done = 0, total = #raid.steps, nexts = {} }
    local doneById, prev = {}, nil
    for _, s in ipairs(raid.steps) do
        local state = "todo"
        for _, id in ipairs(s.anyOf or { s[1] }) do
            if char.done[id] then state = "done"; break end
            if char.active[id] then state = "active" end
        end
        local open = state ~= "done"
        for _, id in ipairs(s.after or (prev and { prev[1] }) or {}) do
            if not doneById[id] then open = false end
        end
        doneById[s[1]] = state == "done"
        out.steps[#out.steps + 1] = { step = s, state = state, open = open }
        if state == "done" then out.done = out.done + 1 end
        if open then
            out.nexts[#out.nexts + 1] = s
            out.next = out.next or s
        end
        prev = s
    end
    -- A step done out of order (an old save) still leaves a next step.
    if not out.next then
        for _, x in ipairs(out.steps) do
            if x.state ~= "done" then out.next = x.step; out.nexts[1] = x.step; break end
        end
    end
    out.pct = out.total > 0 and math.floor(out.done * 100 / out.total) or 0
    -- The amulet or the key in the bags means the chain is done even if the log says otherwise.
    out.ready = out.done == out.total or (raid.item ~= nil and char.items and char.items[raid.item] == true)
    if out.ready then out.pct, out.next, out.nexts = 100, nil, {} end
    return out
end

-- Whether a chain is worth showing to this character: started, or its first step is at most
-- five levels away.
function ns.Available(char, raid)
    local p = ns.Progress(char, raid)
    if p.done > 0 or p.ready then return true end
    return (char.level or 0) + 5 >= ns.Needs(raid.steps[1]).level
end

-- Where a step starts, as a map pin (and a TomTom arrow when it is installed).
local MAP = C_Map or {}
local KALIMDOR, EASTERN = 1414, 1415
local mapOfZone
function ns.SetPin(step)
    local n = ns.Needs(step)
    local zone = areaName(step[4])
    if n.x == 0 or not zone or not (MAP.SetUserWaypoint and UiMapPoint and MAP.GetMapChildrenInfo) then return false end
    if not mapOfZone then
        mapOfZone = {}
        for _, c in ipairs({ KALIMDOR, EASTERN }) do
            for _, m in ipairs(MAP.GetMapChildrenInfo(c, nil, true) or {}) do
                if m.name and not mapOfZone[m.name] then mapOfZone[m.name] = m.mapID end
            end
        end
    end
    local id = mapOfZone[zone]
    if not id then return false end
    MAP.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, n.x / 100, n.y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    -- one TomTom waypoint of ours at a time, so its map never fills up
    if TomTom and ns.tomtom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtom) end
    ns.tomtom = nil
    if TomTom and TomTom.AddWaypoint then
        ns.tomtom = TomTom:AddWaypoint(id, n.x / 100, n.y / 100, { title = step[3] })
    end
    print("|cff9ad0ffGulli Attune|r: " .. L.PIN_SET:format(ns.Where(step)))
    return true
end

-- Bags of this character: how many of an item.
function ns.Have(id) return itemCount(id) end

-- One line per raid of a character, short: "ONY=9/16,UBRS=R". The group message and the export use it.
function ns.Short(char)
    local parts = {}
    for _, r in ipairs(ns.RaidsFor(char)) do
        local p = ns.Progress(char, r)
        parts[#parts + 1] = r.key .. "=" .. (p.ready and "R" or (p.done .. "/" .. p.total))
    end
    return table.concat(parts, ",")
end

-- Reads ns.Short back: key -> { done, total, ready }.
function ns.ParseShort(text)
    local out = {}
    for key, v in (text or ""):gmatch("([%u]+)=([%dR/]+)") do
        if v == "R" then
            out[key] = { ready = true }
        else
            local d, t = v:match("^(%d+)/(%d+)$")
            if d then out[key] = { done = tonumber(d), total = tonumber(t), ready = false } end
        end
    end
    return out
end

-- Group and guild: addon messages on the prefix GulliAT. "S\t<short>" is a state, "H" asks
-- for one. The format is a contract between versions: add a new type, never change one.
ns.PREFIX = "GulliAT"
ns.others = {}
local function send(msg, channel, target)
    if not ns.Get("groupMsg") then return false end
    local C = C_ChatInfo or {}
    local fn = C.SendAddonMessage or SendAddonMessage
    if not fn then return false end
    fn(ns.PREFIX, msg:sub(1, 240), channel, target)
    return true
end

local function myChar() return ns.db and ns.db.chars[ns.CharKey()] end

function ns.SendState(channel, target)
    local c = myChar()
    if not c then return false end
    return send("S\t" .. ns.Short(c), channel, target)
end

local function groupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

-- Asks the guild (or the group) for their attunements.
function ns.AskGuild()
    if not (IsInGuild and IsInGuild()) then return false end
    return send("H", "GUILD")
end

-- WoW Forever names have a surname: a message comes from "Bullet Rainy" (or with "-Realm" behind
-- it), while UnitName gives "Bullet" and the surname as its second value.
local function plain(v)
    return type(v) == "string" and v ~= "" and not ns.Game.Secret(v)
end

local function noRealm(name) return name:match("^([^%-]+)") or name end

-- The whole name of a unit, or the first name when the game tells no surname; nil when hidden.
function ns.WholeName(unit)
    local ok, first, surname = pcall(UnitName, unit)
    if not ok or not plain(first) then return nil end
    if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
        local good, full = pcall(NameUtil.GetUnmodifiedUnitFullName, unit)
        if good and plain(full) then return noRealm(full) end
    end
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    local sep = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR
    if type(sep) == "string" and plain(surname) then return first .. sep .. surname end
    return first
end

-- Two names of one player: the same, or one is the first name of the other. Two whole names must
-- be the same, so "Bullet Rainy" is never "Bullet Storm".
local function same(a, b)
    return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end

-- What a player told, by any form of the name; nothing when a first name alone fits two players.
function ns.Told(name)
    if not plain(name) then return nil end
    name = noRealm(name)
    if ns.others[name] then return ns.others[name] end
    local found
    for other, o in pairs(ns.others) do
        if same(other, name) then
            if found then return nil end
            found = o
        end
    end
    return found
end

-- What others told is kept for at most OTHERS_MAX players, the newest.
ns.OTHERS_MAX = 300

function ns.PruneOthers()
    local list = {}
    for name, o in pairs(ns.others) do list[#list + 1] = { name, o.t or 0 } end
    if #list <= ns.OTHERS_MAX then return end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    for i = ns.OTHERS_MAX + 1, #list do ns.others[list[i][1]] = nil end
end

-- Answers a question, at most once per ANSWER_GAP seconds in a channel (or to one player): every
-- member of a guild answers each question, and one answer reaches the whole channel.
ns.ANSWER_GAP = 10
local answered = {}
function ns.Answer(channel, sender)
    local to = channel == "WHISPER" and sender or nil
    local key, now = to or channel, GetTime()
    for k, at in pairs(answered) do if now - at >= ns.ANSWER_GAP then answered[k] = nil end end
    if answered[key] then return false end
    if not ns.SendState(channel, to) then return false end
    answered[key] = now
    return true
end

function ns.Receive(prefix, msg, channel, sender)
    if prefix ~= ns.PREFIX or not ns.Get("groupMsg") or type(msg) ~= "string" or type(sender) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local name = noRealm(sender)
    local me = ns.WholeName("player")
    if me and same(name, me) then return end
    if msg == "H" then
        ns.Answer(channel, sender)
        return
    end
    local short = msg:match("^S\t(.*)$")
    if short then
        ns.others[name] = { raids = ns.ParseShort(short), t = time(), channel = channel }
        ns.PruneOthers()
        if ns.Refresh then ns.Refresh() end
    end
end

-- Group members with what they told (or nil when they have no module): { name, raids }.
function ns.Group()
    local out, me = {}, ns.WholeName("player")
    local n = (IsInRaid and IsInRaid()) and 40 or 4
    local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, n do
        local unit = prefix .. i
        if UnitExists and UnitExists(unit) then
            local name = ns.WholeName(unit)
            if name and not (UnitIsUnit and UnitIsUnit(unit, "player")) and name ~= me then
                local told = ns.Told(name)
                out[#out + 1] = { name = name, raids = told and told.raids }
            end
        end
    end
    return out
end

-- Everyone heard from (group and guild), by name.
function ns.Heard()
    local out = {}
    for name, o in pairs(ns.others) do out[#out + 1] = { name = name, raids = o.raids, channel = o.channel, told = o } end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- The members of the group without a raid's attunement (unknown counts as without).
function ns.Missing(key)
    local out = {}
    for _, m in ipairs(ns.Group()) do
        local r = m.raids and m.raids[key]
        if not (r and r.ready) then out[#out + 1] = m.name end
    end
    local c = myChar()
    if c then
        for _, r in ipairs(ns.RaidsFor(c)) do
            if r.key == key and not ns.Progress(c, r).ready then table.insert(out, 1, ns.WholeName("player")) end
        end
    end
    return out
end

-- Tells the group who has no access to a raid; runs from a click.
function ns.TellGroup(key)
    local channel = groupChannel()
    if not channel then return false end
    local who = ns.Missing(key)
    local name = L["RAID_" .. key]
    return ns.Game.Chat(#who == 0 and L.ALL_READY:format(name) or L.WITHOUT:format(name, table.concat(who, ", ")),
        channel, nil, true) and true or false
end

-- Lines for a player's tooltip: one per raid they started or finished.
function ns.TooltipLines(name)
    local o = name and ns.Told(name)
    if not (o and ns.Get("tooltip")) then return {} end
    local out, seen = {}, {}
    for _, r in ipairs(ns.RAIDS) do
        local x = o.raids[r.key]
        if x and not seen[r.key] and (x.ready or (x.done or 0) > 0) then
            seen[r.key] = true
            out[#out + 1] = L.TT_LINE:format(L["RAID_" .. r.key],
                x.ready and L.READY or L.STEPS:format(x.done, x.total))
        end
    end
    return out
end

-- Every character as one text: "GAT1;Name-Realm:CLASS:60:ONY=9/16,UBRS=R;...".
function ns.Export()
    local parts = { "GAT1" }
    for _, e in ipairs(ns.Chars()) do
        local who = e.char.name and (e.char.name .. "-" .. (e.char.realm or "")) or e.key
        parts[#parts + 1] = who .. ":" .. (e.char.class or "") .. ":" .. (e.char.level or 0) .. ":" .. ns.Short(e.char)
    end
    return table.concat(parts, ";")
end

-- One line for the hub's home page: the chain of this character closest to done.
function ns.Summary()
    local c = myChar()
    if not c then return nil end
    local best
    for _, r in ipairs(ns.RaidsFor(c)) do
        local p = ns.Progress(c, r)
        if not p.ready and p.done > 0 and (not best or p.pct > best.pct) then best = p end
    end
    if not best then return nil end
    return L.SUMMARY:format(ns.RaidName(best.raid), best.done, best.total), "Interface\\Icons\\INV_Misc_Key_14"
end

-- The raids and keys that apply to a character (Onyxia and Scholomance have a chain per faction).
function ns.RaidsFor(char)
    local out = {}
    for _, r in ipairs(ns.RAIDS) do
        if not r.faction or r.faction == char.faction then out[#out + 1] = r end
    end
    return out
end

-- Characters, this one first, then by level.
function ns.Chars()
    local me = ns.CharKey()
    local list = {}
    for key, c in pairs(ns.db.chars) do list[#list + 1] = { key = key, char = c, me = key == me } end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me end
        if (a.char.level or 0) ~= (b.char.level or 0) then return (a.char.level or 0) > (b.char.level or 0) end
        return a.key < b.key
    end)
    return list
end

function ns.Forget(key)
    ns.db.chars[key] = nil
    if ns.Refresh then ns.Refresh() end
end

-- News between two scans: a chain ready (hub feed, and the guild when `announce` is on) or a
-- step done (hub feed).
function ns.Announce(old, new)
    for _, r in ipairs(ns.RaidsFor(new)) do
        local a, b = ns.Progress(old, r), ns.Progress(new, r)
        local name = ns.RaidName(r)
        if b.ready and not a.ready then
            local text = L.N_READY:format(name)
            print("|cff9ad0ffGulli Attune|r: " .. text)
            if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Attune", text) end
            if ns.Get("announce") and IsInGuild and IsInGuild() then
                ns.Game.Chat(L.GUILD_READY:format(name), "GUILD")
            end
        elseif b.done > a.done and not b.ready then
            local text = L.N_STEP:format(name, b.done, b.total)
            if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Attune", text) end
        end
    end
end

-- A step just taken: "Step 5 of 16: Onyxia's Lair" in chat.
function ns.OnAccepted(questID)
    local c = myChar()
    if not (c and questID) then return end
    for _, r in ipairs(ns.RaidsFor(c)) do
        for i, s in ipairs(r.steps) do
            for _, id in ipairs(s.anyOf or { s[1] }) do
                if id == questID then
                    print("|cff9ad0ffGulli Attune|r: " .. L.STEP_OF:format(i, #r.steps, ns.RaidName(r)))
                    return
                end
            end
        end
    end
end

local pending = false
local function soonScan()
    if pending then return end
    pending = true
    C_Timer.After(2, function()
        pending = false
        if not ns.paused then ns.Scan() end
    end)
end

-- The hub's switch: a paused module reads nothing, tells nobody and answers nobody.
function ns.Pause(on)
    ns.paused = on and true or false
    if not on and ns.db then soonScan() end
    if ns.Refresh then ns.Refresh() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
local sentTo = {}
f:SetScript("OnEvent", function(self, event, a1, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliAttuneDB) ~= "table" then GulliAttuneDB = {} end
        ns.db = GulliAttuneDB
        if type(ns.db.chars) ~= "table" then ns.db.chars = {} end
        if type(ns.db.settings) ~= "table" then ns.db.settings = {} end
        ns.MendChars()
        ns.MergeRealmless()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "BAG_UPDATE_DELAYED",
                             "PLAYER_LEVEL_UP", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_LOGIN" }) do
            self:RegisterEvent(e)
        end
        local C = C_ChatInfo or {}
        local reg = C.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
        if reg then reg(ns.PREFIX) end
        return
    end
    if event == "PLAYER_LOGIN" then return ns.HookTooltip() end
    if ns.paused then return end
    if event == "CHAT_MSG_ADDON" then
        -- The group and the guild share: anyone else can whisper an addon message.
        local msg, channel, sender = ...
        if a1 ~= ns.PREFIX or not ns.Skin.CommAccept(msg, channel, sender, { guild = true }) then return end
        return ns.Receive(a1, msg, channel, sender)
    end
    if event == "GROUP_ROSTER_UPDATE" then
        local channel = groupChannel()
        if channel and not sentTo[channel] then
            sentTo[channel] = true
            C_Timer.After(3, function() sentTo[channel] = nil; if not ns.paused then ns.SendState(channel) end end)
        end
        return
    end
    if event == "QUEST_ACCEPTED" then ns.OnAccepted((...) or a1) end
    soonScan()
end)

-- The tooltip of a player: their attunements, when they told them.
-- The world cursor tooltip can carry secret unit tokens and names (WoW 12): never pass one on.
local secret = ns.Game.Secret
local function safe(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not secret(v) then return v end
end
-- The lines for the Gulli block (see S.TipCollect in the skin), under the module's icon.
function ns.UnitTip(unit)
    if ns.paused or not unit or secret(unit) or not safe(UnitIsPlayer, unit) then return {} end
    local name = ns.WholeName(unit)
    if not name then return {} end
    local out = {}
    for _, line in ipairs(ns.TooltipLines(name)) do
        out[#out + 1] = { group = "note", sub = true, icon = "Interface\\AddOns\\Gulli-Attune\\icon", left = line,
                          color = ns.Skin.MUTED }
    end
    return out
end
local hooked = false
function ns.HookTooltip()
    if hooked then return end
    hooked = true
    ns.Skin.TipProvider("unit", "Attune", function(_, _, unit) return ns.UnitTip(unit) end)
end

SLASH_GULLIATTUNE1 = "/gat"
SLASH_GULLIATTUNE2 = "/gulliattune"
SlashCmdList.GULLIATTUNE = function() ns.Toggle() end

function GulliAttune_Toggle() ns.Toggle() end

-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    groupMsg = "Interface\\Icons\\Spell_Holy_PrayerOfHealing", tooltip = "Interface\\Icons\\INV_Misc_Note_01",
    announce = "Interface\\Icons\\Ability_Warrior_BattleShout", onlyAvail = "Interface\\Icons\\INV_Misc_Book_09",
    hideEmpty = "Interface\\Icons\\INV_Box_01",
}

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliAttuneDB", path = "settings", keys = ns.DEFAULTS } } end,
        key = "Attune",
        icon = "Interface\\AddOns\\Gulli-Attune\\icon",
        slash = "/gat",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.Reset() end,
        options = {
            { label = L.OPT_GROUP, tip = L.OPT_GROUP_D, icon = ns.OPT_ICON.groupMsg,
              get = function() return ns.Get("groupMsg") end, set = function(v) ns.Set("groupMsg", v) end },
            { label = L.OPT_TOOLTIP, tip = L.OPT_TOOLTIP_D, icon = ns.OPT_ICON.tooltip,
              get = function() return ns.Get("tooltip") end, set = function(v) ns.Set("tooltip", v) end },
            { label = L.OPT_ANNOUNCE, tip = L.OPT_ANNOUNCE_D, icon = ns.OPT_ICON.announce,
              get = function() return ns.Get("announce") end, set = function(v) ns.Set("announce", v) end },
            { label = L.OPT_AVAIL, tip = L.OPT_AVAIL_D, icon = ns.OPT_ICON.onlyAvail,
              get = function() return ns.Get("onlyAvail") end, set = function(v) ns.Set("onlyAvail", v) end },
        },
    })
end
