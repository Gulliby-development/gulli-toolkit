-- A fake WoW client for the Gulli-InstanceLimit tests: the shared basics plus where the player is.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetStringWidth" or k == "GetValue" then return function() return 0 end end
        if k == "IsShown" then return function() return rawget(t, "_shown") == true end end
        if k == "Show" then return function() rawset(t, "_shown", true) end end
        if k == "Hide" then return function() rawset(t, "_shown", false) end end
        if k == "SetShown" then return function(_, v) rawset(t, "_shown", v and true or false) end end
        if k == "IsEnabled" then return function() return rawget(t, "_enabled") ~= false end end
        if k == "SetEnabled" then return function(_, v) rawset(t, "_enabled", v and true or false) end end
        if k == "GetText" then return function() return rawget(t, "_text") end end
        if k == "SetText" then return function(_, v) rawset(t, "_text", v) end end
        if k == "GetNumber" then return function() return tonumber(rawget(t, "_text")) or 0 end end
        if k == "SetScript" then return function(_, n, f) rawset(t, "_" .. n, f) end end
        if k == "HookScript" then return function(_, n, f) rawset(t, "_" .. n, f) end end
        if k == "GetScript" then return function(_, n) return rawget(t, "_" .. n) end end
        if k == "RegisterEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
        if k == "UnregisterEvent" then return function(_, e) rawget(t, "_events")[e] = nil end end
        return function() return stub() end
    end })
end
W.stub = stub

-- The globals every Gulli module uses. spec: locale, level, class, now, combat.
function W.Base(spec)
    W.frames, W.printed, W.timers, W.sent = {}, {}, {}, {}
    W.now = spec.now or 100000
    W.combat = spec.combat or false
    W.level = spec.level or 60
    GetLocale = function() return spec.locale or "enUS" end
    -- spec.surname: WoW Forever's second value of UnitName; spec.guid: the character's own GUID
    UnitName = function(u) if u == "player" then return spec.name or "Tester", spec.surname end end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    UnitClass = function() return "Priest", spec.class or "PRIEST" end
    UnitLevel = function(u) if u == "player" then return W.level end return 60 end
    UnitRace = function() return "Human", spec.race or "Human" end
    UnitFactionGroup = function() return spec.faction or "Alliance" end
    GetRealmName = function() return "Realm" end
    InCombatLockdown = function() return W.combat end
    time = function() return W.now end
    GetTime = function() return W.now end
    SlashCmdList = {}
    CreateFrame = function()
        local f = stub()
        rawset(f, "_events", {})
        W.frames[#W.frames + 1] = f
        return f
    end
    UIParent, GameTooltip, UISpecialFrames = stub(), stub(), {}
    tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
    strtrim = function(s) return (s or ""):match("^%s*(.-)%s*$") end
    C_Timer = { After = function(_, fn) W.timers[#W.timers + 1] = fn end,
                NewTicker = function(_, fn) W.timers[#W.timers + 1] = fn; return stub() end }
    hooksecurefunc = function() end
    PlaySound = function() end
    SOUNDKIT = {}
    RAID_CLASS_COLORS = nil
    issecretvalue = nil
    ChatFrame_OpenChat = function() end
    print = function(...) W.printed[#W.printed + 1] = table.concat({ ... }, " ") end
    GulliToolkit = nil
end

-- Runs the addon files in TOC order with one shared addon table, then ADDON_LOADED.
function W.Load(addon, files)
    local ns = {}
    -- the game layer loads first, as in every TOC
    if files[1] ~= "Game.lua" and io.open(addon .. "/Game.lua") then
        assert(loadfile(addon .. "/Game.lua"))(addon, ns)
    end
    for _, f in ipairs(files) do
        assert(loadfile(addon .. "/" .. f))(addon, ns)
    end
    W.Fire("ADDON_LOADED", addon)
    return ns
end

-- Sends an event to every frame that registered it (ADDON_LOADED always).
function W.Fire(event, ...)
    for _, f in ipairs(W.frames) do
        local on = rawget(f, "_OnEvent")
        if on and (event == "ADDON_LOADED" or rawget(f, "_events")[event]) then on(f, event, ...) end
    end
end

function W.RunTimers()
    local t = W.timers
    W.timers = {}
    for _, fn in ipairs(t) do fn() end
end

-- Every language has every English key, with the same placeholders, and no extra key.
function W.CheckLocales(ns)
    for _, tag in ipairs(ns.TAGS) do
        local t = ns.T[tag]
        assert(t, "no table for " .. tag)
        for key, text in pairs(ns.T.en) do
            assert(t[key], tag .. " misses " .. key)
            for _, p in ipairs({ "%%d", "%%s" }) do
                local _, a = text:gsub(p, "")
                local _, b = t[key]:gsub(p, "")
                assert(a == b, tag .. "." .. key .. " placeholders differ")
            end
        end
        for key in pairs(t) do assert(ns.T.en[key], tag .. " has an extra key " .. key) end
    end
end

-- A tiny test runner: W.test(name, fn), W.eq(a, b, what), W.finish().
local failed, count = 0, 0
function W.test(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if ok then io.write("ok   ", name, "\n")
    else failed = failed + 1; io.write("FAIL ", name, "\n     ", tostring(err), "\n") end
end
function W.eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
function W.finish()
    io.write(string.format("%d/%d passed\n", count - failed, count))
    os.exit(failed == 0 and 0 or 1)
end

-- W.where = { name, kind, mapID } is where the player is; W.group, W.leader.
function Fake(spec)
    W.Base(spec)
    W.where = { "Elwynn Forest", "none", 0 }
    W.group, W.leader, W.resets, W.finder = false, false, 0, false
    IsInInstance = function() return W.where[2] ~= "none", W.where[2] end
    GetInstanceInfo = function() return W.where[1], W.where[2], 0, "", 5, 0, false, W.where[3] end
    LE_PARTY_CATEGORY_INSTANCE = 2
    IsInGroup = function(kind) if kind == 2 then return W.finder or false end return W.group end
    UnitIsGroupLeader = function() return W.leader end
    ResetInstances = function() W.resets = W.resets + 1 end
    INSTANCE_RESET_SUCCESS = "%s has been reset."
    TRANSFER_ABORT_TOO_MANY_INSTANCES = "You have entered too many instances recently."
    W.said, W.addon, W.members = {}, {}, {}
    W.xp, W.xpMax, W.money = 0, 1000, 0
    UnitXP = function() return W.xp end
    UnitXPMax = function() return W.xpMax end
    GetMoney = function() return W.money end
    IsInRaid = function() return false end
    GetNumGroupMembers = function() return W.group and #W.members + 1 or 0 end
    UnitExists = function(u) local i = tonumber(u:match("%d+")); return i ~= nil and W.members[i] ~= nil end
    UnitIsUnit = function() return false end
    UnitIsConnected = function() return true end
    UnitPosition = function(u)
        local m = W.members[tonumber(u:match("%d+"))]
        if m and m[2] then return nil end
        return 0, 0, 0, 0
    end
    UnitName = function(u)
        if u == "player" then return spec.name or "Tester", spec.surname end
        local m = W.members[tonumber((u or ""):match("%d+") or 0)]
        -- "Bullet Storm" is a first name and a surname, as WoW Forever gives them
        if not m or type(m[1]) ~= "string" then return m and m[1] end
        local first, surname = m[1]:match("^(%S+) (.+)$")
        return first or m[1], surname
    end
    strsplit = function(sep, s)
        local out = {}
        for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
        return unpack(out)
    end
    SendChatMessage = function(msg, kind) W.said[#W.said + 1] = kind .. ":" .. msg end
    C_ChatInfo = { RegisterAddonMessagePrefix = function() end,
                   SendAddonMessage = function(_, text, kind) W.addon[#W.addon + 1] = kind .. ":" .. text end }
    W.guids = {}
    UnitGUID = function(u) return u == "player" and spec.guid or W.guids[u] end
    GulliInstanceLimitDB = spec.db
    return W
end

function Load()
    return W.Load("Gulli-InstanceLimit", { "Locales.lua", "Core.lua", "Skin.lua", "UI.lua" })
end

function W.Printed(text)
    for _, p in ipairs(W.printed) do if p:find(text, 1, true) then return true end end
    return false
end

-- Moves the player and fires the event the game sends.
function W.Go(name, kind, mapID)
    W.where = { name, kind, mapID }
    W.Fire("PLAYER_ENTERING_WORLD")
end

-- A creature of copy `copy` of dungeon `map` shows on a name plate.
function W.Plate(map, copy, npc)
    W.guids.nameplate1 = ("Creature-0-4170-%d-%d-%d-0000ABCDEF"):format(map, copy, npc or 10000)
    W.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
end

dofile("tests/protected.lua")(W)

return W
