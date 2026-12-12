-- Who stands where (owner's request of 2026-12-11): for a raid boss the people of the group are
-- spread over the places its plan has, the tanks' places, the melee group at the boss and the
-- ranged groups, as a suggestion the raid leader can change. The leader's changes are kept per
-- boss. This file only reads the group; AssignUI.lua draws the panel beside the journal.

local _, ns = ...
local L = ns.L
local secret = ns.Game.Secret

-- a group of the plan this near the boss (in plan units) is the melee group
ns.ASSIGN_MELEE = 50
-- a floor marker this near a group is that group's
ns.ASSIGN_MARK = 34
-- classes that fight in melee when the game does not say their role; the leader moves the rest
ns.ASSIGN_MELEE_CLASS = { WARRIOR = true, ROGUE = true, PALADIN = true }

-- Every boss has at least this many tank places (owner's word of 2026-12-12: the Off tank place
-- is always there; where a second tank is optional the leader moves that player to melee).
ns.ASSIGN_TANKS = 2

-- The places of a boss, in the order the panel and the chat show them:
-- { key, kind = "tank" | "melee" | "ranged", label, one = true for a place of one player,
-- mark = the raid icon of the floor marker it stands at, when the plan has one }.
function ns.AssignSlots(npc)
    local plan = ns.TACTIC_PLANS[npc]
    if not plan then return {} end
    local out, boss, tanks, far = {}, nil, 0, {}
    for _, e in ipairs(plan) do
        if e[1] == "boss" and not boss then boss = e end
    end
    local function tank()
        tanks = tanks + 1
        out[#out + 1] = { key = "t" .. tanks, kind = "tank", one = true,
            label = tanks == 1 and L.AS_MT or (tanks == 2 and L.AS_OT or L.AS_TANK:format(tanks)) }
    end
    for _, e in ipairs(plan) do
        if e[1] == "tank" then tank() end
    end
    while tanks < ns.ASSIGN_TANKS do tank() end
    for _, e in ipairs(plan) do
        if e[1] == "grp" then
            local d = boss and math.sqrt((e[2] - boss[2]) ^ 2 + (e[3] - boss[3]) ^ 2) or math.huge
            if d > ns.ASSIGN_MELEE then far[#far + 1] = e end
        end
    end
    -- the floor marker a place stands at: the boss's own for the melee group (icon 8), the
    -- nearest one within ns.ASSIGN_MARK for a ranged group; the panel shows it on the place
    local function markAt(g)
        local best, bd
        for _, e in ipairs(plan) do
            if e[1] == "floor" and e[4] ~= 8 then
                local d = math.sqrt((e[2] - g[2]) ^ 2 + (e[3] - g[3]) ^ 2)
                if d <= ns.ASSIGN_MARK and (not bd or d < bd) then best, bd = e[4], d end
            end
        end
        return best
    end
    local melee = { key = "m", kind = "melee", label = L.AS_MELEE }
    for _, e in ipairs(plan) do
        if e[1] == "floor" and e[4] == 8 then melee.mark = 8 end
    end
    out[#out + 1] = melee
    for i = 1, math.max(1, #far) do
        out[#out + 1] = { key = "r" .. i, kind = "ranged", mark = far[i] and markAt(far[i]) or nil,
            label = #far > 1 and L.AS_RANGE:format(i) or L.AS_RANGE_ONE }
    end
    return out
end

local function roleOf(class, raidRole, combatRole)
    if raidRole == "MAINTANK" or combatRole == "TANK" then return "tank" end
    if combatRole == "HEALER" then return "heal" end
    return ns.ASSIGN_MELEE_CLASS[class or ""] and "melee" or "ranged"
end
local function plain(v) return type(v) == "string" and not secret(v) and v ~= "" end

-- The people of the group: { name, class, role = "tank" | "heal" | "melee" | "ranged" }, in the
-- group's own order. A member whose name the game hides is left out; nobody outside a group.
function ns.AssignRoster()
    local out = {}
    local function add(name, class, raidRole, combatRole)
        if not plain(name) then return end
        if not plain(class) then class = nil end
        if not plain(raidRole) then raidRole = nil end
        if not plain(combatRole) then combatRole = nil end
        out[#out + 1] = { name = name, class = class, role = roleOf(class, raidRole, combatRole) }
    end
    local function combat(unit)
        if not UnitGroupRolesAssigned then return nil end
        local ok, r = pcall(UnitGroupRolesAssigned, unit)
        return ok and r or nil
    end
    if IsInRaid and IsInRaid() and GetRaidRosterInfo then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        for i = 1, n do
            local ok, name, _, _, _, _, class, _, _, _, raidRole, _, combatRole = pcall(GetRaidRosterInfo, i)
            if ok then
                if not plain(combatRole) or combatRole == "NONE" then combatRole = combat("raid" .. i) end
                add(name, class, raidRole, combatRole)
            end
        end
    elseif IsInGroup and IsInGroup() then
        for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            local ok, name = pcall(UnitName, unit) -- a secret name is left out by add
            local _, class
            if UnitClass then _, class = UnitClass(unit) end
            if ok then add(name, class, nil, combat(unit)) end
        end
    end
    return out
end

local function saved(npc, make)
    if not ns.db then return nil end
    if type(ns.db.tacAssign) ~= "table" then
        if not make then return nil end
        ns.db.tacAssign = {}
    end
    local t = ns.db.tacAssign[npc]
    if type(t) ~= "table" then
        if not make then return nil end
        t = {}
        ns.db.tacAssign[npc] = t
    end
    return t
end

-- Who stands where for a boss: the places with their `people`, first the leader's own picks,
-- then everybody else by role: tanks on the free tanks' places (one more goes to the melee
-- group), melee to the boss, healers and ranged spread evenly over the ranged groups, healers
-- first so every group has one. Returns the places, how many people, and how many were moved.
function ns.Assign(npc, roster)
    local slots = ns.AssignSlots(npc)
    roster = roster or ns.AssignRoster()
    local by, ranged = {}, {}
    for _, s in ipairs(slots) do
        s.people = {}
        by[s.key] = s
        if s.kind == "ranged" then ranged[#ranged + 1] = s end
    end
    if #slots == 0 then return slots, 0, 0 end
    local own, rest, moved = saved(npc) or {}, {}, 0
    for _, m in ipairs(roster) do
        local s = by[own[m.name] or ""]
        if s and not (s.one and #s.people > 0) then
            m.own = true
            moved = moved + 1
            s.people[#s.people + 1] = m
        else
            m.own = nil
            rest[#rest + 1] = m
        end
    end
    local function smallest()
        local best
        for _, s in ipairs(ranged) do
            if not best or #s.people < #best.people then best = s end
        end
        return best
    end
    for _, want in ipairs({ "tank", "melee", "heal", "ranged" }) do
        for _, m in ipairs(rest) do
            if m.role == want then
                local s
                if want == "tank" then
                    for _, t in ipairs(slots) do
                        if t.kind == "tank" and #t.people == 0 then s = t; break end
                    end
                    s = s or by.m
                elseif want == "melee" then
                    s = by.m
                else
                    s = smallest()
                end
                s.people[#s.people + 1] = m
            end
        end
    end
    return slots, #roster, moved
end

-- The leader moves a player to a place. On a place of one player the two change places.
function ns.AssignMove(npc, name, key)
    if not plain(name) then return false end
    local slots = ns.Assign(npc)
    local to, from
    for _, s in ipairs(slots) do
        if s.key == key then to = s end
        for _, m in ipairs(s.people) do
            if m.name == name then from = s end
        end
    end
    if not (to and from) or to == from then return false end
    local own = saved(npc, true)
    if not own then return false end
    if to.one and to.people[1] then own[to.people[1].name] = from.key end
    own[name] = to.key
    return true
end

-- Back to the suggestion.
function ns.AssignReset(npc)
    if ns.db and type(ns.db.tacAssign) == "table" then ns.db.tacAssign[npc] = nil end
end

-- The chat lines of who stands where: "Boss: Main tank: A. Melee: B, C. Ranged 1: D, E.", cut
-- between names, never inside one; a place nobody has is left out. Nothing outside a group.
function ns.AssignLines(npc, name, roster)
    local slots, n = ns.Assign(npc, roster)
    if n == 0 then return {} end
    local max = ns.CHAT_MAX
    local lines, line = {}, (name and name ~= "") and (name .. ":") or ""
    local function put(text, glue)
        if line ~= "" and #line + #glue + #text > max then
            lines[#lines + 1] = line
            return false
        end
        line = line == "" and text or (line .. glue .. text)
        return true
    end
    for _, s in ipairs(slots) do
        if #s.people > 0 then
            local head = s.label .. ":"
            for i, m in ipairs(s.people) do
                local last = i == #s.people
                local word = m.name .. (last and "." or ",")
                if i == 1 then
                    if not put(head .. " " .. word, " ") then line = head .. " " .. word end
                elseif not put(word, " ") then
                    line = head .. " " .. word
                end
            end
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end
