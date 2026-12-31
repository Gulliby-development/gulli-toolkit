-- A fake WoW client for the Gulli-Loot tests: the shared basics plus group loot rolls.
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

-- W.rolls = { [rollID] = { id, quality, bop, canNeed, canGreed } }; W.rolled = { [rollID] = type }.
function Fake(spec)
    W.Base(spec)
    W.rolls, W.rolled, W.confirmed = spec.rolls or {}, {}, {}
    GetLootRollItemInfo = function(r)
        local x = W.rolls[r]
        if not x then return nil end
        return 1, "Item" .. x[1], 1, x[2], x[3], x[4] ~= false, x[5] ~= false, false, 0, 0, 0, 0, x[6] or false
    end
    GetLootRollTimeLeft = function(r) return W.rollLeft and W.rollLeft[r] and W.rollLeft[r] * 1000 end
    C_Loot = { GetLootRollDuration = function() return 60000 end }
    GetActiveLootRollIDs = function() return W.active or {} end
    GetLootRollItemLink = function(r) return "|Hitem:" .. W.rolls[r][1] .. "|h[Item]|h" end
    RollOnLoot = function(r, t) W.rolled[r] = t end
    ConfirmLootRoll = function(r, t) W.confirmed[r] = t end
    StaticPopup_Hide = function() end
    GetCursorInfo = function() return W.cursor and "item", W.cursor end
    ClearCursor = function() W.cursor = nil end
    -- W.items[id] = { class, equip, level, quality, bind, sell }; W.bags[id] = count; W.worn[slot] = item level.
    W.items, W.worn, W.shift, W.raid = spec.items or {}, spec.worn or {}, false, false
    C_Item = {
        GetItemInfoInstant = function(id) local x = W.items[id] or {}; return id, "", "", x[2], 1, x[1] end,
        GetDetailedItemLevelInfo = function(item)
            if type(item) == "string" and item:match("^worn:") then return W.worn[tonumber(item:match("%d+"))] end
            local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
            return W.items[id] and W.items[id][3]
        end,
        GetItemInfo = function(id)
            local x = W.items[id] or {}
            return "Item" .. id, "|Hitem:" .. id .. "|h[Item" .. id .. "]|h", x[4] or 1, x[3], 1, "", "", 1, x[2], 1, x[6] or 1, x[1], 0, x[5] or 0
        end,
        GetItemNameByID = function(id) return "Item" .. id end,
        GetItemCount = function(id) return (W.bags or {})[id] or 0 end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemQualityByID = function(id) return (W.items[id] or {})[4] end,
    }
    GetInventoryItemLink = function(_, slot) if W.worn[slot] then return "worn:" .. slot end end
    CanDualWield = function() return spec.dual ~= false end
    IsShiftKeyDown = function() return W.shift end
    IsAltKeyDown = function() return false end
    IsInRaid = function() return W.raid end
    IsInGroup = function() return W.group or false end
    LOOT_ROLL_WON = "%s won: %s"
    LOOT_ROLL_YOU_WON = "You won: %s"
    LOOT_ITEM_SELF = "You receive loot: %s."
    LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
    W.money = spec.money or 1000
    W.bags = spec.bags or {}
    -- W.quests = { { id, title, { { text, have, need } } } }
    W.quests = spec.quests or {}
    C_QuestLog = {
        GetNumQuestLogEntries = function() return #W.quests end,
        GetInfo = function(i) local q = W.quests[i]; return q and { questID = q[1], title = q[2], isHeader = false } end,
        GetQuestObjectives = function(id)
            for _, q in ipairs(W.quests) do
                if q[1] == id then
                    local out = {}
                    for _, o in ipairs(q[3]) do
                        out[#out + 1] = { type = "item", text = o[1], numFulfilled = o[2], numRequired = o[3], finished = o[2] >= o[3] }
                    end
                    return out
                end
            end
        end,
    }
    GulliFarmTrack = nil
    GetMoney = function() return W.money end
    W.looted, W.lootN = {}, 0
    GetNumLootItems = function() return W.lootN end
    LootSlot = function(i) W.looted[#W.looted + 1] = i end
    GetCVarBool = function() return true end
    IsModifiedClick = function() return false end
    ConfirmLootSlot = function(slot) W.confirmedSlot = slot end
    -- The loot window: W.slots[i] = { icon, name, count, quality, locked, coin }.
    W.slots = spec.slots or {}
    GetLootSlotInfo = function(i)
        local x = W.slots[i]
        if not x then return nil end
        return x[1], x[2], x[3] or 1, nil, x[4] or 1, x[5] or false, false, nil, true, x[6] or false
    end
    GetLootRollTimeLeft = function(r) return W.rollLeft and W.rollLeft[r] and W.rollLeft[r] * 1000 end
    C_Loot = { GetLootRollDuration = function() return 60000 end }
    GetActiveLootRollIDs = function() return W.active or {} end
    GetLootSlotLink = function(i) return "|Hitem:" .. i .. "|h[Slot]|h" end
    CloseLoot = function() W.closedLoot = (W.closedLoot or 0) + 1 end
    UISpecialFrames = {}
    LootFrame = { events = { LOOT_OPENED = true }, shown = false }
    function LootFrame:RegisterEvent(e) self.events[e] = true end
    function LootFrame:IsEventRegistered(e) return self.events[e] == true end
    function LootFrame:UnregisterEvent(e) self.events[e] = nil end
    function LootFrame:IsShown() return self.shown end
    function LootFrame:Hide() self.shown = false end
    GroupLootContainer = { points = {}, scale = 1 }
    function GroupLootContainer:ClearAllPoints() self.points = {} end
    function GroupLootContainer:SetPoint(...) self.points[#self.points + 1] = { ... }; if self.hook then self.hook() end end
    function GroupLootContainer:SetScale(k) self.scale = k end
    function GroupLootContainer:IsProtected() return false end
    hooksecurefunc = function(a, b, c)
        if a == GroupLootContainer and b == "SetPoint" then GroupLootContainer.hook = c end
    end
    GulliLootDB = spec.db
    return W
end

function Load()
    return W.Load("Gulli-Loot", { "Locales.lua", "Core.lua", "Skin.lua", "UI.lua", "Window.lua", "Feed.lua", "Rolls.lua", "RollWindow.lua", "Real.lua" })
end

dofile("tests/protected.lua")(W)

return W
