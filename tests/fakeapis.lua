-- The public APIs of other modules, built over a table shaped like that module's saves, so a
-- module's test feeds what another module would tell it (audit C2: modules read each other only
-- through these). Each one reads its table on every call; nil takes the global away.
local A = {}

function A.CraftProfit(char)
    if not char then GulliCraftProfit = nil; return end
    GulliCraftProfit = {
        api = 1,
        Professions = function()
            local out = {}
            for name, p in pairs(char.profs or {}) do
                if p.skill then out[#out + 1] = { name = name, icon = p.icon, skill = p.skill, cap = p.cap or 0 } end
            end
            table.sort(out, function(a, b) return a.name < b.name end)
            return out
        end,
        Learned = function()
            local out, n = {}, 0
            for prof, p in pairs(char.profs or {}) do
                for rid, r in pairs(p.recipes or {}) do
                    if r.learned then
                        n = n + 1
                        out[type(rid) == "number" and rid or n] = { name = r.name, prof = prof, icon = p.icon,
                            reagents = r.r or {}, cd = r.cd, ready = r.cdReady }
                    end
                end
            end
            return out
        end,
        -- the stages of the saved routes (char.stages), as Mail.lua of Craft Profit gives them
        MailPlan = function()
            local routes = {}
            for prof, rec in pairs(char.stages or {}) do
                local stages = {}
                for _, st in ipairs(rec.list or {}) do
                    local needs = {}
                    for id, n in pairs(st.needs or {}) do
                        local left = n - ((st.got or {})[id] or 0)
                        if left > 0 then needs[#needs + 1] = { id = id, n = left } end
                    end
                    table.sort(needs, function(a, b) return a.id < b.id end)
                    stages[#stages + 1] = { k = st.k, from = st.from, to = st.to, name = st.name, out = st.out,
                                            done = #needs == 0, needs = needs }
                end
                routes[#routes + 1] = { prof = prof, from = rec.from, to = rec.to, stages = stages }
            end
            table.sort(routes, function(a, b) return a.prof < b.prof end)
            return #routes > 0 and { routes = routes } or nil
        end,
        -- the units the run shown needs (char.needs)
        Needs = function()
            if type(char.needs) ~= "table" then return nil end
            local out = {}
            for id, n in pairs(char.needs) do out[id] = n end
            return next(out) and out or nil
        end,
        MailTaking = function(prof, stages) char.takeFor = { prof = prof, stages = stages } end,
    }
end

function A.XP(cdb)
    if not cdb then GulliXP = nil; return end
    GulliXP = { api = 1, Session = function()
        local s = cdb.s
        return type(s) == "table" and { gained = s.gained or 0, active = s.active or 0 } or nil
    end }
end

function A.FarmTrack(cdb)
    if not cdb then GulliFarmTrack = nil; return end
    GulliFarmTrack = { api = 1, Goal = function(id)
        for _, t in ipairs(cdb.targets or {}) do
            if t.kind == "item" and t.id == id and (t.goal or 0) > 0 then
                return (cdb.s and cdb.s.items and cdb.s.items[id]) or 0, t.goal
            end
        end
    end }
end

function A.Restock(cdb)
    if not cdb then GulliRestock = nil; return end
    GulliRestock = { ListIds = function()
        local out = {}
        for k in pairs(cdb.list or {}) do if type(k) == "number" then out[k] = true end end
        return out
    end }
end

-- Gulli Buff Advisor's answer: list is what its kit wants used now ({ slot, item, name, icon,
-- count, left, optional, unsure } rows), read on every call.
function A.BuffAdvisor(list)
    if not list then GulliBuffAdvisor = nil; return end
    GulliBuffAdvisor = { api = 1, Missing = function()
        if type(list) ~= "table" then return list end
        local out = {}
        for i, m in ipairs(list) do
            out[i] = {}
            for k, v in pairs(m) do out[i][k] = v end
        end
        return out
    end, Context = function() return "raid" end, Open = function() end }
end

-- Gulli Bag Space's log of disenchants: log is { { at, id, mats = { { item, count } }, boost } },
-- newest first, read on every call.
function A.BagSpace(log)
    if not log then GulliBagSpace = nil; return end
    GulliBagSpace = { api = 1, Disenchants = function()
        if type(log) ~= "table" then return log end
        local out = {}
        for i, e in ipairs(log) do
            local mats = {}
            for k, m in ipairs(e.mats or {}) do mats[k] = { m[1], m[2] } end
            out[i] = { at = e.at, id = e.id, boost = e.boost and true or false, mats = mats }
        end
        return out
    end }
end

-- Instance Limit: the hour's count and the entry of the dungeon the player is in. st: the
-- table A.InstanceLimit keeps reading, so a test changes `status` and `run` as it goes.
function A.InstanceLimit(st)
    return {
        api = 1,
        Status = function() return st.status end,
        Run = function() return st.run end,
    }
end

-- Gulli Reminders: the hawk bar's switch and place.
function A.Reminders(db)
    if not db then GulliReminders = nil; return end
    GulliReminders = { api = 1, HawkBar = function()
        local p = db.hawkPoint
        return { shown = db.hawks == true, point = p and { p[1], p[2], p[3], p[4] } or nil }
    end }
end

return A
