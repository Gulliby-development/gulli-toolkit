-- Vendor Flip: while the auction house is open it looks at the whole market every minute (or as often as the player set) and
-- lists the lots whose buyout is below what any vendor pays for them. Each line is bought with
-- the player's clicks; what was bought is sold at the next vendor. The rules (ns.Candidates,
-- ns.CommodityDeal, ns.ItemDeals, ns.Deals, ns.Fits) are plain Lua; the game calls go through
-- the wrappers at the top.

local ADDON, ns = ...
local L = ns.L
local secret = ns.Game.Secret

ns.DEFAULTS = { scan = true, auto = true, sell = false, sound = false, minGain = 500, reserve = 0, keepFree = 2,
                gear = true, goods = true, interval = 60, de = true, soundAt = 10000,
                gq0 = true, gq1 = true, gq2 = true, gq3 = true, gq4 = true,
                oq0 = true, oq1 = true, oq2 = true, oq3 = true, oq4 = true }
-- What the vendor list looks at: gear (weapons and armour) with its own qualities (gq0 grey ..
-- gq4 purple and better) and the rest with its own (oq0 .. oq4). soundAt is the gain of a new
-- line that rings, with `sound` on.
-- Settings of older versions: dropped on load. The one quality row (q0..q4) goes to both kinds.
ns.GONE = { "full", "maxPrice", "minPct" }
ns.GEAR_CLASSES = { [2] = true, [4] = true }
ns.QUALITIES = { 0, 1, 2, 3, 4 }
-- The money settings: the least gain per line goes down to one copper.
ns.MIN_GAIN, ns.MAX_MONEY = 1, 99999 * 10000 + 9999

ns.INTERVAL = 60      -- seconds between two scans, unless the player picked another
-- The intervals the player can pick. A scan starts this long after the last one ended.
ns.INTERVALS = { 5, 10, 20, 30, 40, 50, 60, 120, 180, 240, 300 }
-- The auction house answers about 100 searches a minute; a shorter interval reads fewer lots per
-- scan (the best first), so all scans together stay under this.
ns.SEARCHES_PER_MIN = 80
ns.DETAIL_MIN = 5
ns.QUIET = 20         -- seconds the scan waits after a search of the player (or another addon)
ns.MAX_PAGES = 40     -- browse pages a scan reads at most
ns.DETAIL_MAX = 30    -- lots read per scan (searches are limited to 100 a minute)
ns.PAGE_WAIT = 10     -- seconds the first page of a browse may take
-- A further page is asked for again when it does not come, each time with a longer wait, before
-- the browse gives up (taken from DustFlip, MIT)
ns.PAGE_WAITS = { 2.5, 4, 5.5 }
ns.EXTRA_MAX = 3000   -- browse results of the player's own searches kept for the next scan
ns.EXTRA_KEEP = 120   -- seconds they stay worth valuing
ns.SEARCH_WAIT = 4    -- seconds a search may take
ns.SEARCH_GAP = 0.2
ns.QUOTE_WAIT = 6     -- seconds the auction house has to answer a price or a purchase
ns.HOLD = 8           -- seconds the scan sends nothing after a buy click, so the next click buys at once
ns.QUEUE_HOLD = 20    -- seconds queued lines hold the scan after the last click; then the scan goes on
ns.READY_WAIT = 20    -- seconds a commodity's price waits for its second click before it is let go
ns.HOLD_STEP = 0.5    -- how often a held scan looks again
ns.GATE_SHOW = 3      -- seconds a wait for the auction house lasts before the scan line names it
ns.SIFT_STEP = 300    -- browse results looked at in one frame (a full market is tens of thousands)
ns.LOAD_MAX = 200     -- unknown items a scan asks the client to load (cheapest first; the rest next time)
ns.REDRAW = 0.25      -- the window redraws at most this often for the scan and item events
ns.SELL_STEP = 12     -- items sold at a vendor in one step
ns.HISTORY_MAX = 400
ns.ENCHANTING_GOODS = 12 -- the Enchanting subclass of Trade Goods (7): dust, essences, shards, crystals
ns.GEAR_PAGES = 20    -- browse pages of one gear pass at most (one quality of weapons or of armour)
ns.MAT_STEP = 6       -- disenchant materials whose lots a scan by itself reads at most (Scan now: all)
ns.MAT_FRESH = 900    -- seconds before a material's lots are read again
ns.MAT_UNSEEN = 2     -- of them, materials nobody was seen selling (such a search may get no answer)
ns.MAT_LOOK = 5000    -- browse results looked through at once for the materials on sale

-- Seconds between two scans: the picked one, if it is one of the list.
function ns.Interval()
    local v = ns.db and ns.db.interval
    for _, i in ipairs(ns.INTERVALS) do if i == v then return v end end
    return ns.INTERVAL
end

-- Lots a scan reads at this interval.
function ns.DetailMax(interval)
    return math.max(ns.DETAIL_MIN, math.min(ns.DETAIL_MAX, math.floor(ns.SEARCHES_PER_MIN * interval / 60)))
end

local function say(msg) print("|cff9ad0ffVendor Flip|r: " .. msg) end
local function notify(msg) if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("VendorFlip", msg) end end
ns.Say = say

-- ---------- game wrappers ----------

local function A() return C_AuctionHouse end
local I = C_Item or {}

-- name, quality, icon, sell price of one, stack size, item class, item level; nil while the client does not
-- know the item (then the client is asked to load it, unless noLoad).
function ns.ItemInfo(item, noLoad)
    local name, q, stack, icon, sell, class, level, sub, loc
    if I.GetItemInfo then
        local n, _, q1, lv, _, _, _, st, lo, ic, sp, cl, sb = I.GetItemInfo(item)
        name, q, stack, icon, sell, class, level, sub, loc = n, q1, st, ic, sp, cl, lv, sb, lo
    elseif GetItemInfo then
        local n, _, q1, lv, _, _, _, st, lo, ic, sp, cl, sb = GetItemInfo(item)
        name, q, stack, icon, sell, class, level, sub, loc = n, q1, st, ic, sp, cl, lv, sb, lo
    end
    if not name then
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        if id and not noLoad and I.RequestLoadItemDataByID then pcall(I.RequestLoadItemDataByID, id) end
        return nil
    end
    return name, q or 1, icon, sell or 0, math.max(1, stack or 1), class, level or 0, sub, loc
end

-- Does the player want items of this quality and class on the vendor list (prefs: gear with
-- gq0..gq4, goods with oq0..oq4)?
function ns.Wanted(quality, class, prefs)
    local gear = ns.GEAR_CLASSES[class or -1] or false
    if gear and prefs.gear == false then return false end
    if not gear and prefs.goods == false then return false end
    return prefs[(gear and "gq" or "oq") .. math.max(0, math.min(4, quality or 1))] ~= false
end

-- Moves the settings of an older version: the one quality row to both kinds, the rest dropped.
function ns.Migrate(db)
    for _, q in ipairs(ns.QUALITIES) do
        local old = db["q" .. q]
        if old ~= nil then
            if db["gq" .. q] == nil then db["gq" .. q] = old end
            if db["oq" .. q] == nil then db["oq" .. q] = old end
            db["q" .. q] = nil
        end
    end
    for _, key in ipairs(ns.GONE) do db[key] = nil end
end

function ns.Money()
    return (GetMoney and GetMoney()) or 0
end

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
-- Free slots of one bag and its family (0 for a normal bag).
local function freeSlots(bag)
    local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not get then return 0, 0 end
    local n, family = get(bag)
    return n or 0, family or 0
end
local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        return i and i.itemID, i and i.stackCount, i and i.isLocked
    end
    if GetContainerItemInfo then
        local _, count, locked, _, _, _, link = GetContainerItemInfo(bag, slot)
        return link and tonumber(link:match("item:(%d+)")), count, locked
    end
end
local function useItem(bag, slot)
    if C_Container and C_Container.UseContainerItem then return C_Container.UseContainerItem(bag, slot) end
    if UseContainerItem then return UseContainerItem(bag, slot) end
end

-- Room for a purchase: the backpack and the bags, never a quiver, a soul bag or the reagent bag.
function ns.FreeSlots()
    local n = 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local free, family = freeSlots(bag)
        if family == 0 then n = n + free end
    end
    return n
end

local function protected(id)
    return GulliToolkit and GulliToolkit.IsProtected and GulliToolkit.IsProtected(id) or false
end

-- This character (the skin's S.Char): kept by its GUID, since two characters may share a first
-- name; the realm the game gives, else the last one seen.
local function me() return ns.Skin.Char(ns.db) end
local function charKey() return me().key end
ns.CharKey = charKey

local function num(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

-- The saved lists as the file has them, which may be broken: a purchase, an owed count or a
-- market that cannot be read is dropped, so one bad entry never stops the module.
function ns.MendData(db)
    for _, k in ipairs({ "history", "owed", "came", "markets" }) do
        if type(db[k]) ~= "table" then db[k] = {} end
    end
    local last, keep = 0, {}
    for i in pairs(db.history) do if num(i) and i > last then last = i end end
    for i = 1, math.min(last, ns.HISTORY_MAX) do
        local e = db.history[i]
        if type(e) == "table" and num(e.id) and num(e.at) and num(e.n) and e.n > 0 and num(e.paid) and num(e.value) then
            if not num(e.sold) then e.sold = 0 end
            keep[#keep + 1] = e
        end
    end
    db.history = keep
    for who, o in pairs(db.owed) do
        if type(o) ~= "table" then db.owed[who] = nil
        else
            for id, n in pairs(o) do if not (num(id) and num(n) and n > 0) then o[id] = nil end end
        end
    end
    for who, c in pairs(db.came) do
        if type(c) ~= "table" then db.came[who] = nil
        else
            for id, e in pairs(c) do
                if not (num(id) and type(e) == "table" and num(e.have) and e.have >= 0 and num(e.seen) and e.seen >= 0) then c[id] = nil end
            end
        end
    end
    for k, m in pairs(db.markets) do if not ns.MendMarket(m) then db.markets[k] = nil end end
end

-- Moves what an older version saved under this character's name ("Bullet-Realm", "Bullet-",
-- "Bullet-?") to its GUID, once, and drops the empty entries an unknown realm left behind.
function ns.MoveOldKeys()
    local db = ns.db
    if not db then return end
    local c = me()
    if c.id then
        local old = {}
        for _, k in ipairs(ns.Skin.OldCharKeys(db.owed, c)) do old[k] = true end
        ns.Skin.CharMove(db.owed, c, nil, function(o, n)
            for id, k in pairs(o) do n[id] = (n[id] or 0) + k end
            return n
        end)
        for _, e in ipairs(db.history or {}) do
            if e.who and old[e.who] then e.who = c.key end
        end
    end
    for k, o in pairs(db.owed) do
        if type(o) ~= "table" or next(o) == nil then db.owed[k] = nil end
    end
    for k, c in pairs(db.came or {}) do
        if type(c) ~= "table" or next(c) == nil then db.came[k] = nil end
    end
    for k, m in pairs(db.markets or {}) do
        if type(k) == "string" and k:match("^%??|") and not (type(m) == "table" and type(m.items) == "table" and next(m.items)) then
            db.markets[k] = nil
        end
    end
end

-- ---------- own prices ----------

-- The goblin auction houses (Booty Bay, Gadgetzan, Everlook) are a market of their own. Told by
-- the auctioneer's side, else by the place's name as the client names its area (taken from
-- DustFlip, MIT).
ns.NEUTRAL_AREAS = { 35, 976, 2255 }
function ns.NeutralHouse()
    if UnitExists and UnitExists("npc") and UnitFactionGroup then
        local side = UnitFactionGroup("npc")
        if not (issecretvalue and issecretvalue(side)) then return not (side == "Alliance" or side == "Horde") end
    end
    local sub, zone = GetSubZoneText and GetSubZoneText() or "", GetZoneText and GetZoneText() or ""
    for _, id in ipairs(ns.NEUTRAL_AREAS) do
        local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
        if name and name ~= "" and (name == sub or name == zone) then return true end
    end
    return false
end

-- The prices of the auction house that is open: one list per realm and faction, and one per realm
-- for the goblin houses. `home` is always the faction's own, where the player sells.
function ns.MarketKey(home)
    local c = me()
    return (c.realm or "") .. "|" .. ((ns.neutral and not home) and "Neutral" or (c.faction or ""))
end

function ns.Market(home)
    if not ns.db then return nil end
    local key = ns.MarketKey(home)
    local m = ns.db.markets[key]
    if not m then
        -- prices noted while the realm name was still unknown join the real list
        local realm, side = key:match("^(.-)|(.*)$")
        local stray
        if realm ~= "" then
            for _, sk in ipairs({ "|" .. side, "?|" .. side }) do
                if not stray and ns.db.markets[sk] then stray = ns.db.markets[sk]; ns.db.markets[sk] = nil end
            end
        end
        m = stray or ns.NewMarket()
        ns.db.markets[key] = m
    end
    return m
end

-- The price of one at this auction house and its age in days, from the module's own scans.
function ns.OwnPrice(id)
    return ns.PriceOf(ns.Market(), id)
end

-- For the other modules, through the skin's price reader (S.PRICE_SOURCES).
GulliAuction = GulliAuction or {}
GulliAuction.Price = function(id) return ns.OwnPrice(id) end
GulliAuction.Normal = function(id) return ns.NormalOf(ns.Market(), id) end
GulliAuction.Ready = function()
    local m = ns.db and ns.Market()
    return m ~= nil and (m.n or 0) > 0
end

-- What a material sells for: the price read from its lots (ns.MatValue), else the lowest buyout
-- of the scans, else any loaded price addon's. Also its age in days, whether it was held at its
-- usual level, and where it is from ("lots", "low" or "other").
function ns.MatPrice(id)
    -- materials are sold at the faction's own auction house, also while a goblin one is open
    local price, age, held, from = ns.MatValue(ns.Market(true), id)
    if price then return price, age, held, from end
    if ns.neutral then
        price, age, held, from = ns.MatValue(ns.Market(), id)
        if price then return price, age, held, from end
    end
    local S = ns.Skin
    if not (S and S.AuctionPrice) then return nil end
    local other, days = S.AuctionPrice(id)
    if other then return other, days or 0, false, "other" end
    return nil
end

-- The materials whose lots the next scan reads: the ones not read for MAT_FRESH seconds, those
-- on sale first (`onSale`: the ids this scan's browse showed; else what the market has seen). A
-- material nobody sells may get no answer and hold the scan for SEARCH_WAIT, so at most
-- MAT_UNSEEN of those join a scan. The one read longest ago goes first, so none is left with an
-- old price however few a scan reads.
ns.noDeal = {}
local matAt = {}
ns.matAt = matAt
function ns.MatsToRead(now, max, onSale)
    local S, m = ns.Skin, ns.Market()
    local out, rest = {}, {}
    for _, id in ipairs(S and S.DE_MATERIALS or {}) do
        if not matAt[id] or now - matAt[id] >= ns.MAT_FRESH then
            if (onSale and onSale[id]) or (m and m.items[id]) then out[#out + 1] = id else rest[#rest + 1] = id end
        end
    end
    local mats, seen, place = m and type(m.mats) == "table" and type(m.mats.items) == "table" and m.mats or nil, {}, {}
    for i, id in ipairs(S and S.DE_MATERIALS or {}) do
        place[id], seen[id] = i, math.max(matAt[id] or 0, ns.SeenAt(mats, id) or 0)
    end
    local function longest(a, b)
        if seen[a] ~= seen[b] then return seen[a] < seen[b] end
        return place[a] < place[b]
    end
    table.sort(out, longest)
    table.sort(rest, longest)
    for i = 1, math.min(#rest, ns.MAT_UNSEEN) do out[#out + 1] = rest[i] end
    for i = #out, (max or ns.MAT_STEP) + 1, -1 do out[i] = nil end
    return out
end

-- The character knows Enchanting (skill line 333).
function ns.Enchanter()
    if not (GetProfessions and GetProfessionInfo) then return false end
    -- a slot without a profession is nil, so the answer has gaps: every slot, never ipairs
    local list = { GetProfessions() }
    for k = 1, 6 do
        local i = list[k]
        if i then
            local _, _, _, _, _, _, line = GetProfessionInfo(i)
            if line == 333 then return true end
        end
    end
    return false
end

-- ---------- the rules ----------

-- Browse results (one per item key, its lowest buyout) that are worth more than they cost:
-- { key, id, unit, sell, gain, mode }, the best gain of one first. sellOf(id) gives what one is
-- worth (the vendor price, or for mode "d" what disenchanting gives on average), nil while
-- unknown, and optionally the most one may cost (`cap`, below the worth: the disenchant list's
-- buy limit) and the item level it counted with.
function ns.Candidates(results, sellOf, mode)
    local out = {}
    for _, r in ipairs(results or {}) do
        local key = r.itemKey
        local id = key and key.itemID
        local unit = tonumber(r.minPrice)
        if id and unit and unit > 0 and not (key.battlePetSpeciesID and key.battlePetSpeciesID > 0) then
            local sell, cap, level = sellOf(id, key, r)
            if sell and (cap or sell) > unit then
                out[#out + 1] = { key = key, id = id, unit = unit, sell = sell, gain = sell - unit, mode = mode,
                                  cap = cap, level = level }
            end
        end
    end
    table.sort(out, function(a, b) return a.gain > b.gain end)
    return out
end

-- A commodity's lots ({ unitPrice, quantity, own }) cheapest first: how many to buy so that each
-- unit sells for more than it cost, within money copper and room bag
-- slots of stack each. Returns { n, cost, value, gain } or nil.
function ns.CommodityDeal(lots, sell, money, room, stack)
    local n, cost = 0, 0
    local maxN = math.max(0, room or 0) * math.max(1, stack or 1)
    for _, l in ipairs(lots or {}) do
        local price, q = l[1], l[2] - (l[3] or 0)
        if price >= sell then break end
        if q > 0 then
            local take = math.min(q, maxN - n)
            if price > 0 then take = math.min(take, math.floor((money - cost) / price)) end
            if take <= 0 then break end
            n, cost = n + take, cost + take * price
        end
    end
    if n <= 0 then return nil end
    local value = n * sell
    -- one click buys every unit: what it pays is the whole cost
    return { n = n, cost = cost, value = value, gain = value - cost, pay = cost, per = n, each = cost / n, sellEach = sell }
end

-- An item's search results ({ auctionID, quantity, buyout, sell of one, own, cap }; `cap` is the
-- most one may cost when that is less than what it sells for). The auction house
-- shows the same item at the same price as one result: quantity is how many are on sale, the
-- buyout is the price of one, and PlaceBid buys one. So a line is one price with its count, and
-- each click buys one of them. So an item line is always one item (n 1) and its prices and gain
-- are for that one; `left` is how many are on sale at that price, and the line stays until the
-- last of them is bought.
function ns.ItemDeals(lots)
    local out = {}
    for _, l in ipairs(lots or {}) do
        local id, q, buyout, sell, own, cap = l[1], l[2] or 1, l[3], l[4], l[5], l[6]
        if buyout and buyout > 0 and sell and not own and (cap or sell) > buyout then
            out[#out + 1] = { auction = id, n = 1, left = q, cost = buyout, value = sell, gain = sell - buyout,
                              pay = buyout, per = 1, each = buyout, sellEach = sell, cap = cap }
        end
    end
    return out
end

-- Can the player take this line now: money above the reserve, slots above the ones kept free.
function ns.Fits(line, money, reserve, free, keepFree)
    if (line.pay or line.cost) > money - (reserve or 0) then return false end
    return (line.slots or 1) <= free - (keepFree or 0)
end

-- The list to show: lines worth at least minGain that fit, best gain first. Lines that are done
-- (bought, gone, lost) go under the open ones, so they never hide a deal, and leave when the next
-- scan starts (a purchase is in the history).
function ns.Deals(lines, minGain, money, reserve, free, keepFree)
    local out = {}
    for _, line in ipairs(lines or {}) do
        if line.state or (line.gain >= (minGain or 0) and ns.Fits(line, money, reserve, free, keepFree)) then
            out[#out + 1] = line
        end
    end
    table.sort(out, function(a, b)
        local da, db = a.state ~= nil, b.state ~= nil
        if da ~= db then return db end
        return a.gain > b.gain
    end)
    return out
end

-- ---------- the scan ----------
-- A browse of the whole market sorted by price (page after page while the throttle allows),
-- then a search for each item that sells to a vendor for more, for its lots. It waits while the
-- player (or another addon) searches, since one query replaces the other's results.

local scan = { phase = "idle", results = {}, queue = {}, pages = 0, maxPages = ns.MAX_PAGES, next = 0, quietUntil = 0, done = 0, n = 0 }
ns.scan = scan
ns.lines = {}

local ours = false -- the query being sent is our own

local function canScan()
    local a = A()
    return a and a.SendBrowseQuery and a.GetBrowseResults and a.SendSearchQuery and true or false
end
ns.CanScan = canScan

-- The game's own queries go first (S.AuctionReady of the skin: the favorites the auction window
-- asks for when it opens, the player's searches): a query of ours sent in the same moment takes
-- their place, and the window's list keeps spinning.
local function gateOpen()
    local S = ns.Skin
    return not (S and S.AuctionReady) or S.AuctionReady()
end

local function ready()
    local a = A()
    if not gateOpen() then return false end
    return not a.IsThrottledMessageSystemReady or a.IsThrottledMessageSystemReady()
end

-- Sends one of our queries: the hooks then count it as ours, for this module and the skin's gate.
local function send(fn, ...)
    ours = true
    local S = ns.Skin
    local ok
    if S and S.AuctionSend then ok = S.AuctionSend(fn, ...) else ok = pcall(fn, ...) end
    ours = false
    return ok
end

-- The vendor price of one, nil while unknown or when the filters leave the item out. A scan asks
-- the client to load at most LOAD_MAX unknown items: each answer is an event.
local function sellOf(id)
    local load = (scan.loads or 0) < ns.LOAD_MAX
    local name, q, _, sell, _, class = ns.ItemInfo(id, not load)
    if not name and load then scan.loads = (scan.loads or 0) + 1 end
    if not name or not ns.Wanted(q, class, ns.db) then return nil end
    return sell
end

-- What disenchanting one gives on average, for the "buy to disenchant" list: green, blue and
-- purple weapons and armour, only for an enchanter with the `de` switch on, and only while the
-- materials have a price. The vendor list's kinds and qualities do not apply to it. The item
-- level is the lot's own (its item key) when the auction house names one. Also the most one may
-- cost (ns.DisenchantCap) and that level. A lot of a gear pass (scan.known) is valued without
-- the item's data: the pass asked for its quality and class, the lot names its level, and the
-- client's own tables give the rest, so the server is asked nothing (taken from DustFlip).
local function instant(id)
    local f = I.GetItemInfoInstant or GetItemInfoInstant
    if not f then return nil end
    local _, _, _, loc, _, class, sub = f(id)
    return class, sub, loc
end

local function deOf(id, key, r)
    if not scan.de then return nil end
    local known = r and scan.known and scan.known[r]
    local own = key and tonumber(key.itemLevel)
    local name, q, class, level, sub, loc, _
    if known and own and own > 0 then
        local c, sb, lo = instant(id)
        if c and c ~= known.class then return nil end   -- a late page of another pass
        q, class, level, sub, loc = known.q, known.class, own, sb, lo
    else
        name, q, _, _, _, class, level, sub, loc = ns.ItemInfo(id, true)
        if not name or not ns.GEAR_CLASSES[class or -1] then return nil end
        if own and own > 0 then level = own end
    end
    local worth = ns.DisenchantFloor(q, level, ns.MatPrice, class, { id = id, sub = sub, loc = loc })
    if not worth then return nil end
    return worth, ns.DisenchantCap(worth), level
end

ns.DeOf = deOf

-- What one disenchant of a line gives at the prices known now, and its materials; nil while the
-- client has not loaded the item or a material has no price.
local function worthNow(line)
    local name, q, _, _, _, class, level, sub, loc = ns.ItemInfo(line.id, true)
    if not name then return nil end
    return ns.DisenchantFloor(q, line.level or level, ns.MatPrice, class, { id = line.id, sub = sub, loc = loc })
end

-- A line of the disenchant list is worth what its materials sell for now, not when it was found.
-- Returns false when it costs too much by now.
local function revalue(line)
    local worth = worthNow(line)
    if worth then
        line.value, line.sellEach, line.cap = worth, worth, ns.DisenchantCap(worth)
        line.gain = worth - line.cost
    end
    return (line.pay or line.cost) < (line.cap or line.value)
end

-- After a material's price changed: the open lines are valued again, and those that no longer pay
-- leave. A line in a purchase stays as it is.
function ns.Revalue()
    local keep = {}
    for _, line in ipairs(ns.lines) do
        if line.mode ~= "d" or line.state or (line == ns.buy.line and ns.Busy()) or revalue(line) then
            keep[#keep + 1] = line
        end
    end
    ns.lines = keep
end

-- What a disenchant of a line of the list is made of, for its tooltip: the worth after the cut,
-- the most it is bought for, and a row per material { id, count on average, price of one, held,
-- from }.
function ns.DisenchantParts(line)
    local S = ns.Skin
    if not (S and S.DisenchantPrice) then return nil end
    local worth, mats = worthNow(line)
    if not (worth and mats) then return nil end
    local rows = {}
    for _, m in ipairs(mats) do
        local _, _, held, from = ns.MatPrice(m[1])
        rows[#rows + 1] = { id = m[1], n = m[2], price = S.DisenchantPrice(m[1], ns.MatPrice), held = held, from = from }
    end
    return { worth = worth, cap = ns.DisenchantCap(worth), rows = rows }
end

local function wantedLine(line)
    if line.mode == "d" then return true end
    local name, q, _, _, _, class = ns.ItemInfo(line.id)
    return not name or ns.Wanted(q, class, ns.db)
end

local function refresh() if ns.Refresh then ns.Refresh() end end

-- One redraw for a burst of events (item loads, scan steps), never one per event.
local redrawPending = false
local function refreshSoon()
    if redrawPending then return end
    redrawPending = true
    C_Timer.After(ns.REDRAW, function() redrawPending = false; refresh() end)
end
ns.RefreshSoon = refreshSoon

-- A line found again keeps its table (the queue and a purchase point to it) and its "bought".
local function merge(was, d)
    local state = was.state == "bought" and "bought" or nil
    for k in pairs(was) do was[k] = nil end
    for k, v in pairs(d) do was[k] = v end
    was.state = state
    return was
end

-- Each search shows its finds at once, so a deal can be bought while the scan goes on: the lines
-- of that item are replaced by what the search found now.
local function publish(c, deals)
    local old, keep = {}, {}
    for _, line in ipairs(ns.lines) do
        local mine = (line.key == c.key or line.id == c.id) and line.mode == c.mode
        if mine and line.state ~= "bought" and not (line == ns.buy.line and ns.Busy()) then old[line.uid] = line
        else keep[#keep + 1] = line end
    end
    for _, d in ipairs(deals) do
        local was = old[d.uid]
        local line = was and merge(was, d) or d
        if not was and d.gain >= (ns.db.soundAt or 0) then scan.ring = true end
        keep[#keep + 1] = line
        if scan.found then scan.found[line.uid] = true end
    end
    ns.lines = keep
    if scan.ring and not scan.rang and ns.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN then
        scan.rang = true
        pcall(PlaySound, SOUNDKIT.AUCTION_WINDOW_OPEN, "Master")
    end
end

local function finish()
    scan.phase, scan.busy = "idle", nil
    scan.at = time()
    scan.next = time() + ns.Interval()
    -- what this scan did not find again is gone from the market or the top of the list
    local fresh = {}
    for _, line in ipairs(ns.lines) do
        -- (a line in a purchase, or done during this scan, stays: DropDone clears it later)
        if (scan.found and scan.found[line.uid]) or line.state or (ns.Busy() and line == ns.buy.line) then fresh[#fresh + 1] = line end
    end
    ns.lines = fresh
    scan.found, scan.ring, scan.rang = nil, nil, nil
    refresh()
end

local nextSearch, startSift

-- The two phases that send searches one at a time: the materials' lots, then the deals' lots.
local function searching() return scan.phase == "detail" or scan.phase == "mats" end

local function readCommodity(c)
    local a, lots = A(), {}
    for i = 1, (a.GetNumCommoditySearchResults and a.GetNumCommoditySearchResults(c.id)) or 0 do
        local r = a.GetCommoditySearchResultInfo(c.id, i)
        if r and r.unitPrice and (r.quantity or 0) > 0 then lots[#lots + 1] = { r.unitPrice, r.quantity, r.numOwnerItems or 0 } end
    end
    table.sort(lots, function(x, y) return x[1] < y[1] end)
    local _, _, _, _, stack = ns.ItemInfo(c.id)
    local room = math.max(0, ns.FreeSlots() - ns.db.keepFree)
    local money = math.max(0, ns.Money() - ns.db.reserve)
    local d = ns.CommodityDeal(lots, c.sell, money, room, stack)
    if d then
        d.kind, d.id, d.key, d.uid = "c", c.id, c.key, "c" .. c.id
        d.slots = math.ceil(d.n / (stack or 1))
    end
    publish(c, d and { d } or {})
end

local function readItems(c)
    local a, lots = A(), {}
    for i = 1, (a.GetNumItemSearchResults and a.GetNumItemSearchResults(c.key)) or 0 do
        local r = a.GetItemSearchResultInfo(c.key, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 and r.auctionID then
            -- a vendor's price is the lot's own (a suffix changes it); a disenchant is by level
            local sell = not c.mode and select(4, ns.ItemInfo(r.itemLink or c.id)) or nil
            lots[#lots + 1] = { r.auctionID, math.max(1, r.quantity or 1), r.buyoutAmount, sell or c.sell, r.containsOwnerItem,
                                c.mode and c.cap or nil }
        end
    end
    local deals = ns.ItemDeals(lots)
    -- the cheapest lot can only be bid on (or is the player's own): while the item's lowest price
    -- stays the same, the next scans do not search it again (after DustFlip's check of its deals)
    if c.ck then ns.noDeal[c.ck] = #deals == 0 and c.unit or nil end
    for _, d in ipairs(deals) do
        d.kind, d.id, d.key, d.uid, d.slots, d.mode = "i", c.id, c.key, (c.mode or "i") .. d.auction, 1, c.mode
        d.level = c.level
    end
    publish(c, deals)
end

-- A material's lots: its price for the disenchant list (ns.SharePrice), one a day.
local function readMat(c)
    local a, lots = A(), {}
    for i = 1, (a.GetNumCommoditySearchResults and a.GetNumCommoditySearchResults(c.id)) or 0 do
        local r = a.GetCommoditySearchResultInfo(c.id, i)
        if r and r.unitPrice and (r.quantity or 0) > 0 then lots[#lots + 1] = { r.unitPrice, r.quantity, r.numOwnerItems or 0 } end
    end
    local price, units = ns.SharePrice(lots)
    if price then
        ns.NotePrice(ns.MatMarket(ns.Market()), c.id, price, units, ns.Today(), time())
        ns.Revalue()
    end
end

nextSearch = function()
    -- a purchase goes first: one query at a time, so the scan sends nothing while the player buys
    -- held says why it waits: "buy" (a purchase of the player), or "gate" (the auction house is
    -- not ready: its throttle after our last search, or a query of the player or another addon)
    local buying = ns.atAH and ns.Holding()
    if buying or (ns.atAH and scan.queue[1] and not gateOpen()) then
        local why = buying and "buy" or "gate"
        if scan.held ~= why then scan.held, scan.heldAt = why, time() end
        C_Timer.After(ns.HOLD_STEP, function() if searching() and not scan.busy then nextSearch() end end)
        return refreshSoon()
    end
    scan.held = nil
    local c = table.remove(scan.queue, 1)
    if not ns.atAH then scan.phase = "idle"; return end
    if not c then
        if scan.phase == "mats" then return startSift() end
        return finish()
    end
    scan.busy = c
    if c.mat then matAt[c.id] = time() end
    local a = A()
    local info = a.GetItemKeyInfo and a.GetItemKeyInfo(c.key)
    c.commodity = info and info.isCommodity or false
    local ok = send(a.SendSearchQuery, c.key, { { sortOrder = 0, reverseSort = false } }, true)
    if not ok then scan.done = scan.done + 1; return nextSearch() end
    C_Timer.After(ns.SEARCH_WAIT, function()
        if scan.busy == c then scan.done = scan.done + 1; nextSearch() end
    end)
    refreshSoon()
end

-- An answer to a search: COMMODITY_SEARCH_RESULTS_UPDATED (item id) or
-- ITEM_SEARCH_RESULTS_UPDATED (item key).
function ns.OnSearch(event, arg)
    local id = type(arg) == "table" and arg.itemID or arg
    local r = ns.refetch
    if r and r.id == id then
        ns.refetch = nil
        if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then readCommodity(r) else readItems(r) end
        ns.RefetchNext()
        refreshSoon()
    end
    local c = scan.busy
    if not searching() or not c then return end
    if id ~= c.id then return end
    scan.busy = nil
    if c.mat then readMat(c)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then readCommodity(c) else readItems(c) end
    scan.done = scan.done + 1
    refreshSoon()
    C_Timer.After(ns.SEARCH_GAP, function() if searching() and not scan.busy then nextSearch() end end)
end

local function startDetail()
    ns.Revalue()   -- the browse may have brought newer prices of the materials
    local cands = scan.cands or {}
    table.sort(cands, function(a, b) return a.gain > b.gain end)
    scan.queue, scan.found, scan.cands = {}, {}, nil
    -- the gear pass may bring an item the first pass had: each item of a list is searched once
    local seen, max = {}, ns.DetailMax(ns.Interval())
    for _, c in ipairs(cands) do
        local k = (c.mode or "v") .. c.id .. ":" .. tostring(c.key and c.key.itemSuffix or 0)
        if not seen[k] then
            seen[k] = true
            c.ck = k .. ":" .. tostring(c.key and c.key.itemLevel or 0)
            if ns.noDeal[c.ck] ~= c.unit then
                if #scan.queue >= max then break end
                scan.queue[#scan.queue + 1] = c
            end
        end
    end
    scan.phase, scan.done, scan.n = "detail", 0, #scan.queue
    nextSearch()
end

-- The browse results are looked at SIFT_STEP per frame, so a market of tens of thousands of
-- lots never stops the game.
local function sift()
    if scan.phase ~= "sift" then return end
    local res, i = scan.results, scan.sifted
    local last = math.min(#res, i + ns.SIFT_STEP)
    local part = {}
    for k = i + 1, last do part[#part + 1] = res[k] end
    ns.NotePrices(part)
    for _, c in ipairs(ns.Candidates(part, sellOf)) do scan.cands[#scan.cands + 1] = c end
    for _, c in ipairs(ns.Candidates(part, deOf, "d")) do scan.cands[#scan.cands + 1] = c end
    scan.sifted = last
    if last >= #res then
        -- the whole market was read: the Prices card tells when
        local m = ns.Market()
        if scan.full and m then m.at = time() end
        return startDetail()
    end
    refreshSoon()
    C_Timer.After(0, sift)
end

-- Every browse result is the lowest buyout of its item key: the cheapest key of an item is the
-- item's price. scan.low keeps what this scan saw, so a dearer key never replaces a cheaper one.
function ns.NotePrices(results)
    local m = ns.Market()
    if not m then return end
    local day, low = ns.Today(), scan.low or {}
    scan.low = low
    for _, r in ipairs(results) do
        local key = r.itemKey
        local id, unit = key and key.itemID, tonumber(r.minPrice)
        if id and unit and unit > 0 and not (key.battlePetSpeciesID and key.battlePetSpeciesID > 0)
           and (not low[id] or unit < low[id]) then
            low[id] = unit
            ns.NotePrice(m, id, unit, tonumber(r.totalQuantity) or 0, day, time())
        end
    end
end

startSift = function()
    scan.phase, scan.sifted, scan.cands, scan.loads, scan.low = "sift", 0, {}, 0, {}
    sift()
end

-- Before the lots are valued, the materials' own lots are read (a few a scan, each at most every
-- MAT_FRESH seconds), so the disenchant list counts with what the materials sell for now.
local function startMats()
    scan.queue = {}
    if scan.de then
        local a = A()
        -- which materials this scan's browse showed on sale (a short look: a material is cheap
        -- to find by its id, and the whole market's list is left alone)
        local onSale = scan.onSale
        if not onSale and #scan.results <= ns.MAT_LOOK then
            local want = {}
            for _, id in ipairs(ns.Skin.DE_MATERIALS or {}) do want[id] = true end
            onSale = {}
            for _, r in ipairs(scan.results) do
                local id = r.itemKey and r.itemKey.itemID
                if id and want[id] then onSale[id] = true end
            end
        end
        -- the player asked for this scan: every material that is due, so its prices are today's
        local max = scan.byHand and #(ns.Skin.DE_MATERIALS or {}) or math.min(ns.MAT_STEP, ns.DetailMax(ns.Interval()))
        for _, id in ipairs(ns.MatsToRead(time(), max, onSale)) do
            local key = a.MakeItemKey and a.MakeItemKey(id) or { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
            scan.queue[#scan.queue + 1] = { id = id, key = key, mat = true }
        end
    end
    if #scan.queue == 0 then return startSift() end
    scan.phase, scan.done, scan.n = "mats", 0, #scan.queue
    nextSearch()
end

-- The gear passes (taken from DustFlip): the cheapest pages are mostly goods, and the auction
-- house of WoW Forever does not hand a browse back in price order, so gear worth disenchanting
-- is asked for by itself, one narrow query per quality and class, each read to its end (at most
-- GEAR_PAGES pages). Armour and weapons take turns, so a late page of the pass before shows by
-- its class and is left out.
local GEAR_ORDER = { 4, 2 }

local function gearPasses()
    local F = Enum and Enum.AuctionHouseFilter
    if not (F and F.UncommonQuality and F.RareQuality and F.EpicQuality) then return nil end
    local out = {}
    for _, q in ipairs({ { 2, F.UncommonQuality }, { 3, F.RareQuality }, { 4, F.EpicQuality } }) do
        for _, class in ipairs(GEAR_ORDER) do
            out[#out + 1] = { q = q[1], class = class,
                query = { searchString = "", sorts = { { sortOrder = 0, reverseSort = false } },
                          filters = { q[2] }, itemClassFilters = { { classID = class } } } }
        end
    end
    return out
end

local function passDone()
    if scan.first then
        -- every pass is valued together
        local all = scan.first
        for _, r in ipairs(scan.gear or {}) do all[#all + 1] = r end
        scan.results, scan.first, scan.gear = all, nil, nil
    end
    local x = ns.extra
    ns.extra = nil
    if x and time() - x.at <= ns.EXTRA_KEEP then
        local all = {}
        for _, r in ipairs(scan.results) do all[#all + 1] = r end
        for _, r in ipairs(x.rows) do all[#all + 1] = r end
        scan.results = all
    end
    startMats()
end

-- Is this page of the gear pass that runs? Not when most of its lots the client can tell are
-- of the other class.
local function ofPass(list, pass)
    local same, other = 0, 0
    for _, r in ipairs(list) do
        local id = r.itemKey and r.itemKey.itemID
        local class = id and instant(id)
        if class then
            if class == pass.class then same = same + 1 else other = other + 1 end
        end
    end
    return other <= same
end

-- A browse ended: `whole` when it reached the market's last lot. An enchanter's scan that read
-- only the cheapest pages goes on with the gear passes, one after another.
local function browseDone(whole)
    if scan.pass == 1 then
        scan.passes = scan.de and not whole and gearPasses() or nil
        if not scan.passes then return passDone() end
        scan.first, scan.gear, scan.known = scan.results, {}, {}
    else
        local pass = scan.passes[scan.pass - 1]
        if pass.mats then scan.onSale = {} end
        for _, r in ipairs(scan.results) do
            if pass.mats then
                local id = r.itemKey and r.itemKey.itemID
                if id then scan.onSale[id] = true end
            else
                scan.known[r] = pass
            end
            scan.gear[#scan.gear + 1] = r
        end
        -- a client that files the materials elsewhere finds none: the materials' search then
        -- goes by the prices kept, as after a browse of the whole market
        if pass.mats and next(scan.onSale) == nil then scan.onSale = nil end
    end
    local pass = scan.passes[scan.pass]
    if not pass then return passDone() end
    scan.results = {}
    scan.pass, scan.pages, scan.maxPages = scan.pass + 1, 1, ns.GEAR_PAGES
    local ok = send(A().SendBrowseQuery, pass.query)
    if not ok then return passDone() end
    local n = scan.pass
    C_Timer.After(ns.PAGE_WAIT, function()
        if scan.phase == "browse" and scan.pass == n and scan.pages == 1 and #scan.results == 0 then browseDone(false) end
    end)
    refreshSoon()
end

local function morePage()
    local a = A()
    if ns.Holding() then
        if scan.held ~= "buy" then scan.held, scan.heldAt = "buy", time() end
        local page = scan.pages
        C_Timer.After(ns.HOLD_STEP, function() if scan.phase == "browse" and scan.pages == page then morePage() end end)
        return refreshSoon()
    end
    scan.held = nil
    if not ready() then
        -- the throttle's event wakes it, the gate (someone else's query a moment ago) does not
        scan.waitReady = true
        local page = scan.pages
        C_Timer.After(ns.HOLD_STEP, function()
            if scan.phase == "browse" and scan.waitReady and scan.pages == page then morePage() end
        end)
        return
    end
    scan.waitReady = nil
    scan.pages = scan.pages + 1
    local page, pass = scan.pages, scan.pass
    local function ask(try)
        send(a.RequestMoreBrowseResults)
        C_Timer.After(ns.PAGE_WAITS[try] or ns.PAGE_WAIT, function()
            if not (scan.phase == "browse" and scan.pass == pass and scan.pages == page) then return end
            if ns.PAGE_WAITS[try + 1] and ns.atAH and not ns.Holding() then return ask(try + 1) end
            browseDone(false)
        end)
    end
    ask(1)
end

-- Browse results nobody of ours asked for (the player's own search, another addon's scan) are
-- lots all the same: they are kept and valued with the next scan (taken from DustFlip, MIT).
function ns.NoteExtra(added)
    if not ns.atAH or ns.paused or scan.phase == "browse" then return end
    local a = A()
    local list = type(added) == "table" and added or (a and a.GetBrowseResults and a.GetBrowseResults()) or {}
    local x = ns.extra
    if type(added) ~= "table" or not x or time() - x.at > ns.EXTRA_KEEP then x = { at = time(), rows = {} }; ns.extra = x end
    x.at = time()
    for _, r in ipairs(list) do
        if #x.rows >= ns.EXTRA_MAX then break end
        if type(r) == "table" and r.itemKey then x.rows[#x.rows + 1] = r end
    end
end

-- AUCTION_HOUSE_BROWSE_RESULTS_UPDATED / _ADDED while our browse runs.
-- A page adds its results (the _ADDED event brings them), so the whole list is read only once.
function ns.OnBrowse(added)
    if scan.phase ~= "browse" then return ns.NoteExtra(added) end
    local a = A()
    local pass = scan.pass > 1 and scan.passes and scan.passes[scan.pass - 1]
    if type(added) == "table" then
        if pass and not ofPass(added, pass) then return end
        for _, r in ipairs(added) do scan.results[#scan.results + 1] = r end
    else
        local list = a.GetBrowseResults() or {}
        if pass and not ofPass(list, pass) then return end
        scan.results = list
    end
    refreshSoon()
    local whole = a.HasFullBrowseResults and a.HasFullBrowseResults() or false
    if whole or scan.pages >= scan.maxPages or not a.RequestMoreBrowseResults then
        return browseDone(whole)
    end
    morePage()
end

function ns.OnThrottleReady()
    if scan.phase == "browse" and scan.waitReady then morePage() end
end

-- A new scan clears the lines that are done: what was bought is in the history, what is gone or
-- lost is no deal; the open lines stay until the scan finds them again or not.
function ns.DropDone()
    local keep = {}
    for _, line in ipairs(ns.lines) do
        if not (line.state == "bought" or line.state == "gone" or line.state == "lose") or line == ns.buy.line then
            keep[#keep + 1] = line
        end
    end
    ns.lines = keep
end

-- Starts a scan now, when nothing stands in the way. A scan reads the cheapest pages, for the
-- deals; only `whole` (the Read the whole market button) reads every page, for the prices.
function ns.Scan(force, whole)
    if not ns.atAH or ns.paused or not canScan() or scan.phase ~= "idle" then return false end
    if not force and (not ns.db.scan or time() < scan.quietUntil or ns.Holding()) then return false end
    if ns.Busy() or not ready() then return false end
    ns.DropDone()
    scan.phase, scan.pages, scan.results, scan.done, scan.n = "browse", 1, {}, 0, 0
    scan.pass, scan.first, scan.gear, scan.known, scan.passes, scan.onSale = 1, nil, nil, nil, nil, nil
    scan.de = ns.db.de ~= false and ns.Enchanter()
    scan.full = whole == true
    scan.byHand = force and true or false
    scan.maxPages = scan.full and ns.FULL_PAGES or ns.MAX_PAGES
    -- With both kinds of the vendor list off only the disenchant list is wanted: the cheapest
    -- pages of the whole market are skipped and the scan starts with the gear passes.
    -- A short browse of the enchanting materials comes first, for their prices and which of
    -- them are on sale, since the whole market's pages no longer show them.
    local passes = not scan.full and scan.de and ns.db.gear == false and ns.db.goods == false and gearPasses()
    if passes then
        table.insert(passes, 1, { mats = true, class = 7,
            query = { searchString = "", sorts = { { sortOrder = 0, reverseSort = false } }, filters = {},
                      itemClassFilters = { { classID = 7, subClassID = ns.ENCHANTING_GOODS } } } })
    end
    local query = { searchString = "", sorts = { { sortOrder = 0, reverseSort = false } }, filters = {}, itemClassFilters = {} }
    if passes then
        scan.passes, scan.first, scan.gear, scan.known = passes, {}, {}, {}
        scan.pass, scan.maxPages, query = 2, ns.GEAR_PAGES, passes[1].query
    end
    local ok = send(A().SendBrowseQuery, query)
    if not ok then scan.phase = "idle"; scan.next = time() + ns.Interval(); return false end
    C_Timer.After(ns.PAGE_WAIT, function()
        if scan.phase == "browse" and scan.pass == 1 and scan.pages == 1 and #scan.results == 0 then
            scan.phase = "idle"; scan.next = time() + ns.Interval(); refresh()
        elseif scan.phase == "browse" and passes and scan.pass == 2 and scan.pages == 1 and #scan.results == 0 then
            browseDone(false)
        end
    end)
    refresh()
    return true
end

-- Somebody else sent a query (the player in the auction window, another addon): ours waits.
-- `more` is a call for the next page of the browse that runs: the game's own result list shows
-- our browse and asks for more pages of it by itself (its refresh callback, on a short pass or a
-- scroll), so that only continues our browse and never ends the scan; the skin's gate still
-- spaces our next query from it.
function ns.OthersQuery(more)
    if ours then return end
    if more and scan.phase ~= "idle" then return end
    scan.quietUntil = time() + ns.QUIET
    if scan.phase ~= "idle" then scan.phase, scan.busy, scan.queue = "idle", nil, {} end
    if scan.next < scan.quietUntil then scan.next = scan.quietUntil end
end

function ns.StopScan()
    scan.phase, scan.busy, scan.queue, scan.waitReady = "idle", nil, {}, nil
end

-- The player stops a running scan (to buy something at once): the lines found so far stay, and
-- the next scan comes after the usual wait.
function ns.CancelScan()
    if scan.phase == "idle" then return false end
    ns.StopScan()
    scan.found, scan.ring, scan.rang, scan.held, scan.full = nil, nil, nil, nil, nil
    scan.at = time()
    scan.next = time() + ns.Interval()
    refresh()
    return true
end

function ns.Scanning() return scan.phase ~= "idle" end

-- Seconds to the next scan, or nil while one runs or scanning is off.
function ns.NextIn()
    if scan.phase ~= "idle" or not ns.db.scan then return nil end
    return math.max(0, scan.next - time())
end

-- Every second at the auction house.
function ns.Tick()
    if not ns.atAH or ns.paused then return end
    if scan.phase == "idle" and ns.db.scan and time() >= scan.next then ns.Scan() end
    refresh()
end

-- The two lists of the Deals page: "v" sells to a vendor for more, "d" disenchants for more.
ns.VIEWS = { "v", "d" }
ns.view = "v"

-- The lines on screen: those of the list shown, or of every list with view "all".
function ns.Shown(view)
    if not ns.db then return {} end
    view = view or ns.view
    local lines = {}
    for _, line in ipairs(ns.lines) do
        if (view == "all" or (line.mode or "v") == view) and (line.state or wantedLine(line)) then lines[#lines + 1] = line end
    end
    return ns.Deals(lines, ns.db.minGain, ns.Money(), ns.db.reserve, ns.FreeSlots(), ns.db.keepFree)
end

-- The lines the player clicked while another purchase ran, in click order. Each one still needs
-- a click of its own (the game buys only inside a click): the big button takes them first.
ns.queue = {}

local function tidyQueue()
    local q, live = ns.queue, {}
    for _, line in ipairs(ns.lines) do live[line] = true end
    for i = #q, 1, -1 do
        if q[i].state or not live[q[i]] or q[i] == ns.buy.line then table.remove(q, i) end
    end
end

-- The place of a line in the queue, or nil.
function ns.QueuePos(line)
    tidyQueue()
    for i, l in ipairs(ns.queue) do if l == line then return i end end
end

-- The scan waits while the player buys: a purchase runs or waits for its click, lines are queued,
-- or a buy click came less than HOLD seconds ago.
function ns.Holding()
    tidyQueue()
    if ns.Busy() or time() < (ns.holdUntil or 0) then return true end
    -- queued lines wait for the player's clicks, but a queue nobody clicks on never stops the scan
    return #ns.queue > 0 and time() < (ns.clickAt or 0) + ns.QUEUE_HOLD
end

-- The line the big button works on: the one in a purchase, else the first queued, else the best
-- one left.
function ns.Top()
    if ns.buy.line and ns.Busy() then return ns.buy.line end
    tidyQueue()
    if ns.queue[1] then return ns.queue[1] end
    for _, line in ipairs(ns.Shown()) do if not line.state then return line end end
end

-- Lines still to buy: of one list, or of both for the number on the side tab.
function ns.Open(view)
    local n = 0
    for _, line in ipairs(ns.Shown(view or "all")) do if not line.state then n = n + 1 end end
    return n
end

function ns.SetView(view)
    ns.view = view == "d" and "d" or "v"
    refresh()
end

-- ---------- buying ----------
-- The game runs a purchase only inside the player's click. A commodity takes two: the first asks
-- the price (StartCommoditiesPurchase), the second buys at it (ConfirmCommoditiesPurchase). An
-- item's lot is known after the scan, so one click buys it out (PlaceBid with the buyout). It
-- never buys a line whose price came back at or above what the vendor pays. Never call these
-- from an event or a timer.

ns.buy = { phase = "idle" }

function ns.Busy()
    local p = ns.buy.phase
    return p == "quote" or p == "ready" or p == "buying"
end

local function cancelQuote()
    local b = ns.buy
    if b.phase == "ready" and A() and A().CancelCommoditiesPurchase then pcall(A().CancelCommoditiesPurchase) end
end

local function wait(token)
    C_Timer.After(ns.QUOTE_WAIT, function()
        local b = ns.buy
        if b.token == token and (b.phase == "quote" or b.phase == "buying") then
            b.phase, b.err = "idle", "ERR_NO_ANSWER"
            refresh()
        end
    end)
end

-- Purchases sent and not yet confirmed: item lots by auction id, commodities in the order sent.
-- A confirmation that comes after the wait gave up (a lag) is still written to the history.
-- One that never got an answer is forgotten after PENDING_MAX seconds: else the next purchase's
-- confirmation would log it in place of what was really bought.
ns.PENDING_MAX = 60
ns.pending, ns.pendingC = {}, {}

local function takePendingC()
    while ns.pendingC[1] and time() - ns.pendingC[1].at > ns.PENDING_MAX do table.remove(ns.pendingC, 1) end
    return table.remove(ns.pendingC, 1)
end

local function bought(line, paid)
    local b = ns.buy
    if b.line == line then b.phase, b.line, b.quote, b.err = "idle", nil, nil, nil end
    ns.Log(line.id, line.n, paid, line.value, line.mode)
    ns.session = (ns.session or 0) + (line.value - paid)
    if (line.left or 1) > 1 then
        -- one of an item's lot is bought: the rest stays, under a new auction id the next search gives
        line.left = line.left - 1
        line.stale = true
        ns.Refetch(line)
    else
        line.state = "bought"
    end
    refresh()
end

-- Search an item again after a purchase, so the rest of its lot can be bought: the auction id
-- just bought is gone. The items wait in line while a purchase or a scan search runs; one that
-- got no answer is asked for again, REFETCH_TRIES times, then its line goes (the next scan finds
-- it anew).
ns.REFETCH_TRIES = 3
ns.refetchWants = {}

local function sameItem(a, b)
    return a.id == b.id and a.mode == b.mode and (a.key and a.key.itemSuffix) == (b.key and b.key.itemSuffix)
        and (a.key and a.key.itemLevel) == (b.key and b.key.itemLevel)
end

local refetchTimer
local function refetchAgain(c)
    c.tries = (c.tries or 0) + 1
    if c.tries < ns.REFETCH_TRIES then ns.refetchWants[#ns.refetchWants + 1] = c
    else
        for i = #ns.lines, 1, -1 do
            if ns.lines[i].stale and sameItem(ns.lines[i], c) then table.remove(ns.lines, i) end
        end
        refresh()
    end
end

function ns.RefetchNext()
    local c = ns.refetchWants[1]
    if not c or not ns.atAH or ns.paused or ns.refetch then return end
    local a = A()
    if ns.Busy() or scan.busy or not ready() or not (a and a.SendSearchQuery) then
        if refetchTimer then return end
        refetchTimer = true
        C_Timer.After(ns.HOLD_STEP, function() refetchTimer = nil; ns.RefetchNext() end)
        return
    end
    table.remove(ns.refetchWants, 1)
    ns.refetch = c
    local function again()
        if ns.refetch ~= c then return end
        ns.refetch = nil
        refetchAgain(c)
        ns.RefetchNext()
    end
    if not send(a.SendSearchQuery, c.key, { { sortOrder = 0, reverseSort = false } }, true) then return again() end
    C_Timer.After(ns.SEARCH_WAIT, again)
end

function ns.Refetch(line)
    local want = { id = line.id, key = line.key, sell = line.sellEach, mode = line.mode, cap = line.cap, level = line.level }
    for i, c in ipairs(ns.refetchWants) do
        if sameItem(c, want) then ns.refetchWants[i] = want; return ns.RefetchNext() end
    end
    ns.refetchWants[#ns.refetchWants + 1] = want
    ns.RefetchNext()
end

-- A click on a line (or the big button on the top line). While another purchase runs or waits
-- for its second click, a click on a line queues it (again: takes it out of the queue).
function ns.Click(line)
    local b = ns.buy
    if not line or line.state or line.stale or not ns.atAH or ns.paused or not A() then return end
    ns.holdUntil = time() + ns.HOLD
    ns.clickAt = time()
    if ns.Busy() and b.line ~= line then
        local pos = ns.QueuePos(line)
        if pos then table.remove(ns.queue, pos) else ns.queue[#ns.queue + 1] = line end
        return refresh()
    end
    if b.phase == "quote" or b.phase == "buying" then return end
    -- the auction house still answers the scan's last question: this click cannot buy yet
    if not ready() then
        if not ns.QueuePos(line) then table.insert(ns.queue, 1, line) end
        b.err, b.errLine = "ERR_WAIT", line
        return refresh()
    end
    local pos = ns.QueuePos(line)
    if pos then table.remove(ns.queue, pos) end
    b.err = nil
    if not ns.Fits(line, ns.Money(), ns.db.reserve, ns.FreeSlots(), ns.db.keepFree) then
        b.err, b.errLine = "ERR_ROOM", line
        refresh()
        return
    end
    -- the last guard: an item's click pays for one, and that one must sell to a vendor for more
    -- (or, bought to disenchant, cost less than its limit at the materials' prices of now)
    if line.mode == "d" then revalue(line) end
    if line.kind == "i" and (line.pay or line.cost) >= (line.cap or line.sellEach or line.value) then
        line.state = "lose"
        return refresh()
    end
    local token = {}
    b.token = token
    if line.kind == "i" then
        if not A().PlaceBid then return end
        b.phase, b.line = "buying", line
        if not pcall(A().PlaceBid, line.auction, line.pay) then b.phase, b.err = "idle", "ERR_BUY"
        else ns.pending[line.auction] = line; wait(token) end
    elseif b.phase == "ready" then
        b.phase = "buying"
        if not pcall(A().ConfirmCommoditiesPurchase, line.id, line.n) then b.phase, b.err = "idle", "ERR_BUY"
        else
            ns.pendingC[#ns.pendingC + 1] = { line = line, total = b.quote and b.quote.total or line.cost, at = time() }
            wait(token)
        end
    else
        if not A().StartCommoditiesPurchase then return end
        b.phase, b.line, b.quote = "quote", line, nil
        if not pcall(A().StartCommoditiesPurchase, line.id, line.n) then b.phase, b.err = "idle", "ERR_START" else wait(token) end
    end
    b.errLine = b.err and line or nil
    refresh()
end

-- Errors that say nothing about the lot: too little money, a busy auction house.
local LOT_STAYS = { "NotEnoughMoney", "IsBusy", "Unavailable", "DatabaseError" }
local function lotStays(err)
    local kinds = Enum and Enum.AuctionHouseError
    if err == nil or type(kinds) ~= "table" then return false end
    for _, k in ipairs(LOT_STAYS) do if kinds[k] == err then return true end end
    return false
end

function ns.OnAuction(event, a1, a2)
    local b, line = ns.buy, ns.buy.line
    if event == "COMMODITY_PRICE_UPDATED" then
        if b.phase ~= "quote" or not line then return end
        local total = tonumber(a2) or 0
        if total >= line.value then
            -- dearer now than the vendor pays: never buy it
            b.phase = "ready"
            cancelQuote()
            b.phase, b.line, b.quote = "idle", nil, nil
            line.state = "lose"
        else
            b.phase, b.quote = "ready", { unit = a1 or 0, total = total }
            -- a price nobody confirms lets the scan go on after a while
            local token = b.token
            C_Timer.After(ns.READY_WAIT, function()
                if b.token == token and b.phase == "ready" then
                    cancelQuote()
                    b.phase, b.line, b.quote = "idle", nil, nil
                    refresh()
                end
            end)
        end
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        if b.phase == "quote" and line then line.state = "gone"; b.phase, b.line = "idle", nil end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        local p = takePendingC()
        if p then bought(p.line, p.total) end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        local p = takePendingC()
        if p and b.phase == "buying" and line == p.line then b.phase, b.err, b.errLine = "idle", "ERR_BUY", line end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local l = a1 and ns.pending[a1]
        if l then ns.pending[a1] = nil; bought(l, l.pay or l.cost) end
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        -- the lot is gone or cannot be bought
        if b.phase == "buying" and line and line.kind == "i" then
            ns.pending[line.auction] = nil
            b.phase, b.line = "idle", nil
            if lotStays(a1) then b.err, b.errLine = "ERR_BUY", line
            elseif (line.left or 1) > 1 then
                -- somebody took one first: the rest has a new id, which a new search tells
                line.stale = true
                ns.Refetch(line)
            else line.state = "gone" end
        end
    end
    refresh()
end

-- ---------- history and selling ----------
-- db.history: { at, id, n, paid, value, sold, keep }, newest first. db.owed[char][id]: units
-- bought here to sell to a vendor. db.came[char][id] = { have, seen }: how many of them came into the
-- bags and are still there, and what the bags held of the item at the last look.

-- A purchase goes into the history. One bought to sell to a vendor is owed to the next vendor;
-- one bought to disenchant (mode "d") is the player's to disenchant, never sold by the module.
function ns.Log(id, n, paid, value, mode)
    local h = ns.db.history
    table.insert(h, 1, { at = time(), id = id, n = n, paid = paid, value = value, sold = 0, who = charKey(),
                         de = mode == "d" or nil })
    while #h > ns.HISTORY_MAX do table.remove(h) end
    if mode == "d" then return end
    local o = ns.Owed()
    o[id] = (o[id] or 0) + n
end

function ns.Owed()
    local key = charKey()
    ns.db.owed[key] = ns.db.owed[key] or {}
    return ns.db.owed[key]
end

local function came()
    local key = charKey()
    ns.db.came[key] = ns.db.came[key] or {}
    return ns.db.came[key]
end

local function lower(t, id, n)
    if not t[id] then return end
    t[id] = t[id] - n
    if t[id] <= 0 then t[id] = nil end
end

-- What was bought here can be sold only once it is in the bags: until then the bags hold the
-- player's own units of the same item. So an arrival counts only when the player took an auction
-- purchase out of the mailbox and the bags gained the item right after; whatever leaves the bags
-- other than by our sale (used, mailed, banked, sold by hand) counts as ours. In doubt nothing is
-- offered.
ns.ARRIVE = 10 -- seconds between the take from the letter and the bags
local coming = {} -- item id -> { n, at }: taken from auction letters, not yet seen in the bags

local settleSale -- below, with the sale

function ns.SyncBags(fresh)
    if not ns.db then return end
    settleSale()
    local o, c = ns.Owed(), came()
    for id in pairs(c) do if not o[id] then c[id] = nil end end
    if next(o) == nil then return end
    local count, now = ns.Skin.Bags(fresh).count, time()
    if next(count) == nil then return end -- the bags are not loaded yet, or not any more
    for id, owed in pairs(o) do
        local n, e = count[id] or 0, c[id]
        if not e then e = { have = 0, seen = n }; c[id] = e end
        local gain, w = n - e.seen, coming[id]
        e.seen = n
        if gain > 0 and w and now - w.at <= ns.ARRIVE then
            e.have = e.have + math.min(gain, w.n)
            w.n = w.n - gain
            if w.n <= 0 then coming[id] = nil end
        elseif gain < 0 then
            local lost = math.min(-gain, e.have)
            e.have, owed = e.have - lost, owed - lost
            o[id] = owed > 0 and owed or nil
        end
        e.have = math.min(e.have, math.max(0, owed))
    end
end

-- A letter that brings an auction purchase, told by its invoice or its subject; the letter of an
-- auction that ended without a buyer brings the player's own item back.
local function isPurchase(index)
    if GetInboxHeaderInfo then
        local ok, _, _, _, subject, _, _, _, _, _, _, _, canReply = pcall(GetInboxHeaderInfo, index)
        if ok and not secret(canReply) and canReply then return false end
        if ok and AUCTION_WON_MAIL_SUBJECT and ns.Skin.FormatMatch(AUCTION_WON_MAIL_SUBJECT, subject, true) then return true end
    end
    if not GetInboxInvoiceInfo then return false end
    if GetInboxText then pcall(GetInboxText, index) end -- the invoice is read once the letter was opened
    local ok, kind = pcall(GetInboxInvoiceInfo, index)
    return ok and not secret(kind) and kind == "buyer"
end

-- The player took one attachment of a letter, or (attach nil) all of them.
function ns.MailArrive(index, attach)
    if ns.paused or not ns.db or type(index) ~= "number" or not GetInboxItem then return end
    local o = ns.Owed()
    if next(o) == nil or not isPurchase(index) then return end
    ns.SyncBags(true) -- what the bags hold before it comes
    for i = attach or 1, attach or ATTACHMENTS_MAX_RECEIVE or 16 do
        local ok, _, id, _, n = pcall(GetInboxItem, index, i)
        if ok and not secret(id) and not secret(n) and id and o[id] and num(n) and n > 0 then
            local w = coming[id]
            if w and time() - w.at > ns.ARRIVE then w = nil end
            coming[id] = { n = (w and w.n or 0) + n, at = time() }
        end
    end
end

-- A letter lives 30 days: a purchase that neither came into the bags nor was sold by then never
-- will, so it stops being owed.
ns.OWED_KEEP = 31 * 86400
function ns.PruneOwed()
    local o, c, key, open = ns.Owed(), came(), charKey(), {}
    for _, e in ipairs(ns.db.history) do
        if e.who == key and not e.keep and not e.de and time() - e.at < ns.OWED_KEEP then
            open[e.id] = (open[e.id] or 0) + math.max(0, e.n - e.sold)
        end
    end
    for id, n in pairs(o) do
        n = math.min(n, (open[id] or 0) + (c[id] and c[id].have or 0))
        o[id] = n > 0 and n or nil
    end
end

-- n units of id were sold to a vendor: the oldest entries of this character count them.
local function markSold(id, n)
    local h, key = ns.db.history, charKey()
    for i = #h, 1, -1 do
        local e = h[i]
        if n <= 0 then break end
        if e.id == id and e.who == key and not e.keep and not e.de and e.sold < e.n then
            local take = math.min(n, e.n - e.sold)
            e.sold, n = e.sold + take, n - take
        end
    end
end

-- A history line the player keeps for themselves: no longer sold.
function ns.Keep(e)
    if not e or e.keep or e.de or e.who ~= charKey() then return end
    e.keep = true
    local c = came()[e.id]
    if c then c.have = math.max(0, c.have - (e.n - e.sold)) end
    lower(ns.Owed(), e.id, e.n - e.sold)
    refresh()
end

-- The bag slots holding what this character bought to sell: { bag, slot, id, n }, and the copper
-- a vendor pays for them.
function ns.ToSell()
    ns.SyncBags(true)
    local out, worth, left = {}, 0, {}
    for id, e in pairs(came()) do left[id] = e.have end
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, numSlots(bag) do
            local id, count = slotItem(bag, slot)
            if id and left[id] and left[id] >= (count or 1) and not protected(id) then
                left[id] = left[id] - (count or 1)
                out[#out + 1] = { bag = bag, slot = slot, id = id, n = count or 1 }
                local _, _, _, sell = ns.ItemInfo(id)
                worth = worth + (sell or 0) * (count or 1)
            end
        end
    end
    return out, worth
end

-- Sells what was bought here, a step of SELL_STEP slots at a time while the vendor is open. The
-- server drops a sale it gets while busy (the slot unlocks and still holds the item), so a slot
-- counts as sold only once it no longer holds its item; a refused one is tried again, up to
-- ns.SELL_TRIES times, and a locked one waits.
ns.SELL_TRIES, ns.SELL_STALL = 5, 24
local sale
-- Merchant learns from what the player sells by hand: while the counter it shares is above 0, a
-- sale is an addon's own.
local function endSale()
    local shared = sale.shared
    sale = nil
    if shared then shared.sales = math.max(0, (tonumber(shared.sales) or 0) - 1) end
end

-- The slots of the running sale that emptied: sold, and no longer owed.
function settleSale()
    if not sale then return false end
    local o, c, moved = ns.Owed(), came(), false
    for key, p in pairs(sale.tried) do
        if slotItem(p.bag, p.slot) ~= p.id then
            lower(o, p.id, p.n)
            local e = c[p.id]
            if e then e.have, e.seen = math.max(0, e.have - p.n), math.max(0, e.seen - p.n) end
            markSold(p.id, p.n)
            sale.tried[key], sale.moved, moved = nil, true, true
        end
    end
    return moved
end

function ns.Sell()
    if not ns.atVendor or ns.paused or sale then return end
    local shared = type(GulliJunkShared) == "table" and GulliJunkShared or nil
    if shared then shared.sales = (tonumber(shared.sales) or 0) + 1 end
    sale = { tried = {}, gaveUp = {}, idle = 0, shared = shared }
    local function step()
        -- what went before the vendor closed is counted too
        settleSale()
        local moved = sale.moved -- also what a bag event settled since the last step
        sale.moved = nil
        for key, p in pairs(sale.tried) do
            local _, _, locked = slotItem(p.bag, p.slot)
            if not locked and p.tries >= ns.SELL_TRIES then
                sale.tried[key], sale.gaveUp[key] = nil, true
            end
        end
        if not ns.atVendor or ns.paused then endSale(); refresh(); return end
        local used = 0
        for _, s in ipairs((ns.ToSell())) do
            if used >= ns.SELL_STEP then break end
            local key = s.bag .. ":" .. s.slot
            local p = sale.tried[key]
            local _, _, locked = slotItem(s.bag, s.slot)
            if not locked and not sale.gaveUp[key] and (not p or p.tries < ns.SELL_TRIES) then
                if not p then
                    p = { bag = s.bag, slot = s.slot, id = s.id, n = s.n, tries = 0 }
                    sale.tried[key] = p
                end
                useItem(s.bag, s.slot)
                p.tries, used, moved = p.tries + 1, used + 1, true
            end
        end
        refresh()
        if used == 0 and next(sale.tried) == nil then endSale(); return end
        sale.idle = moved and 0 or sale.idle + 1
        if sale.idle >= ns.SELL_STALL then endSale(); return end
        C_Timer.After(0.3, step)
    end
    step()
end

function ns.OfferSale()
    ns.FixGroupedHistory()
    local list, worth = ns.ToSell()
    if #list == 0 then return end
    if ns.db.sell then return ns.Sell() end
    if ns.Skin and ns.Skin.Toast then
        ns.Skin.Toast({ key = "sell", icon = "Interface\\Icons\\INV_Misc_Coin_02", title = L.SELL_TITLE:format(#list),
                        text = L.SELL_TEXT:format(ns.Skin.MoneyText(worth)), seconds = 0,
                        buttons = { { text = L.SELL, primary = true, onClick = function() ns.Sell() end } } })
    end
end

ns.PERIODS = { "day", "week", "all" }
local PERIOD_SECONDS = { day = 86400, week = 7 * 86400 }
-- The history in a period and its totals: profit (value less paid), paid, count.
-- Before 1.4.1 a click on an item's lot (one item bought) was logged as the whole lot: n of them,
-- worth n at a vendor. An item that does not stack was bought one at a time, so such an entry is
-- one item, worth one, and the owed count drops by the rest. Runs until every such item's
-- data was there (`db.groupFix`).
function ns.FixGroupedHistory()
    local db = ns.db
    if not db or db.groupFix then return end
    local done = true
    for _, e in ipairs(db.history or {}) do
        if (e.n or 1) > 1 and not e.fixed then
            local name, _, _, _, stack = ns.ItemInfo(e.id)
            if not name then done = false
            else
                if stack == 1 then
                    local extra = e.n - 1
                    e.value = math.floor(e.value / e.n + 0.5)
                    e.n, e.sold = 1, math.min(e.sold or 0, 1)
                    local o = db.owed and db.owed[e.who]
                    if o and o[e.id] then
                        o[e.id] = o[e.id] - extra
                        if o[e.id] <= 0 then o[e.id] = nil end
                    end
                end
                e.fixed = true
            end
        end
    end
    if done then db.groupFix = 1 end
end

function ns.History(period)
    ns.FixGroupedHistory()
    local out, paid, value = {}, 0, 0
    local since = PERIOD_SECONDS[period] and (time() - PERIOD_SECONDS[period]) or nil
    for _, e in ipairs(ns.db and ns.db.history or {}) do
        if not since or e.at >= since then
            out[#out + 1] = e
            if not e.keep then paid, value = paid + e.paid, value + e.value end
        end
    end
    return out, { count = #out, paid = paid, profit = value - paid,
                  pct = paid > 0 and math.floor((value - paid) * 100 / paid + 0.5) or 0 }
end

-- What disenchanting really gave (taken from DustFlip's log of real yields, MIT; see Prices.lua):
-- Gulli Bag Space logs each disenchant made through its key or button, and a purchase of the
-- Disenchant list takes the disenchants of its item made after it, the oldest purchase first, a
-- disenchant counted once. Returns purchase -> { n, mats = { { item, count }, ... }, worth (what
-- the materials bring at the auction now less its cut; nil while one has no price) }, and
-- whether Bag Space answered at all.
function ns.Yields()
    local out = {}
    local ok, log = pcall(function()
        local api = GulliBagSpace
        return type(api) == "table" and type(api.Disenchants) == "function" and api.Disenchants() or nil
    end)
    if not ok or type(log) ~= "table" then return out, false end
    local by = {}
    for _, d in ipairs(log) do
        if type(d) == "table" and type(d.id) == "number" and type(d.at) == "number" and type(d.mats) == "table" then
            by[d.id] = by[d.id] or {}
            table.insert(by[d.id], d)
        end
    end
    for _, list in pairs(by) do table.sort(list, function(a, b) return a.at < b.at end) end
    local h = ns.db and ns.db.history or {}
    for i = #h, 1, -1 do
        local e = h[i]
        local list = type(e) == "table" and e.de and by[e.id]
        if list then
            local y, k = nil, 1
            while k <= #list and (not y or y.n < (tonumber(e.n) or 1)) do
                local d = list[k]
                if d.at >= (tonumber(e.at) or 0) then
                    y = y or { n = 0, mats = {}, by = {} }
                    y.n = y.n + 1
                    for _, m in ipairs(d.mats) do
                        if type(m) == "table" and type(m[1]) == "number" then
                            if not y.by[m[1]] then
                                y.by[m[1]] = { m[1], 0 }
                                y.mats[#y.mats + 1] = y.by[m[1]]
                            end
                            y.by[m[1]][2] = y.by[m[1]][2] + (tonumber(m[2]) or 0)
                        end
                    end
                    table.remove(list, k)
                else
                    k = k + 1
                end
            end
            if y then
                local worth = 0
                for _, m in ipairs(y.mats) do
                    local price = ns.MatPrice(m[1])
                    if not price then worth = nil break end
                    worth = worth + price * m[2] * ns.DE_CUT
                end
                y.worth, y.by = worth and math.floor(worth + 0.5) or nil, nil
                out[e] = y
            end
        end
    end
    return out, true
end

-- ---------- purchases found in the mail, and the real gain ----------
-- Taken from DustFlip (MIT; see Prices.lua): gear bought at the auction comes by mail, and the
-- letter's invoice says what was paid. A purchase our Buy button made is only counted as taken
-- (`got`); gear bought in another window (the game's, another addon's) for less than its
-- disenchant gives joins the history as a disenchant purchase marked `ext`, so the real gain
-- counts it too. Anything else in the mail is none of ours: never logged, never owed to a vendor.
ns.MAIL_SAME = 3 -- seconds in which the same letter is one take

function ns.MailTake(index, attach)
    local db = ns.db
    if ns.paused or not db or not db.de or type(index) ~= "number" or not GetInboxInvoiceInfo then return end
    if not ns.Enchanter() then return end
    if GetInboxText then pcall(GetInboxText, index) end -- the invoice is read once the letter was opened
    local ok, kind, _, _, bid, buyout = pcall(GetInboxInvoiceInfo, index)
    if not ok or secret(kind) or kind ~= "buyer" then return end
    local paid = (type(bid) == "number" and not secret(bid) and bid > 0) and bid or buyout
    if type(paid) ~= "number" or secret(paid) or paid <= 0 then return end
    attach = tonumber(attach) or 1
    local id, n, _
    if GetInboxItem then
        local ok2, _, itemID, _, count = pcall(GetInboxItem, index, attach)
        if ok2 and not secret(itemID) and not secret(count) then id, n = tonumber(itemID), tonumber(count) end
    end
    local link = GetInboxItemLink and GetInboxItemLink(index, attach)
    if type(link) ~= "string" or secret(link) then link = nil end
    id = id or (link and tonumber(link:match("item:(%d+)")))
    if not id or (n or 1) > 1 then return end -- gear does not stack
    local name, q, _, _, _, class, level, sub, loc = ns.ItemInfo(link or id, true)
    if not name or not ns.GEAR_CLASSES[class or -1] then return end
    -- one letter, one take, whatever calls took it
    ns.mailTaken = ns.mailTaken or {}
    local key, now = index .. ":" .. id .. ":" .. paid, GetTime and GetTime() or time()
    if ns.mailTaken[key] and now - ns.mailTaken[key] < ns.MAIL_SAME then return end
    ns.mailTaken[key] = now
    -- ours: the oldest purchase of this item at this price that is not all taken yet
    local h = db.history
    for i = #h, 1, -1 do
        local e = h[i]
        if type(e) == "table" and e.de and e.id == id and (tonumber(e.got) or 0) < (tonumber(e.n) or 1)
           and not e.ext and math.abs(math.floor((tonumber(e.paid) or 0) / math.max(1, tonumber(e.n) or 1)) - paid) <= 1 then
            e.got = (tonumber(e.got) or 0) + 1
            return "ours"
        end
    end
    local worth = ns.DisenchantFloor(q, level, ns.MatPrice, class, { id = id, sub = sub, loc = loc })
    if not worth or paid >= worth then return end
    table.insert(h, 1, { at = time(), id = id, n = 1, paid = paid, value = worth, sold = 0, who = charKey(),
                         de = true, ext = true, got = 1 })
    while #h > ns.HISTORY_MAX do table.remove(h) end
    refresh()
    return "new"
end

-- What a period's purchases really brought so far: a vendor sale counts its sold units, a
-- disenchant what its materials are worth at the auction now less the cut (ns.Yields). Returns
-- { gain, paid (of the units counted), n (units counted), open (paid for the units still waiting) }.
function ns.RealGain(list, yields)
    local gain, paid, n, open = 0, 0, 0, 0
    yields = yields or ns.Yields()
    for _, e in ipairs(list or {}) do
        if type(e) == "table" and not e.keep then
            local units, cost = math.max(1, tonumber(e.n) or 1), tonumber(e.paid) or 0
            local done, got = 0, 0
            if e.de then
                local y = yields[e]
                if y and y.worth then done, got = math.min(y.n, units), y.worth end
            else
                done = math.min(tonumber(e.sold) or 0, units)
                got = (tonumber(e.value) or 0) * done / units
            end
            local part = cost * done / units
            gain, paid, n, open = gain + got - part, paid + part, n + done, open + cost - part
        end
    end
    return { gain = math.floor(gain + 0.5), paid = math.floor(paid + 0.5), n = n, open = math.floor(open + 0.5) }
end

-- ---------- settings ----------

function ns.SetPref(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if key == "scan" and value and ns.atAH then scan.next = math.min(scan.next, time()) end
    if key == "interval" and scan.phase == "idle" then scan.next = math.min(scan.next, time() + ns.Interval()) end
    refresh()
end

-- ---------- events ----------

local function listen(frame, events)
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    for _, e in ipairs(events) do
        if not valid or valid(e) then pcall(frame.RegisterEvent, frame, e) end
    end
end

local hooked = false
local function hookQueries()
    local a = A()
    if hooked or not a or not hooksecurefunc then return end
    hooked = true
    for _, fn in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "RequestMoreBrowseResults" }) do
        local more = fn == "RequestMoreBrowseResults"
        if a[fn] then pcall(hooksecurefunc, a, fn, function() ns.OthersQuery(more) end) end
    end
end

local ticker
local function letGo()
    local b = ns.buy
    b.phase, b.line, b.quote = "idle", nil, nil
    ns.queue, ns.holdUntil = {}, 0
end

-- The auction house or a vendor opened; also when the hub's switch starts the module there.
function ns.AuctionOpened()
    ns.atAH, ns.wasAH = true, nil
    ns.neutral = ns.NeutralHouse() or nil
    hookQueries()
    scan.next = time() + 1 -- a moment for the auction window to settle
    if not ticker and C_Timer.NewTicker then ticker = C_Timer.NewTicker(1, ns.Tick) end
    if ns.db.auto and ns.ShowAtAH then ns.ShowAtAH() end
    refresh()
end

function ns.VendorOpened()
    ns.atVendor, ns.wasVendor = true, nil
    ns.OfferSale()
end

-- The hub's switch: everything stops at once, and starts again where the player stands.
function ns.Pause(on)
    ns.paused = on and true or false
    if on then
        ns.StopScan()
        cancelQuote()
        letGo()
        ns.refetch = nil
        if ns.HideAtAH then ns.HideAtAH() end
    elseif ns.db then
        if ns.wasAH then ns.AuctionOpened() elseif ns.atAH then ns.RefetchNext() end
        if ns.wasVendor then ns.VendorOpened() end
    end
end

-- The auction house closed (or the player walked away): scanning and buying stop, the window goes.
function ns.AuctionClosed()
    ns.atAH, ns.wasAH = false, nil
    ns.neutral = nil
    ns.extra = nil
    ns.noDeal = {}
    ns.StopScan()
    if ticker then ticker:Cancel(); ticker = nil end
    letGo()
    ns.refetch, ns.refetchWants = nil, {}
    if ns.HideAtAH then ns.HideAtAH() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliVendorFlipDB) ~= "table" then GulliVendorFlipDB = {} end
        ns.db = GulliVendorFlipDB
        ns.Migrate(ns.db)
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        if ns.Skin.AuctionWatch then ns.Skin.AuctionWatch() end -- our searches wait for the game's own
        ns.MendData(ns.db)
        for _, m in pairs(ns.db.markets) do ns.PrunePrices(m, ns.Today()) end
        -- the old name keys move to the GUID once the game gives it
        ns.MoveOldKeys()
        self:RegisterEvent("PLAYER_LOGIN")
        listen(self, { "AUCTION_HOUSE_SHOW", "MERCHANT_SHOW",
                       "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
                       "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
                       "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
                       "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
                       "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
                       "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
                       "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED" })
        -- every way a place closes, walking away too; also while paused
        if ns.Skin and ns.Skin.ClosesWith then
            ns.Skin.ClosesWith("auction", ns.AuctionClosed)
            ns.Skin.ClosesWith("merchant", function() ns.atVendor, ns.wasVendor = false, nil end)
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        ns.MoveOldKeys()
        ns.PruneOwed()
        ns.Skin.OnBags("VendorFlip", function() if not ns.paused then ns.SyncBags() end end)
        if hooksecurefunc and not ns.mailHooked then
            ns.mailHooked = true
            for _, fn in ipairs({ "TakeInboxItem", "AutoLootMailItem" }) do
                if _G[fn] then
                    pcall(hooksecurefunc, fn, function(i, a)
                        ns.MailTake(i, a)
                        ns.MailArrive(i, fn == "TakeInboxItem" and (tonumber(a) or 1) or nil)
                    end)
                end
            end
        end
        return
    end
    if ns.paused then
        -- a purchase already sent is still written down, and the place is remembered
        if event == "AUCTION_HOUSE_SHOW" then ns.wasAH = true
        elseif event == "MERCHANT_SHOW" then ns.wasVendor = true
        elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "COMMODITY_PURCHASE_FAILED"
            or event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then ns.OnAuction(event, a1, a2) end
        return
    end
    if event == "AUCTION_HOUSE_SHOW" then
        ns.AuctionOpened()
    elseif event == "MERCHANT_SHOW" then
        ns.VendorOpened()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        ns.OnBrowse()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        ns.OnBrowse(a1)
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        ns.OnThrottleReady()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
        ns.OnSearch(event, a1)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_MONEY" or event == "GET_ITEM_INFO_RECEIVED" then
        if ns.atAH then refreshSoon() end
    else
        ns.OnAuction(event, a1, a2)
    end
end)

-- ---------- slash command and hub ----------

SLASH_GULLIVENDORFLIP1 = "/gvf"
SlashCmdList.GULLIVENDORFLIP = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "scan" then ns.Scan(true) return end
    if ns.Toggle then ns.Toggle() end
end
function GulliVendorFlip_Toggle() if ns.Toggle then ns.Toggle() end end

ns.OPT_ICON = {
    scan = "Interface\\Icons\\INV_Misc_Spyglass_03",
    auto = "Interface\\Minimap\\Tracking\\Auctioneer",
    sell = "Interface\\Icons\\INV_Misc_Coin_02",
    sound = "Interface\\Icons\\INV_Misc_Bell_01",
    prices = "Interface\\Icons\\INV_Misc_Book_09",
    de = "Interface\\Icons\\INV_Enchant_Disenchant",
    minGain = "Interface\\Icons\\INV_Misc_Coin_01",
    reserve = "Interface\\Icons\\INV_Misc_Bag_11",
    keepFree = "Interface\\Icons\\INV_Misc_Bag_08",
    gear = "Interface\\Icons\\INV_Chest_Chain_05",
    goods = "Interface\\Icons\\INV_Misc_Herb_07",
    soundAt = "Interface\\Icons\\INV_Misc_Coin_04",
    interval = "Interface\\Icons\\INV_Misc_PocketWatch_01",
}

local function option(key)
    return { label = L["OPT_" .. key], icon = ns.OPT_ICON[key], tip = L["TIP_" .. key],
             get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) ns.SetPref(key, on and true or false) end }
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliVendorFlipDB", keys = ns.DEFAULTS } } end,
        key = "VendorFlip",
        icon = "Interface\\AddOns\\Gulli-VendorFlip\\icon",
        slash = "/gvf",
        category = "Items",
        open = function() if ns.Toggle then ns.Toggle() end end,
        window = function() return ns.Window and ns.Window() end,
        options = { option("scan"), option("auto"), option("sell") },
        pause = ns.Pause,
        summary = function()
            if not ns.db then return nil end
            local _, sum = ns.History("day")
            if sum.count == 0 then return nil end
            return L.SUMMARY:format(ns.Skin and ns.Skin.MoneyText(sum.profit, true) or tostring(sum.profit)), ns.OPT_ICON.sell
        end,
        reset = function()
            if not ns.db then return end
            for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
            refresh()
        end,
    })
end
