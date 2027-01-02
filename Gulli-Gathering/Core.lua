-- Gulli Gathering: herbs, ore and skins. The rules (what a place is worth now, which zone and which
-- loop is best), the settings, the character's skills and the events. The window is in UI.lua.
--
-- Many of the places in Data.lua come from GatherLite's spawn table, used under this licence:
--
--   MIT License. Copyright (c) 2019 Wuild
--   Permission is hereby granted, free of charge, to any person obtaining a copy of this
--   software and associated documentation files (the "Software"), to deal in the Software without
--   restriction, including without limitation the rights to use, copy, modify, merge, publish,
--   distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
--   Software is furnished to do so, subject to the following conditions:
--   The above copyright notice and this permission notice shall be included in all copies or
--   substantial portions of the Software.
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
--   BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
--   NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
--   DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
--   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
--
-- The skill colours of a node and when a trainer can teach the next rank follow GatherSkillTooltip
-- and NodeRadar (both GNU GPL v3, the licence of this repository).
local ADDON, ns = ...
local L, G, R = ns.L, ns.Game, ns.Routes
local secret, readable = G.Secret, G.Readable
local floor, max, min = math.floor, math.max, math.min

ns.ICON = "Interface\\AddOns\\Gulli-Gathering\\icon"

-- The settings and what they start with (farmKey has no start value).
ns.DEFAULTS = {
    herb = true, ore = true,             -- which places count: ns.KindOn
    mapHerb = true, mapOre = true,       -- their marks on the world map
    mode = "skill",                      -- what the zones are ranked by: ns.MODES
    worldMap = true, mapLoop = true, pins = true,        -- places on the world map and at the minimap
    high = false,                        -- also nodes the skill is too low for
    grey = true,                         -- also nodes that give no skill any more
    noProf = false,                      -- also places and nodes of a profession the character lacks: ns.Extra
    hideMin = 10,                        -- minutes a place gathered just now stays dim, 0 never
    waypoint = true,                     -- the game's own marker on the loop's next place
    farmMount = false, farmSize = 65, farmAlpha = 30, farmShape = "round", farmCombat = "close",
    -- drawn on the ground, once the ground data is installed (Ground.lua)
    groundLoop = true, groundRings = true, groundPath = true, groundPrice = true,
    live = true,                         -- look which places have something standing now (Live.lua moves the minimap)
    near = true,                         -- light up the herb or vein in front of the player, with its key (Near.lua)
    ping = false,                        -- a blue flash and a sound when one of what is gathered comes into reach (Ping.lua)
    circle = true,                       -- directions round the feet where the ground cannot be drawn (Circle.lua)
    swap = false, swapEvery = 5,         -- Find Herbs and Find Minerals in turn
    tellTrack = true, tellTrainer = true,
    tellSkin = false,                    -- a card for every beast skinned is a card every minute
}
ns.MODES = { "skill", "gold", "craft" }
ns.SHAPES = { "round", "square" }
ns.COMBAT = { "close", "fade", "stay" }
local ONE_OF = { mode = ns.MODES, farmShape = ns.SHAPES, farmCombat = ns.COMBAT }
-- The least and the most of a number.
ns.LIMITS = { hideMin = { 0, 60, 5 }, farmSize = { 30, 95, 5 }, farmAlpha = { 0, 90, 5 }, swapEvery = { 3, 30, 1 } }

-- The gathering professions: their skill line, the finder's spells and the gathering spells.
ns.KINDS = {
    herb = { line = 182, find = { 2383, 8387 }, gather = { 2366, 2368, 3570, 11993 }, icon = "Interface\\Icons\\Trade_Herbalism" },
    ore = { line = 186, find = { 2580, 8388 }, gather = { 2575, 2576, 3564, 10248 }, icon = "Interface\\Icons\\Trade_Mining" },
    skin = { line = 393, gather = { 8613, 8617, 8618, 10768 }, icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
}
ns.KIND_ORDER = { "herb", "ore", "skin" }

-- Skills -------------------------------------------------------------------------------------------

local skills, ride
local grows -- which picks of kinds still have a node that gives skill, see ns.GreyShows
function ns.ForgetSkills() skills, grows, ride = nil, nil, nil end

-- The first rank of a profession ends at 75. The game also names lines the character has not learned.
local FIRST_CAP = 75
local function learned(rank, cap)
    return type(rank) == "number" and rank > 0 and (cap == 0 or cap >= FIRST_CAP)
end
local function readSkill(line)
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, line)
        local cap = ok and type(info) == "table" and readable(info.maxRank) and tonumber(info.maxRank) or 0
        if ok and type(info) == "table" and readable(info.rank) and learned(info.rank, cap) then
            local more = readable(info.modifier) and tonumber(info.modifier) or 0
            return { rank = info.rank, cap = cap, skill = info.rank + more, name = readable(info.name) and info.name or nil }
        end
    end
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, 6 do
            if slots[i] then
                local name, _, rank, cap, _, _, id, more = GetProfessionInfo(slots[i])
                if id == line and learned(tonumber(rank), tonumber(cap) or 0) then
                    return { rank = rank, cap = tonumber(cap) or 0, skill = rank + (tonumber(more) or 0), name = name }
                end
            end
        end
    end
    return false
end

-- The character's skill in herb, ore or skin: { rank, cap, skill (with bonuses), name } or nil.
function ns.Skill(kind)
    skills = skills or {}
    if skills[kind] == nil then skills[kind] = readSkill(ns.KINDS[kind].line) end
    return skills[kind] or nil
end
function ns.KindName(kind)
    local s = ns.Skill(kind)
    return s and s.name or L["KIND_" .. kind:upper()]
end
-- The profession's own name, also for a character who has not learned it.
function ns.ProfName(kind)
    local s = ns.Skill(kind)
    if s and s.name then return s.name end
    if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName then
        local ok, name = pcall(C_TradeSkillUI.GetTradeSkillDisplayName, ns.KINDS[kind].line)
        if ok and readable(name) and type(name) == "string" and name ~= "" then return name end
    end
    return ns.KindName(kind)
end
-- Does the character gather herbs or ore at all? Without either the module shows both, to look at.
function ns.Gathers() return ns.Skill("herb") ~= nil or ns.Skill("ore") ~= nil end
-- Is there something to show near the player: it gathers, or wants to see it without a profession.
function ns.Looks() return ns.Gathers() or ns.db ~= nil and ns.db.noProf == true end
-- Can the places of a kind count: the character has the profession, or none at all.
function ns.KindThere(kind) return ns.Skill(kind) ~= nil or not ns.Gathers() end
-- Do the places of a kind count: there, and picked. One kind always does: a pick that leaves nothing
-- (both off, or the only one the character gathers) counts as no pick, so nothing of ours is ever empty by it.
local OTHER = { herb = "ore", ore = "herb" }
function ns.KindOn(kind)
    if not (ns.db and ns.KindThere(kind)) then return false end
    local other = OTHER[kind]
    return ns.db[kind] ~= false or not (ns.KindThere(other) and ns.db[other] ~= false)
end
-- Herbs or ore the character cannot gather but wants to see: marks, rings and the light, never a loop or a number.
-- A pick made on another character, whose switch this one does not have, says nothing here.
function ns.Extra(kind)
    return ns.db ~= nil and ns.db.noProf == true and kind ~= "skin" and not ns.KindThere(kind)
end
-- Does a node count for loops and numbers: it shows, and not only to look at.
function ns.Counts(node) return ns.Shows(node) and ns.KindOn(ns.NODES[node][2]) end
-- A click on a kind: on or off, and the last one that goes off brings the other.
function ns.ToggleKind(kind)
    local other = OTHER[kind]
    if not (ns.db and ns.KindThere(kind) and ns.KindThere(other)) then return end
    local on, too = ns.KindOn(kind), ns.KindOn(other)
    ns.db[other] = too or on
    ns.SetPref(kind, not on)
end
-- The marks of a kind on the world map have a switch of their own: off there leaves the zones and loops alone.
local ON_MAP = { herb = "mapHerb", ore = "mapOre" }
function ns.MapKind(kind) return (ns.KindOn(kind) or ns.Extra(kind)) and ns.db[ON_MAP[kind]] ~= false end
function ns.ToggleMapKind(kind)
    if not (ns.db and (ns.KindThere(kind) or ns.Extra(kind))) then return end
    local on = ns.MapKind(kind)
    if not on and not ns.KindOn(kind) and not ns.Extra(kind) then ns.db[kind] = true end
    ns.SetPref(ON_MAP[kind], not on)
end

-- Nodes --------------------------------------------------------------------------------------------

-- From which skill a node of `need` is orange, yellow, green and grey.
function ns.Steps(need)
    if need <= 1 then return 1, 25, 65, 100 end
    return need, need + 25, need + 65, need + 100
end

-- What a node gives a skill: "always" (orange), "often" (yellow), "rare" (green), "never" (grey),
-- "high" (the skill is too low), or "none" without the profession.
function ns.BandAt(need, skill)
    if not skill then return "none" end
    local orange, yellow, green, grey = ns.Steps(need)
    if skill < orange then return "high" end
    if skill < yellow then return "always" end
    if skill < green then return "often" end
    return skill < grey and "rare" or "never"
end
function ns.Band(node)
    local n = ns.NODES[node]
    local s = n and ns.Skill(n[2])
    -- a skill at its rank's cap gains nothing until a trainer teaches the next rank
    local band = n and ns.BandAt(n[3], s and s.skill) or "none"
    if s and s.cap > 0 and s.rank >= s.cap and (band == "always" or band == "often" or band == "rare") then return "never" end
    return band
end
-- How much a place of each band is worth for the skill.
local GIVES = { always = 1, often = 0.6, rare = 0.2 }

local names
function ns.NodeName(node)
    local n = ns.NODES[node]
    if not n then return "?" end
    if not names then
        local read = ns.NodeNames[GetLocale and GetLocale() or "enUS"]
        names = read and read() or {}
    end
    return names[node] or n[6]
end
-- The node of a name in the client's language, or in English.
local byName
function ns.NodeByName(name)
    if not (readable(name) and type(name) == "string") then return nil end
    if not byName then
        byName = {}
        for i, n in ipairs(ns.NODES) do byName[n[6]] = i end
        for i in ipairs(ns.NODES) do byName[ns.NodeName(i)] = i end
    end
    return byName[name]
end
-- The object id in a game object's GUID.
function ns.ObjectId(guid)
    if not (readable(guid) and type(guid) == "string") then return nil end
    return tonumber(guid:match("^GameObject%-.-%-(%d+)%-%x+$"))
end
function ns.NodeOfGuid(guid)
    local id = ns.ObjectId(guid)
    return id and ns.NODE_OF[id] or nil
end

function ns.ItemIcon(id)
    local get = C_Item and C_Item.GetItemIconByID or GetItemIcon
    return id and get and get(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- An item's name in the client's language; "..." until the client has it, asked for once.
local askedName = {}
function ns.ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and not askedName[id] and C_Item and C_Item.RequestLoadItemDataByID then
        askedName[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return name or "..."
end
-- What a vendor pays for an item, 0 while the client does not know.
function ns.VendorPrice(id)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    return get and tonumber((select(11, get(id)))) or 0
end
function ns.NodeIcon(node) return ns.ItemIcon(ns.NODES[node] and ns.NODES[node][5]) end
-- What a node's item brings at the auction. Kept for a few seconds: the zone list asks for every node
-- of every loop.
local prices, pricesAt
function ns.Price(node)
    local item = ns.NODES[node] and ns.NODES[node][4]
    if not item then return nil end
    local now = GetTime and GetTime() or 0
    if not prices or now - pricesAt >= 10 then prices, pricesAt = {}, now end
    if prices[item] == nil then prices[item] = ns.Skin.AuctionPrice(item) or false end
    return prices[item] or nil
end

-- What the character still needs: item -> count, of its Craft Profit route and its goals in Farm Tracker (the
-- larger of the two); empty without both. Kept for a few seconds, since the window asks for every zone.
local needs, needsAt
function ns.Needs()
    local now = GetTime and GetTime() or 0
    if needs and now - needsAt < 5 then return needs end
    needs, needsAt = {}, now
    local cp = rawget(_G, "GulliCraftProfit")
    if type(cp) == "table" and type(cp.Needs) == "function" then
        local ok, list = pcall(cp.Needs)
        if ok and type(list) == "table" then
            for id, n in pairs(list) do
                if type(id) == "number" and type(n) == "number" and n > 0 then needs[id] = n end
            end
        end
    end
    local ft = rawget(_G, "GulliFarmTrack")
    if type(ft) == "table" and type(ft.Goal) == "function" then
        for _, node in ipairs(ns.NODES) do
            local id = node[4]
            if id then
                local ok, got, goal = pcall(ft.Goal, id)
                local left = ok and type(got) == "number" and type(goal) == "number" and goal - got or 0
                if left > (needs[id] or 0) then needs[id] = left end
            end
        end
    end
    return needs
end
function ns.NodeNeed(node)
    local item = ns.NODES[node] and ns.NODES[node][4]
    return item and ns.Needs()[item] or nil
end

-- Does a node show at all: its kind counts, and the skill's filters let it through.
function ns.Shows(node)
    local n = ns.NODES[node]
    if not (n and ns.db and (ns.KindOn(n[2]) or ns.Extra(n[2]))) then return false end
    local band = ns.Band(node)
    if band == "high" then return ns.db.high == true end
    if band == "never" then return ns.GreyShows() end
    return true
end
-- Can the character gather it (or has no profession, and only looks).
function ns.CanGather(node) return ns.Band(node) ~= "high" end

-- What one place of a node counts for in a mode, 0 when nothing: also for a node that does not show,
-- since a loop has no stops at its places. "any" counts every place the same.
function ns.Worth(node, mode)
    if not (ns.Counts(node) and ns.CanGather(node)) then return 0 end
    if mode == "any" then return 1 end
    if mode == "gold" then return ns.NodeGold(node) end
    if mode == "craft" then return ns.NodeNeed(node) and 1 or 0 end
    return GIVES[ns.Band(node)] or 0
end

-- The nodes the character's loops pass, over all zones; kept per choice of kinds, since the loops never change.
local passed = {}
local function picked() return tostring(ns.KindOn("herb")) .. tostring(ns.KindOn("ore")) end
local function onLoops()
    local key = picked()
    if not passed[key] then
        local set = {}
        for map, z in pairs(R.Zones()) do
            for _, loop in ipairs(z[ns.Which(map)] or {}) do
                for node in pairs(loop[4]) do set[node] = true end
            end
        end
        passed[key] = set
    end
    return passed[key]
end
-- Do nodes that give no skill any more show: switched on, or nothing else grows for the character (every
-- skill at its cap), since hiding them would then leave no zone at all.
function ns.GreyShows()
    if ns.db.grey ~= false then return true end
    grows = grows or {}
    local key = picked()
    if grows[key] == nil then
        grows[key] = false
        for node in pairs(onLoops()) do
            if GIVES[ns.Band(node)] then grows[key] = true; break end
        end
    end
    return not grows[key]
end
-- What the zones are ranked by right now: the player's choice, or "any" (the number of places) while
-- nothing counts in it. The choice is the account's, so a character without a profession, without
-- anything needed or without prices would find an empty window.
function ns.Mode()
    local mode = ns.db.mode
    for node in pairs(onLoops()) do
        if ns.Worth(node, mode) > 0 then return mode end
    end
    return "any"
end

-- Where the player is ------------------------------------------------------------------------------

function ns.MapName(map)
    local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or L.ZONE_UNKNOWN
end
-- The levels of a zone: the game's when it names them (WoW Forever gives 0 for every zone), else those of
-- our data; nil for a city.
function ns.MapLevels(map)
    if C_Map and C_Map.GetMapLevels then
        local ok, lo, hi = pcall(C_Map.GetMapLevels, map)
        if ok and type(lo) == "number" and type(hi) == "number" and hi > 0 then return lo, hi end
    end
    local own = (R.Zone(map) or {}).levels
    if own then return own[1], own[2] end
end
-- A map of the game's as a zone of ours: itself, or the zone a city or a cave lies in.
function ns.ZoneOf(map)
    for _ = 1, 5 do
        if not map or map == 0 then return nil end
        if R.Zone(map) then return map end
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
end
-- The player's zone and place: map, east, north, continent; nil where the game tells no place.
function ns.Here()
    if not UnitPosition then return nil end
    local north, west, _, world = UnitPosition("player")
    if not (readable(north) and readable(west) and north and west) then return nil end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    return ns.ZoneOf(readable(map) and map or nil), -west, north, world
end
-- Riding: its skill line, and per speed the skill it takes and the spells that give it (Apprentice and
-- Journeyman Riding, then the mounts a paladin and a warlock are taught).
local RIDING, FOOT = 762, 7
local RIDES = {
    { 14, 150, { 33391, 23214, 1296534, 23161 } },
    { 11.2, 75, { 33388, 13819, 1279399, 5784 } },
}
local function readRide()
    local rode = ns.cdb and ns.cdb.rode or 0
    local skill = readSkill(RIDING)
    local answered = skill
    for _, r in ipairs(RIDES) do
        if rode >= r[1] or skill and skill.rank >= r[2] then return r[1] end
        for _, spell in ipairs(r[3]) do
            local known = G.KnowsSpell(spell)
            if known then return r[1] end
            if known == false then answered = true end
        end
    end
    -- a client that tells nothing about riding
    if not answered and (UnitLevel and UnitLevel("player") or 1) >= 40 then return 11.2 end
    return FOOT
end
-- Yards a second on a loop: the best mount the character can ride, also while it stands or walks, so the
-- numbers of the window stay the same when it dismounts. Without a mount it goes on foot.
function ns.Speed()
    ride = ride or readRide()
    return ride
end
-- How much faster than on foot, in percent: 0, 60 or 100.
function ns.RidePercent() return floor((ns.Speed() / FOOT - 1) * 100 + 0.5) end
-- The ride itself proves the speed, whatever the game says about the skill: once noted it stays.
function ns.NoteRide()
    if ns.paused or not (ns.cdb and GetUnitSpeed and IsMounted and IsMounted()) then return end
    if UnitOnTaxi and UnitOnTaxi("player") then return end
    local _, run = GetUnitSpeed("player")
    run = readable(run) and tonumber(run) or 0
    for _, r in ipairs(RIDES) do
        if run >= r[1] - 0.1 then
            if r[1] > ns.Speed() then
                ns.cdb.rode, ride = r[1], nil
                ns.Changed(true)
            end
            return
        end
    end
end
function ns.LapMinutes(yards) return max(1, floor(yards / ns.Speed() / 60 + 0.5)) end

-- Zones and loops ----------------------------------------------------------------------------------

-- Which loops of a zone the character walks: the ones of both professions, or of the one it has.
function ns.Which(map)
    local z = R.Zone(map)
    if not z then return nil end
    local herb, ore = ns.KindOn("herb"), ns.KindOn("ore")
    if herb and ore then return z.both and "both" or z.herb and "herb" or z.ore and "ore" or nil end
    return herb and z.herb and "herb" or ore and z.ore and "ore" or nil
end

-- What a loop brings in a mode when something grows at every place: the sum, and how many places count.
-- One place grows one of several nodes, so the nodes of a loop count more than its places do: each
-- node gets its share of them.
function ns.LoopValue(loop, mode, off)
    local sum, count, all = 0, 0, 0
    for node, places in pairs(loop[4]) do
        all = all + places
        if not (off and off[node]) then
            local one = ns.Worth(node, mode)
            if one > 0 then sum, count = sum + one * places, count + places end
        end
    end
    local share = all > loop[3] and loop[3] / all or 1
    return sum * share, count * share
end

-- What a yard of a loop brings. A lap shorter than the nodes take to grow back finds them gone, so it
-- counts as one of ten minutes on foot.
local LAP_MIN = 4200
ns.VALUE_MIN = 10
function ns.Rate(loop, sum) return sum / max(loop[2], LAP_MIN) end
-- What a loop of a zone brings in a mode, as the window shows it: the gold of an hour (Gold.lua), else what
-- its places count for in ns.VALUE_MIN minutes.
function ns.LoopBrings(map, loop, mode, off)
    if mode == "gold" then return ns.LoopGold(map, loop, off).gold end
    return ns.Rate(loop, (ns.LoopValue(loop, mode, off))) * ns.Speed() * 60 * ns.VALUE_MIN
end

-- The zones worth going to in a mode, best first: { map, name, lo, hi, which, loop (its best one),
-- value = what it brings (ns.LoopBrings), nodes = { up to five nodes, most places first }, far =
-- above the character's level }.
function ns.ZoneRows(mode)
    local out, level = {}, UnitLevel and UnitLevel("player") or 60
    for map, z in pairs(R.Zones()) do
        local which = ns.Which(map)
        local best
        for i, loop in ipairs(which and z[which] or {}) do
            local value = ns.LoopBrings(map, loop, mode)
            if value > 0 and (not best or value > best.value) then
                best = { map = map, which = which, loop = i, value = value, stored = loop }
            end
        end
        if best then
            best.name = ns.MapName(map)
            best.lo, best.hi = ns.MapLevels(map)
            best.far = best.lo ~= nil and best.lo > level + 2
            local nodes = {}
            for node, places in pairs(best.stored[4]) do
                if ns.Worth(node, mode) > 0 then nodes[#nodes + 1] = { node, places } end
            end
            table.sort(nodes, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
            best.nodes = {}
            for i = 1, min(5, #nodes) do best.nodes[i] = nodes[i][1] end
            best.stored = nil
            out[#out + 1] = best
        end
    end
    table.sort(out, function(a, b)
        if a.far ~= b.far then return b.far end
        if a.value ~= b.value then return a.value > b.value end
        return a.map < b.map
    end)
    return out
end

-- The materials of a loop: { node, places, band, worth }, what counts most first; in the gold mode by the
-- gold each brings in an hour, the number its row shows.
function ns.LoopNodes(map, which, index, mode)
    local z = R.Zone(map)
    local loop = z and z[which] and z[which][index]
    local gold = loop and mode == "gold" and ns.LoopGold(map, loop).node
    local out = {}
    for node, places in pairs(loop and loop[4] or {}) do
        if ns.Shows(node) then
            local worth = ns.Worth(node, mode)
            out[#out + 1] = { node = node, places = places, band = ns.Band(node), worth = worth,
                sum = gold and (gold[node] or 0) or worth * places }
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.sum, b.sum
        if x ~= y then return x > y end
        if a.places ~= b.places then return a.places > b.places end
        return a.node < b.node
    end)
    return out
end

-- The zones with the most places of a node: { map, name, places }, at most `n`.
function ns.BestZones(node, n)
    local out = {}
    for map in pairs(R.Zones()) do
        local places = R.Count(map, node)
        if places > 0 then out[#out + 1] = { map = map, name = ns.MapName(map), places = places } end
    end
    table.sort(out, function(a, b) if a.places ~= b.places then return a.places > b.places end return a.map < b.map end)
    for i = #out, (n or 3) + 1, -1 do out[i] = nil end
    return out
end

-- The guide book: the nodes of a kind, the highest skill first, those out of reach on top.
function ns.Book(kind)
    local out = {}
    for i, n in ipairs(ns.NODES) do
        if n[2] == kind then
            out[#out + 1] = { node = i, need = n[3], band = ns.Band(i), price = ns.Price(i) }
        end
    end
    table.sort(out, function(a, b) if a.need ~= b.need then return a.need > b.need end return a.node > b.node end)
    return out
end

-- Gathered places ----------------------------------------------------------------------------------

local KEEP_DAYS, TAKEN_NEAR = 30, 40
local FOUND_MAX = 500 -- learned places of one zone; the oldest go first
function ns.PlaceKey(p) return p.node .. ":" .. floor(p.x * 1000 + 0.5) .. ":" .. floor(p.y * 1000 + 0.5) end
-- When a place was last gathered and how much it gave: time, count; nil when never, and for a node
-- without a place (a row of the loop's materials).
function ns.TakenAt(p)
    if not (p.x and p.y) then return nil end
    local t = ns.db and ns.db.taken[p.map]
    t = t and t[ns.PlaceKey(p)]
    if t then return t[1], t[2] end
end
-- Was it gathered so lately that nothing can stand there again?
function ns.JustTaken(p, now)
    local wait = ns.db and ns.db.hideMin or 0
    if wait <= 0 then return false end
    local at = ns.TakenAt(p)
    return at ~= nil and (now or time()) - at < wait * 60
end

-- The place of a node nearest to a spot, and how far it is.
function ns.NearestPlace(map, node, east, north)
    local best, found = math.huge, nil
    for _, p in ipairs(R.Places(map)) do
        if p.node == node then
            local d = math.sqrt((p.east - east) ^ 2 + (p.north - north) ^ 2)
            if d < best then best, found = d, p end
        end
    end
    return found, best
end

-- A node was gathered here: its place is noted, and a place nobody knew is learned.
function ns.NoteGathered(node, count, map, east, north)
    if not (ns.db and node and map and east) then return nil end
    local place, off = ns.NearestPlace(map, node, east, north)
    if not place or off > TAKEN_NEAR then
        local x, y = R.ToMap(map, east, north)
        if not x or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
        place = { node = node, x = floor(x * 10000 + 0.5) / 10000, y = floor(y * 10000 + 0.5) / 10000, map = map }
        local known = ns.db.found[map] or {}
        ns.db.found[map] = known
        if #known >= FOUND_MAX then table.remove(known, 1) end
        known[#known + 1] = { node, place.x, place.y }
        place = R.AddPlace(place)
        ns.learned = (ns.learned or 0) + 1
    end
    ns.db.taken[map] = ns.db.taken[map] or {}
    local key, now = ns.PlaceKey(place), time()
    local old = ns.db.taken[map][key]
    -- a vein is mined several times: the takes of a few minutes are one visit
    if old and now - old[1] < 180 then old[1], old[2] = now, (old[2] or 0) + (count or 0)
    else ns.db.taken[map][key] = { now, count or 0 } end
    if ns.OnTaken then ns.OnTaken(place) end
    if ns.NearTaken then ns.NearTaken(place) end
    return place
end

-- The loot of a node: what it is comes from the object the loot belongs to.
function ns.OnLoot()
    if not (GetNumLootItems and GetLootSourceInfo and ns.db) then return end
    local got = {}
    for slot = 1, GetNumLootItems() or 0 do
        local src = { GetLootSourceInfo(slot) }
        local node = ns.NodeOfGuid(src[1])
        if node and got.guid ~= false then
            got.node, got.guid = node, src[1]
            local link = GetLootSlotLink and GetLootSlotLink(slot)
            local item = readable(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
            if item and item == ns.NODES[node][4] then
                local n = readable(src[2]) and tonumber(src[2]) or 1
                got.count = (got.count or 0) + n
            end
        end
    end
    -- the same loot window may be read twice
    if not got.node or ns.lastLoot == got.guid .. ":" .. (got.count or 0) then return end
    ns.lastLoot = got.guid .. ":" .. (got.count or 0)
    local map, east, north = ns.Here()
    return ns.NoteGathered(got.node, got.count, map, east, north)
end

-- Settings ------------------------------------------------------------------------------------------

function ns.SetPref(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if key == "waypoint" and ns.LoopPin then ns.LoopPin() end
    if key:sub(1, 6) == "ground" and ns.GroundApply then ns.GroundApply() end
    if key == "live" and ns.LiveApply then ns.LiveApply() end
    if (key == "noProf" or key == "live") and ns.GroundApply then ns.GroundApply() end
    if (key == "near" or key == "noProf") and ns.NearApply then ns.NearApply() end
    if (key == "ping" or key == "near") and ns.PingApply then ns.PingApply() end
    if (key == "circle" or key == "noProf") and ns.CircleApply then ns.CircleApply() end
    if key == "swap" or key == "swapEvery" then ns.ApplySwap() end
    if key:sub(1, 4) == "farm" and ns.FarmChanged then ns.FarmChanged(key) end
    ns.Changed(true)
end

-- What shows has changed: the loop's places, the maps' marks, the panel and the window.
function ns.Changed(places)
    if places and ns.LoopChanged then ns.LoopChanged() end
    if places and ns.Kit then ns.Kit.NearStale() end
    if ns.PinsChanged then ns.PinsChanged() end
    if ns.RefreshPanel then ns.RefreshPanel() end
    if ns.Refresh then ns.Refresh() end
end

function ns.Reset()
    if not ns.db then return end
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.db.farmKey, ns.db.panelPoint, ns.db.farmPoint = nil, nil, nil
    ns.ApplySwap()
    if ns.ApplyFarmKey then ns.ApplyFarmKey() end
    if ns.FarmChanged then ns.FarmChanged("farmSize") end
    if ns.PlacePanel then ns.PlacePanel() end
    if ns.GroundApply then ns.GroundApply() end
    if ns.LiveApply then ns.LiveApply() end
    if ns.NearApply then ns.NearApply() end
    if ns.PingApply then ns.PingApply() end
    if ns.CircleApply then ns.CircleApply() end
    ns.Changed(true)
end

-- Saves of another version or a broken file.
function ns.Mend()
    local db, cdb = ns.db, ns.cdb
    for key, list in pairs(ONE_OF) do
        local ok
        for _, v in ipairs(list) do ok = ok or v == db[key] end
        if not ok then db[key] = ns.DEFAULTS[key] end
    end
    for key, lim in pairs(ns.LIMITS) do db[key] = max(lim[1], min(lim[2], db[key])) end
    if type(db.farmKey) ~= "string" then db.farmKey = nil end
    for _, name in ipairs({ "panelPoint", "farmPoint" }) do
        local p = db[name]
        if p ~= nil and not (type(p) == "table" and type(p[1]) == "string" and (p[2] == nil or type(p[2]) == "string")
            and type(p[3] or 0) == "number" and type(p[4] or 0) == "number") then db[name] = nil end
    end
    if type(db.taken) ~= "table" then db.taken = {} end
    if type(db.found) ~= "table" then db.found = {} end
    local old = time() - KEEP_DAYS * 86400
    for map, list in pairs(db.taken) do
        if type(map) ~= "number" or type(list) ~= "table" then db.taken[map] = nil
        else
            for key, t in pairs(list) do
                if type(key) ~= "string" or type(t) ~= "table" or type(t[1]) ~= "number" or t[1] < old
                    or type(t[2] or 0) ~= "number" then list[key] = nil end
            end
            if next(list) == nil then db.taken[map] = nil end
        end
    end
    for map, list in pairs(db.found) do
        if type(map) ~= "number" or type(list) ~= "table" then db.found[map] = nil
        else
            local good = {}
            for _, p in ipairs(list) do
                if #good < FOUND_MAX and type(p) == "table" and ns.NODES[p[1]] and type(p[2]) == "number" and type(p[3]) == "number" then good[#good + 1] = p end
            end
            db.found[map] = good
        end
    end
    local l = cdb.loop
    if l ~= nil and not (type(l) == "table" and type(l.map) == "number" and type(l.which) == "string"
        and type(l.loop) == "number") then cdb.loop = nil
    elseif l then
        if type(l.off) ~= "table" then l.off = {} end
        if type(l.skip) ~= "table" then l.skip = {} end
        if l.dir ~= -1 then l.dir = 1 end
    end
    if type(cdb.trainer) ~= "table" then cdb.trainer = {} end
    if cdb.rode ~= RIDES[1][1] and cdb.rode ~= RIDES[2][1] then cdb.rode = nil end
    if cdb.trackingOff ~= nil then
        local good = {}
        for _, id in ipairs(type(cdb.trackingOff) == "table" and cdb.trackingOff or {}) do
            if type(id) == "number" then good[#good + 1] = id end
        end
        cdb.trackingOff = #good > 0 and good or nil
    end
    if ns.GroundMend then ns.GroundMend() end
end

-- The places learned in a zone, for ns.Routes.
function ns.FoundPlaces(map) return ns.db and ns.db.found[map] or nil end

-- The hub ----------------------------------------------------------------------------------------------

-- The hub's home line and tile: on a loop how far it is, else the skill and where it grows best.
function ns.Summary()
    if not ns.db or ns.paused then return nil end
    if ns.Following and ns.Following() then
        local done, all = ns.LoopProgress()
        return L.SUM_LOOP:format(ns.MapName(ns.cdb.loop.map), done, all), ns.ICON,
            { value = done .. " / " .. all, label = ns.MapName(ns.cdb.loop.map) }
    end
    for _, kind in ipairs({ "herb", "ore", "skin" }) do
        local s = ns.Skill(kind)
        if s and s.cap > 0 and s.rank < 300 then
            local due = ns.TrainerDue and ns.TrainerDue(kind)
            return L.SUM_SKILL:format(ns.KindName(kind), s.rank, s.cap), ns.KINDS[kind].icon,
                { value = s.rank .. " / " .. s.cap, label = due and L.SUM_TRAINER or ns.KindName(kind), tone = due and "warn" or nil,
                  quiet = not due }
        end
    end
end

-- The hub also calls it while this file still loads, for a module that was paused before: the files
-- after this one are not there yet then.
function ns.Pause(on)
    ns.paused = on and true or false
    if on then
        if ns.StopLoop then ns.StopLoop() end
        if ns.CloseFarm then ns.CloseFarm() end
    end
    if ns.ApplySwap then ns.ApplySwap() end
    if on and ns.GroundApply then ns.GroundApply() end
    if on and ns.LiveApply then ns.LiveApply() end
    if on and ns.NearApply then ns.NearApply() end
    if on and ns.PingApply then ns.PingApply() end
    if on and ns.CircleApply then ns.CircleApply() end
    if not on and ns.db then
        ns.ForgetSkills()
        ns.GoldChanged()
        ns.Enter()
        -- mounted, in a fight or in a dungeon: nobody listened meanwhile
        if ns.FarmEvent then ns.FarmEvent("PLAYER_ENTERING_WORLD") end
    end
    if ns.ApplyFarmKey then ns.ApplyFarmKey() end
    ns.Changed(true)
end

function ns.Slash(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "farm" then
        if ns.ToggleFarm and not ns.paused then ns.ToggleFarm() end
    elseif cmd == "lead" then
        if ns.paused or not ns.LeadBest() then print(L.TITLE .. ": " .. L.NO_LOOP) end
    elseif cmd == "stop" then
        ns.StopLoop()
    elseif cmd == "reset" then
        ns.Reset()
        print(L.TITLE .. ": " .. L.RESET_DONE)
    elseif cmd == "help" then
        print(L.TITLE .. ": " .. L.HELP)
    else
        ns.Toggle()
    end
end

-- Lead along the best loop: of the zone the player is in when it has one, else the best zone's.
function ns.LeadBest()
    local here = ns.Here()
    local rows = ns.ZoneRows(ns.Mode())
    local pick = rows[1]
    for _, r in ipairs(rows) do if r.map == here then pick = r end end
    return pick and ns.StartLoop(pick.map, pick.which, pick.loop) or false
end

-- Events ----------------------------------------------------------------------------------------------

function ns.Enter()
    if ns.HookWorldMap then ns.HookWorldMap() end
    if ns.ApplyFarmKey then ns.ApplyFarmKey() end
    ns.ApplySwap()
    -- the zone's places are read a moment after the loading screen, never in it
    C_Timer.After(2, function()
        ns.entered = true
        if ns.paused then return end
        if ns.ResumeLoop then ns.ResumeLoop() end
        if ns.StartPins then ns.StartPins() end
        if ns.GroundApply then ns.GroundApply() end
        ns.StartTracking()
        ns.NoteRide()
        if ns.LiveApply then ns.LiveApply() end
        if ns.NearApply then ns.NearApply() end
        if ns.PingApply then ns.PingApply() end
        if ns.CircleApply then ns.CircleApply() end
        ns.CheckTrainer()
    end)
end

-- Skill and level news come in bursts: one look a moment later.
local waiting
local function later()
    ns.ForgetSkills()
    if waiting then return end
    waiting = true
    C_Timer.After(0.5, function()
        waiting = nil
        if ns.paused then return end
        ns.CheckTrainer()
        ns.Changed(true)
        if not ns.entered then return end
        -- a profession learned or dropped
        if ns.GroundApply then ns.GroundApply() end
        if ns.NearApply then ns.NearApply() end
        if ns.PingApply then ns.PingApply() end
        if ns.CircleApply then ns.CircleApply() end
    end)
end

local EVENTS = { "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "LOOT_READY", "LOOT_CLOSED",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "MINIMAP_UPDATE_TRACKING", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_DEAD",
    "UNIT_SPELLCAST_SUCCEEDED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "LEARNED_SPELL_IN_SKILL_LINE",
    "MODIFIER_STATE_CHANGED", "PLAYER_LOGOUT", "TRAIT_CONFIG_UPDATED" }

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2, a3)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliGatheringDB) ~= "table" then GulliGatheringDB = {} end
        if type(GulliGatheringCharDB) ~= "table" then GulliGatheringCharDB = {} end
        ns.db, ns.cdb = GulliGatheringDB, GulliGatheringCharDB
        ns.Skin.SavedTables(ns.db, "taken", "found", "panelPoint", "farmPoint", "nearSaved")
        ns.Skin.SavedTables(ns.cdb, "loop", "trainer", "ground")
        -- on at first until 1.2.0, so an older save holds a choice nobody made: off once for everybody
        if not ns.db.skinOff then ns.db.skinOff, ns.db.tellSkin = true, false end
        -- off at first until 1.5.2: on once for everybody, and off again for good when the player says so
        if not ns.db.liveOn then ns.db.liveOn, ns.db.live = true, true end
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        ns.Mend()
        for _, e in ipairs(EVENTS) do self:RegisterEvent(e) end
        return
    end
    if ns.paused then
        -- what a crash left behind goes back also while the module is switched off
        if event == "PLAYER_ENTERING_WORLD" then
            if ns.LiveMap then ns.LiveMap.Leftover() end
            if ns.NearApply then ns.NearApply() end
            if ns.PingApply then ns.PingApply() end
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.ForgetSkills()
        if ns.GroundEnter then ns.GroundEnter() end
        if ns.LiveEvent then ns.LiveEvent(event) end
        ns.Enter()
        if ns.FarmEvent then ns.FarmEvent(event, a1 or a2) end
    elseif event == "PLAYER_LOGOUT" then
        if ns.GroundLeave then ns.GroundLeave() end
        if ns.LiveEvent then ns.LiveEvent(event) end
        if ns.NearEvent then ns.NearEvent(event) end
    elseif event == "MODIFIER_STATE_CHANGED" then
        if ns.FarmEvent then ns.FarmEvent(event) end
    elseif event == "LOOT_READY" then
        ns.OnLoot()
    elseif event == "LOOT_CLOSED" then
        ns.lastLoot = nil
        if ns.LookForCorpse then ns.LookForCorpse() end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then ns.OnCast(a3) end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if a1 == ADDON then ns.SwapRefused() end
    elseif event == "TRAIT_CONFIG_UPDATED" then
        ns.GoldChanged() -- a Legacy talent may bring more scarce materials
        ns.Changed()
    elseif event == "SKILL_LINES_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
        later()
    else
        -- the minimap goes home before the farm map or a fight can keep it
        if ns.LiveEvent then ns.LiveEvent(event) end
        if ns.TrackEvent then ns.TrackEvent(event) end
        if ns.FarmEvent then ns.FarmEvent(event) end
        if event == "ZONE_CHANGED_NEW_AREA" then ns.Changed() end
        -- the speed comes a moment after the mount
        if event == "PLAYER_MOUNT_DISPLAY_CHANGED" then C_Timer.After(1, function() ns.NoteRide() end) end
        if event == "PLAYER_REGEN_ENABLED" and ns.entered and ns.GroundApply then ns.GroundApply() end
        if (event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST") and ns.LoopPin then ns.LoopPin() end
    end
end)

SLASH_GULLIGATHERING1 = "/ggt"
SLASH_GULLIGATHERING2 = "/gathering"
SlashCmdList.GULLIGATHERING = function(msg) ns.Slash(msg) end

function GulliGathering_Toggle() ns.Toggle() end

ns.OPT_ICON = {
    worldMap = "Interface\\Icons\\INV_Misc_Map_01", mapLoop = "Interface\\Icons\\Ability_TownWatch", pins = "Interface\\Icons\\INV_Misc_Map08",
    high = "Interface\\Icons\\INV_Misc_Flower_02", grey = "Interface\\Icons\\INV_Misc_Herb_07",
    noProf = "Interface\\Icons\\INV_Misc_Eye_01",
    hideMin = "Interface\\Icons\\INV_Misc_PocketWatch_01", waypoint = "Interface\\Icons\\INV_Misc_Spyglass_03",
    groundLoop = "Interface\\Icons\\Ability_TownWatch", groundRings = "Interface\\Icons\\INV_Misc_Flower_02",
    groundPath = "Interface\\Icons\\Ability_Rogue_Sprint", groundPrice = "Interface\\Icons\\INV_Misc_Coin_02",
    groundData = "Interface\\Icons\\INV_Misc_Map_01", circle = "Interface\\Icons\\INV_Misc_Spyglass_02",
    live = "Interface\\Icons\\INV_Misc_Eye_01", liveState = "Interface\\Icons\\INV_Misc_Eye_01",
    near = "Interface\\Icons\\Spell_Holy_HolyBolt", ping = "Interface\\Icons\\INV_Misc_Bell_01",
    farmKey = "Interface\\Icons\\INV_Misc_Key_04", farmMount = "Interface\\Icons\\Ability_Mount_RidingHorse",
    farmSize = "Interface\\Icons\\INV_Misc_Map_01", farmAlpha = "Interface\\Icons\\Spell_Nature_Invisibilty",
    farmShape = "Interface\\Icons\\INV_Misc_Gem_Pearl_04", farmCombat = "Interface\\Icons\\Ability_DualWield",
    swap = "Interface\\Icons\\Spell_Nature_EarthBind", swapEvery = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    tellTrack = "Interface\\Icons\\INV_Misc_Bell_01", tellSkin = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    tellTrainer = "Interface\\Icons\\INV_Misc_Book_11",
}

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    local function opt(key)
        local up = key:upper()
        return { label = L["OPT_" .. up], tip = L["TIP_" .. up], icon = ns.OPT_ICON[key],
                 get = function() return ns.db ~= nil and ns.db[key] == true end,
                 set = function(v) ns.SetPref(key, v) end }
    end
    register({
        -- what Export / import of the hub carries: settings only, never the places found
        export = function() return { { db = "GulliGatheringDB", keys = ns.DEFAULTS, also = { "farmKey" } } } end,
        key = "Gathering",
        icon = ns.ICON,
        slash = "/ggt",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.Reset() end,
        move = function(on) if ns.MovePanel then ns.MovePanel(on) end end,
        frames = { { key = "next", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
                     frame = function() return ns.PanelFrame and ns.PanelFrame() end } },
        alt = { text = L.ALT_FARM, run = function() if ns.ToggleFarm and not ns.paused then ns.ToggleFarm() end end },
        options = { opt("worldMap"), opt("pins"), opt("swap"), opt("tellTrack"), opt("tellSkin"), opt("tellTrainer") },
    })
end
