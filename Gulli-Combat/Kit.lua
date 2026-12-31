-- The class rules at work: starts them when something on the screen needs them, hands them the
-- events, and gives what there is to show now (Rules/, taken over from the store both Combat
-- addons share; the class tables are Rules/classes). Nothing of it runs while every frame that
-- reads it is off.

local _, ns = ...
local R = ns.Rules

local USERS = { "cooldowns", "debuffs", "procs", "power", "swing" }

function ns.RulesWanted()
    if ns.paused or not ns.db then return false end
    if ns.db.soundProc or ns.db.soundDrop then return true end
    for _, key in ipairs(USERS) do if ns.Shown(key) then return true end end
    return false
end

local f, on, started, cache, cacheAt
local function heard(_, event, ...)
    R.Game.OnEvent(event, ...)
    cache = nil
    if event == "PLAYER_SWING" then ns.RefreshFrame("swing")
    elseif event == "UPDATE_SHAPESHIFT_FORM" then ns.RefreshFrames() end
end

local function wake()
    if not started then
        started = true
        R.Game.Start(ns.Class())
    end
    if not f then
        f = CreateFrame("Frame")
        f:SetScript("OnEvent", heard)
    end
    for _, e in ipairs(R.EVENTS) do
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
            if e:find("^UNIT_") and f.RegisterUnitEvent then f:RegisterUnitEvent(e, "player", "target") else pcall(f.RegisterEvent, f, e) end
        end
    end
    R.Game.OnEvent("PLAYER_ENTERING_WORLD")
end

-- Starts or stops the rules as the settings ask; a stop forgets what ran, since nothing is heard meanwhile.
function ns.RunRules()
    local want = ns.RulesWanted()
    if want == (on or false) then return end
    on, cache = want, nil
    if want then return wake() end
    if f then f:UnregisterAllEvents() end
    R.Track.Dead()
    R.Seal.Clear()
    R.Swings.Clear()
end

-- The tree of the character: its class, talent tab and form; nil before level 10 or without rules.
function ns.TreeNow()
    local tab = ns.Tree()
    return tab and R.Tree(ns.Class(), tab, R.Game.Form()) or nil
end

-- What there is to show now (R.Show), worked out at most ten times a second however many frames ask.
function ns.ShowNow()
    if not on then return nil end
    local t = ns.Now()
    if not cache or t - cacheAt >= 0.1 or t < cacheAt then
        cache, cacheAt = R.Game.Show(ns.Tree()) or false, t
    end
    return cache or nil
end

-- Every tree of the talent tab: one, and for a druid's Feral the cat and the bear. What the game
-- draws is made for all of them before a fight, since the form may change in one.
function ns.TabTrees()
    local out, tab, class = {}, ns.Tree(), R.CLASSES[ns.Class() or ""]
    for _, tree in ipairs(class and tab and class.trees or {}) do
        if tree.tab == tab then out[#out + 1] = tree end
    end
    return out
end

-- A row of a tree's list the character has: known, with its talent, not switched off. What the game
-- does not tell counts as there.
local G = R.Game
local function has(x)
    local key, o = R.Item(x)
    if not R.RANKS[o.buff or key] then return false end
    if o.pref and G.Pref(o.pref) == false then return false end
    if o.talent and G.Talent(o.talent) == 0 then return false end
    if o.known == false then return true end
    return G.Known(o.known or o.shows or key) ~= false
end
-- The rows of one list of a tree (the one of the moment when left out) that the character has, at
-- most `max`: the cells of a frame.
function ns.RowsOf(list, max, tree)
    tree = tree or ns.TreeNow()
    local out = {}
    for _, x in ipairs(tree and tree[list] or {}) do
        if #out < max and has(x) then out[#out + 1] = x end
    end
    return out
end

function ns.KeyIcon(key)
    local ids = R.RANKS[key]
    return ids and ns.SpellIconOf(G.Rank(key) or ids[1]) or nil
end

