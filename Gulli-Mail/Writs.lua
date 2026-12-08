-- The mailbox as the store of a Craftsman's Writ plan. Gulli Craftsman's Writ says what each day
-- of its pinned plan still lacks (its global GulliCraftsmansWrit, read here and nowhere else);
-- this file sets that beside the letters and takes one day's things, several days', or all.
-- Without that addon, with an older one, while it is paused or when it answers anything odd,
-- there is no plan: ns.WritCard gives nil and the panel shows nothing of this.

local _, ns = ...

local ATTACH = ATTACHMENTS_MAX_RECEIVE or 16
ns.WRIT_RESERVE = 2 -- bag slots "as many days as fit" keeps free
ns.WRIT_DAYS = 31   -- no plan is longer; an answer with more days is cut

local function plain(v, kind)
    if type(v) ~= kind then return false end
    return not (issecretvalue and issecretvalue(v))
end

-- A list of needs as the other addon gave it, with only what can be used: { { id, n, writ } }.
local function needs(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, e in ipairs(list) do
        if type(e) == "table" and plain(e.id, "number") and plain(e.n, "number") and e.id > 0 and e.n >= 1 then
            out[#out + 1] = { id = e.id, n = math.floor(e.n), writ = e.writ == true }
        end
        if #out >= 200 then break end
    end
    return out
end

ns.PlanNeeds, ns.PlainValue = needs, plain

-- What the mailbox holds, by item: id -> { units, stacks = { { n, days } } }, the stack of the
-- letter that runs out first before the others. Cash on delivery and GM letters hold nothing.
function ns.InboxStacks()
    local out = {}
    for i = 1, (ns.NumMail()) do
        local h = ns.Header(i)
        if h.items > 0 and ns.Allowed(ns.Kind(i, h), h) then
            for j = 1, ATTACH do
                local name, id, _, count = GetInboxItem(i, j)
                if name and plain(id, "number") then
                    local e = out[id]
                    if not e then e = { units = 0, stacks = {} }; out[id] = e end
                    local n = plain(count, "number") and count > 0 and count or 1
                    e.units = e.units + n
                    e.stacks[#e.stacks + 1] = { n = n, days = plain(h.days, "number") and h.days or 30 }
                end
            end
        end
    end
    for _, e in pairs(out) do table.sort(e.stacks, function(a, b) return a.days < b.days end) end
    return out
end

-- The plan of Gulli Craftsman's Writ, checked: { pinned = true, today, last, days = { { d, wd, dn,
-- writs, needs } } } or { pinned = false, needs }; nil when there is none or it cannot be read.
function ns.WritPlan(counts)
    if ns.paused then return nil end
    local api = rawget(_G, "GulliCraftsmansWrit")
    if type(api) ~= "table" or type(api.MailPlan) ~= "function" then return nil end
    local ok, plan = pcall(api.MailPlan, counts or {})
    if not ok or type(plan) ~= "table" then return nil end
    if plan.pinned ~= true then
        local list = needs(plan.needs)
        if #list == 0 then return nil end
        return { pinned = false, needs = list }
    end
    if not plain(plan.today, "number") or type(plan.days) ~= "table" then return nil end
    local days = {}
    for _, d in ipairs(plan.days) do
        if type(d) == "table" and plain(d.d, "number") then
            days[#days + 1] = {
                d = d.d, wd = plain(d.wd, "string") and d.wd or "", dn = plain(d.dn, "number") and d.dn or d.d,
                writs = plain(d.writs, "number") and d.writs or 0, needs = needs(d.needs),
            }
        end
        if #days >= ns.WRIT_DAYS then break end
    end
    if #days == 0 then return nil end
    return { pinned = true, today = plan.today, last = plain(plan.last, "number") and plan.last or days[#days].d,
             days = days }
end

-- The card of the Letters tab, nil while the mailbox holds nothing of a plan. Each day:
-- `take` (item -> units to take from the letters shown), `want` (item -> units it lacks, shown or
-- not), `units`, `stacks` (bag slots it takes), `miss` (units no letter shown holds), `expire`
-- (days left of its first letter), `late` (that letter runs out before its day), `ready`
-- (nothing lacks). A stack is taken whole, and what it holds over counts for the next days.
-- The card: `days`, `today` (the first day), `units`, `stacks`, `free` (bag slots), `fit` (how
-- many days from today fit in the bags), `late` (the days whose letters run out early).
function ns.WritCard()
    if not ns.open or ns.paused then return nil end
    local box = ns.InboxStacks()
    local counts = {}
    for id, e in pairs(box) do counts[id] = e.units end
    local plan = ns.WritPlan(counts)
    if not plan then return nil end
    local at, over = {}, {}
    local function match(list, ahead)
        local day = { take = {}, want = {}, units = 0, stacks = 0, miss = 0 }
        for _, e in ipairs(list) do
            local n = e.n
            local spare = math.min(n, over[e.id] or 0)
            over[e.id] = (over[e.id] or 0) - spare
            n = n - spare
            if n > 0 then day.want[e.id] = (day.want[e.id] or 0) + n end
            local stacks = box[e.id] and box[e.id].stacks or {}
            while n > 0 do
                local k = (at[e.id] or 0) + 1
                local s = stacks[k]
                if not s then break end
                at[e.id] = k
                day.take[e.id] = (day.take[e.id] or 0) + math.min(n, s.n)
                day.units = day.units + math.min(n, s.n)
                day.stacks = day.stacks + 1
                if not day.expire or s.days < day.expire then day.expire = s.days end
                if s.n > n then over[e.id] = (over[e.id] or 0) + s.n - n end
                n = n - s.n
            end
            if n > 0 then day.miss = day.miss + n end
        end
        day.ready = next(day.want) == nil
        day.late = day.expire ~= nil and ahead > 0 and day.expire < ahead
        return day
    end
    local card = { pinned = plan.pinned, days = {}, units = 0, stacks = 0, free = ns.FreeSlots(), late = {} }
    if not plan.pinned then
        local day = match(plan.needs, 0)
        day.d, day.writs = 0, 0
        card.days[1] = day
    else
        card.first, card.last = plan.today, plan.last
        for _, d in ipairs(plan.days) do
            local day = match(d.needs, d.d - plan.today)
            day.d, day.wd, day.dn, day.writs = d.d, d.wd, d.dn, d.writs
            card.days[#card.days + 1] = day
            if day.late then card.late[#card.late + 1] = day end
        end
    end
    local room, fits = card.free - ns.WRIT_RESERVE, true
    card.fit = 0
    for i, day in ipairs(card.days) do
        card.units, card.stacks = card.units + day.units, card.stacks + day.stacks
        room = room - day.stacks
        if fits and room >= 0 then card.fit = i else fits = false end
    end
    if card.units == 0 then return nil end
    card.today = card.days[1]
    return card
end

-- Takes the plan's things from the letters. `what`: "today", "all", "fit" (the days that fit in
-- the bags), "late" (the days whose letters run out before their day) or a day's number.
-- Returns whether a take began. For today, when the server holds more letters than the mailbox
-- shows, today's things may be among them: then it also takes the next days', which makes room
-- for those letters, and waits for them.
function ns.TakeWrits(what)
    if ns.taking or not ns.open or ns.paused then return false end
    local card = ns.WritCard()
    if not card then return false end
    local picked = {}
    if what == "today" then picked[1] = card.days[1]
    elseif what == "all" then picked = card.days
    elseif what == "fit" then for i = 1, card.fit do picked[i] = card.days[i] end
    elseif what == "late" then picked = card.late
    else for _, day in ipairs(card.days) do if day.d == what then picked[1] = day end end end
    local shown, total = ns.NumMail()
    local hidden = (total or 0) > (shown or 0)
    local want, any = {}, false
    for _, day in ipairs(picked) do
        -- a thing no letter shown holds is worth waiting for only for today
        for id, n in pairs((what == "today" and hidden) and day.want or day.take) do
            want[id] = (want[id] or 0) + n
            any = true
        end
    end
    if not any then return false end
    local more
    if what == "today" and hidden then
        local nextDay = 2
        more = function(t)
            local day = card.days[nextDay]
            if not day then return false end
            nextDay = nextDay + 1
            local added = false
            for id, n in pairs(day.take) do
                want[id] = math.max(0, want[id] or 0) + n
                added = true
            end
            if added then t.extra = (t.extra or 0) + day.stacks end
            return added or card.days[nextDay] ~= nil
        end
    end
    ns.TakeAll(nil, nil, want, more)
    return true
end

-- What other addons may call. A new field is optional for them; a breaking change raises `api`.
GulliMail = {
    api = 1,
    -- Is the mailbox open, and Gulli Mail at work?
    IsOpen = function() return ns.open == true and not ns.paused end,
    Paused = function() return ns.paused == true end,
    -- Takes the things of the Craftsman's Writ plan; see ns.TakeWrits.
    TakeWrits = function(what)
        local ok, began = pcall(ns.TakeWrits, what)
        return ok and began == true
    end,
}
