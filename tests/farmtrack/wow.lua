-- A fake WoW client for the Gulli-FarmTrack tests: the shared basics plus bags and money.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetFrameLevel" then return function() return 1 end end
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
    time = function(t) if t then return os.time(t) end return W.now end
    date = os.date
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

-- spec.bags = { [item id] = count } (one slot each), spec.money in copper, spec.db, spec.cdb,
-- spec.items (item facts), spec.ah (id -> auction price), spec.enchanter.
function Fake(spec)
    W.Base(spec)
    W.bags, W.money, W.cursor, W.toasts, W.notes = spec.bags or {}, spec.money or 0, nil, {}, {}
    local function ids()
        local t = {}
        for id in pairs(W.bags) do if W.bags[id] > 0 then t[#t + 1] = id end end
        table.sort(t)
        return t
    end
    C_Container = {
        GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
        GetContainerItemInfo = function(b, s)
            local id = b == 0 and ids()[s]
            return id and { itemID = id, stackCount = W.bags[id] } or nil
        end,
    }
    -- W.worn: equipment slot -> item id (a bag in its slot: 31 for bag 1 and so on), and
    -- W.wornCount: slot -> how many (a stack of throwing weapons)
    W.worn, W.wornCount = spec.worn or {}, {}
    C_Container.ContainerIDToInventoryID = function(bag) return 30 + bag end
    GetInventoryItemID = function(unit, slot) assert(unit == "player"); return W.worn[slot] end
    GetInventoryItemCount = function(_, slot) return W.wornCount[slot] or (W.worn[slot] and 1 or 0) end
    C_Item = {
        GetItemNameByID = function(id) return "Item" .. id end,
        GetItemIconByID = function(id) return "icon" .. id end,
        -- spec.items: id -> { quality, ilvl, sell, class, bind }; others are not cached yet
        GetItemInfo = function(id)
            local it = W.items[id]
            if not it then return nil end
            return "Item" .. id, "|Hitem:" .. id .. "|h", it.quality or 1, it.ilvl or 1, nil, nil, nil, nil, nil, nil,
                it.sell or 0, it.class or 15, 0, it.bind or 0
        end,
    }
    W.items, W.ah = spec.items or {}, spec.ah or {}
    -- spec.ahAge: id -> the age of its auction price in days
    W.ahAge = spec.ahAge or {}
    Auctionator = spec.ah and { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
        assert(caller == "Gulli-FarmTrack"); return W.ah[id] end,
        GetAuctionAgeByItemID = function(_, id) return W.ahAge[id] end } } } or nil
    -- Where the character is: W.zone (the zone's name), W.inst ({ name, id, kind } inside a
    -- dungeon or raid), W.resting, W.afk, W.dead; W.repair is the vendor's repair quote.
    W.zone, W.inst, W.resting, W.afk, W.dead, W.repair = spec.zone or "Tanaris", spec.inst, spec.resting or false, false, false, 0
    UnitGUID = function(u) if u == "player" then return spec.guid or "Player-1-0001" end end
    GetRealZoneText = function() return W.inst and W.inst.name or W.zone end
    IsInInstance = function() if W.inst then return true, W.inst.kind or "party" end return false, "none" end
    GetInstanceInfo = function()
        if W.inst then return W.inst.name, W.inst.kind or "party", 1, "", 5, 0, false, W.inst.id end
        return W.zone, "none", 0, "", 0, 0, false, 0
    end
    IsResting = function() return W.resting end
    UnitIsAFK = function() return W.afk end
    UnitIsDeadOrGhost = function() return W.dead end
    GetRepairAllCost = function() return W.repair, W.repair > 0 end
    GulliInstanceLimit = nil
    -- a slot without a profession is nil, as in the game: Enchanting is the second profession here
    GetProfessions = function() if spec.enchanter then return nil, 1 end end
    GetProfessionInfo = function() return "Enchanting", "icon", 100, 300, 0, 0, 333 end
    GetMoney = function() return W.money end
    -- spec.recipes: recipe spell id -> true (C_TradeSkillUI knows it)
    W.recipes = spec.recipes or {}
    -- (a table { gather = true } for a gathering recipe, as the game lists skinning; { ability = true }
    -- for a spell that is no recipe: the game's one table of abilities has it without a category)
    C_TradeSkillUI = { GetRecipeInfo = function(id)
        local r = W.recipes[id]
        local t = type(r) == "table" and r or {}
        if r then return { recipeID = id, categoryID = t.ability and 0 or 2575, isGatheringRecipe = t.gather or false } end
    end }
    C_PlayerInteractionManager, Enum, MerchantFrame = nil, nil, nil
    CursorHasItem = function() return W.cursor ~= nil end
    GetCursorInfo = function() if W.cursor then return "item", W.cursor end end
    ClearCursor = function() W.cursor = nil end
    GulliFarmTrackDB = spec.db
    GulliFarmTrackCharDB = spec.cdb
    return W
end

-- Puts n of an item into the bags (or takes it out) and fires the bag event.
function W.Loot(id, n)
    W.bags[id] = (W.bags[id] or 0) + n
    W.Fire("BAG_UPDATE_DELAYED")
end

-- Puts an item of the bags into an equipment slot (nil: only takes off what is there); what was
-- worn goes into the bags in the same change, as in the game. `quiet`: without the bag event.
function W.Wear(slot, id, quiet)
    local was = W.worn[slot]
    if id then W.bags[id] = W.bags[id] - 1 end
    if was then W.bags[was] = (W.bags[was] or 0) + (W.wornCount[slot] or 1) end
    W.worn[slot], W.wornCount[slot] = id, nil
    if not quiet then W.Fire("BAG_UPDATE_DELAYED") end
end

-- A craft of a recipe: the reagents go, the product comes, with the cast's events around it.
function W.Craft(spell, used, made)
    W.Fire("UNIT_SPELLCAST_START", "player", "cast", spell)
    for id, n in pairs(used) do W.bags[id] = (W.bags[id] or 0) - n end
    for id, n in pairs(made) do W.bags[id] = (W.bags[id] or 0) + n end
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
    W.Fire("UNIT_SPELLCAST_STOP", "player", "cast", spell)
    W.Fire("BAG_UPDATE_DELAYED")
end

-- The character goes into a dungeon (W.Enter({ name, id })) or out into a zone (W.Enter(nil, zone)).
function W.Enter(inst, zone)
    W.inst = inst
    if zone then W.zone = zone end
    W.Fire("ZONE_CHANGED_NEW_AREA")
    W.RunTimers()
end

function W.Money(n)
    W.money = W.money + n
    W.Fire("PLAYER_MONEY")
end

function Load()
    return W.Load("Gulli-FarmTrack", { "Locales.lua", "Core.lua", "Farm.lua", "Ledger.lua", "Runs.lua", "Mobs.lua", "Routes.lua", "Skin.lua",
        "Kit.lua", "GoldUI.lua", "PlacesUI.lua", "MobsUI.lua", "RoutesUI.lua", "ResultUI.lua", "UI.lua" })
end

dofile("tests/protected.lua")(W)

return W
