-- Track.lua: what the player has up, told by the player's own casts and swings and counted by our own clock.
-- In a fight the game hides auras, cooldown numbers and power (seen on a real client, 2026-12-31), so nothing here
-- asks the game: the adapter feeds events in, the rules read the answers. No game call, no frame.
-- Taken from HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

R.CLASSES = R.CLASSES or {}
-- A class: { timers = { key -> timer }, trees = { list of trees }, OnCast =, OnSwing = } (README.md has the format)
function R.Class(class, def)
    def.class = class
    R.CLASSES[class] = def
end

local T = { ALL = "?" }
R.Track = T
local st
-- Everything forgotten: a login, a death, another class table
function T.Reset()
    st = { self = {}, target = {}, cd = {}, mem = {}, last = {}, who = nil, class = st and st.class }
    T.state = st
end
T.Reset()
function T.Use(class) T.Reset() st.class = R.CLASSES[class] end

-- Spell names -> keys, so a rank the lists lack is still known. name(id) gives a readable name or nil.
local byName = {}
function R.LearnNames(name)
    byName = {}
    for key, ids in pairs(R.RANKS) do
        local text = name(ids[1])
        if type(text) == "string" and text ~= "" then
            byName[text] = byName[text] or {}
            table.insert(byName[text], key)
        end
    end
    for _, keys in pairs(byName) do table.sort(keys) end
    return byName
end
function R.KeysFor(id, name) return R.KeysOf(id) or (name and byName[name]) or nil end

local function timer(key) return st.class and st.class.timers and st.class.timers[key] end
T.Timer = timer

-- Which enemy the target is: any value that stays the same for one enemy, or nil when the game does not tell
-- (then what was put on the enemy before is forgotten, since nobody knows whether it is the same one).
function T.Target(who)
    if who == nil then st.target[T.ALL] = nil end
    st.who = who
end
local function side(t, make)
    if t.on ~= "target" then return st.self end
    local who = st.who == nil and T.ALL or st.who
    if make and not st.target[who] then st.target[who] = {} end
    return st.target[who]
end

local function long(t, points, rank)
    local d = t.dur
    if type(d) == "table" then d = d[rank or #d] or d[#d] end
    if t.perPoint then d = (d or 0) + t.perPoint * (points or 5) end
    return d
end
-- Starts a timer. opts: points (combo points spent), rank, left (a time the game told), stacks
function T.Start(key, now, opts)
    local t = timer(key)
    if not t then return nil end
    opts = opts or {}
    local to = side(t, true)
    local was = to[key]
    local total = opts.left or long(t, opts.points, opts.rank)
    if not total then return nil end
    local e = { at = now, ends = now + total, total = math.max(total, opts.total or 0) }
    if t.stack then
        local before = was and was.ends > now and was.stacks or 0
        e.stacks = opts.stacks or math.min(t.stack, before + 1)
        -- Some stacks run from the first one on (Arcane Blast): the end does not move.
        if t.fromFirst and before > 0 and not opts.left then e.at, e.ends, e.total = was.at, was.ends, was.total end
    elseif t.charges then
        e.stacks = opts.stacks or t.charges
    end
    to[key] = e
    return e
end
function T.Stop(key)
    local t = timer(key)
    local to = t and side(t)
    if to then to[key] = nil end
end
-- One charge used (a block under Holy Shield, a hit of Reckless Swings)
function T.Spend(key, now)
    local t = timer(key)
    local e = t and side(t) and side(t)[key]
    if not e or e.ends <= now or not e.stacks then return false end
    e.stacks = e.stacks - 1
    if e.stacks <= 0 then T.Stop(key) end
    return true
end
local function live(key, now)
    local t = timer(key)
    local to = t and side(t)
    local e = to and to[key]
    if not e then return nil end
    if e.ends <= now then to[key] = nil return nil end
    return e
end
function T.Left(key, now) local e = live(key, now) return e and e.ends - now or 0, e and e.total end
function T.Stacks(key, now) local e = live(key, now) return e and (e.stacks or 1) or 0 end

-- Cooldowns by our own clock, for where the game's own answer cannot be had. cut(key) = seconds a talent takes off.
function T.Cooling(key, now)
    local ends = st.cd[key]
    local t = timer(key)
    if t and t.share and st.cd["+" .. t.share] then ends = math.max(ends or 0, st.cd["+" .. t.share]) end
    if ends and ends > now then return ends - now end
    return 0
end
function T.ResetCooldown(key) st.cd[key] = nil end

-- The player's own cast went through (UNIT_SPELLCAST_SUCCEEDED). Returns the keys it was.
function T.Cast(id, now, opts)
    opts = opts or {}
    local keys = R.KeysFor(id, opts.name)
    if not keys then return nil end
    for i = 1, #keys do
        local key = keys[i]
        local t = timer(key)
        st.last[key] = now
        if t then
            local cd = t.cd
            if cd then
                if opts.cut then cd = cd - (opts.cut(key) or 0) end
                st.cd[key] = now + cd
                if t.share then st.cd["+" .. t.share] = now + cd end
            end
            if t.dur or t.perPoint then T.Start(key, now, opts) end
            for _, other in ipairs(t.starts or {}) do T.Start(other, now, opts) end
            for _, other in ipairs(t.stops or {}) do T.Stop(other) end
            for _, other in ipairs(t.resets or {}) do T.ResetCooldown(other) end
        end
    end
    local class = st.class
    if class and class.OnCast then class.OnCast(T, keys, now, opts) end
    return keys
end
function T.Last(key) return st.last[key] end
function T.Swing(kind, now)
    if st.class and st.class.OnSwing then st.class.OnSwing(T, kind, now) end
end
-- The player blocked a blow (UNIT_COMBAT on the player, action BLOCK; it comes .2 to .9 s late)
function T.Block(now)
    if st.class and st.class.OnBlock then st.class.OnBlock(T, now) end
end

-- What the game itself said about an aura while it may be read (out of a fight). left nil: the aura is not there.
-- `sure` false (a hidden or failed answer) changes nothing.
function T.Aura(key, now, sure, left, total, stacks)
    if not sure or not timer(key) then return end
    if not left then return T.Stop(key) end
    T.Start(key, now, { left = left, total = total, stacks = stacks })
end
-- After a fight: the enemies nobody has anything on any more
function T.Prune(now)
    for who, list in pairs(st.target) do
        for key, e in pairs(list) do if e.ends <= now then list[key] = nil end end
        if next(list) == nil then st.target[who] = nil end
    end
end
function T.Dead() T.Reset() end
-- A place to keep what a class rule itself has to remember
function T.Mem() return st.mem end
