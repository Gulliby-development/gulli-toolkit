-- Your effects on the other enemies: a row for each of up to four more targets you put one on, with its
-- name, its health and the effect that ends first. The game draws effect and time (an aura container a
-- nameplate, made before a fight since none can be made in one); we only remember on which nameplates
-- we cast. Follows HIVE Combat's list (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local S = ns.Skin

local D = { PLATES = 20, ROWS = 4, W = 210, H = 26, GAP = 3,
    SPELLS = {
        DRUID = { "rake", "rip", "moonfire", "insectSwarm", "lacerate" }, HUNTER = { "serpentSting" },
        PRIEST = { "shadowWordPain", "devouringPlague" }, ROGUE = { "garrote", "rupture" }, SHAMAN = { "flameShock" },
        WARLOCK = { "immolate", "corruption", "baneOfAgony", "baneOfDoom", "siphonLife" }, WARRIOR = { "rend" },
    } }
ns.Dots = D

local plain = ns.Game.Plain
local function yes(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return plain(v) end
end
local function plateOf(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    return ok and plain(p) or nil
end
D.PlateOf = plateOf

function D.Ids()
    local out = {}
    for _, key in ipairs(D.SPELLS[ns.Class() or ""] or {}) do
        for _, id in ipairs(ns.Rules.RANKS[key] or {}) do out[#out + 1] = id end
    end
    return out
end
local recent = {} -- { unit, plate }, the last one cast on first
D.recent = recent
local function alive(x)
    return plateOf(x.unit) == x.plate and yes(UnitCanAttack, "player", x.unit) == true and yes(UnitIsDead, x.unit) == false
end

-- Which nameplate unit is the one of `unit`?
function D.UnitOf(unit)
    local plate = plateOf(unit)
    if not plate then return nil end
    for i = 1, D.PLATES do if plateOf("nameplate" .. i) == plate then return "nameplate" .. i, plate end end
end
function D.Note(unit)
    local name, plate = D.UnitOf(unit)
    if not name then return end
    for i = #recent, 1, -1 do if recent[i].plate == plate or recent[i].unit == name then table.remove(recent, i) end end
    table.insert(recent, 1, { unit = name, plate = plate })
    if #recent > D.ROWS + 1 then table.remove(recent) end
end

-- The rows now: nameplate units, never the target itself (your effects frame has it).
function D.List()
    local out, target = {}, plateOf("target")
    for i = #recent, 1, -1 do if not alive(recent[i]) then table.remove(recent, i) end end
    for _, x in ipairs(recent) do
        if x.plate ~= target and #out < D.ROWS then out[#out + 1] = x.unit end
    end
    return out
end

local function health(unit)
    if not (UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100) then return nil end
    local ok, v = pcall(UnitHealthPercent, unit, false, CurveConstants.ScaleTo100)
    if ok then return v end -- hidden: only handed on
end

ns.Frame{ key = "others", at = { "CENTER", "CENTER", -330, 60 }, size = { D.W, D.ROWS * (D.H + D.GAP) - D.GAP }, quiet = true, step = 0.25,
    there = function()
        for _, key in ipairs(D.SPELLS[ns.Class() or ""] or {}) do
            if ns.Rules.Game.Known(key) ~= false then return true end
        end
        return false
    end,
    view = function(sample)
        if not (sample or ns.Fighting()) then return nil end
        return { list = sample and {} or D.List(), sample = sample }
    end,
    relay = function(f)
        if not f then return end
        local ids = ns.Shown("others") and not ns.paused and D.Ids() or {}
        for unit, r in pairs(f.rows) do
            ns.Auras.Watch(r.cell, #ids > 0 and { ids = ids, unit = unit, filter = "HARMFUL|PLAYER", size = D.H, first = true } or nil)
        end
    end,
    build = function(f)
        local function row(parent)
            local r = CreateFrame("Frame", nil, parent)
            r:SetSize(D.W, D.H)
            S.HudPanel(r)
            r.cell = CreateFrame("Frame", nil, r)
            r.cell:SetSize(D.H, D.H)
            r.cell:SetPoint("RIGHT")
            r.hp = S.Text(r, 12, S.MUTED)
            r.hp:SetPoint("RIGHT", r.cell, "LEFT", -6, 0)
            r.name = S.Text(r, 12, S.TEXT)
            r.name:SetPoint("LEFT", 8, 0)
            r.name:SetWidth(D.W - D.H - 62)
            r.name:SetJustifyH("LEFT")
            r.name:SetWordWrap(false)
            r:SetAlpha(0)
            return r
        end
        f.rows = {}
        for i = 1, D.PLATES do f.rows["nameplate" .. i] = row(f) end
        f.sample = row(f)
        f.sample:SetPoint("TOPLEFT")
        f.sample.name:SetText(ns.Text("FR_OTHERS"))
    end,
    paint = function(f, v)
        f.sample:SetAlpha(v.sample and 1 or 0)
        local at = {}
        for i, unit in ipairs(v.list) do at[unit] = i end
        for unit, r in pairs(f.rows) do
            local i = at[unit]
            if i and r.at ~= i then
                -- a row holds the game's container: where a fight forbids to move it, it keeps its place
                r.at = nil
                if not ns.InCombat() or yes(r.IsProtected, r) == false then
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * (D.H + D.GAP))
                    r.at = i
                end
            end
            r:SetAlpha(i and r.at and 1 or 0)
            if i then
                pcall(r.name.SetText, r.name, (UnitName(unit)))
                if not pcall(r.hp.SetFormattedText, r.hp, "%.0f%%", health(unit)) then r.hp:SetText("") end
            end
        end
    end }

-- The unit a cast went to: the one the game sends it to by the player's own settings, else the target.
local sent
ns.On("UNIT_SPELLCAST_SENT", function(unit, name)
    if unit ~= "player" then return end
    sent = nil
    name = ns.Str(name)
    for _, u in ipairs({ "target", "mouseover", "focus" }) do
        -- yes() gives nothing for a hidden name (pcall, then ns.Game.Plain)
        if name and not sent and yes(UnitExists, u) and yes(UnitCanAttack, "player", u) and yes(UnitName, u) == name then sent = u end
    end
end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
    if unit ~= "player" or not ns.Shown("others") then return end
    local keys = ns.Num(id) and ns.Rules.KeysFor(id, ns.SpellNameOf(id))
    for _, key in ipairs(keys or {}) do
        for _, mine in ipairs(D.SPELLS[ns.Class() or ""] or {}) do
            if key == mine then
                D.Note(sent or "target")
                ns.Auras.Refresh(recent[1] and recent[1].unit)
                return
            end
        end
    end
end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) if ns.Shown("others") then ns.Auras.Refresh(ns.Str(unit)) end end)
ns.On("PLAYER_REGEN_ENABLED", function() for i = #recent, 1, -1 do recent[i] = nil end end, true)
