-- A fake WoW client for the Gulli-QuickChat tests: the shared basics plus chat, the target and the quest log.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetStringWidth" or k == "GetValue" then return function() return 0 end end
        if k == "GetFrameLevel" then return function() return rawget(t, "_level") or 1 end end
        if k == "SetFrameLevel" then return function(_, v) rawset(t, "_level", v) end end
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
    UnitName = function(u) if u == "player" then return spec.name or "Tester" end end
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

function Fake(spec)
    W.Base(spec)
    W.chat, W.opened = {}, {}
    W.target, W.raid, W.group, W.afk = spec.target, false, false, false
    local base = UnitName
    UnitName = function(u) if u == "target" then return W.target, spec.targetLast end return base(u) end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    LE_PARTY_CATEGORY_INSTANCE = 2
    UnitIsPlayer = function(u) return u == "target" and W.target ~= nil end
    UnitIsAFK = function() return W.afk end
    IsInRaid = function() return W.raid end
    IsInGroup = function(cat) if cat then return spec.finder == true end return W.group end
    W.instance = false
    IsInInstance = function() return W.instance end
    W.guild = spec.guild or false
    IsInGuild = function() return W.guild end
    GetZoneText = function() return spec.zone or "Westfall" end
    SendChatMessage = function(m, kind, _, to) W.chat[#W.chat + 1] = { m, kind, to } end
    ChatFrame_OpenChat = nil -- only behind loadDeprecationFallbacks on the real client
    GetChannelList = function() return unpack(spec.channels or { 1, "General", false, 2, "Trade", false }) end
    local quests = spec.quests or {}
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #quests end,
        GetInfo = function(i) return quests[i] end,
    }
    -- Health, power, the group leader, emotes, raid marks, key bindings and area names.
    W.hp, W.mana, W.leader, W.emotes, W.marks, W.bindings = spec.hp or 50, spec.mana or 100, nil, {}, {}, {}
    UnitHealth = function() return W.hp end
    UnitHealthMax = function() return 100 end
    UnitPower = function() return W.mana end
    UnitPowerMax = function() return 200 end
    UnitExists = function(u) return u == "target" and W.target ~= nil end
    GetNumGroupMembers = function() return W.group and 3 or 0 end
    UnitIsGroupLeader = function(u) return W.leader ~= nil and u == "party2" end
    local nameBase = UnitName
    UnitName = function(u) if u == "party2" then return W.leader end return nameBase(u) end
    DoEmote = function(t) W.emotes[#W.emotes + 1] = t end
    SetRaidTarget = function(u, i) W.marks[#W.marks + 1] = { u, i } end
    ClearOverrideBindings = function() W.bindings = {} end
    SetOverrideBindingClick = function(_, _, key, button) W.bindings[key] = button end
    C_Map = { GetAreaInfo = function(id) return spec.areas and spec.areas[id] end }
    W.hooks = {}
    -- The retail client links through ChatFrameUtil.InsertLink; ChatEdit_InsertLink is gone.
    ChatEdit_InsertLink = nil
    ChatFrameUtil = { InsertLink = function() return false end,
                      OpenChat = function(t) W.opened[#W.opened + 1] = t end }
    hooksecurefunc = function(a, b, c)
        if type(a) == "table" then W.hooks[b] = c else W.hooks[a] = b end
    end
    -- Items the client has loaded (W.items id -> name); W.asked are the loads asked for.
    W.items, W.asked = { [2589] = "Linen Cloth" }, {}
    C_Item = {
        GetItemInfo = function(id)
            local name = W.items[id]
            if name then return name, "|cffffffff|Hitem:" .. id .. "::|h[" .. name .. "]|h|r" end
        end,
        RequestLoadItemDataByID = function(id) W.asked[#W.asked + 1] = id end,
    }
    GulliQuickChatDB = spec.db
    return W
end

function Load()
    return W.Load("Gulli-QuickChat", { "Locales.lua", "Core.lua", "Skin.lua", "UI.lua" })
end

dofile("tests/protected.lua")(W)

return W
