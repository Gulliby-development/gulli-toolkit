-- Gold per mob: what each kind of mob gave, by its corpses (GulliFarmTrackDB.mobs[<character>]
-- [<npc id>] = { n = name, w = place, c = corpses, m = copper in coins, i = { item -> count },
-- k = { item -> corpses that had it }, at }). A corpse counts once however often it is opened, a
-- loot shared by several corpses goes to each by what the game says it holds, and an item counts
-- only once it is in the bags. The worth is counted when it is shown, at today's prices.
-- Adapted from Murgold, MIT License, Copyright (c) 2026 bedhev-spec; the notice is in Ledger.lua.

local _, ns = ...

ns.MOBS_MAX = 300 -- kinds kept per character
ns.MOB_MIN = 10 -- corpses before an average means anything
local CORPSE = 1800 -- seconds a corpse is remembered
local ROLL = 300 -- seconds an item may take (a group roll)
local TAKE = 5 -- seconds from a closed loot window until its items are in the bags
local COIN = 3 -- seconds the coins may take

local secret = ns.Game.Secret
local function plainNum(v) return not secret(v) and type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function plainStr(v) return not secret(v) and type(v) == "string" and v ~= "" end
local function num(v) return plainNum(v) and v or 0 end
local function mono() return GetTime and GetTime() or time() end

local corpses = {} -- guid -> when it was counted
local pending = {} -- { guid, npc, id, n, at }
local coins -- { at, parts = { { npc, share } } }
local loots = 0 -- the loot windows read so far
local names = {} -- npc id -> name seen in this session

local function npcOf(guid)
    if not plainStr(guid) then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

-- The name of a mob: seen on it, else the client's own.
local function nameOf(npc, guid)
    if names[npc] then return names[npc] end
    local name
    for _, unit in ipairs({ "target", "mouseover" }) do
        local g = guid and UnitGUID and UnitGUID(unit)
        if not secret(g) and plainStr(g) and g == guid then
            local n = UnitName(unit)
            if not secret(n) and plainStr(n) then name = n end
        end
    end
    if not name and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, tip = pcall(C_TooltipInfo.GetHyperlink, "unit:" .. (guid or ("Creature-0-0-0-0-%d-0000000000"):format(npc)))
        local line = ok and type(tip) == "table" and type(tip.lines) == "table" and tip.lines[1]
        if type(line) == "table" and plainStr(line.leftText) then name = line.leftText end
    end
    names[npc] = name
    return name
end

local function myMobs()
    local key = ns.CharKey()
    local db = ns.db
    if not (key and db) then return nil end
    if type(db.mobs) ~= "table" then db.mobs = {} end
    if type(db.mobs[key]) ~= "table" then db.mobs[key] = {} end
    return db.mobs[key]
end

-- One kind of mob, made sure for writing; the one not met for the longest time gives way.
local function mob(npc, guid)
    local all = myMobs()
    if not all then return nil end
    local e = all[npc]
    if type(e) ~= "table" then
        local count, old = 0, nil
        for id, x in pairs(all) do
            count = count + 1
            if not old or num(type(x) == "table" and x.at) < num(type(all[old]) == "table" and all[old].at) then old = id end
        end
        if count >= ns.MOBS_MAX and old then all[old] = nil end
        e = {}
        all[npc] = e
    end
    if type(e.i) ~= "table" then e.i = {} end
    if type(e.k) ~= "table" then e.k = {} end
    e.c, e.m, e.at = num(e.c), num(e.m), time()
    e.n = nameOf(npc, guid) or e.n
    local _, place = ns.FarmZone()
    e.w = place or e.w
    return e
end

-- { guid, count } pairs of a loot slot.
local function sources(slot)
    if not GetLootSourceInfo then return {} end
    local got = { pcall(GetLootSourceInfo, slot) }
    local list = {}
    if not got[1] then return list end
    for i = 2, #got, 2 do
        local guid, n = got[i], got[i + 1]
        if plainStr(guid) then list[#list + 1] = { guid = guid, n = math.max(1, num(n)) } end
    end
    return list
end

local function slotItem(slot)
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    return plainStr(link) and tonumber(link:match("item:(%d+)")) or nil
end

-- May the group roll for what lies in this slot?
local function mayRoll(slot)
    if not (IsInGroup and IsInGroup() and GetLootSlotInfo) then return false end
    local _, _, _, _, quality = GetLootSlotInfo(slot)
    return plainNum(quality) and quality >= 2
end

-- A loot window opened: the corpses in it, and what may come from each.
function ns.MobLoot()
    if not (ns.s and GetNumLootItems) or ns.s.paused == "manual" then return end
    if IsFishingLoot and IsFishingLoot() then return end
    local now = mono()
    loots = loots + 1
    for guid, c in pairs(corpses) do if now - c.at > CORPSE then corpses[guid] = nil end end
    ns.MobLootClosed() -- the window before, when its close was never told
    for i = #pending, 1, -1 do if now > pending[i].till then table.remove(pending, i) end end
    local money = Enum and Enum.LootSlotType and Enum.LootSlotType.Money or 2
    local total = GetNumLootItems()
    for slot = 1, plainNum(total) and total or 0 do
        local kind = GetLootSlotType and GetLootSlotType(slot)
        local isMoney = not secret(kind) and kind == money
        local id = not isMoney and slotItem(slot)
        local rolled = id and mayRoll(slot)
        for _, src in ipairs(sources(slot)) do
            local npc = npcOf(src.guid)
            if npc then
                if not corpses[src.guid] then
                    corpses[src.guid] = { at = now, had = {} }
                    local e = mob(npc, src.guid)
                    if e then e.c = e.c + 1 end
                end
                if isMoney then
                    if not coins or coins.loot ~= loots then coins = { at = now, loot = loots, parts = {}, sum = 0 } end
                    coins.parts[#coins.parts + 1] = { npc = npc, n = src.n }
                    coins.sum = coins.sum + src.n
                elseif id then
                    -- the same window told twice, or opened again: what waits is not doubled
                    for i = #pending, 1, -1 do
                        if pending[i].guid == src.guid and pending[i].id == id and pending[i].loot ~= loots then table.remove(pending, i) end
                    end
                    pending[#pending + 1] = { guid = src.guid, npc = npc, id = id, n = src.n, loot = loots,
                                              corpse = corpses[src.guid], till = now + ROLL, rolled = rolled }
                end
            end
        end
    end
end

-- The loot window closed: what was in it is in the bags in a moment or stays behind; only what
-- the group rolls for may take longer.
function ns.MobLootClosed()
    local till = mono() + TAKE
    for _, p in ipairs(pending) do
        if not p.rolled and p.till > till then p.till = till end
    end
end

-- Core counted a gain: the part of it that came from a corpse, the last one looted first.
function ns.MobGain(id, n)
    local now = mono()
    if id == "gold" then
        local c = coins
        coins = nil
        if not c or now - c.at > COIN then return end
        local rest = n
        for i, p in ipairs(c.parts) do
            local part = i == #c.parts and rest or math.floor(n * p.n / c.sum)
            rest = rest - part
            local e = mob(p.npc)
            if e then e.m = e.m + part end
        end
        return
    end
    for i = #pending, 1, -1 do
        local p = pending[i]
        if n <= 0 then return end
        if p.id == id and now <= p.till then
            local take = math.min(n, p.n)
            local e = mob(p.npc)
            if e then
                e.i[id] = num(e.i[id]) + take
                if not p.corpse.had[id] then e.k[id] = num(e.k[id]) + 1; p.corpse.had[id] = true end
            end
            n, p.n = n - take, p.n - take
            if p.n <= 0 then table.remove(pending, i) end
        end
    end
end

-- The views -------------------------------------------------------------------------------------

local function low(s) return ns.Game.Fold(s or "") end

ns.MOB_SORTS = {
    name = function(r) return r.name end, place = function(r) return r.place end,
    corpses = function(r) return r.corpses end, each = function(r) return r.each or -1 end,
    total = function(r) return r.total end,
}

-- What the mobs gave: rows { npc, name, place, corpses, coins, vendor, est, total, each (from
-- MOB_MIN corpses on), left (corpses until then), items, had }, and the sums.
function ns.Mobs(opts)
    opts = opts or {}
    local mine, all = ns.CharKey(), {}
    for key, list in pairs(ns.db and type(ns.db.mobs) == "table" and ns.db.mobs or {}) do
        if type(list) == "table" and (not opts.mine or key == mine) then
            for npc, e in pairs(list) do
                if type(e) == "table" and plainNum(npc) and num(e.c) > 0 then
                    local r = all[npc]
                    if not r then
                        r = { npc = npc, corpses = 0, coins = 0, items = {}, had = {}, at = -1 }
                        all[npc] = r
                    end
                    r.corpses, r.coins = r.corpses + num(e.c), r.coins + num(e.m)
                    for id, n in pairs(type(e.i) == "table" and e.i or {}) do if plainNum(id) then r.items[id] = num(r.items[id]) + num(n) end end
                    for id, n in pairs(type(e.k) == "table" and e.k or {}) do if plainNum(id) then r.had[id] = num(r.had[id]) + num(n) end end
                    if num(e.at) > r.at then
                        r.at = num(e.at)
                        r.name, r.place = plainStr(e.n) and e.n or r.name, plainStr(e.w) and e.w or r.place
                    end
                end
            end
        end
    end
    local rows, sum = {}, { corpses = 0, total = 0, kinds = 0 }
    local enchanter = ns.CanDisenchant()
    local find = opts.find and opts.find ~= "" and low(opts.find) or nil
    for _, r in pairs(all) do
        r.name = r.name or nameOf(r.npc) or "..."
        r.place = r.place or ""
        r.vendor, r.est = 0, 0
        for id, n in pairs(r.items) do
            local v, how = ns.ItemValue(id, enchanter)
            if v then
                if ns.SAFE_HOW[how] then r.vendor = r.vendor + v * n else r.est = r.est + v * n end
            end
        end
        r.total = r.coins + r.vendor + r.est
        if r.corpses >= ns.MOB_MIN then r.each = math.floor(r.total / r.corpses + 0.5)
        else r.left = ns.MOB_MIN - r.corpses end
        if not find or low(r.name):find(find, 1, true) or low(r.place):find(find, 1, true) then
            rows[#rows + 1] = r
            sum.corpses, sum.total, sum.kinds = sum.corpses + r.corpses, sum.total + r.total, sum.kinds + 1
        end
    end
    local by = ns.MOB_SORTS[opts.sort or "each"] or ns.MOB_SORTS.each
    table.sort(rows, function(a, b)
        local x, y = by(a), by(b)
        if x ~= y then
            if opts.asc then return x < y end
            return x > y
        end
        if a.total ~= b.total then return a.total > b.total end
        return a.npc < b.npc
    end)
    return rows, sum
end

-- What a mob of ns.Mobs dropped, the most worth first: { id, n, share (of the corpses), worth }.
function ns.MobDrops(row)
    local list = {}
    local enchanter = ns.CanDisenchant()
    for id, n in pairs(row and row.items or {}) do
        local v = ns.ItemValue(id, enchanter)
        list[#list + 1] = { id = id, n = n, share = math.min(1, num(row.had[id]) / math.max(1, row.corpses)), worth = (v or 0) * n }
    end
    table.sort(list, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    return list
end

function ns.ClearMobs()
    local was = ns.db.mobs
    ns.db.mobs = nil
    if ns.Refresh then ns.Refresh() end
    return was
end

-- What was looted in between joins what was cleared.
function ns.RestoreMobs(was)
    local since = ns.db.mobs
    ns.db.mobs = was or since
    for key, list in pairs(type(was) == "table" and type(since) == "table" and since or {}) do
        local mine = was[key]
        if type(mine) ~= "table" then was[key] = list
        else
            for npc, e in pairs(type(list) == "table" and list or {}) do
                local o = mine[npc]
                if type(o) ~= "table" then mine[npc] = e
                else
                    o.c, o.m, o.at = num(o.c) + num(e.c), num(o.m) + num(e.m), e.at
                    for _, k in ipairs({ "i", "k" }) do
                        if type(o[k]) ~= "table" then o[k] = {} end
                        for id, n in pairs(type(e[k]) == "table" and e[k] or {}) do o[k][id] = num(o[k][id]) + num(n) end
                    end
                end
            end
        end
    end
    if ns.Refresh then ns.Refresh() end
end
