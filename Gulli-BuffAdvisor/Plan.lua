-- Gulli-BuffAdvisor: the rules around the kit. The stock for an evening, what the kit gives,
-- the boss picked by itself, the ready check, a whisper to a player, what fell off after a
-- death, the library's blocks and the comparison of two items. UI.lua and Hud.lua only show them.

local _, ns = ...
local L = ns.L
local secret = ns.Game.Secret
local combat = ns.Game.InCombat
local function now() return ns.Now() end

---- The stock for an evening ---------------------------------------------------------------------

-- Slots the evening does not count: a camp is placed once, potions of the fight go by the fight.
local EVENING_SKIP = { camp = true, health = true, resource = true, prepot = true }

-- How many of an item a slot takes in `hours`: by its buff's length, the boss's protection by
-- the bosses, nothing for a slot the evening does not count.
function ns.EveningNeed(slot, it, hours, opts)
    if EVENING_SKIP[slot] then return 0 end
    opts = opts or {}
    if slot == "boss" then return (opts.protBoss or 0) * math.max(1, opts.bosses or 1) end
    local dur = tonumber(it and it.dur) or 0
    if dur > 0 then return math.ceil(hours * 3600 / dur) end
    return 1
end

-- How many bosses of the kit boss's raid hurt with its school.
function ns.SchoolBosses()
    local boss = ns.Boss()
    if not (boss and boss[3]) then return 0 end
    local _, raid = ns.BossRow(boss[1])
    local n = 0
    for _, b in ipairs(raid and raid.bosses or {}) do
        if b[3] == boss[3] then n = n + 1 end
    end
    return n
end

-- What `hours` of play take: rows { slot, id, need, have (bags and bank), buy, price, cost, dur,
-- lasts (hours the stock lasts; nil for the boss's potions) } and the totals { hours, buy (units),
-- kinds (rows with something to buy), cost (of what has a price), priced (every one has) }.
-- kit, hours, price and count are given by the tests; else they are the game's.
function ns.EveningOf(kit, hours, opts)
    opts = opts or {}
    local price, count = opts.price or ns.Price, opts.count or function(id) return ns.ItemCount(id, true) end
    local rows = {}
    local total = { hours = hours, buy = 0, kinds = 0, cost = 0, priced = true }
    for _, r in ipairs(kit) do
        local counts = not r.optional or r.use or r.state == "on" or r.state == "soon"
        if counts and r.state ~= "off" and r.state ~= "view" and not EVENING_SKIP[r.slot] then
            local id = r.use or r.pick
            local it = ns.Item(id) or {}
            local dur = tonumber(it.dur) or 0
            local need = ns.EveningNeed(r.slot, it, hours, opts)
            local have = count(id)
            -- need and have are uses; buy is whole items (an oil brings several uses)
            local per = math.max(1, (opts.per or ns.PerItem)(id))
            local row = { slot = r.slot, id = id, need = need, have = have, per = per,
                          buy = math.ceil(math.max(0, need - have) / per), dur = dur }
            if r.slot ~= "boss" and dur > 0 then row.lasts = have * dur / 3600 end
            row.price = price(id)
            if row.buy > 0 then
                total.kinds = total.kinds + 1
                total.buy = total.buy + row.buy
                if row.price then
                    row.cost = row.buy * row.price
                    total.cost = total.cost + row.cost
                else
                    total.priced = false
                end
            end
            if need > 0 then rows[#rows + 1] = row end
        end
    end
    return rows, total
end
function ns.Hours()
    return math.max(ns.EVENING_MIN, math.min(ns.EVENING_MAX, math.floor(tonumber(ns.db and ns.db.evening) or 3)))
end
function ns.Evening()
    return ns.Cached("evening", function()
        return ns.EveningOf(ns.Kit(), ns.Hours(), { protBoss = tonumber(ns.db.protBoss) or 0, bosses = ns.SchoolBosses() })
    end, "picks", "prices", "spec", "auras", "bags")
end
-- The evening's row of one slot (for the stock bar), or nil.
function ns.Stock(slot)
    for _, row in ipairs((ns.Evening())) do
        if row.slot == slot then return row end
    end
end

local function auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end
-- An Auctionator shopping list of what the evening still takes, with the amounts; the number
-- of items on it, or nil without Auctionator.
function ns.EveningList()
    local api = auctionator()
    if not (api and api.CreateShoppingList) then return nil end
    local terms = {}
    for _, row in ipairs((ns.Evening())) do
        if row.buy > 0 then
            local name = ns.ItemName(row.id)
            local term = name
            if api.ConvertToSearchString then
                local ok, text = pcall(api.ConvertToSearchString, "Gulli-BuffAdvisor",
                                       { searchString = name, isExact = true, quantity = row.buy })
                if ok and type(text) == "string" then term = text end
            end
            terms[#terms + 1] = term
        end
    end
    if #terms == 0 then return 0 end
    local ok = pcall(api.CreateShoppingList, "Gulli-BuffAdvisor", L.LIST_NAME, terms)
    return ok and #terms or nil
end

-- Gulli Restock keeps the evening's amounts in the bags (its public Add only raises them).
function ns.CanRestock()
    local api = rawget(_G, "GulliRestock")
    return type(api) == "table" and type(api.Add) == "function"
end
function ns.EveningRestock()
    if not ns.CanRestock() then return nil end
    local n = 0
    for _, row in ipairs((ns.Evening())) do
        local ok, got = pcall(GulliRestock.Add, row.id, row.need)
        if ok and got then n = n + 1 end
    end
    return n
end

---- What the kit gives ----------------------------------------------------------------------------

local STATS_SKIP = { camp = true, boss = true, health = true, resource = true, prepot = true }
-- The picks added up: { stats = { { stat, value } } the heaviest for the spec first, hour (copper
-- an hour of the kit costs; of what has a price), priced, slots }. An estimate by the weights.
function ns.KitStats(kit, env, price)
    price = price or ns.Price
    local sum, hour, priced, slots = {}, 0, true, 0
    for _, r in ipairs(kit) do
        local counts = not r.optional or r.use or r.state == "on" or r.state == "soon" or r.state == "view"
        if counts and r.state ~= "off" and not STATS_SKIP[r.slot] then
            local id = r.use or r.pick
            local it = ns.Item(id) or {}
            slots = slots + 1
            for stat, v in pairs(it.stats or {}) do sum[stat] = (sum[stat] or 0) + v end
            local dur = tonumber(it.dur) or 0
            local p = price(id)
            if p and dur > 0 then hour = hour + p * 3600 / dur
            elseif not p then priced = false end
        end
    end
    local w = env and env.w or {}
    local stats = {}
    for stat, v in pairs(sum) do stats[#stats + 1] = { stat = stat, value = v, weight = (w[stat] or 0) * v } end
    table.sort(stats, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.stat < b.stat
    end)
    return { stats = stats, hour = math.floor(hour + 0.5), priced = priced, slots = slots }
end

-- A candidate beside the slot's best: its share of the best's strength and what an hour costs.
function ns.AltInfo(r, c, price)
    price = price or ns.Price
    local best = r.list[1] and r.list[1].score or 0
    local dur = tonumber(c.it.dur) or 0
    local p = price(c.id)
    return {
        share = best > 0 and math.max(0, math.min(1, c.score / best)) or 0,
        price = p, hour = (p and dur > 0) and math.floor(p * 3600 / dur + 0.5) or nil,
    }
end

---- The boss picked by itself ---------------------------------------------------------------------

local function npcOf(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    return tonumber((guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")))
end
local function setBoss(npc)
    if ns.cdb.boss == npc then return end
    ns.cdb.boss = npc
    ns.Invalidate("picks")
    ns.raidStale = true
    ns.RefreshSoon()
end
-- A fight began: the boss of the boss frames becomes the kit's boss.
function ns.EngagedBoss()
    if not (ns.db and ns.db.autoBoss and ns.cdb and UnitGUID) or ns.InInstance() ~= "raid" then return end
    for i = 1, 5 do
        local guid = UnitGUID("boss" .. i)
        local npc = guid and not secret(guid) and npcOf(guid)
        if npc and ns.BossRow(npc) then setBoss(npc); return npc end
    end
end
-- The boss died: the raid's next boss that did not die in this session is the kit's.
function ns.OnEncounterEnd(success)
    if not (success == 1 or success == true) then return end
    if not (ns.db and ns.db.autoBoss and ns.cdb and ns.cdb.boss) then return end
    local row, raid = ns.BossRow(ns.cdb.boss)
    if not row then return end
    ns.killed = ns.killed or {}
    ns.killed[row[1]] = true
    local at
    for i, b in ipairs(raid.bosses) do if b[1] == row[1] then at = i end end
    for step = 1, #raid.bosses - 1 do
        local b = raid.bosses[(at - 1 + step) % #raid.bosses + 1]
        if not ns.killed[b[1]] then setBoss(b[1]); return b[1] end
    end
end

---- The ready check ---------------------------------------------------------------------------------

-- What the character lacks now: the kit's slots that count and are not on (or end soon).
function ns.Lacks()
    local out = {}
    for _, r in ipairs(ns.Kit()) do
        if not r.optional and not ns.NOT_NEXT[r.slot] and (r.state == "bag" or r.state == "none" or r.state == "soon") then
            out[#out + 1] = r
        end
    end
    return out
end
local function slotNames(list)
    local names = {}
    for _, r in ipairs(list) do names[#names + 1] = L["SLOT_" .. r.slot] end
    return table.concat(names, ", ")
end
-- Opens the kit where the player can use it: the satchel's list when it shows, else the window.
function ns.OpenKit()
    if ns.HudShown and ns.HudShown() and ns.HudOpen and not combat() then ns.HudOpen(true); return end
    if ns.Toggle and not (ns.Shown and ns.Shown()) then ns.Toggle() end
    if ns.ShowPage and ns.Shown and ns.Shown() then ns.ShowPage(1) end
end
local function isMe(who)
    if type(who) ~= "string" or secret(who) then return false end
    if UnitIsUnit then
        local ok, same = pcall(UnitIsUnit, who, "player")
        if ok and same == true then return true end
    end
    local me = UnitName("player")
    return me ~= nil and (who == me or who:sub(1, #me + 1) == me .. "-" or who:sub(1, #me + 1) == me .. " ")
end
-- A ready check: a card with what the character lacks, the Raid page reads again, and, by the
-- player's own setting, the leader who started it tells the group what it lacks.
function ns.OnReadyCheck(who)
    if ns.paused or not ns.db then return end
    ns.raidStale = true
    if ns.db.readyCard and not combat() then
        local lacks = ns.Lacks()
        local S = ns.Skin
        if #lacks > 0 and S and S.Toast then
            local first = lacks[1]
            S.Toast({ key = "ready", icon = ns.ItemIcon(first.use or first.pick), title = L.READY_TITLE,
                      text = L.READY_TEXT:format(slotNames(lacks)), kind = "warn", seconds = 20,
                      buttons = { { text = L.BTN_OPEN, primary = true, onClick = function() ns.OpenKit() end } } })
        end
    end
    if ns.db.readyPost and isMe(who) and not combat() then ns.Post(true) end
    ns.RefreshSoon()
end

---- A whisper to a player ---------------------------------------------------------------------------

ns.WHISPER_GAP = 30
-- One line in the client's language of what a member lacks, or nil when nothing can be said.
function ns.WhisperLine(r, school, needFlask)
    if type(r) ~= "table" or r.hidden then return nil end
    local parts = {}
    if not r.food then parts[#parts + 1] = L.W_FOOD end
    if needFlask and not r.flask then parts[#parts + 1] = L.W_FLASK
    elseif not r.flask and (r.elixirs or 0) == 0 then parts[#parts + 1] = L.W_ELIXIR end
    if school and not r.prot then parts[#parts + 1] = L.W_PROT:format(L["SCHOOL_" .. school]) end
    if #parts == 0 then return nil end
    return L.WHISPER:format(table.concat(parts, ", "))
end
-- Whispers it: only from the player's click, never to yourself, in a fight, or twice to one
-- player within WHISPER_GAP seconds. Returns the line, or nil and why.
function ns.Whisper(r)
    if ns.paused or combat() then return nil, "combat" end
    if type(r) ~= "table" or r.me or not r.name then return nil, "none" end
    local raid = ns.raid
    local text = ns.WhisperLine(r, raid and raid.school, ns.db.needFlask)
    if not text then return nil, "none" end
    ns.whispered = ns.whispered or {}
    local to = r.whisper or r.name
    if ns.whispered[to] and now() - ns.whispered[to] < ns.WHISPER_GAP then return nil, "wait" end
    ns.whispered[to] = now()
    local S = ns.Skin
    if S and S.Plain then text = S.Plain(text, ns.CHAT_MAX) end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    send(text, "WHISPER", nil, to)
    return text
end

---- After a death -----------------------------------------------------------------------------------

function ns.OnDeath()
    if ns.paused or not ns.db then return end
    local was = {}
    for slot, id in pairs(ns.wasOn or {}) do was[slot] = id end
    ns.fell = was
end
-- What of the kit was on before the death and is off now: one notice.
function ns.DeathNote(was)
    if ns.paused or not (ns.db and ns.db.deathNote) or combat() then return nil end
    local lost = {}
    for _, r in ipairs(ns.Kit()) do
        if was[r.slot] and (r.state == "bag" or r.state == "none") then lost[#lost + 1] = r end
    end
    if #lost == 0 then return lost end
    local S = ns.Skin
    if S and S.Toast then
        local first = lost[1]
        S.Toast({ key = "death", icon = ns.ItemIcon(first.use or first.pick), title = L.DEATH_TITLE,
                  text = L.DEATH_TEXT:format(slotNames(lost)), kind = "warn", seconds = 20,
                  buttons = { { text = L.BTN_OPEN, primary = true, onClick = function() ns.OpenKit() end } } })
    end
    return lost
end
function ns.OnAlive()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local was = ns.fell
    if not was then return end
    ns.fell = nil
    if not C_Timer then ns.DeathNote(was); return end
    -- the game drops the buffs a moment after the character stands up
    C_Timer.After(1.5, function()
        ns.Invalidate("auras")
        ns.DeathNote(was)
        ns.RefreshSoon()
    end)
end

---- The library as blocks ---------------------------------------------------------------------------

-- The rows of ns.Library as blocks { title, rows = { { id, it, have } } }, with the counts and
-- the total.
function ns.LibraryBlocks(opts)
    local rows, counts, total = ns.Library(opts)
    local blocks, cur = {}, nil
    for _, row in ipairs(rows) do
        if row.head then
            cur = { title = row.head, key = row.key, rows = {} }
            blocks[#blocks + 1] = cur
        elseif cur then
            cur.rows[#cur.rows + 1] = { id = row.id, it = row.it, have = ns.ItemCount(row.id) }
        end
    end
    return blocks, counts, total
end
-- Lays blocks out in columns, each under the shortest one: { { col, top (in rows), block } }
-- and the tallest column in rows. A block is its head and its rows high, plus `gap` rows.
function ns.LibraryColumns(blocks, cols, gap)
    cols, gap = cols or 3, gap or 0.5
    local height, out = {}, {}
    for c = 1, cols do height[c] = 0 end
    for _, b in ipairs(blocks) do
        local col = 1
        for c = 2, cols do if height[c] < height[col] - 1e-9 then col = c end end
        out[#out + 1] = { col = col, top = height[col], block = b }
        height[col] = height[col] + 1 + #b.rows + gap
    end
    local tall = 0
    for c = 1, cols do if height[c] > tall then tall = height[c] end end
    return out, tall
end

-- Two consumables side by side: { clash (they do not stack), rows = { { key, a, b, win } } }.
-- win is "a" or "b" where one is plainly better (longer, cheaper an hour).
function ns.Compare(a, b, price)
    price = price or ns.Price
    local ia, ib = ns.Item(a), ns.Item(b)
    if not (ia and ib) then return nil end
    local function hour(id, it)
        local p, dur = price(id), tonumber(it.dur) or 0
        return (p and dur > 0) and math.floor(p * 3600 / dur + 0.5) or nil
    end
    local function win(x, y, less)
        if not (x and y) or x == y then return nil end
        if less then return x < y and "a" or "b" end
        return x > y and "a" or "b"
    end
    local rows = {
        { key = "effect", a = ns.Effect(ia), b = ns.Effect(ib) },
        { key = "dur", a = ia.dur, b = ib.dur, win = win(ia.dur, ib.dur) },
        { key = "price", a = price(a), b = price(b), win = win(price(a), price(b), true) },
        { key = "hour", a = hour(a, ia), b = hour(b, ib), win = win(hour(a, ia), hour(b, ib), true) },
        { key = "level", a = ia.level, b = ib.level },
        { key = "bags", a = ns.ItemCount(a), b = ns.ItemCount(b) },
    }
    return { a = a, b = b, clash = ns.Shares(ia, ib) and true or false, rows = rows }
end

---- The raid by groups ---------------------------------------------------------------------------

ns.PIPS = { "food", "elixir1", "elixir2", "flask", "boss" }
-- A member's five marks, in the order of ns.PIPS: "on" has it, "no" lacks what is asked for,
-- "dim" lacks what nobody asks for. Nil for a member the game hides. Protection only with a
-- boss's school; a flask stands for both elixirs.
function ns.MemberPips(r, school, needFlask)
    if type(r) ~= "table" or r.hidden then return nil end
    local e = r.elixirs or 0
    local covered = r.flask and true or false
    local out = {}
    out[1] = r.food and "on" or "no"
    out[2] = e >= 1 and "on" or ((covered or needFlask) and "dim" or "no")
    out[3] = e >= 2 and "on" or "dim"
    out[4] = r.flask and "on" or (needFlask and "no" or "dim")
    out[5] = school and (r.prot and "on" or "no") or nil
    return out
end
-- The rows of ns.RaidRows cut by group: { { group, rows, ready } }, the groups in order.
function ns.RaidGroups(filter)
    local by, out = {}, {}
    for _, r in ipairs(ns.RaidRows(filter)) do
        local g = tonumber(r.group) or 1
        if not by[g] then by[g] = { group = g, rows = {}, ready = 0 }; out[#out + 1] = by[g] end
        local t = by[g]
        t.rows[#t.rows + 1] = r
        if r.verdict == "ready" then t.ready = t.ready + 1 end
    end
    table.sort(out, function(a, b) return a.group < b.group end)
    return out
end
-- The member the player clicked on the Raid page, while the group still has them.
function ns.RaidPicked()
    local raid = ns.raid
    if not (raid and ns.raidPick) then return nil end
    for _, r in ipairs(raid.rows) do if r.name == ns.raidPick then return r end end
    return nil
end
