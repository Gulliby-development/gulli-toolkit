-- Rules.lua: turns a class table and an adapter into what there is to show now. Plain Lua: no game call, no frame.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local T = R.Track
R.LOW = 3 -- a timer under this many seconds is "low"

-- The view the class rules read. `game` is the adapter (Game.lua, or an addon's own); every answer may be nil,
-- which means "the game does not tell", and never counts as a no.
function R.View(game, now)
    local s = { now = now, game = game }
    local function ask(name, ...)
        local f = game[name]
        if f then return f(...) end
        return nil
    end
    s.enemy = ask("Enemy")          -- true, false (no enemy targeted) or nil
    s.moving = ask("Moving") and true or false
    s.form = ask("Form")            -- GetShapeshiftFormID
    s.enemies = ask("Enemies") or 1 -- how many enemies are near (1 when nobody counts)
    s.kind = ask("TargetType")      -- creature type id of the target
    s.combat = ask("Combat") and true or false
    s.channel, s.channelLeft = ask("Channel") -- key of the player's own channel and the seconds left
    s.casting, s.castLeft = ask("Casting")    -- key of the player's own cast and the seconds left
    function s.Known(key) return ask("Known", key) end
    function s.Talent(key) return ask("Talent", key) or 0 end
    function s.Set(name) return ask("Set", name) or 0 end
    function s.Pref(name) return ask("Pref", name) end -- a choice of the player's, nil for the default
    -- usable, and whether only the power is missing
    function s.Usable(key) return ask("Usable", key) end
    function s.InRange(key) return ask("InRange", key) end
    function s.CastTime(key, fallback) return ask("CastTime", key) or fallback end
    function s.Left(key) local left = T.Left(key, now) return left end
    function s.Stacks(key) return T.Stacks(key, now) end
    function s.Up(key) return T.Left(key, now) > 0 end
    -- Seconds since the player's own last cast of it
    function s.Since(key) local at = T.Last(key) return at and now - at or math.huge end
    -- Off cooldown: the game's word (not the global cooldown), else our own clock
    function s.Ready(key)
        local cooling = ask("Cooling", key)
        if cooling ~= nil then return not cooling end
        return T.Cooling(key, now) <= 0
    end
    function s.CdLeft(key) return T.Cooling(key, now) end
    -- Known, off cooldown and not refused by the game
    function s.Castable(key)
        if s.Known(key) == false then return false end
        return s.Usable(key) ~= false and s.Ready(key)
    end
    -- The same for a spell that needs the target
    function s.Hits(key) return s.enemy ~= false and s.InRange(key) ~= false and s.Castable(key) end
    return s
end

-- How many of a list fit the block: the first ones the character has win.
R.MAX = { cooldowns = 3, dots = 2 }

local function item(x) if type(x) == "table" then return x.key, x end return x, {} end
local function fits(s, key, x)
    if x.pref and s.Pref(x.pref) == false then return false end
    if x.talent and s.Talent(x.talent) == 0 then return false end
    if x.known ~= false and s.Known(x.known or key) == false then return false end
    return true
end
R.Item = item

-- What to show for one tree now:
--  next, why, hold       the key to press (or nil), a word for the reason, and whether it is only waited for
--  cooldowns             { key, lit }: drawn by the game, lit = to be pressed now
--  dots                  { key, state = "up"|"low"|"missing"|"game", left, total, stacks }: on the target
--  buffs                 the same for the player; "game" = only the game's own aura container can draw it
--  procs                 { buff, atleast, shows }: an icon `shows` the container shows while `buff` is up
--  lit                   { key }: reactive spells the game says can be used now
--  missing               { key }: long buffs that are not up (told only where they can be told)
--  gates                 { key, power, below|above }: icons that a curve over the hidden power shows or hides
function R.Show(tree, s)
    local out = { tree = tree, cooldowns = {}, dots = {}, buffs = {}, procs = {}, lit = {}, missing = {}, gates = {} }
    if tree.Next then
        local key, why, hold = tree.Next(s)
        out.next, out.why, out.hold = key, why, hold and true or false
    end
    for _, x in ipairs(tree.cooldowns or {}) do
        local key, o = item(x)
        if #out.cooldowns < R.MAX.cooldowns and fits(s, key, o) then
            local lit
            if o.lit then lit = o.lit(s) else lit = s.Castable(key) and (o.self or s.enemy ~= false) end
            table.insert(out.cooldowns, { key = key, lit = lit and true or false })
        end
    end
    local function timers(list, to, target)
        local used = 0
        for _, x in ipairs(list or {}) do
            local key, o = item(x)
            if target and used >= R.MAX.dots then break end
            if fits(s, key, o) and not (o.when and not o.when(s)) then
                used = used + 1
                local row = { key = key, everyone = o.everyone }
                if o.game then
                    row.state = "game"
                else
                    local left, total = T.Left(key, s.now)
                    if left > 0 then
                        row.state = left <= (o.low or R.LOW) and "low" or "up"
                        row.left, row.total, row.stacks = left, total, T.Stacks(key, s.now)
                    elseif (not target or (s.enemy ~= false and s.combat)) and not (o.alt and s.Up(o.alt)) then
                        row.state = "missing"
                    end
                end
                if row.state and not (row.state == "missing" and o.quiet) then table.insert(to, row) end
            end
        end
    end
    timers(tree.dots, out.dots, true)
    timers(tree.buffs, out.buffs, false)
    for _, x in ipairs(tree.procs or {}) do
        if fits(s, x.shows, x) and not (x.hide and x.hide(s)) then
            table.insert(out.procs, { buff = x.buff, atleast = x.atleast or 1, shows = x.shows })
        end
    end
    for _, x in ipairs(tree.lit or {}) do
        local key, o = item(x)
        local on
        if o.when then on = o.when(s) else on = s.Usable(key) == true and s.Hits(key) end
        if on and fits(s, key, o) then table.insert(out.lit, { key = key }) end
    end
    for _, x in ipairs(tree.missing or {}) do
        local key, o = item(x)
        if fits(s, key, o) then
            local up
            if o.up then up = o.up(s) else up = s.game.Has and s.game.Has(o.any or { key }) end
            if up == false and not (o.when and not o.when(s)) then table.insert(out.missing, { key = key }) end
        end
    end
    for _, x in ipairs(tree.gates or {}) do
        if fits(s, x.key, x) and not (x.when and not x.when(s)) and (x.free or s.Castable(x.key)) then
            table.insert(out.gates, { key = x.key, power = x.power, above = x.above, below = x.below })
        end
    end
    return out
end

-- The tree of a class by its talent tab and the form the character is in
function R.Tree(class, tab, form)
    local def = R.CLASSES[class]
    if not def then return nil end
    local pick
    for _, tree in ipairs(def.trees) do
        if tree.form and form and tree.form[form] then return tree end
        -- Two trees of one tab (cat and bear): out of both forms the first one
        if tree.tab == tab then pick = pick or tree end
    end
    return pick
end

-- The points of a step curve that shows an icon only below or above a share of the power without reading it:
-- { { share, alpha }, ... } for C_CurveUtil.CreateCurve (Game.lua makes the curve).
function R.CurvePoints(below, above)
    local cap = below or above
    local low, high = below and 1 or 0, below and 0 or 1
    return { { 0, low }, { cap, low }, { math.min(1, cap + .001), high }, { 1, high } }
end
