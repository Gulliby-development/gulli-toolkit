-- The boss row: the debuffs a raid keeps on a boss, whoever put them there. A dim picture says it is
-- missing, the game's own icon with its time and count that it is on. Rules/BossData.lua knows which
-- spells do not stack with each other: one cell for a group. The player picks the cells (db.boss), one
-- by one or a whole set for a role (ns.Rules.Boss.PRESETS).
-- A damage dealer sees his target, everybody else the boss of the first boss frame.

local _, ns = ...
local S = ns.Skin

local R = ns.Rules
local B = { ICON = 30, GAP = 4, MAX = 12 }
ns.Boss = B

-- Is this debuff picked? Without a word of the player's the ones on by default are.
function B.Picked(e)
    local v = ns.db.boss[e.key]
    if v == nil then return e.default == true end
    return v
end
function B.Pick(key, on)
    ns.db.boss[key] = on and true or false
    ns.Relay()
    if ns.Refresh then ns.Refresh() end
end
function B.Preset(name)
    local want = {}
    for _, key in ipairs(R.Boss.PRESETS[name] or {}) do want[key] = true end
    for _, e in ipairs(R.BOSS) do ns.db.boss[e.key] = want[e.key] == true end
    ns.Relay()
    if ns.Refresh then ns.Refresh() end
end
-- The cells: { entry, ids }, at most B.MAX.
function B.Cells()
    local out = {}
    for _, e in ipairs(R.BOSS) do
        if #out < B.MAX and B.Picked(e) then out[#out + 1] = { entry = e, ids = R.Boss.Ids(e) } end
    end
    return out
end
-- The name of a debuff: the game's for its spell, and for the group every spell that fills the cell.
function B.Name(e)
    return ns.SpellNameOf(e.spell) or "..."
end
function B.Names(e)
    local out = {}
    for _, m in ipairs(e.members or { e }) do out[#out + 1] = ns.SpellNameOf(m.spell) end
    return table.concat(out, ", ")
end

local function plain(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not ns.Game.Secret(v) then return v end
end

function B.IsBoss(unit)
    return plain(UnitClassification, unit) == "worldboss" or plain(UnitIsUnit, unit, "boss1") == true or plain(UnitLevel, unit) == -1
end

-- The unit whose row shows now: your target when it is a boss, else the boss frame's; nil for none.
function B.Unit()
    if plain(UnitExists, "target") and plain(UnitCanAttack, "player", "target") and B.IsBoss("target") then return "target" end
    if plain(UnitExists, "boss1") then return "boss1" end
end

ns.Frame{ key = "boss", at = { "TOP", "TOP", 0, -210 }, size = { B.MAX * B.ICON + (B.MAX - 1) * B.GAP, B.ICON }, quiet = true,
    there = function() return true end,
    view = function(sample)
        local unit = B.Unit()
        if unit or sample then return { unit = unit or "target" } end
    end,
    relay = function(f)
        if not f then return end
        -- the cells hold the game's containers, so a fight leaves them as they are
        if ns.InCombat() then S.AfterCombat("combat-boss", function() ns.frameOf.boss.relay(f) end) return end
        local on, list = ns.Shown("boss") and not ns.paused, B.Cells()
        local w = #list * B.ICON + math.max(0, #list - 1) * B.GAP
        for unit, r in pairs(f.rows) do
            for i, b in ipairs(r.cells) do
                local c = list[i]
                b:SetShown(c ~= nil)
                b:ClearAllPoints()
                b:SetPoint("LEFT", f, "CENTER", -w / 2 + (i - 1) * (B.ICON + B.GAP), 0)
                if c then b:SetIcon(ns.SpellIconOf(c.entry.spell)) end
                ns.Auras.Watch(b, on and c and { ids = c.ids, unit = unit, size = B.ICON,
                    filter = c.entry.personal and "HARMFUL|PLAYER" or "HARMFUL" } or nil)
            end
        end
    end,
    build = function(f)
        f.rows = {}
        -- a container keeps its unit in a fight, so there is a row for each unit it may be
        for _, unit in ipairs({ "target", "boss1" }) do
            local r = CreateFrame("Frame", nil, f)
            r:SetAllPoints(f)
            r.cells = {}
            for i = 1, B.MAX do
                local b = CreateFrame("Frame", nil, r)
                S.HudIcon(b, B.ICON)
                b:SetDone(true)
                r.cells[i] = b
            end
            f.rows[unit] = r
        end
    end,
    paint = function(f, v)
        for unit, r in pairs(f.rows) do r:SetAlpha(unit == v.unit and 1 or 0) end
    end }

ns.On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() ns.RefreshFrame("boss") end)
