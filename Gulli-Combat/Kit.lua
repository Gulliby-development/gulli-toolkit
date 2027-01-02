-- The class rules at work: starts them when something on the screen needs them, hands them the
-- events, and gives what there is to show now (Rules/, taken over from the store both Combat
-- addons share; the class tables are Rules/classes). Nothing of it runs while every frame that
-- reads it is off.

local _, ns = ...
local R = ns.Rules

local USERS = { "next", "cooldowns", "debuffs", "procs", "power", "swing" }

function ns.RulesWanted()
    if ns.paused or not ns.db then return false end
    if ns.db.soundProc ~= "" or ns.db.soundDrop ~= "" or ns.db.soundTank ~= "" or ns.Shown("range") or ns.Shown("cards") then return true end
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
        local tree = ns.TreeNow()
        cache, cacheAt = tree and R.Show(ns.Chosen(tree), R.View(R.Game, GetTime())) or false, t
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

-- What the player chose ------------------------------------------------------------------------------

-- An ability the player does not want to see in a frame: db.off["<frame>.<key>"]. What a fight shows
-- holds the game's containers, so a change counts once the fight is over (`off` is what counts now).
local FRAME_OF = { cooldowns = "cooldowns", dots = "debuffs", buffs = "debuffs", procs = "procs", lit = "procs", gates = "procs" }
local off, chosen = {}, {}
local function offKey(list, x)
    local key, o = R.Item(x)
    return FRAME_OF[list] and FRAME_OF[list] .. "." .. tostring(o.shows or key)
end
local function isOff(list, x)
    local k = offKey(list, x)
    return k ~= nil and off[k] == true
end
function ns.ApplyOff()
    off, chosen, cache = {}, {}, nil
    for k in pairs(ns.db.off) do off[k] = true end
end
function ns.OffChanged()
    ns.Skin.AfterCombat("combat-off", function()
        ns.ApplyOff()
        ns.Relay()
    end)
end
function ns.SetOff(k, on)
    ns.db.off[k] = on and true or nil
    ns.OffChanged()
    if ns.Refresh then ns.Refresh() end
end
ns.onStart[#ns.onStart + 1] = function() ns.ApplyOff() end

-- The tree without what the player took out, so the next one of a list gets the room. The advice
-- (Next) stays whole.
function ns.Chosen(tree)
    if next(off) == nil then return tree end
    if not chosen[tree] then
        local t = {}
        for k, v in pairs(tree) do t[k] = v end
        for list in pairs(FRAME_OF) do
            if tree[list] then
                t[list] = {}
                for _, x in ipairs(tree[list]) do if not isOff(list, x) then table.insert(t[list], x) end end
            end
        end
        chosen[tree] = t
    end
    return chosen[tree]
end

-- What a class rule asks the player: the setting `key`, for this class and talent tab. `spell` names
-- it: the label is the text CH_<KEY> with that spell's name.
ns.CHOICES = {
    { key = "sealCopies", class = "PALADIN", tab = 3, spell = "judgement", step = 1, talent = "unsealedWrath" },
    { key = "wrathNeed", class = "MAGE", tab = 1, spell = "arcaneWrath", step = 1 },
    { key = "furyFirst", class = "WARRIOR", tab = 2, values = { "ww", "bt" }, names = { ww = "whirlwind", bt = "bloodthirst" } },
    { key = "fireFill", class = "WARLOCK", tab = 3, spell = "incinerate" },
    { key = "weaveWindow", class = "HUNTER", spell = "aimedShot", step = 0.1 },
}
function ns.ChoicesNow()
    local out = {}
    for _, c in ipairs(ns.CHOICES) do
        if c.class == ns.Class() and (c.tab == nil or c.tab == ns.Tree()) then out[#out + 1] = c end
    end
    return out
end
-- The rules ask by name (s.Pref).
function ns.FillPrefs()
    for _, c in ipairs(ns.CHOICES) do R.Game.pref[c.key] = ns.db[c.key] end
    cache = nil
end

-- A row of a tree's list the character has: known, with its talent. What the game does not tell
-- counts as there.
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
-- most `max`: the cells of a frame. The ones the player took out are left out, but for `all`.
function ns.RowsOf(list, max, tree, all)
    tree = tree or ns.TreeNow()
    local out = {}
    for _, x in ipairs(tree and tree[list] or {}) do
        if #out < max and has(x) and (all or not isOff(list, x)) then out[#out + 1] = x end
    end
    return out
end

-- The abilities a frame can show now, for the window: { off = key of db.off, key }, each once.
function ns.Abilities(frame)
    local out, seen = {}, {}
    for _, tree in ipairs(ns.TabTrees()) do
        for _, list in ipairs({ "cooldowns", "dots", "buffs", "procs", "lit", "gates" }) do
            for _, x in ipairs(FRAME_OF[list] == frame and ns.RowsOf(list, 99, tree, true) or {}) do
                local k = offKey(list, x)
                local key, o = R.Item(x)
                if not seen[k] then
                    seen[k] = true
                    out[#out + 1] = { off = k, key = o.shows or key }
                end
            end
        end
    end
    return out
end
function ns.KeyName(key)
    local ids = R.RANKS[key]
    return ids and ns.SpellNameOf(G.Rank(key) or ids[1]) or nil
end

function ns.KeyIcon(key)
    local ids = R.RANKS[key]
    return ids and ns.SpellIconOf(G.Rank(key) or ids[1]) or nil
end

