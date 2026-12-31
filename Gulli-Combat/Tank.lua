-- The tank timer: the big defensives that run now, drawn by the game with their time. A tank sees
-- his own, a healer those of the group's tanks (at most two). Which effects: ns.TANK_EFFECTS.

local _, ns = ...
local S = ns.Skin

-- Buffs only: a mass taunt is an effect on the enemies.
ns.TANK_EFFECTS = {
    871,            -- Shield Wall
    12975, 12976,   -- Last Stand
    22812, 428713,  -- Barkskin
    22842, 22895, 22896, 428708, -- Frenzied Regeneration
    1311015,        -- Templar's Bulwark
    498, 5573, 642, 1020, -- Divine Protection, Divine Shield
    1022, 5599, 10278, -- Blessing of Protection
}
ns.TANK_TREE = { WARRIOR = 3, PALADIN = 2, DRUID = 2 }
ns.HEAL_TREE = { PRIEST = { [1] = true, [2] = true }, PALADIN = { [1] = true }, DRUID = { [3] = true }, SHAMAN = { [3] = true } }

local T = { ICON = 32, MANY = 3 }
ns.Tank = T

local function role(unit)
    if not UnitGroupRolesAssigned then return nil end
    local ok, r = pcall(UnitGroupRolesAssigned, unit)
    r = ok and ns.Str(r) or nil
    return r ~= "NONE" and r or nil
end

-- "tank", "healer" or nil: the group's role first, then the talents.
function T.Role()
    local r = role("player")
    if r == "TANK" then return "tank" elseif r == "HEALER" then return "healer" elseif r then return nil end
    local class, tree = ns.Class(), ns.Tree()
    if not tree then return nil end
    if ns.TANK_TREE[class] == tree then return "tank" end
    local heal = ns.HEAL_TREE[class]
    return heal and heal[tree] and "healer" or nil
end

local function mainTank(unit)
    if not GetPartyAssignment then return false end
    local ok, yes = pcall(GetPartyAssignment, "MAINTANK", unit)
    return ok and not ns.Game.Secret(yes) and yes and true or false
end

-- The units whose effects show, at most two.
function T.Units()
    local r = T.Role()
    if r == "tank" then return { "player" } elseif r ~= "healer" then return {} end
    local out = {}
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and (role(unit) == "TANK" or (raid and mainTank(unit))) then
            out[#out + 1] = unit
            if #out == 2 then break end
        end
    end
    return out
end

ns.Frame{ key = "tank", at = { "CENTER", "CENTER", 0, 120 }, size = { 3 * T.ICON + 8, 2 * T.ICON + 22 }, quiet = true,
    there = function() return T.Role() ~= nil end,
    view = function(sample)
        local units = T.Units()
        if sample and #units == 0 then units = { "player" } end
        if #units == 0 then return nil end
        return { units = units, sample = sample }
    end,
    relay = function(f)
        if not f then return end
        local units = ns.Shown("tank") and not ns.paused and T.Units() or {}
        for i, r in ipairs(f.rows) do
            ns.Auras.Watch(r, units[i] and { ids = ns.TANK_EFFECTS, unit = units[i], filter = "HELPFUL", size = T.ICON, many = T.MANY })
        end
    end,
    build = function(f)
        f.rows = {}
        for i = 1, 2 do
            local r = CreateFrame("Frame", nil, f)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * (T.ICON + 18))
            r:SetSize(3 * T.ICON + 8, T.ICON)
            r.pic = CreateFrame("Frame", nil, r)
            S.HudIcon(r.pic, T.ICON)
            r.pic:SetPoint("LEFT")
            r.pic:SetIcon(ns.OPT_ICON.tank)
            r.pic:SetMid("9", S.TEXT)
            f.rows[i] = r
        end
    end,
    paint = function(f, v)
        for i, r in ipairs(f.rows) do r.pic:SetShown(v.sample and i == 1 or false) end
    end }

-- The group changed: who is watched is looked up again, after a fight when one goes on.
local function again()
    if T.soon then return end
    T.soon = true
    C_Timer.After(1, function()
        T.soon = nil
        S.AfterCombat("combat-tanks", function() ns.Relay() end)
    end)
end
ns.On("GROUP_ROSTER_UPDATE", again)
ns.On("PLAYER_ROLES_ASSIGNED", again)
