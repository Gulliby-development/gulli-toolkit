-- Disenchant next: the bag items an enchanter gains more from by disenchanting than by selling,
-- one press one disenchant, and a log of what each disenchant really gave.
-- The queue, the log of real yields and the Arcane Salvager reminder are taken from DustFlip
-- (koenma-studio/DustFlip, MIT, Copyright (c) 2026 DustFlip contributors; see Skin.lua and
-- tools/disenchant/DustFlip-LICENSE.txt), written anew for our own rules.

local _, ns = ...
local J = ns.J
local G = ns.Game or {}

ns.DE_LOG_MAX = 200  -- disenchants kept in the log, newest first
ns.DE_TRY_WAIT = 10  -- seconds from the press to the end of its cast
ns.DE_CAST_WAIT = 3  -- seconds from the cast to its loot
ns.DE_CUT = 0.05     -- the auction's cut on the materials and on the item itself

local function now() return GetTime and GetTime() or 0 end
local function secret(v) return G.Secret and G.Secret(v) or false end
local function ahPrice(id)
    return ns.Skin and ns.Skin.AuctionPrice and (ns.Skin.AuctionPrice(id)) or nil
end

-- Items the player passed over with a right click on the button: for this session.
ns.deSkip = {}

-- The bag items worth disenchanting, the biggest gain first: green and blue gear the key would
-- take too (ns.CanDisenchant), never an epic (those are the player's own call, by the key),
-- never an item the player keeps or skipped, and only when the materials, less the auction's
-- cut, bring more than a vendor pays and, for an item that is not bound, than the auction would.
-- Without prices for the materials nothing is offered.
function ns.DisenchantQueue()
    local out = {}
    if not (ns.db and ns.db.deQueue and ns.KnowsDisenchant()) then return out end
    for _, it in ipairs(J.Scan(true)) do
        local q = it.quality or 1
        if (q == 2 or q == 3) and not it.locked and not ns.db.keep[it.id] and not ns.deSkip[it.id]
            and it.bag >= 0 and it.bag <= 4 and ns.CanDisenchant(it) then
            local ok, worth = pcall(ns.DisenchantValue, it.id)
            if ok and type(worth) == "number" then
                worth = math.floor(worth * (1 - ns.DE_CUT) + 0.5)
                local other = it.price or 0
                if it.bound ~= true then
                    local ah = ahPrice(it.id)
                    if type(ah) == "number" then other = math.max(other, math.floor(ah * (1 - ns.DE_CUT))) end
                end
                if worth > other then
                    out[#out + 1] = { bag = it.bag, slot = it.slot, id = it.id, name = it.name, icon = it.icon,
                                      quality = q, worth = worth, other = other }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        local ga, gb = a.worth - a.other, b.worth - b.other
        if ga ~= gb then return ga > gb end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return out
end

function ns.SkipDisenchant(id)
    if id then ns.deSkip[id] = true end
end

-- The log ---------------------------------------------------------------------------------------
-- A press of our key or button names the item (ns.NoteDisenchantTry); the Disenchant cast that
-- ends soon after and the loot that follows it are that item's yield.

function ns.DisenchantLog()
    if not ns.db then return {} end
    if type(ns.db.deLog) ~= "table" then ns.db.deLog = {} end
    return ns.db.deLog
end

function ns.OnDisenchantCast(unit, spell)
    if unit ~= "player" or secret(spell) or spell ~= ns.DISENCHANT then return end
    local try = ns.dePress
    ns.dePress = nil
    if not (try and now() - try.at <= ns.DE_TRY_WAIT) then return end
    ns.deCast = { id = try.id, at = now(), boost = ns.Skin.DisenchantBoosted and ns.Skin.DisenchantBoosted() or false }
end

local function lootMats()
    local mats = {}
    local n = GetNumLootItems and GetNumLootItems() or 0
    for i = 1, n do
        local link = GetLootSlotLink and GetLootSlotLink(i)
        local _, _, count = GetLootSlotInfo(i)
        if type(link) == "string" and not secret(link) and not secret(count) then
            local id = tonumber(link:match("item:(%d+)"))
            if id then mats[#mats + 1] = { id, tonumber(count) or 1 } end
        end
    end
    return mats
end

function ns.OnDisenchantLoot()
    local cast = ns.deCast
    if not cast then return end
    ns.deCast = nil
    if now() - cast.at > ns.DE_CAST_WAIT then return end
    local ok, mats = pcall(lootMats)
    if not ok or #mats == 0 then return end
    local log = ns.DisenchantLog()
    table.insert(log, 1, { at = time and time() or 0, id = cast.id, mats = mats, boost = cast.boost or nil })
    while #log > ns.DE_LOG_MAX do log[#log] = nil end
    if ns.Refresh then ns.Refresh(true) end
end

-- What the log adds up to: how many disenchants, and each material's total, the most first.
function ns.DisenchantStats()
    local n, by, order = 0, {}, {}
    for _, e in ipairs(ns.DisenchantLog()) do
        if type(e) == "table" and type(e.mats) == "table" then
            n = n + 1
            for _, m in ipairs(e.mats) do
                if type(m) == "table" and type(m[1]) == "number" then
                    if not by[m[1]] then by[m[1]] = 0; order[#order + 1] = m[1] end
                    by[m[1]] = by[m[1]] + (tonumber(m[2]) or 0)
                end
            end
        end
    end
    table.sort(order, function(a, b) if by[a] ~= by[b] then return by[a] > by[b] end return a < b end)
    local mats = {}
    for _, id in ipairs(order) do mats[#mats + 1] = { id, by[id] } end
    return { n = n, mats = mats }
end

-- The Arcane Salvager's buff gave more at an earlier disenchant and is off now: worth a word
-- before the next press.
function ns.SalvagerMissing()
    local S = ns.Skin
    if not (S.DisenchantBoosted and ns.KnowsDisenchant()) or S.DisenchantBoosted() then return false end
    for _, e in ipairs(ns.DisenchantLog()) do
        if type(e) == "table" and e.boost then return true end
    end
    return false
end

-- For other Gulli addons (Vendor Flip's history): copies only.
GulliBagSpace = GulliBagSpace or {}
GulliBagSpace.api = 1
-- The disenchants logged, newest first: { at, id, boost, mats = { { item, count }, ... } }.
function GulliBagSpace.Disenchants()
    local out = {}
    if not ns.db then return out end
    for _, e in ipairs(ns.DisenchantLog()) do
        if type(e) == "table" and type(e.mats) == "table" and type(e.id) == "number" then
            local mats = {}
            for _, m in ipairs(e.mats) do
                if type(m) == "table" then mats[#mats + 1] = { m[1], m[2] } end
            end
            out[#out + 1] = { at = tonumber(e.at) or 0, id = e.id, boost = e.boost and true or false, mats = mats }
        end
    end
    return out
end
