-- The PvP challenges: honor ranks, the weekly Field of Honor quests of the Season Journey and the
-- battleground reputations. The achievement data says nothing about their time, so this file
-- guesses it from the rank points, the quests this character has not done and the reputation
-- still missing. Numbers are WoW Forever's of season 1 (Wowhead's PvP overview and Warcraft
-- Tavern, patch 1.60.1, 2026-12-07); a change of season changes them here.

local _, ns = ...
local L = ns.L

local WEEK = 7 * 24 * 3600

ns.PVP = {
    -- Rank points from rank 0 to the start of each rank.
    RP = { 750, 1650, 2700, 3900, 5250, 6750, 8400, 10200, 12150, 14250, 16600, 19100, 21750, 24750 },
    -- The first week of the season whose cap lets a rank be reached (ranks 1-3 from week 1).
    RANK_WEEK = { 1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 7, 8, 9, 10 },
    -- Players report: past rank 3 only from level 40, past rank 7 only at 60.
    RANK_LEVEL = function(rank) return rank <= 3 and 10 or rank <= 7 and 40 or 60 end,
    WIN_RP = 150, LOSS_RP = 35, WIN_SHARE = 0.5, -- rank points of one battleground
    BG_MIN = 25,                                  -- minutes of one battleground with the queue
    REP_HOUR = 1200,                              -- battleground reputation an hour
    REP_EXALTED = 42000,                          -- from Neutral to Exalted
    FOH_LEVEL = 60,
    FOH_TRAVEL = 600,                             -- to Wizzik Dustfizz in Gadgetzan and back
    -- The first weekly reset of the season: Americas (and the others) and Europe.
    SEASON_START = { us = 1793718000, eu = 1793764800 },
}
-- The Field of Honor quests by week: quest id, rank points, minutes it takes.
ns.FOH = {
    { id = 96912, rp = 500, min = 20 },  -- win 10 duels
    { id = 96913, rp = 500, min = 75 },  -- 3 Warsong Gulch battles
    { id = 96914, rp = 500, min = 90 },  -- 25 kills in Warsong Gulch
    { id = 96915, rp = 750, min = 75 },  -- 3 Arathi Basin battles
    { id = 96916, rp = 750, min = 90 },  -- 25 kills in Arathi Basin
    { id = 96917, rp = 750, min = 75 },  -- Darkspear Islands
    { id = 96918, rp = 750, min = 90 },  -- Darkspear Islands
    { id = 96919, rp = 750, min = 45 },  -- Gurubashi Arena
    { id = 96920, rp = 750, min = 90 },  -- Alterac Valley
    { id = 96921, rp = 750, min = 45 },  -- Gadgetzan
}
ns.FOH_WEEK = {}
for w, q in ipairs(ns.FOH) do ns.FOH_WEEK[q.id] = w end
-- The lowest level of a battleground's reputation by faction id; another one from level 10.
ns.REP_LEVEL = { [890] = 10, [889] = 10, [509] = 20, [510] = 20, [730] = 51, [729] = 51 }

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

-- The week of the season now (1 the first), and the time the next week starts.
function ns.SeasonWeek(now)
    now = now or (time and time()) or 0
    local region = GetCurrentRegion and tonumber((call(GetCurrentRegion))) or 1
    local first = region == 3 and ns.PVP.SEASON_START.eu or ns.PVP.SEASON_START.us
    local D = C_DateAndTime
    local untilReset = D and tonumber((call(D.GetSecondsUntilWeeklyReset)))
    local nextReset = untilReset and (now + untilReset) or (first + (math.floor((now - first) / WEEK) + 1) * WEEK)
    -- the weeks between the first reset and the next one, rounded: the reset hour may move
    local week = math.floor((nextReset - first) / WEEK + 0.5)
    return math.max(1, week), nextReset
end

-- Days until a week of the season opens; 0 when it is open.
function ns.DaysUntilWeek(w, now)
    now = now or (time and time()) or 0
    local cur, nextReset = ns.SeasonWeek(now)
    if w <= cur then return 0 end
    return math.ceil((nextReset + (w - cur - 1) * WEEK - now) / 86400)
end

-- What this character did: its highest rank and its Field of Honor quests (for the snapshot).
function ns.ReadPvp()
    local rank
    local _, top = call(GetPVPLifetimeStats)
    top = tonumber(top)
    -- Only a PvPRanks value (0..18) is a rank: WoW Forever gave 52 on characters of level 1.
    if top and top >= 5 and top <= 18 then rank = top - 4 elseif top and top >= 0 and top < 5 then rank = 0 end
    local foh, any = {}, false
    local Q = C_QuestLog
    if Q and Q.IsQuestFlaggedCompleted then
        for _, q in ipairs(ns.FOH) do
            local done = call(Q.IsQuestFlaggedCompleted, q.id)
            if done ~= nil then any = true end
            if done then foh[q.id] = true end
        end
    end
    return rank, any and foh or nil
end

local function rankOf(name)
    for n in tostring(name or ""):gmatch("%d+") do
        n = tonumber(n)
        if n and ns.PVP.RP[n] then return n end
    end
end

-- The words the Field of Honor quests start with in the client's language ("Field of Honor"),
-- from the first quest's title; nil while the client does not know it.
local function fohWords()
    local Q = C_QuestLog
    local t = Q and call(Q.GetTitleForQuestID, ns.FOH[1].id)
    if type(t) ~= "string" or t == "" then return nil end
    return t:match("^(.-)%s*[:：]") or nil
end

-- Which kind of PvP challenge: foh (its quests), rep (a reputation), rank, or nil.
function ns.PvpKind(ch)
    for _, p in ipairs(ch.parts or {}) do
        if p.type == 27 and ns.FOH_WEEK[tonumber(p.asset) or 0] then return "foh" end
    end
    local words = fohWords()
    if (words and words ~= "" and tostring(ch.name or ""):find(words, 1, true))
        or tostring(ch.name or ""):find("Field of Honor", 1, true) then
        return "foh"
    end
    for _, p in ipairs(ch.parts or {}) do if p.type == 46 then return "rep" end end
    if rankOf(ch.name) then return "rank" end
end

-- Reads the challenge once after the scan: the rank, the weeks or the reputation it asks for.
function ns.PvpRefine(ch)
    local kind = ns.PvpKind(ch)
    ch.pvp = kind
    if kind == "rank" then
        ch.rank = rankOf(ch.name)
        ch.minLevel = ns.PVP.RANK_LEVEL(ch.rank)
    elseif kind == "foh" then
        ch.weeks = {}
        for _, p in ipairs(ch.parts) do
            local w = p.type == 27 and ns.FOH_WEEK[tonumber(p.asset) or 0]
            if w then ch.weeks[#ch.weeks + 1] = { week = w, done = p.done } end
        end
        if #ch.weeks == 0 then
            -- the game names no quest: the week of the name ("Field of Honor: Week 4")
            local w = tonumber(tostring(ch.name or ""):match("(%d+)"))
            if w and ns.FOH[w] then ch.weeks[1] = { week = w, done = ch.done } end
        end
        ch.minLevel = ns.PVP.FOH_LEVEL
    elseif kind == "rep" then
        for _, p in ipairs(ch.parts) do
            if p.type == 46 then
                ch.faction = tonumber(p.asset)
                local req, qty = tonumber(p.req) or 0, tonumber(p.qty) or 0
                ch.repLeft = p.done and 0 or (req > qty and req > 1 and req - qty or ns.PVP.REP_EXALTED)
                break
            end
        end
        ch.minLevel = ns.REP_LEVEL[ch.faction or 0] or 10
    end
end

-- The Field of Honor quests a character has not done that are open now, best rank points a
-- minute first.
local function openFoh(c)
    local cur = ns.SeasonWeek()
    local out = {}
    for w, q in ipairs(ns.FOH) do
        if w <= cur and not (c.foh and c.foh[q.id]) then out[#out + 1] = q end
    end
    table.sort(out, function(a, b) return a.rp / a.min > b.rp / b.min end)
    return out
end

-- The time of one PvP challenge for one character (its snapshot c; me when it plays now).
-- Returns the seconds (nil when nothing is known) and what the line under the step shows:
-- { rp, bgs, quests, weeks, rep, wait }.
function ns.PvpEta(ch, c, me)
    local P = ns.PVP
    c = c or {}
    local info = { wait = 0 }
    if ch.pvp == "rank" then
        local N = ch.rank
        -- a rank above 14 is a wrong read of an older version: nothing is known then
        local saved = tonumber(c.pvpRank)
        local cur = math.min(saved and saved <= #P.RP and saved or 0, N)
        local need = P.RP[N] - (cur > 0 and P.RP[cur] or 0)
        local sec, quests, travel = 0, 0, false
        if (c.level or 0) >= P.FOH_LEVEL then
            for _, q in ipairs(openFoh(c)) do
                if need <= 0 then break end
                need, sec, quests = need - q.rp, sec + q.min * 60, quests + 1
                travel = true
            end
        end
        need = math.max(0, need)
        local perBG = P.WIN_SHARE * P.WIN_RP + (1 - P.WIN_SHARE) * P.LOSS_RP
        local bgs = math.ceil(need / perBG)
        sec = sec + bgs * P.BG_MIN * 60 + (travel and P.FOH_TRAVEL or 0)
        info.rp, info.bgs, info.quests = need, bgs, quests
        -- The rank is there already (ranks never fall), the account's challenge is not: only a
        -- login on that character is left, never "0 battlegrounds".
        if cur >= N then info.have = N end
        info.wait = ns.DaysUntilWeek(P.RANK_WEEK[N] or 1)
        return sec, info
    elseif ch.pvp == "foh" then
        local weeks, sec, wait = {}, 0, 0
        for _, w in ipairs(ch.weeks or {}) do
            local q = ns.FOH[w.week]
            local done = (me and w.done) or (c.foh and c.foh[q.id])
            if not done then
                weeks[#weeks + 1] = w.week
                sec = sec + q.min * 60
                wait = math.max(wait, ns.DaysUntilWeek(w.week))
            end
        end
        if #weeks == 0 then return nil, info end
        info.weeks, info.wait = weeks, wait
        return sec + P.FOH_TRAVEL, info
    elseif ch.pvp == "rep" then
        local left = me and ch.repLeft or P.REP_EXALTED
        info.rep = left
        return math.floor(left / P.REP_HOUR * 3600), info
    end
    return nil, info
end

-- The line under a PvP step.
function ns.PvpDetail(s)
    local i = s.pvpInfo
    if not i then return nil end
    local wait = (i.wait or 0) > 0 and L.D_OPENS:format(i.wait) or ""
    if s.ch.pvp == "rank" then
        if i.have then return L.D_RANK_HAVE:format(i.have) end
        if (i.quests or 0) > 0 then return wait .. L.D_RANK_FOH:format(i.quests, i.bgs or 0) end
        return wait .. L.D_RANK:format(i.bgs or 0, ns.Short(i.rp or 0))
    elseif s.ch.pvp == "foh" and i.weeks then
        return wait .. L.D_FOH:format(table.concat(i.weeks, ", "))
    elseif s.ch.pvp == "rep" then
        return L.D_REP:format(ns.Short(i.rep or 0))
    end
end

-- The guide lines of a PvP challenge: what to do and, for the Field of Honor, each week left
-- with its state on this character.
function ns.PvpGuide(ch, max)
    local out = {}
    if ch.pvp == "rank" then
        out[1] = L.G_RANK:format(ch.rank, ns.Short(ns.PVP.RP[ch.rank]))
        out[2] = L.G_RANK_2
    elseif ch.pvp == "foh" then
        out[1] = L.G_FOH
        local me = ns.db and ns.db.chars and ns.db.chars[ns.CharKey()] or {}
        for _, w in ipairs(ch.weeks or {}) do
            if #out >= (max or 5) then break end
            local q = ns.FOH[w.week]
            local done = w.done or (me.foh and me.foh[q.id])
            local days = ns.DaysUntilWeek(w.week)
            local state = done and L.FOH_DONE or days > 0 and L.FOH_OPENS:format(days) or L.FOH_NOW
            out[#out + 1] = L.G_FOH_WEEK:format(w.week, L["FOH_" .. w.week], state)
        end
    elseif ch.pvp == "rep" then
        out[1] = L.G_REP
    else
        out[1] = L.G_PVP
    end
    return out
end
