-- Hide quest tracker: the game's quest tracker goes away always, or only in the places the
-- player picked (dungeons and raids, battlegrounds, a fight, while a guide leads: ours or a guide
-- addon's, ns.GUIDE_ADDONS). The
-- tracker holds secure item buttons, so in a fight it only fades; it hides after the fight.

local _, ns = ...

local frame, ticker, get, hooked
local hidden = false
local alphaWas   -- the alpha the tracker had before we hid it

local function tracker()
    return rawget(_G, "ObjectiveTrackerFrame") or rawget(_G, "QuestWatchFrame") or rawget(_G, "WatchFrame")
end

local combat = ns.Game.InCombat

-- Whether the tracker goes away now, from the settings and what the game says.
function ns.TrackerHidden(g, state)
    if g("where") == "always" then return true end
    if state.instance == "party" or state.instance == "raid" then
        if g("dungeon") then return true end
    end
    if (state.instance == "pvp" or state.instance == "arena") and g("pvp") then return true end
    if state.combat and g("combat") then return true end
    if state.guide and g("guide") then return true end
    return false
end

local function shown(f)
    return type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() and true or false
end

local function global(name) return rawget(_G, name) end

-- Who leads a guide now, each read only through the addon's own fields and asked in a pcall:
-- an addon that changes its insides only drops out of this list. A new guide addon is a row here,
-- with a case in the toolkit test.
ns.GUIDE_ADDONS = {
    -- Our own guides (Worth It, Dungeon Journal's Lead me, Craftsman's Writ, Legacy's explore).
    { key = "Gulli", leads = function()
        local hud = global("GulliHUD")
        return type(hud) == "table" and rawget(hud, "guide") ~= nil
    end },
    -- QuestonForever: its guide broker names the guide that leads (its Chronicle, Polestar, Zygor,
    -- RestedXP), nil while the player picked none.
    { key = "Queston", leads = function()
        local q = global("QuestonForever")
        local broker = type(q) == "table" and rawget(q, "GuideBroker")
        if type(broker) ~= "table" or type(broker.Owner) ~= "function" then return false end
        return broker:Owner() ~= nil
    end },
    -- Polestar: a guide with a step left, unless Polestar paused itself.
    { key = "Polestar", leads = function()
        local p = global("Polestar")
        if type(p) ~= "table" then return false end
        local paused = rawget(p, "Paused")
        if type(paused) == "function" and paused() then return false end
        local engine = rawget(p, "Engine")
        if type(engine) ~= "table" or type(engine.GetGuide) ~= "function" then return false end
        if not engine.GetGuide() then return false end
        if type(engine.GetStepIndex) == "function" then return engine.GetStepIndex() ~= nil end
        return true
    end },
    -- RestedXP: a guide loaded and its window not hidden in its settings.
    { key = "RestedXP", leads = function()
        local rxp = global("RXP")
        if type(rxp) ~= "table" or type(rawget(rxp, "currentGuide")) ~= "table" then return false end
        local settings = rawget(rxp, "settings")
        local profile = type(settings) == "table" and settings.profile
        return not (type(profile) == "table" and profile.hideGuideWindow == true)
    end },
    -- Guidelime: its guide window shows a guide.
    { key = "Guidelime", leads = function()
        local data = global("GuidelimeDataChar")
        return type(data) == "table" and data.currentGuide ~= nil and shown(global("GuidelimeWindow"))
    end },
    -- Zygor: a guide loaded, its window shown when it has one.
    { key = "Zygor", leads = function()
        local z = global("ZygorGuidesViewer") or global("ZGV")
        if type(z) ~= "table" or rawget(z, "CurrentGuide") == nil then return false end
        local f = rawget(z, "Frame")
        return f == nil or shown(f)
    end },
    -- WoW-Pro: a guide loaded in its shown window.
    { key = "WoWPro", leads = function()
        local w = global("WoWPro")
        return type(w) == "table" and rawget(w, "GuideLoaded") == true and shown(rawget(w, "MainFrame"))
    end },
}

-- The key of the first guide that leads now, else nil.
function ns.GuideLeads()
    for _, g in ipairs(ns.GUIDE_ADDONS) do
        local ok, on = pcall(g.leads)
        if ok and on then return g.key end
    end
    return nil
end

local function state()
    local kind
    if IsInInstance then kind = select(2, IsInInstance()) end
    return {
        instance = kind,
        combat = (UnitAffectingCombat and UnitAffectingCombat("player")) or combat(),
        guide = ns.GuideLeads() ~= nil,
    }
end

local function apply()
    local f = tracker()
    if not f then return end
    local want = get ~= nil and ns.TrackerHidden(get, state())
    if want then
        if not hidden then alphaWas = f:GetAlpha() end
        f:SetAlpha(0)
        if not combat() and f:IsShown() then f:Hide() end
    elseif hidden then
        -- Only what we hid comes back; the game may hide its tracker for its own reasons.
        f:SetAlpha(alphaWas or 1)
        if combat() then return end   -- shown again after the fight
        if not f:IsShown() then f:Show() end
    end
    hidden = want
end
ns.ApplyTracker = apply

local function hook()
    local f = tracker()
    if hooked or not f then return end
    hooked = true
    -- The game shows the tracker again on its own updates.
    f:HookScript("OnShow", function(self)
        if get and ns.TrackerHidden(get, state()) then
            hidden = true   -- ours now, so switching the tweak off shows it again
            self:SetAlpha(0)
            if not combat() then self:Hide() end
        end
    end)
end

ns.AddTweak({
    key = "hideTracker", group = "quests", icon = "Interface\\Icons\\Ability_Vanish",
    defaults = { where = "places", dungeon = true, pvp = true, combat = false, guide = true },
    panel = {
        { kind = "choice", key = "where", label = ns.L.TWP_TRACK_WHEN,
          values = { { "places", ns.L.TWP_TRACK_PLACES }, { "always", ns.L.TWP_TRACK_ALWAYS } } },
        { kind = "switch", key = "dungeon", label = ns.L.TWP_TRACK_DUNGEON, when = function(g) return g("where") ~= "always" end },
        { kind = "switch", key = "pvp", label = ns.L.TWP_TRACK_PVP, when = function(g) return g("where") ~= "always" end },
        { kind = "switch", key = "combat", label = ns.L.TWP_TRACK_COMBAT, when = function(g) return g("where") ~= "always" end },
        { kind = "switch", key = "guide", label = ns.L.TWP_TRACK_GUIDE, tip = ns.L.TWP_TRACK_GUIDE_T, when = function(g) return g("where") ~= "always" end },
    },
    enable = function(g)
        get = g
        hook()
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", apply)
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
        frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        -- A guide starts and stops without an event.
        if C_Timer and C_Timer.NewTicker and not ticker then ticker = C_Timer.NewTicker(1, apply) end
        apply()
    end,
    disable = function()
        if frame then frame:UnregisterAllEvents() end
        if ticker then ticker:Cancel(); ticker = nil end
        get = nil
        apply()
    end,
    changed = function(_, _, g) get = g; apply() end,
})
