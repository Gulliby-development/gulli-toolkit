-- A fake WoW client for the Gulli-Social tests: the shared basics plus friends, guild and group.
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

-- W.friends and W.guild: names; W.group = { n, leader, raid }; W.did lists the calls made.
function Fake(spec)
    W.Base(spec)
    W.friends, W.guild, W.did = spec.friends or {}, spec.guild or {}, {}
    W.group = spec.group or { 0, false }
    local function did(s) W.did[#W.did + 1] = s end
    C_FriendList = {
        GetNumFriends = function() return #W.friends end,
        GetFriendInfoByIndex = function(i) return { name = W.friends[i] } end,
    }
    IsInGuild = function() return #W.guild > 0 end
    GetNumGuildMembers = function() return #W.guild end
    GetGuildRosterInfo = function(i) return W.guild[i] end
    IsInRaid = function() return W.group[3] or false end
    IsInGroup = function() return W.group[1] > 0 end
    UnitIsGroupLeader = function() return W.group[2] end
    UnitIsGroupAssistant = function() return false end
    GetNumGroupMembers = function() return W.group[1] end
    C_PartyInfo = { InviteUnit = function(n) did("invite:" .. n) end }
    AcceptGroup = function() did("accept") end
    DeclineGroup = function() did("decline") end
    CancelDuel = function() did("noduel") end
    DeclineGuild = function() did("noguild") end
    StaticPopup_Hide = function() end
    W.bnet, W.said, W.filters = spec.bnet or {}, {}, {}
    BNGetNumFriends = function() return #W.bnet end
    C_BattleNet = {
        GetFriendNumGameAccounts = function() return 1 end,
        GetFriendGameAccountInfo = function(i) return { characterName = W.bnet[i] } end,
    }
    SendChatMessage = function(msg, kind, _, to) W.said[#W.said + 1] = kind .. ":" .. tostring(to) .. ":" .. msg end
    C_PartyInfo.ConvertToRaid = function() did("raid") end
    W.trader, W.petition, W.myPetition = nil, nil, nil
    local baseName = UnitName
    local function split(name) -- as the game: the first name and the surname apart
        if type(name) ~= "string" then return name end
        local first, last = name:match("^(%S+) (%S+)$")
        if first then return first, last end
        return name
    end
    UnitName = function(u)
        if u == "NPC" then return split(W.trader) end
        if u == "player" then return split(spec.name or "Tester") end
        return baseName(u)
    end
    CancelTrade = function() did("notrade") end
    GetPetitionInfo = function() return "guild", "Charter", "", 9, W.petition, W.myPetition end
    ClosePetition = function() did("nopetition") end
    C_SummonInfo = { ConfirmSummon = function() did("summon") end, GetSummonConfirmSummoner = function() return "Mage" end }
    AcceptResurrect = function() did("res") end
    -- WoW Forever has only the new call; the old global is a fallback its client leaves out.
    ChatFrameUtil = { AddMessageEventFilter = function(event, fn) W.filters[event] = fn end }
    -- The game's invite window declines when it hides without inviteAccepted.
    W.popup = nil
    StaticPopup_FindVisible = function(which) if W.popup and W.popup.which == which then return W.popup end end
    StaticPopup_Hide = function(which)
        if W.popup and W.popup.which == which then
            if which == "PARTY_INVITE" and not W.popup.inviteAccepted then did("decline") end
            W.popup = nil
        end
    end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    C_GuildInfo = { GuildRoster = function() did("roster") end }
    GuildInviteFrame = nil
    -- Battle.net invites, join requests, shared quests and battlegrounds.
    W.bnetInvites = spec.bnetInvites or {}
    BNGetNumFriendInvites = function() return #W.bnetInvites end
    C_BattleNet.GetFriendInviteInfo = function(i) return W.bnetInvites[i] end
    BNDeclineFriendInvite = function(id)
        did("nobnet:" .. id)
        for i, v in ipairs(W.bnetInvites) do if v.inviteID == id then table.remove(W.bnetInvites, i) break end end
    end
    Enum = { BattleNetFriendLevel = { Title = 2 } }
    W.joins = spec.joins or {}
    GetNextPendingInviteConfirmation = function() return W.joins[1] and W.joins[1].guid end
    GetInviteConfirmationInfo = function(guid)
        for _, j in ipairs(W.joins) do if j.guid == guid then return 1, j.name, guid end end
    end
    RespondToInviteConfirmation = function(guid, ok)
        did((ok and "join:" or "nojoin:") .. guid)
        table.remove(W.joins, 1)
    end
    W.sharer = nil
    UnitIsPlayer = function(u) return u == "questnpc" and W.sharer ~= nil end
    local nameOf = UnitName
    UnitName = function(u) if u == "questnpc" then return split(W.sharer) end return nameOf(u) end
    DeclineQuest = function() did("noquest") end
    W.instance, W.dead, W.ghost, W.shift, W.selfRes = "none", false, false, false, nil
    IsInInstance = function() return W.instance ~= "none", W.instance end
    UnitIsDead = function() return W.dead end
    UnitIsGhost = function() return W.ghost end
    IsShiftKeyDown = function() return W.shift end
    C_DeathInfo = { GetSelfResurrectOptions = function() return W.selfRes end }
    RepopMe = function() did("release") end
    AcceptAreaSpiritHeal = function() did("spirit") end
    GulliSocialDB = spec.db
    return W
end

function Load()
    return W.Load("Gulli-Social", { "Locales.lua", "Core.lua", "Skin.lua", "UI.lua" })
end

dofile("tests/protected.lua")(W)

return W
