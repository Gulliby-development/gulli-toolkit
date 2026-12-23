-- A fake WoW client for the Gulli-CraftsmansWrit tests: the shared basics plus bags, a bank, the quest
-- log, the camp's reputation, the daily reset, Auctionator and the commodity auction house.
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
    -- spec.surname: WoW Forever's second value of UnitName; spec.guid; spec.realm ("" in some sessions)
    UnitName = function(u) if u == "player" then return spec.name or "Tester", spec.surname end end
    UnitGUID = function(u) if u == "player" and spec.guid ~= false then return spec.guid or "Player-1-0000000A" end end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    UnitClass = function() return "Priest", spec.class or "PRIEST" end
    UnitLevel = function(u) if u == "player" then return W.level end return 60 end
    UnitRace = function() return "Human", spec.race or "Human" end
    UnitFactionGroup = function() return spec.faction or "Alliance" end
    GetRealmName = function() return spec.realm or "Realm" end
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

-- spec.bags = { [item id] = count } (one slot each, in key order of spec.order or by id),
-- spec.bank = { [item id] = count }, spec.names = { [item id] = name }, spec.prices = { [id] = copper },
-- spec.tooltips = { [item id] = { lines } }, spec.ah = false for a client without the commodity API.
function Fake(spec)
    W.Base(spec)
    if GulliHUD then GulliHUD.side = nil; GulliHUD.ahGate1 = nil end -- the tabs beside the auction house start anew
    W.bags, W.bank = spec.bags or {}, spec.bank or {}
    W.names, W.prices, W.tooltips = spec.names or {}, spec.prices or {}, spec.tooltips or {}
    W.order = spec.order
    W.calls = {}
    local function slots()
        local ids = {}
        if W.order then for _, id in ipairs(W.order) do if W.bags[id] then ids[#ids + 1] = id end end
        else
            for id in pairs(W.bags) do ids[#ids + 1] = id end
            table.sort(ids)
        end
        return ids
    end
    C_Container = {
        GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
        GetContainerItemInfo = function(b, s)
            if b ~= 0 then return nil end
            local id = slots()[s]
            return id and { itemID = id, stackCount = W.bags[id] } or nil
        end,
    }
    C_Item = {
        GetItemNameByID = function(id) return W.names[id] end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemCount = function(id, bank) return (W.bags[id] or 0) + (bank and (W.bank[id] or 0) or 0) end,
        RequestLoadItemDataByID = function(id) W.requested = W.requested or {}; W.requested[id] = true end,
    }
    C_TooltipInfo = { GetItemByID = function(id)
        local t = W.tooltips[id]
        if not t then return { lines = { { leftText = W.names[id] or "" } } } end
        local lines = {}
        for _, l in ipairs(t) do lines[#lines + 1] = { leftText = l } end
        return { lines = lines }
    end }
    Auctionator = spec.noAuctionator and nil or { API = { v1 = {
        GetAuctionPriceByItemID = function(_, id) return W.prices[id] end,
        CreateShoppingList = function(_, name, terms) W.list = { name = name, terms = terms } end,
    } } }
    if spec.ah == false then C_AuctionHouse = nil else
        C_AuctionHouse = {
            StartCommoditiesPurchase = function(id, n) W.calls[#W.calls + 1] = "start " .. id .. " " .. n end,
            ConfirmCommoditiesPurchase = function(id, n) W.calls[#W.calls + 1] = "buy " .. id .. " " .. n end,
            CancelCommoditiesPurchase = function() W.calls[#W.calls + 1] = "cancel" end,
        }
        -- spec.lots = { [item id] = { { unit price, count } } }: the listings a search finds
        if spec.lots then
            W.lots, W.searches = spec.lots, {}
            C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
            C_AuctionHouse.SendSearchQuery = function(key) W.searches[#W.searches + 1] = key.itemID end
            C_AuctionHouse.GetNumCommoditySearchResults = function(id) return #(W.lots[id] or {}) end
            C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i)
                local l = W.lots[id][i]
                return { unitPrice = l[1], quantity = l[2] }
            end
        end
    end
    -- spec.auctions = { [item id] = { { auction id, buyout, quantity } } }: auctions of items that
    -- are no commodity; spec.status = { [item id] = 1 item | 2 commodity } (else unknown)
    if C_AuctionHouse and spec.auctions then
        W.auctions, W.bids, W.itemSearches = spec.auctions, {}, {}
        W.throttled = false
        local A = C_AuctionHouse
        A.MakeItemKey = A.MakeItemKey or function(id) return { itemID = id } end
        local send = A.SendSearchQuery
        A.SendSearchQuery = function(key, ...)
            W.itemSearches[#W.itemSearches + 1] = key.itemID
            if send then send(key, ...) end
        end
        A.GetItemCommodityStatus = function(id) return (spec.status or {})[id] or 0 end
        A.IsThrottledMessageSystemReady = function() return not W.throttled end
        A.GetNumItemSearchResults = function(key) return #(W.auctions[key.itemID] or {}) end
        A.GetItemSearchResultInfo = function(key, i)
            local r = W.auctions[key.itemID][i]
            return { auctionID = r[1], buyoutAmount = r[2], quantity = r[3] or 1 }
        end
        A.PlaceBid = function(auction, total) W.bids[#W.bids + 1] = auction .. " " .. total end
    end
    AuctionHouseFrame = W.stub()
    -- spec.done = { [quest] = true } handed in today, spec.log = { [quest] = true } in the log,
    -- spec.rep = { reaction, value }, spec.reset = seconds to the daily reset
    W.done, W.log = spec.done or {}, spec.log or {}
    W.rep = spec.rep or { 5, 4000 }
    W.money = spec.money or 1000000
    C_QuestLog = {
        IsQuestFlaggedCompleted = function(q) return W.done[q] == true end,
        GetLogIndexForQuestID = function(q) if W.log[q] then return 1 end end,
    }
    C_Reputation = { GetFactionDataByID = function(id)
        if W.rep == false then return nil end
        return { name = "Camp " .. id, reaction = W.rep[1], currentStanding = W.rep[2] }
    end }
    C_DateAndTime = { GetSecondsUntilDailyReset = function() return spec.reset or 3600 end }
    W.waypoints, W.opened, W.way = {}, {}, nil
    C_Map = {
        GetMapInfo = function(id) return { name = "Zone" .. id } end,
        GetBestMapForUnit = function() return spec.map end,
        GetPlayerMapPosition = function() if spec.map then return { GetXY = function() return spec.x or 0.5, spec.y or 0.5 end } end end,
        SetUserWaypoint = function(p) W.waypoints[#W.waypoints + 1] = p; W.way = p end,
        GetUserWaypoint = function() return W.way and { uiMapID = W.way.map, position = { x = W.way.x, y = W.way.y } } end,
        ClearUserWaypoint = function() W.waypoints, W.way = {}, nil end,
        OpenWorldMap = function(id) W.opened[#W.opened + 1] = id end,
    }
    UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { map = m, x = x, y = y } end }
    GetMoney = function() return W.money end
    OpenWorldMap = function() error("the global OpenWorldMap must not be called") end
    GulliCraftsmansWritDB = spec.db
    GulliCraftsmansWritCharDB = spec.cdb
    return W
end

-- Answers every search the addon sends, one at a time, until it sends no more.
function W.AnswerSearches()
    local answered = 0
    for _ = 1, 200 do
        local id = W.searches[answered + 1]
        if not id then break end
        answered = answered + 1
        W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
        W.RunTimers()
    end
    return answered
end

function Load()
    return W.Load("Gulli-CraftsmansWrit", { "Locales.lua", "Data.lua", "Core.lua", "Pin.lua", "Fetch.lua", "Skin.lua", "UI.lua", "PinUI.lua" })
end

dofile("tests/protected.lua")(W)

return W
