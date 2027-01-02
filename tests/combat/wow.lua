-- A fake WoW client for the Gulli-Combat tests: the shared basics plus spells, talents, swings,
-- cooldowns, the game's aura containers, trinkets and weapons.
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
        if k == "SetAttribute" then return function(_, n, v) rawget(t, "_attr")[n] = v end end
        if k == "GetAttribute" then return function(_, n) return rawget(t, "_attr")[n] end end
        if k == "GetName" then return function() return rawget(t, "_name") end end
        if k == "RegisterEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
        if k == "UnregisterEvent" then return function(_, e) rawget(t, "_events")[e] = nil end end
        if k == "SetAlpha" then return function(_, v) rawset(t, "_alpha", v) end end
        if k == "SetValue" then return function(_, v) rawset(t, "_value", v) end end
        if k == "SetWidth" then return function(_, v) rawset(t, "_width", v) end end
        if k == "SetTexture" then return function(_, v) rawset(t, "_texture", v) end end
        if k == "SetCooldownFromDurationObject" then return function(_, d) rawset(t, "_duration", d) end end
        if k == "SetCooldown" then return function(_, a, b) rawset(t, "_cooldown", { a, b }) end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "GetCenter" then return function() return 100, 100 end end
        if k == "GetEffectiveScale" then return function() return 1 end end
        if k == "WrapScript" then return function(_, b, script, code) rawset(b, "_wrapped", code) end end
        if k == "RegisterUnitEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
        if k == "UnregisterAllEvents" then return function() rawset(t, "_events", {}) end end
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
    CreateFrame = function(kind, name, parent)
        local f = stub()
        rawset(f, "_kind", kind)
        rawset(f, "_parent", parent)
        if kind == "AuraContainer" then W.Container(f) end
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

-- A value the game hides from an addon: anything but handing it on raises an error.
local hidden = setmetatable({}, { __mode = "k" })
function W.Hidden()
    local bad = function() error("a hidden value was used", 2) end
    local v = setmetatable({}, { __add = bad, __sub = bad, __mul = bad, __div = bad, __lt = bad, __le = bad,
        __concat = bad, __unm = bad, __index = bad, __call = bad, __tostring = bad })
    hidden[v] = true
    return v
end

-- The game's aura container: remembers what it was asked to show; nothing in a fight.
function W.Container(f)
    W.containers[#W.containers + 1] = f
    local function out(what) if W.combat then error(what .. " in a fight") end end
    rawset(f, "SetAuraProcessingPolicy", function() end)
    rawset(f, "SetUnit", function(_, u) out("SetUnit"); rawset(f, "unit", u); return true end)
    rawset(f, "SetEnabled", function(_, on) out("SetEnabled"); rawset(f, "on", on) end)
    local function add(_, _, filter, o)
        out("a slot")
        rawset(f, "filter", filter); rawset(f, "ids", o.candidateFilters.includeSpellIDs); rawset(f, "many", o.maxFrameCount)
        o.initializeFrame(stub())
        return stub()
    end
    rawset(f, "AddAuraSlot", add); rawset(f, "AddAuraGroup", add)
    rawset(f, "on", true)
    rawset(f, "UpdateAllAuras", function() rawset(f, "reads", (rawget(f, "reads") or 0) + 1) end)
end

-- spec: class, tree (the talent tab with the most points), spells (id -> true, known), usable
-- (id -> { yes, short }), hide (true: every answer of a fight is hidden), power, target ({ boss,
-- friend }), boss (a boss frame is there), group (unit -> role), worn (slot -> item), bags (item ->
-- count), db, cdb, reminders (Gulli Reminders' saves).
function Fake(spec)
    W.Base(spec)
    W.containers, W.sounds, W.cvars, W.bindings, W.equipped = {}, {}, { showSwingTimer = "1" }, {}, {}
    W.spells, W.usable, W.hide = spec.spells or {}, spec.usable or {}, spec.hide
    W.tree, W.target, W.boss, W.group = spec.tree, spec.target, spec.boss, spec.group or {}
    W.worn, W.bags = spec.worn or {}, spec.bags or {}
    local class = spec.class or "PALADIN"
    UnitClass = function() return class, class end
    issecretvalue = function(v) return hidden[v] == true end
    UnitAffectingCombat = function() return W.combat end
    C_SpecializationInfo = { GetSpecializationInfo = function(i)
        return i, "Tab" .. i, "", nil, nil, nil, i == W.tree and 31 or 0
    end }
    -- the second value of the retail answer is the name, the seventh the points spent
    C_SpecializationInfo.GetSpecializationInfo = function(i)
        return i, "Tab" .. i, "", "icon", "DAMAGER", 1, i == W.tree and 31 or 0
    end
    C_SpellBook = { IsSpellKnown = function(id) return W.spells[id] == true end }
    C_Spell = {
        GetSpellName = function(id) return "Spell" .. id end,
        GetSpellTexture = function(id) return "icon" .. id end,
        GetSpellInfo = function(name) local id = tonumber(tostring(name):match("%d+")); return { spellID = id } end,
        GetSpellCooldown = function()
            if W.hide and W.combat then return { isActive = false, startTime = W.Hidden(), duration = W.Hidden() } end
            return { isActive = false, isOnGCD = false, startTime = 0, duration = 0 }
        end,
        IsSpellInRange = function() return true end,
        GetSpellCooldownDuration = function(id) return { spell = id } end,
        IsSpellUsable = function(id) local u = W.usable[id] or { true, false }; return u[1], u[2] end,
    }
    C_AddOns = { IsAddOnLoaded = function() return false end, LoadAddOn = function(n) W.loaded = n; return true end }
    C_Secrets = { ShouldAurasBeSecret = function() return W.combat end }
    CustomAuraContainerAuraProcessingPolicy = { None = 0 }
    Enum = { UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 }, LuaCurveType = { Step = 1 } }
    C_UnitAuras = {
        AddAuraSound = function(trigger, o)
            assert(not W.combat, "a sound registered in a fight")
            W.sounds[#W.sounds + 1] = { trigger = trigger, unit = o.unitToken, id = o.spellID, file = o.soundFileID }
            return #W.sounds
        end,
        RemoveAuraSound = function(i) W.sounds[i].gone = true end,
        GetPlayerAuraBySpellID = function() if W.hide and W.combat then return W.Hidden() end end,
    }
    C_CurveUtil = { CreateCurve = function() return stub() end }
    UnitPower = function() if W.hide and W.combat then return W.Hidden() end return spec.power or 50 end
    UnitPowerMax = function() if W.hide and W.combat then return W.Hidden() end return 100 end
    UnitPowerPercent = function() if W.hide and W.combat then return W.Hidden() end return 0 end
    GetComboPoints = function() if W.hide and W.combat then return W.Hidden() end return 0 end
    GetShapeshiftFormID = function() return spec.form end
    GetUnitSpeed = function() return 0 end
    UnitIsDead = function() return false end
    UnitGUID = function() if W.hide and W.combat then return W.Hidden() end return W.target and "Creature-1" or nil end
    UnitCreatureType = function() return "Humanoid", 7 end
    UnitPowerType = function() return spec.powerType or 0 end
    UnitExists = function(u)
        if u == "target" then return W.target ~= nil elseif u == "boss1" then return W.boss == true end
        return u == "player" or W.group[u] ~= nil
    end
    UnitCanAttack = function() return W.target ~= nil and not W.target.friend end
    UnitClassification = function() return W.target and W.target.boss and "worldboss" or "normal" end
    UnitIsUnit = function() return false end
    UnitIsDeadOrGhost = function() return W.dead == true end
    UnitGroupRolesAssigned = function(u) return W.group[u] or "NONE" end
    GetPartyAssignment = function() return false end
    IsInRaid = function() return spec.raid == true end
    C_CVar = { GetCVar = function(n) return W.cvars[n] end, SetCVar = function(n, v) W.cvars[n] = v; return true end }
    GetInventoryItemID = function(_, slot) return W.worn[slot] end
    GetInventoryItemCooldown = function() if W.hide and W.combat then return W.Hidden(), W.Hidden(), 1 end return 0, 0, 1 end
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
        GetContainerNumFreeSlots = function() return 4, 0 end,
        GetContainerItemID = function(bag, slot) return bag == 0 and W.BagList()[slot] or nil end,
        GetContainerItemInfo = function(bag, slot)
            local id = bag == 0 and W.BagList()[slot]
            return id and { itemID = id, stackCount = 1, hyperlink = "|Hitem:" .. id .. "|h", quality = 2 } or nil
        end,
    }
    C_Item = {
        GetItemIconByID = function(id) return "item" .. id end,
        GetItemInfoInstant = function(id) return id, "", "", id >= 900 and "INVTYPE_TRINKET" or "INVTYPE_WEAPON" end,
        EquipItemByName = function(id, slot)
            assert(not W.combat, "equipping in a fight")
            W.equipped[#W.equipped + 1] = id .. "@" .. slot
            local was = W.worn[slot]
            W.worn[slot] = id; W.bags[id] = nil
            local other = slot == 13 and 14 or slot == 14 and 13
            if other and W.worn[other] == id then W.worn[other] = was; W.Fire("PLAYER_EQUIPMENT_CHANGED", other)
            elseif was then W.bags[was] = 1 end
            W.Fire("PLAYER_EQUIPMENT_CHANGED", slot)
        end,
    }
    C_ChatInfo = { RegisterAddonMessagePrefix = function(p) W.prefixes = (W.prefixes or "") .. p .. " " end }
    IsInGroup = function() return true end
    SetOverrideBindingClick = function(owner, _, key, name) W.bindings[key] = name; W.boundBy[key] = owner end
    W.boundBy = {}
    ClearOverrideBindings = function(owner) for k, o in pairs(W.boundBy) do if o == owner then W.bindings[k], W.boundBy[k] = nil, nil end end end
    IsAltKeyDown, IsControlKeyDown, IsShiftKeyDown = function() return false end, function() return false end, function() return false end
    GetTotemInfo = function() if W.hide and W.combat then return W.Hidden(), W.Hidden(), W.Hidden(), W.Hidden(), W.Hidden() end return false end
    dofile("tests/fakeapis.lua").Reminders(spec.reminders)
    GulliCombatDB, GulliCombatCharDB = spec.db, spec.cdb
    return W
end

function W.BagList()
    local out = {}
    for id in pairs(W.bags) do out[#out + 1] = id end
    table.sort(out)
    return out
end

-- The fight starts and ends as the game tells it: the event comes before the lockdown.
function W.Fight() W.Fire("PLAYER_REGEN_DISABLED"); W.combat = true end
function W.Peace() W.combat = false; W.Fire("PLAYER_REGEN_ENABLED") end
function W.Cast(id) W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-" .. id .. "-0", id) end

W.FILES = {}
for line in io.lines("Gulli-Combat/Gulli-Combat.toc") do
    local f = line:gsub("\r", ""):match("^([%w\\]+%.lua)$")
    if f and f ~= "Game.lua" then W.FILES[#W.FILES + 1] = (f:gsub("\\", "/")) end
end
function Load()
    local ns = W.Load("Gulli-Combat", W.FILES)
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    return ns
end

dofile("tests/protected.lua")(W)

return W
