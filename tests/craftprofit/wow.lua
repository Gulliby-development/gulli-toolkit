-- A fake WoW client for the Gulli-CraftProfit tests: the shared basics plus items, bags and bank,
-- Auctionator, the profession window, a vendor (with buying), the commodity purchase and a trainer.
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
        if k == "SetAlpha" then return function(_, v) rawset(t, "_alpha", v) end end
        if k == "GetAlpha" then return function() return rawget(t, "_alpha") or 1 end end
        if k == "GetText" then return function() return rawget(t, "_text") end end
        if k == "SetText" then return function(_, v) rawset(t, "_text", v) end end
        if k == "GetNumber" then return function() return tonumber(rawget(t, "_text")) or 0 end end
        if k == "SetScript" then return function(_, n, f) rawset(t, "_" .. n, f) end end
        if k == "HookScript" then return function(_, n, f) rawset(t, "_" .. n, f) end end
        if k == "GetScript" then return function(_, n) return rawget(t, "_" .. n) end end
        if k == "RegisterEvent" then return function(_, e)
            if W.unknownEvents and W.unknownEvents[e] then error('Attempt to register unknown event "' .. e .. '"') end
            rawget(t, "_events")[e] = true
        end end
        if k == "RegisterUnitEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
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

-- spec.items: id -> { name, sell, bind, quality, bags, bank, ah, age, icon }.
-- spec.prof: { name, skill, cap, recipes = { { id, name, learned, diff, grey, out, count, r = { [id] = n }, source } } }
-- or spec.classic = true to offer only the old GetTradeSkillInfo API.
-- spec.auctionator = false: no Auctionator. spec.vendor: { { id, price, stack, extended } }.
-- spec.trainer: { { name, cost } }.
function Fake(spec)
    W.Base(spec)
    if GulliHUD then GulliHUD.side = nil; GulliHUD.ahGate1 = nil end -- the tabs beside the auction house start anew
    W.items = spec.items or {}
    C_Item = {
        GetItemNameByID = function(id) -- `pending`: the client has not loaded the item yet
            if W.items[id] and W.items[id].pending then return nil end
            return W.items[id] and W.items[id].name or ("Item" .. id)
        end,
        RequestLoadItemDataByID = function(id) W.asked = W.asked or {}; W.asked[id] = true end,
        GetItemIconByID = function(id) return W.items[id] and W.items[id].icon or ("icon" .. id) end,
        GetItemInfo = function(id)
            local it = W.items[id] or {}
            if it.pending then return nil end
            return it.name or ("Item" .. id), nil, it.quality or 1, it.ilvl, nil, nil, nil, nil, nil, nil, it.sell or 0, it.class, nil, it.bind or 0
        end,
        GetItemInfoInstant = function(id)
            local it = W.items[id] or {}
            return id, nil, nil, nil, nil, it.class or 7, 0
        end,
        GetItemCount = function(id, bank)
            local it = W.items[id] or {}
            return (it.bags or 0) + (bank and (it.bank or 0) or 0)
        end,
    }
    -- W.tips: item id -> tooltip lines { text, r, g, b } (no r: the client gives no colour)
    W.tips = spec.tips or {}
    C_TooltipInfo = { GetItemByID = function(id)
        local t = W.tips[id]
        if not t then return { lines = { { leftText = W.items[id] and W.items[id].name or ("Item" .. id) } } } end
        local lines = {}
        for i, l in ipairs(t) do
            lines[i] = { leftText = l[1], leftColor = l[2] and { r = l[2], g = l[3], b = l[4] } or nil }
        end
        return { lines = lines }
    end }
    -- W.factions: { { name, reaction, isHeader, isCollapsed } } in the reputation list
    W.factions = spec.factions or {}
    W.standing = spec.standing
    C_Reputation = {
        GetNumFactions = function() return #W.factions end,
        -- W.standing: faction id -> reaction
        GetFactionDataByID = function(id) return W.standing and W.standing[id] and { reaction = W.standing[id] } or nil end,
        GetFactionDataByIndex = function(i)
            local f = W.factions[i]
            return f and { name = f[1], reaction = f[2], isHeader = f[3] or false, isCollapsed = f[4] or false,
                           isHeaderWithRep = false }
        end,
    }
    -- W.maps: map id -> { name, parent }; W.here: the player's map; W.pins: waypoints set
    W.maps = { [84] = { "Stormwind City", 1415 }, [90] = { "Undercity", 1415 }, [1434] = { "Stranglethorn Vale", 1415 } }
    W.here, W.pins, W.mapOpened = spec.here, {}, nil
    C_Map = {
        GetAreaInfo = function(id) return ({ [1497] = "Undercity", [1519] = "Stormwind City", [33] = "Stranglethorn Vale" })[id] end,
        GetBestMapForUnit = function() return W.here end,
        GetMapInfo = function(id) local m = W.maps[id]; return m and { mapID = id, name = m[1], parentMapID = m[2] } end,
        GetMapChildrenInfo = function(parent)
            local out = {}
            for id, m in pairs(W.maps) do if m[2] == parent then out[#out + 1] = { mapID = id, name = m[1] } end end
            return out
        end,
        SetUserWaypoint = function(p) W.pins[#W.pins + 1] = p end,
        OpenWorldMap = function(id) W.mapOpened = id end,
    }
    -- W.spells: spell id -> true for the spells the character knows
    W.spells = spec.spells or {}
    C_SpellBook = { IsSpellKnown = function(id) return W.spells[id] == true end }
    C_Spell = { GetSpellName = function(id) return ({ [20219] = "Gnomish Engineer", [20222] = "Goblin Engineer" })[id] end }
    UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { map = id, x = x, y = y } end }
    -- the addon's own call taints the map's pins (SetPassThroughButtons is blocked)
    OpenWorldMap = function(id) W.tainted = id end
    ITEM_REQ_REPUTATION = "Requires %s - %s"
    FACTION_STANDING_LABEL4, FACTION_STANDING_LABEL5, FACTION_STANDING_LABEL6 = "Neutral", "Friendly", "Honored"
    if spec.auctionator ~= false then
        W.dbUpdate = nil
        Auctionator = { API = { v1 = {
            GetAuctionPriceByItemID = function(caller, id)
                assert(caller == "Gulli-CraftProfit")
                return W.items[id] and W.items[id].ah
            end,
            GetAuctionAgeByItemID = function(_, id) return W.items[id] and W.items[id].age or 0 end,
            RegisterForDBUpdate = function(_, fn) W.dbUpdate = fn end,
        } } }
    else
        Auctionator = nil
    end
    local prof = spec.prof
    -- the spellbook: { { name, skill, cap, icon } }
    GetProfessions = function() local o = {}; for i in ipairs(spec.spellbook or {}) do o[i] = i end; return unpack(o) end
    GetProfessionInfo = function(i) local b = spec.spellbook[i]; return b[1], b[4] or "picon", b[2], b[3], 0, 0, b[5] end
    C_TradeSkillUI, GetTradeSkillLine, GetNumTradeSkills = nil, nil, nil
    if prof and not spec.classic then
        C_TradeSkillUI = {
            IsTradeSkillLinked = function() return spec.linked == true end,
            GetChildProfessionInfo = function()
                if prof.window0 then return { professionName = prof.name, skillLevel = 0, maxSkillLevel = 0 } end
                return { professionName = prof.name, skillLevel = prof.skill, maxSkillLevel = prof.cap }
            end,
            GetBaseProfessionInfo = function()
                local k = prof.window0 and 0 or prof.skill
                return { professionName = prof.name, skillLevel = k, maxSkillLevel = prof.window0 and 0 or prof.cap }
            end,
            GetAllRecipeIDs = function()
                local ids = {}
                for _, r in ipairs(prof.recipes) do ids[#ids + 1] = r.id end
                return ids
            end,
            GetProfessionInfoByRecipeID = function(id)
                for _, r in ipairs(prof.recipes) do
                    if r.id == id then return { professionName = r.prof or prof.name } end
                end
                local o = W.otherRecipes and W.otherRecipes[id]
                return { professionName = o or "" }
            end,
            GetRecipeInfo = function(id)
                for _, r in ipairs(prof.recipes) do
                    if r.id == id then
                        return { recipeID = id, name = r.name, learned = r.learned, relativeDifficulty = r.diff,
                                 maxTrivialLevel = r.grey or 0, icon = "ricon" .. id }
                    end
                end
            end,
            GetRecipeSchematic = function(id)
                for _, r in ipairs(prof.recipes) do
                    if r.id == id then
                        local slots = {}
                        for item, n in pairs(r.r) do slots[#slots + 1] = { reagents = { { itemID = item } }, quantityRequired = n, reagentType = 1 } end
                        return { outputItemID = r.out, quantityMin = r.count or 1, reagentSlotSchematics = slots }
                    end
                end
            end,
            -- `tools`: { { name, met } }: the tools the recipe needs in the bags
            GetRecipeRequirements = function(id)
                for _, r in ipairs(prof.recipes) do
                    if r.id == id then
                        local out = {}
                        for _, t in ipairs(r.tools or {}) do out[#out + 1] = { name = t[1], met = t[2] and true or false, type = 1 } end
                        -- `places`: { { name, met, type } }: a station, an anvil (0) or an area (2)
                        for _, t in ipairs(r.places or {}) do out[#out + 1] = { name = t[1], met = t[2] and true or false, type = t[3] or 0 } end
                        return out
                    end
                end
                return {}
            end,
            GetRecipeCooldown = function(id)
                for _, r in ipairs(prof.recipes) do if r.id == id then return r.cooldown or 0, false end end
                return 0, false
            end,
            GetRecipeSourceText = function(id)
                for _, r in ipairs(prof.recipes) do if r.id == id then return r.source end end
            end,
        }
    elseif prof then
        local kinds = { [0] = "optimal", "medium", "easy", "trivial" }
        GetTradeSkillLine = function() return prof.name, prof.skill, prof.cap end
        GetNumTradeSkills = function() return #prof.recipes end
        GetTradeSkillInfo = function(i) local r = prof.recipes[i]; return r.name, kinds[r.diff] end
        GetTradeSkillItemLink = function(i) return "|Hitem:" .. prof.recipes[i].out .. ":0|h" end
        GetTradeSkillNumMade = function(i) return prof.recipes[i].count or 1 end
        local function reagents(i)
            local list = {}
            for id, n in pairs(prof.recipes[i].r) do list[#list + 1] = { id, n } end
            table.sort(list, function(a, b) return a[1] < b[1] end)
            return list
        end
        GetTradeSkillNumReagents = function(i) return #reagents(i) end
        GetTradeSkillReagentInfo = function(i, j) local x = reagents(i)[j]; return "R" .. x[1], nil, x[2] end
        GetTradeSkillReagentItemLink = function(i, j) return "|Hitem:" .. reagents(i)[j][1] .. ":0|h" end
    end
    W.vendor = spec.vendor or {}
    GetMerchantNumItems = function() return #W.vendor end
    GetMerchantItemID = function(i) return W.vendor[i][1] end
    -- Like the retail client: only C_MerchantFrame.GetItemInfo, no GetMerchantItemInfo.
    GetMerchantItemInfo = nil
    C_MerchantFrame = { GetItemInfo = function(i)
        local v = W.vendor[i]
        return { name = "Item" .. v[1], price = v[2], stackCount = v[3] or 1, numAvailable = -1,
                 hasExtendedCost = v[4] or false }
    end }
    -- Buying: W.money, W.bought (vendor index -> units), and the commodity calls as W.calls.
    -- spec.handOnly: item id -> true, not sold as a commodity.
    W.money, W.bought, W.calls = spec.money or 1000000, {}, {}
    GetMoney = function() return W.money end
    GetMerchantItemMaxStack = function() return 20 end
    BuyMerchantItem = function(i, n)
        local v = W.vendor[i]
        local units = (v[3] or 1) > 1 and v[3] or (n or 1)
        local cost = (v[3] or 1) > 1 and v[2] or v[2] * units
        W.money = W.money - cost
        W.bought[i] = (W.bought[i] or 0) + units
        W.items[v[1]] = W.items[v[1]] or {}
        W.items[v[1]].bags = (W.items[v[1]].bags or 0) + units
    end
    -- spec.unknown: item id -> true, the client answers Unknown (0) for it, as WoW Forever often
    -- does for gear; the commodity purchase of such an item then has no price.
    local hand, unknown = spec.handOnly or {}, spec.unknown or {}
    C_AuctionHouse = spec.noBuy and nil or {
        GetItemCommodityStatus = function(id) return unknown[id] and 0 or hand[id] and 1 or 2 end,
        StartCommoditiesPurchase = function(id, n)
            W.calls[#W.calls + 1] = { "start", id, n }
            if unknown[id] and W.Fire then W.Fire("COMMODITY_PRICE_UNAVAILABLE") end
        end,
        ConfirmCommoditiesPurchase = function(id, n) W.calls[#W.calls + 1] = { "confirm", id, n } end,
        CancelCommoditiesPurchase = function() W.calls[#W.calls + 1] = { "cancel" } end,
    }
    -- spec.itemAH: auctions of single items (patterns); W.itemLots: item id -> the results the search answers
    W.itemLots = {}
    if C_AuctionHouse and spec.itemAH then
        local A = C_AuctionHouse
        A.MakeItemKey = function(id) return { itemID = id } end
        A.SendSearchQuery = function(key) W.calls[#W.calls + 1] = { "search", key.itemID } end
        A.GetNumItemSearchResults = function(key) return #(W.itemLots[key.itemID] or {}) end
        A.GetItemSearchResultInfo = function(key, i) return (W.itemLots[key.itemID] or {})[i] end
        A.PlaceBid = function(auction, copper) W.calls[#W.calls + 1] = { "bid", auction, copper } end
    end
    W.trainer = spec.trainer or {}
    GetNumTrainerServices = function() return #W.trainer end
    GetTrainerServiceInfo = function(i) return W.trainer[i][1], "available" end
    GetTrainerServiceCost = function(i) return W.trainer[i][2] end
    GetTrainerServiceSkillReq = function(i) return "Tailoring", W.trainer[i][3] or 0 end
    GetCoinTextureString = nil
    GulliCraftProfitDB, GulliCraftProfitCharDB = spec.db, spec.char
    return W
end

function Load()
    return W.Load("Gulli-CraftProfit", { "Locales.lua", "Data.lua", "Book.lua", "Core.lua", "Scan.lua", "Sim.lua", "Pin.lua", "Pick.lua", "Mail.lua", "Bar.lua", "Window.lua", "Skin.lua", "UI.lua", "SimUI.lua", "PinUI.lua", "BarUI.lua", "WindowUI.lua" })
end

-- Calls a frame's script as a click or a press would.
function W.Click(f, script) local fn = rawget(f, "_" .. (script or "OnClick")); assert(fn, "no script"); fn(f) end

dofile("tests/protected.lua")(W)

return W
