-- Combat log by itself: starts the game's combat log (what /combatlog does) when the player
-- comes into a raid (and a dungeon, by its own switch) and stops it when they leave. Only a log
-- it started is stopped; one the player started by hand stays, and one the player stopped by hand
-- inside stays off until they leave. Whose word counts is kept in GulliToolkitDB.combatLogMark
-- ("ours" or "stopped"), since the log goes on over a /reload.
--
-- The game takes at most five LoggingCombat calls in ten seconds from all addons together and
-- answers nil to the rest, so a refused call is tried again a little later.
--
-- Without the game's Advanced Combat Logging the log is of little use: a notice says so when the
-- tweak is switched on, and once until a /reload when a raid finds it off.

local _, ns = ...

local KEY = "combatLog"
local CL = {}
ns.CombatLog = CL
CL.CVAR = "advancedCombatLogging"
CL.WAIT = 2       -- seconds after a loading screen before a look
CL.RETRY = 11     -- seconds after a refused call; the game counts calls over ten
CL.TRIES = 6
CL.EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_UNGHOST", "CVAR_UPDATE" }
local ICON = "Interface\\Icons\\INV_Misc_Note_05"

local frame, hooked, card
local state = { seq = 0, tries = 0, told = false, restart = false, own = false }
CL.state = state

local function marked(m) return type(GulliToolkitDB) == "table" and GulliToolkitDB.combatLogMark == m end
local function mark(m) if type(GulliToolkitDB) == "table" then GulliToolkitDB.combatLogMark = m end end

-- Is the log running: true, false or nil when the game does not say.
function CL.Logging()
    if C_ChatInfo and C_ChatInfo.IsLoggingCombat then
        local ok, on = pcall(C_ChatInfo.IsLoggingCombat)
        if ok and type(on) == "boolean" then return on end
    end
    local on = LoggingCombat and LoggingCombat()
    if type(on) == "boolean" then return on end
end

-- Does the place ask for a log: a raid or a dungeon whose switch is on.
function CL.Wanted()
    if not ns.TweakOn(KEY) or not IsInInstance then return false end
    local inside, kind = IsInInstance()
    if not inside then return false end
    return (kind == "raid" and ns.TweakGet(KEY, "raid") == true)
        or (kind == "party" and ns.TweakGet(KEY, "dungeon") == true)
end

-- A ghost outside runs back to its raid: the log goes on, so a wipe does not cut it in two.
local function runningBack()
    if not ns.TweakOn(KEY) or (IsInInstance and IsInInstance()) then return false end
    return UnitIsGhost ~= nil and UnitIsGhost("player") == true
end

-- True when Advanced Combat Logging is off; false also on a client without the setting.
function CL.AdvancedOff()
    local v = ns.GetCVarValue(CL.CVAR)
    return v ~= nil and v ~= "1"
end

-- Where the setting is, in the game's own words.
function CL.WhereText()
    return ns.L.TWP_CLOG_WHERE:format(NETWORK_LABEL or "Network", ADVANCED_COMBAT_LOGGING or "Advanced Combat Logging")
end

function CL.Warn()
    if not CL.AdvancedOff() then return false end
    state.told = true
    card = ns.Skin.Toast({ key = KEY, icon = ICON, kind = "warn", title = ns.L.TWP_CLOG_OFF, text = CL.WhereText(),
        seconds = 30, buttons = { { text = ns.L.TWP_CLOG_ON, primary = true, onClick = function()
            if not ns.TweakOn(KEY) then return end
            ns.TweakCVar(KEY, CL.CVAR, "1")
            if ns.Refresh then ns.Refresh() end
        end } } })
    return true
end

local function later(seconds)
    state.seq = state.seq + 1
    local seq = state.seq
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(seconds, function() if seq == state.seq then CL.Check() end end)
end

local function retry()
    if state.tries >= CL.TRIES then return end
    state.tries = state.tries + 1
    later(CL.RETRY)
end

-- Starts or stops the log and says so with the game's own line. False when the game refused.
local function switch(on)
    state.own = true
    local ok, now = pcall(LoggingCombat, on)
    state.own = false
    if not ok or now ~= on then retry() return false end
    mark(on and "ours" or nil)
    state.tries = 0
    local line = on and COMBATLOGENABLED or COMBATLOGDISABLED
    if line and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line, 1, 0.82, 0) end
    return true
end

-- Someone else's call (/combatlog, another addon): from then on the log is theirs. A call the
-- game refused changed nothing.
function CL.OnOther(on)
    if state.own or type(on) ~= "boolean" or not ns.TweakOn(KEY) then return end
    if C_ChatInfo and C_ChatInfo.IsLoggingCombat and CL.Logging() ~= on then return end
    mark(not on and CL.Wanted() and "stopped" or nil)
end

-- Brings the log in line with the place the player is in.
function CL.Check()
    if not LoggingCombat then return end
    local want = CL.Wanted()
    if not want then
        if runningBack() then return end
        if marked("stopped") then mark(nil) end
        if not marked("ours") then return end
    elseif marked("stopped") then
        return
    end
    if want and not state.told then CL.Warn() end
    local on = CL.Logging()
    if on == nil then retry() return end
    -- The log notes Advanced Combat Logging in its first line, so ours starts anew with it.
    if want and on and state.restart and marked("ours") then
        if not switch(false) then return end
        on = false
    end
    state.restart = false
    if on ~= want then switch(want)
    elseif not want then mark(nil) end
end

function CL.OnEvent(_, event, name, value)
    if event == "CVAR_UPDATE" then
        if name ~= CL.CVAR then return end
        if ns.Refresh then ns.Refresh() end
        if tostring(value) == "1" and marked("ours") then
            state.restart, state.tries = true, 0
            CL.Check()
        end
        return
    end
    -- A real login: a mark of the last visit counts only while its log still runs.
    if event == "PLAYER_ENTERING_WORLD" and name == true and CL.Logging() == false then mark(nil) end
    state.tries = 0
    later(CL.WAIT)
end

ns.AddTweak({
    key = KEY, group = "combat", icon = ICON,
    defaults = { raid = true, dungeon = false },
    panel = {
        { kind = "switch", key = "raid", label = ns.L.TWP_CLOG_RAID },
        { kind = "switch", key = "dungeon", label = ns.L.TWP_CLOG_DUNGEON },
        { kind = "head", label = ns.L.TWP_CLOG_OFF .. ". " .. CL.WhereText(), when = function() return CL.AdvancedOff() end },
    },
    enable = function()
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", CL.OnEvent)
        for _, e in ipairs(CL.EVENTS) do ns.TweakListen(frame, e) end
        if not hooked and hooksecurefunc and LoggingCombat then
            hooked = true
            hooksecurefunc("LoggingCombat", function(on) CL.OnOther(on) end)
        end
        state.tries = 0
        -- At login the place is known only after the loading screen.
        if ns.tweaksStarting then return end
        if marked("stopped") then mark(nil) end
        CL.Warn()
        CL.Check()
    end,
    disable = function()
        if frame then frame:UnregisterAllEvents() end
        state.tries, state.seq, state.told = 0, state.seq + 1, false
        if card and card.Dismiss then card:Dismiss() end
        card = nil
        CL.Check()   -- the tweak is off, so this stops our log
        ns.TweakCVarsRestore(KEY)
    end,
    changed = function()
        state.tries = 0
        if marked("stopped") then mark(nil) end   -- the player asks for the log again
        CL.Check()
    end,
})

-- A stop the game refused just before a /reload: the tweak is off, but our log still runs.
local cleanup = CreateFrame("Frame")
cleanup:RegisterEvent("PLAYER_ENTERING_WORLD")
cleanup:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if not ns.TweakOn(KEY) and (marked("ours") or marked("stopped")) then CL.Check() end
end)
