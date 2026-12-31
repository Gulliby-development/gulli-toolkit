-- The dungeon map's rules: the run (which bosses died since the group came in) and the
-- route cut into parts between the bosses, each with its state. UI.lua only draws them.

local _, ns = ...

local function data() return ns.Data or {} end

-- A run ends when no boss of it died for this long; a kill after that starts a new one.
ns.RUN_GAP = 2 * 60 * 60
-- A kill that stands for another boss of the map: Sneed jumps out of his Shredder.
ns.MAP_SAME = { [643] = 642 }

function ns.MapOf(key)
    return key and (data().map or {})[key] or nil
end

-- A boss's fight zone drawn round its pin (owner's request of 2026-11-29): npc -> r, its radius
-- in shares of the frame's width, and kind, a key of MAP_ZONE_INK in UI.lua. Set by hand from
-- where the fight is: the ground the boss fights on, as ForeverDungeonRoutes' notes and the game
-- show it.
ns.MAP_ZONES = {
    [247231] = { r = 0.075, kind = "fire" }, -- Unbound Spirit, the red circle at the wooden hut
    [247234] = { r = 0.06, kind = "arcane" }, -- Varrox Bleakhoof, the purple magic circle
}

local function stopsOf(m)
    local out = {}
    for _, s in ipairs(m.stops or {}) do
        out[#out + 1] = { kind = s[1], floor = s[2], x = s[3], y = s[4], npc = s[5], enc = s[6],
            zone = ns.MAP_ZONES[s[5]] }
    end
    return out
end

-- The dungeon a boss belongs to by its map, and the map's spot of an encounter.
local function mapOfNpc(npc)
    for key, m in pairs(data().map or {}) do
        for _, s in ipairs(m.stops or {}) do if s[5] == npc then return key end end
    end
end
local function npcOfEncounter(enc)
    for key, m in pairs(data().map or {}) do
        for _, s in ipairs(m.stops or {}) do if s[6] == enc and enc ~= 0 then return s[5], key end end
    end
end

ns.NpcOfEncounter = npcOfEncounter

local spare = {}
local function db() return ns.db or spare end

-- The run of a dungeon: { key, at (the last kill), killed = { npc = true } }; a run of
-- another dungeon or an old one counts as empty. The wings of one instance share a run (its
-- key is the wing of the last kill), so a kill in one wing keeps the marks of the other.
local function sameRun(r, key)
    if r.key == key then return true end
    local w = ns.WINGS or {}
    return w[key] ~= nil and w[key] == w[r.key]
end
-- A raid's run is its lockout (owner's request of 2026-12-13): the bosses stay dead until the
-- raid's id runs out (`till`, the saved instance's reset, else the game's weekly reset, else
-- ns.RAID_GAP after the last kill), never for ns.RUN_GAP alone.
ns.RAID_GAP = 7 * 24 * 60 * 60
local function isRaid(key) return ns.IsRaid and ns.IsRaid(key) or false end
local function alive(r)
    if isRaid(r.key) then
        if type(r.till) == "number" then return time() < r.till end
        return (time() - (r.at or 0)) <= ns.RAID_GAP
    end
    return (time() - (r.at or 0)) <= ns.RUN_GAP
end
-- A run is one character's (owner's report of 2026-12-14: the priest's Hyjal kills showed on
-- the hunter): the saves are account-wide, so a run keeps who made it (`who`, the GUID) and
-- another character's run counts as empty. A raid's run of an older version without `who`
-- is this character's only when its lockout id is this character's.
local function me()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    return guid
end
ns.RunOwner = me
local function mine(r)
    local who = me()
    if r.who ~= nil then return who == nil or r.who == who end
    if not isRaid(r.key) then return true end
    local lock = ns.LockOf and ns.LockOf(r.key)
    return lock ~= nil and r.lock ~= nil and lock.id == r.lock
end
function ns.Run(key)
    local r = db().run
    local own = r and key and sameRun(r, key) and alive(r) and mine(r)
    if isRaid(key) then
        -- a raid's bosses are dead for this character while its own lockout says so, also
        -- outside the raid and when the last run was of another raid or another character
        local lock = ns.LockOf and ns.LockOf(key)
        if own then
            if lock and (r.lock == nil or r.lock == lock.id) then
                for npc in pairs(lock.killed) do r.killed[npc] = true end
            end
            return r
        end
        local run = { key = key, at = 0, killed = {} }
        if lock then
            for npc in pairs(lock.killed) do run.killed[npc] = true end
            run.lock, run.till = lock.id, lock.till
        end
        return run
    end
    if not own then return { key = key, at = 0, killed = {} } end
    return r
end

-- The character's lockout of an instance (its map id): the lockout's id and when it runs out,
-- nil when the game lists none (not saved yet, or it has not answered RequestRaidInfo).
function ns.RaidLock(inst)
    if not (inst and GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
    local ok, n = pcall(GetNumSavedInstances)
    if not ok or type(n) ~= "number" then return nil end
    for i = 1, n do
        local okI, _, id, reset, _, locked, _, _, raid, _, _, _, _, _, map = pcall(GetSavedInstanceInfo, i)
        if okI and map == inst and raid and locked and type(reset) == "number" and reset > 0 then
            return id, time() + reset, i
        end
    end
    return nil
end

-- When the raid ids change next, without a lockout to read it from.
local function weeklyReset()
    local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
    local ok, left = pcall(function() return f and f() end)
    if ok and type(left) == "number" and left > 0 then return time() + left end
    return nil
end

-- When a raid's id runs out, for the run tracker: the run's own end (its lockout's), else the
-- game's weekly reset; the second value says whether the character is saved to an id.
function ns.RaidTill(key)
    local r = ns.Run(key)
    if type(r.till) == "number" then return r.till, r.lock ~= nil end
    return weeklyReset(), false
end

-- The bosses the lockout has as killed, by their names (a kill made without us, or before
-- the addon was there). Only a name that is a boss of the raid's way counts. The game may
-- give an encounter a title after the boss's name ("Bandalar, Summit Guardian"), so the part
-- before a comma counts too.
local function lockNames(key)
    local byName = {}
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 0 then
            if type(b[2]) == "string" then byName[ns.Game.Fold(b[2])] = b[1] end
            local own = ns.BossTargetName and ns.BossTargetName(b[1], b[2])
            if type(own) == "string" then byName[ns.Game.Fold(own)] = b[1] end
        end
    end
    return byName
end
local function lockDead(key, index)
    local out = {}
    if not GetSavedInstanceEncounterInfo then return out end
    local byName = lockNames(key)
    for j = 1, 40 do
        local ok, name, _, dead = pcall(GetSavedInstanceEncounterInfo, index, j)
        if not ok or type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then break end
        if dead then
            local low = ns.Game.Fold(name)
            local npc = byName[low] or byName[low:match("^([^,]+),") or ""]
            if npc then out[npc] = true end
        end
    end
    return out
end
local function lockKills(r, index)
    local changed = false
    for npc in pairs(lockDead(r.key, index)) do
        if not r.killed[npc] then r.killed[npc], changed = true, true end
    end
    return changed
end

-- The instance (map id) of each raid, for its lockout outside it: learned when the character
-- stood in it (db.raidMaps), else the ids the game gave on WoW Forever.
ns.RAID_MAPS = { HYJAL = 2981, BARROW = 3052, ONYXIA = 249 }
local function raidMap(key)
    local learned = type(db().raidMaps) == "table" and db().raidMaps[key]
    return type(learned) == "number" and learned or ns.RAID_MAPS[key]
end
local function learnMap(key, inst)
    if not (key and type(inst) == "number" and isRaid(key)) then return end
    local d = db()
    if type(d.raidMaps) ~= "table" then d.raidMaps = {} end
    d.raidMaps[key] = inst
end

-- This character's lockout of a raid: { id, till, killed = { npc = true } }, nil without one.
-- Read once until the game answers again (ns.ForgetLocks on UPDATE_INSTANCE_INFO); a lockout
-- whose end passed meanwhile counts as none.
local locks = {}
function ns.ForgetLocks() locks = {} end
function ns.LockOf(key)
    if not key or not isRaid(key) then return nil end
    local l = locks[key]
    if l == nil then
        l = false
        local id, till, index = ns.RaidLock(raidMap(key))
        if id then l = { id = id, till = till, killed = lockDead(key, index) } end
        locks[key] = l
    end
    if not l or time() >= l.till then return nil end
    return l
end

-- The raid's run set beside the lockout the game lists (UPDATE_INSTANCE_INFO, coming in): a
-- run of another id, or one whose id ran out, goes with its numbers; else it takes the
-- lockout's id, its end and its kills. Returns true when something changed.
function ns.RaidSync()
    ns.ForgetLocks()
    local d = db()
    local r = d.run
    -- another character's run is no run here, and is left as it is
    if r and not mine(r) then r = nil end
    local inst
    if GetInstanceInfo then
        local okI, _, kind, _, _, _, _, _, id = pcall(GetInstanceInfo)
        if okI and kind == "raid" and type(id) == "number" then inst = id end
    end
    if r and isRaid(r.key) then
        if not alive(r) then return ns.ResetRun() end
        local id, till, index = ns.RaidLock(r.inst)
        if id then
            if r.lock and r.lock ~= id then return ns.ResetRun() end
            local changed = r.lock ~= id or r.till ~= till
            r.lock, r.till = id, till
            return lockKills(r, index) or changed
        end
        return false
    end
    -- inside a raid with no run of it yet: the lockout's kills start one
    if not inst or (r and alive(r)) then return false end
    local key
    local cur = ns.CurrentDungeon and ns.CurrentDungeon()
    if cur and isRaid(cur.key) then key = cur.key end
    local id, till, index = ns.RaidLock(inst)
    if not (key and id) then return false end
    learnMap(key, inst)
    local run = { key = key, at = time(), killed = {}, inst = inst, lock = id, till = till, told = true, who = me() }
    if not lockKills(run, index) then return false end
    d.run = run
    return true
end

-- Ask the game for the lockouts (it answers with UPDATE_INSTANCE_INFO).
function ns.AskRaidInfo()
    if RequestRaidInfo then pcall(RequestRaidInfo) end
end

-- The wing and time of the last kill we saw ourselves in a run that still goes on, nil else.
-- A run saved before the wing was kept apart takes its last kill.
function ns.RunWing(run)
    if not (run and next(run.killed or {})) or not mine(run) then return nil end
    local key, at = run.wing, run.wingAt
    if not key and run.wingAt == nil and not run.told then key, at = run.key, run.at end
    if not key or not alive(run) then return nil end
    return key, at or run.at
end

-- The map's wing picker (owner's request of 2026-12-05): the short name of each wing, and the
-- wings of the instance of `key` in the journal's order as { key, name, on, here }: `on` the
-- one the map shows, `here` the one the run tracker follows while the player is inside. It
-- only chooses what the map shows: the tracker's wing never follows it, and it is no pick of
-- the player's wing (no ns.NoteWing). nil for a dungeon without wings.
ns.WING_SHORT = { DMN = "WING_NORTH", DME = "WING_EAST", DMW = "WING_WEST", LBRS = "WING_LOWER",
                  UBRS = "WING_UPPER", STRATL = "WING_LIVING", STRATU = "WING_UNDEAD" }
function ns.MapWings(key)
    local inst = key and ns.WINGS[key]
    if not inst then return nil end
    local cur = ns.CurrentDungeon and ns.CurrentDungeon()
    local here = cur and ns.WINGS[cur.key] == inst and cur.key or nil
    local out = {}
    for _, d in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do
        if ns.WINGS[d.key] == inst and ns.MapView(d.key) then
            local text = ns.WING_SHORT[d.key]
            out[#out + 1] = { key = d.key, name = text and ns.L[text] or ns.DungeonName(d),
                              on = d.key == key, here = d.key == here }
        end
    end
    if #out < 2 then return nil end
    return out, here
end

function ns.NewRun(key)
    db().run = { key = key, at = time(), killed = {}, who = me() }
    if ns.RunStatReset then ns.RunStatReset() end
end

-- The instance was reset (the game said so): every mark of the run goes.
function ns.ResetRun()
    if ns.RunStatReset then ns.RunStatReset() end
    if not db().run then return false end
    db().run = nil
    return true
end

-- "Reset all instances", ours or the leader's: it opens the dungeons anew and never a raid, so a
-- raid's run and its numbers stay until its lockout ends (ns.RaidSync).
function ns.DungeonReset()
    local r = db().run
    if not (r and isRaid(r.key)) then return ns.ResetRun() end
    local s = db().runStat
    if s and s.map ~= (r.inst or raidMap(r.key)) and ns.RunStatReset then ns.RunStatReset() end
    return false
end

-- Which copy of an instance a creature stands in, from its GUID:
-- "Creature-0-<server>-<map>-<copy>-<npc>-<spawn>" (the same reading as Instance Limit's).
function ns.CopyOf(guid)
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, map, copy = guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(map), copy
end

-- The numbers seen in the instance (db.copies = { map, set }), only for a report from the game
-- (/gdj run): on WoW Forever the creatures of one copy do not all carry the same number
-- (Scholomance's rooms differ), so a number never resets a run. A reset shows by the game's
-- line (ns.IsResetText), a boss of the run that lives again (ns.SeenAlive, ns.OnEncounterStart),
-- a long break (ns.RUN_GAP) or the player's New run. Always returns false.
local function instanceMap()
    if not GetInstanceInfo then return nil end
    local id = select(8, GetInstanceInfo())
    return type(id) == "number" and id or nil
end
function ns.SawCopy(guid)
    local map, copy = ns.CopyOf(guid)
    if not copy then return false end
    -- a creature that came along from elsewhere (a companion) tells nothing
    local inst = instanceMap()
    if inst and inst ~= map then return false end
    local d = db()
    local k = d.copies
    if not k or k.map ~= map then k = { map = map, set = {} }; d.copies = k end
    k.set[copy] = true
    ns.here = { map = map, copy = copy }
    return false
end

-- A boss the run has as dead stands alive (target, mouseover, a nameplate): the instance was
-- reset, so a new run. Only a boss that died by its own id counts: of two bosses fought as one
-- the other may still live.
function ns.SeenAlive(npc)
    local r = db().run
    if not (r and r.each and r.each[npc]) then return false end
    if ns.MAP_SAME[npc] or (ns.BossMain and ns.BossMain(npc) ~= npc) then return false end
    if (r.partner or {})[npc] then return false end
    ns.NewRun(r.key)
    return true
end

-- What the run knows, for a report from the game (/gdj run).
function ns.RunStatus()
    local d, out = db(), {}
    local k, r, s = d.copies, d.run, d.runStat
    local nums = {}
    for c in pairs(k and k.set or {}) do nums[#nums + 1] = tostring(c) end
    table.sort(nums)
    out[#out + 1] = ("instance %s, here %s"):format(tostring(instanceMap()),
        ns.here and tostring(ns.here.copy) or "-")
    out[#out + 1] = ("copy numbers of map %s: %s"):format(tostring(k and k.map), table.concat(nums, " "))
    local kills = 0
    for _ in pairs(r and r.killed or {}) do kills = kills + 1 end
    out[#out + 1] = ("run %s, kills %d, last kill %s s ago"):format(tostring(r and r.key), kills,
        r and tostring(time() - (r.at or 0)) or "-")
    out[#out + 1] = ("numbers: map %s, coins %s, %s s"):format(tostring(s and s.map), tostring(s and s.money),
        s and tostring(time() - (s.at or 0)) or "-")
    -- where the game says we are, and what tells the wing
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    local name = GetInstanceInfo and GetInstanceInfo()
    local floor = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    out[#out + 1] = ("inside %s (%s), visit %s, closed %s, name %s, floor map %s, room %s"):format(tostring(inside),
        tostring(kind), tostring(ns.inRun), tostring(ns.runClosed), tostring(name), tostring(floor),
        tostring(ns.RoomHere and ns.RoomHere()))
    local cur, how = nil, nil
    if ns.CurrentDungeon then cur, how = ns.CurrentDungeon() end
    out[#out + 1] = ("dungeon %s by %s; seen %s (%s, %s s ago)"):format(tostring(cur and cur.key), tostring(how),
        tostring(ns.seenWing), tostring(ns.seenHow), ns.seenAt and tostring(time() - ns.seenAt) or "-")
    local door = ns.door
    out[#out + 1] = ("door outside %s; gate %s"):format(door and ("%s %.1f %.1f, %d s ago"):format(
        tostring((door.names or {})[1]), door.x, door.y, time() - (door.at or 0)) or "-",
        tostring(s and s.gate))
    return out
end

-- The game's line for a reset instance (INSTANCE_RESET_SUCCESS, "%s has been reset."), in the
-- client's language; a secret text is never read.
function ns.IsResetText(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
    return ns.Skin.FormatMatch(_G.INSTANCE_RESET_SUCCESS or "%s has been reset.", text) ~= nil
end

-- Only who reset sees the game's line. A leader with Gulli Instance Limit tells the group on its
-- prefix ("RESET\t<instance>", a contract of that module), so a member's run goes too. Only from a
-- member of the group (S.CommAccept), never a whisper from outside it.
ns.GROUP_PREFIX = "GulliIL"
function ns.IsGroupReset(prefix, msg, channel, sender)
    if prefix ~= ns.GROUP_PREFIX or not ns.Skin.CommAccept(msg, channel, sender) then return false end
    return msg:match("^RESET\t[^\t]") ~= nil
end

-- Whether a boss died in the dungeon's run: itself, or for a group that is one stop of the
-- run (the arena) any boss of it; `each` keeps every boss that died by its own id.
function ns.RunKilled(key, npc)
    local r = ns.Run(key)
    local g = ns.BossGroup and ns.BossGroup(npc)
    if not (g and g.one) then return r.killed[npc] == true end
    -- of a group where one boss comes (the arena) any kill is the whole stop's; where each
    -- is fought (the balcony's trolls) every boss has its own mark
    if g.reals ~= 1 then return (r.each or {})[npc] == true end
    for _, n in ipairs(g.npcs) do
        if r.killed[n] or (r.each or {})[n] then return true end
    end
    return false
end

-- The bosses of a dungeon on its way (no rares, no summoned ones) in order, each true when
-- it died in this run: the header's chain of skulls. Returns the list and how many died.
function ns.RunProgress(key)
    local list, dead = {}, 0
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 0 then
            local d = ns.RunKilled(key, b[1])
            list[#list + 1] = d
            if d then dead = dead + 1 end
        end
    end
    return list, dead
end

-- A boss died: it joins the run of its dungeon (a new run when that is old). A boss of a
-- map is filed under its map, any other boss of the journal under its dungeon.
function ns.NoteRunKill(npc, remote, guid)
    local said = npc
    npc = ns.MAP_SAME[npc] or npc
    local raw = npc
    if ns.BossMain then npc = ns.BossMain(npc) end
    local own = npc
    -- a boss of a group that is one stop of the run (the arena, the balcony) stands for it
    if not mapOfNpc(npc) then
        local g = ns.BossGroup and ns.BossGroup(npc)
        if g and g.one then npc = g.npcs[1] end
    end
    local key = mapOfNpc(npc) or (ns.BossDungeon and ns.BossDungeon(npc))
    if not key then return false end
    local r = ns.Run(key)
    if r.at == 0 then r = { key = key, at = 0, killed = r.killed or {}, told = remote or nil } end
    r.key = key
    r.who = me()
    r.killed[npc] = true
    r.each = r.each or {}
    -- the lifetime count (Journal.lua): once a run, and once a creature
    if ns.CountSlain then ns.CountSlain(own, guid, not r.each[own]) end
    -- the entry is dead only by a partner of its boss (Basaltus of the Time-Lost Battalion): the
    -- boss itself may still live, so a look at it or its next pull is no reset
    if raw == own then
        if r.partner then r.partner[own] = nil end
    elseif not r.each[own] then
        r.partner = r.partner or {}
        r.partner[own] = true
    end
    r.each[own] = true
    r.at = time()
    -- only a kill we saw tells the wing we stand in (ns.RunWing); a member's may be in the other
    if not remote then r.wing, r.wingAt = key, r.at end
    -- the instance of the kill; a kill a member told us of happened where they stand, not here
    if ns.here and not remote then r.map, r.copy = ns.here.map, ns.here.copy end
    -- a raid's run lasts as long as its id: until the weekly reset, then by the lockout itself
    if isRaid(key) then
        r.inst = r.inst or instanceMap()
        learnMap(key, r.inst)
        r.till = r.till or weeklyReset()
        if C_Timer and C_Timer.After then C_Timer.After(3, function() ns.AskRaidInfo() end) else ns.AskRaidInfo() end
    end
    db().run = r
    -- the room of the kill is its wing's (Run.lua)
    if ns.LearnRoom and not remote then ns.LearnRoom(key) end
    -- and so is the door we came in by, when no gate names it (Run.lua)
    if ns.LearnDoor and not remote then ns.LearnDoor(key) end
    if not remote then ns.TellKill(said) end
    -- a boss that always falls in this one's fight died too (Gyth before Rend)
    for _, other in ipairs((ns.DIES_WITH or {})[own] or {}) do
        if not (r.each or {})[other] then ns.NoteRunKill(other, remote) end
    end
    return true
end

-- Boss kills of the group (owner's request of 2026-12-04, as Azeroth Compendium does): a kill
-- we saw goes to the group on our own prefix ("K\t<npc>\t<instance map>"; a contract between
-- versions: add a new message type, never change this one), and a member's kill marks our run
-- too, so a boss that died while we were elsewhere in the dungeon is dead here as well. Only
-- from a member of the group (S.CommAccept), and only for the instance we are in.
ns.KILL_PREFIX = "GulliDJ"
ns.KILL_REPEAT = 60
local told = {}
function ns.TellKill(npc)
    local inst = instanceMap()
    if not (inst and IsInGroup and IsInGroup()) then return false end
    local now = time()
    if told[npc] and now - told[npc] < ns.KILL_REPEAT then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not send then return false end
    told[npc] = now
    local channel = ns.Game.GroupChannel()
    if not channel then return false end
    pcall(send, ns.KILL_PREFIX, ("K\t%d\t%d"):format(npc, inst), channel)
    return true
end

function ns.OnGroupKill(prefix, msg, channel, sender)
    if prefix ~= ns.KILL_PREFIX or not ns.Skin.CommAccept(msg, channel, sender) then return false end
    local npc, inst = msg:match("^K\t(%d+)\t(%d+)$")
    npc, inst = tonumber(npc), tonumber(inst)
    if not (npc and inst) or inst ~= instanceMap() then return false end
    -- told back, the kill is known already (our own message comes back to us too)
    told[npc] = time()
    return ns.NoteRunKill(npc, true)
end

-- ENCOUNTER_START of a boss the run has as killed: it lives again, so the instance was reset
-- (by the leader, or its lockout ran out) and a new run starts.
function ns.OnEncounterStart(enc)
    local npc, key = npcOfEncounter(enc)
    local r = npc and ns.Run(key)
    if not npc or not r.killed[npc] then return false end
    -- only a partner died and the group wiped: the boss is not dead yet, the others stay so
    if (r.partner or {})[npc] then r.killed[npc] = nil return false end
    ns.NewRun(key)
    return true
end

-- ENCOUNTER_END with success: the boss of that encounter died.
function ns.OnEncounterEnd(enc, success)
    if success ~= 1 and success ~= true then return false end
    local npc = npcOfEncounter(enc)
    if not npc then return false end
    -- the boss's own creature, while its frame still shows, so its corpse never counts again
    local guid
    for i = 1, 5 do
        local ok, g = pcall(UnitGUID, "boss" .. i)
        if ok and ns.NpcOf(g) == npc then guid = g break end
    end
    return ns.NoteRunKill(npc, nil, guid)
end

local function nearest(pts, x, y)
    local best, at = math.huge, 1
    for i = 1, #pts - 1, 2 do
        local d = (pts[i] - x) ^ 2 + (pts[i + 1] - y) ^ 2
        if d < best then best, at = d, (i + 1) / 2 end
    end
    return at
end

-- Points first..last (point numbers) of a flat x, y list.
local function slice(pts, first, last)
    local out = {}
    for i = first, last do
        out[#out + 1] = pts[i * 2 - 1]
        out[#out + 1] = pts[i * 2]
    end
    return out
end

-- The state of the way to each boss of the order: killed "done"; not killed while a later
-- boss died "skip"; the first one left "next"; the rest "ahead".
local function bossStates(bosses, killed)
    local states, lastKilled = {}, 0
    for i, s in ipairs(bosses) do if killed[s.npc] then lastKilled = i end end
    local nextSet = false
    for i, s in ipairs(bosses) do
        if killed[s.npc] then states[i] = "done"
        elseif i < lastKilled then states[i] = "skip"
        elseif not nextSet then states[i], nextSet = "next", true
        else states[i] = "ahead" end
    end
    return states
end

-- The map of a dungeon for a run: per floor { segs = { { pts, state } }, stops = { stop with
-- state, n } }. The main route is cut at each boss; the part up to a boss takes that boss's
-- state; past the last boss it is "done" when that one died, else "ahead". A side way (a rare,
-- an optional boss) is "done" once its boss died, else "side".
function ns.MapView(key, killed)
    local m = ns.MapOf(key)
    if not m then return nil end
    killed = killed or ns.Run(key).killed
    local view = {}
    local n = m.floors or 1
    for f = 1, n do
        view[f] = { segs = {}, stops = {}, map = (m.maps or {})[f], geo = (m.geo or {})[f], name = (m.names or {})[f], title = m.title, label = (m.labels or {})[f],
            extent = (ns.MAP_EXTENT[key] or {})[f], links = {} }
    end
    local stops = stopsOf(m)
    local bosses = {}
    for _, s in ipairs(stops) do if s.kind == "boss" then bosses[#bosses + 1] = s end end
    local states = bossStates(bosses, killed)
    for i, s in ipairs(bosses) do s.state, s.n = states[i], i end
    for _, s in ipairs(stops) do
        if s.kind ~= "boss" then s.state = killed[s.npc] and "done" or "side" end
        view[s.floor].stops[#view[s.floor].stops + 1] = s
    end
    local tail = #bosses > 0 and (states[#bosses] == "done" and "done" or "ahead") or "ahead"
    -- The main route in order, floor after floor; each piece goes to the next boss on the way.
    local b = 1
    local main = {}
    for _, p in ipairs(m.paths or {}) do if p[1] then main[#main + 1] = p end end
    -- Where the way changes floor: the start of a main piece leads back to the floor before it
    -- (the entrance on the first), its end on to the next piece's floor. A route may leave a
    -- floor and come back (Blackmaw Hold), so a floor can have several of these.
    local function link(fv, x, y, to)
        for _, l in ipairs(fv.links) do
            if l.to == to and math.abs(l.x - x) < 0.02 and math.abs(l.y - y) < 0.02 then return l end
        end
        local l = { x = x, y = y, to = to }
        fv.links[#fv.links + 1] = l
        return l
    end
    for i, p in ipairs(main) do
        local pts, fv = p[3], view[p[2]]
        local before, after = main[i - 1], main[i + 1]
        if not before then
            link(fv, pts[1], pts[2], nil).door = true
        elseif before[2] ~= p[2] then
            link(fv, pts[1], pts[2], before[2])
        end
        if after and after[2] ~= p[2] then link(fv, pts[#pts - 1], pts[#pts], after[2]) end
    end
    -- more ways in than the route's start (Maraudon's purple side)
    for _, d in ipairs(m.doors or {}) do
        if view[d[1]] then link(view[d[1]], d[2], d[3], nil).door = true end
    end
    for _, p in ipairs(main) do
        if p[1] then
            local pts, floor = p[3], p[2]
            local n = #pts / 2
            local from = 1
            -- where the floor's way begins (the entrance, or the way from the floor before) and
            -- ends (the way on)
            local fv = view[floor]
            if not fv.start then
                fv.start = { pts[1], pts[2] }
                for _, l in ipairs(fv.links) do
                    if l.x == pts[1] and l.y == pts[2] and l.to then fv.up = l.to end
                end
            end
            fv.finish = { pts[#pts - 1], pts[#pts] }
            while bosses[b] and bosses[b].floor == floor do
                local at = nearest(pts, bosses[b].x, bosses[b].y)
                if at < from then at = from end
                if at > from then
                    local segs = view[floor].segs
                    segs[#segs + 1] = { pts = slice(pts, from, at), state = states[b] }
                end
                from, b = at, b + 1
            end
            if from < n then
                local segs = view[floor].segs
                segs[#segs + 1] = { pts = slice(pts, from, n), state = bosses[b] and states[b] or tail }
            end
        end
    end
    for _, v in ipairs(view) do
        for _, l in ipairs(v.links) do
            if v.finish and l.to and l.x == v.finish[1] and l.y == v.finish[2] then v.down = l.to end
        end
    end
    for _, p in ipairs(m.paths or {}) do
        if not p[1] then
            local pts, floor = p[3], p[2]
            local x, y = pts[#pts - 1], pts[#pts]
            local state = "side"
            for _, s in ipairs(stops) do
                if s.kind ~= "boss" and s.floor == floor and math.abs(s.x - x) < 0.01 and math.abs(s.y - y) < 0.01 then
                    state = killed[s.npc] and "done" or "side"
                end
            end
            local segs = view[floor].segs
            segs[#segs + 1] = { pts = pts, state = state, side = true }
        end
    end
    -- Forks: where a side way leaves the main way, that main part gets the point's number in
    -- `forks`, so the map shows which way the route goes on (an arrow there).
    for _, v in ipairs(view) do
        for _, sd in ipairs(v.segs) do
            if sd.side then
                local x, y = sd.pts[1], sd.pts[2]
                local best, seg, at = 0.03 ^ 2, nil, nil
                for _, mg in ipairs(v.segs) do
                    if not mg.side then
                        for i = 1, #mg.pts - 3, 2 do -- never its last point: the next part starts there
                            local d = (mg.pts[i] - x) ^ 2 + (mg.pts[i + 1] - y) ^ 2
                            if d < best then best, seg, at = d, mg, (i + 1) / 2 end
                        end
                    end
                end
                if seg then
                    seg.forks = seg.forks or {}
                    seg.forks[#seg.forks + 1] = at
                end
            end
        end
    end
    return view
end

-- A main part may have forks (point numbers where a side way leaves it).
-- view[floor] also has start and finish (where its main way begins and ends, 0..1), up and down
-- (the floor its start and finish lead to, nil on the first and last), links (every place the
-- way changes floor: { x, y, to }, `door` for the entrance, `to` nil there), map (the game's uiMapID
-- of the floor) and label (where its name goes on the drawing).

-- The floor to show first.
function ns.MapFloor(view)
    -- The map opens on the first floor (owner's request of 2026-12-01: never on the floor of
    -- the next boss), or on the floor the player stands on while in that dungeon.
    local MAP = C_Map or {}
    local here = MAP.GetBestMapForUnit and MAP.GetBestMapForUnit("player")
    for f, v in ipairs(view or {}) do
        if here and v.map and v.map ~= 0 and v.map == here then return f end
    end
    -- WoW Forever names no map inside an instance: the floor whose box holds the position the
    -- arrow last had (Locate.lua)
    return ns.LocateFloor and ns.LocateFloor(view) or 1
end

-- A floor's name in the client's language (the game's own map name), else its number alone
-- (no word "floor", owner's request of 2026-12-01), with true as the second value.
function ns.FloorName(view, f)
    local v = view and view[f]
    if v and v.name then return v.name[ns.lang or "en"] or v.name.en end
    local info = v and v.map and v.map ~= 0 and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(v.map)
    local name = info and info.name
    if type(name) == "string" and name ~= "" then return name end
    return tostring(f), true
end

-- Where the game map's frame lies in the drawing (tools/dungeonprep/maps.py prints it), as
-- shares of the picture, and the picture's size.
ns.MAP_ART = { 0.2007, 0.7993, 0.1009, 0.8991 }
ns.MAP_PIC_W, ns.MAP_PIC_H = 2048, 1024
-- The drawn dungeon of each floor (its mask, which maps.py prints) as { x0, y0, x1, y1 } of the
-- game map's frame: the whole-floor view shows all of it (owner's request of 2026-11-29: the
-- whole picture, not only the way).
ns.MAP_EXTENT = {
    ALCAZ = { { 0.0645, 0.0629, 0.8257, 0.9441 }, { 0.0619, 0.0369, 0.8244, 0.9631 } },
    BFD = { { 0.1643, 0.1058, 0.6820, 0.9561 }, { 0.2808, 0.1806, 0.7478, 0.9152 }, { 0.2236, 0.1537, 0.7046, 0.9760 } },
    BLACKMAW = { { 0.0027, 0.0040, 0.9973, 0.9960 }, { 0.1244, 0.1627, 0.8370, 0.8074 }, { 0.0732, 0.1637, 0.4790, 0.9421 }, { 0.3267, 0.1257, 0.8164, 0.9082 }, { 0.3273, 0.1946, 0.6926, 0.9960 }, { 0.3200, 0.1667, 0.7844, 0.7675 } },
    BRD = { { 0.1836, 0.0469, 0.7498, 0.9561 }, { 0.3307, 0.0389, 0.7585, 0.9561 } },
    LBRS = { { 0.1517, 0.2036, 0.8636, 0.7944 }, { 0.2961, 0.1437, 0.7119, 0.8453 }, { 0.2156, 0.1487, 0.8064, 0.8513 }, { 0.1630, 0.1397, 0.8283, 0.8273 }, { 0.2329, 0.1387, 0.7745, 0.8443 } },
    UBRS = { { 0.2861, 0.1417, 0.7132, 0.8503 }, { 0.3526, 0.1417, 0.6447, 0.8583 }, { 0.1557, 0.1417, 0.8443, 0.8543 }, { 0.1956, 0.1497, 0.8044, 0.8383 } },
    DALARAN = { { 0.0000, 0.0000, 1.0000, 1.0000 }, { 0.1544, 0.0788, 0.8024, 0.9032 } },
    DME = { { 0.0446, 0.1547, 0.9800, 0.9142 }, { 0.2362, 0.0968, 0.7478, 0.9661 } },
    DMN = { { 0.2089, 0.1507, 0.8097, 0.9541 } },
    DMW = { { 0.1171, 0.1257, 0.9654, 0.9301 }, { 0.2508, 0.0908, 0.6394, 0.9301 }, { 0.1018, 0.0649, 0.8776, 0.8942 } },
    DM = { { 0.1830, 0.0978, 0.6860, 0.9531 }, { 0.0419, 0.0609, 0.9088, 0.9381 } },
    DROWNED = { { 0.0000, 0.0000, 1.0000, 1.0000 }, { 0.2196, 0.0978, 0.7478, 0.8663 } },
    EXCAVATION = { { 0.0000, 0.0000, 1.0000, 1.0000 } },
    GNOMER = { { 0.3174, 0.1208, 0.7671, 0.9112 }, { 0.0892, 0.2854, 0.8696, 0.9251 }, { 0.1750, 0.1267, 0.8862, 0.9122 }, { 0.2076, 0.1397, 0.7485, 0.9281 } },
    KROLDOK = { { 0.0000, 0.0000, 1.0000, 1.0000 } },
    LORDAERON = { { 0.0027, 0.0040, 0.9973, 0.9960 } },
    MARA = { { 0.1371, 0.0549, 0.7858, 0.9571 }, { 0.0892, 0.0100, 0.6234, 0.9810 } },
    RFC = { { 0.0466, 0.0379, 0.7691, 0.9401 } },
    RFD = { { 0.1870, 0.0299, 0.9494, 0.8683 } },
    RFK = { { 0.0253, 0.2166, 0.9242, 0.9072 } },
    SCHOLO = { { 0.3513, 0.1407, 0.6520, 0.8593 }, { 0.1437, 0.2196, 0.8523, 0.7874 }, { 0.3001, 0.1866, 0.6766, 0.8553 }, { 0.3353, 0.1786, 0.6527, 0.8583 } },
    SFK = { { 0.0592, 0.2804, 0.7425, 0.9541 }, { 0.2295, 0.0589, 0.7565, 0.9760 }, { 0.2176, 0.1248, 0.7831, 0.9651 }, { 0.4012, 0.1088, 0.7399, 0.9671 }, { 0.3160, 0.2136, 0.6773, 0.9431 }, { 0.3147, 0.2116, 0.6747, 0.8373 }, { 0.3852, 0.0639, 0.8377, 0.9571 } },
    SHAPERS = { { 0.0000, 0.0000, 1.0000, 1.0000 } },
    SM = { { 0.1969, 0.0419, 0.8177, 0.8343 }, { 0.1297, 0.1028, 0.9115, 0.9212 }, { 0.3287, 0.0329, 0.8310, 0.9641 }, { 0.3912, 0.2016, 0.5921, 0.9032 } },
    ST = { { 0.0259, 0.1138, 0.7911, 0.9641 }, { 0.2947, 0.0369, 0.7525, 0.8463 }, { 0.3606, 0.0369, 0.8370, 0.9631 },
          { 0.0612, 0.0369, 0.9395, 0.9531 }, { 0.2402, 0.1377, 0.7625, 0.8623 } },
    STOCKS = { { 0.0985, 0.0908, 0.9069, 0.9172 } },
    STRATL = { { 0.0532, 0.0439, 0.9388, 0.9072 } },
    STRATU = { { 0.0399, 0.0329, 0.8377, 0.9431 } },
    THANES = { { 0.2621, 0.0908, 0.7971, 0.9451 } },
    ULDA = { { 0.1949, 0.0259, 0.6760, 0.9631 }, { 0.4478, 0.2745, 0.7259, 0.7056 } },
    WC = { { 0.0525, 0.0652, 0.8117, 0.9501 } },
    ZF = { { 0.2009, 0.1257, 0.6673, 0.9591 } },
    HYJAL = { { 0.1810, 0.0289, 0.8190, 0.9421 }, { 0.1863, 0.0299, 0.8124, 0.8733 }, { 0.0665, 0.0299, 0.9415, 0.8733 }, { 0.1949, 0.0309, 0.8044, 0.9351 } },
    BARROW = { { 0.2149, 0.0299, 0.7858, 0.9351 } },
    ONYXIA = { { 0.1710, 0.0180, 0.8303, 0.9741 } },
}
-- Every floor has its ring: the floor is laid smaller in the middle of the texture and Codex
-- drew the place on all round it to the texture's edges (tools/dungeonprep/ring.py, maps.py),
-- so the whole texture is drawn.
ns.MAP_RING = true
-- How far past what a floor holds the player may look, in the texture's pixels (owner's idea
-- of 2026-11-29: zoomed out or dragged, he sees more of the place, never the plain sheet).
ns.MAP_LOOK = 200
-- How much closer the map comes to a boss picked in the strip or on the map.
ns.MAP_ZOOM = 1.7
-- The space kept free around a floor's way in the whole-floor view, in pixels.
ns.MAP_PAD = 22

local function pic(fx, fy)
    local a = ns.MAP_ART
    return a[1] + fx * (a[2] - a[1]), a[3] + fy * (a[4] - a[3])
end

-- The part of a floor that holds something (the drawn dungeon, its way, its stops, the ways off
-- it and its name), as { x0, y0, x1, y1 } of the game map's frame.
function ns.MapBox(v)
    local x0, y0, x1, y1 = 1, 1, 0, 0
    local function add(x, y)
        if x < x0 then x0 = x end
        if x > x1 then x1 = x end
        if y < y0 then y0 = y end
        if y > y1 then y1 = y end
    end
    for _, s in ipairs(v.segs or {}) do
        for i = 1, #s.pts - 1, 2 do add(s.pts[i], s.pts[i + 1]) end
    end
    for _, s in ipairs(v.stops or {}) do add(s.x, s.y) end
    if v.start then add(v.start[1], v.start[2]) end
    if v.finish then add(v.finish[1], v.finish[2]) end
    local route = { x0, y0, x1, y1 }
    if v.extent then add(v.extent[1], v.extent[2]); add(v.extent[3], v.extent[4]) end
    if v.label then
        local half = (v.label[3] or 0.15) / 2
        add(v.label[1] - half, v.label[2] - 0.03)
        add(v.label[1] + half, v.label[2] + 0.03)
    end
    if x1 < x0 then return { 0, 0, 1, 1 } end
    local e, c = v.extent, ns.MAP_CUT
    if e and e[1] <= 0.02 and e[2] <= 0.02 and e[3] >= 0.98 and e[4] >= 0.98 then
        return { c[1], c[2], 1 - c[1], 1 - c[2], route = route[3] >= route[1] and route or nil }
    end
    return { x0, y0, x1, y1 }
end

-- The part of the texture the player may see of a floor, in its pixels: the box and
-- ns.MAP_LOOK round it, within what is drawn (the picture without its cut frame, and on a
-- floor with its ring the whole texture). For a card of bw x room it grows, as far as
-- the drawing goes, until the whole box fits the card at the whole-floor scale.
-- What the texture of a floor shows drawn, in its pixels: x0, y0, x1, y1.
function ns.MapDrawn(box)
    local W, H, c = ns.MAP_PIC_W, ns.MAP_PIC_H, ns.MAP_CUT
    local d0, e0 = pic(c[1], c[2])
    local d1, e1 = pic(1 - c[1], 1 - c[2])
    if ns.MAP_RING then return 0, 0, W, H end
    return math.max(0, d0) * W, math.max(0, e0) * H, math.min(1, d1) * W, math.min(1, e1) * H
end

function ns.MapLook(box, bw, room)
    local W, H, pad = ns.MAP_PIC_W, ns.MAP_PIC_H, ns.MAP_PAD
    local u0, v0 = pic(box[1], box[2])
    local u1, v1 = pic(box[3], box[4])
    local d0, e0, d1, e1 = ns.MapDrawn(box)
    -- the whole-floor scale, as ns.MapCamera takes it
    local fit = math.min((bw or 0) - 2 * pad, (room or 0) - 2 * pad) > 0
        and math.min((bw - 2 * pad) / math.max(1, (u1 - u0) * W), (room - 2 * pad) / math.max(1, (v1 - v0) * H))
    -- only the part of the box the picture shows counts (the build cuts the frame away)
    u0, u1 = math.max(d0, u0 * W), math.min(d1, u1 * W)
    v0, v1 = math.max(e0, v0 * H), math.min(e1, v1 * H)
    u1, v1 = math.max(u1, u0 + 1), math.max(v1, v0 + 1)
    local M = ns.MAP_LOOK
    local function span(a0, a1, lo, hi, need)
        local l0, l1 = math.max(lo, a0 - M), math.min(hi, a1 + M)
        local more = (need or 0) - (l1 - l0)
        if more > 0 then
            l0, l1 = l0 - more / 2, l1 + more / 2
            if l0 < lo then l1, l0 = math.min(hi, l1 + lo - l0), lo end
            if l1 > hi then l0, l1 = math.max(lo, l0 - (l1 - hi)), hi end
        end
        return l0, l1
    end
    local nw, nh
    if fit then nw, nh = bw / fit, room / fit end
    local l0, l1 = span(u0, u1, d0, d1, nw)
    local m0, m1 = span(v0, v1, e0, e1, nh)
    return l0, m0, l1, m1
end

-- x and y of a camera of scale s, moved as little as it takes for the card to show only the
-- look (and, while `keepBox`, the box whole in the free part).
local function within(x, y, s, bw, bh, ah, box, keepBox)
    local room = ns.MapOutdoor(box) and bh or ah
    local l0, m0, l1, m1 = ns.MapLook(box, bw, room)
    local function clamp(at, a0, a1, room, b0, b1, broom)
        local lo, hi = room - a1 * s, -a0 * s
        if lo > hi then return (lo + hi) / 2 end
        if keepBox then
            local k = math.min(ns.MAP_KEEP, broom / 4)
            local blo, bhi = k - b0 * s, broom - k - b1 * s
            if blo <= bhi and math.max(lo, blo) <= math.min(hi, bhi) then
                lo, hi = math.max(lo, blo), math.min(hi, bhi)
            end
        end
        return math.min(hi, math.max(lo, at))
    end
    local W, H = ns.MAP_PIC_W, ns.MAP_PIC_H
    local u0, v0 = pic(box[1], box[2])
    local u1, v1 = pic(box[3], box[4])
    -- the strip lies over the card's bottom: under it the sheet may show, but for an outdoor
    -- floor, which covers the whole card
    return clamp(x, l0, l1, bw, u0 * W, u1 * W, bw), clamp(y, m0, m1, room, v0 * H, v1 * H, room)
end

-- Room for a stop's pin under the way's lowest point, in pixels.
local MAP_STOP_ROOM = 18

-- A floor whose drawing reaches the frame's edges (outdoor ground, no walls round it).
-- Its box is the part the picture really shows: the build cuts ns.MAP_CUT of the frame away.
ns.MAP_CUT = { 56 / 1503, 56 / 1002 }
function ns.MapOutdoor(box)
    local c = ns.MAP_CUT
    return box[1] <= c[1] + 0.001 and box[2] <= c[2] + 0.001 and box[3] >= 1 - c[1] - 0.001
        and box[4] >= 1 - c[2] - 0.001
end

-- The camera over the drawing for a card of bw x bh whose top ah pixels are free (the boss
-- strip lies over the rest): { s = scale, x, y = where the picture's corner lies, w, h }.
-- Without a focus the floor's box fills the free part (owner's choice: the tab opens on the
-- whole floor); with one ({ x, y } of the frame) the map is ns.MAP_ZOOM times closer and that
-- point stands in the middle of the free part. The picture keeps covering the card wherever
-- that leaves the box (or the focus) in view.
function ns.MapCamera(bw, bh, ah, box, focus)
    local W, H, pad = ns.MAP_PIC_W, ns.MAP_PIC_H, ns.MAP_PAD
    local cover = math.max(bw / W, bh / H)
    local u0, v0 = pic(box[1], box[2])
    local u1, v1 = pic(box[3], box[4])
    local s = math.min((bw - 2 * pad) / math.max(1, (u1 - u0) * W), (ah - 2 * pad) / math.max(1, (v1 - v0) * H),
        cover * 2.5)
    -- An outdoor floor is drawn to the frame's edges: fitted whole it was a small cut rectangle
    -- on the sheet (owner, 2026-11-29), so it fills the free part and a drag shows the rest.
    local outdoor = ns.MapOutdoor(box)
    if outdoor then
        s = math.max(bw / math.max(1, (u1 - u0) * W), bh / math.max(1, (v1 - v0) * H))
    end
    s = math.max(s, 0.05)
    local cx, cy = (u0 + u1) / 2 * W, (v0 + v1) / 2 * H
    if outdoor and not focus then
        -- its top edge at the card's top (the name stands there), raised as far as the way and
        -- its stops need to clear the strip, never so far that its bottom edge shows
        local y = -v0 * H * s
        local r = box.route
        if r then
            local _, rb = pic(r[3], r[4])
            local need = rb * H * s + y - (ah - pad - MAP_STOP_ROOM)
            if need > 0 then y = math.max(bh - v1 * H * s, y - need) end
        end
        local ox, oy = within(bw / 2 - cx * s, y, s, bw, bh, ah, box)
        return { s = s, w = W * s, h = H * s, x = ox, y = oy }
    end
    if focus then
        s = s * ns.MAP_ZOOM
        local fu, fv = pic(focus[1], focus[2])
        cx, cy = fu * W, fv * H
    end
    local cam = { s = s, w = W * s, h = H * s }
    cam.x, cam.y = within(bw / 2 - cx * s, ah / 2 - cy * s, s, bw, bh, ah, box, not focus)
    return cam
end

-- A point of the frame in the picture's own pixels at the camera's scale (add cam.x, cam.y for
-- the card).
function ns.MapAt(cam, fx, fy)
    local u, v = pic(fx, fy)
    return u * ns.MAP_PIC_W * cam.s, v * ns.MAP_PIC_H * cam.s
end

-- Free looking (owner's request of 2026-11-29): the mouse wheel brings the map closer or
-- farther round the point under the cursor, a drag moves it. The scale stays between the whole
-- floor (`base`, the camera without a focus) and ns.MAP_ZOOM_MAX times that, and a drag moves
-- only along the floor's own contour (owner's request of the same night: the empty sheet round
-- the dungeon looked ugly once pushed into view): a box that fits stays whole in the free part,
-- ns.MAP_KEEP pixels from its sides, and the view of a bigger one never leaves it by more.
-- ns.mapFree holds such a camera for one dungeon, floor and card size; a click on a boss, a
-- floor tab or Whole floor lets it go.
ns.MAP_ZOOM_MAX = 4
ns.MAP_WHEEL = 1.2
ns.MAP_KEEP = 16

function ns.MapKeep(cam, bw, ah, box, bh)
    local W, H = ns.MAP_PIC_W, ns.MAP_PIC_H
    bh = bh or ah
    local x, y = within(cam.x, cam.y, cam.s, bw, bh, ah, box, true)
    return { s = cam.s, w = W * cam.s, h = H * cam.s, x = x, y = y }
end

-- One notch of the wheel (`steps` > 0 closer) round px, py of the card. Returns the new camera,
-- or nil when it came back to the whole floor (the normal camera then takes over).
function ns.MapZoomAt(cam, steps, px, py, base, bw, ah, box, bh)
    local s = cam.s * ns.MAP_WHEEL ^ steps
    s = math.max(base, math.min(base * ns.MAP_ZOOM_MAX, s))
    if s <= base * 1.001 and steps < 0 then return nil end
    local f = s / cam.s
    return ns.MapKeep({ s = s, x = px - (px - cam.x) * f, y = py - (py - cam.y) * f }, bw, ah, box, bh)
end

function ns.MapPan(cam, dx, dy, bw, ah, box, bh)
    return ns.MapKeep({ s = cam.s, x = cam.x + dx, y = cam.y + dy }, bw, ah, box, bh)
end

-- The two clicks on a boss, on its face in the strip or its pin (owner's pick of 2026-11-29):
-- the first shows it on the map (its floor, the map closer, a gold ring), the second on the
-- same boss opens its page. Returns "show" or "page".
function ns.MapClick(view, npc)
    if ns.mapSel and ns.mapSel == npc then return "page" end
    ns.mapSel, ns.mapFree, ns.mapPicked = npc, nil, true
    for f, v in ipairs(view or {}) do
        for _, s in ipairs(v.stops) do if s.npc == npc then ns.MapGoFloor(f) end end
    end
    return "show"
end

-- A floor tab of the strip, or "Whole floor": the whole floor again, nothing picked.
function ns.MapShowFloor(f)
    ns.MapGoFloor(f)
    ns.mapSel, ns.mapFree, ns.mapPicked = nil, nil, true
end

-- Another floor shows: the one left is where the player came from (owner's request of
-- 2026-12-01: no route on the map, only a mark of where the player came onto the floor).
function ns.MapGoFloor(f)
    if f and f ~= ns.mapFloor then ns.mapCameFrom, ns.mapFloor = ns.mapFloor, f end
end

-- The map follows the player from floor to floor (owner's report of 2026-12-04, Upper Blackrock
-- Spire: in Rend's arena the map still showed the floor before). The floor the player stands on
-- (ns.LocateFloor, only when sure) must hold for ns.MAP_FOLLOW_HOLD seconds; then the map shows
-- it once, and a floor the player picks by its tab stays until the player's own floor changes
-- again. Returns true when the floor shown changed. ns.MapFollowReset forgets it (another dungeon).
ns.MAP_FOLLOW_HOLD = 1
function ns.MapFollow(f, sure, now)
    if not (f and sure) then
        ns.mapCand = nil
        return false
    end
    if f ~= ns.mapCand then
        ns.mapCand, ns.mapCandAt = f, now
    end
    if f == ns.mapHere or now - (ns.mapCandAt or now) < ns.MAP_FOLLOW_HOLD then return false end
    -- found only after the player picked something to look at: that stays too
    local looking = ns.mapHere == nil and (ns.mapPicked or ns.mapFree)
    ns.mapHere = f
    if looking then return false end
    if f == ns.mapFloor then return false end
    ns.MapGoFloor(f)
    ns.mapSel, ns.mapFree = nil, nil
    return true
end

function ns.MapFollowReset()
    ns.mapHere, ns.mapCand, ns.mapCandAt, ns.mapPicked = nil, nil, nil, nil
end

-- Where the player came onto floor f, on a map of several floors (nil on one floor): the way
-- to the floor shown before it, else the entrance, else the way down from the floor above.
function ns.MapCameFrom(view, f)
    local v = view and #view > 1 and view[f]
    if not v then return nil end
    local from = ns.mapCameFrom
    if from and from ~= f then
        for _, l in ipairs(v.links) do if l.to == from then return l end end
    end
    for _, l in ipairs(v.links) do if l.door then return l end end
    for _, l in ipairs(v.links) do if v.up and l.to == v.up then return l end end
    for _, l in ipairs(v.links) do if l.to and l.to < f then return l end end
    return nil
end

-- The boss strip over the bottom of the map: one pill per floor, its tab first, then the
-- faces of its stops in route order. All floors are open while they fit `room`; else only the
-- shown floor's pill is, and the others fold to their tab and its count (owner's request of
-- 2026-11-29: plan for five floors and twenty bosses). Sizes in pixels; a face's x is its
-- middle in the row. Returns the groups and the row's width.
ns.STRIP = { face = 34, next = 40, side = 26, gap = 12, tab = 52, count = 34, pad = 6, between = 10, arrow = 26, h = 56 }

local function faceSize(s)
    local st = ns.STRIP
    if s.kind ~= "boss" then return st.side end
    return s.state == "next" and st.next or st.face
end
ns.MapFaceSize = faceSize

-- A floor with no boss is done once the run killed a boss on a later floor (`passed`):
-- there was nothing to do on it, and a pill without a mark there looked unfinished.
function ns.MapStrip(view, floor, room)
    local st = ns.STRIP
    local counts, laterKill = {}, false
    for f = #(view or {}), 1, -1 do
        local c = { killed = 0, bosses = 0 }
        for _, s in ipairs(view[f].stops) do
            if s.kind == "boss" then
                c.bosses = c.bosses + 1
                if s.state == "done" then c.killed = c.killed + 1 end
            end
        end
        c.passed = c.bosses == 0 and laterKill
        if c.killed > 0 then laterKill = true end
        counts[f] = c
    end
    local function build(all)
        local groups, x = {}, 0
        for f, v in ipairs(view or {}) do
            local c = counts[f]
            local g = { floor = f, open = all or f == floor, faces = {}, killed = c.killed,
                bosses = c.bosses, passed = c.passed, x = x }
            local w = st.pad + st.tab
            if g.open and g.passed and #v.stops == 0 then
                w = w + st.count
            elseif g.open then
                for _, s in ipairs(v.stops) do
                    local size = faceSize(s)
                    g.faces[#g.faces + 1] = { stop = s, size = size, x = x + w + st.gap + size / 2 }
                    w = w + st.gap + size
                end
                w = w + st.gap
            else
                w = w + st.count
            end
            g.w = w + st.pad
            groups[#groups + 1] = g
            x = x + g.w + st.between
        end
        return groups, math.max(0, x - st.between)
    end
    local groups, width = build(true)
    if width > room then groups, width = build(false) end
    return groups, width
end

-- How far the strip's row is scrolled when it is wider than `room`: as `cur`, moved just
-- enough to keep `at` (an x of the row) clear of the edges and their arrows.
function ns.MapStripOffset(width, room, at, cur)
    if width <= room then return 0 end
    local off = cur or 0
    if at then
        local m = ns.STRIP.next + ns.STRIP.arrow
        if at - off < m then off = at - m elseif at - off > room - m then off = at - room + m end
    end
    return math.max(0, math.min(width - room, off))
end

-- The x of the row the strip keeps in view: the picked boss, else the next one on the shown
-- floor, else the shown floor's tab.
function ns.MapStripFocus(groups, floor, sel)
    local tab
    for _, g in ipairs(groups) do
        for _, f in ipairs(g.faces) do
            if sel and f.stop.npc == sel then return f.x end
        end
        if g.floor == floor then
            tab = g.x + ns.STRIP.pad + ns.STRIP.tab / 2
            for _, f in ipairs(g.faces) do if f.stop.state == "next" then tab = f.x end end
        end
    end
    return tab
end
