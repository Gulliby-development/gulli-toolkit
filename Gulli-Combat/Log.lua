-- Your own hits, told by colour. The game gives an addon every line of its combat log (COMBAT_LOG_MESSAGE),
-- but hides the text; only the line's colour can be read. So with `cardLog` (off at first) the filter "My
-- actions" of the game's combat log gets a colour of its own for each kind of event, and a line's colour
-- then says what it was. The text itself is shown on a card as it came, in a font where only the amount
-- can be seen, and is never read.
--
-- The game loads the filter when it starts, so it is written at PLAYER_LOGOUT (a /reload too) and counts
-- after that. What the player had is kept in db.logBack and given back the same way when the switch goes
-- off; a value the player changed since stays theirs. The way is HIVE Combat's (MIT, Copyright (c) 2026
-- HIVE Guild).

local _, ns = ...

local O = { NEAR = 0.006 }
ns.Log = O

-- Exact colours, at least 14/255 apart from each other.
O.COLORS = {
    SWING_DAMAGE = { 188, 198, 214 }, SPELL_DAMAGE = { 222, 204, 150 }, SPELL_PERIODIC_DAMAGE = { 198, 170, 128 },
    RANGE_DAMAGE = { 220, 164, 138 }, DAMAGE_SHIELD = { 200, 154, 210 }, DAMAGE_SPLIT = { 150, 170, 150 },
    SPELL_HEAL = { 110, 206, 196 }, SPELL_PERIODIC_HEAL = { 118, 176, 150 }, PARTY_KILL = { 226, 150, 60 },
    UNIT_DESTROYED = { 160, 152, 136 }, UNIT_DISSIPATES = { 130, 154, 190 }, SPELL_EXTRA_ATTACKS = { 126, 196, 246 },
    SPELL_CAST_SUCCESS = { 150, 150, 170 }, SWING_MISSED = { 238, 146, 120 }, RANGE_MISSED = { 222, 100, 110 },
    SPELL_PERIODIC_MISSED = { 222, 114, 166 }, DAMAGE_SHIELD_MISSED = { 222, 128, 166 },
}
for i, miss in ipairs({ "DODGE", "PARRY", "MISS", "RESIST", "IMMUNE", "BLOCK", "ABSORB", "EVADE", "DEFLECT", "REFLECT" }) do
    O.COLORS["SPELL_MISSED_" .. miss] = { 222, 100 + ((i - 1) % 3) * 14, 124 + math.floor((i - 1) / 3) * 14 }
end
-- The kinds the cards need that the game's own filter leaves out.
O.ADD = { "SWING_MISSED", "SPELL_MISSED", "SPELL_EXTRA_ATTACKS" }
O.SETTINGS = { lineColoring = true, lineColorPriority = 3, fullText = false, timestamp = false, unitColoring = false, amountColoring = false }

-- The player's own "My actions" filter, the first of the saved ones; nil when it is not what we know.
function O.Filter()
    local saved, name = Blizzard_CombatLog_Filters, QUICKBUTTON_NAME_MY_ACTIONS
    local f = type(saved) == "table" and type(saved.filters) == "table" and saved.filters[1]
    if type(f) ~= "table" or not ns.Str(name) or f.name ~= name then return nil end
    if type(f.settings) ~= "table" or type(f.colors) ~= "table" or type(f.colors.eventColoring) ~= "table" then return nil end
    local row = type(f.filters) == "table" and f.filters[1]
    if type(row) ~= "table" or type(row.eventList) ~= "table" then return nil end
    return f, row.eventList, saved
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for _, k in ipairs({ "r", "g", "b" }) do
        if type(a[k]) ~= "number" or type(b[k]) ~= "number" or math.abs(a[k] - b[k]) > 0.001 then return false end
    end
    return true
end
local function color(c) return { r = c[1] / 255, g = c[2] / 255, b = c[3] / 255, a = 1 } end

-- Lays our values in and notes what stood there; the second time only what the player changed since.
function O.Write(back)
    local f, events, saved = O.Filter()
    if not f then return back end
    back = type(back) == "table" and back or {}
    for _, part in ipairs({ "settings", "colors", "events" }) do if type(back[part]) ~= "table" then back[part] = {} end end
    local function lay(part, to, key, value)
        if same(to[key], value) then return end
        back[part][key] = { was = to[key], ours = value }
        to[key] = value
    end
    for key, value in pairs(O.SETTINGS) do lay("settings", f.settings, key, value) end
    for key, c in pairs(O.COLORS) do lay("colors", f.colors.eventColoring, key, color(c)) end
    for _, key in ipairs(O.ADD) do lay("events", events, key, true) end
    if saved.currentFilter ~= 1 and back.current == nil then back.current = saved.currentFilter end
    saved.currentFilter = 1
    return back
end
-- Gives back what is still ours.
function O.Restore(back)
    local f, events, saved = O.Filter()
    if not f or type(back) ~= "table" then return end
    local to = { settings = f.settings, colors = f.colors.eventColoring, events = events }
    for part, t in pairs(to) do
        for key, x in pairs(type(back[part]) == "table" and back[part] or {}) do
            if type(x) == "table" and same(t[key], x.ours) then t[key] = x.was end
        end
    end
    if ns.Num(back.current) and saved.currentFilter == 1 and type(saved.filters[back.current]) == "table" then saved.currentFilter = back.current end
end

-- Is the game's log as we need it now? "ready", "reload" (asked for, not loaded yet), "other" (another
-- filter is chosen or it is not the one we know) or "off".
local loaded = false
function O.State()
    if not ns.db.cardLog then return "off" end
    local f, events, saved = O.Filter()
    if not f then return "other" end
    if not loaded then return "reload" end
    if saved.currentFilter ~= 1 then return "other" end
    for key, value in pairs(O.SETTINGS) do if f.settings[key] ~= value then return "reload" end end
    for _, key in ipairs({ "SWING_DAMAGE", "SPELL_DAMAGE" }) do
        if events[key] ~= true or not same(f.colors.eventColoring[key], color(O.COLORS[key])) then return "reload" end
    end
    return "ready"
end

-- What kind of event a line of this colour is; the game draws a killing blow half again as bright.
local seen = {}
function O.Kind(r, g, b)
    r, g, b = ns.Num(r), ns.Num(g), ns.Num(b)
    if not (r and g and b) then return nil end
    local key = ("%.3f %.3f %.3f"):format(r, g, b)
    if seen[key] == nil then
        seen[key] = false
        for kind, c in pairs(O.COLORS) do
            for _, k in ipairs({ 1, 1.5 }) do
                if math.abs(r - math.min(1, c[1] / 255 * k)) < O.NEAR and math.abs(g - math.min(1, c[2] / 255 * k)) < O.NEAR
                    and math.abs(b - math.min(1, c[3] / 255 * k)) < O.NEAR then seen[key] = kind end
            end
        end
    end
    return seen[key] or nil
end

ns.onStart[#ns.onStart + 1] = function()
    -- what this session's log was loaded with: written at the last logout or not
    loaded = type(ns.db.logBack) == "table"
end
-- Will the module be there next time? Switched off in the game's list it must give the colours back now.
function O.Stays()
    local get = C_AddOns and C_AddOns.GetAddOnEnableState
    if not get then return true end
    for _, who in ipairs({ UnitGUID("player") or false, UnitName("player") or false }) do
        if ns.Str(who) then
            local ok, state = pcall(get, "Gulli-Combat", who)
            if ok and ns.Num(state) == 0 then return false end
        end
    end
    return true
end
ns.On("PLAYER_LOGOUT", function()
    if ns.db.cardLog and not ns.paused and O.Stays() then ns.db.logBack = O.Write(ns.db.logBack or nil)
    elseif type(ns.db.logBack) == "table" then
        O.Restore(ns.db.logBack)
        ns.db.logBack = nil
    end
end, true)
