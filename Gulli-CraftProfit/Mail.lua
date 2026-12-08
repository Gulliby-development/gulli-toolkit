-- The route's things in the mailbox, stage by stage (owner's request of 2026-12-08).
-- A levelling route bought whole at the auction waits in the mailbox, and the bags hold one
-- stage of it at a time. Each calculation saves the way's stages with what every one takes
-- from letters (GulliCraftProfitCharDB.stages: profession -> { at, from, to, bought, list });
-- what came out of the mailbox since is noted on its stage (`got`), so the next stage's things
-- stay apart also when two stages use one item. Gulli Mail reads it through
-- GulliCraftProfit.MailPlan() and shows the buttons; nothing here touches the mailbox.
local _, ns = ...

local function now() return time and time() or 0 end

local function saved()
    local c = ns.char
    if not c then return nil end
    if type(c.stages) ~= "table" then c.stages = {} end
    return c.stages
end

local function anyOnWay()
    local c = ns.char
    return c and type(c.onWay) == "table" and next(c.onWay) ~= nil
end

local function skillOf(prof)
    local p = ns.char and ns.char.profs and ns.char.profs[prof]
    return p and tonumber(p.skill) or nil, p
end

-- A record another version or a broken file left: only a whole one is read.
local function whole(rec)
    if type(rec) ~= "table" or type(rec.list) ~= "table" then return false end
    for _, st in ipairs(rec.list) do
        if type(st) ~= "table" or type(st.needs) ~= "table" or type(st.to) ~= "number" or type(st.from) ~= "number" then return false end
        if type(st.got) ~= "table" then st.got = {} end
    end
    return true
end

-- Saves the stages of the way the window shows. The same result shown again (another run
-- chosen, the tiles clicked, the window closed and opened) keeps what was taken; only a new
-- calculation starts the notes anew, since it counts from the bags as they are.
function ns.SaveStages(v)
    if ns.sim or not v or not v.state or v.state.sim or not v.plan or not v.legs then return end
    if ns.EARN[v.mode] or v.plan.earn then return end
    local all = saved()
    local prof = v.state.name
    if not all or type(prof) ~= "string" then return end
    local of, old = ns.stagesOf, all[prof]
    if old and of and of.state == v.state and of.mode == v.mode and of.legs == v.legs then return end
    local list = ns.Stages(v.legs, v.state)
    if #list == 0 then return end
    for _, st in ipairs(list) do st.got = {} end
    all[prof] = { at = now(), from = list[1].from, to = list[#list].to, list = list,
                  -- bought through our buttons, while the mailbox still holds some of it
                  bought = (type(old) == "table" and old.bought and anyOnWay()) or nil }
    ns.stagesOf = { state = v.state, mode = v.mode, legs = v.legs }
    if ns.atMail then ns.MailArrive() end
end

-- Our buttons bought something for the route of the profession shown.
function ns.StagesBought()
    local all = saved()
    local rec = all and ns.char.current and all[ns.char.current]
    if type(rec) == "table" then rec.bought = true end
end

local function tracked()
    local ids = {}
    for _, rec in pairs(saved() or {}) do
        if whole(rec) then
            for _, st in ipairs(rec.list) do for id in pairs(st.needs) do ids[id] = true end end
        end
    end
    return ids
end

-- At the mailbox: what the bags hold of the stages' items, to see what comes out of letters.
function ns.MailArrive()
    local base = {}
    for id in pairs(tracked()) do base[id] = ns.CountItem(id) end
    ns.mailBags = base
end

-- The bags changed at the mailbox: what they gained of a stage's item came from a letter.
function ns.MailBags()
    local base = ns.mailBags
    if not base then return ns.MailArrive() end
    for id in pairs(tracked()) do
        local n = ns.CountItem(id)
        local d = n - (base[id] or n)
        base[id] = n
        if d > 0 then ns.MailTook(id, d) end
    end
end

-- Gulli Mail says which stages its take is for.
function ns.MailTaking(prof, stages)
    if type(prof) ~= "string" or type(stages) ~= "table" then ns.takeFor = nil; return end
    local ks = {}
    for _, k in ipairs(stages) do if type(k) == "number" then ks[k] = true end end
    ns.takeFor = { prof = prof, ks = ks }
end

-- `n` units of an item came out of the mailbox: they go to the stages the take was for, then
-- to the earliest stage that still waits for them (a whole stack may hold more than one stage's).
function ns.MailTook(id, n)
    local all = saved()
    if not all or type(n) ~= "number" or n <= 0 then return end
    -- a mailbox that shows a part of its letters cannot tell later what was taken
    if ns.mailPartial then ns.CutOnWay(id, n) end
    local function give(prof, ks)
        local rec = all[prof]
        if n <= 0 or not whole(rec) then return end
        local skill = skillOf(prof) or 0
        for _, st in ipairs(rec.list) do
            if n <= 0 then return end
            if st.to > skill and (not ks or ks[st.k]) then
                local left = (st.needs[id] or 0) - (st.got[id] or 0)
                if left > 0 then
                    local t = math.min(left, n)
                    st.got[id], n = (st.got[id] or 0) + t, n - t
                end
            end
        end
    end
    local f = ns.takeFor
    if f then give(f.prof, f.ks); give(f.prof) end
    local names = {}
    for prof in pairs(all) do names[#names + 1] = prof end
    table.sort(names, function(a, b)
        if (a == ns.char.current) ~= (b == ns.char.current) then return a == ns.char.current end
        return tostring(a) < tostring(b)
    end)
    for _, prof in ipairs(names) do give(prof) end
end

local function pinned(prof)
    if not ns.PinFind or not ns.db then return false end
    local pin = ns.PinFind(ns.PinMe() .. "|" .. prof)
    return pin ~= nil and not pin.done
end

-- What Gulli Mail shows: the routes whose things may wait in the mailbox, each with the stages
-- the skill has not passed and what each still takes from letters. Only a pinned route or one
-- our buttons bought for. nil while paused or with nothing to show. Copies.
-- { routes = { { prof, icon, from, to, skill, pinned,
--                stages = { { k, from, to, name, out, done, needs = { { id, n } } } } } } }
function ns.MailPlan()
    local all = not ns.paused and saved()
    if not all then return nil end
    local routes = {}
    for prof, rec in pairs(all) do
        local skill, p = skillOf(prof)
        if not whole(rec) or not skill or skill >= (tonumber(rec.to) or 0) then
            -- the profession is gone or the way is walked
            if not whole(rec) or (skill and skill >= (tonumber(rec.to) or 0)) then all[prof] = nil end
        else
            local pin = pinned(prof)
            if pin or rec.bought then
                local stages = {}
                for _, st in ipairs(rec.list) do
                    if st.to > skill then
                        local needs = {}
                        for id, n in pairs(st.needs) do
                            local left = n - (st.got[id] or 0)
                            if type(id) == "number" and left > 0 then needs[#needs + 1] = { id = id, n = left } end
                        end
                        table.sort(needs, function(a, b) return a.id < b.id end)
                        stages[#stages + 1] = { k = st.k, from = math.max(st.from, skill), to = st.to, name = st.name,
                                                out = st.out, done = #needs == 0, needs = needs }
                    end
                end
                if #stages > 0 then
                    routes[#routes + 1] = { prof = prof, icon = p.icon, from = rec.from, to = rec.to, skill = skill,
                                            pinned = pin, stages = stages }
                end
            end
        end
    end
    if #routes == 0 then return nil end
    table.sort(routes, function(a, b)
        local cur = ns.char.current
        if (a.prof == cur) ~= (b.prof == cur) then return a.prof == cur end
        return a.prof < b.prof
    end)
    return { routes = routes }
end

-- The mail stop's button: Gulli Mail takes the stage's things, when it is there and can.
function ns.MailTaker()
    local m = rawget(_G, "GulliMail")
    if type(m) ~= "table" or type(m.TakeRoute) ~= "function" then return nil end
    local ok, paused = pcall(function() return type(m.Paused) == "function" and m.Paused() end)
    if not ok or paused then return nil end
    return m
end
function ns.TakeFromMail(prof, k)
    local m = ns.MailTaker()
    if not m then return false end
    local ok, did = pcall(m.TakeRoute, prof, k)
    return ok and did ~= false
end
