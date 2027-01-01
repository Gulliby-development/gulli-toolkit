-- The money side of a farm: the pause (by hand, away, resting), the place farmed (a dungeon or a
-- zone) with its time and loot, dungeon runs with their time and worth, repairs and consumables,
-- and what all of it brings an hour. The numbers by place are kept for good, per character, in
-- GulliFarmTrackDB.life. Plain rules: UI.lua only draws ns.PanelView and ns.Places.
--
-- The pause and its automatic reasons, the farm zone, the run clock with its best time, the
-- typical run as a median of the last runs, the numbers by place, the repair and consumable
-- costs, the valuable drop and the slow seller rule are taken from HIVE Farm 1.1.4:
--
--   MIT License
--
--   Copyright (c) 2026 HIVE Guild
--
--   Permission is hereby granted, free of charge, to any person obtaining a copy
--   of this software and associated documentation files (the "Software"), to deal
--   in the Software without restriction, including without limitation the rights
--   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
--   copies of the Software, and to permit persons to whom the Software is
--   furnished to do so, subject to the following conditions:
--
--   The above copyright notice and this permission notice shall be included in all
--   copies or substantial portions of the Software.
--
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
--   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
--   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
--   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
--   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
--   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
--   SOFTWARE.

local _, ns = ...
local L = ns.L

ns.RUN_MIN = 30 -- a run shorter than this is a look inside, not a run
ns.RUN_BACK = 600 -- seconds a run waits for the player to come back in
ns.SAMPLE = 5 -- the last runs of a place the typical run is taken from
ns.SLOW_DAYS = 2 -- an auction price older than this is a slow seller's
ns.MIN_PROFIT = 5 -- percent a disenchant must bring over the vendor
ns.REPAIR_WAIT = 3 -- seconds a spend at a vendor waits for the durability to tell a repair

-- How an item was judged (ns.ItemValue) -> its worth is safe income; the rest is an estimate.
ns.SAFE_HOW = { vendor = true, noprice = true, slow = true, forced = true, quest = true }

local CONSUMABLE_CLASS = { [0] = true, [5] = true, [6] = true }

local secret = ns.Game.Secret
local function plainNum(v) return not secret(v) and type(v) == "number" end
local function plainStr(v) return not secret(v) and type(v) == "string" end
local function num(v) return tonumber(v) or 0 end
local function mono() return GetTime and GetTime() or time() end

-- What was read about the session's worth is kept until something changes it.
function ns.Dirty()
    ns.sums = nil
end

-- The pause -------------------------------------------------------------------------------------

local function isPlayerAFK()
    if type(UnitIsAFK) ~= "function" then return false end
    local ok, v = pcall(UnitIsAFK, "player")
    if not ok or secret(v) then return false end
    if type(v) == "boolean" then return v end
    if type(v) == "number" then return v ~= 0 end
    return false
end

local function isPlayerResting()
    if type(IsResting) ~= "function" then return false end
    local ok, v = pcall(IsResting)
    if not ok or secret(v) then return false end
    if type(v) == "boolean" then return v end
    if type(v) == "number" then return v ~= 0 end
    return false
end

local function isPlayerDeadOrGhost()
    if type(UnitIsDeadOrGhost) ~= "function" then return false end
    local ok, v = pcall(UnitIsDeadOrGhost, "player")
    return ok and not secret(v) and v == true
end

-- true inside a dungeon or raid, false outside, nil when the game does not tell.
local function isInFarmInstance()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or secret(inside) or secret(kind) then return nil end
    return inside == true and (kind == "party" or kind == "raid")
end

local function zoneText()
    local z
    if type(GetRealZoneText) == "function" then
        local ok, v = pcall(GetRealZoneText)
        if ok and plainStr(v) and v ~= "" then z = v end
    end
    if not z and type(GetZoneText) == "function" then
        local ok, v = pcall(GetZoneText)
        if ok and plainStr(v) and v ~= "" then z = v end
    end
    return z
end

local CAPITAL_CITIES = {
    ["orgrimmar"] = true,
    ["stormwind city"] = true,
    ["sturmwind"] = true,
    ["ironforge"] = true,
    ["eisenschmiede"] = true,
    ["darnassus"] = true,
    ["undercity"] = true,
    ["unterstadt"] = true,
    ["thunder bluff"] = true,
    ["donnerfels"] = true,
}

local lastCityRaw, lastCityResult
local function isCapitalCityZone(inFarm)
    if inFarm == nil then inFarm = isInFarmInstance() end
    if inFarm ~= false then return false end
    local z = zoneText()
    if not z then return false end
    if z == lastCityRaw then return lastCityResult end
    local trimmed = z:match("^%s*(.-)%s*$")
    local res = false
    if trimmed and trimmed ~= "" then res = CAPITAL_CITIES[ns.Game.Fold(trimmed)] == true end
    lastCityRaw, lastCityResult = z, res
    return res
end

local function isPlayerInCityOrResting(inFarm)
    return isPlayerResting() or isCapitalCityZone(inFarm)
end

-- nil while the session counts, else why it does not: "manual", "afk" or "resting".
function ns.Paused()
    return ns.s and ns.s.paused or nil
end

local function stopRunClock(r, t)
    if r and r.resumedAt then
        r.elapsed = (r.elapsed or 0) + math.max(0, t - r.resumedAt)
        r.resumedAt = nil
    end
end

-- Stops the clock. Without a reason it is the player's own pause, which nothing but the player
-- ends; "afk" and "resting" never replace it.
function ns.Pause(reason, t)
    local s = ns.s
    if not s then return end
    t = t or time()
    if reason and s.paused == "manual" then return end
    if not s.paused then
        ns.Touch(t)
        stopRunClock(s.run, t)
    end
    s.paused = reason or "manual"
    ns.Dirty()
end

function ns.Continue(t)
    local s = ns.s
    if not (s and s.paused) then return end
    t = t or time()
    s.paused = nil
    s.lastActive = t
    local r = s.run
    if r and not r.leftAt and not r.resumedAt then r.resumedAt = t end
    ns.LookOn()
    ns.Dirty()
end

function ns.TogglePause(t)
    if ns.Paused() then ns.Continue(t) else ns.Pause(nil, t) end
    if ns.Refresh then ns.Refresh() end
end

-- Away or in a city or an inn: the clock waits and goes on by itself. true when it changed.
function ns.CheckIdle(t)
    local s = ns.s
    if not s then return false end
    t = t or time()
    local resting = isPlayerInCityOrResting()
    if resting then ns.RunOutside(t) end
    local auto = s.paused == "afk" or s.paused == "resting"
    if not (ns.db and ns.db.autoPause) then
        if auto then ns.Continue(t) return true end
        return false
    end
    local reason = isPlayerAFK() and "afk" or (resting and "resting" or nil)
    if reason then
        if not s.paused then
            ns.Pause(reason, t)
            return true
        elseif auto and s.paused ~= reason then
            s.paused = reason
            return true
        end
    elseif auto then
        ns.Continue(t)
        return true
    end
    return false
end

-- May a gain count now? A pause by hand takes nothing. Loot while away means the player is
-- back; while resting (a sale in town) it counts and the clock still waits.
function ns.GainAllowed(t)
    local s = ns.s
    if not s.paused then return true end
    if s.paused == "manual" then return false end
    if s.paused == "afk" then ns.Continue(t) end
    return true
end

-- The place farmed ------------------------------------------------------------------------------

-- The key, name and kind of where the player farms: "inst:<id>" in a dungeon or raid, else
-- "world:<zone>"; nil when the game names no place.
function ns.FarmZone()
    if isInFarmInstance() then
        local instName, instID
        if type(GetInstanceInfo) == "function" then
            local okG, n, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
            if okG then
                if plainStr(n) and n ~= "" then instName = n end
                if plainNum(id) and id > 0 then instID = id end
            end
        end
        if instID then return "inst:" .. instID, instName or L.PLACE_INSTANCE, true end
    end
    local zName = zoneText()
    if not zName then return nil end
    return "world:" .. zName, zName, false
end

local function sessionZone(s, zk, name, inst)
    if type(s.zones) ~= "table" then s.zones = {} end
    local z = s.zones[zk]
    if type(z) ~= "table" then
        z = { name = name or zk, inst = inst and true or nil, sec = 0, money = 0, items = {} }
        s.zones[zk] = z
    elseif name and name ~= "" then
        z.name = name
        if inst then z.inst = true end
    end
    if type(z.items) ~= "table" then z.items = {} end
    z.sec, z.money = num(z.sec), num(z.money)
    return z
end

local function activeZone(s)
    local z = s.zone and type(s.zones) == "table" and s.zones[s.zone]
    return type(z) == "table" and z or nil
end

-- Core's clock moved on by d seconds of play: they belong to the place the player is in.
function ns.OnPlayed(s, d)
    local z = activeZone(s)
    if z then z.sec = num(z.sec) + d end
end

-- The player may have changed place: the time so far goes to the place left, and a dungeon run
-- starts, goes on or ends.
function ns.CheckZone(t)
    local s = ns.s
    if not s then return end
    t = t or time()
    local zk, name, inst = ns.FarmZone()
    if zk ~= s.zone then
        ns.Touch(t)
        s.zone = zk
    end
    if zk then sessionZone(s, zk, name, inst) end
    ns.WayZone()
    ns.CheckRun(t, zk, name, inst)
    ns.LookOn()
    ns.Dirty()
end

-- Per character, for good -----------------------------------------------------------------------

function ns.CharKey()
    if ns.char then return ns.char.key, ns.char end
    local c = ns.Skin and ns.Skin.Char and ns.db and ns.Skin.Char(ns.db)
    if not (c and c.id) then return nil end -- the game gives the GUID a moment after the load
    ns.char = c
    return c.key, c
end

local function life(create)
    local key, c = ns.CharKey()
    local db = ns.db
    if not (key and db) then return nil end
    if type(db.life) ~= "table" then
        if not create then return nil end
        db.life = {}
    end
    local lt = db.life[key]
    if type(lt) ~= "table" then
        if not create then return nil end
        lt = {}
        db.life[key] = lt
    end
    if type(lt.zones) ~= "table" then lt.zones = {} end
    if create then lt.name, lt.class = c.full or c.name, c.class end
    return lt
end

local function lifeZone(lt, zk, name, inst)
    local z = lt.zones[zk]
    if type(z) ~= "table" then
        z = { raw = 0, vendor = 0, est = 0, runs = 0, sec = 0, runSec = 0 }
        lt.zones[zk] = z
    end
    if name and name ~= "" then z.name = name end
    if inst then z.inst = true end
    return z
end

-- The items of a place or a run at their worth: the safe part, the estimate, and how many the
-- client does not know yet.
local function itemsWorth(items, enchanter)
    local safe, est, unknown = 0, 0, 0
    for id, n in pairs(items or {}) do
        local v, how = ns.ItemValue(id, enchanter)
        if not v then unknown = unknown + 1
        elseif ns.SAFE_HOW[how] then safe = safe + v * n
        else est = est + v * n end
    end
    return safe, est, unknown
end

-- Before the player leaves the game: the worth of each place while the client still knows the
-- items, for the commit at the next login.
function ns.Snapshot()
    local s = ns.s
    if not (s and type(s.zones) == "table") then return end
    local enchanter = ns.CanDisenchant()
    for _, z in pairs(s.zones) do
        if type(z) == "table" then
            local safe, est, unknown = itemsWorth(z.items, enchanter)
            if unknown == 0 then z.snap = { safe, est } end
        end
    end
end

-- The session ends: what it farmed joins the numbers by place.
function ns.CommitSession(t)
    local s = ns.s
    if not s then return end
    ns.FinishRun(t, true)
    ns.EndWay()
    local lt = life(true)
    if not lt then return end
    local enchanter = ns.CanDisenchant()
    for zk, z in pairs(type(s.zones) == "table" and s.zones or {}) do
        if type(z) == "table" then
            local vendor, est, unknown = itemsWorth(z.items, enchanter)
            if unknown > 0 and type(z.snap) == "table" then vendor, est = num(z.snap[1]), num(z.snap[2]) end
            local sec, raw = num(z.sec), num(z.money)
            if sec > 0 or raw > 0 or vendor + est > 0 then
                local lz = lifeZone(lt, zk, z.name, z.inst)
                lz.raw, lz.vendor, lz.est = num(lz.raw) + raw, num(lz.vendor) + vendor, num(lz.est) + est
                lz.sec = num(lz.sec) + sec
            end
        end
    end
    lt.sec = num(lt.sec) + num(s.active)
    lt.repair = num(lt.repair) + num(s.repair)
    lt.consumable = num(lt.consumable) + num(s.consumable)
    s.zones, s.zone = nil, nil -- a second commit adds nothing
end

-- Dungeon runs ----------------------------------------------------------------------------------

local function median(values)
    table.sort(values)
    local mid = math.floor((#values + 1) / 2)
    if #values % 2 == 1 then return values[mid] end
    return math.floor((values[mid] + values[mid + 1]) / 2 + 0.5)
end

-- Store only the time, the length and two amounts for each of the last runs of a place. A
-- different farm must not push them out of the window.
local function recordSample(zone, at, copper, confirmed, sec)
    local list = zone.samples
    if type(list) ~= "table" then list = {}; zone.samples = list end
    local pos = 1
    while list[pos] and num(list[pos].at) > at do pos = pos + 1 end
    if pos > ns.SAMPLE then return end
    table.insert(list, pos, { at = at, copper = copper, confirmed = confirmed, sec = sec })
    if #list > ns.SAMPLE then list[#list] = nil end
end

-- The typical run of a list of samples: { n, typical, confirmed, sec, low, high }; the amounts
-- only from three runs on, since one expensive drop must not decide what a normal trip pays.
function ns.Typical(list)
    if type(list) ~= "table" or #list == 0 then return nil end
    local row = { n = #list }
    if row.n >= 3 then
        local values, safe, secs = {}, {}, {}
        for i, sample in ipairs(list) do
            values[i], safe[i], secs[i] = num(sample.copper), num(sample.confirmed), num(sample.sec)
        end
        row.typical, row.confirmed, row.sec = median(values), median(safe), median(secs)
        row.low, row.high = values[1], values[row.n]
    end
    return row
end

local function addMeasuredRun(z, duration, copper, confirmed, at)
    recordSample(z, at, copper, confirmed, duration)
    z.measuredRuns = num(z.measuredRuns) + 1
    z.measuredSec = num(z.measuredSec) + duration
    z.measuredCopper = num(z.measuredCopper) + copper
end

-- The entry Instance Limit counts for the dungeon the player is in (its time), and whether
-- Instance Limit answers at all. One entry is one run, also after a walk out and back in.
local function limitRun()
    local G = GulliInstanceLimit
    if type(G) ~= "table" or type(G.Run) ~= "function" then return nil, false end
    local ok, r = pcall(G.Run)
    if not ok then return nil, false end
    if type(r) == "table" and plainNum(r.t) then return r.t, true end
    return nil, true
end

local function runWorth(r)
    local safe, est = itemsWorth(r.items, ns.CanDisenchant())
    local confirmed = num(r.money) + safe
    return confirmed + est, confirmed
end

local function startRun(s, zk, name, t, entry)
    s.run = { key = zk, name = name or L.PLACE_INSTANCE, il = entry, elapsed = 0,
              resumedAt = (not s.paused) and t or nil, items = {}, money = 0 }
end

-- Ends the run: a run with loot of RUN_MIN seconds or more joins its place's runs. true when
-- it counted. `quiet`: the session ends with it, so no card tells the result.
function ns.FinishRun(t, quiet)
    local s = ns.s
    local run = s and s.run
    if type(run) ~= "table" then return false end
    t = t or time()
    local live = (run.resumedAt and t >= run.resumedAt) and (t - run.resumedAt) or 0
    local duration = math.floor(num(run.elapsed) + live + 0.5)
    s.run = nil
    ns.Dirty()
    local hadActivity = num(run.money) > 0 or (type(run.items) == "table" and next(run.items) ~= nil)
    if not hadActivity or duration < ns.RUN_MIN then return false end
    local lt = life(true)
    if not lt then return false end
    local copper, confirmed = runWorth(run)
    local at = run.leftAt or t
    local lz = lifeZone(lt, run.key, run.name, true)
    lz.runs = num(lz.runs) + 1
    lz.runSec = num(lz.runSec) + duration
    addMeasuredRun(lz, duration, copper, confirmed, at)
    local result = ns.KeepRun(lz, run, duration, copper, confirmed, at) -- before the best is taken over
    local prevBest = tonumber(lz.best)
    lz.last = duration
    if not prevBest or duration < prevBest then
        lz.best, lz.bestAt = duration, at
    end
    if type(s.done) ~= "table" then s.done = {} end
    s.done[run.key] = num(s.done[run.key]) + 1
    if not quiet and ns.db.runCard and ns.OnResult then ns.OnResult(result) end
    return true
end

-- A run the player left ends once they rest in a city, or stayed out longer than RUN_BACK. A ghost
-- in a city (the Stockade's graveyard) is on the way back in, not resting.
function ns.RunOutside(t)
    local s = ns.s
    local r = s and s.run
    if type(r) ~= "table" or not r.leftAt then return end
    local rests = not isPlayerDeadOrGhost() and isPlayerInCityOrResting(false)
    if rests or t - r.leftAt > ns.RUN_BACK then ns.FinishRun(t) end
end

-- No event comes when RUN_BACK is over, so one timer per leaving looks then.
local waitsFor
local function endLater(r, t)
    if waitsFor == r.leftAt or not (C_Timer and C_Timer.After) then return end
    local left = r.leftAt
    waitsFor = left
    C_Timer.After(math.max(1, left + ns.RUN_BACK + 1 - t), function()
        if waitsFor == left then waitsFor = nil end
        local now = ns.s and ns.s.run
        if type(now) ~= "table" or now.leftAt ~= left then return end
        ns.RunOutside(time())
        if ns.Refresh then ns.Refresh() end
    end)
end

-- Where the player is now against the run that goes on. Coming back into the same entry of
-- Instance Limit (or, without it, as a ghost or after a reload) goes on with the run.
function ns.CheckRun(t, zk, name, inst)
    local s = ns.s
    if not s then return end
    local r = type(s.run) == "table" and s.run or nil
    local entry, has = limitRun()
    if inst and zk then
        if r and r.key == zk and not r.leftAt then
            if entry and r.il and r.il ~= entry then
                ns.FinishRun(t)
                startRun(s, zk, name, t, entry)
            elseif entry then
                r.il = entry
            end
            return
        end
        if r and r.key == zk and t - r.leftAt <= ns.RUN_BACK then
            local same
            if has and entry then same = r.il == entry else same = r.ghost or r.reload end
            if same then
                r.leftAt, r.ghost, r.reload = nil, nil, nil
                if not s.paused then r.resumedAt = t end
                return
            end
        end
        if r then
            ns.FinishRun(t)
        end
        startRun(s, zk, name, t, entry)
    elseif r then
        if not r.leftAt then
            stopRunClock(r, t)
            r.leftAt = t
            r.ghost = isPlayerDeadOrGhost() or nil
            -- without Instance Limit nothing tells a reset: alive outside, the run is over
            if not has and not r.ghost then ns.FinishRun(t) end
        else
            ns.RunOutside(t)
        end
        if s.run == r then endLater(r, t) end
    end
end

-- The game goes down (or reloads): the run's clock stops, and a reload goes on with it.
function ns.RunLogout(t)
    local s = ns.s
    local r = s and s.run
    if type(r) ~= "table" or r.leftAt then return end
    stopRunClock(r, t)
    r.leftAt, r.reload = t, true
end

-- The run the player is in: { name, n, elapsed, pb, delta, pace, copper, paused }, or nil.
function ns.RunState(t)
    local s = ns.s
    local run = s and s.run
    if type(run) ~= "table" or run.leftAt then return nil end
    t = t or time()
    local live = (run.resumedAt and t >= run.resumedAt) and (t - run.resumedAt) or 0
    local elapsed = math.max(0, num(run.elapsed) + live)
    local lt = life(false)
    local lz = lt and lt.zones[run.key]
    local pb, group = ns.KindBest(lz, run)
    local pace, delta = "first", nil
    if pb then
        delta = elapsed - pb
        pace = (elapsed <= pb) and "ahead" or "behind"
    end
    local copper = runWorth(run)
    return { key = run.key, name = run.name, n = num(type(s.done) == "table" and s.done[run.key]) + 1,
             elapsed = elapsed, pb = pb, delta = delta, pace = pace, copper = copper,
             group = group, paused = run.resumedAt == nil }
end

-- Gains and costs -------------------------------------------------------------------------------

-- A valuable drop: one notice from the amount the player set.
function ns.CheckDrop(id, n)
    local db = ns.db
    if not (db and db.drop and ns.OnDrop) then return end
    local minCopper = (tonumber(db.dropGold) or 20) * 10000
    local unit, how = ns.ItemValue(id, ns.CanDisenchant())
    local dropValue = unit and unit * n
    if dropValue and dropValue >= minCopper then
        ns.OnDrop({ id = id, n = n, value = dropValue, how = how })
    end
end

-- Core counted a gain: it also belongs to the place and to the run. A sale's money is in the
-- worth of the loot it sold, so it is no coin of the place.
function ns.OnGain(id, n, _, sale)
    local s = ns.s
    local z = activeZone(s)
    local r = type(s.run) == "table" and not s.run.leftAt and s.run.key == s.zone and s.run or nil
    if id == "gold" then
        if not sale then
            if z then z.money = num(z.money) + n end
            if r then r.money = num(r.money) + n end
        end
    else
        if z then z.items[id] = (z.items[id] or 0) + n end
        if r then r.items[id] = (r.items[id] or 0) + n end
        ns.CheckDrop(id, n)
    end
    if not sale and not next(ns.busy) then -- a letter or an auction was not found here
        ns.MobGain(id, n)
        ns.WayGain(id, n)
    end
    ns.Dirty()
end

local function readRepairCost()
    if type(GetRepairAllCost) ~= "function" then return 0 end
    local ok, cost, canRepair = pcall(GetRepairAllCost)
    if ok and plainNum(cost) and cost >= 0 and not secret(canRepair) and (canRepair or cost == 0) then
        return math.floor(cost + 0.5), true
    end
    return 0
end

local function addRepair(amount)
    ns.GoldRepair(amount)
    local s = ns.s
    if not s or s.paused == "manual" then return end
    s.repair = num(s.repair) + amount
    ns.Dirty()
end

-- A vendor opened or closed: the repair quote to compare a spend with.
function ns.AtMerchant(on)
    ns.repairPend, ns.repairFell = nil, nil
    if not on then ns.repairQuote = nil return end
    local cost, ok = readRepairCost()
    ns.repairQuote = ok and cost or nil
end

-- By how much the repair quote fell since it was read, at most `limit`: that much was a repair.
local function repairPaid(limit)
    local was = ns.repairQuote
    if not was then return 0 end
    local cost, ok = readRepairCost()
    if not ok then return 0 end
    local paid = was - cost
    ns.repairQuote = cost
    return (paid > 0 and paid <= limit) and paid or 0
end

-- Money went out at a vendor. It was a repair when the quote fell by as much or less; the game
-- may tell of the durability a moment after the money.
function ns.OnSpend(amount)
    if not ns.repairQuote then return end
    local fell = ns.repairFell
    ns.repairFell = nil
    -- the durability came first: the quote fell already
    if fell and mono() - fell.at <= ns.REPAIR_WAIT and fell.amount <= amount then
        addRepair(fell.amount)
        return
    end
    local paid = repairPaid(amount)
    if paid > 0 then addRepair(paid)
    else ns.repairPend = { amount = amount, at = mono() } end
end

function ns.OnDurability()
    local p = ns.repairPend
    if p and mono() - p.at > ns.REPAIR_WAIT then p, ns.repairPend = nil, nil end
    if not p then
        -- no money of ours went out: the guild paid, or its money comes a moment later. The quote
        -- follows, so the next thing bought here is not taken for this repair.
        local paid = repairPaid(math.huge)
        if paid > 0 then ns.repairFell = { amount = paid, at = mono() } end
        return
    end
    local paid = repairPaid(p.amount)
    if paid > 0 then
        ns.repairPend = nil
        addRepair(paid)
    end
end

-- A consumable, reagent or projectile left the bags away from every window: it was used. Grey
-- things and bound things no vendor buys cost nothing.
function ns.OnUsed(id, used)
    local s = ns.s
    if not s or s.paused then return end
    local f = ns.ItemFacts(id)
    if not f or not CONSUMABLE_CLASS[f.class or -1] then return end
    local unitVal = ns.ItemValue(id)
    local isGray = f.quality == 0
    local isBoundOrBoP = f.bind == 1
    if unitVal and unitVal > 0 and not isGray and not (f.sell == 0 and isBoundOrBoP) then
        s.consumable = num(s.consumable) + math.floor(used * unitVal + 0.5)
        ns.Dirty()
    end
end

-- Slow sellers and the player's own word --------------------------------------------------------

local function minimumProceeds(base, pct)
    return base + math.max(1, math.ceil(base * pct / 100))
end

-- Blue or lower gear whose auction price is old sells slowly: `age` is the price's age in days.
function ns.SlowSeller(f, age)
    return ns.db ~= nil and ns.db.slow == true and f.quality <= 3 and age ~= nil and age >= ns.SLOW_DAYS
end

-- Is a disenchant worth it over the vendor?
function ns.MeetsMinProfit(de, vendor)
    return de ~= nil and de >= minimumProceeds(vendor, ns.MIN_PROFIT)
end

-- The player counts this item at the vendor's price (a click in the Session list), or not.
function ns.VendorForced(id)
    local v = ns.db and ns.db.vendorItems
    return type(v) == "table" and v[id] == true
end

function ns.ToggleVendor(id)
    if not (ns.db and id) then return end
    if type(ns.db.vendorItems) ~= "table" then ns.db.vendorItems = {} end
    ns.db.vendorItems[id] = (not ns.db.vendorItems[id]) or nil
    ns.Dirty()
    if ns.Refresh then ns.Refresh() end
end

-- What it all adds up to ------------------------------------------------------------------------

-- The session in money: safe income (coin looted, vendor prices) and the estimate (auction,
-- disenchanting, crafting), the costs taken off, what is in the wallet already and what is
-- still to sell, and the net income an hour.
function ns.Stats(t)
    t = t or time()
    local s = ns.s
    local c = ns.sums
    if not c or t - c.at > 10 or t < c.at then
        local p = ns.WorthParts()
        c = { at = t, safe = p.gold, est = p.craft, gross = p.total, unknown = p.unknown,
              received = num(s.money) - p.spent }
        for how, v in pairs(p.by) do
            if how ~= "made" and how ~= "used" then
                if ns.SAFE_HOW[how] then c.safe = c.safe + v else c.est = c.est + v end
            end
        end
        ns.sums = c
    end
    local repairs = ns.db.deductRepairs and num(s.repair) or 0
    local consumables = ns.db.deductConsumables and num(s.consumable) or 0
    local costs = repairs + consumables
    local total = c.gross - costs
    local active = ns.Active(t)
    return { safe = c.safe, est = c.est, gross = c.gross, repair = repairs, consumable = consumables,
             costs = costs, total = total, active = active, unknown = c.unknown,
             gph = (active >= 1) and math.floor(total * 3600 / math.max(60, active) + 0.5) or 0,
             received = c.received, left = math.max(0, c.gross - c.received), paused = s.paused }
end

-- Has the session any income yet? (The panel shows by itself from then on.)
function ns.HasIncome()
    local s = ns.s
    return s ~= nil and (num(s.money) > 0 or next(s.items) ~= nil or next(s.made or {}) ~= nil)
end

-- Instance Limit's count for the panel: { used, limit, wait } or nil without it.
function ns.LimitLine()
    local G = GulliInstanceLimit
    if type(G) ~= "table" or type(G.Status) ~= "function" then return nil end
    local ok, st = pcall(G.Status)
    if not ok or type(st) ~= "table" or not plainNum(st.hour) or not plainNum(st.limit) then return nil end
    return { used = st.hour, limit = st.limit, wait = plainNum(st.nextFree) and st.nextFree > 0 and st.nextFree or nil }
end

-- All the panel shows, in numbers.
function ns.PanelView(t)
    t = t or time()
    local st = ns.Stats(t)
    local db = ns.db
    local S = ns.Skin
    local v = { stats = st, paused = st.paused, compact = db.compact == true }
    local gross = st.safe + st.est
    v.safeShare = gross > 0 and math.max(0, math.min(1, st.safe / gross)) or 1
    if db.runLine then v.run = ns.RunState(t) end
    if db.limitLine then v.limit = ns.LimitLine() end
    v.free = S and S.BagFree and S.BagFree() or nil
    return v
end

-- Places ----------------------------------------------------------------------------------------

local function sortZonesTotal(a, b)
    if a.total ~= b.total then return a.total > b.total end
    if (a.runs or 0) ~= (b.runs or 0) then return (a.runs or 0) > (b.runs or 0) end
    return a.key < b.key
end

local function sortZonesGph(a, b)
    local av, bv = a.gph or 0, b.gph or 0
    if av ~= bv then return av > bv end
    return sortZonesTotal(a, b)
end

local function sortZonesSafeGph(a, b)
    local av, bv = a.safeGph or 0, b.safeGph or 0
    if av ~= bv then return av > bv end
    return sortZonesTotal(a, b)
end

local function sortZonesRuns(a, b)
    if (a.runs or 0) ~= (b.runs or 0) then return (a.runs or 0) > (b.runs or 0) end
    return sortZonesTotal(a, b)
end

local function sortZonesTypical(a, b)
    local av, bv = a.typical or a.avgPerRun or 0, b.typical or b.avgPerRun or 0
    if av ~= bv then return av > bv end
    return sortZonesTotal(a, b)
end

local function sortZonesTime(a, b)
    local av, bv = a.elapsed or 0, b.elapsed or 0
    if av ~= bv then return av > bv end
    return sortZonesTotal(a, b)
end

local function sortZonesName(a, b)
    local av, bv = ns.Game.Fold(a.name or ""), ns.Game.Fold(b.name or "")
    if av ~= bv then return av > bv end
    return a.key > b.key
end

ns.PLACE_SORTS = { total = sortZonesTotal, gph = sortZonesGph, safeGph = sortZonesSafeGph,
                   runs = sortZonesRuns, typical = sortZonesTypical, time = sortZonesTime, name = sortZonesName }
ns.PLACE_FILTERS = { "all", "inst", "zone" }

local function mergeZone(zones, zk, z, add)
    local o = zones[zk]
    if not o then
        o = { key = zk, name = zk, isInstance = false, rawCopper = 0, vendorCopper = 0, ahEstCopper = 0, runs = 0,
              elapsed = 0, runSec = 0, measuredRuns = 0, measuredCopper = 0, measuredSec = 0, samples = {} }
        zones[zk] = o
    end
    if plainStr(z.name) and z.name ~= "" then o.name = z.name end
    if z.inst then o.isInstance = true end
    o.rawCopper = o.rawCopper + num(add.raw)
    o.vendorCopper = o.vendorCopper + num(add.vendor)
    o.ahEstCopper = o.ahEstCopper + num(add.est)
    o.elapsed = o.elapsed + num(add.sec)
    o.runs = o.runs + num(z.runs)
    o.runSec = o.runSec + num(z.runSec)
    o.measuredRuns = o.measuredRuns + num(z.measuredRuns)
    o.measuredCopper = o.measuredCopper + num(z.measuredCopper)
    o.measuredSec = o.measuredSec + num(z.measuredSec)
    local best = tonumber(z.best)
    if best and (not o.best or best < o.best) then o.best, o.bestAt = best, tonumber(z.bestAt) end
    ns.MergeKinds(o, z)
    for _, sample in ipairs(type(z.samples) == "table" and z.samples or {}) do
        if type(sample) == "table" then o.samples[#o.samples + 1] = sample end
    end
    return o
end

-- Every place farmed, the numbers kept plus the session that goes on. opts: `filter` ("all",
-- "inst", "zone"), `mine` (this character only), `sort` (a key of ns.PLACE_SORTS).
function ns.Places(opts, t)
    opts = opts or {}
    t = t or time()
    local mineKey = ns.CharKey()
    local snap = { elapsed = 0, repairCopper = 0, consumableCopper = 0, zones = {} }
    for key, lt in pairs(ns.db and type(ns.db.life) == "table" and ns.db.life or {}) do
        if type(lt) == "table" and (not opts.mine or key == mineKey) then
            for zk, z in pairs(type(lt.zones) == "table" and lt.zones or {}) do
                if type(z) == "table" then mergeZone(snap.zones, zk, z, z) end
            end
            snap.elapsed = snap.elapsed + num(lt.sec)
            snap.repairCopper = snap.repairCopper + num(lt.repair)
            snap.consumableCopper = snap.consumableCopper + num(lt.consumable)
        end
    end
    -- the session that goes on (always this character's)
    local s = ns.s
    if s then
        local enchanter = ns.CanDisenchant()
        local tail = ns.Active(t) - num(s.active)
        for zk, z in pairs(type(s.zones) == "table" and s.zones or {}) do
            if type(z) == "table" then
                local vendor, est = itemsWorth(z.items, enchanter)
                mergeZone(snap.zones, zk, { name = z.name, inst = z.inst },
                    { raw = z.money, vendor = vendor, est = est, sec = num(z.sec) + (zk == s.zone and tail or 0) })
            end
        end
        snap.elapsed = snap.elapsed + ns.Active(t)
        snap.repairCopper = snap.repairCopper + num(s.repair)
        snap.consumableCopper = snap.consumableCopper + num(s.consumable)
    end

    local db = ns.db or {}
    local repairs = db.deductRepairs and snap.repairCopper or 0
    local consumables = db.deductConsumables and snap.consumableCopper or 0
    local costs = repairs + consumables
    local confirmed, ahEst, zoneList, places = 0, 0, {}, 0
    for _, z in pairs(snap.zones) do
        local zElapsed = z.elapsed or 0
        local zConfirmed = z.rawCopper + z.vendorCopper
        local zTotal = zConfirmed + z.ahEstCopper
        if zTotal > 0 or (z.runs or 0) > 0 then
            places = places + 1
            confirmed, ahEst = confirmed + zConfirmed, ahEst + z.ahEstCopper
        end
        local shown = opts.filter == "inst" and z.isInstance or opts.filter == "zone" and not z.isInstance
            or (opts.filter ~= "inst" and opts.filter ~= "zone")
        if shown and (zTotal > 0 or (z.runs or 0) > 0) then
            z.confirmed = zConfirmed
            z.total = zTotal
            z.gph = (zTotal > 0 and zElapsed >= 1)
                and math.floor(zTotal * 3600 / math.max(60, zElapsed) + 0.5) or 0
            z.safeGph = (zConfirmed > 0 and zElapsed >= 1)
                and math.floor(zConfirmed * 3600 / math.max(60, zElapsed) + 0.5) or 0
            -- Compare complete observations only, never live loot against finished-run counts.
            if z.isInstance and (z.measuredRuns or 0) > 0 then
                z.avgPerRun = math.floor(z.measuredCopper / z.measuredRuns + 0.5)
                z.avgRunSec = math.floor(z.measuredSec / z.measuredRuns + 0.5)
            end
            table.sort(z.samples, function(a, b) return num(a.at) > num(b.at) end)
            for i = #z.samples, ns.SAMPLE + 1, -1 do z.samples[i] = nil end
            ns.FinishKinds(z)
            local row = ns.Typical(z.samples)
            if row and row.typical then z.typical, z.typicalSafe, z.typicalSec = row.typical, row.confirmed, row.sec end
            zoneList[#zoneList + 1] = z
        end
    end
    table.sort(zoneList, ns.PLACE_SORTS[opts.sort or "total"] or sortZonesTotal)
    if opts.asc then
        local n = #zoneList
        for i = 1, math.floor(n / 2) do zoneList[i], zoneList[n + 1 - i] = zoneList[n + 1 - i], zoneList[i] end
    end
    local gross = confirmed + ahEst
    local total = gross - costs
    return { elapsed = snap.elapsed, confirmed = confirmed, ahEst = ahEst, gross = gross, costs = costs,
             total = total, places = places, zones = zoneList,
             avgGph = (snap.elapsed >= 1) and math.floor(total * 3600 / math.max(60, snap.elapsed) + 0.5) or 0 }
end

-- What a removal takes away, for its Undo.
local function keepSession(saved, zk, z)
    if type(z) == "table" then
        saved.ses[zk] = { sec = z.sec, money = z.money, items = z.items, snap = z.snap }
        z.sec, z.money, z.items, z.snap = 0, 0, {}, nil
    end
end

-- Forgets one place (of this character with `mine`, else of every character). Returns what
-- ns.RestorePlaces needs to bring it back.
function ns.RemovePlace(zk, mine)
    local saved = { zones = {}, ses = {} }
    local mineKey = ns.CharKey()
    for key, lt in pairs(ns.db and type(ns.db.life) == "table" and ns.db.life or {}) do
        if type(lt) == "table" and type(lt.zones) == "table" and (not mine or key == mineKey) and lt.zones[zk] then
            saved.zones[#saved.zones + 1] = { key, zk, lt.zones[zk] }
            lt.zones[zk] = nil
        end
    end
    local s = ns.s
    keepSession(saved, zk, s and type(s.zones) == "table" and s.zones[zk])
    if ns.Refresh then ns.Refresh() end
    return saved
end

-- Forgets every place; the session's own numbers stay. Returns what ns.RestorePlaces needs.
function ns.ClearPlaces(mine)
    local db = ns.db
    if not db then return end
    local saved = { zones = {}, ses = {} }
    local mineKey = ns.CharKey()
    if mine then
        if type(db.life) == "table" and mineKey then
            saved.char = { mineKey, db.life[mineKey] }
            db.life[mineKey] = nil
        end
    else
        saved.life = db.life
        db.life = nil
    end
    local s = ns.s
    for zk, z in pairs(s and type(s.zones) == "table" and s.zones or {}) do keepSession(saved, zk, z) end
    if ns.Refresh then ns.Refresh() end
    return saved
end

-- Undo of a removal: puts back what ns.RemovePlace or ns.ClearPlaces returned.
function ns.RestorePlaces(saved)
    local db = ns.db
    if type(saved) ~= "table" or not db then return end
    if saved.life then db.life = saved.life end
    if type(db.life) ~= "table" then db.life = {} end
    if saved.char and saved.char[2] then db.life[saved.char[1]] = saved.char[2] end
    for _, row in ipairs(saved.zones or {}) do
        local lt = db.life[row[1]]
        if type(lt) == "table" then
            if type(lt.zones) ~= "table" then lt.zones = {} end
            lt.zones[row[2]] = row[3]
        end
    end
    local s = ns.s
    for zk, was in pairs(saved.ses or {}) do
        local z = s and type(s.zones) == "table" and s.zones[zk]
        if type(z) == "table" then z.sec, z.money, z.items, z.snap = was.sec, was.money, was.items, was.snap end
    end
    if ns.Refresh then ns.Refresh() end
end

-- "18:42", or "1:02:10" from an hour up.
function ns.Clock(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h, m, s2 = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s2) end
    return ("%d:%02d"):format(m, s2)
end
