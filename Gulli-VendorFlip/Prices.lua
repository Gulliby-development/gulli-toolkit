-- The module's own prices: every scan notes the lowest buyout of each item it saw, one price a
-- day for PRICE_DAYS days, per realm and faction. Other modules read them through the shared
-- price reader of the skin (the global GulliAuction), so they work without another price addon.
-- Also what disenchanting gives on average, and what the materials sell for. Plain Lua: the tests
-- run it without a game.
-- The material price (a share of the lots, not the cheapest one, held at the usual level when it
-- jumps) and the buy limit are taken from DustFlip (koenma-studio/DustFlip, MIT, Copyright (c)
-- 2026 DustFlip contributors; its notice is in tools/disenchant/DustFlip-LICENSE.txt).

local _, ns = ...

ns.PRICE_DAYS = 14    -- daily prices kept for an item
ns.PRICE_DROP = 30    -- days after which an item nobody listed leaves the list
ns.FULL_PAGES = 2000  -- browse pages the Read the whole market button reads at most
ns.DE_CUT = 0.95      -- what is left of a material's auction price after the auction's cut
ns.DE_SHARE = 0.9     -- gear is bought to disenchant up to this share of what it gives on average
ns.MAT_SHARE = 0.1    -- a material's price is the lot this share of the units on sale reaches
ns.MAT_DAYS = 1       -- days a material price read from its lots counts
ns.MAT_OLD = 3600     -- seconds it stands against a lowest buyout seen after it
ns.SPIKE = 1.25       -- a material never counts for more than this times its usual price
ns.SPIKE_DAYS = 3     -- days of prices it takes to know the usual one

function ns.Today(now) return math.floor((now or time()) / 86400) end

-- A market is { at = when the whole market was last read, n = items, items = { [id] = entry } },
-- an entry { day, price, quantity, "older,prices,newest,first", when it was seen }; an entry of an
-- older version has no time.
function ns.NewMarket() return { n = 0, items = {} } end

-- The lowest buyout of one unit seen now. A later look on the same day replaces the price (it is
-- the market now); the first look of a new day moves the old price into the history.
function ns.NotePrice(market, id, price, qty, day, at)
    if not (market and id and price and price > 0) then return end
    local e = market.items[id]
    if not e then
        market.items[id] = { day, price, qty or 0, "", at }
        market.n = (market.n or 0) + 1
        return
    end
    if e[1] ~= day then
        local kept, n = { tostring(e[2]) }, 1
        for p in (e[4] or ""):gmatch("%d+") do
            if n >= ns.PRICE_DAYS - 1 then break end
            n = n + 1
            kept[n] = p
        end
        e[4] = table.concat(kept, ",")
        e[1] = day
    end
    e[2], e[3], e[5] = price, qty or 0, at
end

-- When a price was seen: its time, for an entry of an older version the start of its day.
function ns.SeenAt(market, id)
    local e = market and market.items[id]
    return e and (tonumber(e[5]) or e[1] * 86400) or nil
end

-- The price of one and its age in days; nil when the item was never seen.
function ns.PriceOf(market, id, day)
    local e = market and market.items[id]
    if not e then return nil end
    return e[2], math.max(0, (day or ns.Today()) - e[1])
end

-- How many are on sale, as the last look saw it.
function ns.QuantityOf(market, id)
    local e = market and market.items[id]
    return e and e[3] or 0
end

-- The daily prices of an item, newest first.
function ns.PriceDays(market, id)
    local e = market and market.items[id]
    if not e then return {} end
    local out = { e[2] }
    for p in (e[4] or ""):gmatch("%d+") do out[#out + 1] = tonumber(p) end
    return out
end

-- The usual price: the median of the days kept, so one cheap or dear day does not move it.
function ns.NormalOf(market, id)
    local days = ns.PriceDays(market, id)
    if #days == 0 then return nil end
    table.sort(days)
    local mid = math.floor((#days + 1) / 2)
    if #days % 2 == 1 then return days[mid] end
    return math.floor((days[mid] + days[mid + 1]) / 2)
end

-- A saved market as the file has it: entries that cannot be read are dropped. False when it is no
-- market at all.
function ns.MendMarket(market)
    if type(market) ~= "table" or type(market.items) ~= "table" then return false end
    if market.mats ~= nil and not ns.MendMarket(market.mats) then market.mats = nil end
    if type(market.n) ~= "number" then market.n = 0 end
    if type(market.at) ~= "number" then market.at = nil end
    for id, e in pairs(market.items) do
        if type(e) ~= "table" or type(e[1]) ~= "number" or type(e[2]) ~= "number" or not (e[2] > 0) then
            market.items[id] = nil
        else
            if type(e[3]) ~= "number" then e[3] = 0 end
            if type(e[4]) ~= "string" then e[4] = "" end
        end
    end
    return true
end

-- Items nobody listed for PRICE_DROP days leave, so the saved list does not grow for ever.
function ns.PrunePrices(market, day)
    if not market then return 0 end
    if type(market.mats) == "table" and type(market.mats.items) == "table" then ns.PrunePrices(market.mats, day) end
    local gone = 0
    for id, e in pairs(market.items) do
        if day - e[1] > ns.PRICE_DROP then market.items[id] = nil; gone = gone + 1 end
    end
    market.n = math.max(0, (market.n or 0) - gone)
    return gone
end

-- ---------- what the materials sell for ----------
-- A commodity's lots ({ unit price, quantity, own }): the price the first MAT_SHARE of the units
-- on sale reach, cheapest first, without the player's own. One cheap lot never sets the price,
-- since the materials of many disenchants have to sell at it. Returns the price and the units.
function ns.SharePrice(lots, share)
    local list, total = {}, 0
    for _, l in ipairs(lots or {}) do
        local q = (l[2] or 0) - (l[3] or 0)
        if (l[1] or 0) > 0 and q > 0 then list[#list + 1] = { l[1], q }; total = total + q end
    end
    if total <= 0 then return nil, 0 end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local need, seen = math.max(1, math.ceil(total * (share or ns.MAT_SHARE))), 0
    for _, l in ipairs(list) do
        seen = seen + l[2]
        if seen >= need then return l[1], total end
    end
    return list[#list][1], total
end

-- The material prices of a market: a list like the market's own, one share price a day.
function ns.MatMarket(market)
    if not market then return nil end
    if type(market.mats) ~= "table" or type(market.mats.items) ~= "table" then market.mats = ns.NewMarket() end
    return market.mats
end

-- A price held at SPIKE times the usual one, once SPIKE_DAYS days are known: a day when somebody
-- bought the material out must not make every piece of gear look like a deal. Returns the price
-- and whether it was held.
function ns.HeldPrice(list, id, price)
    if not price then return nil end
    if #ns.PriceDays(list, id) < ns.SPIKE_DAYS then return price, false end
    local top = math.floor((ns.NormalOf(list, id) or price) * ns.SPIKE)
    if price > top then return top, true end
    return price, false
end

-- What one unit of a material sells for: the share price read from its lots in the last MAT_DAYS
-- days, else the lowest buyout the scans noted, each held at its usual level. A lowest buyout seen
-- more than MAT_OLD seconds after the lots wins: the lots were not read again since, and the price
-- may have dropped (#1360). Returns the price, its age in days, whether it was held, and "lots" or
-- "low".
function ns.MatValue(market, id, day)
    if not market then return nil end
    local mats = type(market.mats) == "table" and type(market.mats.items) == "table" and market.mats or nil
    local price, age = ns.PriceOf(mats, id, day)
    local newer = price and (ns.SeenAt(market, id) or 0) - ns.SeenAt(mats, id) > ns.MAT_OLD
    if price and age <= ns.MAT_DAYS and not newer then
        local held, was = ns.HeldPrice(mats, id, price)
        return held, age, was, "lots"
    end
    price, age = ns.PriceOf(market, id, day)
    if not price then return nil end
    local held, was = ns.HeldPrice(market, id, price)
    return held, age, was, "low"
end

-- ---------- disenchanting ----------
-- What one disenchant brings, in copper after the auction's cut: the skin's table shared by every
-- module (S.DisenchantWorth: WoW Forever's own bands and shares, taken from DustFlip, MIT, see
-- Skin.lua). nil when the game does not disenchant the item or a material it needs has no price.
-- priceOf(id) is the auction price of one; `class` the item class (2 a weapon, else armour);
-- `opts` names the item (`id`, `sub`, `loc`), so the lists of the table count.
function ns.DisenchantFloor(quality, ilvl, priceOf, class, opts)
    local S = ns.Skin
    if not (S and S.DisenchantWorth) then return nil end
    local worth, mats = S.DisenchantWorth(quality, ilvl, class or 4, priceOf, ns.DE_CUT, opts)
    return worth and math.floor(worth) or nil, mats
end

-- The most a piece of gear may cost to be bought for its disenchant: DE_SHARE of what it gives.
-- A disenchant gives its average only over many, so a tenth stays as room for a bad run.
function ns.DisenchantCap(worth)
    return worth and math.floor(worth * ns.DE_SHARE) or nil
end
