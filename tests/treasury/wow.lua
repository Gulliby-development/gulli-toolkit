-- A fake WoW client for the Gulli-Treasury tests: the shared basics plus the professions, the
-- recipes the character knows, reputations, a currency, items and the map.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetValue" then return function() return 0 end end
        -- W.textWidth(text) stands in for a font (a wide one cuts what a fixed width holds)
        if k == "GetStringWidth" then
            return function() return W.textWidth and W.textWidth(rawget(t, "_text") or "") or 0 end
        end
        if k == "SetWidth" then return function(_, v) rawset(t, "_width", v) end end
        if k == "SetSize" then return function(_, w, h) rawset(t, "_width", w); rawset(t, "_height", h) end end
        if k == "SetPoint" then return function(_, ...) rawset(t, "_point", { ... }) end end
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
        if k == "SetAttribute" then return function(_, n, v) rawget(t, "_attr")[n] = v end end
        if k == "GetAttribute" then return function(_, n) return rawget(t, "_attr")[n] end end
        if k == "GetName" then return function() return rawget(t, "_name") end end
        if k == "RegisterEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
        if k == "UnregisterEvent" then return function(_, e) rawget(t, "_events")[e] = nil end end
        return function() return stub() end
    end })
end
W.stub = stub

-- The globals every Gulli module uses. spec: locale, level, class, now, combat.
function W.Base(spec)
    W.frames, W.printed, W.timers, W.sent = {}, {}, {}, {}
    W.textWidth = nil
    W.now = spec.now or 100000
    W.combat = spec.combat or false
    W.level = spec.level or 60
    GetLocale = function() return spec.locale or "enUS" end
    -- spec.surname: WoW Forever's second value of UnitName; spec.guid (false: none yet)
    UnitName = function(u) if u == "player" then return spec.name or "Tester", spec.surname end end
    UnitGUID = function(u) if u == "player" and spec.guid ~= false then return spec.guid or "Player-1-0000000A" end end
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    UnitClass = function() return "Priest", spec.class or "PRIEST", spec.classId end
    UnitLevel = function(u) if u == "player" then return W.level end return 60 end
    UnitRace = function() return "Human", spec.race or "Human" end
    UnitFactionGroup = function() return spec.faction or "Alliance" end
    GetRealmName = function() if spec.realm ~= nil then return spec.realm end return "Realm" end
    InCombatLockdown = function() return W.combat end
    time = function() return W.now end
    GetTime = function() return W.now end
    SlashCmdList = {}
    CreateFrame = function(_, name)
        local f = stub()
        rawset(f, "_events", {})
        rawset(f, "_attr", {})
        rawset(f, "_name", name)
        W.frames[#W.frames + 1] = f
        return f
    end
    UIParent, GameTooltip, UISpecialFrames = stub(), stub(), {}
    tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
    strtrim = function(s) return (s or ""):match("^%s*(.-)%s*$") end
    C_Timer = { After = function(d, fn) W.timers[#W.timers + 1] = { at = W.now + (d or 0), fn = fn } end,
                NewTicker = function(_, fn) return stub() end }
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

-- Runs the timers that are due by now.
function W.RunTimers()
    local t = W.timers
    W.timers = {}
    for _, x in ipairs(t) do
        if x.at <= W.now then x.fn() else W.timers[#W.timers + 1] = x end
    end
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

-- spec: profs (skill line -> rank), known (recipe spell -> true), rep (faction id -> { reaction, earned }),
-- currency (id -> amount), items (item id -> count), faction, realm, hub, db, cdb.
function Fake(spec)
    spec = spec or {}
    W.Base(spec)
    W.spellNames = spec.spellNames
    W.profs, W.known, W.rep = spec.profs or {}, spec.known or {}, spec.rep or {}
    W.currency, W.items = spec.currency or {}, spec.items or {}
    W.pins, W.maps, W.notes, W.asked = {}, {}, {}, {}
    W.shift, W.linked = false, {}
    IsShiftKeyDown = function() return W.shift end
    ChatFrameUtil = { InsertLink = function(link) W.linked[#W.linked + 1] = link; return true end }
    local order = {}
    for line in pairs(W.profs) do order[#order + 1] = line end
    table.sort(order)
    GetProfessions = function() return order[1], order[2], nil, order[3], order[4] end
    GetProfessionInfo = function(line) return "Prof" .. line, "icon", W.profs[line], 300, 0, 0, line end
    C_TradeSkillUI = {
        GetRecipeInfo = function(spell) return { learned = W.known[spell] == true } end,
    }
    -- spec.spells: what the character knows as a spell; the profession list (W.known) only tells
    -- once the profession window was open
    W.spells = spec.spells or {}
    C_SpellBook = { IsSpellKnown = function(spell) return W.spells[spell] == true or W.known[spell] == true end }
    -- spec.quests: the quests this character did (quest id -> true)
    W.quests = spec.quests or {}
    C_QuestLog = { IsQuestFlaggedCompleted = function(id) return W.quests[id] == true end }
    C_Reputation = { GetFactionDataByID = function(id)
        local r = W.rep[id]
        if not r then return nil end
        return { reaction = r[1], currentStanding = r[2], name = "Faction" .. id }
    end }
    -- spec.caps: currency -> the most the game lets a character hold (none without it)
    W.caps = spec.caps or {}
    C_CurrencyInfo = { GetCurrencyInfo = function(id)
        return { quantity = W.currency[id] or 0, name = "Currency" .. id, maxQuantity = W.caps[id] or 0 }
    end }
    C_Spell = { GetSpellName = function(id) return (W.spellNames and W.spellNames[id]) or ("Spell" .. id) end,
                GetSpellTexture = function(id) return "spell" .. id end,
                GetSpellLink = function(id) return "|Henchant:" .. id .. "|h[Spell" .. id .. "]|h" end }
    C_Item = {
        GetItemNameByID = function(id) return "Item" .. id end,
        GetItemInfo = function(id) return "Item" .. id, "|Hitem:" .. id .. "|h[Item" .. id .. "]|h" end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemQualityByID = function() return 1 end,
        RequestLoadItemDataByID = function(id) W.asked[#W.asked + 1] = id end,
        GetItemCount = function(id) return W.items[id] or 0 end,
        -- the game's own words for an item class and type
        GetItemClassInfo = function(class) return "Class" .. class end,
        GetItemSubClassInfo = function(class, sub) return "Type" .. class .. "_" .. sub end,
    }
    C_Map = {
        GetAreaInfo = function(id) return "Area" .. id end,
        GetMapInfo = function(id) return { mapType = 3, name = "Map" .. id } end,
        GetMapChildrenInfo = function(c)
            if c == 1415 and W.zoneName then return { { name = W.zoneName, mapID = 10033 } } end
            return {}
        end,
        SetUserWaypoint = function(p) W.pins[#W.pins + 1] = p end,
        OpenWorldMap = function(id) W.maps[#W.maps + 1] = id end,
    }
    UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { map = id, x = x, y = y } end }
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
    -- the addon's own call taints the map's pins
    OpenWorldMap = function(id) W.tainted = id end
    WorldMapFrame = nil
    TomTom = nil
    GulliHUD = nil
    -- a price addon only when the test asks for one: spec.prices (item -> copper) through
    -- Auctionator's public call, spec.sell (item -> what a vendor pays) through the item info
    Auctionator, GulliAuction, AuxForeverAPI, NaowhForever, TSM_API, Hammerprice, AucAdvanced, ForeverProfiteer = nil, nil, nil, nil, nil, nil, nil, nil
    W.prices, W.sell, W.levels = spec.prices, spec.sell or {}, spec.levels or {}
    if spec.prices then
        Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id)
            local v = W.prices[id]
            if v == "error" then error("the price addon broke") end
            return v
        end } } }
    end
    local info = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id)
        local name, link = info(id)
        -- the level an item asks for only when the test gives one (spec.levels), as for an item
        -- the client has not loaded
        return name, link, 1, 1, W.levels[id] or 0, "", "", 20, "", 1, W.sell[id] or 0
    end
    -- an open vendor: spec.merchant = { { id, price, extended, purchasable = false } }, money in W.money
    W.money, W.bought = spec.money or 0, {}
    W.merchant = spec.merchant or {}
    GetMoney = function() return W.money end
    GetMerchantNumItems = function() return #W.merchant end
    GetMerchantItemID = function(i) return W.merchant[i] and W.merchant[i][1] end
    C_MerchantFrame = { GetItemInfo = function(i)
        local m = W.merchant[i]
        if not m then return nil end
        return { price = m[2], stackCount = 1, numAvailable = m.left or -1, isPurchasable = m.purchasable ~= false,
                 hasExtendedCost = m[3] == true }
    end }
    GetMerchantItemInfo = nil
    BuyMerchantItem = function(i, n)
        local m = W.merchant[i]
        W.bought[#W.bought + 1] = { m[1], n or 1 }
        W.money = W.money - m[2]
    end
    GulliTreasuryDB = spec.db
    GulliTreasuryCharDB = spec.cdb
    if spec.hub then
        GulliToolkit = { Register = function(t) W.registered = t end,
                         Notify = function(key, text) W.notes[#W.notes + 1] = { key, text } end }
    end
    return W
end

function Load()
    return W.Load("Gulli-Treasury", { "Locales.lua", "Data.lua", "Core.lua", "Skin.lua", "UI.lua" })
end

dofile("tests/protected.lua")(W)

return W
