-- Where the gold comes from and what it goes on, day by day and per character
-- (GulliFarmTrackDB.gold), and what each auction brought once its money arrived
-- (GulliFarmTrackDB.sold). It only reads the game. A change of the purse gets its reason from the
-- game's own calls and events ("hints": a letter's money, a quest's reward, a repair) by the exact
-- amount, else from the window that is open or what the player just did. UI: GoldUI.lua.
--
-- The matching of a change with its reason by the exact amount, the marks on a run (solo, group,
-- buffs), the numbers by mob, the way walked and the result of a run are adapted from Murgold:
--
--   MIT License
--
--   Copyright (c) 2026 bedhev-spec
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

ns.GOLD_IN = { "ah", "loot", "vendor", "quest", "mail", "other" }
ns.GOLD_OUT = { "ah", "trainer", "repair", "vendor", "fees", "flight", "other" }
ns.GOLD_PERIODS = { "session", "today", "week", "month" }
ns.GOLD_KEEP = 62 -- days kept
ns.GOLD_CHART = 14 -- days of the chart
ns.SALES_MAX = 1000
ns.AH_CUT = 0.05

local WAIT = 3 -- seconds a change waits for its reason
local SLOW = 10 -- a letter's money and a flight's price come later than their click

local secret = ns.Game.Secret
local function plainNum(v) return not secret(v) and type(v) == "number" and v == v and v < math.huge and v > -math.huge end
local function plainStr(v) return not secret(v) and type(v) == "string" and v ~= "" end
local function num(v) return plainNum(v) and v or 0 end
local function mono() return GetTime and GetTime() or time() end

local changes, hints = {}, {} -- { d, at, why } and { amount, parts, at, till, sale }
local did = {} -- what the player just did: loot, quest, taxi, trainer, post, buy -> when

function ns.DayKey(t) return date("%Y%m%d", t or time()) end

-- The book ---------------------------------------------------------------------------------------

local function sums(t)
    if type(t.i) ~= "table" then t.i = {} end
    if type(t.o) ~= "table" then t.o = {} end
    return t
end

local function myBook()
    local key, c = ns.CharKey()
    local db = ns.db
    if not (key and db) then return nil end
    if type(db.gold) ~= "table" then db.gold = {} end
    local b = db.gold[key]
    if type(b) ~= "table" then b = {}; db.gold[key] = b end
    if type(b.days) ~= "table" then b.days = {} end
    b.name, b.class = c.full or c.name, c.class
    return b
end

local function prune(days)
    local keys = {}
    for k in pairs(days) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for i = 1, #keys - ns.GOLD_KEEP do days[keys[i]] = nil end
end

local function book(side, reason, copper, at)
    if copper <= 0 then return end
    local function add(t)
        sums(t)
        if side == "own" then t.own = num(t.own) + copper
        else t[side][reason] = num(t[side][reason]) + copper end
    end
    local b = myBook()
    if b then
        local k = ns.DayKey(at)
        if type(b.days[k]) ~= "table" then
            b.days[k] = {}
            prune(b.days)
        end
        add(b.days[k])
    end
    local s = ns.s
    if s and s.paused ~= "manual" then
        if type(s.gold) ~= "table" then s.gold = {} end
        add(s.gold)
    end
end

-- Reasons ----------------------------------------------------------------------------------------

local function since(what, span) return did[what] ~= nil and mono() - did[what] <= (span or WAIT) end

-- What the player just did, for a change no hint explains.
function ns.GoldDid(what)
    did[what] = mono()
    -- of posting and buying at the auction the last one counts
    if what == "post" then did.buy = nil elseif what == "buy" then did.post = nil end
end

-- The reason of a change by the window that is open (or closed a moment ago) and what was done.
local function guess(d)
    local late = GetTime and GetTime() < (ns.quietUntil or 0) and ns.quietWhat or nil
    -- a flag whose close event never came is no open window
    local function at(what) return ns.busy[what] and ns.StillOpen(what) ~= false or late == what end
    if d > 0 then
        if at("merchant") then return "vendor" end
        if at("mail") then return "mail" end
        if at("trade") or at("auction") then return "other" end
        if since("loot") then return "loot" end
        if since("quest") then return "quest" end
        return "other"
    end
    if at("merchant") then return "vendor" end
    if at("auction") then return since("post") and "fees" or "ah" end
    if at("mail") then return "fees" end
    if at("trade") then return "other" end
    if did.trainerOpen or since("trainer") then return "trainer" end
    if since("taxi", SLOW) then return "flight" end
    return "other"
end

local function bookChange(c)
    if c.d == 0 then return end
    book(c.d > 0 and "i" or "o", c.why, math.abs(c.d), c.day)
end

local function bookHint(h, at)
    for reason, copper in pairs(h.parts) do
        if reason == "own" then
            -- between the player's own characters: neither earned nor spent, noted on the sender's side
            if h.amount < 0 then book("own", nil, copper, at) end
        else
            book(h.amount > 0 and "i" or "o", reason, copper, at)
        end
    end
    if h.sale then ns.NoteSale(h.sale, at) end
end

-- One change against the hints: one of the same amount, or several in a row that add up to it
-- (a mail addon takes letters faster than the purse tells).
local function match(c)
    for i, h in ipairs(hints) do
        if h.amount == c.d then
            table.remove(hints, i)
            bookHint(h, c.day)
            return true
        end
    end
    for i = 1, #hints do
        local sum = 0
        for j = i, #hints do
            sum = sum + hints[j].amount
            if sum == c.d then
                for _ = i, j do bookHint(table.remove(hints, i), c.day) end
                return true
            end
        end
    end
    return false
end

-- Books what has waited long enough; `all` everything (the player leaves the game).
function ns.GoldSettle(all)
    local t = mono()
    local keep = {}
    for _, c in ipairs(changes) do
        if not match(c) then
            if all or t - c.at >= WAIT then bookChange(c) else keep[#keep + 1] = c end
        end
    end
    changes = keep
    for i = #hints, 1, -1 do if t > hints[i].till then table.remove(hints, i) end end
end

local waiting = false
local function later()
    if waiting or #changes == 0 then return end
    waiting = true
    C_Timer.After(WAIT + 0.1, function()
        waiting = false
        ns.GoldSettle()
        later()
        if ns.Refresh then ns.Refresh() end
    end)
end

-- The purse changed by d copper.
function ns.GoldChange(d)
    if d == 0 or not ns.db then return end
    local c = { d = d, at = mono(), day = time(), why = guess(d) }
    if match(c) then return end
    changes[#changes + 1] = c
    later()
end

-- Something says why a change comes (or came a moment ago): amount with its sign, and its parts
-- by reason (positive copper). `key` names a letter.
function ns.GoldHint(amount, parts, life, sale, key)
    if amount == 0 or not ns.db then return end
    local t = mono()
    if key then -- the same letter taken again after a refusal says it once
        for i = #hints, 1, -1 do if hints[i].key == key then table.remove(hints, i) end end
    end
    hints[#hints + 1] = { amount = amount, parts = parts, till = t + (life or WAIT), sale = sale, key = key }
    if #changes > 0 then ns.GoldSettle() end
    for i = #hints, 1, -1 do if t > hints[i].till then table.remove(hints, i) end end
end

-- A repair of this much went out at the vendor, alone or with a purchase.
function ns.GoldRepair(amount)
    for i = #changes, 1, -1 do
        local c = changes[i]
        if c.why == "vendor" and c.d <= -amount then
            c.d = c.d + amount
            book("o", "repair", amount, c.day)
            if c.d == 0 then table.remove(changes, i) end
            return
        end
    end
end

-- Letters ----------------------------------------------------------------------------------------

-- Is this name one of the player's own characters?
function ns.IsOwnName(name)
    if not plainStr(name) then return false end
    local same = ns.Game.SameName
    for _, b in pairs(type(ns.db.gold) == "table" and ns.db.gold or {}) do
        if type(b) == "table" and plainStr(b.name) and same(b.name, name) then return true end
    end
    for _, c in ipairs(ns.Skin.AccountChars()) do
        if type(c) == "table" and same(c.full or c.name, name) then return true end
    end
    return false
end

-- The money of a letter is being taken: an auction's (its sale is kept), an own character's or
-- somebody else's.
function ns.GoldLetter(index)
    if not (GetInboxHeaderInfo and ns.db) then return end
    local ok, _, _, sender, subject, money, cod, _, _, _, returned = pcall(GetInboxHeaderInfo, index)
    if not ok then return end
    if plainNum(cod) and cod > 0 then ns.GoldHint(-cod, { other = cod }, SLOW) return end
    if not plainNum(money) or money <= 0 then return end
    local total = GetInboxNumItems and GetInboxNumItems()
    local key = plainNum(index) and table.concat({ index, plainNum(total) and total or "", money,
        plainStr(subject) and subject or "" }, "/") or nil
    local okI, kind, item, _, bid, _, _, cut, _, _, _, count
    if GetInboxInvoiceInfo then
        okI, kind, item, _, bid, _, _, cut, _, _, _, count = pcall(GetInboxInvoiceInfo, index)
    end
    if okI and plainStr(kind) and kind == "seller" and plainNum(bid) and bid > 0 then
        if not plainStr(item) then
            item = plainStr(subject) and AUCTION_SOLD_MAIL_SUBJECT and ns.Skin.FormatMatch(AUCTION_SOLD_MAIL_SUBJECT, subject) or nil
        end
        ns.GoldHint(money, { ah = money }, SLOW,
            plainStr(item) and { name = item, n = math.max(1, num(count)), price = bid, cut = num(cut) } or nil, key)
        return
    end
    -- somebody bid more: the bid that went out comes back
    if AUCTION_OUTBID_MAIL_SUBJECT and ns.Skin.FormatMatch(AUCTION_OUTBID_MAIL_SUBJECT, subject) then
        ns.GoldHint(money, { other = money }, SLOW, nil, key)
        return
    end
    -- a letter of ours that came back holds our own money
    local own = (not secret(returned) and returned) or ns.IsOwnName(sender)
    ns.GoldHint(money, { [own and "own" or "mail"] = money }, SLOW, nil, key)
end

-- A letter went out: its postage, and the money in it.
function ns.GoldSent(to)
    local post = GetSendMailPrice and GetSendMailPrice()
    local money = GetSendMailMoney and GetSendMailMoney()
    post, money = num(post), num(money)
    if post + money <= 0 then return end
    local parts = { fees = post }
    if money > 0 then parts[ns.IsOwnName(to) and "own" or "other"] = money end
    ns.GoldHint(-(post + money), parts, SLOW)
end

-- Sales ------------------------------------------------------------------------------------------

-- What is put up at the auction: the name of a sale's letter leads back to its item.
function ns.GoldPosted(loc)
    ns.GoldDid("post")
    if not (loc and C_Item and C_Item.GetItemID) then return end
    local ok, id = pcall(C_Item.GetItemID, loc)
    if not ok or not plainNum(id) then return end
    local okN, name
    if C_Item.GetItemName then okN, name = pcall(C_Item.GetItemName, loc) end
    if okN and plainStr(name) then
        if type(ns.db.saleIds) ~= "table" then ns.db.saleIds = {} end
        local ids = ns.db.saleIds
        if ids[name] ~= id then
            local n = 0
            for _ in pairs(ids) do n = n + 1 end
            if n >= ns.SALES_MAX then ids = {}; ns.db.saleIds = ids end -- a kept sale has its own id
            ids[name] = id
        end
    end
end

local function saleId(name)
    local id = type(ns.db.saleIds) == "table" and ns.db.saleIds[name]
    if plainNum(id) then return id end
    if C_Item and C_Item.GetItemIDForItemInfo then
        local ok, got = pcall(C_Item.GetItemIDForItemInfo, name)
        if ok and plainNum(got) then return got end
    end
end

-- sale: { name, n, price (all of it), cut }
function ns.NoteSale(sale, at)
    local db = ns.db
    if type(db.sold) ~= "table" then db.sold = {} end
    local who = ns.CharKey()
    table.insert(db.sold, 1, { t = at or time(), name = sale.name, id = saleId(sale.name), n = sale.n,
                                price = sale.price, cut = sale.cut, who = who })
    for i = #db.sold, ns.SALES_MAX + 1, -1 do db.sold[i] = nil end
end

-- What the window shows --------------------------------------------------------------------------

-- How many days a period covers; the session has a book of its own.
local DAYS = { today = 1, week = 7, month = 30 }
local function dayKeys(n, t)
    local out = {}
    -- noon, so a change of the clock never skips a day
    local d = date("*t", t or time())
    for i = 0, n - 1 do
        out[i + 1] = date("%Y%m%d", time({ year = d.year, month = d.month, day = d.day - i, hour = 12 }))
    end
    return out
end

local function addSums(out, t)
    if type(t) ~= "table" then return end
    for _, side in ipairs({ "i", "o" }) do
        for k, v in pairs(type(t[side]) == "table" and t[side] or {}) do
            out[side][k] = (out[side][k] or 0) + num(v)
        end
    end
    out.own = out.own + num(t.own)
end

local function eachBook(mine, fn)
    local key = ns.CharKey()
    for k, b in pairs(ns.db and type(ns.db.gold) == "table" and ns.db.gold or {}) do
        if type(b) == "table" and type(b.days) == "table" and (not mine or k == key) then fn(b.days) end
    end
end

local function rowsOf(keys, sum)
    local rows, total, known = {}, 0, {}
    for _, k in ipairs(keys) do
        known[k] = true
        if num(sum[k]) > 0 then rows[#rows + 1] = { key = k, copper = sum[k] } end
        total = total + num(sum[k])
    end
    for i, r in ipairs(rows) do r.order, r.share = i, r.copper / total end
    table.sort(rows, function(a, b)
        if a.copper ~= b.copper then return a.copper > b.copper end
        return a.order < b.order
    end)
    return rows, total
end

-- { inRows, outRows, income, spent, net, own } of a period of ns.GOLD_PERIODS.
function ns.GoldView(period, mine)
    local out = { i = {}, o = {}, own = 0 }
    if period == "session" then
        addSums(out, ns.s and ns.s.gold)
    else
        local keys = dayKeys(DAYS[period] or 1)
        eachBook(mine, function(days) for _, k in ipairs(keys) do addSums(out, days[k]) end end)
    end
    local v = { own = out.own }
    v.inRows, v.income = rowsOf(ns.GOLD_IN, out.i)
    v.outRows, v.spent = rowsOf(ns.GOLD_OUT, out.o)
    v.net = v.income - v.spent
    return v
end

-- The last days, the oldest first: { key, day, month, income, spent }.
function ns.GoldDays(mine, n)
    local keys, list = dayKeys(n or ns.GOLD_CHART), {}
    for i = #keys, 1, -1 do
        local out = { i = {}, o = {}, own = 0 }
        eachBook(mine, function(days) addSums(out, days[keys[i]]) end)
        local _, income = rowsOf(ns.GOLD_IN, out.i)
        local _, spent = rowsOf(ns.GOLD_OUT, out.o)
        list[#list + 1] = { key = keys[i], day = tonumber(keys[i]:sub(7, 8)), month = tonumber(keys[i]:sub(5, 6)),
                            income = income, spent = spent }
    end
    return list
end

local function goodSale(r)
    return type(r) == "table" and plainNum(r.t) and plainStr(r.name) and plainNum(r.price) and plainNum(r.n) and r.n > 0
end

local function median(list)
    table.sort(list)
    local mid = math.floor((#list + 1) / 2)
    if #list % 2 == 1 then return list[mid] end
    return math.floor((list[mid] + list[mid + 1]) / 2 + 0.5)
end

local SALE_SORT = {
    name = function(a, b) return a.name < b.name end,
    n = function(a, b) return a.n > b.n end,
    each = function(a, b) return a.each > b.each end,
    total = function(a, b) return a.total > b.total end,
    last = function(a, b) return a.last > b.last end,
}
ns.SALE_SORTS = SALE_SORT

-- What the auctions brought by item, net of the cut. opts: period, mine, find, sort, asc.
-- Returns the rows { id, name, n, lots, total, each, usual, best, last, list } and the sums
-- { net, cut, lots }.
function ns.Sales(opts)
    opts = opts or {}
    local from
    if opts.period == "session" then from = ns.s and ns.s.t or 0
    else
        local keys = dayKeys(DAYS[opts.period] or 30)
        from = keys[#keys]
    end
    local who = ns.CharKey()
    local mine = opts.mine or opts.period == "session"
    local find = plainStr(opts.find) and ns.Game.Fold(opts.find) or nil
    local by, rows, sum = {}, {}, { net = 0, cut = 0, lots = 0 }
    for _, r in ipairs(ns.db and type(ns.db.sold) == "table" and ns.db.sold or {}) do
        if goodSale(r) and (not mine or r.who == who)
            and (opts.period == "session" and r.t >= from or opts.period ~= "session" and ns.DayKey(r.t) >= from) then
            local net = r.price - num(r.cut)
            sum.net, sum.cut, sum.lots = sum.net + net, sum.cut + num(r.cut), sum.lots + 1
            if not find or ns.Game.Fold(r.name):find(find, 1, true) then
                local row = by[r.name]
                if not row then
                    row = { name = r.name, id = plainNum(r.id) and r.id or saleId(r.name), n = 0, lots = 0, total = 0, last = 0, list = {} }
                    by[r.name] = row
                    rows[#rows + 1] = row
                end
                row.n, row.lots, row.total = row.n + r.n, row.lots + 1, row.total + net
                row.last = math.max(row.last, r.t)
                row.list[#row.list + 1] = { t = r.t, n = r.n, each = math.floor(net / r.n + 0.5) }
            end
        end
    end
    for _, row in ipairs(rows) do
        local each = {}
        for i, x in ipairs(row.list) do each[i] = x.each; row.best = math.max(row.best or 0, x.each) end
        row.usual, row.each = median(each), math.floor(row.total / row.n + 0.5)
        table.sort(row.list, function(a, b) return a.t > b.t end)
    end
    local less = SALE_SORT[opts.sort] or SALE_SORT.total
    table.sort(rows, function(a, b)
        if opts.asc then a, b = b, a end
        if less(a, b) then return true end
        if less(b, a) then return false end
        return a.name < b.name
    end)
    return rows, sum
end

-- What a unit would bring today: the auction's price, its net, and the net against the usual one
-- (1 = the same); nil without a price.
function ns.SaleNow(row)
    if not (row and row.id) then return nil end
    local price, age = ns.Skin.AuctionPrice(row.id)
    if not (price and price > 0) then return nil end
    local net = math.floor(price * (1 - ns.AH_CUT) + 0.5)
    return price, net, row.usual > 0 and net / row.usual or nil, age
end

-- Forgets the ledger and the sales (of every character); returns what ns.RestoreGold puts back.
function ns.ClearGold()
    local db = ns.db
    local saved = { gold = db.gold, sold = db.sold, s = ns.s and ns.s.gold }
    db.gold, db.sold = nil, nil
    if ns.s then ns.s.gold = nil end
    if ns.Refresh then ns.Refresh() end
    return saved
end

-- Adds what one book of sums holds to another.
local function join(to, from)
    if type(from) ~= "table" then return end
    sums(to).own = num(to.own)
    addSums(to, from)
end

-- What came in between joins what was cleared.
function ns.RestoreGold(saved)
    local db = ns.db
    local since, sold = db.gold, db.sold
    db.gold, db.sold = saved.gold or since, saved.sold or sold
    if type(saved.gold) == "table" and type(since) == "table" then
        for key, b in pairs(since) do
            local was = saved.gold[key]
            if type(was) ~= "table" or type(was.days) ~= "table" then saved.gold[key] = b
            else
                for k, t in pairs(type(b.days) == "table" and b.days or {}) do
                    if type(was.days[k]) ~= "table" then was.days[k] = t else join(was.days[k], t) end
                end
            end
        end
    end
    if type(saved.sold) == "table" and type(sold) == "table" then
        for i = #sold, 1, -1 do table.insert(saved.sold, 1, sold[i]) end
        for i = #saved.sold, ns.SALES_MAX + 1, -1 do saved.sold[i] = nil end
    end
    if ns.s and type(saved.s) == "table" then
        join(saved.s, ns.s.gold)
        ns.s.gold = saved.s
    end
    if ns.Refresh then ns.Refresh() end
end

-- The game ---------------------------------------------------------------------------------------

local purse -- what the purse held at the last look; nil before the character is in the world

-- The purse now against the last look. `first`: the character came into the world.
function ns.GoldLook(first)
    local m = GetMoney and GetMoney()
    if not plainNum(m) then return end
    local was = purse
    purse = m
    if first then did.trainerOpen = nil end
    if was and not first then ns.GoldChange(m - was) end
end

ns.GOLD_EVENTS = { "QUEST_TURNED_IN", "CHAT_MSG_MONEY", "TRAINER_SHOW", "TRAINER_CLOSED" }
function ns.GoldEvent(event, _, _, money)
    if event == "QUEST_TURNED_IN" then
        ns.GoldDid("quest")
        if plainNum(money) and money ~= 0 then ns.GoldHint(money, { [money > 0 and "quest" or "other"] = math.abs(money) }) end
    elseif event == "CHAT_MSG_MONEY" then ns.GoldDid("loot")
    elseif event == "TRAINER_SHOW" then did.trainerOpen = true
    elseif event == "TRAINER_CLOSED" then
        did.trainerOpen = nil
        ns.GoldDid("trainer")
    end
end

-- Listens to the calls that say why money moves; none of them is ever called from here.
function ns.GoldHooks()
    -- the client may send only the interaction's end, or just hide the window
    ns.Skin.ClosesWith("trainer", function()
        if did.trainerOpen then did.trainerOpen = nil; ns.GoldDid("trainer") end
    end)
    if not hooksecurefunc then return end
    local function on(name, fn) if _G[name] then hooksecurefunc(name, fn) end end
    on("TakeInboxMoney", function(i) ns.GoldLetter(i) end)
    on("AutoLootMailItem", function(i) ns.GoldLetter(i) end)
    on("TakeInboxItem", function(i)
        local ok, _, _, _, _, _, cod = pcall(GetInboxHeaderInfo, i)
        if ok and plainNum(cod) and cod > 0 then ns.GoldHint(-cod, { other = cod }, SLOW) end
    end)
    on("SendMail", function(to) ns.GoldSent(to) end)
    on("TakeTaxiNode", function() ns.GoldDid("taxi") end)
    on("BuyTrainerService", function() ns.GoldDid("trainer") end)
    local A = C_AuctionHouse
    if type(A) ~= "table" then return end
    for _, name in ipairs({ "PostItem", "PostCommodity" }) do
        if A[name] then hooksecurefunc(A, name, function(loc) ns.GoldPosted(loc) end) end
    end
    if A.CancelAuction then hooksecurefunc(A, "CancelAuction", function() ns.GoldDid("post") end) end
    for _, name in ipairs({ "PlaceBid", "ConfirmCommoditiesPurchase" }) do
        if A[name] then hooksecurefunc(A, name, function() ns.GoldDid("buy") end) end
    end
end
