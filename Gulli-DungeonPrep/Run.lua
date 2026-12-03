-- The run tracker's rules (owner's request of 2026-12-02): what one visit of a dungeon copy
-- brought (the coins picked up, the experience), which wing it is, and the bosses and rares as
-- circles with how many items of My BiS List each can drop. RunTracker.lua only draws them.

local _, ns = ...

local function data() return ns.Data or {} end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function now() return (GetTime and GetTime()) or time() end

-- Money that came in counts as picked-up coins only with the game's loot money line this
-- close to it, before or after.
ns.RUN_MONEY_WAIT = 2
-- A group of bosses of which only one comes in a run (the Ring of Law): any kill is the stop's.
ns.RUN_ANY = { LAW = true }
-- At most this many circles in a row (owner).
ns.RUN_ROW = 5

local function inside()
    if not IsInInstance then return false end
    local ok, kind = IsInInstance()
    return ok and (kind == "party" or kind == "raid") or false
end

local function instanceMap()
    if not GetInstanceInfo then return nil end
    local id = select(8, GetInstanceInfo())
    return type(id) == "number" and id or nil
end

local function me()
    local guid = UnitGUID and UnitGUID("player")
    return type(guid) == "string" and guid or "?"
end

-- The numbers of one visit: ns.db.runStat = { map, copy, who, money, xp, at }. One copy of an
-- instance is one reset (owner, 2026-12-02): another copy, another instance or another
-- character starts from zero, a reload and a walk out and back in keep them.
local function fresh(map, copy)
    local s = { map = map, copy = copy, who = me(), money = 0, xp = 0, at = time() }
    ns.db.runStat = s
    return s
end

local lastMoney, lastXP, lastMax
local pendMoney, pendAt, lootAt, questMoney, questAt

local function baseline()
    local m = GetMoney and GetMoney()
    lastMoney = (type(m) == "number" and not secret(m)) and m or nil
    local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
    if type(xp) == "number" and not secret(xp) and type(max) == "number" and not secret(max) then
        lastXP, lastMax = xp, max
    else
        lastXP, lastMax = nil, nil
    end
    pendMoney, pendAt, lootAt, questMoney, questAt = nil, nil, nil, nil, nil
end

function ns.RunStat()
    return ns.db and ns.inRun and ns.db.runStat or nil
end

-- A loading screen or a new zone: inside a dungeon the visit's numbers are found again or
-- started; outside nothing counts and a tracker closed by its cross may show again.
function ns.RunEnter()
    if not ns.db then return end
    if not inside() then
        ns.inRun, ns.runClosed, ns.seenWing = nil, nil, nil
        return
    end
    local map, s = instanceMap(), ns.db.runStat
    -- a new area inside the same instance changes nothing
    if ns.inRun and s and (not map or s.map == map) then return end
    ns.inRun, ns.seenWing = true, nil
    baseline()
    if not s or s.who ~= me() or (map and s.map and s.map ~= map) then
        fresh(map)
    elseif map and not s.map then
        s.map = map
    end
end

-- A creature of the copy the player is in was seen (Map.lua, ns.SawCopy): another copy than
-- the numbers were counted in is a reset.
function ns.RunStatCopy(map, copy)
    if not (ns.db and ns.inRun and copy) then return end
    local s = ns.db.runStat
    if not s or s.who ~= me() or (s.map and s.map ~= map) then fresh(map, copy) return end
    s.map = map
    if not s.copy then s.copy = copy return end
    if s.copy ~= copy then fresh(map, copy) end
end

-- The instance was reset, or the player started a new run by hand: from zero.
function ns.RunStatReset()
    if not ns.db then return end
    ns.db.runStat = nil
    if ns.inRun then
        fresh(instanceMap(), ns.here and ns.here.copy or nil)
        baseline()
    end
end

local function addMoney(n)
    local s = ns.RunStat()
    if s and n > 0 then s.money = (s.money or 0) + n end
end

local function vendorOpen()
    return MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() or false
end

-- PLAYER_MONEY: only coins picked up count (owner, 2026-12-02), so a gain waits for the game's
-- loot money line; a quest's reward, a sale and a trade never have one. The line's text is
-- never read.
function ns.RunMoney()
    local m = GetMoney and GetMoney()
    if type(m) ~= "number" or secret(m) then return false end
    local gain = lastMoney and (m - lastMoney) or 0
    lastMoney = m
    if gain <= 0 or not ns.RunStat() or vendorOpen() then return false end
    local t = now()
    if questMoney and questAt and t - questAt <= ns.RUN_MONEY_WAIT then
        local take = math.min(gain, questMoney)
        gain, questMoney = gain - take, questMoney - take
        if gain <= 0 then return false end
    end
    if lootAt and t - lootAt <= ns.RUN_MONEY_WAIT then
        addMoney(gain)
        return true
    end
    if pendAt and t - pendAt > ns.RUN_MONEY_WAIT then pendMoney = nil end
    pendMoney, pendAt = (pendMoney or 0) + gain, t
    return false
end

-- CHAT_MSG_MONEY: the game said coins were looted (the player's own or a share).
function ns.RunLootMoney()
    if not ns.RunStat() then return false end
    local t = now()
    lootAt = t
    local had = pendMoney and pendAt and t - pendAt <= ns.RUN_MONEY_WAIT and pendMoney or nil
    pendMoney, pendAt = nil, nil
    if had then addMoney(had) return true end
    return false
end

-- QUEST_TURNED_IN: its money is no loot.
function ns.RunQuestMoney(money)
    if type(money) ~= "number" or secret(money) or money <= 0 then return end
    questMoney, questAt = money, now()
    if pendMoney then pendMoney = math.max(0, pendMoney - money) end
end

-- PLAYER_XP_UPDATE: what the bar gained; a level up adds the rest of the old level.
function ns.RunXP()
    local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
    if type(xp) ~= "number" or secret(xp) or type(max) ~= "number" or secret(max) then return false end
    local gain = 0
    if lastXP then
        gain = xp - lastXP
        if gain < 0 then gain = (lastMax or lastXP) - lastXP + xp end
    end
    lastXP, lastMax = xp, max
    local s = ns.RunStat()
    if not s or gain <= 0 then return false end
    s.xp = (s.xp or 0) + gain
    return true
end

-- Whether the character still levels: at the top level the tracker has no experience tile.
function ns.RunLevels()
    local level = UnitLevel and UnitLevel("player")
    if type(level) ~= "number" or secret(level) then return false end
    local top = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if type(top) ~= "number" or top <= 0 then top = 60 end
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    return level < top
end

-- A boss or a rare of the journal in `unit` (target, mouseover, a nameplate): its name in the
-- client's language is kept for the target macro, and in an instance of several wings it tells
-- the wing until a kill does. Returns true when the wing changed.
function ns.NoteSeen(unit)
    if not (ns.db and ns.inRun and type(unit) == "string" and UnitGUID) then return false end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or secret(guid) then return false end
    local npc = ns.NpcOf(guid)
    local key = npc and ns.BossDungeon(ns.BossMain(npc))
    if not key then return false end
    local okName, name = pcall(UnitName, unit)
    if okName and type(name) == "string" and not secret(name) and name ~= "" then
        ns.db.names = ns.db.names or {}
        ns.db.names[npc] = name
    end
    if ns.WINGS[key] and ns.seenWing ~= key then
        ns.seenWing = key
        return true
    end
    return false
end

-- The name /targetexact needs: the one seen on the creature, else the client's own from the
-- creature's link, else the data's English one.
local asked = {}
function ns.BossTargetName(npc, english)
    local saved = ns.db and ns.db.names and ns.db.names[npc]
    if saved then return saved end
    if asked[npc] then return asked[npc] end
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if get then
        local ok, info = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npc))
        local line = ok and type(info) == "table" and type(info.lines) == "table" and info.lines[1]
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not secret(text) and text ~= "" and text ~= UNKNOWNOBJECT
            and text ~= RETRIEVING_DATA then
            asked[npc] = text
            return text
        end
    end
    return english
end

-- The target macro of a circle: one boss by its exact name; for a group the names one after
-- another, the later ones only while nothing is targeted. Cut to the game's 255 characters.
function ns.RunMacro(names)
    if #names == 0 then return "" end
    if #names == 1 then return "/targetexact " .. names[1] end
    local out = "/cleartarget [nocombat]"
    for i, n in ipairs(names) do
        local line = "\n/targetexact " .. (i > 1 and "[noexists] " or "") .. n
        if #out + #line > 255 then break end
        out = out .. line
    end
    return out
end

-- My BiS List's upgrades by the boss that drops them: npc -> { { item, pct, slotName, rank } }.
-- Only what is better than what is worn and not carried counts (owner, 2026-12-02). Kept
-- until the bags change.
local bisBy
function ns.RunBisStale() bisBy = nil end
local function bisOf(npc)
    if not bisBy then
        bisBy = {}
        local want = {}
        if ns.HasBis and ns.HasBis() then
            local ok, wants = pcall(GulliMyBisList.Wants, { level = true })
            if ok and type(wants) == "table" then
                for _, w in ipairs(wants) do
                    if type(w) == "table" and w.item and not w.worse then want[w.item] = w end
                end
            end
        end
        if next(want) then
            for _, rows in pairs(data().boss or {}) do
                for _, b in ipairs(rows) do
                    local list
                    for _, l in ipairs(b[9] or {}) do
                        local w = want[l[1]]
                        if w then
                            list = list or {}
                            list[#list + 1] = { item = l[1], quality = l[2], pct = l[3] or 0,
                                                slotName = w.slotName, rank = w.rank or 99 }
                        end
                    end
                    if list then bisBy[b[1]] = list end
                end
            end
        end
    end
    return bisBy[npc]
end

-- The circles of a dungeon: the bosses on its way in order, then the rares. A group that is
-- one stop of a run (the arena, the balcony) is one circle. Each: { npc, npcs, name, names,
-- level, display, rare, group, dead, killed, of, bis = { items }, next }.
function ns.RunCircles(key)
    local bosses, rares, groups = {}, {}, {}
    local run = ns.Run(key)
    local function died(npc)
        return run.killed[npc] == true or (run.each or {})[npc] == true
    end
    for _, b in ipairs((data().boss or {})[key] or {}) do
        local flag = b[7] or 0
        if flag ~= 2 then
            local g = ns.BossGroup(b[1])
            local c = g and g.one and groups[g.key]
            if not c then
                c = { npc = b[1], npcs = {}, name = b[2], names = {}, level = b[5] or b[4] or 0,
                      display = ns.DisplayOf(b), rare = flag == 1, killed = 0, bis = {} }
                if g and g.one then
                    c.group, c.name = g.key, ns.GroupName(g)
                    groups[g.key] = c
                end
                local list = c.rare and rares or bosses
                list[#list + 1] = c
            end
            c.npcs[#c.npcs + 1] = b[1]
            -- two bosses shown as one entry ("A and B"): each by its own name
            local also = (data().also or {})[b[1]]
            c.names[#c.names + 1] = ns.BossTargetName(b[1], also and b[2]:match("^(.-) and ") or b[2])
            for _, a in ipairs(also or {}) do c.names[#c.names + 1] = ns.BossTargetName(a[1], a[3]) end
            if died(b[1]) then c.killed = c.killed + 1 end
            local seen = {}
            for _, e in ipairs(c.bis) do seen[e.item] = true end
            for _, e in ipairs(bisOf(b[1]) or {}) do
                if not seen[e.item] then c.bis[#c.bis + 1] = e end
            end
        end
    end
    local dead, nextSet = 0, false
    for _, list in ipairs({ bosses, rares }) do
        for _, c in ipairs(list) do
            c.of = #c.npcs
            if c.group and ns.RUN_ANY[c.group] then
                c.dead = c.killed > 0
            elseif c.group then
                c.dead = c.killed >= c.of
            else
                c.dead = ns.RunKilled(key, c.npc)
            end
            table.sort(c.bis, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                return a.item < b.item
            end)
        end
    end
    for i, c in ipairs(bosses) do
        c.index = i
        if c.dead then dead = dead + 1
        elseif not nextSet then c.next, nextSet = true, true end
    end
    return bosses, rares, dead
end

-- A sample for the hub's Unlock mode, outside a dungeon.
local function sample()
    local bosses = {}
    for i = 1, 5 do
        bosses[i] = { npc = 0, npcs = {}, name = "", names = {}, level = 0, display = 0, bis = {},
                      dead = i < 3, next = i == 3, index = i, of = 1, killed = 0, sample = true }
    end
    return { sample = true, name = ns.L.RUN_TITLE, money = 0, xp = 0, xpPct = 0, showXP = false,
             bosses = bosses, rares = {}, dead = 2, total = 5, secs = 0 }
end

-- What the tracker shows now, or nil outside a dungeon: { key, name, guess, money, xp, xpPct,
-- showXP, bosses, rares, dead, total, secs }. With `moving` (the Unlock mode) a sample.
function ns.RunTrackerView(moving)
    if not ns.db then return nil end
    local d, how = nil, nil
    if ns.inRun then d, how = ns.CurrentDungeon() end
    if not d then return moving and sample() or nil end
    local s = ns.db.runStat or {}
    local bosses, rares, dead = ns.RunCircles(d.key)
    local max = UnitXPMax and UnitXPMax("player")
    local pct = 0
    if type(max) == "number" and not secret(max) and max > 0 then pct = (s.xp or 0) / max * 100 end
    return { key = d.key, name = ns.DungeonName(d), guess = how == "guess",
             money = s.money or 0, xp = s.xp or 0, xpPct = pct, showXP = ns.RunLevels(),
             bosses = bosses, rares = rares, dead = dead, total = #bosses,
             secs = math.max(0, time() - (s.at or time())) }
end

-- Whether the tracker shows: its switch (on at first, owner's decision of 2026-12-02), inside
-- a dungeon, and not closed by its cross for this visit.
function ns.RunTrackerOn()
    return ns.db ~= nil and ns.Get("runTracker") == true and not ns.runClosed and ns.inRun == true
end

-- The rares of a dungeon go into Gulli Mob Finder's list once the tracker shows it (behind
-- `runRares`, under the tracker's switch). Mob Finder gives each rare once, so one the player
-- took off its list stays off; here each dungeon is sent once a session. Returns how many were new.
local raresSent = {}
function ns.RaresToFinder(key)
    if not (ns.db and key and ns.Get("runTracker") == true and ns.Get("runRares") == true) then return 0 end
    if raresSent[key] then return 0 end
    local api = type(GulliMobFinder) == "table" and GulliMobFinder.AddRares
    if type(api) ~= "function" then return 0 end
    local list = {}
    for _, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 1 then list[#list + 1] = { b[1], ns.BossTargetName(b[1], b[2]) } end
    end
    raresSent[key] = true
    if #list == 0 then return 0 end
    local name = ns.DungeonName(key)
    local ok, n = pcall(api, list, name ~= "" and name or nil)
    return ok and tonumber(n) or 0
end
function ns.RaresSentReset() raresSent = {} end

-- The lines of a circle's tooltip: { text, color key } (gold, text, muted, good, warn).
function ns.RunTip(c, total)
    local L = ns.L
    local out = { { c.name, "gold" } }
    if c.rare then
        out[#out + 1] = { L.RUN_RARE:format(c.level), "muted" }
    else
        out[#out + 1] = { L.RUN_BOSS_N:format(c.index or 0, total or 0, c.level), "muted" }
    end
    if c.group and c.of > 1 and not ns.RUN_ANY[c.group] then
        out[#out + 1] = { L.RUN_GROUP_N:format(c.killed, c.of), "muted" }
    end
    if c.dead then out[#out + 1] = { L.RUN_DEAD_TIP, "good" } end
    for _, e in ipairs(c.bis) do
        out[#out + 1] = { item = e.item, pct = e.pct, slotName = e.slotName }
    end
    out[#out + 1] = { L.RUN_CLICK, "muted" }
    return out
end
