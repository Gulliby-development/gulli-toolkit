-- Small marks beside the enemies' nameplates, each with its switch: `markExecute` the spell for a target
-- that is nearly dead (Execute, Hammer of Wrath, Shadow Word: Death; the game turns the hidden health into
-- the mark's alpha), `markReady` Overpower while it can be used, and for a tank `markLoose` an enemy
-- nobody of the tanks holds and `markThreat` a damage dealer close to pulling yours. The frames are ours
-- beside the game's plates, which are never touched. Follows HIVE Combat (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local S = ns.Skin

local M = { ICON = 24, LOW = 0.2, NEAR = 95, STEP = 0.2, THREAT = 0.5,
    EXECUTE = { WARRIOR = "execute", PALADIN = "hammerOfWrath", PRIEST = "shadowWordDeath" } }
ns.Marks = M

local plain = ns.Game.Plain
local function ask(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return plain(v) end
end

function M.ExecuteKey()
    local key = M.EXECUTE[ns.Class() or ""]
    if not key or ns.Rules.Game.Known(key) ~= true then return nil end
    -- a priest's only helps low targets with its talent
    if key == "shadowWordDeath" and (ns.Rules.Game.Talent("earlyDemise") or 0) == 0 then return nil end
    return key
end
function M.Tanks() return ns.Tank.Role() == "tank" end
function M.On()
    if ns.paused or not ns.db then return false end
    return ns.db.markExecute and M.ExecuteKey() ~= nil or ns.db.markReady and ns.Class() == "WARRIOR"
        or (ns.db.markLoose or ns.db.markThreat) and M.Tanks() or false
end

-- The group by what it does, read out of a fight and after a change.
local tanks, others = {}, {}
function M.ReadGroup()
    tanks, others = {}, {}
    local raid = ask(IsInRaid) == true
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if ask(UnitExists, unit) and ask(UnitIsUnit, unit, "player") ~= true then
            local role = ask(UnitGroupRolesAssigned, unit)
            if role == "TANK" or raid and ask(GetPartyAssignment, "MAINTANK", unit) then tanks[#tanks + 1] = unit
            else others[#others + 1] = unit end
        end
    end
end

-- "loose" nobody of the tanks has it, "near" somebody is about to pull it from you, else nil. What the
-- game hides says nothing.
function M.Threat(unit)
    if ask(UnitAffectingCombat, unit) ~= true then return nil end
    if not UnitThreatSituation then return nil end
    local ok, mine = pcall(UnitThreatSituation, "player", unit)
    if not ok or ns.Game.Secret(mine) then return nil end
    if (ns.Num(mine) or 0) >= 2 then
        for _, who in ipairs(others) do
            local fine, _, _, share = pcall(UnitDetailedThreatSituation or error, who, unit)
            share = fine and ns.Num(share)
            if share and share >= M.NEAR or ask(UnitThreatSituation, who, unit) == 1 then return "near" end
        end
        return nil
    end
    -- it is ours to hold only when somebody of the group is on its list
    local ours = mine ~= nil
    for _, who in ipairs(tanks) do
        local fine, v = pcall(UnitThreatSituation, who, unit)
        if not fine or ns.Game.Secret(v) or (ns.Num(v) or 0) >= 2 then return nil end
        ours = ours or v ~= nil
    end
    for _, who in ipairs(others) do
        if ours then break end
        ours = ask(UnitThreatSituation, who, unit) ~= nil
    end
    return ours and "loose" or nil
end

local curve
local function low()
    if curve == nil then
        curve = false
        local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
        if C_CurveUtil and C_CurveUtil.CreateCurve and step then
            local ok, c = pcall(function()
                local c = C_CurveUtil.CreateCurve()
                c:SetType(step)
                c:AddPoint(0, 1)
                c:AddPoint(M.LOW + 0.001, 0)
                c:AddPoint(1, 0)
                return c
            end)
            if ok then curve = c end
        end
    end
    return curve or nil
end

local marks = {} -- nameplate unit -> its frame
M.marks = marks
local function build()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(M.ICON * 3 + 8, M.ICON)
    f:SetFrameStrata("MEDIUM")
    for i, key in ipairs({ "threat", "ready", "low" }) do
        local b = CreateFrame("Frame", nil, f)
        S.HudIcon(b, M.ICON)
        b:SetPoint("RIGHT", -(i - 1) * (M.ICON + 4), 0)
        b:Hide()
        f[key] = b
    end
    f.threat.word = S.Text(f.threat, 16, S.BAD, "OUTLINE")
    f.threat.word:SetPoint("CENTER")
    return f
end
local spare = {}
local function drop(unit)
    local f = marks[unit]
    if not f then return end
    marks[unit] = nil
    f:Hide()
    f:ClearAllPoints()
    spare[#spare + 1] = f
end

local function paint(unit, f)
    local enemy = ask(UnitCanAttack, "player", unit) == true and ask(UnitIsDead, unit) ~= true
    local key = enemy and ns.db.markExecute and M.ExecuteKey()
    local c = key and UnitHealthPercent and low()
    local ok = c and pcall(function() f.low:SetAlpha(UnitHealthPercent(unit, false, c)) end)
    if ok then f.low:SetIcon(ns.KeyIcon(key)) end
    f.low:SetShown(ok and true or false)
    local ready = enemy and ns.db.markReady and ns.Class() == "WARRIOR" and ask(UnitIsUnit, unit, "target") == true
        and ns.Rules.Game.Usable("overpower") == true
    if ready then f.ready:SetIcon(ns.KeyIcon("overpower")); f.ready:SetState("ok") end
    f.ready:SetShown(ready and true or false)
    -- the whole group is asked for each enemy, so a plate looks less often, and not all in one frame
    local now, t = ns.Now(), f.told
    if not enemy or not (ns.db.markLoose or ns.db.markThreat) then t = nil
    elseif now >= (f.next or 0) then
        f.next = now + M.THREAT + (#others > 4 and 0.5 or 0) + math.random() * 0.2
        t = M.Tanks() and M.Threat(unit) or nil
    end
    if t == "loose" and not ns.db.markLoose or t == "near" and not ns.db.markThreat then t = nil end
    if t then
        f.threat:SetIcon(t == "loose" and "Interface\\Icons\\Spell_Nature_Reincarnation" or "Interface\\Icons\\Ability_Hunter_MasterMarksman")
        f.threat:SetState(t == "loose" and "need" or "soon")
        f.threat.word:SetText(t == "loose" and "!" or "")
    end
    f.threat:SetShown(t ~= nil)
    if t == "near" and f.told ~= "near" then ns.PlayEvent("soundThreat", 6) end
    f.told = t
end

function M.Add(unit)
    if not unit or marks[unit] or not M.On() then return end
    local plate = ns.Dots.PlateOf(unit)
    if not plate or ask(plate.IsForbidden, plate) == true then return end
    local f = table.remove(spare) or build()
    marks[unit] = f
    f:ClearAllPoints()
    f:SetPoint("RIGHT", plate, "LEFT", -4, 0)
    f.told, f.next = nil, nil
    f:Show()
    paint(unit, f)
end
local driver
function M.Sync()
    local on = M.On()
    for unit in pairs(marks) do if not on or not ns.Dots.PlateOf(unit) then drop(unit) end end
    if on then
        for i = 1, 40 do M.Add("nameplate" .. i) end
        if not driver then
            driver = CreateFrame("Frame")
            local wait = 0
            driver:SetScript("OnUpdate", function(_, dt)
                wait = wait - (dt or 0)
                if wait > 0 then return end
                wait = M.STEP
                for unit, f in pairs(marks) do paint(unit, f) end
            end)
        end
        driver:Show()
    elseif driver then driver:Hide() end
end
ns.onRelay[#ns.onRelay + 1] = function() M.ReadGroup(); M.Sync() end
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) M.Add(ns.Str(unit)) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(unit) drop(ns.Str(unit) or "") end, true)
ns.On("GROUP_ROSTER_UPDATE", function() if M.On() then M.ReadGroup() end end)
ns.On("PLAYER_ROLES_ASSIGNED", function() M.ReadGroup(); M.Sync() end)
