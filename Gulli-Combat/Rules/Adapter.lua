-- Adapter.lua: what the class rules ask the game, and the events they hear.
-- Everything read here goes through `plain`: in a fight WoW Forever hands back secret values, and a secret value
-- counts as "the game does not tell" (nil), never as a no.
-- What stays readable in a fight is taken from HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat),
-- MIT License, Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules
local T = R.Track

local G = {}
R.Game = G
G.pref = {} -- the player's choices the rules ask for by name (s.Pref); the addon fills it from its settings

-- A value the game lets us read, else nil: here "hidden" and "not told" are the same.
local function told(v) if not ns.Game.Secret(v) then return v end end
-- Calls fn and gives its first two answers back when they may be read
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return told(a), told(b)
end
local function number(v) return type(v) == "number" and v or nil end
G.Ask = ask

local function spellName(id)
    local name = C_Spell and ask(C_Spell.GetSpellName, id)
    return type(name) == "string" and name ~= "" and name or nil
end

---- What the character knows. Read again on SPELLS_CHANGED and after a talent change (G.Forget).
local ranks, talents = {}, nil
function G.Forget() ranks, talents = {}, nil end

local function has(id) return ns.Game.KnowsSpell(id) end
-- The id of the rank the character casts, false when they do not know the spell, nil when the game does not tell
function G.Rank(key)
    if ranks[key] ~= nil then return ranks[key] end
    local ids = R.RANKS[key]
    if not ids then return nil end
    local best, heard
    -- by its name first: the game answers with the highest rank known, also one our lists lack
    local name = spellName(ids[1])
    local info = name and C_Spell and ask(C_Spell.GetSpellInfo, name)
    local id = type(info) == "table" and number(told(info.spellID))
    if id and has(id) == true then best = id end
    if not best then
        for i = 1, #ids do
            local known = has(ids[i])
            if known ~= nil then heard = true end
            if known then best = ids[i] end
        end
    end
    if best then ranks[key] = best elseif heard then ranks[key] = false end
    return ranks[key]
end
function G.Known(key)
    local id = G.Rank(key)
    if id == nil then return nil end
    return id and true or false
end

-- Every talent of the character: spell id and name -> rank. nil while the tree cannot be read whole.
local function readTalents()
    local traits, spec = C_Traits, C_SpecializationInfo
    if not traits then return nil end
    local config
    if spec then
        local group = number(ask(spec.GetActiveSpecGroup))
        config = group and number(ask(spec.GetCombatConfigIDForSpecGroup, group))
    end
    config = config and config > 0 and config or C_ClassTalents and number(ask(C_ClassTalents.GetActiveConfigID))
    if not config or config <= 0 then return nil end
    if C_ClassTalents and ask(C_ClassTalents.IsConfigPopulated, config) == false then return nil end
    local info = ask(traits.GetConfigInfo, config)
    local trees = type(info) == "table" and told(info.treeIDs)
    if type(trees) ~= "table" then return nil end
    local out, any = {}, false
    for _, tree in ipairs(trees) do
        local nodes = ask(traits.GetTreeNodes, tree)
        if type(nodes) ~= "table" then return nil end
        for _, nodeID in ipairs(nodes) do
            local node = ask(traits.GetNodeInfo, config, nodeID)
            local entries = type(node) == "table" and told(node.entryIDs)
            if type(entries) ~= "table" then return nil end
            local rank = number(told(node.activeRank))
            if not rank then return nil end
            local active = told(node.activeEntry)
            local chosen = type(active) == "table" and told(active.entryID) or nil
            for _, entryID in ipairs(entries) do
                local entry = ask(traits.GetEntryInfo, config, entryID)
                local def = type(entry) == "table" and told(entry.definitionID)
                def = def and ask(traits.GetDefinitionInfo, def)
                local id = type(def) == "table" and number(told(def.spellID))
                if id then
                    any = true
                    local mine = rank > 0 and (chosen == nil or chosen == entryID) and rank or 0
                    out[id] = math.max(out[id] or 0, mine)
                    local name = spellName(id)
                    if name then out[name] = math.max(out[name] or 0, mine) end
                end
            end
        end
    end
    return any and out or nil
end
-- The rank of a talent, 0 without it, nil when the game does not tell
function G.Talent(key)
    local t = R.TALENTS[key]
    if not t then return nil end
    talents = talents or readTalents()
    if not talents then return nil end
    local name = spellName(t[1]) or t[2]
    return talents[t[1]] or talents[name] or 0
end

---- The moment
function G.Enemy()
    local exists = ask(UnitExists, "target")
    if exists == nil then return nil end
    if not exists then return false end
    local attack = ask(UnitCanAttack, "player", "target")
    if attack == false then return false end
    local dead = ask(UnitIsDead, "target")
    if dead then return false end
    if attack and dead == false then return true end
    return nil
end
function G.Moving()
    local speed = number(ask(GetUnitSpeed, "player"))
    return speed and speed > 0 or false
end
function G.Form() return number(ask(GetShapeshiftFormID)) end
function G.TargetType()
    if type(UnitCreatureType) ~= "function" then return nil end
    local ok, _, id = pcall(UnitCreatureType, "target")
    return ok and number(told(id)) or nil
end
-- A fire totem of the player's stands (slot 1): nil when the game does not tell
function G.FireTotem()
    if not GetTotemInfo then return nil end
    local ok, have, _, _, span = pcall(GetTotemInfo, 1)
    if not ok then return nil end
    have, span = told(have), number(told(span))
    if have == false then return false end
    if span then return span > 0 end
    return nil
end
function G.Combat() return ask(UnitAffectingCombat, "player") == true end
function G.Pref(name) return G.pref[name] end
-- Pieces worn of a set the rules ask for
function G.Set(name)
    local list = name == "justice" and R.Seal and R.Seal.SET
    local n = 0
    for slot = 1, list and 10 or 0 do
        local id = ask(GetInventoryItemID, "player", slot)
        for _, item in ipairs(list) do if id == item then n = n + 1 end end
    end
    return n
end

-- Usable, and whether only the power is missing. Both are plain in a fight.
function G.Usable(key)
    local id = G.Rank(key)
    if not id then return nil end
    local yes, power = ask(C_Spell and C_Spell.IsSpellUsable, id)
    if type(yes) ~= "boolean" then return nil end
    return yes, power and true or false
end
function G.InRange(key)
    local id = G.Rank(key)
    if not id then return nil end
    local v = ask(C_Spell and C_Spell.IsSpellInRange, id, "target")
    if v == true or v == 1 then return true end
    if v == false or v == 0 then return false end
    return nil
end
function G.CastTime(key)
    local id = G.Rank(key)
    local info = id and C_Spell and ask(C_Spell.GetSpellInfo, id)
    local ms = type(info) == "table" and number(told(info.castTime))
    return ms and ms / 1000 or nil
end

---- Cooldowns. The numbers are hidden in a fight; isActive and isOnGCD are plain, and isOnGCD can be trusted only
---- while the game's SPELL_UPDATE_COOLDOWN is answered. So the answer is read there and kept.
local state = {} -- key -> true cooling, false ready
local pending = {} -- just cast: the game has not told the new cooldown yet
function G.ReadCooldowns(keys)
    if not (C_Spell and C_Spell.GetSpellCooldown) then return end
    for key in pairs(keys) do
        local id = G.Rank(key)
        if id then
            local info = ask(C_Spell.GetSpellCooldown, id)
            local active, gcd
            if type(info) == "table" then active, gcd = told(info.isActive), told(info.isOnGCD) end
            if active == false then
                if not pending[key] or GetTime() > pending[key] then state[key], pending[key] = false, nil end
            elseif active == true and gcd == false then
                state[key], pending[key] = true, nil
            elseif active == nil then
                state[key] = nil -- not told: our own clock answers
            end
            -- active on the global cooldown alone: what was known before stands
        end
    end
end
function G.Cooling(key)
    if pending[key] and GetTime() <= pending[key] then return true end
    if state[key] then
        -- its end may come without an event: "not active" is plain at any time
        local id = G.Rank(key)
        local info = id and C_Spell and ask(C_Spell.GetSpellCooldown, id)
        if type(info) == "table" and told(info.isActive) == false then state[key] = false end
    end
    return state[key]
end
-- The sweep the game draws itself, without a number of ours. frame: a Cooldown frame
function G.Sweep(frame, key)
    local id = G.Rank(key)
    if not id or not (C_Spell and C_Spell.GetSpellCooldownDuration) then return false end
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, id, true)
    if not ok or not duration or not frame.SetCooldownFromDurationObject then return false end
    return (pcall(frame.SetCooldownFromDurationObject, frame, duration, true))
end

---- The power, never read: a status bar takes the hidden number, a curve turns it into an alpha
-- bar: a StatusBar; kind: Enum.PowerType value or nil for the main power
function G.FeedPower(bar, kind)
    pcall(function()
        bar:SetMinMaxValues(0, UnitPowerMax("player", kind))
        bar:SetValue(UnitPower("player", kind))
    end)
end
G.POWER = { mana = 0, rage = 1, focus = 2, energy = 3, combo = 4 }
local curves = {}
-- Shows `frame` only while the power is below or above a share: gate is one of R.Show's gates
function G.Gate(frame, gate)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent) then return false end
    local name = (gate.below and "b" .. gate.below) or ("a" .. gate.above)
    local curve = curves[name]
    if not curve then
        curve = C_CurveUtil.CreateCurve()
        if Enum and Enum.LuaCurveType then curve:SetType(Enum.LuaCurveType.Step) end
        for _, p in ipairs(R.CurvePoints(gate.below, gate.above)) do curve:AddPoint(p[1], p[2]) end
        curves[name] = curve
    end
    if gate.power == "health" then -- the target's
        if not UnitHealthPercent then return false end
        return (pcall(function() frame:SetAlpha(UnitHealthPercent("target", false, curve)) end))
    end
    return (pcall(function() frame:SetAlpha(UnitPowerPercent("player", G.POWER[gate.power], false, curve)) end))
end

---- Buffs. Has says whether one of these buffs is on the player, only where that can be known.
local function hidden()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local yes = ask(C_Secrets.ShouldAurasBeSecret)
        if yes ~= false then return true end
        return false
    end
    return ns.InCombat()
end
G.AurasHidden = hidden
-- The aura of one key on the player ("HELPFUL") or, ours alone, on the target: sure, left, total, stacks
function G.Aura(key, unit)
    if hidden() then return false end
    local ids = R.RANKS[key]
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not ids or not get then return false end
    local name = spellName(ids[1])
    if not name then return false end
    local ok, a = pcall(get, unit, name, unit == "target" and "HARMFUL|PLAYER" or "HELPFUL")
    if not ok or ns.Game.Secret(a) then return false end
    if type(a) ~= "table" then return true end
    local ends, total, stacks = number(told(a.expirationTime)), number(told(a.duration)), number(told(a.applications))
    if not ends then return false end
    return true, ends > 0 and ends - GetTime() or 3600, total, stacks and stacks > 0 and stacks or nil
end
function G.Has(keys)
    local sure = true
    for _, key in ipairs(keys) do
        local known, left = G.Aura(key, "player")
        if left then return true end
        sure = sure and known
    end
    if sure then return false end
    return nil
end

---- The player's own cast and channel, from the events, since the game may hide what it is asked in a fight
local cast, channel
local function busy(b)
    if not b then return nil end
    local left = b.ends - GetTime()
    if left <= 0 then return nil end
    return b.key, left
end
function G.Casting() return busy(cast) end
function G.Channel() return busy(channel) end
-- Lengths of channels for where UnitChannelInfo is hidden
G.CHANNEL = { mindFlay = 3, wrack = 6, arcaneMissiles = 5, rainOfFire = 8, blizzard = 8, volley = 6, hurricane = 10 }

---- Events. The addon registers R.EVENTS on its frame and hands each on; `changed` is what to redraw on.
R.EVENTS = { "PLAYER_SWING", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_COMBAT", "UNIT_AURA", "PLAYER_TARGET_CHANGED", "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_USABLE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "SPELLS_CHANGED",
    "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }

local class
-- Starts the rules for the character's class. Call it at PLAYER_LOGIN.
function G.Start(name)
    class = name
    G.Forget()
    R.LearnNames(spellName)
    if R.Seal then R.Seal.LearnNames(spellName) end
    T.Use(name)
end
-- Every key whose cooldown the class shows or asks for
local function cooldownKeys()
    local def, out = R.CLASSES[class], {}
    if not def then return out end
    for key, t in pairs(def.timers or {}) do if t.cd then out[key] = true end end
    for _, tree in ipairs(def.trees) do
        for _, x in ipairs(tree.cooldowns or {}) do out[(R.Item(x))] = true end
    end
    return out
end
local function readAuras(now)
    local def = R.CLASSES[class]
    if not def or hidden() then return end
    local enemy = G.Enemy()
    for key, t in pairs(def.timers or {}) do
        if (t.dur or t.perPoint) and not t.window then
            local unit = t.on == "target" and "target" or "player"
            if unit == "player" or enemy then T.Aura(key, now, G.Aura(key, unit)) end
        end
    end
end

local points -- combo points seen last, before the finisher spent them
function G.OnEvent(event, a, b, c)
    local def, now = R.CLASSES[class], GetTime()
    if not def then return end
    if event == "PLAYER_SWING" then
        local span, kind = number(told(a)), number(told(b))
        if span and kind then
            if R.Swings then R.Swings.Hit(kind, span, now) end
            T.Swing(kind, now)
            if kind == 0 and class == "PALADIN" and R.Seal then R.Seal.Hit(now) end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a ~= "player" then return end
        local id = number(told(c))
        if not id then return end
        local name = spellName(id)
        if class == "PALADIN" and R.Seal then R.Seal.Cast(id, now, name) end
        local keys = T.Cast(id, now, { name = name, points = points, rank = G.RankOf(id), cut = def.Cut and function(key)
            return def.Cut(key, G)
        end })
        for _, key in ipairs(keys or {}) do
            local t = T.Timer(key)
            if t and t.cd then
                state[key], pending[key] = nil, now + .5
                for other, o in pairs(t.share and def.timers or {}) do
                    if other ~= key and o.share == t.share then state[other] = nil end
                end
            end
            for _, other in ipairs(t and t.resets or {}) do state[other], pending[other] = nil, nil end
        end
        points = number(ask(GetComboPoints, "player", "target")) or points
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if a ~= "player" then return end
        local id = number(told(c))
        local keys = id and R.KeysFor(id, spellName(id))
        local key = keys and keys[1]
        if not key then return end
        if event == "UNIT_SPELLCAST_START" then
            cast = { key = key, ends = now + (G.CastTime(key) or 1.5) }
        else
            local ends
            if UnitChannelInfo then
                local ok, _, _, _, _, stop = pcall(UnitChannelInfo, "player")
                stop = ok and number(told(stop))
                ends = stop and stop / 1000
            end
            channel = { key = key, ends = ends or now + (G.CHANNEL[key] or 3) }
        end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if a == "player" and event ~= "UNIT_SPELLCAST_FAILED" then cast = nil end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if a == "player" then channel = nil end
    elseif event == "UNIT_COMBAT" then
        local action, flag = told(b), told(c)
        if a == "player" and (action == "BLOCK" or flag == "BLOCK" or flag == "BLOCK_REDUCED") then T.Block(now) end
    elseif event == "UNIT_AURA" then
        if a ~= "player" and a ~= "target" then return end
        readAuras(now)
    elseif event == "PLAYER_TARGET_CHANGED" then
        T.Target(ask(UnitGUID, "target"))
        points = number(ask(GetComboPoints, "player", "target"))
        readAuras(now)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        G.ReadCooldowns(cooldownKeys())
    elseif event == "PLAYER_REGEN_ENABLED" then
        T.Prune(now)
        readAuras(now)
    elseif event == "PLAYER_DEAD" then
        T.Dead()
        if R.Seal then R.Seal.Clear() end
        cast, channel = nil, nil
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" then
        G.Forget()
    elseif event == "PLAYER_ENTERING_WORLD" then
        G.Forget()
        readAuras(now)
        G.ReadCooldowns(cooldownKeys())
    end
end
-- Which rank an id is (its place in our list), nil for one the list lacks
function G.RankOf(id)
    local keys = R.KeysOf(id)
    local ids = keys and R.RANKS[keys[1]]
    for i = 1, ids and #ids or 0 do if ids[i] == id then return i end end
end
-- Ask the combo points often enough: on UNIT_POWER_UPDATE too, where the game tells them
function G.NotePoints() points = number(ask(GetComboPoints, "player", "target")) or points end

-- What to show now: tab is the character's main talent tab (1 to 3)
function G.Show(tab)
    local tree = R.Tree(class, tab, G.Form())
    if not tree then return nil end
    return R.Show(tree, R.View(G, GetTime()))
end
