-- Gulli-BuffAdvisor: the rules around the kit. What the kit gives,
-- the boss picked by itself, the ready check, a whisper to a player, what fell off after a
-- death, the library's blocks and the comparison of two items. UI.lua and Hud.lua only show them.

local _, ns = ...
local L = ns.L
local secret = ns.Game.Secret
local combat = ns.Game.InCombat
local function now() return ns.Now() end

---- What the kit gives ----------------------------------------------------------------------------

local STATS_SKIP = { camp = true, boss = true, health = true, resource = true, prepot = true, rune = true, bomb = true }
-- The picks added up: { stats = { { stat, value } } the heaviest for the spec first, slots }.
-- An estimate by the weights.
function ns.KitStats(kit, env)
    local sum, slots = {}, 0
    for _, r in ipairs(kit) do
        local counts = not r.optional or r.use or r.state == "on" or r.state == "soon" or r.state == "view"
        if counts and not STATS_SKIP[r.slot] then
            local it = ns.Item(r.use or r.pick) or {}
            slots = slots + 1
            for stat, v in pairs((ns.Counted(it)) or {}) do sum[stat] = (sum[stat] or 0) + v end
        end
    end
    local w = env and env.w or {}
    local stats = {}
    for stat, v in pairs(sum) do stats[#stats + 1] = { stat = stat, value = v, weight = (w[stat] or 0) * v } end
    table.sort(stats, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.stat < b.stat
    end)
    return { stats = stats, slots = slots }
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
    for _, r in ipairs(list) do names[#names + 1] = ns.SlotLabel(r) end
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
        if ok and not secret(same) and same == true then return true end
    end
    -- the whole name: two WoW Forever characters may share the first one ("Bullet Rainy")
    local S = ns.Skin
    local me = S and S.FullName and S.FullName() or UnitName("player")
    if type(me) ~= "string" or secret(me) then return false end
    return who == me or who:sub(1, #me + 1) == me .. "-"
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
    ns.Game.Chat(text, "WHISPER", to, true)
    return text
end

---- After a death -----------------------------------------------------------------------------------

function ns.OnDeath()
    if ns.paused or not ns.db then return end
    -- a death whose note still waits (revived in the fight) is told together with this one
    local was = ns.fell or {}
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
    -- revived in the fight: the note waits for its end (PLAYER_REGEN_ENABLED comes here again)
    if not was or combat() then return end
    ns.fell = nil
    if not C_Timer then ns.DeathNote(was); return end
    -- the game drops the buffs a moment after the character stands up
    C_Timer.After(1.5, function()
        if combat() then ns.fell = ns.fell or was; return end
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
-- win is "a" or "b" where one is plainly better (longer, cheaper).
function ns.Compare(a, b, price)
    price = price or ns.Price
    local ia, ib = ns.Item(a), ns.Item(b)
    if not (ia and ib) then return nil end
    local function win(x, y, less)
        if not (x and y) or x == y then return nil end
        if less then return x < y and "a" or "b" end
        return x > y and "a" or "b"
    end
    local rows = {
        { key = "effect", a = ns.Effect(ia), b = ns.Effect(ib) },
        { key = "dur", a = ia.dur, b = ib.dur, win = win(ia.dur, ib.dur) },
        { key = "price", a = price(a), b = price(b), win = win(price(a), price(b), true) },
        { key = "level", a = ia.level, b = ib.level },
        { key = "bags", a = ns.ItemCount(a), b = ns.ItemCount(b) },
    }
    return { a = a, b = b, clash = ns.Shares(ia, ib) and true or false, rows = rows }
end

---- The raid by groups ---------------------------------------------------------------------------

-- The places every member's row has, before the elixirs.
ns.RAID_FIXED = { "food", "flask", "prot" }
ns.RAID_ELIXIRS = 8

-- A buff the raid scan found, in seconds: how long it still runs (nil: it does not run out, or
-- the game does not say) and whether that is under the player's "about to end" minutes.
function ns.BuffLeft(b)
    if type(b) ~= "table" or type(b.ends) ~= "number" then return nil, false end
    local left = math.max(0, b.ends - now())
    local soon = left < (tonumber(ns.db and ns.db.soonMin) or 0) * 60
    return left, soon
end

local function firstOf(buffs, kind)
    for _, b in ipairs(buffs or {}) do if b.kind == kind then return b end end
end

-- A member's row as cells, for the Raid page: first the places of ns.RAID_FIXED, then one cell
-- per elixir the member has (at most ns.RAID_ELIXIRS). A cell is { kind, state, buff, soon }:
-- state "on" has it (buff is the scan's entry), "no" lacks what is asked for, "dim" lacks what
-- nobody asks for, "none" a place with nothing to say (protection without a boss's school).
-- A member with no elixir and no flask gets one elixir cell "no". Nil for a member the game hides.
function ns.MemberCells(r, school, needFlask)
    if type(r) ~= "table" or r.hidden then return nil end
    local out = {}
    local function cell(kind, state, b)
        local _, soon = ns.BuffLeft(b)
        out[#out + 1] = { kind = kind, state = state, buff = b, soon = b ~= nil and soon or false }
    end
    cell("food", r.food and "on" or "no", r.food and firstOf(r.buffs, "food") or nil)
    cell("flask", r.flask and "on" or (needFlask and "no" or "dim"), r.flask and firstOf(r.buffs, "flask") or nil)
    cell("prot", r.prot and "on" or (school and "no" or "none"), r.prot and firstOf(r.buffs, "prot") or nil)
    local n = 0
    for _, b in ipairs(r.buffs or {}) do
        if b.kind == "elixir" and n < ns.RAID_ELIXIRS then n = n + 1; cell("elixir", "on", b) end
    end
    -- elixirs counted but not listed (an older reading): still one cell each
    for _ = n + 1, math.min(ns.RAID_ELIXIRS, tonumber(r.elixirs) or 0) do cell("elixir", "on") end
    if (tonumber(r.elixirs) or 0) == 0 and not r.flask and not needFlask then cell("elixir", "no") end
    return out
end

-- What a buff's item gives, the biggest number first and a percent last: { { stat, value, pct } }
-- (stat is a key of ns.STAT_ICON; a protection potion gives { stat = "absorb", value, school }).
function ns.BuffGives(id)
    local it = id and ns.Item(id)
    local out = {}
    if type(it) ~= "table" then return out end
    for stat, v in pairs(type(it.stats) == "table" and it.stats or {}) do
        if tonumber(v) then
            out[#out + 1] = { stat = stat, value = tonumber(v),
                              pct = (stat == "CRIT" or stat == "HIT" or stat == "HASTE" or stat == "EXPERTISE") or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.pct or false) ~= (b.pct or false) then return not a.pct end
        if a.value ~= b.value then return a.value > b.value end
        return a.stat < b.stat
    end)
    if tonumber(it.absorbs) then out[#out + 1] = { stat = "absorb", value = tonumber(it.absorbs), school = it.school } end
    return out
end

-- The clicked member's card: { name, class, group, verdict, elixirs, hidden, cells }, where cells
-- are the buffs the member has, in the row's order: { kind, id, name, icon, gives, left, soon }.
function ns.MemberCard(r, school, needFlask)
    if type(r) ~= "table" then return nil end
    local card = { name = r.name, class = r.class, group = r.group, verdict = r.verdict,
                   elixirs = tonumber(r.elixirs) or 0, hidden = r.hidden and true or false, cells = {} }
    for _, c in ipairs(ns.MemberCells(r, school, needFlask) or {}) do
        local b = c.buff
        if c.state == "on" and b then
            local left, soon = ns.BuffLeft(b)
            card.cells[#card.cells + 1] = { kind = c.kind, id = b.id, name = b.name, icon = b.icon,
                                            gives = ns.BuffGives(b.id), left = left, soon = soon }
        end
    end
    return card
end

-- The groups of ns.RaidGroups in the page's two columns: the odd groups (1, 3, 5, 7) left and
-- the even ones (2, 4, 6, 8) right, each column in order and without holes.
function ns.RaidColumns(groups)
    local left, right = {}, {}
    for _, g in ipairs(groups or {}) do
        local t = (tonumber(g.group) or 1) % 2 == 1 and left or right
        t[#t + 1] = g
    end
    return left, right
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

-- What putting the whole kit on once costs: one of every slot's item at the auction's price
-- (a slot taken out of the profile is left out). Returns the copper, how many items have a
-- price and how many have none; nil when nothing has a price.
function ns.KitCost(list, price)
    price = price or ns.Price
    local total, priced, unknown, seen = 0, 0, 0, {}
    for _, e in ipairs(list or {}) do
        local id = e.pick
        if id and not seen[id .. ":" .. tostring(e.slot)] then
            seen[id .. ":" .. tostring(e.slot)] = true
            local p = price(id)
            if p then total, priced = total + p, priced + 1 else unknown = unknown + 1 end
        end
    end
    if priced == 0 then return nil end
    return total, priced, unknown
end

-- The Raid page's footer line: who is ready and what the rest lacks, each with its word.
function ns.RaidStatus(data)
    if type(data) ~= "table" then return "" end
    local L = ns.L
    local parts = { L.R_READY .. ": " .. (data.ready or 0) .. "/" .. (data.total or 0) }
    if (data.noFood or 0) > 0 then parts[#parts + 1] = L.R_NOFOOD .. ": " .. data.noFood end
    if data.school and (data.noProt or 0) > 0 then parts[#parts + 1] = L.R_NOPROT .. ": " .. data.noProt end
    if (data.hidden or 0) > 0 then parts[#parts + 1] = L.R_HIDDEN .. ": " .. data.hidden end
    return table.concat(parts, ", ")
end
