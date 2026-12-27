-- Finding and reminding: Find Herbs and Find Minerals in turn, and what the player should not miss:
-- the finder a death switched off, a corpse left unskinned, a trainer who can teach the next rank.
--
-- When the finder is swapped, and what happens when the game refuses it, is taken from BetterTracking,
-- used under this licence:
--
--   MIT License
--
--   Copyright (c) 2026 miyanko
--
--   Permission is hereby granted, free of charge, to any person obtaining a copy
--   of this software and associated documentation files (the "Software"), to deal
--   in the Software without restriction, including without limitation the rights
--   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
--   copies of the Software, and to permit persons to whom the Software is
--   furnished to do so, subject to the following conditions:
--
--   The above copyright notice and this permission notice shall be included in all
--   copies or substantial portions of the Software.
--
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
--   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
--   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
--   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
--   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
--   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
--   SOFTWARE.
--
-- When a trainer is due follows NodeRadar by ThPi, which skill a corpse asks for GatherSkillTooltip
-- (both GNU GPL v3, the licence of this repository).
local _, ns = ...
local L, G = ns.L, ns.Game
local readable = G.Readable

-- The finder ---------------------------------------------------------------------------------------------

local KIND_BY_SPELL = {}
for _, kind in ipairs({ "herb", "ore" }) do
    for _, id in ipairs(ns.KINDS[kind].find) do KIND_BY_SPELL[id] = kind end
end
local TICK, TAKE_TIME, MISSES_TO_BLOCK = 0.5, 1.5, 2
-- What the player's own input runs: with movement on or not.
local INPUTS = {
    { "MoveForwardStart", true }, { "MoveBackwardStart", true }, { "StrafeLeftStart", true }, { "StrafeRightStart", true },
    { "MoveAndSteerStart", true }, { "TurnLeftStart" }, { "TurnRightStart" }, { "JumpOrAscendStart" },
    { "TurnOrActionStart" }, { "CameraOrSelectOrMoveStart" },
}

-- The finder's spells the game lists: { herb = info, ore = info, other = info }, and the one that is on.
function ns.ReadTracking()
    local found, active = {}, nil
    if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return found end
    for index = 1, C_Minimap.GetNumTrackingTypes() or 0 do
        local info = C_Minimap.GetTrackingInfo(index)
        if type(info) == "table" and info.type == "spell" and readable(info.spellID) then
            local kind = KIND_BY_SPELL[info.spellID] or "other"
            local one = { index = index, spell = info.spellID, kind = kind, name = info.name }
            found[kind] = found[kind] or one
            if readable(info.active) and info.active then active = one end
        end
    end
    return found, active
end

local ticker, lastSwap, swapping, input, blocked, pending, pendingAt = nil, 0, false, false, false, nil, 0
local misses = 0

local function casting()
    local cast = UnitCastingInfo and UnitCastingInfo("player")
    local channel = UnitChannelInfo and UnitChannelInfo("player")
    -- a hidden cast counts as one
    if G.Secret(cast) or G.Secret(channel) then return true end
    return cast ~= nil or channel ~= nil
end
local function enemy(unit)
    if not (UnitCanAttack and UnitExists and UnitExists(unit)) then return false end
    local hostile, dead = UnitCanAttack("player", unit), UnitIsDead(unit)
    if G.Secret(hostile) or G.Secret(dead) then return true end
    return hostile and not dead
end
local function cooling(spell)
    local get = C_Spell and C_Spell.GetSpellCooldown
    local info = get and get(spell)
    return type(info) == "table" and readable(info.isActive) and info.isActive == true
end

-- Why the swap waits now, in a word; nil when it can go, and the spell to go to.
function ns.SwapWait(moving)
    local found, active = ns.ReadTracking()
    local to = found[active and active.kind == "herb" and "ore" or "herb"]
    if blocked then return "BLOCKED", to end
    if not (found.herb and found.ore) then return "SPELLS", to end
    if active and active.kind == "other" then return "OTHER", to end
    if G.InCombat() or (UnitAffectingCombat and UnitAffectingCombat("player")) then return "COMBAT", to end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "DEAD", to end
    if UnitOnTaxi and UnitOnTaxi("player") then return "TAXI", to end
    if IsInInstance and IsInInstance() then return "INSTANCE", to end
    if IsResting and IsResting() then return "RESTING", to end
    if not moving and IsPlayerMoving and not IsPlayerMoving() then return "STILL", to end
    if casting() then return "CAST", to end
    if LootFrame and LootFrame:IsShown() then return "LOOT", to end
    if enemy("target") or enemy("mouseover") then return "ENEMY", to end
    if cooling(to.spell) then return "COOLDOWN", to end
    return nil, to
end

local function trySwap(moving)
    if ns.paused or not (ns.db and ns.db.swap) then return end
    -- half a tick of slack keeps the swap on its interval
    if GetTime() - lastSwap < ns.db.swapEvery - TICK / 2 then return end
    local why, to = ns.SwapWait(moving)
    if why then return end
    lastSwap = GetTime()
    if not input then pending, pendingAt = to.kind, lastSwap end
    swapping = true
    C_Minimap.SetTracking(to.index, true)
    swapping = false
end

-- The game takes no swap of ours any more, or none by itself: said once, since the switch stays on.
local function tellSwap(text)
    ns.Skin.Toast({ key = "swap", icon = ns.OPT_ICON.swap, kind = "warn", title = L.OPT_SWAP, text = text, seconds = 12 })
end
-- The game refused a timed swap: from now on it goes with the player's own keys.
local function onInput()
    input, pending = true, nil
    tellSwap(L.SWAP_KEYS_D)
    if ticker then ticker:Cancel(); ticker = nil end
    for _, i in ipairs(INPUTS) do
        if type(_G[i[1]]) == "function" then hooksecurefunc(i[1], function() trySwap(i[2]) end) end
    end
end

local function tick()
    if pending and GetTime() - pendingAt >= TAKE_TIME then
        local _, active = ns.ReadTracking()
        misses = active and active.kind == pending and 0 or misses + 1
        pending = nil
        if misses >= MISSES_TO_BLOCK then onInput() end
    end
    if not input then trySwap() end
end

function ns.ApplySwap()
    local on = ns.db ~= nil and ns.db.swap and not ns.paused and not input and true or false
    if on and not ticker then
        pending, misses = nil, 0
        ticker = C_Timer.NewTicker(TICK, function() tick() end)
    elseif not on and ticker then
        ticker:Cancel()
        ticker = nil
    end
end
-- The game said no to something of ours; only a swap that runs right now is meant.
function ns.SwapRefused()
    if not swapping then return end
    if not input then return onInput() end
    if not blocked then tellSwap(L.SWAP_BLOCKED_D) end
    blocked = true
end

-- The player's own click on "Switch on".
function ns.TrackOn(kind)
    local to = ns.ReadTracking()[kind]
    if to and C_Minimap.SetTracking then C_Minimap.SetTracking(to.index, true) end
end

-- The finder a death switched off ----------------------------------------------------------------------------

local lost -- the kind that was on when the character died

local function noteTracking()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local _, active = ns.ReadTracking()
    local was = ns.tracking
    ns.tracking = active and active.kind ~= "other" and active.kind or nil
    if ns.tracking ~= was and ns.LiveFinder then ns.LiveFinder() end
    if active then lost = nil end
end

function ns.CheckTracking()
    if not lost then return false end
    if not ns.db.tellTrack then lost = nil; return false end
    if UnitIsDeadOrGhost("player") or G.InCombat() or (IsResting and IsResting()) or (IsInInstance and IsInInstance()) then
        return false
    end
    local found, active = ns.ReadTracking()
    local kind = lost
    lost = nil
    if active or not found[kind] then return false end
    ns.Skin.Toast({ key = "track", icon = ns.KINDS[kind].icon, kind = "warn", title = L["TRACK_OFF_" .. kind:upper()],
        text = L.TRACK_OFF_D, seconds = 20,
        buttons = { { text = L.TRACK_ON, primary = true, onClick = function() ns.TrackOn(kind) end } } })
    return true
end

-- Unskinned corpses ---------------------------------------------------------------------------------------------

local GATHER = {}
for kind, k in pairs(ns.KINDS) do for _, id in ipairs(k.gather) do GATHER[id] = kind end end
local FAR, GONE, CORPSE_TIME = 18, 90, 90 -- yards until we say so, yards and seconds until it is forgotten
local corpses = {}
ns.Corpses = corpses

-- The skill a corpse of a level asks for.
function ns.SkinNeed(level)
    if level <= 10 then return 1 end
    if level <= 20 then return level * 10 - 100 end
    return level * 5
end

-- The level of a dead or living beast that can be skinned, and its name; nil for anything else, and
-- for what the game hides.
function ns.Skinnable(unit)
    if G.Secret(unit) or not unit or not (UnitExists and UnitExists(unit)) then return nil end
    local player, owned = UnitIsPlayer(unit), UnitPlayerControlled(unit)
    if G.Secret(player) or player or G.Secret(owned) or owned then return nil end
    local _, kind = UnitCreatureType(unit)
    if not readable(kind) or (kind ~= 1 and kind ~= 2) then return nil end -- beasts and dragonkin
    local level, name = UnitLevel(unit), UnitName(unit)
    if not readable(level) or not readable(name) or (tonumber(level) or 0) <= 0 then return nil end
    return level, name
end

-- Does the corpse's own tooltip say it can be skinned? nil when the game tells nothing.
local function saysSkinnable(unit)
    local word = rawget(_G, "UNIT_SKINNABLE_LEATHER")
    local data = word and C_TooltipInfo and C_TooltipInfo.GetUnit and C_TooltipInfo.GetUnit(unit)
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, line in ipairs(data.lines) do
        if readable(line.leftText) and line.leftText == word then return true end
    end
    return false
end

-- After a loot window: is the corpse it belonged to one to skin?
function ns.LookForCorpse()
    if not (ns.db.tellSkin and ns.Skill("skin")) then return end
    C_Timer.After(0.3, function()
        for _, unit in ipairs({ "target", "mouseover", "softinteract" }) do
            local dead = UnitExists(unit) and UnitIsDead(unit)
            local guid = UnitGUID(unit)
            if readable(dead) and dead and readable(guid) and guid and not corpses[guid] then
                local level, name = ns.Skinnable(unit)
                local _, east, north = ns.Here()
                if level and east and saysSkinnable(unit) ~= false and ns.Skill("skin").skill >= ns.SkinNeed(level) then
                    corpses[guid] = { name = name, level = level, east = east, north = north, at = GetTime() }
                    ns.WatchCorpses()
                end
            end
        end
    end)
end

local corpseTicker
local function dropNearest()
    for _, unit in ipairs({ "target", "softinteract", "mouseover" }) do
        local guid = UnitGUID(unit)
        if readable(guid) and guid and corpses[guid] then corpses[guid] = nil; return end
    end
    local _, east, north = ns.Here()
    local best, found = math.huge, nil
    for guid, c in pairs(corpses) do
        local d = east and math.sqrt((c.east - east) ^ 2 + (c.north - north) ^ 2) or 0
        if not c.told and d < best then best, found = d, guid end
    end
    if found and best < 12 then corpses[found] = nil end
end

-- The corpses the player walks away from: said once, all of them in one notice.
function ns.CheckCorpses()
    local _, east, north = ns.Here()
    local left, first = 0, nil
    for guid, c in pairs(corpses) do
        local d = east and math.sqrt((c.east - east) ^ 2 + (c.north - north) ^ 2) or math.huge
        if GetTime() - c.at > CORPSE_TIME or d > GONE then
            corpses[guid] = nil
        elseif d > FAR and not c.told and not G.InCombat() then
            c.told = true
            left = left + 1
            if not first or c.level > first.level then first = c end
        end
    end
    if first then
        local text = L.SKIN_D:format(ns.SkinNeed(first.level), ns.Skill("skin") and ns.Skill("skin").skill or 0)
        if left > 1 then text = text .. ". " .. L.SKIN_MORE:format(left - 1) end
        ns.Skin.Toast({ key = "skin", icon = ns.KINDS.skin.icon, title = L.SKIN_T:format(first.name, first.level), text = text, seconds = 8 })
    end
    if next(corpses) == nil and corpseTicker then corpseTicker:Cancel(); corpseTicker = nil end
    return left
end
function ns.WatchCorpses()
    if not corpseTicker then corpseTicker = C_Timer.NewTicker(1, function() ns.CheckCorpses() end) end
end

-- A cast of the player went through: a swap the game took, or a corpse skinned.
function ns.OnCast(spell)
    if not readable(spell) then return end
    if pending and KIND_BY_SPELL[spell] == pending then pending, misses = nil, 0 end
    if GATHER[spell] == "skin" and next(corpses) then dropNearest() end
end

-- The trainer ------------------------------------------------------------------------------------------------------

-- The next rank: the cap it follows -> the character level it asks for. It can be learned from 25
-- points below the cap on.
local RANK_LEVEL = { [75] = 10, [150] = 20, [225] = 35 }
local BELOW_CAP = 25

-- Can a trainer teach the next rank now: "soon" (from 25 below the cap) or "cap" (no skill until then).
function ns.TrainerDue(kind)
    local s = ns.Skill(kind)
    local level = s and RANK_LEVEL[s.cap]
    if not level or (UnitLevel("player") or 1) < level then return nil end
    if s.rank >= s.cap then return "cap" end
    return s.rank >= s.cap - BELOW_CAP and "soon" or nil
end

-- The trainer nearest to the player: { name, side, map, x, y } or nil.
function ns.NearestTrainer(kind)
    local mine = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
    local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local _, east, north, world = ns.Here()
    local best, found = math.huge, nil
    for i, t in ipairs(ns.TRAINERS[kind] or {}) do
        if t[2]:find(mine, 1, true) then
            local far = 1e7 + i
            if readable(here) and t[3] == here then far = 0
            elseif east and C_Map.GetWorldPosFromMapPos and CreateVector2D then
                local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, t[3], CreateVector2D(t[4], t[5]))
                if ok and continent == world and pos then
                    far = math.sqrt((pos.x - north) ^ 2 + (-pos.y - east) ^ 2)
                end
            end
            if far < best then best, found = far, t end
        end
    end
    return found
end

-- A pin on the trainer and the map there, from the notice's click.
function ns.ShowTrainer(t)
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(t[3], t[4], t[5]))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end
    ns.OpenMap(t[3])
end

-- Said once when the next rank opens and once more at the cap, for each rank and character.
function ns.CheckTrainer()
    if not (ns.db and ns.db.tellTrainer) or G.InCombat() then return end
    for _, kind in ipairs(ns.KIND_ORDER) do
        local due = ns.TrainerDue(kind)
        local s = ns.Skill(kind)
        local mark = due and (s.cap .. due)
        if due and ns.cdb.trainer[kind] ~= mark and ns.cdb.trainer[kind] ~= s.cap .. "cap" then
            ns.cdb.trainer[kind] = mark
            local t = ns.NearestTrainer(kind)
            local text = due == "cap" and L.TRAINER_CAP or L.TRAINER_SOON
            if t then text = text .. " " .. t[1] .. ", " .. ns.MapName(t[3]) end
            ns.Skin.Toast({ key = "trainer-" .. kind, icon = ns.KINDS[kind].icon,
                title = L.TRAINER_T:format(ns.KindName(kind), s.rank, s.cap), text = text, seconds = 20,
                buttons = t and { { text = L.SHOW, primary = true, onClick = function() ns.ShowTrainer(t) end } } or nil })
            if GulliToolkit and GulliToolkit.Notify then
                GulliToolkit.Notify("Gathering", L.TRAINER_T:format(ns.KindName(kind), s.rank, s.cap) .. ": " .. text)
            end
        end
    end
end

-- The events of this file, from Core.lua.
function ns.TrackEvent(event)
    if event == "PLAYER_DEAD" then
        lost = ns.tracking or lost
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        noteTracking()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_UPDATE_RESTING" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "PLAYER_REGEN_ENABLED" then ns.CheckTrainer() end
        -- the game puts the finder back a moment after a resurrection, when it does at all
        if lost then C_Timer.After(1.5, function() if not ns.paused then ns.CheckTracking() end end) end
    end
end
function ns.StartTracking() noteTracking() end

-- Lines in a beast's tooltip: what its corpse asks for.
function ns.UnitTip(unit)
    local s = ns.Skill("skin")
    if ns.paused or not s then return nil end
    local level = ns.Skinnable(unit)
    if not level then return nil end
    local need = ns.SkinNeed(level)
    return { { group = "craft", left = L.TIP_SKIN:format(need), right = L.TIP_YOU:format(s.skill), icon = ns.KINDS.skin.icon,
        rcolor = s.skill >= need and ns.Skin.GOOD or ns.Skin.BAD } }
end
