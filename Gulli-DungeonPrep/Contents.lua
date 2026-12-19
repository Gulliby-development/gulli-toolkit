local _, ns = ...
local L = ns.L

-- The journal's first page: the list of dungeons as a table of contents and the title page of
-- one dungeon. Only rules here; Home.lua draws them.

-- The orders of the contents. `level` is the dungeons for the character's level; `reals` the
-- ones whose bosses still give a Tarnished Undermine Real today (at the top level); `bis` the
-- ones that drop most of what the player wants from My BiS List (when it is loaded); `quests`
-- the ones with most quests waiting; `raids` the raids by their size, the first order of the
-- raid shelf (owner's choice of 2026-12-10, a shelf of their own since 2026-12-11).
ns.SORTS = { "level", "reals", "bis", "quests", "raids" }

-- Tarnished Undermine Reals (owner, 2026-11-30): only a character of REAL_LEVEL gets them, and
-- only in these dungeons (Sunken Temple and later).
ns.REAL_LEVEL = 60
-- The bosses whose corpse gives Reals, by npc id -> how many: Wowhead WoW Forever's "Dropped by" list of the
-- currency (2026-12-01), which Method's per-dungeon table matches (Gerstahn, the Dire Maul guards,
-- Cinder and the other Shaper's minibosses give none; Atal'alarion, level 50, gives one). A merged
-- entry gives through the npc of it that is listed (Morphaz, Dreamscythe);
-- Izha'Rel and Tor'Rel's entry is 253214, Wowhead lists Tor'Rel. The arena gives none (Method
-- lists its six at 0; its group's reals are 0). A new boss that gives one goes here, with a case in the test.
ns.REAL_BOSSES = {}
for _, npc in ipairs({
    -- Sunken Temple
    8580, 5710, 5721, 5719, 8443, 5709,
    -- Blackrock Depths
    9056, 9017, 9016, 9033, 8983, 9537, 9502, 9156, 9938, 9019,
    -- Lower and Upper Blackrock Spire
    9196, 9236, 9237, 10596, 10584, 10220, 10268, 9568, 9816, 10429, 10430, 10363,
    -- Dire Maul: East, North, West
    14354, 11490, 13280, 14327, 11492, 11501, 11489, 11487, 11488, 11496, 11486,
    -- Scholomance
    10506, 10503, 11622, 10433, 10432, 10508, 10505, 11261, 10901, 10507, 10504, 10502, 1853,
    -- Stratholme: Living, Undead
    10516, 10808, 11032, 11143, 11058, 10997, 10811, 10812, 10437, 10436, 10438, 10435, 10439, 10440,
    -- Blackmaw Hold
    247206, 247198, 247195, 247209, 247207, 247231, 247234,
    -- The Shaper's Terrace
    253201, 261813, 261812, 262127, 253214, 261811, 261809,
    -- its minibosses Cinder, Bolt, Snowtalon and Vitrix, since the hotfix of 2026-12-15
    261974, 262081, 262297, 272561,
}) do ns.REAL_BOSSES[npc] = 1 end
-- The last bosses that give more than one (Method's table): npc -> how many.
for npc, n in pairs({ [9019] = 2, [9568] = 3, [10363] = 3, [11501] = 3, [10440] = 2 }) do ns.REAL_BOSSES[npc] = n end
-- A corpse that gives the Real of another entry: npc -> the entry noted (Tor'Rel for his pair, the
-- Shade of Hakkar for the Avatar, Balnazzar for Dathrohan; AllTheThings' daily Real quests name
-- the Avatar and Balnazzar, Wowhead the Shade and Dathrohan).
ns.REAL_AS = { [261811] = 253214, [8440] = 8443, [10813] = 10812 }
ns.REAL_CURRENCY = 3469
ns.REAL_ICON = "Interface\\Icons\\INV_Misc_Coin_19"
ns.REAL_DUNGEONS = { ST = true, BRD = true, LBRS = true, UBRS = true, DME = true, DMW = true, DMN = true,
                     BLACKMAW = true, STRATL = true, STRATU = true, SCHOLO = true, SHAPERS = true }
-- Rows of the title page's block, and of the dungeons a contents group may list.
ns.PAGE_ROWS = 6

local function now() return (time and time()) or 0 end

local function bossRows(key)
    return (ns.Data and ns.Data.boss and ns.Data.boss[key]) or {}
end

-- The character's own notes of the Reals taken: npc -> the daily reset they last until.
local function realNotes(make)
    if not ns.db then return {} end
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or guid == "" then return {} end
    if type(ns.db.reals) ~= "table" then ns.db.reals = {} end
    if not ns.db.reals[guid] and not make then return {} end
    ns.db.reals[guid] = ns.db.reals[guid] or {}
    return ns.db.reals[guid]
end

-- The second boss of a merged entry (D.also) that gives a Real of its own: { npc, level, name }.
local function alsoReals(npc)
    local out = {}
    for _, a in ipairs(((ns.Data and ns.Data.also) or {})[npc] or {}) do
        if ns.REAL_BOSSES[a[1]] then out[#out + 1] = a end
    end
    return out
end

-- Whether a row's own npc gives a Real: listed, or of a group that gives one for all.
local function ownReal(npc)
    if ns.REAL_BOSSES[npc] then return true end
    local g = ns.BossGroup and ns.BossGroup(npc)
    return g ~= nil and g.reals == 1
end

-- Whether a boss gives a Real: a boss (not a rare) of a Real dungeon that ns.REAL_BOSSES lists,
-- itself or a boss merged into its entry, or one of a group that gives one for all.
function ns.RealBoss(key, row)
    if not ns.REAL_DUNGEONS[key] or (row[7] or 0) ~= 0 then return false end
    -- the temple's trolls of the balcony give none (owner, 2026-12-01)
    local g = ns.BossGroup and ns.BossGroup(row[1])
    if g and g.reals == 0 then return false end
    return ownReal(row[1]) or #alsoReals(row[1]) > 0
end

function ns.RealTaken(npc)
    local till = realNotes()[npc]
    return till ~= nil and till > now()
end

-- A boss was looted: its Real of today is taken (the game gives one a day per boss).
function ns.NoteReal(npc)
    if (UnitLevel("player") or 1) < ns.REAL_LEVEL then return false end
    npc = ns.REAL_AS[npc] or npc
    local main = ns.BossMain and ns.BossMain(npc) or npc
    local key = ns.BossDungeon and ns.BossDungeon(main)
    if not key then return false end
    local row
    for _, b in ipairs(bossRows(key)) do if b[1] == main then row = b end end
    if not row or not ns.RealBoss(key, row) then return false end
    if main ~= npc then
        local own = false
        for _, a in ipairs(alsoReals(main)) do if a[1] == npc then own = true end end
        if not own then return false end
    elseif not ownReal(npc) then
        return false   -- Hazzas: his pair's Real is Morphaz's
    end
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
    if type(left) ~= "number" or left <= 0 then left = 86400 end
    local notes = realNotes(true)
    for id, till in pairs(notes) do if till <= now() then notes[id] = nil end end
    notes[npc] = now() + left
    return true
end

-- The Reals of a dungeon today, counted in coins: { total, got, left, bosses = { { npc, name, level, got } } }.
-- A group that gives one Real for all its bosses (the Ring of Law) is one line, taken once any
-- of them was looted; a merged entry counts a Real for each of its bosses that gives one.
function ns.Reals(key)
    local out = { total = 0, got = 0, left = 0, bosses = {} }
    if not ns.REAL_DUNGEONS[key] then return out end
    local groups = {}
    for _, b in ipairs(bossRows(key)) do
        if ns.RealBoss(key, b) then
            local g = ns.BossGroup and ns.BossGroup(b[1])
            local got = ns.RealTaken(b[1])
            if g and g.reals == 1 then
                local e = groups[g]
                if not e then
                    e = { npc = b[1], name = ns.GroupName(g), display = b[6], level = 0, got = false, group = g.key }
                    groups[g] = e
                    out.total = out.total + 1
                    out.bosses[#out.bosses + 1] = e
                end
                e.level = math.max(e.level, b[4] or 0, b[5] or 0)
                if got and not e.got then e.got = true; out.got = out.got + 1 end
            else
                local all = true
                if ownReal(b[1]) then
                    local n = ns.REAL_BOSSES[b[1]] or 1
                    all = got
                    out.total = out.total + n
                    if got then out.got = out.got + n end
                end
                for _, a in ipairs(alsoReals(b[1])) do
                    local n = ns.REAL_BOSSES[a[1]] or 1
                    local taken = ns.RealTaken(a[1])
                    out.total = out.total + n
                    if taken then out.got = out.got + n else all = false end
                end
                out.bosses[#out.bosses + 1] = { npc = b[1], name = ns.BossName(b[1], b[2]), display = b[6], level = math.max(b[4] or 0, b[5] or 0), got = all }
            end
        end
    end
    out.left = out.total - out.got
    return out
end

-- The Real mark of a row of the boss list: npcs are the row's bosses (one, or a group's).
-- { left, total } of today's Reals, nil when the row gives none or the character is too low.
function ns.RealMark(key, npcs)
    if (UnitLevel("player") or 1) < ns.REAL_LEVEL or not ns.REAL_DUNGEONS[key] then return nil end
    local want = {}
    for _, npc in ipairs(npcs) do want[npc] = true end
    local g = ns.BossGroup and ns.BossGroup(npcs[1])
    local one = g and g.reals == 1
    local total, got = 0, 0
    for _, b in ipairs(bossRows(key)) do
        if want[b[1]] and ns.RealBoss(key, b) then
            if one then
                total = 1
                if ns.RealTaken(b[1]) then got = 1 end
            else
                if ownReal(b[1]) then
                    local n = ns.REAL_BOSSES[b[1]] or 1
                    total = total + n
                    if ns.RealTaken(b[1]) then got = got + n end
                end
                for _, a in ipairs(alsoReals(b[1])) do
                    local n = ns.REAL_BOSSES[a[1]] or 1
                    total = total + n
                    if ns.RealTaken(a[1]) then got = got + n end
                end
            end
        end
    end
    if total == 0 then return nil end
    return { left = total - got, total = total }
end

-- How many Reals the character holds, and the cap (nil when the game does not tell).
function ns.RealsHeld()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(ns.REAL_CURRENCY)
    if type(info) ~= "table" or type(info.quantity) ~= "number" then return nil end
    return info.quantity, (type(info.maxQuantity) == "number" and info.maxQuantity > 0) and info.maxQuantity or nil
end

-- My BiS List's items by dungeon: key -> { { item, slot, slotName, rank, boss, pct } }, the best
-- place first. `by` holds the upgrades, the only ones counted and sorted by; `worse` the items of
-- the list the character has better than in that slot (owner's request of 2026-12-02: a head
-- worn at place 3 counts places 1 and 2, the rest only shows apart). Read once and kept until
-- ns.BisStale().
local bis, upgrades
function ns.BisStale() bis, upgrades = nil, nil; if ns.RunBisStale then ns.RunBisStale() end end
function ns.HasBis()
    return type(GulliMyBisList) == "table" and type(GulliMyBisList.Wants) == "function"
end

-- Whether an item is an upgrade of the player's My BiS List: on its main list, better than what
-- is worn in that slot and not carried. The only "better than yours" mark of the window (owner's
-- request of 2026-12-04: an item level alone said it of things nobody wanted); without My BiS
-- List nothing is marked. Kept until ns.BisStale().
function ns.BisUpgrade(item)
    if not upgrades then
        upgrades = {}
        if ns.HasBis() then
            local ok, wants = pcall(GulliMyBisList.Wants, { level = true, raids = true })
            if ok and type(wants) == "table" then
                for _, w in ipairs(wants) do
                    if type(w) == "table" and type(w.item) == "number" and not w.worse then
                        upgrades[w.item] = true
                        -- the token a boss drops for a wanted tier 1 piece is an upgrade too
                        if type(w.token) == "number" then upgrades[w.token] = true end
                    end
                end
            end
        end
    end
    return upgrades[item] == true
end
-- My BiS List's wanted items by the item a boss drops for them (ns.BisWants): the item itself,
-- and for a tier 1 raid piece the token its boss drops (owner's word of 2026-12-15: a token's
-- boss drops that BiS piece). `raid` items, on a raid list only (T1 and the lists the site adds
-- after it), count in a raid alone.
local function wantsByDrop(wants)
    local want, n = {}, 0
    for _, w in ipairs(type(wants) == "table" and wants or {}) do
        if type(w) == "table" and type(w.item) == "number" and type(w.slot) == "string" then
            n = n + 1
            local drop = type(w.token) == "number" and w.token or w.item
            local had = want[drop]
            -- one token stands for one piece of the class: the better place wins
            if not had or (had.worse and not w.worse) or (not had.worse == not w.worse and (w.rank or 99) < (had.rank or 99)) then
                want[drop] = w
            end
        end
    end
    return want, n
end
ns.BisWantsByDrop = wantsByDrop
function ns.BisByDungeon()
    if bis then return bis end
    bis = { by = {}, worse = {}, n = 0 }
    if not ns.HasBis() then return bis end
    local ok, wants = pcall(GulliMyBisList.Wants, { level = true, all = true, raids = true })
    if not ok or type(wants) ~= "table" then return bis end
    local want
    want, bis.n = wantsByDrop(wants)
    if bis.n == 0 then return bis end
    for key, rows in pairs((ns.Data and ns.Data.boss) or {}) do
        local seen, list = {}, nil
        local raid = ns.IsRaid and ns.IsRaid(key)
        for _, b in ipairs(rows) do
            for _, l in ipairs(b[9] or {}) do
                local w = want[l[1]]
                if w and w.raid and not raid then w = nil end
                if w then
                    local pct = ns.Chance and (ns.Chance(b[1], l[1], l[3])) or l[3] or 0
                    local e = seen[w.item]
                    if not e then
                        e = { item = w.item, slot = w.slot, slotName = w.slotName, rank = w.rank or 99,
                              quality = w.token == nil and l[2] or nil, boss = ns.BossName(b[1], b[2]), npc = b[1], pct = pct, worse = w.worse == true or nil,
                              token = w.token ~= nil and l[1] or nil }
                        seen[w.item] = e
                        list = list or {}
                        list[#list + 1] = e
                    elseif pct > e.pct then
                        e.boss, e.npc, e.pct = ns.BossName(b[1], b[2]), b[1], pct
                    end
                end
            end
        end
        if list then
            table.sort(list, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                if a.pct ~= b.pct then return a.pct > b.pct end
                return a.item < b.item
            end)
            local up, down = {}, {}
            for _, e in ipairs(list) do
                if e.worse then down[#down + 1] = e else up[#up + 1] = e end
            end
            if #up > 0 then bis.by[key] = up end
            if #down > 0 then bis.worse[key] = down end
        end
    end
    local ok2, name = pcall(function() return GulliMyBisList.ListName and GulliMyBisList.ListName() end)
    bis.name = ok2 and type(name) == "string" and name or nil
    return bis
end
function ns.BisIn(key) return ns.BisByDungeon().by[key] or {} end
function ns.BisWorse(key) return ns.BisByDungeon().worse[key] or {} end
local function topPicks(list)
    local n = 0
    for _, e in ipairs(list) do if e.rank == 1 then n = n + 1 end end
    return n
end

-- The orders this character can pick, in the order of its stage (owner's request of 2026-12-02):
-- while levelling the level, the quests, then My BiS; at the top level Reals and My BiS first and
-- the quests last.
ns.SORT_ORDER = { low = { "level", "quests", "bis", "reals" }, top = { "reals", "bis", "level", "quests" } }

-- The shelves (owner's request of 2026-12-11): the dungeons and the raids are two shelves of the
-- contents, picked by the bookmarks on the book's left edge (a track in the hub). A shelf has its
-- own orders: the raids by their size (`raids`) or by My BiS List.
ns.SHELVES = { "dungeons", "raids" }
ns.SHELF_SORTS = { raids = { "raids", "bis" } }
function ns.HasRaids()
    local r = ns.Data and ns.Data.raids
    return type(r) == "table" and next(r) ~= nil
end
function ns.Shelves()
    return ns.HasRaids() and ns.SHELVES or { "dungeons" }
end
function ns.Shelf()
    local s = ns.db and ns.db.shelf
    if s == "raids" and ns.HasRaids() then return "raids" end
    return "dungeons"
end
function ns.SetShelf(shelf)
    if ns.db then ns.db.shelf = shelf ~= "dungeons" and shelf or nil end
    ns.foldOpen, ns.peek = nil, nil
    if ns.Refresh then ns.Refresh() end
end

function ns.SortModes(level, shelf)
    local out = {}
    local list = ns.SHELF_SORTS[shelf or ns.Shelf()] or ns.SORT_ORDER[level >= ns.REAL_LEVEL and "top" or "low"]
    for _, m in ipairs(list) do
        if (m ~= "reals" or level >= ns.REAL_LEVEL) and (m ~= "bis" or ns.HasBis()) then
            out[#out + 1] = m
        end
    end
    return out
end

-- The order shown: the player's pick while it can be picked, else Reals at the top level and
-- the level below it; a raid shelf keeps its own pick.
function ns.SortMode(level, shelf)
    shelf = shelf or ns.Shelf()
    local pick = ns.db and (shelf == "raids" and ns.db.raidSort or ns.db.sort)
    local modes = ns.SortModes(level, shelf)
    for _, m in ipairs(modes) do if m == pick then return m end end
    if shelf == "raids" then return modes[1] end
    return level >= ns.REAL_LEVEL and "reals" or "level"
end
function ns.SetSort(mode)
    if ns.db then
        if ns.Shelf() == "raids" then ns.db.raidSort = mode else ns.db.sort = mode end
    end
    ns.foldOpen = nil
    if ns.Refresh then ns.Refresh() end
end

-- The dungeon the player is in, then the other wings of its instance: the keys of the
-- contents' first group. Empty outside a dungeon.
function ns.InsideKeys()
    local here = ns.CurrentDungeon and ns.CurrentDungeon()
    if not here then return {} end
    local keys, inst = { here.key }, ns.WINGS[here.key]
    if inst then
        for _, d in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do
            if d.key ~= here.key and ns.WINGS[d.key] == inst then keys[#keys + 1] = d.key end
        end
    end
    return keys
end

-- The contents in the order `mode`: a list of
--   { head = text, note = text }                     a group
--   { d = dungeon, metric = text, sub = text, zero } a dungeon with its number for this order
--   { fold = text, n = count, open = bool }          the rest, folded into one row
-- `counts` is key -> ns.Counts, `open` shows the folded dungeons, `shelf` dungeons or raids.
function ns.Contents(all, mode, level, counts, open, shelf)
    counts = counts or {}
    -- the raids only on their own shelf, the dungeons on the other one
    shelf = shelf or (mode == "raids" and "raids") or "dungeons"
    local kept = {}
    for _, d in ipairs(all) do
        if (d.raid ~= nil) == (shelf == "raids") then kept[#kept + 1] = d end
    end
    all = kept
    local function quests(d)
        local c = counts[d.key]
        return c and (c.log + c.take) or 0, c and c.log or 0
    end
    local groups, rest, foldText = {}, {}, shelf == "raids" and L.GRID_OTHER_RAIDS or L.GRID_OTHER
    local function group(head, note) local g = { head = head, note = note, rows = {} }; groups[#groups + 1] = g; return g end
    local function byLevel(a, b)
        if a.d.min ~= b.d.min then return a.d.min > b.d.min end
        return a.d.key < b.d.key
    end
    if mode == "reals" then
        local held, cap = ns.RealsHeld()
        local left = group(L.G_REALS_LEFT, held and (cap and L.REALS_HELD_CAP:format(held, cap) or L.REALS_HELD:format(held)) or nil)
        local done = group(L.G_REALS_DONE)
        foldText = L.G_REALS_NONE
        for _, d in ipairs(all) do
            local r = ns.Reals(d.key)
            local row = { d = d, n = r.left, metric = tostring(r.left), sub = L.M_OF:format(r.total), zero = r.left == 0 }
            if r.total == 0 then rest[#rest + 1] = { d = d, n = 0, metric = "", sub = "", zero = true }
            elseif r.left > 0 then left.rows[#left.rows + 1] = row
            else done.rows[#done.rows + 1] = row end
        end
    elseif mode == "bis" then
        local b = ns.BisByDungeon()
        local has = group(L.G_BIS, b.name)
        local none = group(L.G_BIS_NONE)
        for _, d in ipairs(all) do
            local list = b.by[d.key] or {}
            local top = topPicks(list)
            local sub = top > 0 and L.M_TOP:format(top) or L.M_LISTED
            if #list == 0 then sub = b.worse[d.key] and L.M_BETTER or "" end
            local row = { d = d, n = #list, top = top, metric = tostring(#list), sub = sub, zero = #list == 0 }
            if #list > 0 then has.rows[#has.rows + 1] = row
            elseif d.fits then none.rows[#none.rows + 1] = row
            else rest[#rest + 1] = row end
        end
    elseif mode == "raids" then
        local raids = group(L.G_RAIDS)
        for _, d in ipairs(all) do
            raids.rows[#raids.rows + 1] = { d = d, n = d.raid or 0, metric = tostring(d.raid or ""), sub = L.M_PLAYERS }
        end
    elseif mode == "quests" then
        local has = group(L.G_QUESTS)
        foldText = L.G_QUESTS_NONE
        for _, d in ipairs(all) do
            local n, log = quests(d)
            local row = { d = d, n = n, metric = tostring(n), sub = log > 0 and L.M_LOG:format(log) or (n > 0 and L.M_TAKE or ""), zero = n == 0 }
            if n > 0 then has.rows[#has.rows + 1] = row else rest[#rest + 1] = row end
        end
    else
        local fits = group(L.GRID_FITS)
        for _, d in ipairs(all) do
            local n = quests(d)
            local row = { d = d, n = n, metric = n > 0 and tostring(n) or "", sub = n > 0 and L.TAB_QUESTS or "", zero = n == 0 }
            if d.fits then fits.rows[#fits.rows + 1] = row else rest[#rest + 1] = row end
        end
        -- nothing for this level (a character below the first dungeon): the list is not folded
        if #fits.rows == 0 then
            fits.head = L.ALL_DUNGEONS
            fits.rows, rest = rest, {}
        end
    end
    -- Inside a dungeon its row comes first in every order, with the other wings of its instance
    -- (owner, 2026-12-01); the rows keep their numbers and leave their own group.
    local out, usual = {}, false
    local keys = ns.InsideKeys()
    if #keys > 0 then
        local at, got = {}, {}
        for i, k in ipairs(keys) do at[k] = i end
        local function take(rows)
            for i = #rows, 1, -1 do
                if at[rows[i].d.key] then got[#got + 1] = table.remove(rows, i) end
            end
        end
        for _, g in ipairs(groups) do take(g.rows) end
        take(rest)
        table.sort(got, function(a, b) return at[a.d.key] < at[b.d.key] end)
        if #got > 0 then
            out[#out + 1] = { head = L.G_INSIDE }
            for _, r in ipairs(got) do out[#out + 1] = r end
        end
    end
    -- The dungeons of this week's In Demand set come next for a level 60 character (Core.lua,
    -- ns.InDemandKeys), each still with its number for the order shown.
    if shelf ~= "raids" then
        local week, got = {}, {}
        for i, k in ipairs(ns.InDemandKeys and ns.InDemandKeys(level) or {}) do week[k] = i end
        local function take(rows)
            for i = #rows, 1, -1 do
                if week[rows[i].d.key] then got[#got + 1] = table.remove(rows, i) end
            end
        end
        for _, g in ipairs(groups) do take(g.rows) end
        take(rest)
        table.sort(got, function(a, b) return week[a.d.key] < week[b.d.key] end)
        if #got > 0 then
            out[#out + 1] = { head = L.G_IN_DEMAND, note = L.G_IN_DEMAND_NOTE }
            for _, r in ipairs(got) do out[#out + 1] = r end
        end
    end
    for _, g in ipairs(groups) do
        if #g.rows > 0 then
            if mode == "level" or mode == "raids" then
                table.sort(g.rows, function(a, b)
                    if a.d.min ~= b.d.min then return a.d.min < b.d.min end
                    return a.d.key < b.d.key
                end)
            else
                table.sort(g.rows, function(a, b)
                    if (a.top or 0) ~= (b.top or 0) then return (a.top or 0) > (b.top or 0) end
                    if a.n ~= b.n then return a.n > b.n end
                    return byLevel(a, b)
                end)
            end
            usual = true
            out[#out + 1] = { head = g.head, note = g.note }
            for _, r in ipairs(g.rows) do out[#out + 1] = r end
        end
    end
    if #rest > 0 then
        -- only the rest is left (no Reals taken note, nothing from the list): shown, not folded
        local alone = not usual
        table.sort(rest, function(a, b)
            if a.d.min ~= b.d.min then return a.d.min < b.d.min end
            return a.d.key < b.d.key
        end)
        if alone then
            out[#out + 1] = { head = foldText }
        else
            out[#out + 1] = { fold = foldText, n = #rest, open = open and true or false }
        end
        if alone or open then for _, r in ipairs(rest) do out[#out + 1] = r end end
    end
    return out
end

-- The first dungeon of the contents: what the title page shows before the mouse picks one.
function ns.FirstOf(contents)
    for _, r in ipairs(contents) do if r.d then return r.d end end
end

-- The title page of a dungeon: its chips and one block of rows, by the order shown.
--   chips = { { key, label, value, icon, tone } }
--   block = { kind = "bis"|"reals"|"quests"|"bosses", label, note, rows, more }
-- A block that would be empty gives way to the next one, so the page never stands empty.
function ns.TitlePage(d, level, mode, counts)
    local key = d.key
    local page = { d = d, name = ns.DungeonName(d), chips = {} }
    local killed, bosses = 0, 0
    if ns.BossProgress then killed, bosses = ns.BossProgress(key) end
    local chips = page.chips
    if d.raid then chips[#chips + 1] = { key = "players", label = L.CHIP_PLAYERS, value = tostring(d.raid) } end
    if bosses > 0 then chips[#chips + 1] = { key = "bosses", label = L.TAB_BOSSES, value = killed .. "/" .. bosses } end
    local c = (counts and counts[key]) or ns.Counts(key, level)
    local waiting = c.log + c.take
    chips[#chips + 1] = { key = "quests", label = L.TAB_QUESTS, value = tostring(waiting), tone = waiting > 0 and "good" or nil }
    local keys = ns.KeyState(key)
    if #keys > 0 then
        local have = true
        for _, k in ipairs(keys) do if not k.have then have = false end end
        chips[#chips + 1] = { key = "key", label = L.CHIP_KEY, value = have and L.KEY_IN_BAGS or L.KEY_NONE, tone = have and "good" or "warn" }
    end
    local reals = level >= ns.REAL_LEVEL and ns.Reals(key) or { total = 0, bosses = {} }
    if reals.total > 0 then
        chips[#chips + 1] = { key = "reals", label = L.SORT_REALS, value = reals.left .. "/" .. reals.total, icon = ns.REAL_ICON }
    end
    if ns.InDemandOf and ns.InDemandOf(key, level) then
        chips[#chips + 1] = { key = "demand", label = L.CHIP_DEMAND, value = L.CHIP_DEMAND_WEEK, tone = "good" }
    end
    local items = ns.BisIn(key)
    if #items > 0 and mode ~= "bis" then
        chips[#chips + 1] = { key = "bis", label = L.SORT_BIS, value = tostring(#items) }
    end

    local function cut(rows)
        local out = {}
        for i = 1, math.min(#rows, ns.PAGE_ROWS) do out[i] = rows[i] end
        return out, math.max(0, #rows - ns.PAGE_ROWS)
    end
    local blocks = {}
    -- the upgrades, then under their own head the items the character has better than
    blocks.bis = function()
        local worse = ns.BisWorse(key)
        if #items == 0 and #worse == 0 then return nil end
        local rows, more = cut(items)
        local down, less = cut(worse)
        if #items == 0 then
            return { kind = "bis", label = L.B_BIS_WORSE, note = L.B_COUNT:format(#worse), rows = down, more = less }
        end
        if #down > 0 then
            rows[#rows + 1] = { head = L.B_BIS_WORSE, note = L.B_COUNT:format(#worse) }
            for _, e in ipairs(down) do rows[#rows + 1] = e end
        end
        return { kind = "bis", label = L.B_BIS, note = L.B_COUNT:format(#items), rows = rows, more = more + less }
    end
    blocks.reals = function()
        if reals.total == 0 then return nil end
        local list = {}
        for _, b in ipairs(reals.bosses) do if not b.got then list[#list + 1] = b end end
        for _, b in ipairs(reals.bosses) do if b.got then list[#list + 1] = b end end
        local rows, more = cut(list)
        return { kind = "reals", label = L.B_REALS, note = L.B_LEFT:format(reals.left, reals.total), rows = rows, more = more }
    end
    blocks.quests = function()
        if waiting == 0 then return nil end
        local q = ns.Quests(key, level)
        local list = {}
        for _, e in ipairs(q.log) do list[#list + 1] = { id = e.id, name = e.name, level = e.level, state = "log" } end
        for _, e in ipairs(q.take) do list[#list + 1] = { id = e.id, name = e.name, level = e.level, state = "take" } end
        local rows, more = cut(list)
        return { kind = "quests", label = L.B_QUESTS, note = L.B_COUNT:format(#list), rows = rows, more = more }
    end
    blocks.bosses = function()
        local list = {}
        for _, b in ipairs(bossRows(key)) do
            if (b[7] or 0) == 0 then
                list[#list + 1] = { npc = b[1], name = ns.BossName(b[1], b[2]), display = b[6], level = math.max(b[4] or 0, b[5] or 0),
                                    kills = ns.Slain and ns.Slain(b[1]) or 0 }
            end
        end
        if #list == 0 then return nil end
        local rows, more = cut(list)
        return { kind = "bosses", label = L.TAB_BOSSES, note = killed .. "/" .. bosses, rows = rows, more = more }
    end
    local order = { bis = { "bis", "reals", "quests", "bosses" }, reals = { "reals", "bis", "quests", "bosses" },
                    quests = { "quests", "bis", "bosses" }, level = { "quests", "bis", "bosses" },
                    raids = { "bis", "bosses", "quests" } }
    for _, kind in ipairs(order[mode] or order.level) do
        page.block = blocks[kind]()
        if page.block then break end
    end
    return page
end
