-- Game settings (CVars) that tweaks change: each change keeps the player's own value in
-- GulliToolkitDB.tweakCVars, so switching the tweak off, or a later login after a crash, puts it
-- back. A setting the client lacks is never touched.

local _, ns = ...

local function store()
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.tweakCVars) ~= "table" then GulliToolkitDB.tweakCVars = {} end
    return GulliToolkitDB.tweakCVars
end

local function api()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    return get, set
end

-- Whether the client has this setting. The tweak files ask at load, before the skin is there,
-- so this reads the game itself; the changes go through the skin's S.CVar.
function ns.HasCVar(name)
    if C_CVar and C_CVar.GetCVarInfo then
        local ok, value = pcall(C_CVar.GetCVarInfo, name)
        return ok and value ~= nil
    end
    local get = api()
    if not get then return false end
    local ok, value = pcall(get, name)
    return ok and value ~= nil
end

function ns.GetCVarValue(name)
    local get = api()
    if not get or not ns.HasCVar(name) then return nil end
    local ok, value = pcall(get, name)
    if ok then return value end
end

-- Sets a CVar for a tweak (owner: its key), keeping the player's value the first time; a change
-- the game refuses in a fight is tried again after it.
function ns.TweakCVar(owner, name, value)
    return (ns.Skin.CVar(owner, name, value, store()))
end

-- Gives the player's value back, unless the player changed the setting since.
function ns.TweakCVarRestore(name)
    ns.Skin.CVarRestoreOne(name, store())
end

-- Every setting a tweak (owner) changed goes back.
function ns.TweakCVarsRestore(owner)
    ns.Skin.CVarRestore(owner, store())
end

-- After the tweaks started: a setting whose tweak no longer runs (switched off before a crash)
-- goes back.
function ns.TweakCVarsCleanup()
    for name, s in pairs(store()) do
        local t = type(s) == "table" and ns.Tweak and ns.Tweak(s.owner)
        if type(s) ~= "table" then store()[name] = nil   -- a broken save
        elseif not (t and t.running) then ns.TweakCVarRestore(name) end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(self, event)
    if event ~= "PLAYER_ENTERING_WORLD" then return end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    ns.TweakCVarsCleanup()
end)
