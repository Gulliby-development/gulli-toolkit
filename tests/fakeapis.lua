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

return A
