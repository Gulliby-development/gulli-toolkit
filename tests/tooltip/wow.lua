-- A fake WoW client for the Gulli-Tooltip tests: the shared basics plus tooltips and a quest log.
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

-- W.items = { [id] = { name, maxStack, price } }; W.log = { { id, title, objectives = { {...} } } }.
-- W.lines collects what the addon added to a tooltip.
function Fake(spec)
    W.Base(spec)
    W.items, W.log, W.lines, W.post = spec.items or {}, spec.log or {}, {}, {}
    C_Item = { GetItemInfo = function(id)
        local it = W.items[id]
        if it then return it[1], nil, 1, 1, 1, "", "", it[2], "", 1, it[3] end
    end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #W.log end,
        GetInfo = function(i) local q = W.log[i]; return { questID = q[1], title = q[2], isHeader = q.header } end,
        GetQuestObjectives = function(id)
            for _, q in ipairs(W.log) do if q[1] == id then return q.objectives end end
        end,
    }
    Enum = { TooltipDataType = { Item = 0, Unit = 2, Spell = 1 } }
    TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) W.post[kind] = fn end }
    GulliHUD = nil -- the shared tooltip block hooks again for each test
    -- Lines are kept without colour codes and pictures, so the tests read the words. W.rules
    -- lists the lines drawn over the block: "gold" over it, "faint" between its groups.
    local function plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t ?", "")) end
    W.rules, W.counts = {}, {}
    W.tooltip = {
        AddDoubleLine = function(_, a, b) W.lines[#W.lines + 1] = plain(a .. "=" .. b) end,
        AddLine = function(_, a) W.lines[#W.lines + 1] = plain(a .. "=") end,
        NumLines = function() return #W.lines + 1 end, -- the game's own first line
        GetName = function() return "FakeTip" end,
        CreateTexture = function()
            local t = W.stub()
            rawset(t, "SetColorTexture", function(_, _, g) W.rules[#W.rules + 1] = g > 0.9 and "faint" or "gold" end)
            return t
        end,
        Show = function() end,
    }
    for i = 1, 40 do _G["FakeTipTextLeft" .. i] = W.stub() end
    C_Item.GetItemCount = function(id, bank)
        local c = W.counts[id] or { 0, 0 }
        return c[1] + (bank and c[2] or 0)
    end
    GulliTooltipDB = spec.db
    GulliChoresDB, GulliCraftProfitCharDB, Auctionator, IsShiftKeyDown, GulliDungeonJournal = nil, nil, nil, nil, nil
    return W
end

function W.HoverItem(id) W.lines, W.rules = {}, {}; W.post[0](W.tooltip, { id = id }); return W.lines end
function W.HoverUnit(guid, name)
    W.lines = {}
    W.post[2](W.tooltip, { guid = guid, lines = name and { { leftText = name } } or nil })
    return W.lines
end
function W.HoverSpell(id) W.lines = {}; W.post[1](W.tooltip, { id = id }); return W.lines end

function Load()
    return W.Load("Gulli-Tooltip", { "Locales.lua", "Core.lua", "Skin.lua", "UI.lua" })
end

dofile("tests/protected.lua")(W)

return W
