-- The run tracker's rules (owner's request of 2026-12-02): what one visit of a dungeon copy
-- brought (the coins picked up, the experience), which wing it is, and the bosses and rares as
-- circles with how many items of My BiS List each can drop. RunTracker.lua only draws them.

local _, ns = ...

local function data() return ns.Data or {} end
local secret = ns.Game.Secret
local function now() return (GetTime and GetTime()) or time() end

-- Money that came in counts as picked-up coins only with the game's loot money line this
-- close to it, before or after.
ns.RUN_MONEY_WAIT = 2
-- A group of bosses of which only one comes in a run (the Ring of Law): any kill is the stop's.
ns.RUN_ANY = { LAW = true }
-- At most this many circles in a row (owner).
ns.RUN_ROW = 5

local function inside()
    if not IsInInstance then return false end
    local ok, kind = IsInInstance()
    return ok and (kind == "party" or kind == "raid") or false
end

-- A raid's run is its lockout (Map.lua), so a long break there starts nothing.
local function inRaid()
    local ok, kind = false, nil
    if IsInInstance then ok, kind = IsInInstance() end
    return ok and kind == "raid" or false
end

local function instanceMap()
    if not GetInstanceInfo then return nil end
    local id = select(8, GetInstanceInfo())
    return type(id) == "number" and id or nil
end

local function me()
    local guid = UnitGUID and UnitGUID("player")
    return type(guid) == "string" and guid or "?"
end

-- The numbers of one visit: ns.db.runStat = { map, copy, who, money, xp, at }. One copy of an
-- instance is one reset (owner, 2026-12-02): another copy, another instance or another
-- character starts from zero, a reload and a walk out and back in keep them. The same instance
-- dungeon again after ns.RUN_GAP with nothing counted (`last`) is another copy too: a reset nobody told us
-- of (a member whose leader reset) must not add one visit's coins to the next.
local function fresh(map, copy)
    local t = time()
    local s = { map = map, copy = copy, who = me(), money = 0, xp = 0, at = t, last = t }
    ns.db.runStat = s
    return s
end

local lastMoney, lastXP, lastMax
-- coinAt: when the game last said coins were looted (apart from the worth's lootAt below)
local pendMoney, pendAt, coinAt, questMoney, questAt

local function baseline()
    local m = GetMoney and GetMoney()
    lastMoney = (type(m) == "number" and not secret(m)) and m or nil
    local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
    if type(xp) == "number" and not secret(xp) and type(max) == "number" and not secret(max) then
        lastXP, lastMax = xp, max
    else
        lastXP, lastMax = nil, nil
    end
    pendMoney, pendAt, coinAt, questMoney, questAt = nil, nil, nil, nil, nil
end

function ns.RunStat()
    return ns.db and ns.inRun and ns.db.runStat or nil
end

-- What the run's loot is worth (owner's request of 2026-12-03): only with Gulli Farm Tracker,
-- read through its global in a pcall. The items it counted since the character came in are
-- kept in runStat.items; their worth is Farm Tracker's own estimate (vendor, auction,
-- disenchanting), asked again only when an item came or LOOT_FRESH seconds passed.
ns.LOOT_FRESH = 30
local lootBase, lootAt, lootWorth

local function farm()
    local api = type(GulliFarmTrack) == "table" and GulliFarmTrack
    if api and type(api.Items) == "function" and type(api.Worth) == "function" then return api end
    return nil
end
function ns.HasFarm() return farm() ~= nil end

-- Adds what Farm Tracker counted since the last look to the run. Its session may start anew
-- (a count that went down): then only the base moves. Returns true when an item came, nil
-- when Farm Tracker did not answer.
function ns.RunLootSync()
    local s, api = ns.RunStat(), farm()
    if not (s and api) then lootBase = nil return nil end
    local ok, items = pcall(api.Items)
    if not ok or type(items) ~= "table" then lootBase = nil return nil end
    local came = false
    if lootBase then
        for id, n in pairs(items) do
            local had = lootBase[id] or 0
            if type(id) == "number" and type(n) == "number" and n > had then
                s.items = s.items or {}
                s.items[id] = (s.items[id] or 0) + (n - had)
                came = true
            end
        end
    end
    lootBase = items
    if came then lootAt = nil end
    return came
end

-- The run's loot at its worth, coins and items together: { total, items, coins, unknown },
-- or nil without Farm Tracker.
function ns.RunLoot()
    local s, api = ns.RunStat(), farm()
    if not (s and api) then return nil end
    if ns.RunLootSync() == nil then return nil end
    local t = now()
    if not (lootWorth and lootAt and t - lootAt < ns.LOOT_FRESH) then
        local ok, total, unknown = pcall(api.Worth, s.items or {})
        if not ok or type(total) ~= "number" then return nil end
        lootWorth, lootAt = { items = total, unknown = tonumber(unknown) or 0 }, t
    end
    local coins = s.money or 0
    return { total = lootWorth.items + coins, items = lootWorth.items, coins = coins, unknown = lootWorth.unknown }
end

-- Today's Reals of the dungeon for the tracker's corner: { got, total }, or nil when the
-- character is too low or the dungeon gives none.
function ns.RunReals(key)
    local level = UnitLevel and UnitLevel("player")
    if type(level) ~= "number" or secret(level) or level < (ns.REAL_LEVEL or 60) then return nil end
    local r = ns.Reals and ns.Reals(key)
    if not r or (r.total or 0) <= 0 then return nil end
    return { got = r.got, total = r.total }
end

-- A loading screen or a new zone: inside a dungeon the visit's numbers are found again or
-- started; outside nothing counts and a tracker closed by its cross may show again. A dungeon
-- is left only through a loading screen, so without one (`loading` false) a moment where the
-- game says "not inside" changes nothing: the tracker never goes while the player is inside.
local function forget()
    local s = ns.inRun and ns.db and ns.db.runStat
    if s then s.last = time() end
    lootBase, lootAt, lootWorth = nil, nil, nil
    ns.inRun, ns.runClosed, ns.seenWing, ns.seenAt, ns.seenHow = nil, nil, nil, nil, nil
    ns.manualWing, ns.manualAt = nil, nil
    ns.runFight, ns.runPick = nil, nil
end
-- The module is paused: the visit is found again when it goes on, so nothing that came
-- meanwhile is counted.
function ns.RunLeave() forget() end
function ns.RunEnter(loading)
    if not ns.db then return end
    if not inside() then
        if loading or not ns.inRun then forget() end
        return
    end
    local map, s = instanceMap(), ns.db.runStat
    -- a new area inside the same instance changes nothing
    if ns.inRun and s and (not map or s.map == map) then return end
    ns.inRun, ns.seenWing, ns.seenAt, ns.seenHow = true, nil, nil, nil
    ns.manualWing, ns.manualAt = nil, nil
    baseline()
    lootBase, lootAt, lootWorth = nil, nil, nil
    if not s or s.who ~= me() or (map and s.map and s.map ~= map)
        or (not inRaid() and time() - (s.last or s.at or 0) > ns.RUN_GAP) then
        fresh(map)
    elseif map and not s.map then
        s.map = map
    end
    ns.RunGate(loading)
    if ns.NoteRoom then ns.NoteRoom() end
    ns.RunLootSync()   -- what Farm Tracker counted before this moment is not the run's
end
-- Inside a dungeon whose entry no event told us of: the visit starts now.
function ns.RunEnsure()
    if ns.db and not ns.inRun and inside() then ns.RunEnter(false) end
    return ns.inRun == true
end

-- The ordinary mobs only one wing of an instance has, by npc id: one in the target, under the
-- mouse or on a nameplate tells the wing like a boss does.
local function wingMobs(key, ids, into)
    for _, id in ipairs(ids) do into[id] = key end
    return into
end
ns.WING_MOBS = {}
-- Stratholme: the Scarlet Crusade holds the living side, the Scourge's own kinds the undead one
wingMobs("STRATL", { 10418, 10419, 10420, 10421, 10422, 10423, 10424, 10425, 10426, 11043, 11054 }, ns.WING_MOBS)
wingMobs("STRATU", { 10394, 10399, 10412, 10413, 10416, 10417 }, ns.WING_MOBS)
-- Dire Maul: Warpwood and Wildspawn east, Eldreth and the arcane ones west, the Gordok north
wingMobs("DME", { 13022, 13276, 11461, 11462, 11464, 11465, 13021, 13196, 13197, 11451, 11452, 11453, 11454,
                  11455, 11456, 11457 }, ns.WING_MOBS)
wingMobs("DMW", { 11458, 11459, 11469, 11470, 11471, 11472, 11473, 11475, 11480, 11483, 11484 }, ns.WING_MOBS)
wingMobs("DMN", { 11441, 11444, 11445, 11448, 11450, 13036 }, ns.WING_MOBS)
-- Blackrock Spire: Spirestone, Smolderthorn, Firebrand, Bloodaxe and the spiders below, the
-- Rage Talon and Blackhand's own above (the Scarshield stand at the door of both)
wingMobs("LBRS", { 9197, 9198, 9199, 9200, 9201, 9216, 9239, 9240, 9241, 9259, 9261, 9262, 9264, 9265, 9266, 9267,
                   9268, 9269, 9583, 9692, 9693, 9696, 9716, 9717, 10374, 10375 }, ns.WING_MOBS)
wingMobs("UBRS", { 9096, 9817, 9818, 9819, 10083, 10161, 10258, 10316, 10317, 10318, 10319, 10366, 10371, 10372,
                   10442, 10447, 10683, 10742 }, ns.WING_MOBS)

-- The rooms of one wing by the game's English name, lower case (the text under the minimap).
-- Another language learns its rooms from the bosses killed in them (ns.LearnRoom).
local function wingRooms(key, names, into)
    for _, n in ipairs(names) do into[n] = key end
    return into
end
ns.WING_ROOMS = {
    ["Stratholme"] = wingRooms("STRATU", { "elders' square", "the gauntlet", "slaughter square", "the slaughter house" },
        wingRooms("STRATL", { "king's square", "market row", "crusaders' square", "festival lane", "the scarlet bastion",
            "the hall of lights", "the hoard", "the crimson throne" }, {})),
    ["Dire Maul"] = wingRooms("DMN", { "gordok commons", "the gordok commons", "halls of destruction" },
        wingRooms("DMW", { "capital gardens", "court of the highborne", "prison of immol'thar", "the athenaeum" },
            wingRooms("DME", { "warpwood quarter", "the hidden reach", "the conservatory", "the shrine of eldretharr" }, {}))),
    ["Blackrock Spire"] = wingRooms("UBRS", { "hall of binding", "the rookery", "hall of blackhand", "blackrock stadium",
            "dragonspire hall", "the furnace", "the beast's lair", "spire throne" },
        wingRooms("LBRS", { "hordemar city", "tazz'alaor", "skitterweb tunnels", "mok'doom", "the storehouse",
            "halycon's lair", "chamber of battle", "the burning shrine" }, {})),
}

-- The room's name as the game gives it now, lower case, or nil (a secret text is never read).
function ns.RoomHere()
    for _, get in ipairs({ GetSubZoneText, GetMinimapZoneText }) do
        if type(get) == "function" then
            local ok, text = pcall(get)
            if ok and type(text) == "string" and not secret(text) and text ~= "" then return text:lower() end
        end
    end
    return nil
end

local function instanceOfWings()
    local id = instanceMap()
    local inst = id and ns.WING_MAPS and ns.WING_MAPS[id]
    if inst then return inst end
    local name = GetInstanceInfo and GetInstanceInfo()
    if type(name) ~= "string" then return nil end
    for _, d in ipairs(ns.Dungeons(1)) do
        local english = ns.WINGS[d.key]
        if english and (english == name or ns.AreaName(d.areas and d.areas[1]) == name) then return english end
    end
    return nil
end

local function learned(inst)
    local all = ns.db and ns.db.rooms
    local loc = (GetLocale and GetLocale()) or "enUS"
    return type(all) == "table" and all[loc] and all[loc][inst] or nil
end

-- The wing the player's room belongs to, or nil: a known room, else one learned from a kill.
function ns.RoomWing()
    if not inside() then return nil end
    local inst = instanceOfWings()
    local room = inst and ns.RoomHere()
    if not room then return nil end
    local key = (ns.WING_ROOMS[inst] or {})[room] or (learned(inst) or {})[room]
    if key == "shared" then return nil end
    return key
end

-- A boss of a wing died here: a room no list has is that wing's from now on, and a room two
-- wings' bosses died in tells nothing.
function ns.LearnRoom(key)
    local inst = key and ns.WINGS[key]
    if not (inst and ns.db and inside()) then return end
    local room = ns.RoomHere()
    if not room or (ns.WING_ROOMS[inst] or {})[room] then return end
    local loc = (GetLocale and GetLocale()) or "enUS"
    if type(ns.db.rooms) ~= "table" then ns.db.rooms = {} end
    ns.db.rooms[loc] = ns.db.rooms[loc] or {}
    ns.db.rooms[loc][inst] = ns.db.rooms[loc][inst] or {}
    local t = ns.db.rooms[loc][inst]
    if t[room] == nil then t[room] = key elseif t[room] ~= key then t[room] = "shared" end
end

-- A door the player came in by that no gate names yet (ns.RunGate): the first wing a kill or a
-- creature of this visit tells is kept as that door's wing in db.gates (owner, 2026-12-04:
-- Dire Maul East has three doors, and the data names only one).
local doorMiss
local function learnDoor(key)
    local m = doorMiss
    if not (m and key and ns.WINGS[key] == m.inst and m.map == instanceMap()) then return end
    doorMiss = nil
    if type(ns.db.gates) ~= "table" then ns.db.gates = {} end
    if type(ns.db.gates[m.inst]) ~= "table" then ns.db.gates[m.inst] = {} end
    local t = ns.db.gates[m.inst]
    if #t >= ns.GATES_LEARN_MAX then return end
    t[#t + 1] = { key, m.x, m.y }
end
ns.LearnDoor = learnDoor

-- A sign of the wing seen now (`how`: "seen" a creature, "room"). Returns true when it changed.
local function sign(key, how)
    if not (key and ns.WINGS[key]) then return false end
    if how == "seen" then learnDoor(key) end
    local changed = ns.seenWing ~= key
    ns.seenWing, ns.seenAt, ns.seenHow = key, time(), how
    return changed
end

local roomWait
-- The wings of the instance the player is in, in the journal's order (the same whatever wing
-- shows), or an empty list where the dungeon has no wings.
function ns.WingKeys()
    local here = inside() and ns.CurrentDungeon()
    local inst = here and ns.WINGS[here.key]
    local keys = {}
    if not inst then return keys end
    for _, d in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do
        if ns.WINGS[d.key] == inst then keys[#keys + 1] = d.key end
    end
    return keys, here.key
end

-- The arrows beside the tracker's name (owner's request of 2026-12-05): the next (dir 1) or
-- the wing before (-1), round the list. The pick is kept in memory only, for this visit, and
-- only until a newer sign tells the wing (ns.CurrentDungeon). Returns the wing now shown.
function ns.StepWing(dir)
    if not (ns.db and ns.RunEnsure()) or ns.paused then return nil end
    local keys, cur = ns.WingKeys()
    if #keys < 2 then return nil end
    local at = 1
    for i, k in ipairs(keys) do if k == cur then at = i end end
    local key = keys[(at - 1 + (dir == -1 and -1 or 1)) % #keys + 1]
    ns.manualWing, ns.manualAt = key, time()
    roomWait = nil
    if ns.RefreshRun then ns.RefreshRun(true) end
    if ns.Refresh then ns.Refresh() end
    return key
end

-- Instances whose wings lie over each other: the game names a room by the ground under the
-- player, so the upper wing's bridges read as the lower wing's rooms (Hordemar City under the
-- way to Drakkisath). There a room only tells the wing while no kill and no creature has.
ns.WING_ROOMS_WEAK = { ["Blackrock Spire"] = true }

-- The player walked into another room: its wing, when the room has one. A room that speaks
-- against the wing already known is an indirect sign: it takes the wing only once the player
-- stayed in that wing's rooms for ns.ROOM_HOLD seconds (owner, 2026-12-04: 20), a kill at once.
ns.ROOM_HOLD = 20
local function knownWing(inst)
    -- a wing picked by hand is the known one: a room against it waits like against any other
    if ns.manualWing and ns.WINGS[ns.manualWing] == inst then
        local d, how = ns.CurrentDungeon()
        if d and how == "manual" then return d.key, how end
    end
    local seen = ns.seenWing and ns.WINGS[ns.seenWing] == inst and ns.seenWing or nil
    local wing, wingAt = ns.RunWing(ns.db.run)
    local killed = wing and ns.WINGS[wing] == inst and wing or nil
    if seen and killed then
        if (ns.seenAt or 0) > (wingAt or 0) then return seen, ns.seenHow end
        return killed, "kill"
    end
    if seen then return seen, ns.seenHow end
    return killed, killed and "kill" or nil
end
function ns.NoteRoom()
    if not (ns.db and ns.inRun) then return false end
    local key = ns.RoomWing()
    local inst = key and ns.WINGS[key]
    if not inst then roomWait = nil return false end
    local known, how = knownWing(inst)
    if known and known ~= key then
        if ns.WING_ROOMS_WEAK[inst] and how ~= "room" then roomWait = nil return false end
        if not (roomWait and roomWait.key == key) then
            roomWait = { key = key, at = time() }
            if C_Timer and C_Timer.After then
                C_Timer.After(ns.ROOM_HOLD + 1, function()
                    if ns.inRun and ns.NoteRoom() and ns.Refresh then ns.Refresh() end
                end)
            end
            return false
        end
        if time() - roomWait.at < ns.ROOM_HOLD then return false end
    end
    roomWait = nil
    return sign(key, "room")
end

-- The portals of an instance of wings, outside: each wing's door on its zone's map, in percent
-- (area id of the zone, then { wing, x, y }). The spot the player stood at when the loading
-- screen came tells the wing at once, before any room, mob or kill (owner's request of
-- 2026-12-04: Dire Maul's three doors).
ns.WING_GATES = {
    -- Dire Maul East: the courtyard door from AzerothCompendium, the back door under Lariss
    -- Pavilion (Crescent Key) at Azj'Tordin above it, AllTheThings; its second front door, from
    -- Eldreth Row, is learned (ns.LearnDoor)
    ["Dire Maul"] = { area = 357, { "DMN", 62.5, 24.9 }, { "DMW", 60.3, 30.2 }, { "DME", 64.8, 30.2 },
        { "DME", 76.7, 37.2 } },
    ["Stratholme"] = { area = 139, { "STRATL", 31.3, 15.7 }, { "STRATU", 47.9, 23.9 } },
}
ns.GATE_NEAR = 3      -- percent of the zone's map from a door
ns.GATE_LEARN = 6     -- a spot this near a known door may be another door of the instance
ns.GATES_LEARN_MAX = 8
ns.GATE_FRESH = 120   -- seconds from the spot outside to the loading screen

-- Where the player stands outside, kept for the next loading screen: the zone map's name (and
-- its parent's) and the spot in percent. Nothing inside an instance, nothing secret.
function ns.NoteOutside()
    if inside() then return end
    local MAP = C_Map
    if not (MAP and MAP.GetBestMapForUnit and MAP.GetPlayerMapPosition) then return end
    local ok, id = pcall(MAP.GetBestMapForUnit, "player")
    if not ok or type(id) ~= "number" or secret(id) then return end
    local okP, pos = pcall(MAP.GetPlayerMapPosition, id, "player")
    if not (okP and pos and pos.GetXY) then return end
    local x, y = pos:GetXY()
    if type(x) ~= "number" or type(y) ~= "number" or secret(x) or secret(y) or (x == 0 and y == 0) then return end
    local names = {}
    local info = MAP.GetMapInfo and MAP.GetMapInfo(id)
    if info and type(info.name) == "string" then names[#names + 1] = info.name end
    local up = info and info.parentMapID and MAP.GetMapInfo and MAP.GetMapInfo(info.parentMapID)
    if up and type(up.name) == "string" then names[#names + 1] = up.name end
    ns.door = { names = names, x = x * 100, y = y * 100, at = time() }
end

local function nearest(list, x, y, best, bestD, limit)
    for _, g in ipairs(list or {}) do
        if type(g) == "table" and type(g[2]) == "number" and type(g[3]) == "number" and ns.WINGS[g[1]] then
            local dx, dy = x - g[2], y - g[3]
            local d = math.sqrt(dx * dx + dy * dy)
            if d <= limit and (not bestD or d < bestD) then best, bestD = g[1], d end
        end
    end
    return best, bestD
end

-- The wing whose door the player stood at just before this loading screen, or nil; as its
-- second value the spot when it lies near the instance's doors but on none (a door to learn).
function ns.GateWing()
    local door = ns.door
    if not door or time() - (door.at or 0) > ns.GATE_FRESH then return nil end
    local inst = instanceOfWings()
    local gates = inst and ns.WING_GATES[inst]
    if not gates then return nil end
    local zone = ns.AreaName and ns.AreaName(gates.area)
    local fits = false
    for _, n in ipairs(door.names or {}) do
        if n == zone or n == ns.WINGS_ZONE_EN[gates.area] then fits = true end
    end
    if not fits then return nil end
    local learned = type(ns.db and ns.db.gates) == "table" and ns.db.gates[inst] or nil
    local best, bestD = nearest(gates, door.x, door.y, nil, nil, ns.GATE_NEAR)
    best = nearest(type(learned) == "table" and learned or nil, door.x, door.y, best, bestD, ns.GATE_NEAR)
    if best then return best end
    if nearest(gates, door.x, door.y, nil, nil, ns.GATE_LEARN) then
        return nil, { inst = inst, x = door.x, y = door.y }
    end
    return nil
end
ns.WINGS_ZONE_EN = { [357] = "Feralas", [139] = "Eastern Plaguelands" }

-- A loading screen into an instance of wings: the door tells the wing, kept in the run's numbers
-- so a /reload inside keeps it. A door seen once is used once.
function ns.RunGate(loading)
    local s = ns.db and ns.db.runStat
    if not s then return end
    -- the first sign of the visit uses the door, whether the loading screen or the new area
    -- comes first
    local key, miss = ns.GateWing()
    if key or miss or loading then ns.door = nil end
    if miss then miss.map = instanceMap() end
    doorMiss = miss
    if key then
        s.gate, s.gateAt, s.gateMap = key, time(), instanceMap()
        sign(key, "gate")
        ns.seenAt = s.gateAt
    elseif ns.reloading and s.gate and s.gateMap == instanceMap() then
        ns.seenWing, ns.seenAt, ns.seenHow = s.gate, s.gateAt, "gate"
    elseif loading then
        s.gate, s.gateAt, s.gateMap = nil, nil, nil
    end
end

-- The instance was reset, or the player started a new run by hand: from zero.
function ns.RunStatReset()
    if not ns.db then return end
    ns.db.runStat = nil
    lootBase, lootAt, lootWorth = nil, nil, nil
    if ns.inRun then
        fresh(instanceMap(), ns.here and ns.here.copy or nil)
        baseline()
    end
end

local function addMoney(n)
    local s = ns.RunStat()
    if s and n > 0 then s.money, s.last = (s.money or 0) + n, time() end
end

local function vendorOpen()
    return MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() or false
end

-- PLAYER_MONEY: only coins picked up count (owner, 2026-12-02), so a gain waits for the game's
-- loot money line; a quest's reward, a sale and a trade never have one. The line's text is
-- never read.
function ns.RunMoney()
    local m = GetMoney and GetMoney()
    if type(m) ~= "number" or secret(m) then return false end
    local gain = lastMoney and (m - lastMoney) or 0
    lastMoney = m
    if gain <= 0 or not ns.RunStat() or vendorOpen() then return false end
    local t = now()
    if questMoney and questAt and t - questAt <= ns.RUN_MONEY_WAIT then
        local take = math.min(gain, questMoney)
        gain, questMoney = gain - take, questMoney - take
        if gain <= 0 then return false end
    end
    if coinAt and t - coinAt <= ns.RUN_MONEY_WAIT then
        addMoney(gain)
        return true
    end
    if pendAt and t - pendAt > ns.RUN_MONEY_WAIT then pendMoney = nil end
    pendMoney, pendAt = (pendMoney or 0) + gain, t
    return false
end

-- CHAT_MSG_MONEY: the game said coins were looted (the player's own or a share).
function ns.RunLootMoney()
    if not ns.RunStat() then return false end
    local t = now()
    coinAt = t
    local had = pendMoney and pendAt and t - pendAt <= ns.RUN_MONEY_WAIT and pendMoney or nil
    pendMoney, pendAt = nil, nil
    if had then addMoney(had) return true end
    return false
end

-- QUEST_TURNED_IN: its money is no loot.
function ns.RunQuestMoney(money)
    if type(money) ~= "number" or secret(money) or money <= 0 then return end
    questMoney, questAt = money, now()
    if pendMoney then pendMoney = math.max(0, pendMoney - money) end
end

-- PLAYER_XP_UPDATE: what the bar gained; a level up adds the rest of the old level.
function ns.RunXP()
    local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
    if type(xp) ~= "number" or secret(xp) or type(max) ~= "number" or secret(max) then return false end
    local gain = 0
    if lastXP then
        gain = xp - lastXP
        if gain < 0 then gain = (lastMax or lastXP) - lastXP + xp end
    end
    lastXP, lastMax = xp, max
    local s = ns.RunStat()
    if not s or gain <= 0 then return false end
    s.xp, s.last = (s.xp or 0) + gain, time()
    return true
end

-- Whether the character still levels: at the top level the tracker has no experience tile.
function ns.RunLevels()
    local level = UnitLevel and UnitLevel("player")
    if type(level) ~= "number" or secret(level) then return false end
    local top = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if type(top) ~= "number" or top <= 0 then top = 60 end
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    return level < top
end

-- The main boss's own name in an entry "A and B" whose other boss is `other`, whichever side it
-- stands on ("Jarien and Sothos" is named by Sothos, Jarien is the partner).
function ns.MainName(entry, other)
    if type(entry) ~= "string" or type(other) ~= "string" then return entry end
    local tail = " and " .. other
    if entry:sub(-#tail) == tail then return entry:sub(1, -#tail - 1) end
    local head = other .. " and "
    if entry:sub(1, #head) == head then return entry:sub(#head + 1) end
    return entry:match("^(.-) and ") or entry
end

-- A boss or a rare of the journal in `unit` (target, mouseover, a nameplate): its name in the
-- client's language is kept for the target macro, and in an instance of several wings it tells
-- the wing until a kill does. Returns true when the wing changed.
function ns.NoteSeen(unit)
    if not (ns.db and ns.inRun and type(unit) == "string" and UnitGUID) then return false end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or secret(guid) then return false end
    local npc = ns.NpcOf(guid)
    local key = npc and ns.BossDungeon(ns.BossMain(npc))
    -- an ordinary mob that only one wing has tells the wing too
    if not key then return sign(npc and ns.WING_MOBS[npc], "seen") end
    local okName, name = pcall(UnitName, unit)
    if okName and type(name) == "string" and not secret(name) and name ~= "" then
        if type(ns.db.names) ~= "table" then ns.db.names = {} end
        ns.db.names[npc] = name
    end
    -- a boss of the run that stands alive again, still an enemy: the instance was reset
    local okDead, dead = pcall(UnitIsDead, unit)
    local okFoe, foe = pcall(UnitCanAttack, "player", unit)
    if okDead and dead == false and okFoe and foe == true and ns.SeenAlive and ns.SeenAlive(npc) then return true end
    -- a boss's corpse in sight: it died in this run, also when somebody else looted it or its
    -- loot lies in a chest (Jarien and Sothos); a reset brings the corpses back alive
    if okDead and dead == true and ns.NoteRunKill and ns.RunKilled then
        local main = ns.BossMain(npc)
        if not ns.RunKilled(key, main) and ns.NoteRunKill(npc, nil, guid) then return true end
    end
    return sign(key, "seen")
end

-- The name /targetexact needs: the one seen on the creature, else the client's own from the
-- creature's link, else the data's in the client's language, else the English one.
local asked = {}
function ns.BossTargetName(npc, english)
    local saved = ns.db and ns.db.names and ns.db.names[npc]
    if saved then return saved end
    if asked[npc] then return asked[npc] end
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if get then
        local ok, info = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npc))
        local line = ok and type(info) == "table" and type(info.lines) == "table" and info.lines[1]
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not secret(text) and text ~= "" and text ~= UNKNOWNOBJECT
            and text ~= RETRIEVING_DATA then
            asked[npc] = text
            return text
        end
    end
    return ns.BossCreatureName and ns.BossCreatureName(npc, english) or english
end

-- The target macro of a circle: one boss by its exact name; for a group the names one after
-- another, the later ones only while nothing is targeted. Cut to the game's 255 characters.
function ns.RunMacro(names)
    if #names == 0 then return "" end
    if #names == 1 then return "/targetexact " .. names[1] end
    local out = "/cleartarget [nocombat]"
    for i, n in ipairs(names) do
        local line = "\n/targetexact " .. (i > 1 and "[noexists] " or "") .. n
        if #out + #line > 255 then break end
        out = out .. line
    end
    return out
end

-- My BiS List's upgrades by the boss that drops them: npc -> { { item, pct, slotName, rank } }.
-- Only what is better than what is worn and not carried counts (owner, 2026-12-02). Kept
-- until the bags change.
local bisBy
function ns.RunBisStale() bisBy = nil end
local function bisOf(npc)
    if not bisBy then
        bisBy = {}
        local want = {}
        if ns.HasBis and ns.HasBis() then
            local ok, wants = pcall(GulliMyBisList.Wants, { level = true, raids = true })
            if ok and type(wants) == "table" then
                -- by what the boss drops: the item, or the token of a tier 1 piece (ns.BisWantsByDrop)
                local up = {}
                for _, w in ipairs(wants) do
                    if type(w) == "table" and not w.worse then up[#up + 1] = w end
                end
                want = ns.BisWantsByDrop(up)
            end
        end
        if next(want) then
            for key, rows in pairs(data().boss or {}) do
                local raid = ns.IsRaid and ns.IsRaid(key)
                for _, b in ipairs(rows) do
                    local list
                    for _, l in ipairs(b[9] or {}) do
                        local w = want[l[1]]
                        if w and w.raid and not raid then w = nil end
                        if w then
                            list = list or {}
                            list[#list + 1] = { item = w.item, quality = w.token == nil and l[2] or nil, pct = l[3] or 0,
                                                slotName = w.slotName, rank = w.rank or 99, token = w.token ~= nil and l[1] or nil }
                        end
                    end
                    if list then bisBy[b[1]] = list end
                end
            end
        end
    end
    return bisBy[npc]
end
ns.RunBisOf = bisOf

-- The circles of a dungeon: the bosses on its way in order, then the rares. A group that is
-- one stop of a run (the arena, the balcony) is one circle. Each: { npc, npcs, name, names,
-- level, display, rare, group, dead, killed, of, bis = { items }, next }.
function ns.RunCircles(key)
    local bosses, rares, groups = {}, {}, {}
    local run = ns.Run(key)
    local function died(npc)
        return run.killed[npc] == true or (run.each or {})[npc] == true
    end
    for _, b in ipairs((data().boss or {})[key] or {}) do
        local flag = b[7] or 0
        if flag ~= 2 then
            local g = ns.BossGroup(b[1])
            local c = g and g.one and groups[g.key]
            if not c then
                c = { npc = b[1], npcs = {}, name = ns.BossName(b[1], b[2]), names = {}, level = b[5] or b[4] or 0,
                      display = ns.DisplayOf(b), rare = flag == 1, killed = 0, bis = {},
                      wing = b[10] or "" }
                if g and g.one then
                    c.group, c.name = g.key, ns.GroupName(g)
                    groups[g.key] = c
                end
                local list = c.rare and rares or bosses
                list[#list + 1] = c
            end
            c.npcs[#c.npcs + 1] = b[1]
            -- two bosses shown as one entry ("A and B"): each by its own name
            local also = (data().also or {})[b[1]]
            c.names[#c.names + 1] = ns.BossTargetName(b[1], also and ns.MainName(b[2], also[1][3]) or b[2])
            for _, a in ipairs(also or {}) do c.names[#c.names + 1] = ns.BossTargetName(a[1], a[3]) end
            if died(b[1]) then c.killed = c.killed + 1 end
            local seen = {}
            for _, e in ipairs(c.bis) do seen[e.item] = true end
            for _, e in ipairs(bisOf(b[1]) or {}) do
                if not seen[e.item] then c.bis[#c.bis + 1] = e end
            end
        end
    end
    local dead, nextSet = 0, false
    for _, list in ipairs({ bosses, rares }) do
        for _, c in ipairs(list) do
            c.of = #c.npcs
            if c.group and ns.RUN_ANY[c.group] then
                c.dead = c.killed > 0
            elseif c.group then
                c.dead = c.killed >= c.of
            else
                c.dead = ns.RunKilled(key, c.npc)
            end
            table.sort(c.bis, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                return a.item < b.item
            end)
        end
    end
    for i, c in ipairs(bosses) do
        c.index = i
        if c.dead then dead = dead + 1
        elseif not nextSet then c.next, nextSet = true, true end
    end
    -- the player's own next boss (ns.PickNext) wins over the order while it lives
    local pick = ns.runPick and ns.runPick.key == key and ns.runPick.npc
    if pick then
        local mine
        for _, c in ipairs(bosses) do
            for _, npc in ipairs(c.npcs) do if npc == pick then mine = c end end
        end
        if mine and not mine.dead then
            for _, c in ipairs(bosses) do c.next = nil end
            mine.next, mine.picked = true, true
        else
            ns.runPick = nil
        end
    end
    return bosses, rares, dead
end

-- The player's own next boss of a raid (owner's request of 2026-12-13: the raid knows better
-- which boss it goes to): a click on a boss's circle picks it, a click on the picked one gives
-- the order back, its death and leaving the raid do too. Memory only, never saved.
function ns.PickNext(key, npc)
    if not key or not npc or not ns.IsRaid(key) then return false end
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if b[1] == npc then
            if (b[7] or 0) ~= 0 or ns.RunKilled(key, npc) then return false end
            if ns.runPick and ns.runPick.key == key and ns.runPick.npc == npc then
                ns.runPick = nil
            else
                ns.runPick = { key = key, npc = npc }
            end
            return true
        end
    end
    return false
end

-- A sample for the hub's Unlock mode, outside a dungeon.
local function sample()
    local bosses = {}
    for i = 1, 5 do
        bosses[i] = { npc = 0, npcs = {}, name = "", names = {}, level = 0, display = 0, bis = {},
                      dead = i < 3, next = i == 3, index = i, of = 1, killed = 0, sample = true }
    end
    return { sample = true, name = ns.L.RUN_TITLE, money = 0, xp = 0, xpPct = 0, showXP = false,
             bosses = bosses, rares = {}, dead = 2, total = 5, secs = 0 }
end

-- What the tracker shows now, or nil outside a dungeon: { key, name, guess, money, xp, xpPct,
-- showXP, bosses, rares, dead, total, loot, reals, secs }. With `moving` (the Unlock mode) a sample.
function ns.RunTrackerView(moving)
    if not ns.db then return nil end
    local d, how = nil, nil
    if ns.RunEnsure() then d, how = ns.CurrentDungeon() end
    if not d then return moving and sample() or nil end
    local s = ns.db.runStat or {}
    local bosses, rares, dead = ns.RunCircles(d.key)
    local max = UnitXPMax and UnitXPMax("player")
    local pct = 0
    if type(max) == "number" and not secret(max) and max > 0 then pct = (s.xp or 0) / max * 100 end
    local wings = ns.WingKeys()
    local v = { key = d.key, name = ns.DungeonName(d), guess = how == "guess", how = how,
             wings = #wings > 1 and wings or nil,
             money = s.money or 0, xp = s.xp or 0, xpPct = pct, showXP = ns.RunLevels(),
             bosses = bosses, rares = rares, dead = dead, total = #bosses,
             loot = ns.RunLoot(), reals = ns.RunReals(d.key),
             secs = math.max(0, time() - (s.at or time())) }
    if ns.IsRaid(d.key) then
        v.raid = true
        v.fight = ns.RunFight(bosses)
        v.parts = ns.RunWings(bosses, v.fight)
        local till, saved = ns.RaidTill(d.key)
        if till then v.idLeft, v.idSaved = math.max(0, till - time()), saved end
        v.note = ns.RunNote(bosses, v.fight)
    end
    return v
end

-- The boss the raid fights now (owner's request of 2026-12-13: the tracker's note follows the
-- fight). ENCOUNTER_START names it by its encounter, else by the boss frames, else by its name;
-- ENCOUNTER_END and leaving the instance end it, and a fight older than ns.FIGHT_MAX is over.
ns.FIGHT_MAX = 30 * 60
function ns.RunFightStart(enc, name)
    local npc = ns.NpcOfEncounter and ns.NpcOfEncounter(enc)
    local here = inside() and ns.CurrentDungeon()
    local rows = here and (data().boss or {})[here.key] or {}
    local function known(id)
        if not id then return nil end
        id = ns.BossMain and ns.BossMain(id) or id
        for _, b in ipairs(rows) do if b[1] == id then return id end end
    end
    npc = known(npc)
    if not npc then
        for i = 1, 5 do
            local ok, g = pcall(UnitGUID, "boss" .. i)
            if ok and g and not secret(g) then npc = known(ns.NpcOf(g)) end
            if npc then break end
        end
    end
    if not npc and type(name) == "string" and not secret(name) then
        local low = ns.Game.Fold(name)
        for _, b in ipairs(rows) do
            local own = ns.BossTargetName and ns.BossTargetName(b[1], b[2])
            if (type(b[2]) == "string" and ns.Game.Fold(b[2]) == low) or (type(own) == "string" and ns.Game.Fold(own) == low) then
                npc = b[1]
                break
            end
        end
    end
    ns.runFight = npc and { npc = npc, at = time() } or nil
    return npc
end
function ns.RunFightEnd()
    local was = ns.runFight ~= nil
    ns.runFight = nil
    return was
end
-- The circle of the boss in the fight, nil without one.
function ns.RunFight(bosses)
    local f = ns.runFight
    if not f or time() - f.at > ns.FIGHT_MAX then ns.runFight = nil return nil end
    for _, c in ipairs(bosses or {}) do
        for _, npc in ipairs(c.npcs) do if npc == f.npc then return c end end
    end
    return nil
end

-- A raid's bosses under its parts, as the Bosses page has them: { wing, name, list, dead,
-- total, state } with state "done" (all dead), "here" (the part of the boss in the fight, else
-- of the next boss) or "ahead". Nil for a raid of one part.
function ns.RunWings(bosses, fight)
    local rows, by = {}, {}
    for _, c in ipairs(bosses or {}) do
        local w = c.wing or ""
        local r = by[w]
        if not r then
            r = { wing = w, name = w ~= "" and (ns.L["WING_" .. w]) or "", list = {}, dead = 0, total = 0 }
            by[w] = r
            rows[#rows + 1] = r
        end
        r.list[#r.list + 1] = c
        r.total = r.total + 1
        if c.dead then r.dead = r.dead + 1 end
    end
    if #rows < 2 then return nil end
    local here
    for _, r in ipairs(rows) do
        for _, c in ipairs(r.list) do
            if fight and c == fight then here = r end
        end
    end
    for _, r in ipairs(rows) do
        for _, c in ipairs(r.list) do
            if not here and c.next then here = r end
        end
    end
    for _, r in ipairs(rows) do
        r.state = (r.dead >= r.total and "done") or (r == here and "here") or "ahead"
    end
    return rows
end

-- The note card of the raid tracker: the boss in the fight, else the next one, with the short
-- notes of the player's role: { c, fight, name, role, has, open, lines = { { text, kind } } },
-- kind "main", "mine", "mark" (a target mark, only in a fight) or "none" (nobody wrote this
-- boss down). Nil once every boss is dead. Folded (`runNote` off) it keeps the main line.
function ns.RunNote(bosses, fight)
    local c = fight
    if not c then
        for _, b in ipairs(bosses or {}) do if b.next then c = b break end end
    end
    if not c then return nil end
    local role = ns.NoteRole()
    local open = ns.Get("runNote") ~= false
    local out = { c = c, fight = fight ~= nil, name = c.name, role = role, open = open, lines = {},
                  picked = fight == nil and c.picked or nil }
    local note
    for _, npc in ipairs(c.npcs) do note = note or ns.TacticNote(npc, role) end
    if not note then
        out.lines[1] = { ns.L.TAC_NONE, "none" }
        return out
    end
    out.has, out.npc = true, note.npc
    out.lines[1] = { ns.TacticMarkup(note.main, note.npc), "main" }
    if open then
        for _, s in ipairs(note.mine) do
            out.lines[#out.lines + 1] = { ns.TacticMarkup(s, note.npc), "mine" }
        end
        local t = fight and ns.Tactic(note.npc)
        local n = 0
        for _, m in ipairs(t and t.marks or {}) do
            if m.kind == "target" and n < ns.NOTE_MARKS then
                n = n + 1
                out.lines[#out.lines + 1] = { m.text, "mark", icon = m.icon }
            end
        end
    end
    return out
end
ns.NOTE_MARKS = 3

-- Whether the tracker shows: its switch (on at first, owner's decision of 2026-12-02), inside
-- a dungeon, and not closed by its cross for this visit.
-- The tracker shown again after its cross, or put away: the journal's button, a right click on
-- the minimap button and /gdj tracker. Outside a dungeon there is nothing to show, and it says so.
function ns.ToggleRun()
    if not ns.db or ns.paused then return false end
    if not ns.RunEnsure() then
        print("|cff9ad0ffGulli-DungeonPrep|r: " .. ns.L.RUN_OUTSIDE)
        return false
    end
    if ns.RunTrackerOn() then
        ns.runClosed = true
    else
        ns.runClosed = nil
        if ns.Get("runTracker") ~= true then ns.Set("runTracker", true) end
    end
    if ns.RefreshRun then ns.RefreshRun(true) end
    if ns.Refresh then ns.Refresh() end
    return ns.RunTrackerOn()
end

function ns.RunTrackerOn()
    return ns.db ~= nil and not ns.paused and ns.Get("runTracker") == true and ns.RunEnsure() and not ns.runClosed
end

-- The rares of a dungeon go into Gulli Mob Finder's list once the tracker shows it (behind
-- `runRares`, under the tracker's switch). Mob Finder gives each rare once, so one the player
-- took off its list stays off; here each dungeon is sent once a session. Returns how many were new.
local raresSent = {}
function ns.RaresToFinder(key)
    if not (ns.db and key and ns.Get("runTracker") == true and ns.Get("runRares") == true) then return 0 end
    if raresSent[key] then return 0 end
    local api = type(GulliMobFinder) == "table" and GulliMobFinder.AddRares
    if type(api) ~= "function" then return 0 end
    local list = {}
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 1 then list[#list + 1] = { b[1], ns.BossTargetName(b[1], b[2]) } end
    end
    raresSent[key] = true
    if #list == 0 then return 0 end
    local name = ns.DungeonName(key)
    local ok, n = pcall(api, list, name ~= "" and name or nil)
    return ok and tonumber(n) or 0
end
function ns.RaresSentReset() raresSent = {} end

-- The lines of a circle's tooltip: { text, color key } (gold, text, muted, good, warn).
function ns.RunTip(c, total, raid)
    local L = ns.L
    local out = { { c.name, "gold" } }
    if c.rare then
        out[#out + 1] = { L.RUN_RARE:format(c.level), "muted" }
    else
        out[#out + 1] = { L.RUN_BOSS_N:format(c.index or 0, total or 0, c.level), "muted" }
    end
    -- in a raid: its part, the fight in short and what the player's role does
    if raid and not c.rare then
        local w = c.wing or ""
        if w ~= "" then out[#out + 1] = { L["WING_" .. w], "muted" } end
        local role = ns.NoteRole()
        local note
        for _, npc in ipairs(c.npcs) do note = note or ns.TacticNote(npc, role) end
        if note then
            out[#out + 1] = { L.RUN_NOTE_ALL, "head" }
            for _, s in ipairs(note.all) do out[#out + 1] = { ns.TacticMarkup(s, note.npc), "text" } end
            out[#out + 1] = { L.RUN_NOTE_MINE:format(L["RUN_ROLE_" .. role:upper()]), "head" }
            for _, s in ipairs(note.mine) do out[#out + 1] = { ns.TacticMarkup(s, note.npc), "text" } end
        else
            out[#out + 1] = { L.TAC_NONE, "muted" }
        end
    end
    if c.group and c.of > 1 and not ns.RUN_ANY[c.group] then
        out[#out + 1] = { L.RUN_GROUP_N:format(c.killed, c.of), "muted" }
    end
    if c.dead then out[#out + 1] = { L.RUN_DEAD_TIP, "good" } end
    for _, e in ipairs(c.bis) do
        out[#out + 1] = { item = e.item, pct = e.pct, slotName = e.slotName }
    end
    out[#out + 1] = { L.RUN_CLICK, "muted" }
    if raid and not c.rare and not c.dead and not c.sample then
        out[#out + 1] = { c.picked and L.RUN_PICK_OFF or L.RUN_PICK_TIP, "muted" }
    end
    return out
end

-- How high the run tracker may be (owner's request of 2026-12-13): the player's `runHeight`,
-- set by a drag of the panel's bottom edge or in the settings; what does not fit scrolls.
ns.RUN_H_MIN, ns.RUN_H_MAX, ns.RUN_H_STEP = 200, 900, 40
function ns.RunHeightClamp(h)
    h = tonumber(h)
    if not h or h ~= h then h = ns.DEFAULTS.runHeight end
    return math.floor(math.max(ns.RUN_H_MIN, math.min(ns.RUN_H_MAX, h)) + 0.5)
end
function ns.RunHeight() return ns.RunHeightClamp(ns.Get("runHeight")) end
