local addonName, ns = ...
local L = ns.L

-- The rules and the game calls: which nameplates match the list, when to alert, the
-- poll timer, the saved settings and the slash commands. UI.lua only shows them.


-- Sounds to pick from: a SOUNDKIT name with its id, for a client that lacks the name.
ns.SOUNDS = {
    { key = "RAID_WARNING", kit = "RAID_WARNING", id = 8959 },
    { key = "READY_CHECK", kit = "READY_CHECK", id = 8960 },
    { key = "ALARM", kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    { key = "PVP_QUEUE", kit = "PVP_THROUGH_QUEUE", id = 8459 },
    { key = "LEVEL_UP", kit = "LEVELUP", id = 888 },
    { key = "MAP_PING", kit = "MAP_PING", id = 3175 },
}

-- Only what a player really picks is a setting. The rest is fixed: a look every INTERVAL
-- seconds (a new nameplate alerts at once anyway), COOLDOWN before the same mob alerts again,
-- the card for CARD_SECONDS; the target, the mouseover, the group's targets and the map's rare
-- markers always count, a mob another player tagged never does, and a find always goes to the
-- other Gulli users in the group.
local DEFAULTS = { enabled = true, names = {}, sound = "RAID_WARNING",
                   flash = true,        -- the screen edges flash
                   repeatSound = false, -- the sound repeats until the card is closed
                   mobs = {},          -- lower-case name -> { off, exact, count, zone, at }
                   ids = {},           -- npc id -> English name (rares from the zone preset)
                   given = {},         -- npc id -> true: a rare another module gave once (Dungeon Journal)
                   history = {} }
-- Settings of older versions, dropped from the saved variables.
local GONE = { "interval", "again", "banner", "cooldown", "card", "cardSeconds", "mark", "quietRest",
               "quietCombat", "skipTapped", "sources", "vignettes", "share", "cardLocked" }
ns.OPT_ICON = { repeatSound = "Interface\\Icons\\INV_Misc_Bell_01", flash = "Interface\\Icons\\Spell_Fire_Flare" }
ns.INTERVAL = 2
ns.COOLDOWN = 60
ns.CARD_SECONDS = 30
ns.HISTORY_MAX = 50
ns.PREFIX = "GulliMF"

---- Text ----------------------------------------------------------------------

-- Lower case that also covers Cyrillic, which string.lower leaves alone.
function ns.Lower(s)
    s = s:lower()
    s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end)
    s = s:gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end)
    s = s:gsub("\208\129", "\209\145") -- Ё
    return s
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- One name per line; blank lines and repeats are dropped.
function ns.ParseNames(text)
    local list, seen = {}, {}
    for line in ((text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local name = trim(line)
        local key = ns.Lower(name)
        if name ~= "" and not seen[key] then
            seen[key] = true
            list[#list + 1] = name
        end
    end
    return list
end

-- The saved switches of one list entry: off, exact, count, zone, at.
function ns.Info(entry)
    local mobs = ns.db and ns.db.mobs
    if not mobs then return {} end
    local key = ns.Lower(entry)
    mobs[key] = mobs[key] or {}
    return mobs[key]
end

-- The list entry a nameplate name matches: the whole name or a part of it (or the whole
-- name only, for an entry set to exact), any case. Entries switched off do not match.
function ns.Match(name, list)
    local low = ns.Lower(name)
    for _, entry in ipairs(list) do
        local info = ns.db and ns.db.mobs and ns.db.mobs[ns.Lower(entry)] or {}
        if not info.off then
            local e = ns.Lower(entry)
            if (info.exact and low == e) or (not info.exact and low:find(e, 1, true)) then return entry end
        end
    end
end

-- The npc id in a creature GUID ("Creature-0-1-2-3-<id>-..."), or nil.
function ns.NpcID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

---- Nameplates ----------------------------------------------------------------

-- In an instance (and in combat on some builds) creature names are secret values: an
-- addon may not compare them. Such a plate is skipped, never an error.
local readable = ns.Game.Readable

local function plateUnits()
    local units = {}
    local ok, plates = pcall(function() return C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() end)
    for _, p in ipairs(ok and type(plates) == "table" and plates or {}) do
        local unit = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
        if unit then units[#units + 1] = unit end
    end
    -- Some clients give an addon no plate frames in an instance; the tokens still work.
    if #units == 0 then
        for i = 1, 40 do
            if UnitExists("nameplate" .. i) then units[#units + 1] = "nameplate" .. i end
        end
    end
    return units
end

-- The units to look at: the nameplates, the mouseover, the target and what the group targets.
local function units()
    local list = plateUnits()
    list[#list + 1] = "target"
    list[#list + 1] = "mouseover"
    for i = 1, 4 do list[#list + 1] = "party" .. i .. "target" end
    return list
end

-- A unit that is not worth an alert: a player, a player's pet, a mob another player tagged.
-- A yes/no about a unit; an error or a secret answer counts as no.
local function flag(fn, unit)
    if not fn then return false end
    local ok, v = pcall(fn, unit)
    return ok and readable(v) and v and true or false
end

local function skip(unit)
    return flag(UnitIsPlayer, unit) or flag(UnitPlayerControlled, unit) or flag(UnitIsTapDenied, unit)
end

-- In a dungeon or raid every rare counts, on the list or not (owner's request of 2026-12-04):
-- the game hides a creature's name and GUID there when it restricts its identity, but never
-- its classification, so a rare is told by that.
local RARE_CLASS = { rare = true, rareelite = true }

function ns.InDungeon()
    local ok, inside, kind = pcall(function() if IsInInstance then return IsInInstance() end end)
    return ok and readable(inside) and inside and (kind == "party" or kind == "raid") or false
end

local function isRare(unit)
    local ok, c = pcall(UnitClassification or function() end, unit)
    return ok and readable(c) and RARE_CLASS[c] or false
end
ns.IsRare = isRare

-- The client's own name of a creature by its npc id, read from a unit link's tooltip, which is
-- no live unit, so the game gives it readable inside an instance too. Kept for the session.
local creatureNames = {}
function ns.CreatureName(npc)
    if not npc then return nil end
    if creatureNames[npc] then return creatureNames[npc] end
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if not get then return nil end
    local ok, info = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npc))
    local line = ok and type(info) == "table" and type(info.lines) == "table" and info.lines[1]
    local text = type(line) == "table" and line.leftText
    if type(text) == "string" and readable(text) and text ~= "" and text ~= UNKNOWNOBJECT
        and text ~= RETRIEVING_DATA then
        creatureNames[npc] = text
        return text
    end
    return nil
end

-- Visible mobs whose name is on the list, or whose npc id is in the rare list, and inside a
-- dungeon every rare: { unit, name, entry, key, hidden, auto }. `auto` is such a rare that is on
-- no list, `hidden` one whose name the game hides (entry nil). Dead mobs do not count: a corpse is not what the player looks for.
function ns.Scan(list)
    local found, seenKey = {}, {}
    local ids = ns.db and ns.db.ids or {}
    local dungeon = ns.InDungeon()
    if #list == 0 and next(ids) == nil and not dungeon then return found end
    -- The npc of each whole-name entry, so it is found where the game hides names.
    local byNpc = {}
    for _, entry in ipairs(list) do
        local info = ns.db and ns.db.mobs and ns.db.mobs[ns.Lower(entry)]
        if info and info.npc and not info.off then byNpc[info.npc] = entry end
    end
    for _, unit in ipairs(units()) do
        -- In a dungeon the name is often secret while the GUID is not: a rare of `ids` is
        -- then found by its npc id and shown by the name we keep for it.
        local ok, name = pcall(UnitName, unit)
        -- A secret name cannot be read, but the card can still show it as it is.
        local secretName = ok and name ~= nil and not readable(name) and name or nil
        if not (ok and readable(name)) then name = nil end
        if UnitExists(unit) and not flag(UnitIsDead, unit) and not skip(unit) then
            local okG, guid = pcall(UnitGUID or function() end, unit)
            if not (okG and readable(guid)) then guid = nil end
            local entry = name and ns.Match(name, list)
            local npc = guid and ns.NpcID(guid)
            if entry and npc then
                local info = ns.Info(entry)
                if info.exact and not info.npc then info.npc = npc end
            end
            if not entry and npc and byNpc[npc] then
                entry = byNpc[npc]
                name = name or entry
            end
            if not entry and npc and ids[npc] then
                entry = ids[npc]
                name = name or ids[npc]
            end
            local key = entry and (guid or (name .. "@" .. unit))
            local hidden, auto
            if not entry and dungeon and isRare(unit) then
                auto = true
                -- The name hidden, the GUID not: the client names the npc id itself.
                if not name and npc then name = ns.CreatureName(npc) end
                if name then
                    entry, key = name, guid or (name .. "@" .. unit)
                else
                    -- No name and no GUID: one such rare per scan, kept by one key, so the
                    -- same mob seen as a nameplate and as the target alerts once.
                    hidden, key = true, guid or "hidden-rare"
                    name = L.RARE
                end
            end
            if (entry or hidden) and not seenKey[key] then
                seenKey[key] = true
                found[#found + 1] = { unit = unit, name = name, entry = entry, key = key, hidden = hidden, auto = auto,
                                      secretName = hidden and secretName or nil }
            end
        end
    end
    -- The map's markers for rares (vignettes), where the client has them.
    if C_VignetteInfo and C_VignetteInfo.GetVignettes then
        local ok, vs = pcall(C_VignetteInfo.GetVignettes)
        for _, v in ipairs(ok and vs or {}) do
            local okInfo, info = pcall(C_VignetteInfo.GetVignetteInfo, v)
            local name = okInfo and info and info.name
            if readable(name) and type(name) == "string" then
                local entry = ns.Match(name, list)
                local npc = info.objectGUID and readable(info.objectGUID) and ns.NpcID(info.objectGUID)
                if not entry and npc and ids[npc] then entry = ids[npc] end
                local key = (readable(info.objectGUID) and info.objectGUID) or ("v:" .. name)
                if entry and not seenKey[key] then
                    seenKey[key] = true
                    found[#found + 1] = { name = name, entry = entry, key = key, vignette = true }
                end
            end
        end
    end
    return found
end

---- Alerts --------------------------------------------------------------------

local seen, alerted = {}, {}
ns.lastFound = nil

function ns.SoundOf(key)
    for _, s in ipairs(ns.SOUNDS) do
        if s.key == key then return (SOUNDKIT and SOUNDKIT[s.kit]) or s.id end
    end
    return ns.SOUNDS[1].id
end

function ns.PlayAlert(key)
    PlaySound(ns.SoundOf(key or ns.db.sound), "Master")
end

local function now() return GetTime and GetTime() or 0 end

-- Where the player stands: map id, x and y (0-1), and the zone name.
function ns.Here()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local x, y
    if map and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(map, "player")
        if pos then x, y = pos:GetXY() end
    end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    return map, x, y, zone
end

-- Adds a find to the history (newest first, at most HISTORY_MAX); who is set for a find
-- another player shared.
function ns.Remember(name, map, x, y, zone, who)
    table.insert(ns.db.history, 1, { name = name, map = map, x = x, y = y, zone = zone,
        t = time and time() or 0, who = who })
    for i = #ns.db.history, ns.HISTORY_MAX + 1, -1 do ns.db.history[i] = nil end
end

local function alert(hits)
    local names = {}
    for _, h in ipairs(hits) do names[#names + 1] = h.name end
    local text = L.FOUND:format(table.concat(names, ", "))
    ns.PlayAlert()
    print("|cff9ad0ffGulli-MobFinder|r: " .. text)
    local map, x, y, zone = ns.Here()
    for _, h in ipairs(hits) do
        -- A rare of the zone preset has no row of its own: it is not on the player's list.
        if h.entry and not h.auto and ns.OnList(h.entry) then
            local info = ns.Info(h.entry)
            info.count = (tonumber(info.count) or 0) + 1
            info.zone, info.at = zone, time and time() or 0
        end
        -- The card's Pin button leads to this find, whatever comes into the history after it.
        h.map, h.x, h.y = map, x, y
        ns.Remember(h.name, map, x, y, zone)
        if not h.hidden then ns.Share(h.name, map, x, y) end
    end
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("MobFinder", text) end
    ns.lastFound = { names = names, at = now(), hit = hits[1] }
    if ns.OnFound then ns.OnFound(hits) end
end

-- One scan. A mob alerts when it comes into sight; it alerts again only after it was gone
-- for a scan and COOLDOWN passed. Returns the mobs found.
function ns.Tick()
    local found = ns.Scan(ns.db.names)
    local fresh, inSight = {}, {}
    local t = now()
    for _, h in ipairs(found) do
        inSight[h.key] = true
        local cooled = not alerted[h.key] or t - alerted[h.key] >= ns.COOLDOWN
        if not seen[h.key] and cooled then
            fresh[#fresh + 1] = h
            alerted[h.key] = t
        end
    end
    seen = inSight
    if #fresh > 0 then
        -- What may alert again anyway need not be kept: a long session meets thousands of mobs.
        for key, at in pairs(alerted) do
            if t - at >= ns.COOLDOWN then alerted[key] = nil end
        end
        alert(fresh)
    end
    return found
end

---- Acting on a find ------------------------------------------------------------

-- The macro the Target button runs: /targetexact with the name the game showed.
function ns.TargetMacro(name)
    return "/targetexact " .. name
end

-- A spot the map can show: a map id and x and y from 0 to 1, else nil. A shared find and the
-- saved history bring numbers that may be anything (also NaN, which no comparison holds for).
function ns.Spot(map, x, y)
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not (map and map > 0 and map < 2 ^ 31 and map % 1 == 0) then return nil end
    if not (x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return map end
    return map, x, y
end

-- Puts a map pin on a history entry (or a find) and tracks it.
function ns.Pin(e)
    if not (e and C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return false end
    local map, x, y = ns.Spot(e.map, e.x, e.y)
    if not x then return false end
    -- The game refuses a map that takes no waypoint with an error.
    if not pcall(function() C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y)) end) then return false end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    return true
end

-- One line for the group chat: the name, where, and the coordinates. Sent from a click only.
function ns.TellText(name)
    local _, x, y, zone = ns.Here()
    if x and y then return L.TELL:format(name, zone, math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10) end
    return L.TELL_NOPOS:format(name, zone)
end

-- A rare whose name the game hides is told by the chat's own %t (the target's name, filled in
-- by the game) while the player targets it; else by the word Rare.
function ns.HiddenTellName(hit)
    if not (hit and hit.hidden) then return hit and hit.name end
    if not UnitExists or not UnitExists("target") or flag(UnitIsDead, "target") or skip("target") then return hit.name end
    local same
    if hit.unit then
        local ok, v = pcall(UnitIsUnit or function() end, "target", hit.unit)
        if ok and readable(v) then same = v and true or false end
    end
    if same == nil then same = isRare("target") end
    return same and "%t" or hit.name
end

-- The group's chat channel: a group the game made (a battleground, the group finder) has its own.
local function groupChannel()
    local instance = LE_PARTY_CATEGORY_INSTANCE or 2
    if IsInGroup and IsInGroup(instance) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    return IsInGroup and IsInGroup() and "PARTY" or nil
end

function ns.TellGroup(name, hit)
    local channel = groupChannel()
    if not channel then return false end
    if hit and hit.hidden then name = ns.HiddenTellName(hit) end
    -- From a click: in the game's chat lockdown the line waits in the chat box for Enter.
    return ns.Game.Chat(ns.TellText(name), channel, nil, true)
end

-- Other Gulli users in the group hear about a find: "F1<tab>name<tab>map<tab>x<tab>y".
-- The format is a contract between versions: add a new type, never change this one.
function ns.Share(name, map, x, y)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local channel = groupChannel()
    if not channel then return end
    local msg = table.concat({ "F1", name, tostring(map or ""), x and ("%.4f"):format(x) or "", y and ("%.4f"):format(y) or "" }, "\t")
    C_ChatInfo.SendAddonMessage(ns.PREFIX, msg:sub(1, 250), channel)
end

-- The longest mob name a shared find may carry.
ns.NAME_MAX = 60

-- Whether a message is our own echo: the sender may carry the surname, UnitName does not.
local function isMe(who)
    return who ~= nil and (who == (UnitName and UnitName("player")) or who == ns.Skin.FullName())
end

function ns.Receive(prefix, msg, sender)
    if ns.paused or prefix ~= ns.PREFIX or type(msg) ~= "string" then return nil end
    local who = sender and sender:match("^[^%-]+") or sender
    if isMe(who) then return nil end
    local kind, name, map, x, y = msg:match("^(%w+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
    -- The name is someone else's text: shown as plain text, never as codes.
    if kind ~= "F1" or not name then return nil end
    name = ns.Skin.Plain(name, ns.NAME_MAX)
    if name == "" then return nil end
    map, x, y = ns.Spot(map, x, y)
    local ok, info = pcall(function() return map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map) end)
    local zone = ok and type(info) == "table" and info.name or ""
    ns.Remember(name, map, x, y, zone, who)
    local text = L.SHARED:format(who or "?", name)
    print("|cff9ad0ffGulli-MobFinder|r: " .. text)
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("MobFinder", text) end
    if ns.Refresh then ns.Refresh() end
    return name
end

---- The rare preset ---------------------------------------------------------------

-- The rares of the zone the player is in, from Data.lua: { { id, name, min, max, elite } }.
-- The zone is found by its name: the client gives area names in its own language.
function ns.ZoneRares(zone)
    zone = zone or select(4, ns.Here())
    local out = {}
    if not ns.RARES or not zone or zone == "" then return out end
    for area, list in pairs(ns.RARES) do
        local info = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
        if info == zone then
            for _, r in ipairs(list) do out[#out + 1] = r end
        end
    end
    table.sort(out, function(a, b) return a[3] < b[3] end)
    return out
end

-- Adds the zone's rares to the watched ids; returns how many were new.
function ns.AddZoneRares(zone)
    local n = 0
    for _, r in ipairs(ns.ZoneRares(zone)) do
        if not ns.db.ids[r[1]] then
            ns.db.ids[r[1]] = r[2]
            n = n + 1
        end
    end
    return n
end

-- Rares another module gives (Dungeon Journal's run tracker: the rares of the dungeon the
-- player is in), list = { { npc id, name } }. Each one is given once: a rare the player took
-- off the list stays off. Returns how many were new; says so in one chat line.
function ns.AddRares(list, from)
    if not (ns.db and type(list) == "table") then return 0 end
    if type(ns.db.given) ~= "table" then ns.db.given = {} end
    local n, names = 0, {}
    for _, r in ipairs(list) do
        local id, name = type(r) == "table" and tonumber(r[1]), type(r) == "table" and r[2]
        if id and type(name) == "string" and readable(name) and name ~= "" and not ns.db.given[id] then
            ns.db.given[id] = true
            if not ns.db.ids[id] then
                ns.db.ids[id] = name
                n = n + 1
                names[#names + 1] = name
            end
        end
    end
    if n > 0 then
        local text = L.RARES_GIVEN:format(table.concat(names, ", "))
        if type(from) == "string" and from ~= "" then text = from .. ": " .. text end
        print("|cff9ad0ffGulli-MobFinder|r: " .. text)
        if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("MobFinder", text) end
        if ns.Refresh then ns.Refresh() end
    end
    return n
end

-- For other addons: Mob Finder only through this table (api 1; a new field is optional for
-- callers, a breaking change raises api).
GulliMobFinder = {
    api = 1,
    AddRares = function(list, from) return ns.AddRares(list, from) end,
}

---- Timer ---------------------------------------------------------------------

local ticker

function ns.Stop()
    if ticker then ticker:Cancel() end
    ticker = nil
end

-- Nameplates exist only while the game shows them, so the enemy plates are turned on while the
-- search runs. The player's own value is kept (db.cvars) and comes back when the search stops,
-- pauses or the player leaves the game; a change in a fight waits for its end.
local function cvars()
    ns.db.cvars = type(ns.db.cvars) == "table" and ns.db.cvars or {}
    return ns.db.cvars
end

local function showEnemyPlates()
    local S = ns.Skin
    if not (S and S.CVar) then return end
    local _, changed = S.CVar("MobFinder", "nameplateShowEnemies", "1", cvars())
    if changed and not ns.db.platesTold then
        ns.db.platesTold = true
        print("|cff9ad0ffGulli-MobFinder|r: " .. L.PLATES_ON)
    end
end

function ns.RestorePlates()
    local S = ns.Skin
    if ns.db and S and S.CVarRestore then S.CVarRestore("MobFinder", cvars()) end
end

function ns.Start()
    ns.Stop()
    if ns.paused or not ns.db.enabled then return end
    showEnemyPlates()
    seen = {}
    ticker = C_Timer.NewTicker(ns.INTERVAL, ns.Tick)
    ns.Tick()
end

function ns.Running() return ticker ~= nil end

function ns.SetEnabled(on)
    ns.db.enabled = on and true or false
    if ns.db.enabled then ns.Start() else ns.Stop(); ns.RestorePlates() end
    if ns.OnState then ns.OnState() end
end

-- The hub's switch: a paused module looks for nothing and shows nothing, at once.
function ns.Pause(on)
    ns.paused = on and true or nil
    if ns.paused then
        ns.Stop()
        ns.RestorePlates()
        if ns.HideCard then ns.HideCard() end
    elseif ns.db then
        ns.Start()
    end
    if ns.OnState then ns.OnState() end
end

function ns.SetNames(list)
    ns.db.names = list
end

-- A unit that can go on the list (a mob, alive or dead; not a player or a pet): its name and GUID.
function ns.Addable(unit)
    if not UnitExists(unit) or flag(UnitIsPlayer, unit) or flag(UnitPlayerControlled, unit) then return nil end
    local ok, name = pcall(UnitName, unit)
    if not ok or not readable(name) or name == "" then return nil end
    local okG, guid = pcall(UnitGUID or function() end, unit)
    return name, okG and readable(guid) and guid or nil
end

-- The list entry with exactly this name, any case: its place in the list, or nil.
function ns.OnList(name)
    local low = ns.Lower(name)
    for i, n in ipairs(ns.db.names) do
        if ns.Lower(n) == low then return i end
    end
end

-- Adds a mob the player pointed at; it is looked for by its whole name (a typed name matches
-- as a part). The mob itself (guid) does not alert right after: the player is looking at it.
-- Returns true when the name is new.
function ns.AddName(name, guid)
    if ns.OnList(name) then return false end
    table.insert(ns.db.names, name)
    local info = ns.Info(name)
    info.exact, info.off = true, nil
    info.npc = ns.NpcID(guid) or info.npc
    if guid then seen[guid], alerted[guid] = true, now() end
    return true
end

function ns.RemoveName(name)
    local i = ns.OnList(name)
    if not i then return false end
    table.remove(ns.db.names, i)
    ns.db.mobs[ns.Lower(name)] = nil
    return true
end

-- The quest mobs nearby that Auto Quest's quest mob button lists and that are not on the list
-- yet, at most ns.QUEST_MAX: { name, have, need, drop } (drop: the quest item it drops). Empty without Auto Quest.
ns.QUEST_MAX = 6
function ns.QuestMobs()
    if not ns.db then return {} end
    local api = GulliAutoQuest and GulliAutoQuest.QuestMobs
    if type(api) ~= "function" then return {} end
    local ok, list = pcall(api)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, m in ipairs(list) do
        if type(m) == "table" and readable(m.name) and m.name ~= "" and not ns.OnList(m.name) then
            out[#out + 1] = { name = m.name, have = tonumber(m.have), need = tonumber(m.need), drop = tonumber(m.item) }
            if #out >= ns.QUEST_MAX then break end
        end
    end
    return out
end

-- Adds every quest mob of ns.QuestMobs: how many were new.
function ns.AddQuestMobs()
    local n = 0
    for _, m in ipairs(ns.QuestMobs()) do
        if ns.AddName(m.name) then n = n + 1 end
    end
    return n
end

-- Adds a unit (the target by default): its name, and whether it was new.
function ns.QuickAdd(unit)
    local name, guid = ns.Addable(unit or "target")
    if not name then return nil end
    return name, ns.AddName(name, guid)
end

-- The current target's name, for the "Add target" button.
function ns.AddTarget()
    return (ns.QuickAdd("target"))
end

-- Alt+click on a mob or its corpse adds it: the click makes it the target while the mouse is
-- still on it, so a target taken with Tab or a key never counts.
function ns.AltClick()
    if ns.paused or not ns.db then return nil end
    if not (IsAltKeyDown and IsAltKeyDown()) then return nil end
    if not (UnitIsUnit and UnitExists("target") and UnitExists("mouseover")) then return nil end
    local ok, same = pcall(UnitIsUnit, "target", "mouseover")
    if not ok or (issecretvalue and issecretvalue(same)) or not same then return nil end
    local name, new = ns.QuickAdd("target")
    if name and ns.OnQuick then ns.OnQuick(name, new) end
    return name, new
end

---- Saved settings and events -------------------------------------------------

local function loadDB()
    if type(GulliMobFinderDB) ~= "table" then GulliMobFinderDB = {} end
    local d = GulliMobFinderDB
    ns.Skin.FillDefaults(d, DEFAULTS)
    for _, k in ipairs(GONE) do d[k] = nil end
    ns.Mend(d)
    ns.db = d
end

local function keep(list, fits)
    local out = {}
    for i = 1, #list do
        if fits(list[i]) then out[#out + 1] = list[i] end
    end
    return out
end

-- What stands inside the saved tables is checked too: one broken row would stop every scan or
-- the window's list.
function ns.Mend(d)
    d.names = keep(d.names, function(n) return type(n) == "string" and n ~= "" end)
    d.history = keep(d.history, function(e) return type(e) == "table" and type(e.name) == "string" end)
    for _, e in ipairs(d.history) do
        e.map, e.x, e.y = ns.Spot(e.map, e.x, e.y)
        e.t = tonumber(e.t) or 0
        if type(e.zone) ~= "string" then e.zone = "" end
        if type(e.who) ~= "string" then e.who = nil end
    end
    for k, info in pairs(d.mobs) do
        if type(k) ~= "string" or type(info) ~= "table" then d.mobs[k] = nil end
    end
    for id, name in pairs(d.ids) do
        if type(id) ~= "number" or type(name) ~= "string" then d.ids[id] = nil end
    end
    if type(d.key) ~= "string" then d.key = nil end
    local p = d.cardPoint
    if type(p) ~= "table" or type(p[1]) ~= "string" or type(p[2]) ~= "number" or type(p[3]) ~= "number" then
        d.cardPoint = nil
    end
end

-- The events that show a mob come in bursts (forty nameplates at once on a pull): one scan in
-- the next frame sees them all.
local tickSoon
local function scanSoon()
    if not ticker or tickSoon then return end
    tickSoon = true
    C_Timer.After(0, function()
        tickSoon = nil
        if ticker then ns.Tick() end
    end)
end

local f = CreateFrame("Frame")
ns.events = f -- Skin.lua guards its ADDON_LOADED
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT",
                     "PLAYER_TARGET_CHANGED", "VIGNETTE_MINIMAP_UPDATED", "CHAT_MSG_ADDON", "PLAYER_LOGOUT" }) do
    f:RegisterEvent(e)
end
f:SetScript("OnEvent", function(self, event, a1, ...)
    if event == "ADDON_LOADED" and a1 == addonName then
        loadDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX) end
    elseif event == "ADDON_LOADED" then
        return
    elseif event == "PLAYER_LOGIN" then
        if ns.db then
            ns.Start()
            -- A search that does not run (off, or a crash before it gave the value back).
            if not ns.Running() then ns.RestorePlates() end
        end
    elseif event == "PLAYER_LOGOUT" then
        ns.RestorePlates()
    elseif event == "CHAT_MSG_ADDON" then
        local msg, channel, sender = ...
        -- Finds come only from the group: anyone can whisper an addon message.
        if a1 == ns.PREFIX and ns.Skin.CommAccept(msg, channel, sender) then ns.Receive(a1, msg, sender) end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        -- A plate that appears between two polls alerts at once.
        scanSoon()
    else
        if event == "PLAYER_TARGET_CHANGED" then ns.AltClick() end
        scanSoon()
    end
end)

---- Slash commands ------------------------------------------------------------

local function say(text) print("|cff9ad0ffGulli-MobFinder|r: " .. text) end

function ns.Slash(msg)
    msg = trim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = ns.Lower(cmd or "")
    if cmd == "" then
        if ns.Toggle then ns.Toggle() end
    elseif cmd == "on" or cmd == "off" then
        ns.SetEnabled(cmd == "on")
        say(ns.db.enabled and L.ON or L.OFF)
    elseif cmd == "add" and rest ~= "" then
        local list = ns.db.names
        for _, n in ipairs(ns.ParseNames(rest)) do list[#list + 1] = n end
        ns.SetNames(ns.ParseNames(table.concat(list, "\n")))
        say(L.LIST:format(table.concat(ns.db.names, ", ")))
    elseif cmd == "target" then
        local name = ns.AddTarget()
        say(name and L.ADDED:format(name) or L.NO_TARGET)
    elseif cmd == "list" then
        say(#ns.db.names > 0 and L.LIST:format(table.concat(ns.db.names, ", ")) or L.LIST_EMPTY)
    elseif cmd == "clear" then
        ns.SetNames({})
        for k in pairs(ns.db.ids) do ns.db.ids[k] = nil end
        ns.db.given, ns.db.mobs = {}, {}
        say(L.LIST_EMPTY)
    elseif cmd == "rares" then
        say(L.RARES_ADDED:format(ns.AddZoneRares()))
    else
        say(L.HELP)
    end
    if ns.Refresh then ns.Refresh() end
end

SLASH_GULLIMOBFINDER1 = "/gmf"
SLASH_GULLIMOBFINDER2 = "/mobfinder"
SlashCmdList.GULLIMOBFINDER = ns.Slash
