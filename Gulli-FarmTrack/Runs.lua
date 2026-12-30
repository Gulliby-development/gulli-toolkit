-- What a run was like: alone or in a group, which buffs were on, and how it went against the
-- usual one. While a run goes on (or a way is recorded, Routes.lua) the character is looked at
-- every ns.LOOK seconds; nothing ticks at any other time. Kept per place and kind in
-- GulliFarmTrackDB.life[<character>].zones[<place>].by.s (alone) and .g (group):
-- { runs, sec, copper, best, bestAt, log = { { at, sec, copper, safe, b }, ... } }, newest first.
-- Adapted from Murgold, MIT License, Copyright (c) 2026 bedhev-spec; the notice is in Ledger.lua.

local _, ns = ...

ns.LOOK = 3 -- seconds between two looks
ns.RUN_LOG = 20 -- runs kept by place and kind
ns.USUAL_MIN = 3 -- runs before "usual" means anything
ns.SAME = 0.05 -- a difference below this share is none
ns.BUFFS_MAX = 20 -- buffs kept of a run

local secret = ns.Game.Secret
local function plainNum(v) return not secret(v) and type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function num(v) return plainNum(v) and v or 0 end
local function mono() return GetTime and GetTime() or time() end
local function round(v) return math.floor(v + 0.5) end

function ns.InGroup()
    if type(IsInGroup) ~= "function" then return false end
    local ok, v = pcall(IsInGroup)
    return ok and not secret(v) and v and true or false
end

-- The buffs on the character -------------------------------------------------------------------

-- Tracking, eating marks of the class and the ghost: on nearly always, and no help in a fight.
local SKIP = {}
for _, id in ipairs({ 2383, 2580, 2481, 1494, 19878, 19879, 19880, 19882, 19883, 19884, 19885, 5225, 5500, 5502,
                      8326, 20584 }) do SKIP[id] = true end

local function isMount(id)
    local f = C_MountJournal and C_MountJournal.GetMountFromSpell
    if not f then return false end
    local ok, m = pcall(f, id)
    return ok and not secret(m) and m ~= nil
end

-- spell id -> { from = when it began, till = when it ends }, or nil when the game hides one:
-- half a list would say a buff went that is still there.
local function readBuffs(now)
    local f = C_UnitAuras and C_UnitAuras.GetBuffDataByIndex
    if not f then return nil end
    local on = {}
    for i = 1, 60 do
        local ok, a = pcall(f, "player", i)
        if not ok or secret(a) then return nil end
        if a == nil then break end
        if type(a) ~= "table" then return nil end
        local id, dur, till = a.spellId, a.duration, a.expirationTime
        if secret(id) or secret(dur) or secret(till) then return nil end
        dur, till = num(dur), num(till)
        if type(id) == "number" and not SKIP[id] and (dur <= 0 or dur >= 60) and not isMount(id) then
            on[id] = { from = dur > 0 and till - dur or now, till = dur > 0 and till or math.huge }
        end
    end
    return on
end

local last -- { run, at, on }: the last look that could read the buffs

-- One look at the buffs. A look the game hides changes nothing: the next one that can be read
-- covers the time between.
local function lookBuffs(run, now)
    local on = readBuffs(now)
    if not on then return end
    if last and last.run == run and now >= last.at then
        local look = run.look
        local function add(id, d) if d > 0 then look.buffs[id] = num(look.buffs[id]) + d end end
        look.seen = num(look.seen) + now - last.at
        for id, b in pairs(on) do
            local was = last.on[id]
            if was and was.till >= math.min(b.from, now) then add(id, now - last.at) -- there all the time, or renewed
            else
                if was then add(id, was.till - last.at) end
                add(id, now - math.max(last.at, math.min(b.from, now)))
            end
        end
        for id, was in pairs(last.on) do
            if not on[id] then add(id, math.min(was.till, now) - last.at) end
        end
    end
    last = { run = run, at = now, on = on }
end

-- The looks -------------------------------------------------------------------------------------

-- The run the player is in now, its clock going.
local function liveRun()
    local r = ns.s and ns.s.run
    return type(r) == "table" and not r.leftAt and r.resumedAt and not ns.s.paused and r or nil
end

local function lookRun(run, now)
    if type(run.look) ~= "table" then run.look = {} end
    local look = run.look
    if type(look.buffs) ~= "table" then look.buffs = {} end
    if ns.lookAt then
        local d = math.min(math.max(0, now - ns.lookAt), ns.LOOK * 2)
        look.sec = num(look.sec) + d
        if ns.InGroup() then look.group = num(look.group) + d end
    end
    lookBuffs(run, now)
end

local ticker

local function wanted() return liveRun() ~= nil or (ns.WayWanted and ns.WayWanted() or false) end

function ns.Look()
    local now = mono()
    local run = liveRun()
    if run then lookRun(run, now) else last = nil end
    if ns.WayWanted and ns.WayWanted() then ns.LookWay(ns.lookAt and math.min(now - ns.lookAt, ns.LOOK * 2) or 0) end
    ns.lookAt = now
end

-- Starts the looks when there is something to look at; they stop by themselves.
function ns.LookOn()
    if ticker or not wanted() or not (C_Timer and C_Timer.NewTicker) then return end
    ns.lookAt = nil
    ns.Look()
    ticker = C_Timer.NewTicker(ns.LOOK, function(self)
        if wanted() then return ns.Look() end
        ticker, last, ns.lookAt = nil, nil, nil
        self = self or {}
        if self.Cancel then self:Cancel() end
    end)
end

-- A finished run --------------------------------------------------------------------------------

-- Was the run done in a group? By most of its time, else by now.
local function grouped(run)
    local look = type(run.look) == "table" and run.look or {}
    if num(look.sec) > 0 then return num(look.group) * 2 >= look.sec end
    return ns.InGroup()
end

-- "id,id" of the buffs that were on for half of the run or longer; nil when less than half of
-- the run could be read.
local function runBuffs(run, duration)
    local look = type(run.look) == "table" and run.look or {}
    if num(look.seen) * 2 < duration or type(look.buffs) ~= "table" then return nil end
    local ids = {}
    for id, sec in pairs(look.buffs) do
        if type(id) == "number" and num(sec) * 2 >= look.seen then ids[#ids + 1] = id end
    end
    table.sort(ids, function(a, b)
        if look.buffs[a] ~= look.buffs[b] then return look.buffs[a] > look.buffs[b] end
        return a < b
    end)
    local cut = #ids > ns.BUFFS_MAX
    for i = #ids, ns.BUFFS_MAX + 1, -1 do ids[i] = nil end
    return table.concat(ids, ",") .. (cut and "+" or "")
end

local function median(list, key)
    local v = {}
    for i, r in ipairs(list) do v[i] = num(r[key]) end
    table.sort(v)
    local mid = math.floor((#v + 1) / 2)
    return #v % 2 == 1 and v[mid] or round((v[mid] + v[mid + 1]) / 2)
end

-- The usual run of a log: { n, sec, copper, hour }, or nil below USUAL_MIN runs.
function ns.Usual(log)
    if type(log) ~= "table" or #log < ns.USUAL_MIN then return nil end
    local u = { n = #log, sec = median(log, "sec"), copper = median(log, "copper") }
    u.hour = u.sec > 0 and round(u.copper * 3600 / u.sec) or 0
    return u
end

-- by how much `v` is over `was`, as a share; 0 when it is as good as the same.
local function against(v, was)
    if was <= 0 then return nil end
    local d = (v - was) / was
    return math.abs(d) < ns.SAME and 0 or d
end

-- The kinds of a place ("s", "g"), made sure for writing.
local function kindOf(z, k)
    if type(z.by) ~= "table" then z.by = {} end
    local b = z.by[k]
    if type(b) ~= "table" then b = {}; z.by[k] = b end
    if type(b.log) ~= "table" then b.log = {} end
    return b
end

-- The best time of a save from before the kinds were kept apart; once either kind has a run it
-- could be the other one's.
local function oldBest(z)
    for _, b in pairs(type(z.by) == "table" and z.by or {}) do
        if type(b) == "table" and num(b.runs) > 0 then return nil end
    end
    return tonumber(z.best)
end

-- A run that counted joins its place's kind. Returns the result of the run for the card.
function ns.KeepRun(z, run, duration, copper, confirmed, at)
    local group = grouped(run)
    local b = kindOf(z, group and "g" or "s")
    local usual = ns.Usual(b.log)
    local best = plainNum(b.best) and b.best or oldBest(z)
    local hour = duration > 0 and round(copper * 3600 / duration) or 0
    local res = { key = run.key, name = run.name, group = group, sec = duration, copper = copper, hour = hour,
                  runs = num(b.runs) + 1, record = best ~= nil and duration < best, usual = usual, at = at }
    if usual then
        res.dSec, res.dCopper, res.dHour = against(duration, usual.sec), against(copper, usual.copper), against(hour, usual.hour)
    end
    b.runs, b.sec, b.copper = res.runs, num(b.sec) + duration, num(b.copper) + copper
    if not plainNum(b.best) or duration < b.best then b.best, b.bestAt = duration, at end
    table.insert(b.log, 1, { at = at, sec = duration, copper = copper, safe = confirmed, b = runBuffs(run, duration) })
    for i = #b.log, ns.RUN_LOG + 1, -1 do b.log[i] = nil end
    return res
end

-- What the place keeps for the kind of the run that goes on: the best time to beat.
function ns.KindBest(z, run)
    if type(z) ~= "table" then return nil, grouped(run) end
    local group = grouped(run)
    local b = type(z.by) == "table" and z.by[group and "g" or "s"]
    if type(b) == "table" and plainNum(b.best) then return b.best, group end
    return oldBest(z), group
end

-- The views -------------------------------------------------------------------------------------

-- Adds the kinds of a saved place to a row of ns.Places.
function ns.MergeKinds(o, z)
    for _, k in ipairs({ "s", "g" }) do
        local b = type(z.by) == "table" and z.by[k]
        if type(b) == "table" and num(b.runs) > 0 then
            o.kinds = o.kinds or {}
            local r = o.kinds[k] or { runs = 0, sec = 0, copper = 0, log = {} }
            o.kinds[k] = r
            r.runs, r.sec, r.copper = r.runs + num(b.runs), r.sec + num(b.sec), r.copper + num(b.copper)
            if plainNum(b.best) and (not r.best or b.best < r.best) then r.best, r.bestAt = b.best, b.bestAt end
            for _, e in ipairs(type(b.log) == "table" and b.log or {}) do
                if type(e) == "table" and num(e.sec) > 0 then r.log[#r.log + 1] = e end
            end
        end
    end
end

-- The numbers of each kind once every character's are together.
function ns.FinishKinds(o)
    for _, r in pairs(o.kinds or {}) do
        table.sort(r.log, function(a, b) return num(a.at) > num(b.at) end)
        for i = #r.log, ns.RUN_LOG + 1, -1 do r.log[i] = nil end
        r.usual = ns.Usual(r.log)
        r.avgSec = round(r.sec / r.runs)
        r.hour = r.sec > 0 and round(r.copper * 3600 / math.max(60, r.sec)) or 0
    end
end

-- Which kind pays more an hour, and by how much: "s"/"g"/"same", share. nil until both have
-- enough runs.
function ns.BetterKind(kinds)
    local s, g = kinds and kinds.s, kinds and kinds.g
    if not (s and g) or s.runs < ns.USUAL_MIN or g.runs < ns.USUAL_MIN or s.hour <= 0 or g.hour <= 0 then return nil end
    local hi, lo = math.max(s.hour, g.hour), math.min(s.hour, g.hour)
    local d = (hi - lo) / lo
    if d < ns.SAME then return "same", 0 end
    return s.hour > g.hour and "s" or "g", d
end

-- Do buffs help? For each buff the mean time of the runs with it and without it, the biggest
-- help first: { id, with, without, d (seconds, below 0 is faster), n, m }. The second value is
-- how many buffs still wait for runs.
function ns.BuffEffect(log)
    local with, runs = {}, {}
    for _, e in ipairs(log or {}) do
        if type(e.b) == "string" then
            local set = {}
            for id in e.b:gmatch("%d+") do set[tonumber(id)] = true; with[tonumber(id)] = true end
            runs[#runs + 1] = { sec = num(e.sec), set = set, cut = e.b:find("+", 1, true) ~= nil }
        end
    end
    local list, wait = {}, 0
    for id in pairs(with) do
        local a, b, n, m = 0, 0, 0, 0
        for _, r in ipairs(runs) do
            if r.set[id] then a, n = a + r.sec, n + 1
            elseif not r.cut then b, m = b + r.sec, m + 1 end
        end
        if n >= ns.USUAL_MIN and m >= ns.USUAL_MIN then
            local w, o = round(a / n), round(b / m)
            local d = w - o
            if o <= 0 or math.abs(d) / o < ns.SAME then d = 0 end
            list[#list + 1] = { id = id, with = w, without = o, d = d, n = n, m = m }
        else wait = wait + 1 end
    end
    table.sort(list, function(x, y) if x.d ~= y.d then return x.d < y.d end return x.id < y.id end)
    return list, wait
end

function ns.BuffName(id)
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
    local name, icon
    if type(info) == "table" then name, icon = info.name, info.iconID end
    if not name and GetSpellInfo then
        local n, _, i = GetSpellInfo(id)
        name, icon = n, i
    end
    return name or "...", icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
