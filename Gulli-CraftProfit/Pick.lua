-- The player's own recipe for a stretch of the levelling route. A pick is an input of the planner
-- (`P.picks`, read first in planWith), never a change of its result: every calculation crafts the
-- picked recipe at those skill points, whatever the prices do, until it is given back or the skill
-- is past them. Kept per character and profession in GulliCraftProfitCharDB.picks:
-- { from, to, rid, was = { { from, to, rid }, ... } }, `was` what the route crafted there before.
-- Pure rules; UI.lua shows them.

local _, ns = ...

ns.PICK_MAX = 6 -- other recipes a stretch offers

local function saved(prof, make)
    local c = ns.char
    if not c or not prof then return nil end
    if type(c.picks) ~= "table" then
        if not make then return nil end
        c.picks = {}
    end
    if type(c.picks[prof]) ~= "table" then
        if not make then return nil end
        c.picks[prof] = {}
    end
    return c.picks[prof]
end

-- The pick of a list that holds at skill s.
function ns.PickAt(picks, s)
    for _, p in ipairs(picks or {}) do if p.from <= s and s < p.to then return p end end
end

-- The picks a calculation of `state` follows, nil without any. The simulation has none. What the
-- skill is past goes.
function ns.PicksFor(state)
    if not state or state.sim then return nil end
    local list = saved(state.name)
    if not list then return nil end
    for i = #list, 1, -1 do if list[i].to <= (state.skill or 0) then table.remove(list, i) end end
    if #list == 0 then ns.char.picks[state.name] = nil; return nil end
    local out = {}
    for i, p in ipairs(list) do out[i] = { from = p.from, to = p.to, rid = p.rid } end
    return out
end

-- How many skill points a plan crafts with the picked recipes.
function ns.PickPoints(picks, plan)
    local n = 0
    for _, p in ipairs(picks) do
        for _, sg in ipairs(plan.segs or {}) do
            if sg.rid == p.rid then n = n + math.max(0, math.min(sg.to, p.to) - math.max(sg.from, p.from)) end
        end
    end
    return n
end

-- Adds to the set of recipes `set` those that make their reagents and tools, and theirs in turn.
function ns.PickHelpers(state, set)
    local todo, need = {}, {}
    for rid in pairs(set) do todo[#todo + 1] = rid end
    while #todo > 0 do
        local r = state.recipes[table.remove(todo)] or {}
        local found = {}
        for id in pairs(r.r or {}) do found[id] = true end
        for _, id in ipairs(r.tools or {}) do found[id] = true end
        for rid, x in pairs(state.recipes) do
            if x.out and found[x.out] and not need[rid] then need[rid] = true; todo[#todo + 1] = rid end
        end
    end
    for rid in pairs(need) do set[rid] = true end
end

-- Adds skill point s with recipe rid to a list of stretches.
local function put(list, s, rid)
    local last = list[#list]
    if last and last.rid == rid and last.to == s then last.to = s + 1
    elseif rid then list[#list + 1] = { from = s, to = s + 1, rid = rid } end
end
local function at(list, s) return (ns.PickAt(list, s) or {}).rid end

-- Takes the picks out of [from, to). A pinned route that was pinned with one gets back what it
-- crafted there before the pick.
local function clear(prof, from, to, pin)
    local list, kept = saved(prof), {}
    if not list then return end
    for _, p in ipairs(list) do
        if p.to <= from or p.from >= to then kept[#kept + 1] = p
        else
            if p.from < from then kept[#kept + 1] = { from = p.from, to = from, rid = p.rid, was = p.was } end
            if p.to > to then kept[#kept + 1] = { from = to, to = p.to, rid = p.rid, was = p.was } end
            if pin and #(pin.segs or {}) > 0 then
                local segs = {}
                for s = pin.segs[1].from, pin.segs[#pin.segs].to - 1 do
                    local rid = at(pin.segs, s)
                    if rid == p.rid and s >= math.max(from, p.from) and s < math.min(to, p.to) then rid = at(p.was, s) or rid end
                    if rid then
                        put(segs, s, rid)
                        pin.rids = pin.rids or {}
                        pin.rids[rid] = true
                    end
                end
                for _, sg in ipairs(segs) do
                    for _, old in ipairs(pin.segs) do if old.rid == sg.rid then sg.name = old.name end end
                end
                pin.segs = segs
            end
        end
    end
    ns.char.picks[prof] = #kept > 0 and kept or nil
    ns.PinRebase(pin)
end

-- The stretch of the run on show from the skill the character has now: { from, to, state, rid,
-- plan }, nil where the player cannot pick (a
-- profit run, the simulation, a stretch no recipe takes).
function ns.PickStretch(v)
    v = v or ns.view
    if not v.state or v.state.sim or not v.plan or v.plan.earn or ns.EARN[v.mode or ""] or not v.legs then return nil end
    local l = v.legs[v.leg or 1]
    if not (l and l.plan and not l.unknown and l.plan.segs and l.plan.segs[1]) then return nil end
    local prof = ns.char and ns.char.profs and ns.char.profs[v.state.name]
    local from = math.max(l.from, prof and prof.skill or 0)
    if from >= l.to then return nil end
    return { from = from, to = l.to, state = l.state or v.state, rid = at(l.plan.segs, from) or l.plan.segs[1].rid, plan = l.plan }
end

-- The result on show is from before a pick was made or given back in the stretch.
function ns.PickWaits(stretch, v)
    v = v or ns.view
    local list, had = saved(v.state.name), v.prefs and v.prefs.picks
    for s = stretch.from, stretch.to - 1 do if at(list, s) ~= at(had, s) then return true end end
    return false
end

-- The player's pick in the stretch, and whether the route really crafts it there.
function ns.PickHere(stretch, v)
    v = v or ns.view
    if not stretch then return nil end
    for _, p in ipairs(saved(v.state.name) or {}) do
        if p.from < stretch.to and stretch.from < p.to then
            if ns.PickWaits(stretch, v) then return p, true end
            for _, sg in ipairs(stretch.plan.segs) do if sg.rid == p.rid then return p, true end end
            return p, false
        end
    end
end

-- Crafts recipe `rid` at the skill points from..to-1 from now on, and plans anew.
function ns.SetPick(rid, from, to)
    local v = ns.view
    if not v.state or v.state.sim or not v.plan or to <= from then return false end
    local prof, full = v.state.name, v.plan.full or v.plan
    local old, was = saved(prof), {}
    for s = from, to - 1 do
        local p = ns.PickAt(old, s)
        put(was, s, p and at(p.was, s) or at(full.segs, s))
    end
    clear(prof, from, to, v.pin)
    local list = saved(prof, true)
    list[#list + 1] = { from = from, to = to, rid = rid, was = was }
    table.sort(list, function(a, b) return a.from < b.from end)
    ns.PinRebase(v.pin)
    ns.Rebuild(true)
    return true
end

-- Gives the choice in from..to-1 back to the route, and plans anew.
function ns.DropPick(from, to)
    local v = ns.view
    if not v.state or v.state.sim then return false end
    clear(v.state.name, from, to, v.pin)
    ns.Rebuild(true)
    return true
end
-- Every pick of the profession (going over to a new route), or of one recipe in all of them (the
-- player does not want that craft any more). Nothing is planned here.
function ns.ForgetPicks(prof, rid, pin)
    if not ns.char or type(ns.char.picks) ~= "table" then return end
    if not rid then ns.char.picks[prof] = nil; return end
    local names = {}
    for name in pairs(ns.char.picks) do names[#names + 1] = name end
    for _, name in ipairs(names) do
        local go = {}
        for _, p in ipairs(saved(name) or {}) do if p.rid == rid then go[#go + 1] = p end end
        for _, p in ipairs(go) do clear(name, p.from, p.to, pin and pin.prof == name and pin or nil) end
    end
end

-- ---------- the other recipes of a stretch ----------

-- What the stretch would be with other recipes, the least gold a skill point first: { rid, from,
-- to (as far as the recipe goes), crafts, prep, cost, more (against the route's recipe on the same
-- points), learn (to get first) }. Each is planned as a run of its own from what the run before
-- left, with its reagents, intermediates, tools and the price of learning it. The second value
-- is the route's own recipe on the whole stretch: { crafts, prep, cost }.
function ns.StretchAlts(stretch, prefs, tick)
    local st, out = stretch.state, {}
    if st.skill ~= stretch.from then
        local c = {}
        for k, x in pairs(st) do c[k] = x end
        c.skill, st = stretch.from, c
    end
    local function run(rid, to)
        local Q = {}
        for k, x in pairs(prefs) do Q[k] = x end
        Q.target, Q.only, Q.alone, Q.level = to, rid, true, true
        Q.pin, Q.picks, Q.keep = nil, nil, nil
        Q.w = 0
        return ns.Plan(st, Q)
    end
    local mine = {}
    local function best(to)
        if mine[to] == nil then mine[to] = run(stretch.rid, to) end
        return mine[to]
    end
    local ids = {}
    for rid, r in pairs(st.recipes) do
        -- a cooldown craft gives one point at most: no choice for a stretch
        if rid ~= stretch.rid and r.skill and not r.other and not r.cd and ns.CanGet(r, prefs) and ns.Chance(r, stretch.from) > 0 then
            ids[#ids + 1] = rid
        end
    end
    table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
    for i, rid in ipairs(ids) do
        local p = run(rid, stretch.to)
        if p.reached > stretch.from then
            local b = best(p.reached)
            if b.reached == p.reached then
                out[#out + 1] = { rid = rid, from = stretch.from, to = p.reached, crafts = ns.LevelCrafts(p), prep = p.prepCrafts or 0,
                                  cost = -p.net, more = b.net - p.net, learn = not st.recipes[rid].learned or nil }
            end
        end
        if tick then tick(i / #ids) end
    end
    table.sort(out, function(a, b)
        local x, y = a.more / (a.to - a.from), b.more / (b.to - b.from)
        if math.abs(x - y) > 1e-6 then return x < y end
        return tostring(a.rid) < tostring(b.rid)
    end)
    for i = #out, ns.PICK_MAX + 1, -1 do out[i] = nil end
    local own = best(stretch.to)
    return out, { crafts = ns.LevelCrafts(own), prep = own.prepCrafts or 0, cost = -own.net }
end
