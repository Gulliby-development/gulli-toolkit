-- The mailbox as the store of a Craft Profit levelling route (owner's request of 2026-12-08).
-- A route bought whole at the auction comes by mail, and the bags hold one stage of it at a
-- time. Gulli Craft Profit says what each stage of its route still takes from letters (its
-- global GulliCraftProfit, read here and nowhere else); this file sets that beside the letters
-- and takes one stage's things, several stages' or all. Without that addon, with an older one,
-- while it is paused or when it answers anything odd there is no route: ns.RouteCard gives nil
-- and the panel shows nothing of this.

local _, ns = ...

ns.ROUTE_RESERVE = 2 -- bag slots "what fits" keeps free
ns.ROUTE_STAGES = 40 -- no route has more runs; an answer with more is cut
ns.ROUTE_SOON = 3    -- days: a letter that runs out this soon is told

local function api()
    local a = rawget(_G, "GulliCraftProfit")
    return type(a) == "table" and a or nil
end

-- The routes of Gulli Craft Profit, checked: { { prof, icon, skill, from, to, stages = { { k,
-- from, to, name, out, done, needs = { { id, n } } } } } }, or nil.
function ns.RoutePlan()
    if ns.paused then return nil end
    local a = api()
    if not a or type(a.MailPlan) ~= "function" then return nil end
    local ok, plan = pcall(a.MailPlan)
    if not ok or type(plan) ~= "table" or type(plan.routes) ~= "table" then return nil end
    local plain, needs = ns.PlainValue, ns.PlanNeeds
    local routes = {}
    for _, r in ipairs(plan.routes) do
        if type(r) == "table" and plain(r.prof, "string") and r.prof ~= "" and type(r.stages) == "table" then
            local stages = {}
            for _, st in ipairs(r.stages) do
                if type(st) == "table" and plain(st.k, "number") and plain(st.from, "number") and plain(st.to, "number") then
                    stages[#stages + 1] = {
                        k = st.k, from = math.floor(st.from), to = math.floor(st.to),
                        name = plain(st.name, "string") and st.name or nil,
                        out = plain(st.out, "number") and st.out or nil,
                        needs = needs(st.needs),
                    }
                end
                if #stages >= ns.ROUTE_STAGES then break end
            end
            if #stages > 0 then
                routes[#routes + 1] = {
                    prof = r.prof, stages = stages,
                    icon = (plain(r.icon, "string") or plain(r.icon, "number")) and r.icon or nil,
                    from = stages[1].from, to = stages[#stages].to,
                }
            end
        end
        if #routes >= 8 then break end
    end
    return #routes > 0 and routes or nil
end

-- One route beside the letters. Each stage: `take` (item -> units to take from the letters
-- shown), `want` (item -> units it lacks, shown or not), `units`, `stacks` (bag slots), `miss`
-- (units no letter shown holds), `expire` (days left of its first letter), `ready` (nothing
-- lacks), `items` ({ id, need, have } for its tooltip). A stack is taken whole, and what it
-- holds over counts for the next stages.
local function lay(route, box, free)
    local at, over = {}, {}
    local card = { prof = route.prof, icon = route.icon, from = route.from, to = route.to,
                   stages = {}, units = 0, stacks = 0, free = free, late = {} }
    for _, st in ipairs(route.stages) do
        local s = { k = st.k, from = st.from, to = st.to, name = st.name, out = st.out,
                    take = {}, want = {}, items = {}, units = 0, stacks = 0, miss = 0 }
        for _, e in ipairs(st.needs) do
            local n = e.n
            local spare = math.min(n, over[e.id] or 0)
            over[e.id] = (over[e.id] or 0) - spare
            n = n - spare
            if n > 0 then s.want[e.id] = (s.want[e.id] or 0) + n end
            local have = spare
            local stacks = box[e.id] and box[e.id].stacks or {}
            while n > 0 do
                local k = (at[e.id] or 0) + 1
                local x = stacks[k]
                if not x then break end
                at[e.id] = k
                local t = math.min(n, x.n)
                s.take[e.id] = (s.take[e.id] or 0) + t
                s.units, s.stacks, have = s.units + t, s.stacks + 1, have + t
                if not s.expire or x.days < s.expire then s.expire = x.days end
                if x.n > n then over[e.id] = (over[e.id] or 0) + x.n - n end
                n = n - x.n
            end
            if n > 0 then s.miss = s.miss + n end
            s.items[#s.items + 1] = { id = e.id, need = e.n, have = have }
        end
        s.ready = next(s.want) == nil
        s.late = s.expire ~= nil and s.expire <= ns.ROUTE_SOON
        card.stages[#card.stages + 1] = s
        if s.late then card.late[#card.late + 1] = s end
        card.units, card.stacks = card.units + s.units, card.stacks + s.stacks
    end
    -- whole stages in order while the bags keep their reserve
    local room, fits = free - ns.ROUTE_RESERVE, true
    card.fit = 0
    for i, s in ipairs(card.stages) do
        room = room - s.stacks
        if fits and room >= 0 then card.fit = i else fits = false end
    end
    -- the stage the main button takes: the first whose things lie in the letters
    for _, s in ipairs(card.stages) do
        if s.units > 0 then card.next = s; break end
    end
    -- the first stage the letters shown do not cover
    for _, s in ipairs(card.stages) do
        if s.miss > 0 then card.short = s; break end
    end
    return card
end

-- The card of the Letters tab, nil while the mailbox holds nothing of a route. `prof` picks the
-- route (else the one picked on the card, else the first with things in the letters);
-- `card.routes` lists every route with things here, for the picker.
function ns.RouteCard(prof)
    if not ns.open or ns.paused then return nil end
    local routes = ns.RoutePlan()
    if not routes then return nil end
    local box, free = ns.InboxStacks(), ns.FreeSlots()
    local cards, by = {}, {}
    for _, r in ipairs(routes) do
        local c = lay(r, box, free)
        if c.units > 0 then cards[#cards + 1] = c; by[c.prof] = c end
    end
    if #cards == 0 then return nil end
    local card = by[prof or false] or by[ns.routeProf or false] or cards[1]
    card.routes = {}
    for i, c in ipairs(cards) do card.routes[i] = { prof = c.prof, icon = c.icon, on = c == card } end
    return card
end

-- Takes a route's things from the letters. `what`: "next" (the first stage with things here),
-- "all", "fit" (whole stages in order that fit in the bags), "late" (the stages whose letters
-- run out soon) or a stage's number. Returns whether a take began. For one stage, when the
-- server holds more letters than the mailbox shows, its things may be among them: then it also
-- takes the next stages', which makes room for those letters, and waits for them.
function ns.TakeRoute(prof, what)
    if ns.taking or not ns.open or ns.paused then return false end
    local card = ns.RouteCard(prof)
    if not card or (prof and card.prof ~= prof) then return false end
    local picked, first = {}, nil
    if what == "next" or what == nil then picked[1] = card.next
    elseif what == "all" then picked = card.stages
    elseif what == "fit" then for i = 1, card.fit do picked[i] = card.stages[i] end
    elseif what == "late" then picked = card.late
    else for _, s in ipairs(card.stages) do if s.k == what then picked[1] = s end end end
    local one = what == "next" or what == nil or type(what) == "number"
    local shown, total = ns.NumMail()
    local hidden = one and (total or 0) > (shown or 0)
    local want, ks, any = {}, {}, false
    for i, s in ipairs(card.stages) do
        for _, p in ipairs(picked) do
            if p == s then
                first = first or i
                ks[#ks + 1] = s.k
                -- a thing no letter shown holds is worth waiting for only for one stage
                for id, n in pairs(hidden and s.want or s.take) do
                    want[id] = (want[id] or 0) + n
                    any = true
                end
            end
        end
    end
    if not any then return false end
    -- Craft Profit notes what comes out on these stages
    local function tell()
        local a = api()
        if a and type(a.MailTaking) == "function" then pcall(a.MailTaking, card.prof, ks) end
    end
    tell()
    local more
    if hidden then
        local nextStage = first + 1
        more = function(t)
            local s = card.stages[nextStage]
            if not s then return false end
            nextStage = nextStage + 1
            local added = false
            for id, n in pairs(s.take) do
                want[id] = math.max(0, want[id] or 0) + n
                added = true
            end
            if added then
                t.extra, t.also = (t.extra or 0) + s.stacks, "ROUTE_ALSO"
                ks[#ks + 1] = s.k
                tell()
            end
            return added or card.stages[nextStage] ~= nil
        end
    end
    ns.TakeAll(nil, nil, want, more)
    return true
end

-- For Gulli Craft Profit's mail stop: (profession, "next" | "all" | "fit" | "late" | stage).
if type(GulliMail) == "table" then
    GulliMail.TakeRoute = function(prof, what)
        local ok, began = pcall(ns.TakeRoute, prof, what)
        return ok and began == true
    end
end
