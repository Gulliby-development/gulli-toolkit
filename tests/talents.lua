-- A character with two sets of talents, as the WoW Forever client answers about them: a question
-- that names no set gets the first one, and the points of a set are in its traits.
--   local T = dofile("tests/talents.lua")({ active = 2, sets = { { 0, 0, 31 }, { 0, 31, 0 } } })
-- active: the set played (T.active = 1 is the switch in the game); role: the role by tab;
-- lines: the skill line of each tab (the paladin's); spec: the specialization index by set, for a
-- class that picks one. T.traits = false is a client that does not tell the traits.
-- T.Restore() gives the globals back.
return function(T)
    local before = { C_SpecializationInfo, C_Traits }
    T.lines = T.lines or { 594, 267, 184 }
    if T.traits == nil then T.traits = true end
    local CONFIG, TREE = 700, 900
    C_SpecializationInfo = {
        GetActiveSpecGroup = function() return T.active end,
        GetCombatConfigIDForSpecGroup = function(set)
            assert(type(set) == "number", "the set is asked for")
            return T.traits and T.sets[set] and CONFIG + set or nil
        end,
        GetSpecialization = function(_, _, set) return T.spec and T.spec[set or 1] end,
        GetSpecializationInfo = function(i, _, _, _, _, set)
            local points = T.sets[set or 1][i]
            if not points then return end
            return (T.ids or {})[i] or i, "Tab" .. i, "", "icon", (T.role or {})[i] or "DAMAGER", 1, points
        end,
    }
    C_Traits = {
        GetConfigInfo = function(id) return { ID = id, treeIDs = { TREE } } end,
        GetGroupDisplayInfoByTreeID = function()
            local out = {}
            -- not in the order of the tabs: the skill line says which is which
            for _, i in ipairs({ 3, 1, 2 }) do out[#out + 1] = { groupID = 10 + i, treeID = TREE, skillLineID = T.lines[i] } end
            return out
        end,
        GetGroupCurrencyInfo = function(id, groups)
            local out = {}
            for _, g in ipairs(groups) do
                local points = T.sets[id - CONFIG][g - 10]
                out[#out + 1] = { traitNodeGroupID = g, currencyInfos = { { spent = points }, { spent = 0 } } }
            end
            return out
        end,
    }
    function T.Restore() C_SpecializationInfo, C_Traits = before[1], before[2] end
    return T
end
