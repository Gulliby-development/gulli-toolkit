-- A fake WoW client for the Gulli-Reminders tests: the shared basics plus buffs, weapon buffs and ammo.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 12, 34 end end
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
    C_Timer = { After = function(d, fn) W.timers[#W.timers + 1] = fn; W.lastDelay = d end,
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

-- W.known: spell ids the player knows; W.auras: buff names; W.weapon = { hasMain, mainMs, hasOff, offMs };
-- W.ammo, W.shards, W.offHand (an item id), W.resting; W.left[name] = seconds left of a buff;
-- W.pet (out), W.dead.
function Fake(spec)
    W.Base(spec)
    W.known, W.auras = spec.known or {}, spec.auras or {}
    W.weapon, W.ammo, W.shards, W.resting = spec.weapon or { false, 0, false, 0 }, spec.ammo or 0, spec.shards or 0, false
    W.offHand, W.ranged = spec.offHand, spec.ranged
    W.form = spec.form or 0
    GetShapeshiftForm = function() return W.form end
    -- W.formSpells: the spells on the stance bar (form i is formSpells[i]).
    local BAR = { WARRIOR = { 2457, 71, 2458 }, PALADIN = { 465 }, PRIEST = { 15473 } }
    W.formSpells = spec.formSpells or BAR[spec.class or "PRIEST"] or {}
    W.forms = spec.forms
    GetNumShapeshiftForms = function() return W.forms or #W.formSpells end
    GetShapeshiftFormInfo = function(i)
        local id = W.formSpells[i]
        if not id then return nil end
        return 1, W.form == i, true, id
    end
    -- W.book[id]: "spell" or "future" (the spellbook lists a spell still to learn too).
    W.book = spec.book or {}
    C_SpellBook = {
        IsSpellKnown = function(id) for _, k in ipairs(W.known) do if k == id then return true end end return false end,
        FindSpellBookSlotForSpell = function(id, _, _, future)
            local kind = W.book[id]
            if kind == "spell" or (kind == "future" and future) then return id, 0 end
        end,
        GetSpellBookItemType = function(slot) return W.book[slot] == "future" and 2 or 1, slot, slot end,
    }
    -- W.names[id]: a spell's name, so two ranks share one (else "Spell<id>").
    W.names = spec.names or {}
    C_Spell = {
        GetSpellName = function(id) return W.names[id] or ("Spell" .. id) end,
        GetSpellTexture = function() return 1 end,
        IsSpellPassive = function(id) return id == 16864 or (spec.passive and spec.passive[id]) == true end,
        GetSpellInfo = function(id)
            if type(id) ~= "string" then return { name = W.names[id] or ("Spell" .. id), spellID = id } end
            for _, k in ipairs(W.known) do
                if (W.names[k] or ("Spell" .. k)) == id then return { name = id, spellID = k } end
            end
        end,
    }
    W.left, W.pet, W.dead = spec.left or {}, spec.pet or false, false
    -- A hunter's pet: W.petSpells = { { spellID =, name =, subName = } } (its spellbook), W.petLevel,
    -- W.petName; W.trainer = { type = 3 (Beast Training), rows = { { name, kind, texture, level, sub } } }
    -- in the retail order of GetTrainerServiceInfo; W.mapId and W.parents[map] for the player's place.
    W.petSpells, W.petLevel, W.petName = spec.petSpells, spec.petLevel or 60, spec.petName or "Rex"
    W.trainer, W.mapId, W.parents, W.zone = nil, spec.mapId, spec.parents or {}, spec.zone
    W.maps, W.waypoint, W.tainted = {}, nil, nil
    Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, TrainerType = { Class = 0, Mount = 1, Tradeskill = 2, Pet = 3 } }
    C_SpellBook.HasPetSpells = function() if W.petSpells then return #W.petSpells, "PET" end end
    local findSlot = C_SpellBook.GetSpellBookItemInfo
    C_SpellBook.GetSpellBookItemInfo = function(i, bank)
        if bank == Enum.SpellBookSpellBank.Pet then return W.petSpells and W.petSpells[i] end
        return findSlot and findSlot(i, bank)
    end
    UnitLevel = function(u)
        if u == "player" then return W.level end
        if u == "pet" then return W.petLevel end
        return 60
    end
    C_Trainer = { GetTrainerType = function() return W.trainer and W.trainer.type or 0 end }
    IsTradeskillTrainer = function() return W.trainer ~= nil and W.trainer.type == 2 end
    GetNumTrainerServices = function() return W.trainer and #W.trainer.rows or 0 end
    GetTrainerServiceInfo = function(i)
        local r = W.trainer.rows[i]
        return r[1], r[2], r[3], r[4], r[5]
    end
    ERR_LEARN_SPELL_S = "You have learned a new spell: %s."
    ERR_LEARN_ABILITY_S = "You have learned a new ability: %s."
    C_Map = {
        GetBestMapForUnit = function() return W.mapId end,
        GetMapInfo = function(m) return { name = "Map" .. m, parentMapID = W.parents[m] } end,
        GetAreaInfo = function(a) return "Area" .. a end,
        SetUserWaypoint = function(point) W.waypoint = point end,
        OpenWorldMap = function(id) W.maps[#W.maps + 1] = id end,
    }
    UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) W.tracked = on end }
    -- An addon's own call of the global taints the map's pins: the tests check nobody makes it.
    OpenWorldMap = function(id) W.tainted = id end
    GetRealZoneText = function() return W.zone end
    GulliRemindersCharDB = spec.cdb
    -- W.secret[name]: the game refuses that aura by index, as in a fight (an error, like the client);
    -- W.byName = false: asking by name finds nothing either.
    W.secret, W.byName = {}, true
    local function aura(n)
        local a = { name = n, expirationTime = W.left[n] and (W.now + W.left[n]) or 0 }
        if n == "Camp Benefits" then a.spellId, a.auraInstanceID = 1229741, 77 end
        return a
    end
    C_UnitAuras = { GetAuraDataByIndex = function(_, i)
        local n = W.auras[i]
        if not n then return nil end
        if W.secret[n] then error("Auras cannot be accessed when secret while tainted") end
        return aura(n)
    end, GetAuraDataBySpellName = function(_, name)
        if not W.byName then return nil end
        for _, n in ipairs(W.auras) do if n == name then return aura(n) end end
    end }
    -- The camp aura's tooltip lines: W.camp = { "First Aid Kit: Stamina increased by 34." }.
    W.camp = spec.camp or {}
    C_TooltipInfo = { GetUnitBuffByAuraInstanceID = function()
        local lines = {}
        for _, t in ipairs(W.camp) do lines[#lines + 1] = { leftText = t } end
        return { lines = lines }
    end }
    SPELL_STAT3_NAME, SPELL_STAT5_NAME = "Stamina", "Spirit"
    SPELL_FAILED_AURA_BOUNCED = "A more powerful spell is already active"
    UnitExists = function(u) if u == "pet" then return W.pet end return true end
    UnitIsDead = function() return false end
    UnitIsDeadOrGhost = function() return W.dead end
    GetWeaponEnchantInfo = function() local w = W.weapon; return w[1], w[2], 0, 0, w[3], w[4], 0, 0 end
    GetInventoryItemCount = function() return W.ammo end
    -- W.mainHand, W.offHand: item ids in the hands; W.sub[id] = the weapon's subclass.
    W.mainHand, W.sub = spec.mainHand == nil and 1 or spec.mainHand, spec.sub or {}
    GetInventoryItemID = function(_, slot)
        if slot == 17 then return W.offHand end
        if slot == 18 then return W.ranged end
        if slot == 16 then return W.mainHand or nil end
        if slot == 13 or slot == 14 then return W.trinkets and W.trinkets[slot] end
    end
    -- W.items[id] = count in the bags; soul shards as before.
    W.items = spec.items or {}
    C_Item = { GetItemCount = function(id, _, uses)
            if id == 6265 then return W.shards end
            local n = W.items[id] or 0
            return uses and n * ((W.charges or {})[id] or 1) or n
        end,
               GetItemInfo = function(id) return "I", nil, 1, 1, 1, "", "", 1, "", 1, 0, id == 99 and 4 or 2, W.sub[id] end,
               GetItemNameByID = function(id) return "Item" .. id end,
               GetItemIconByID = function(id) return "icon" .. id end,
               GetItemSpell = function(id) if W.itemSpells and W.itemSpells[id] then return W.itemSpells[id], 1 end end }
    W.itemSpells = spec.itemSpells or {}
    IsResting = function() return W.resting end
    W.instance, W.group, W.role, W.durability, W.free = spec.instance, spec.group or {}, spec.role, spec.durability, spec.free
    IsInInstance = function() return W.instance ~= nil, W.instance or "none" end
    IsInGroup = function() return #W.group > 0 end
    IsInRaid = function() return false end
    GetNumSubgroupMembers = function() return #W.group end
    UnitClass = function(u)
        if u == "player" then return "C", spec.class or "PRIEST" end
        local m = W.group[tonumber((u or ""):match("%d+") or 0)]
        return "C", m and m.class
    end
    UnitName = function(u)
        if u == "player" then return "Tester" end
        if u == "pet" then return W.pet and W.petName or nil end
        local m = W.group[tonumber((u or ""):match("%d+") or 0)]
        return m and m.name
    end
    UnitIsUnit = function(a, b) return a == b end
    UnitIsConnected = function() return true end
    UnitGroupRolesAssigned = function() return W.role or "NONE" end
    GetInventoryItemDurability = function(slot)
        if W.durability and slot == 1 then return W.durability, 100 end
    end
    C_Container = { GetContainerNumFreeSlots = function(bag) if bag == 0 then return W.free or 20, 0 end return 0, 0 end }
    W.sounds = {}
    PlaySound = function(id) W.sounds[#W.sounds + 1] = id end
    GetCVarBool = function() return false end
    local base = CreateFrame
    CreateFrame = function(kind, name, parent, template)
        local f = base(kind, name, parent, template)
        rawset(f, "_attrs", {})
        rawset(f, "SetAttribute", function(self, k, v) rawget(self, "_attrs")[k] = v end)
        rawset(f, "GetAttribute", function(self, k) return rawget(self, "_attrs")[k] end)
        if name then _G[name] = f end
        return f
    end
    -- A vendor: W.merchant = { { id, price, per, stack } }; W.bought = { { index, n } }.
    W.merchant, W.bought, W.money = spec.merchant, {}, spec.money or 1000000
    MerchantFrame = { IsShown = function() return W.merchant ~= nil end }
    GetMerchantNumItems = function() return W.merchant and #W.merchant or 0 end
    GetMerchantItemID = function(i) return W.merchant[i][1] end
    -- Like the retail client: only C_MerchantFrame.GetItemInfo, no GetMerchantItemInfo.
    GetMerchantItemInfo = nil
    C_MerchantFrame = { GetItemInfo = function(i) local m = W.merchant[i]; return { price = m[2], stackCount = m[3] } end }
    GetMerchantItemMaxStack = function(i) return W.merchant[i][4] end
    BuyMerchantItem = function(i, n) W.bought[#W.bought + 1] = { i, n } end
    GetMoney = function() return W.money end
    -- The panel starts hidden; the tests turn it on unless the spec says otherwise.
    GulliRemindersDB = spec.db or {}
    if GulliRemindersDB.show == nil and not spec.fresh then GulliRemindersDB.show, GulliRemindersDB.hudHidden = true, true end
    return W
end

function W.Keys(list)
    local out = {}
    for _, m in ipairs(list) do out[#out + 1] = m.key end
    return table.concat(out, ",")
end

function Load()
    return W.Load("Gulli-Reminders", { "Locales.lua", "Core.lua", "PetData.lua", "Pets.lua", "Hawks.lua", "Skin.lua", "UI.lua", "HawkBar.lua" })
end

dofile("tests/protected.lua")(W)

return W
