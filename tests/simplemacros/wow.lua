-- A fake WoW client for the Gulli-SimpleMacros tests: the shared basics plus spells, forms, talents and the macro list.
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

REAGENT_BAG = 5   -- WoW Forever's reagent bag, after the four bag slots
-- W.slots = { { bag, slot, id, count, quality, noValue } }; W.prices = { [id] = copper }.
-- W.repair = { cost, guild = true/false, limit }; W.sold lists ids; W.repaired = "guild"|"own".

-- spec: class, known (spell ids), names (id -> name; else "Spell <id>"), forms (spell ids in
-- order), items (id -> count), points (talent points per tab), macros ({ name, body }), long
-- (every name this many bytes, Cyrillic letters), icons (id -> texture, for the previews).
function Fake(spec)
    W.Base(spec)
    W.known = {}
    for _, id in ipairs(spec.known or {}) do W.known[id] = true end
    W.names = spec.names or {}
    W.forms = spec.forms or {}
    W.items = spec.items or {}
    W.itemNames = spec.itemNames or {}
    W.points = spec.points or { 0, 0, 0 }
    W.macros, W.writes, W.picked = {}, 0, nil
    for _, m in ipairs(spec.macros or {}) do W.macros[#W.macros + 1] = { name = m[1], body = m[2] } end
    local function name(id)
        if W.names[id] then return W.names[id] end
        if spec.unknownNames and spec.unknownNames[id] then return nil end
        if spec.long then return ("Ж"):rep(math.floor(spec.long / 2)) end
        return "Spell " .. id
    end
    C_Spell = {
        GetSpellName = name,
        GetSpellTexture = function(id) return (spec.icons and spec.icons[id]) or ("tex" .. id) end,
        GetSpellSubtext = function() return "Rank 1" end,
    }
    -- W.future: spells the book lists as still to learn (id -> true)
    W.future = spec.future or {}
    C_SpellBook = {
        IsSpellKnownOrInSpellBook = function(id) return W.known[id] == true or W.future[id] == true end,
        IsSpellKnown = function(id) return W.known[id] == true end,
        FindSpellBookSlotForSpell = function(id, _, _, future)
            if W.known[id] or (future and W.future[id]) then return 1, 0 end
        end,
    }
    -- the pet: spec.pet = { level, eats = { id = true } }, spec.itemLevels = { id = level }
    W.pet = spec.pet
    W.itemLevels = spec.itemLevels or {}
    UnitExists = function(u) if u == "pet" then return W.pet ~= nil end return u == "player" end
    local unitLevel = UnitLevel
    UnitLevel = function(u) if u == "pet" then return W.pet and W.pet.level end return unitLevel(u) end
    C_PetInfo = { CanPetEatItem = function(id) return W.pet ~= nil and W.pet.eats[id] == true end }
    -- the bags: every item of W.items in a slot of its own, the last in the reagent bag (5)
    C_Container = {
        GetContainerNumSlots = function(bag) return bag <= (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4) and 16 or 0 end,
        GetContainerItemID = function(bag, slot)
            local ids = {}
            for id, n in pairs(W.items) do if n > 0 then ids[#ids + 1] = id end end
            table.sort(ids)
            if bag == 5 then return slot == 1 and ids[#ids] or nil end
            local i = bag * 16 + slot
            if i < #ids then return ids[i] end
        end,
    }
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    C_Item = {
        GetItemInfo = function(id)
            if not W.itemLevels[id] then return nil end
            return "Item " .. id, "link", 1, W.itemLevels[id], 1
        end,
        GetItemCount = function(id) return W.items[id] or 0 end,
        GetItemNameByID = function(id) return (W.itemNames and W.itemNames[id]) or ("Item " .. id) end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemSubClassInfo = function(c, s) return "Sub" .. c .. "-" .. s end,
    }
    GetNumShapeshiftForms = function() return #W.forms end
    GetShapeshiftFormInfo = function(i) return "icon", false, true, W.forms[i] end
    C_SpecializationInfo = {
        GetSpecializationInfo = function(i) return i, "Tab" .. i, "", "icon", "DAMAGER", 1, W.points[i] or 0 end,
    }
    MAX_CHARACTER_MACROS, MAX_ACCOUNT_MACROS, MacroFrame = 30, 120, nil
    W.general = spec.general or {} -- the account's macros ({ name =, body = }), found first by name
    local BASE = 120
    local function write()
        assert(not W.combat, "a macro was written in combat")
        W.writes = W.writes + 1
    end
    -- W.unloaded: the game does not have the character's macros yet
    GetNumMacros = function() return #W.general, W.unloaded and 0 or #W.macros end
    local function at(idx)
        if idx <= BASE then return W.general[idx] end
        return not W.unloaded and W.macros[idx - BASE] or nil
    end
    GetMacroInfo = function(idx) local m = at(idx); if m then return m.name, m.icon, m.body end end
    GetMacroIndexByName = function(n)
        for i, m in ipairs(W.general) do if m.name == n then return i end end
        if W.unloaded then return 0 end
        for i, m in ipairs(W.macros) do if m.name == n then return BASE + i end end
        return 0
    end
    GetMacroBody = function(idx) local m = at(idx); return m and m.body end
    CreateMacro = function(n, icon, body, perChar)
        write()
        assert(perChar, "only character macros")
        assert(#n <= 16, "name too long: " .. n)
        assert(#body <= 255, "body too long")
        if #W.macros >= 30 then error("no room") end
        W.macros[#W.macros + 1] = { name = n, icon = icon, body = body }
        return BASE + #W.macros
    end
    EditMacro = function(idx, n, icon, body)
        write()
        assert(idx > BASE, "a general macro was written")
        local m = W.macros[idx - BASE]
        if n then m.name = n end
        if icon then m.icon = icon end
        if body then m.body = body end
    end
    DeleteMacro = function(idx) write(); table.remove(W.macros, idx - BASE) end
    PickupMacro = function(idx) W.picked = idx end
    GulliSimpleMacrosDB, GulliSimpleMacrosCharDB = spec.db, spec.cdb
    return W
end

-- The macro of this name, or nil.
function W.Macro(n)
    for _, m in ipairs(W.macros) do if m.name == n then return m end end
end

function W.Drain()
    for _ = 1, 100 do
        if #W.timers == 0 then return end
        W.RunTimers()
    end
end

function Load()
    local ns = W.Load("Gulli-SimpleMacros", { "Locales.lua", "Data.lua", "Core.lua", "Skin.lua", "UI.lua" })
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Drain()
    return ns
end

dofile("tests/protected.lua")(W)

return W
