-- Counts dungeon entries per hour for the whole account, like the game does, and says when
-- the next entry is free. The limit is not a setting: it is 5 until the game shows another. Entering the same dungeon again does not count
-- until it was reset or the group changed. Group members with the addon share resets and
-- what they have left over addon messages (prefix GulliIL).

local ADDON, ns = ...
local L = ns.L

ns.HOUR, ns.DAY = 3600, 86400
ns.DEFAULT_LIMIT = 5
ns.PREFIX = "GulliIL"
-- The counter on screen: always, only in a group or a dungeon (or when an entry is short), or never.
ns.BADGE_MODES = { "ALWAYS", "GROUP", "HIDDEN" }

-- Game API wrappers.
local function inInstance() return IsInInstance() end
local function instanceInfo()
    local name, kind, _, _, _, _, _, mapID = GetInstanceInfo()
    return name, kind, mapID
end
local function inGroup() return IsInGroup and IsInGroup() or false end
local money = ns.Game.PlayerMoney
local function xp() return UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0 end
local secret = ns.Game.Secret
local function sendAddon(text, channel, target)
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if send and channel then send(ns.PREFIX, text, channel, target) end
end
local groupChannel = ns.Game.GroupChannel

local function say(msg) print("|cff9ad0ffGulli Instance Limit|r: " .. msg) end
local function notify(msg)
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("InstanceLimit", msg) end
end
local function ring()
    if ns.db.sound and PlaySound then PlaySound((SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960) end
end

function ns.Clock(sec)
    sec = math.max(0, math.floor(sec))
    local f = math.floor
    if sec >= 3600 then return string.format("%d:%02d:%02d", f(sec / 3600), f((sec % 3600) / 60), sec % 60) end
    return string.format("%d:%02d", f(sec / 60), sec % 60)
end

---- Who is who ------------------------------------------------------------------------------------
-- WoW Forever names have a surname, which UnitName gives as its second value: a message comes
-- from "Bullet Rainy", and two characters of one account may both be a Bullet. So an entry keeps
-- its character's GUID (`who`, the skin's S.Char), and `char` is only the name to show.
local function plain(v) return type(v) == "string" and v ~= "" and not secret(v) end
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

-- Two names of one player: the same, or one is the first name of the other.
local function same(a, b)
    return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end

-- This character's GUID (nil until the game gives one), and its key: the GUID, else the name.
local guid
local function myId()
    if guid then return guid, guid end
    local c = ns.Skin.Char(ns.db)
    guid = c.id
    return c.id, c.key
end

-- Whether an entry is this character's; one of an older version has only the first name.
function ns.Mine(e)
    if e.who then return e.who == (myId()) end
    local first = UnitName("player")
    if not e.char or e.char ~= first and e.char ~= ns.WholeName("player") then return false end
    local _, class = UnitClass("player")
    return not e.class or not class or e.class == class
end

-- When this character's copy of a dungeon was counted (db.open): nil once it was reset. A plain
-- map id is an older version's note, for every character.
local function openKey(mapID) return select(2, myId()) .. ":" .. tostring(mapID) end
local function opened(mapID) return ns.db.open[openKey(mapID)] or ns.db.open[mapID] end
local function setOpen(mapID, at)
    ns.db.open[mapID] = nil
    ns.db.open[openKey(mapID)] = at
end

-- What a broken or old save holds instead of an entry goes.
function ns.Mend()
    local db, list = ns.db, {}
    local number = { "out", "secs", "xp", "money", "kills", "xpBase", "moneyBase", "money0", "xp0", "xpMax0" }
    for _, e in ipairs(db.entries) do
        if type(e) == "table" and type(e.t) == "number" then
            for _, k in ipairs(number) do if type(e[k]) ~= "number" then e[k] = nil end end
            for _, k in ipairs({ "name", "char", "class", "who" }) do if type(e[k]) ~= "string" then e[k] = nil end end
            for _, k in ipairs({ "bosses", "died", "drops", "copies", "last" }) do
                if type(e[k]) ~= "table" then e[k] = nil end
            end
            list[#list + 1] = e
        end
    end
    db.entries = list
    local now = time()
    for k, at in pairs(db.open) do
        if at ~= true and (type(at) ~= "number" or now - at >= ns.HOUR) then db.open[k] = nil end
    end
    if type(db.limit) ~= "number" or db.limit < 1 then db.limit = ns.DEFAULT_LIMIT end
    if type(db.sessionAt) ~= "number" then db.sessionAt = nil end
    if type(db.seenAt) ~= "number" then db.seenAt = nil end
end

-- The run journal keeps the newest RUNS_MAX entries of every character together; an entry of
-- the last hour always stays, since it holds a slot.
ns.RUNS_MAX = 100
function ns.Prune(now)
    now = now or time()
    local list = ns.db.entries
    local i = 1
    while #list > ns.RUNS_MAX and i <= #list do
        if now - list[i].t >= ns.HOUR then table.remove(list, i) else i = i + 1 end
    end
end

-- Returns the entries of the last hour, oldest first: each holds a slot of the hour until an
-- hour after it.
function ns.Counts(now)
    now = now or time()
    local db = ns.db
    if #db.entries > ns.RUNS_MAX then ns.Prune(now) end
    local used = {}
    for _, e in ipairs(db.entries) do
        if now - e.t < ns.HOUR then used[#used + 1] = e end
    end
    table.sort(used, function(a, b) return a.t < b.t end)
    return used
end

-- How many entries are left, and in how many seconds the next one is free (0 = now).
-- nextFree: when the oldest entry of the hour stops counting (0 = none counts).
function ns.Status(now)
    now = now or time()
    local used = ns.Counts(now)
    local limit = ns.db.limit
    local hour = #used
    local left = math.max(0, limit - hour)
    local wait = 0
    -- The slots free one by one; the one that brings us under the limit.
    if left == 0 and hour > 0 then wait = used[hour - limit + 1].t + ns.HOUR - now end
    return { hour = hour, leftHour = left, left = left, wait = wait, limit = limit,
             nextFree = hour > 0 and (used[1].t + ns.HOUR - now) or 0 }
end

-- The slots of the hour for the window: the used ones first, the one that frees first on top
-- ({ name, free = seconds until it frees, frac = the share of its hour left }), then the free ones.
function ns.Slots(now)
    now = now or time()
    local used = ns.Counts(now)
    local out = {}
    for i, e in ipairs(used) do
        local free = e.t + ns.HOUR - now
        out[i] = { name = e.name, free = free, frac = free / ns.HOUR, first = i == 1 }
    end
    for i = #used + 1, ns.db.limit do out[i] = { isFree = true } end
    return out
end

-- Warnings after an entry: at the limit, and at the chosen number of entries left.
local function warn(s)
    if s.left == 0 then
        local msg = L.WARN_NONE:format(ns.Clock(math.max(s.wait, 0)))
        say(msg); notify(msg); ring()
    elseif s.leftHour <= ns.db.warnAt then
        local msg = L.WARN_LEFT:format(s.leftHour)
        say(msg); notify(msg)
    end
end

-- Run stats: what the player got inside, kept on the entry. A run that goes on (back in
-- after leaving) keeps its kills and adds to the XP and money it had.
local function startRun(e, goesOn)
    local cur, max = xp()
    e.money0, e.xp0, e.xpMax0 = money(), cur, max
    if goesOn then
        e.xpBase, e.moneyBase = e.xp or 0, e.money or 0
        e.kills = e.kills or 0
    else
        e.kills = 0
    end
end

-- XP and money of a run so far.
local function soFar(e)
    local gold = money()
    local cur = xp()
    local gained = cur - (e.xp0 or cur)
    if gained < 0 then gained = gained + (e.xpMax0 or 0) end -- a level up inside
    return gained + (e.xpBase or 0), gold - (e.money0 or gold) + (e.moneyBase or 0)
end

local function endRun(e, now)
    if e.out then return end
    e.out = now
    e.secs = now - e.t
    e.xp, e.money = soFar(e)
    e.last = nil
    e.money0, e.xp0, e.xpMax0, e.xpBase, e.moneyBase = nil, nil, nil, nil, nil
    if ns.db.summary then say(L.SUMMARY:format(e.name or "?", ns.RunText(e))) end
end

-- "12:30 · 3400 XP · 1g 20s · 25 kills" for a finished run, each part in its own colour.
-- noTime leaves the run's length out (the Runs page shows it apart).
function ns.RunText(e, noTime)
    local S = ns.Skin
    local function paint(color, text) return (S and S.Hex and color) and (S.Hex(color) .. text .. "|r") or text end
    local parts = {}
    if not noTime then parts[1] = paint(S and S.TIME, ns.Clock(e.secs or 0)) end
    if (e.xp or 0) > 0 then parts[#parts + 1] = paint(S and S.XP, L.RUN_XP:format(e.xp)) end
    local m = e.money or 0
    if m ~= 0 then
        parts[#parts + 1] = (S and S.MoneyText) and S.MoneyText(m) or (math.floor(m / 100) / 100 .. "g")
    end
    if (e.kills or 0) > 0 then parts[#parts + 1] = paint(S and S.KILLS, L.RUN_KILLS:format(e.kills)) end
    local died = e.died and #e.died or 0
    if died > 0 then parts[#parts + 1] = paint(S and S.BAD, L.RUN_DEATHS:format(died)) end
    return table.concat(parts, (S and S.DOT) or ", ")
end

local function current()
    if not ns.inside then return nil end
    for i = #ns.db.entries, 1, -1 do
        local e = ns.db.entries[i]
        if e.map == ns.inside and ns.Mine(e) then return e end
    end
end

-- The game goes away (a logout, a pause) while a run goes on: where it stands is noted, so it
-- can still end there when this character does not come back into it.
function ns.Mark(now)
    local e = current()
    if not e or e.out then return end
    local gained, gold = soFar(e)
    e.last = { t = now or time(), xp = gained, money = gold }
end

-- A run of this character that never ended, though it is not in there any more, ended where it
-- was last seen.
local function closeLeft(keep)
    for _, e in ipairs(ns.db.entries) do
        if e ~= keep and not e.out and ns.Mine(e) then
            local last = e.last or {}
            e.out = math.max(e.t, tonumber(last.t) or e.t)
            e.secs = e.out - e.t
            e.xp, e.money = tonumber(last.xp) or e.xpBase or 0, tonumber(last.money) or e.moneyBase or 0
            e.last, e.money0, e.xp0, e.xpMax0, e.xpBase, e.moneyBase = nil, nil, nil, nil, nil, nil
        end
    end
end

-- The client's kill message ("%s dies, you gain %d experience.") as a pattern. The same event
-- also brings quest XP ("You gain 4200 experience."), which is no kill.
function ns.IsKill(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return false end
    local fmt = COMBATLOG_XPGAIN_FIRSTPERSON
    if type(fmt) ~= "string" or fmt == "" then fmt = "%s dies, you gain %d experience." end
    return ns.Skin.FormatMatch(fmt, msg, true) ~= nil
end

function ns.Killed(msg)
    if msg ~= nil and not ns.IsKill(msg) then return end
    local e = current()
    if e and not e.out then e.kills = (e.kills or 0) + 1 end
end

---- The run journal: boss kills, deaths and drops of the run -------------------------------------
-- Each is kept on the entry with the time it happened (time()), so a boss's split is its time
-- less the entry's, and a run that turns out to be another copy (ns.SawGUID) takes what came
-- after it began. At most these many of each.
ns.BOSSES_MAX, ns.DIED_MAX, ns.DROPS_MAX = 16, 40, 8
-- Drops of this quality or better (rare) are kept.
ns.DROP_QUALITY = 3

local function push(e, key, v, max)
    local list = e[key] or {}
    e[key] = list
    if #list < max then list[#list + 1] = v end
end

-- ENCOUNTER_END: a boss of the run died (success 1).
function ns.BossKilled(id, name, success, now)
    if success ~= 1 or secret(id) or secret(name) then return end
    local e = current()
    if not e or e.out then return end
    local t = now or time()
    -- A boss that died before we went out dies again: the dungeon was reset without a word
    -- to us, so what came since we are back is a new entry.
    local k = ns.back
    if k and k.e == e and type(id) == "number" then
        for _, b in ipairs(e.bosses or {}) do
            if b.id == id and b.at < k.t then e = ns.SplitRun(k, t); break end
        end
    end
    -- the same end twice
    for _, b in ipairs(e.bosses or {}) do if id and b.id == id and t - b.at < 60 then return end end
    push(e, "bosses", { id = type(id) == "number" and id or nil, n = type(name) == "string" and name or "?",
                        at = t }, ns.BOSSES_MAX)
end

-- PLAYER_DEAD: the player died inside.
function ns.Died(now)
    local e = current()
    if e and not e.out then push(e, "died", now or time(), ns.DIED_MAX) end
end

-- The quality of an item link: the client's colour mark, else the game's answer.
local HEX_QUALITY = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4,
                      ["ff8000"] = 5, ["e6cc80"] = 6, ["00ccff"] = 7 }
function ns.LinkQuality(link, id)
    if type(link) ~= "string" then return nil end
    local q = tonumber(link:match("|cnIQ(%d)"))
    if q then return q end
    local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
    if hex and HEX_QUALITY[hex:lower()] then return HEX_QUALITY[hex:lower()] end
    if id and C_Item and C_Item.GetItemQualityByID then
        local ok, gq = pcall(C_Item.GetItemQualityByID, id)
        if ok and type(gq) == "number" then return gq end
    end
    return nil
end

-- The item id and quality of a loot line of the player ("You receive loot: [x]."), or nil.
function ns.ParseLoot(msg)
    if type(msg) ~= "string" or secret(msg) then return nil end
    local link
    for _, fmt in ipairs({ LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF }) do
        link = ns.Skin.FormatMatch(fmt, msg)
        if link then break end
    end
    if not link then
        if LOOT_ITEM_SELF then return nil end
        link = msg:match("^You receive loot: (.+)%.$")
        if not link then return nil end
    end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return nil end
    return id, ns.LinkQuality(link, id)
end

-- CHAT_MSG_LOOT: a rare or better item the player looted goes into the run.
function ns.Looted(msg, now)
    local id, q = ns.ParseLoot(msg)
    if not id or not q or q < ns.DROP_QUALITY then return end
    local e = current()
    if not e or e.out then return end
    push(e, "drops", { id = id, q = q, at = now or time() }, ns.DROPS_MAX)
end

-- What happened at or after `from` moves from one entry to another (a reset nobody told us of).
local JOURNAL = { "bosses", "died", "drops" }
local function atOf(v) return type(v) == "table" and v.at or v end
local function moveAfter(from, to, t)
    for _, key in ipairs(JOURNAL) do
        local src = from[key]
        if src then
            local keep = {}
            for _, v in ipairs(src) do
                if (atOf(v) or 0) >= t then push(to, key, v, 1000) else keep[#keep + 1] = v end
            end
            from[key] = #keep > 0 and keep or nil
        end
    end
end
local function moveAll(from, to)
    for _, key in ipairs(JOURNAL) do
        for _, v in ipairs(from[key] or {}) do push(to, key, v, 1000) end
    end
end

-- The runs of the journal for the Runs page: this character's (or char's, by its name), of one dungeon (name, or
-- nil for all), newest first.
function ns.Runs(name, char)
    local out = {}
    for _, e in ipairs(ns.db.entries) do
        local mine
        if char then mine = (e.char or "?") == char else mine = ns.Mine(e) end
        if mine and (not name or e.name == name) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    return out
end

-- The dungeons of this character's runs, the one run most often first ({ name, n }).
function ns.RunDungeons(char)
    local by, out = {}, {}
    for _, e in ipairs(ns.Runs(nil, char)) do
        local k = e.name or "?"
        if not by[k] then by[k] = { name = k, n = 0, last = e.t }; out[#out + 1] = by[k] end
        by[k].n = by[k].n + 1
    end
    table.sort(out, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.last > b.last
    end)
    return out
end

-- The numbers to compare runs by, over the finished runs of a list: count, best and mean time,
-- gold per hour, bosses killed, and per dungeon its finished runs, best time and each boss's best
-- split ({ runs, done, best, avg, perHour, bosses, dungeons = { [name] = { done, best, boss = { [boss] = secs } } } }).
function ns.Compare(runs)
    local c = { runs = #runs, done = 0, secs = 0, money = 0, bosses = 0, dungeons = {} }
    for _, e in ipairs(runs) do
        c.bosses = c.bosses + (e.bosses and #e.bosses or 0)
        if e.out and (e.secs or 0) > 0 then
            c.done, c.secs, c.money = c.done + 1, c.secs + e.secs, c.money + (e.money or 0)
            if not c.best or e.secs < c.best then c.best = e.secs end
            local d = c.dungeons[e.name or "?"]
            if not d then d = { boss = {}, done = 0 }; c.dungeons[e.name or "?"] = d end
            d.done = d.done + 1
            if not d.best or e.secs < d.best then d.best = e.secs end
            for _, b in ipairs(e.bosses or {}) do
                local split = b.at - e.t
                if not d.boss[b.n] or split < d.boss[b.n] then d.boss[b.n] = split end
            end
        end
    end
    if c.done > 0 then
        c.avg = c.secs / c.done
        c.perHour = math.floor(c.money * 3600 / c.secs)
    end
    return c
end

-- A boss's split ("12:30") and how far it is from the best one of the dungeon ("+1:05", or
-- nil when it is the best).
function ns.Delta(secs, best)
    if not best or secs <= best then return nil end
    return "+" .. ns.Clock(secs - best)
end

-- Counts an entry: the limit it may show us, the warnings, the group and the window.
local function count(e, now)
    table.insert(ns.db.entries, e)
    local s = ns.Status(now)
    -- We got in more often than the limit says: the real limit is higher.
    if s.hour > ns.db.limit then
        ns.db.limit = s.hour
        say(L.LEARNED_UP:format(s.hour))
        s = ns.Status(now)
    end
    warn(s)
    ns.Share()
    if ns.Watch then ns.Watch() end
    if ns.Refresh then ns.Refresh() end
end

-- Called when the player is in a new place. Returns true when an entry was counted.
function ns.Entered(name, kind, mapID, now)
    now = now or time()
    if kind ~= "party" and kind ~= "raid" then
        local e = current()
        if e then endRun(e, now) end
        ns.inside, ns.pending, ns.back = nil, nil, nil
        closeLeft()
        if ns.Listen then ns.Listen(false) end
        if e then ns.Share() end
        return false
    end
    if ns.inside == mapID then return false end
    ns.inside = mapID
    -- Which copy of the dungeon this is shows only in the GUIDs of its creatures (ns.SawGUID):
    -- until one shows, the rules below guess, and the copy then confirms or corrects them.
    ns.pending = { map = mapID, t = now, name = name }
    if ns.Listen then ns.Listen(true) end
    -- An unused copy of a dungeon goes away after a while; after an hour we count it again.
    local at = opened(mapID)
    local e = at and (at == true or now - at < ns.HOUR) and current()
    closeLeft(e)
    if e then
        -- Back in the same copy: the run goes on. After a /reload inside it never stopped,
        -- so its kills and the start values stay as they are.
        if e and e.out then
            ns.pending.snap = { out = e.out, secs = e.secs, xp = e.xp, money = e.money, kills = e.kills or 0 }
            e.out = nil
            startRun(e, true)
        elseif e and not e.xp0 then
            ns.pending.snap = { kills = e.kills or 0, open = true }
            startRun(e, true)
        end
        ns.pending.e = e
        ns.back = e and { e = e, t = now, map = mapID, name = name, snap = ns.pending.snap } or nil
        return false
    end
    ns.back = nil
    setOpen(mapID, now)
    local _, class = UnitClass("player")
    e = { t = now, name = name, map = mapID, who = (myId()), char = ns.WholeName("player"), class = class }
    startRun(e)
    ns.pending.e, ns.pending.new = e, true
    count(e, now)
    return true
end

-- The copy of a dungeon from a GUID: "Creature-0-<server>-<map>-<copy>-<npc>-<spawn>".
function ns.CopyOf(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local kind, map, copy = guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" and kind ~= "GameObject" then return nil end
    return tonumber(map), copy
end

-- A creature of the dungeon showed. On WoW Forever the creatures of one copy do not all carry
-- the same number (Scholomance's rooms differ), so a number we know proves the same copy and
-- another number proves nothing: a copy we were in this hour does not count again (the rules
-- guessed new, after a failed reset or a group change), and a number we do not know only joins
-- the entry (`copies`). A reset nobody told us about shows by a boss that dies again
-- (ns.BossKilled, ns.SplitRun).
local function knows(e, copy)
    return e.copy == copy or (e.copies ~= nil and e.copies[copy] == true)
end
local function learn(e, copy)
    if not e.copy then e.copy = copy elseif e.copy ~= copy then
        e.copies = e.copies or {}
        e.copies[copy] = true
    end
end
function ns.SawGUID(guid, now)
    local p = ns.pending
    if not p or not p.e then return end
    local map, copy = ns.CopyOf(guid)
    if not copy or map ~= p.map then return end
    now = now or time()
    ns.pending = nil
    if ns.Listen then ns.Listen(false) end
    local e, db = p.e, ns.db
    if p.new then
        for i = #db.entries, 1, -1 do
            local o = db.entries[i]
            if o ~= e and o.map == p.map and ns.Mine(o) and knows(o, copy) and p.t - o.t < ns.HOUR then
                -- The same copy: the old run goes on, with what was done since the entry.
                for j = #db.entries, 1, -1 do if db.entries[j] == e then table.remove(db.entries, j) end end
                o.xpBase, o.moneyBase = o.xp or 0, o.money or 0
                o.money0, o.xp0, o.xpMax0 = e.money0, e.xp0, e.xpMax0
                o.kills = (o.kills or 0) + (e.kills or 0)
                moveAll(e, o)
                o.out, o.secs, o.xp, o.money = nil, nil, nil, nil
                setOpen(p.map, o.t)
                ns.Share()
                if ns.Refresh then ns.Refresh() end
                return "same"
            end
        end
        e.copy = copy
        return "new"
    end
    learn(e, copy)
    return "same"
end

-- The run we went back into (k = ns.back) is another copy: the dungeon was reset without a
-- word to us. The old run ends where it ended, and a new entry counts from the moment we
-- came in. Returns the new entry.
function ns.SplitRun(k, now)
    local e, s = k.e, k.snap or {}
    now = now or time()
    ns.back = nil
    local _, class = UnitClass("player")
    local n = { t = k.t, name = k.name or e.name, map = k.map, who = (myId()), char = ns.WholeName("player"), class = class,
                money0 = e.money0, xp0 = e.xp0, xpMax0 = e.xpMax0, kills = k.snap and (e.kills or 0) - (s.kills or 0) or 0 }
    moveAfter(e, n, k.t)
    if s.open or not k.snap then
        -- Back after a /reload in a copy that was never left: the old run ends now.
        endRun(e, k.t)
    else
        e.out, e.secs, e.xp, e.money, e.kills = s.out, s.secs, s.xp, s.money, s.kills
        e.money0, e.xp0, e.xpMax0, e.xpBase, e.moneyBase = nil, nil, nil, nil, nil
    end
    setOpen(k.map, k.t)
    count(n, now)
    ns.Share()
    if ns.Refresh then ns.Refresh() end
    return n
end

-- A reset or a new group gives this character a new copy of the dungeon: entering it counts again.
function ns.Reopen(name)
    local mine = select(2, myId()) .. ":"
    if not name then
        for k in pairs(ns.db.open) do
            if type(k) ~= "string" or k:sub(1, #mine) == mine then ns.db.open[k] = nil end
        end
        return
    end
    for _, e in ipairs(ns.db.entries) do
        if e.name == name and e.map then setOpen(e.map, nil) end
    end
end

-- The game says it refused a dungeon: the real limit is what we counted this hour.
function ns.Refused(now)
    local s = ns.Status(now)
    if s.hour > 0 and s.hour < ns.db.limit then
        ns.db.limit = s.hour
        say(L.LEARNED:format(s.hour))
    end
end

-- Every setting back to its default; the counted entries stay.
function ns.ResetSettings()
    for _, k in ipairs({ "badgeMode", "badgeWas", "badgeScale", "badgeAlpha", "badgePoint", "warnAt", "freeAlert",
                         "sound", "summary", "tellGroup", "sync" }) do ns.db[k] = nil end
    ns.db.limit = ns.DEFAULT_LIMIT
    ns.Defaults()
    if ns.Refresh then ns.Refresh() end
end

-- The ticker runs only while an entry of the hour is counted: nothing else frees a slot.
local ticker
function ns.Watch()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    if ns.Status().hour == 0 then return end
    ticker = C_Timer.NewTicker(5, function()
        local s = ns.Tick()
        if s.hour == 0 and ticker then
            if ticker.Cancel then ticker:Cancel() end
            ticker = nil
        end
    end)
end
function ns.Watching() return ticker ~= nil end

-- Watches the counter: when no entry was free and one frees, says so once.
function ns.Tick(now)
    local s = ns.Status(now)
    if ns.paused then return s end
    if ns.lastLeft == 0 and s.left > 0 and ns.db.freeAlert then
        say(L.FREE); notify(L.FREE); ring()
        if ns.ShowFree then ns.ShowFree(s) end
    end
    if ns.lastLeft ~= s.left then
        ns.lastLeft = s.left
        ns.Share()
    end
    return s
end

---- The group ---------------------------------------------------------------------------------

function ns.CanReset()
    if inInstance() then return false end
    if inGroup() then return UnitIsGroupLeader and UnitIsGroupLeader("player") or false end
    return true
end

-- Reset at once, like the game's own menu: a member still inside keeps the old copy, and the
-- others get a new one. The game's "X has been reset." line can be a secret value we cannot
-- read, so every dungeon counts again; the copy of the next one we enter (ns.SawGUID) puts
-- right a reset that did not happen.
function ns.Reset(now)
    now = now or time()
    if not ns.CanReset() or not ResetInstances then return false end
    ns.resetting = now
    ResetInstances()
    ns.Reopen()
    return true
end

-- Messages: "RESET\t<dungeon>" from the leader, "STATE\t<hour left>\t<day left>\t<wait>" and
-- "HELLO" (asks the others for their STATE). New types may come; old ones never change: the
-- day field stays in STATE, sent as NO_DAY (no day limit) and not read.
function ns.Share()
    if not ns.db or ns.paused or not ns.db.sync or not inGroup() then return end
    local s = ns.Status()
    sendAddon(string.format("STATE\t%d\t%d\t%d", s.leftHour, ns.NO_DAY, math.floor(s.wait)), groupChannel())
end

ns.NO_DAY = 99
ns.group = {}
function ns.Receive(prefix, text, sender, now)
    if prefix ~= ns.PREFIX or not ns.db.sync or secret(text) or secret(sender) or type(text) ~= "string" then return end
    now = now or time()
    if not plain(sender) then return end
    local who, me = noRealm(sender), ns.WholeName("player")
    if me and same(who, me) then return end
    local kind, a, _, c = strsplit("\t", text)
    if kind == "RESET" and a then
        a = ns.Skin.Plain(a, 80)
        if a == "" then return end
        ns.Reopen(a)
        say(L.GROUP_RESET:format(who, a))
    elseif kind == "STATE" then
        ns.group[who] = { leftHour = tonumber(a) or 0, wait = tonumber(c) or 0, t = now }
    elseif kind == "HELLO" then
        ns.ShareSoon()
    end
    if ns.Refresh then ns.Refresh() end
end

-- An answer to HELLO: several who join at once (a raid that forms) get one.
function ns.ShareSoon()
    if ns.sharing then return end
    ns.sharing = true
    C_Timer.After(1, function()
        ns.sharing = nil
        if not ns.paused then ns.Share() end
    end)
end

-- Forgets what a player who left the group shared.
function ns.PruneGroup()
    local S = ns.Skin
    for name in pairs(ns.group) do
        if not S.InGroup(name) then ns.group[name] = nil end
    end
end

-- The group for the window: the members who share their counter, the fewest left first
-- ({ name, class, left, wait }), then the ones without the addon ({ name, class, none = true }).
function ns.GroupList(now)
    now = now or time()
    local out, seen = {}, {}
    local function add(name, class)
        local g = ns.group[name]
        seen[name] = true
        -- the roster may know only the first name of who sent it, or the other way round
        for who, told in pairs(ns.group) do
            if not g and not seen[who] and same(who, name) then g = told; seen[who] = true end
        end
        if not g then out[#out + 1] = { name = name, class = class, none = true }; return end
        local wait = math.max(0, g.wait - (now - g.t))
        local left = g.leftHour
        if left == 0 and wait == 0 then left = 1 end
        out[#out + 1] = { name = name, class = class, left = left, wait = wait }
    end
    if inGroup() then
        local raid = IsInRaid and IsInRaid()
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        for i = 1, raid and n or n - 1 do
            local unit = (raid and "raid" or "party") .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                local name = ns.WholeName(unit)
                if name then
                    local _, class = UnitClass(unit)
                    add(name, not secret(class) and class or nil)
                end
            end
        end
    end
    -- A sender the roster did not name (a hidden name) still counts.
    for who in pairs(ns.group) do if not seen[who] then add(who) end end
    table.sort(out, function(x, y)
        if (x.none or false) ~= (y.none or false) then return y.none or false end
        if not x.none and x.left ~= y.left then return x.left < y.left end
        return x.name < y.name
    end)
    return out
end

---- Events --------------------------------------------------------------------------------------

local refusedText
local function patterns()
    refusedText = TRANSFER_ABORT_TOO_MANY_INSTANCES or "You have entered too many instances recently."
end

function ns.System(msg)
    -- System and error lines can be secret values (in a fight, in an instance): leave them alone.
    if type(msg) ~= "string" or secret(msg) then return end
    patterns()
    local name = ns.Skin.FormatMatch(INSTANCE_RESET_SUCCESS or "%s has been reset.", msg)
    if name then
        ns.Reopen(name)
        -- Only who reset sees this line, so the others learn it from us: our own button, and a
        -- leader's reset through the game's menu (the portrait's Reset all instances) too.
        local ours = ns.resetting and time() - ns.resetting < 10
        local leader = UnitIsGroupLeader and UnitIsGroupLeader("player")
        if (ours or leader) and inGroup() then
            if ns.db.tellGroup then ns.Game.Chat(L.RESET_SAY:format(name), groupChannel()) end
            if ns.db.sync then sendAddon("RESET\t" .. name, groupChannel()) end
        end
    end
    if msg == refusedText then ns.Refused() end
end

ns.DEFAULTS = { badgeMode = "HIDDEN", badgeScale = 100, badgeAlpha = 100, warnAt = 1,
                freeAlert = true, sound = true, summary = true, tellGroup = true, sync = true }
-- Settings of older versions that are gone: the limits are not the player's to set, there is no
-- day limit in WoW Forever that anyone confirmed, and an entry counts from the entry.
local GONE = { "dayLimit", "warnDayAt", "fromExit", "confirmed" }
function ns.Defaults()
    ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
    -- Frames on the screen start hidden (owner's decision): a counter shown before is hidden
    -- once; the hub's Unlock mode or the Show choice brings it back. The per-frame lock is gone.
    if not ns.db.hudHidden then
        if ns.db.badgeMode ~= "HIDDEN" then ns.db.badgeWas, ns.db.badgeMode = ns.db.badgeMode, "HIDDEN" end
        ns.db.hudHidden = true
    end
    ns.db.badgeLocked = nil
    -- A limit typed in by hand goes back to 5 once; one the game showed stays.
    if not ns.db.limitFixed then
        if not ns.db.confirmed then ns.db.limit = ns.DEFAULT_LIMIT end
        ns.db.limitFixed = true
    end
    for _, k in ipairs(GONE) do ns.db[k] = nil end
end

-- The counter on or off for the hub's Unlock mode; on brings back the last Show choice.
function ns.BadgeOn() return ns.db ~= nil and ns.db.badgeMode ~= "HIDDEN" end
function ns.SetBadgeOn(on)
    if not ns.db or on == ns.BadgeOn() then return end
    if on then
        ns.db.badgeMode, ns.db.badgeWas = ns.db.badgeWas or "ALWAYS", nil
    else
        ns.db.badgeWas, ns.db.badgeMode = ns.db.badgeMode, "HIDDEN"
    end
    if ns.Refresh then ns.Refresh() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
-- The unit events that show a creature's GUID, only while the copy of a dungeon is not known.
local UNIT_EVENTS = { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_FOCUS_CHANGED" }
function ns.Listen(on)
    for _, e in ipairs(UNIT_EVENTS) do
        if on then f:RegisterEvent(e) else f:UnregisterEvent(e) end
    end
    -- A creature already in sight when we come in shows no event of its own.
    if on and C_Timer and C_Timer.After then
        C_Timer.After(1, function()
            for _, u in ipairs({ "target", "focus", "mouseover", "boss1" }) do
                local ok, guid = pcall(UnitGUID, u)
                if ok and guid and not secret(guid) then ns.SawGUID(guid) end
            end
            if C_NamePlate and C_NamePlate.GetNamePlates then
                for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
                    local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
                    if u then
                        local ok, guid = pcall(UnitGUID, u)
                        if ok and guid and not secret(guid) then ns.SawGUID(guid) end
                    end
                end
            end
        end)
    end
end
f:SetScript("OnEvent", function(self, event, a1, a2, a3, a4, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliInstanceLimitDB) ~= "table" then GulliInstanceLimitDB = {} end
        ns.db = GulliInstanceLimitDB
        local db = ns.db
        if type(db.entries) ~= "table" then db.entries = {} end
        if type(db.open) ~= "table" then db.open = {} end
        ns.Mend()
        -- The old on/off counter switch becomes a mode.
        if db.badgeMode == nil then db.badgeMode = (db.badge == false) and "HIDDEN" or "ALWAYS" end
        db.badge = nil
        ns.Defaults()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX) end
        if ns.SetupBadge then ns.SetupBadge() end
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM",
                             "UI_ERROR_MESSAGE", "GROUP_LEFT", "GROUP_JOINED", "CHAT_MSG_ADDON",
                             "CHAT_MSG_COMBAT_XP_GAIN", "GROUP_ROSTER_UPDATE", "PLAYER_LOGOUT",
                             "ENCOUNTER_END", "PLAYER_DEAD", "CHAT_MSG_LOOT" }) do
            self:RegisterEvent(e)
        end
        ns.lastLeft = ns.Status().left
        ns.Watch()
        return
    end
    if event == "PLAYER_LOGOUT" then
        ns.db.seenAt = time()
        if not ns.paused then ns.Mark() end
        return
    end
    if ns.paused then return end
    if event == "CHAT_MSG_SYSTEM" then
        ns.System(a1)
    elseif event == "UI_ERROR_MESSAGE" then
        ns.System(a2)
    elseif event == "CHAT_MSG_ADDON" then
        -- Only the group shares its counter: anyone can whisper an addon message.
        if a1 == ns.PREFIX and ns.Skin.CommAccept(a2, a3, a4) then ns.Receive(a1, a2, a4) end
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        ns.Killed(a1)
    elseif event == "ENCOUNTER_END" then
        local success = ...  -- the fifth argument
        ns.BossKilled(a1, a2, success)
    elseif event == "PLAYER_DEAD" then
        ns.Died()
    elseif event == "CHAT_MSG_LOOT" then
        ns.Looted(a1)
        return
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "PLAYER_TARGET_CHANGED"
        or event == "UPDATE_MOUSEOVER_UNIT" or event == "PLAYER_FOCUS_CHANGED" then
        local unit = event == "NAME_PLATE_UNIT_ADDED" and a1
            or (event == "PLAYER_TARGET_CHANGED" and "target") or (event == "PLAYER_FOCUS_CHANGED" and "focus") or "mouseover"
        local ok, guid = pcall(UnitGUID, unit)
        if ok and guid and not secret(guid) then ns.SawGUID(guid) end
        return
    elseif event == "GROUP_ROSTER_UPDATE" then
        if not inGroup() then wipe(ns.group) else ns.PruneGroup() end
    elseif event == "GROUP_LEFT" or event == "GROUP_JOINED" then
        ns.Reopen()
        wipe(ns.group)
        if event == "GROUP_JOINED" and ns.db.sync then
            -- a moment later: the event may come before the client counts us as grouped
            C_Timer.After(1, function()
                if ns.paused or not groupChannel() then return end
                sendAddon("HELLO", groupChannel())
                ns.Share()
            end)
        end
    else
        -- a1: a real login, a2: a /reload. Only leaving the game starts a new session for the
        -- hub's card.
        if event == "PLAYER_ENTERING_WORLD"
            and (ns.Skin.NewSession(a1, a2, ns.db.seenAt) or not ns.db.sessionAt) then
            ns.db.sessionAt = time()
        end
        local name, kind, mapID = instanceInfo()
        ns.Entered(name, kind, mapID)
    end
    if ns.Refresh then ns.Refresh() end
end)

-- The hub's session card: the runs of this character since the login. The number of runs with
-- their mean length, a column per run, and the run that still goes on.
ns.SESSION_ICON = "Interface\\Icons\\INV_Misc_Key_03"
function ns.Session(now)
    local db = ns.db
    if not db or not db.sessionAt then return nil end
    now = now or time()
    local runs, bars, rows, sum, done, last, open = 0, {}, {}, 0, 0, nil, nil
    for _, e in ipairs(db.entries) do
        if e.t >= db.sessionAt and ns.Mine(e) then
            runs = runs + 1
            local secs = e.out and (e.secs or 0) or math.max(0, now - e.t)
            bars[#bars + 1] = secs
            rows[#rows + 1] = { e.name or "?", ns.Clock(secs) }
            if e.out then sum, done = sum + secs, done + 1 else open = e end
            last = math.max(last or 0, e.out or now)
        end
    end
    if runs == 0 then return nil end
    local parts = {}
    if done > 0 then parts[#parts + 1] = L.SES_AVG:format(ns.Clock(sum / done)) end
    if open then parts[#parts + 1] = L.SES_NOW:format(open.name or "?", ns.Clock(now - open.t)) end
    return { value = runs, unit = L.SES_DUNGEONS, line = table.concat(parts, ", "), bars = bars, at = last,
             tile = { icon = ns.SESSION_ICON, value = runs, label = L.SES_DUNGEONS },
             tip = { icon = ns.SESSION_ICON, head = L.SES_DUNGEONS, value = runs, rows = rows } }
end

SLASH_GULLIINSTANCELIMIT1 = "/gil"
SLASH_GULLIINSTANCELIMIT2 = "/gulliinstancelimit"
SlashCmdList.GULLIINSTANCELIMIT = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "status" then
        local s = ns.Status()
        say(L.LEFT_HOUR:format(s.leftHour, ns.db.limit) .. ". " ..
            (s.wait > 0 and L.NEXT_FREE:format(ns.Clock(s.wait)) or L.ALL_FREE))
    else
        ns.Toggle()
    end
end

function GulliInstanceLimit_Toggle() ns.Toggle() end

-- For other addons (Farm Tracker's panel and run clock): the hour's count and the entry of the
-- dungeon the player is in. Copies; a new field is optional for readers, a breaking change
-- raises `api`. Nothing before the saved variables are there.
GulliInstanceLimit = {
    api = 1,
    -- { hour, leftHour, left, wait, limit, nextFree }
    Status = function()
        if ns.paused or type(ns.db) ~= "table" or type(ns.db.entries) ~= "table" then return nil end
        local s = ns.Status()
        return { hour = s.hour, leftHour = s.leftHour, left = s.left, wait = s.wait, limit = s.limit,
                 nextFree = s.nextFree }
    end,
    -- { name, map, t } of the entry counted for the dungeon the player is in, nil outside one
    Run = function()
        if ns.paused or type(ns.db) ~= "table" or type(ns.db.entries) ~= "table" then return nil end
        local e = current()
        if type(e) ~= "table" then return nil end
        return { name = e.name, map = e.map, t = e.t }
    end,
}

-- The game icon of each switch the hub shows.
ns.OPT_ICON = {
    freeAlert = "Interface\\Icons\\INV_Misc_Bell_01",
    sync = "Interface\\Icons\\Spell_Holy_PrayerOfSpirit",
}

local function option(key, label)
    return { label = label, icon = ns.OPT_ICON[key], get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) if ns.db then ns.db[key] = on and true or false end end }
end

-- The hub's switch: a paused module counts nothing, tells nobody and shows no counter. Back on, it
-- looks at once where the player is.
function ns.Pause(on)
    on = on and true or false
    if on == (ns.paused or false) then return end
    if on and ns.db then ns.Mark() end
    ns.paused = on
    if ns.db then
        if on then
            ns.inside, ns.pending, ns.back = nil, nil, nil
            ns.Listen(false)
        else
            ns.lastLeft = ns.Status().left
            ns.Entered(instanceInfo())
        end
    end
    if ns.Refresh then ns.Refresh() end
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliInstanceLimitDB", keys = ns.DEFAULTS } } end,
        key = "InstanceLimit",
        icon = "Interface\\AddOns\\Gulli-InstanceLimit\\icon",
        slash = "/gil",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = { option("freeAlert", ns.L.OPT_FREE), option("sync", ns.L.OPT_SYNC) },
        -- The hub's home page: entries left, or when the next one frees.
        summary = function()
            if not ns.db or ns.paused then return nil end
            local s = ns.Status()
            -- the third value is for the hub's tile: a pip per entry of the hour, red when none is left
            if s.left == 0 then
                return L.SUM_WAIT:format(ns.Clock(s.wait)), "Interface\\Icons\\Spell_Nature_TimeStop", { tone = "bad" }
            end
            return L.SUM_LEFT:format(s.leftHour, ns.db.limit), "Interface\\Icons\\INV_Misc_PocketWatch_01",
                { pips = { s.leftHour, ns.db.limit }, tone = s.leftHour <= 1 and "warn" or "good" }
        end,
        session = function() return ns.Session() end,
        move = function(on) if ns.MoveBadge then ns.MoveBadge(on) end end,
        frames = { { key = "badge", label = ns.L.TITLE, icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
                     get = function() return ns.BadgeOn() end, set = function(v) ns.SetBadgeOn(v) end,
                     frame = function() return ns.BadgeFrame and ns.BadgeFrame() end } },
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.ResetSettings() end,
    })
end
