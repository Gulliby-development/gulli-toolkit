-- One rule or list that two modules keep a copy of stays the same in both. A module works alone,
-- so it cannot read the other's list; this test loads both and compares them instead. A new pair
-- (AGENTS.md or a comment says "the same list as ...") gets its case here.
-- Run from the repository root: lua5.1 tests/shared/test.lua
local realPrint = print
local pass, fail = 0, 0

-- Each fake client replaces the globals, so one module loads after another and only its ns stays.
local loaded = {}
local function module(name)
    if not loaded[name] then
        dofile("tests/" .. name .. "/wow.lua")
        if Fake then pcall(Fake, {}) end
        loaded[name] = Load()
        print = realPrint
    end
    return loaded[name]
end
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then pass = pass + 1 else fail = fail + 1; realPrint("FAIL " .. name .. ": " .. tostring(err)) end
end
local function sorted(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = tostring(k) end
    table.sort(out)
    return table.concat(out, " ")
end
local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

test("the bosses that give a Real: Loot and Dungeon Journal", function()
    local loot, dj = module("loot"), module("dungeonprep")
    assert(size(loot.REAL_BOSSES) > 50, "Loot's list is empty")
    for npc in pairs(loot.REAL_BOSSES) do
        assert(dj.REAL_BOSSES[npc] or dj.REAL_AS[npc], "only in Loot: " .. npc)
    end
    for npc in pairs(dj.REAL_BOSSES) do assert(loot.REAL_BOSSES[npc], "only in Dungeon Journal: " .. npc) end
end)

-- weapon subclass -> My BiS List's word and whether it is two-handed
local WORD = { [0] = { "axe" }, [1] = { "axe", true }, [2] = { "bow" }, [3] = { "gun" }, [4] = { "mace" },
    [5] = { "mace", true }, [6] = { "polearm", true }, [7] = { "sword" }, [8] = { "sword", true },
    [10] = { "staff", true }, [13] = { "fist weapon" }, [15] = { "dagger" }, [16] = { "thrown" },
    [18] = { "crossbow" }, [19] = { "wand" } }

test("the weapons a class can learn: Merchant, Dungeon Journal and My BiS List", function()
    local J, dj, bis = module("merchant").J, module("dungeonprep"), module("mybislist")
    for _, class in ipairs(CLASSES) do
        for sub, w in pairs(WORD) do
            local can = J.CAN_USE[class].weapon[sub] == true
            local where = class .. " " .. (w[2] and "two-handed " or "") .. w[1]
            assert(dj.Fits(2, sub, "", class, 60) == can, "Dungeon Journal differs: " .. where)
            local b
            if w[2] then
                b = bis.TWO_HAND[class][w[1]] == true
            else
                b = bis.WEAPON[class][w[1]] == true
                -- a kind with both forms is listed when either can be used
                local two = w[1] == "axe" and 1 or w[1] == "mace" and 5 or w[1] == "sword" and 8
                if two and J.CAN_USE[class].weapon[two] then can = b and can or b end
            end
            assert(b == can, "My BiS List differs: " .. where)
        end
    end
end)

test("the class reagents: the hub's Ready card and Restock", function()
    local core, restock = module("toolkit"), module("restock")
    local function key(ranks)
        local out = {}
        for i, r in ipairs(ranks) do out[i] = tostring(r[1]) .. ":" .. r[2] .. ":" .. tostring(r[3]) end
        return table.concat(out, ",")
    end
    local function families(entry)
        local out = {}
        if type(entry[1]) == "table" and type(entry[1][1]) == "number" then return { key(entry) } end
        for _, f in ipairs(entry) do if type(f) == "table" and type(f[1]) == "table" then out[#out + 1] = key(f) end end
        return out
    end
    local n = 0
    for class, list in pairs(core.READY_CLASS_ITEMS) do
        local have = {}
        for _, k in ipairs(families(restock.PRESETS[class] or {})) do have[k] = true end
        for _, k in ipairs(list.key == "SHARDS" and {} or families(list)) do -- nobody buys a Soul Shard
            n = n + 1
            assert(have[k], class .. ": Restock lacks " .. k)
        end
    end
    assert(n > 3, "no reagent family was compared")
end)

test("the raid bosses: Buff Advisor and Dungeon Journal", function()
    local ba, dj = module("buffadvisor"), module("dungeonprep")
    local D, seen = dj.Data, {}
    for _, raid in ipairs(ba.RAIDS) do
        assert(D.raids[raid.key], "Dungeon Journal has no raid " .. raid.key)
        seen[raid.key] = true
        local rows = {}
        for _, b in ipairs(D.boss[raid.key]) do rows[b[1]] = b end
        for _, b in ipairs(raid.bosses) do
            local row = rows[b[1]]
            assert(row, raid.key .. ": Dungeon Journal has no boss " .. b[1])
            assert(D.ctype[b[1]] == b[5], b[2] .. ": another creature type")
            if (row[6] or 0) ~= 0 then assert(row[6] == b[4], b[2] .. ": another picture, " .. row[6]) end
            rows[b[1]] = nil
        end
        for npc, b in pairs(rows) do
            assert((b[7] or 0) ~= 0, raid.key .. ": Buff Advisor lacks " .. npc .. " " .. b[2])
        end
    end
    for key in pairs(D.raids) do assert(seen[key], "Buff Advisor lacks the raid " .. key) end
end)

test("the recipes the game does not give yet: Craft Profit and Atlas Treasury", function()
    local cp, tr = module("craftprofit"), module("treasury")
    for spell in pairs(tr.Data.gone.s) do
        assert(cp.Data.gone[spell], "Craft Profit still plans recipe " .. spell .. ", Treasury hides it")
    end
    -- and the other way: what Craft Profit never plans, Treasury hides or shows without a way to
    -- get it now (a drop, or nobody knows), never as a trainer's, a vendor's, a faction's or a quest's
    for _, rows in pairs(tr.Data.recipes) do
        for _, r in ipairs(rows) do
            if cp.Data.gone[r[1]] and not tr.Data.gone.s[r[1]] then
                local kind = tr.KINDS[r[8]]
                assert(kind == "other" or kind == "drop",
                       "Craft Profit hides recipe " .. r[1] .. " " .. r[2] .. ", Treasury gives it by " .. kind)
            end
        end
    end
end)

test("the standing a vendor's pattern asks for: Atlas Treasury and Craft Profit", function()
    local cp, tr = module("craftprofit").Data, module("treasury").Data
    local sold, side, n = {}, {}, 0
    for _, e in pairs(cp.src) do if e[1] == "v" then sold[e[2]] = true end end
    for _, f in ipairs(tr.factions) do side[f[1]] = f[3] end
    for id, rows in pairs(tr.rep) do
        for _, r in ipairs(rows) do
            if sold[r[1]] and r[2] > 4 then
                local mine = cp.rep[r[1]]
                assert(mine and mine[1] == r[2], "Craft Profit has no standing " .. r[2] .. " for pattern " .. r[1])
                local want, has = id .. "|" .. (side[id] == "" and "AH" or side[id]), false
                for i = 2, #mine do
                    if mine[i]:match("^%d+|%a+") == want then has = true end
                    local who = mine[i]:match("^%d+|%a+|(.+)$")
                    assert(not who or cp.npc[who], r[1] .. ": no place for the vendor " .. tostring(who))
                end
                assert(has, r[1] .. ": Craft Profit does not know that faction " .. want .. " sells it")
                n = n + 1
            end
        end
    end
    assert(n > 300, "too few compared: " .. n)
    assert(cp.rep[13517] and cp.rep[13517][1] == 8, "Alchemist's Stone is sold at Exalted")
end)

test("the patterns of the raids' ordinary enemies: Dungeon Journal, Atlas Treasury and Craft Profit", function()
    local dj, tr, cp = module("dungeonprep").Data, module("treasury"), module("craftprofit").Data
    local n = 0
    for key in pairs(dj.raids) do
        local drops = {}
        for _, row in ipairs(dj.zone[key] or {}) do drops[row[1]] = true end
        for _, rows in pairs(tr.Data.recipes) do
            for _, r in ipairs(rows) do
                local kind = tr.KINDS[r[8]]
                if drops[r[9]] and (kind == "drop" or kind == "other") then
                    n = n + 1
                    local named = false
                    for _, spot in ipairs(tr.Data.rdrop.drops[r[9]] or {}) do
                        if tr.Data.rdrop.areas[spot[1]] and spot[2] == "" then named = true end
                    end
                    assert(named, key .. ": Treasury names no raid for pattern " .. r[9])
                    assert(not tr.Data.gone.s[r[1]] and not cp.gone[r[1]], key .. ": recipe " .. r[1] .. " is hidden")
                end
            end
        end
    end
    assert(n >= 40, "the raids' patterns: " .. n)
end)

test("which quest items go to the auction: Farm Tracker and Loot's feed", function()
    local item = {}
    local function facts() return "Item", nil, 1, 1, nil, nil, nil, nil, nil, nil, item.sell, 12, 0, item.bind end
    local farm, loot = module("farmtrack"), module("loot")
    for _, ns in ipairs({ farm, loot }) do ns.Skin.AuctionPrice = function() return 5000 end end
    local old = C_Item
    C_Item = { GetItemInfo = facts }
    farm.ItemFacts = function(id) return { id = id, quality = 1, ilvl = 1, sell = item.sell, class = 12, sub = 0, bind = item.bind } end
    for bind = 0, 4 do
        item.bind, item.sell = bind, 0
        local a, b = farm.ItemValue(1) or 0, loot.FeedValue(1) or 0
        assert(a == b, "bind " .. bind .. ": Farm Tracker " .. a .. ", Loot " .. b)
        assert((a > 0) == (bind ~= 1 and bind ~= 4), "bind " .. bind)
    end
    item.bind = 0
    for _, sell in ipairs({ 30, 6000 }) do -- the vendor less, the vendor more
        item.sell = sell
        local a, b = farm.ItemValue(1), loot.FeedValue(1)
        assert(a == b, "sell " .. sell .. ": Farm Tracker " .. a .. ", Loot " .. b)
    end
    C_Item = old
end)

-- The hub's macro picks the food of the bags, Buff Advisor plans with it: the same foods, the same
-- numbers. Below 25 the two sources differ by a level or a holiday food, which no kit turns on.
test("buff food: the hub's consumable macros and Buff Advisor", function()
    local hub, advisor = module("toolkit"), module("buffadvisor")
    local STAT = { str = "STRENGTH", agi = "AGILITY", sta = "STAMINA", int = "INTELLECT", spi = "SPIRIT",
        ap = "ATTACK_POWER", sp = "SPELL_DAMAGE", heal = "HEALING", crit = "CRIT" }
    -- armour food is left out of the hub's list on purpose
    local ONLY_ADVISOR = { [286152] = true }
    local items, listed, seen, wrong = advisor.Data().items, {}, 0, {}
    for _, e in ipairs(hub.MACRO_LISTS.BUFF) do
        local id, level, stats = e[1], e[2], e[3]
        listed[id] = true
        if level >= 25 then
            seen = seen + 1
            local it = items[id]
            if not it or it.slot ~= "food" then
                wrong[id .. " not in Buff Advisor"] = true
            else
                if it.level ~= level then wrong[id .. " level"] = true end
                if size(it.stats or {}) ~= size(stats) then wrong[id .. " stats"] = true end
                for k, v in pairs(stats) do
                    if (it.stats or {})[STAT[k]] ~= v then wrong[id .. " " .. k] = true end
                end
            end
        end
    end
    for id, it in pairs(items) do
        if it.slot == "food" and it.level >= 25 and it.stats and next(it.stats) and not listed[id] and not ONLY_ADVISOR[id] then
            wrong[id .. " not in the hub"] = true
        end
    end
    assert(seen > 30, "only " .. seen .. " foods compared")
    assert(not next(wrong), "differs: " .. sorted(wrong))
end)

test("the levels of the zones: Legacy and Gathering", function()
    local legacy, gathering = module("legacy"), module("gathering")
    local seen = 0
    for map, lv in pairs(legacy.ZONE_LEVELS) do
        local zone = gathering.Routes.Zone(map)
        local own = zone and zone.levels
        if own then
            seen = seen + 1
            assert(own[1] == lv[1] and own[2] == lv[2], "differs: " .. map)
        end
    end
    assert(seen > 35, "only " .. seen .. " zones compared")
end)

test("every module with tooltip lines has its place in the block", function()
    local S = module("toolkit").Skin
    local order = {}
    for _, k in ipairs(S.TIP_ORDER) do order[k] = true end
    local missing, found = {}, 0
    for file in io.popen("ls Gulli-*/*.lua Gulli-*/Tweaks/*.lua"):lines() do
        if not file:find("Skin.lua", 1, true) then
            for line in io.lines(file) do
                local key = line:match('TipProvider%("%a+",%s*"(%w+)"')
                if key then
                    found = found + 1
                    if not order[key] then missing[key] = true end
                end
            end
        end
    end
    assert(found > 10, "no provider found")
    assert(not next(missing), "not in S.TIP_ORDER: " .. sorted(missing))
end)

test("the side of a PvP item: Atlas Treasury and My BiS List", function()
    local P, items = module("treasury").Data.pvp, module("mybislist").Data.item
    local side = {}
    local function add(id, s)
        if id and id ~= 0 then side[id] = (side[id] and side[id] ~= s) and "AH" or s end
    end
    for _, s in ipairs(P.sets) do
        for _, piece in ipairs(s[5]) do add(piece[2], s[1]); add(piece[3], s[1]) end
    end
    for _, w in ipairs(P.weapons) do add(w[1], w[2]) end
    for _, r in ipairs(P.rewards) do add(r[3], r[2]) end
    local seen = 0
    for id, s in pairs(side) do
        if items[id] and s ~= "AH" then
            seen = seen + 1
            assert(items[id][6] == s, "item " .. id .. " is " .. s .. " in Atlas Treasury, " .. tostring(items[id][6]) .. " here")
        end
    end
    assert(seen > 100, "only " .. seen .. " items compared")
end)

realPrint(("shared: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
