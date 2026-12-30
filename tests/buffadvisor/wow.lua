-- A fake WoW client for the Gulli-BuffAdvisor tests: the shared basics plus the bags, the
-- player's and the group's buffs, the talent tabs and the instance.
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return 400 end end
        if k == "GetHeight" then return function() return 300 end end
        if k == "GetStringWidth" or k == "GetValue" then return function() return 0 end end
        if k == "GetEffectiveScale" or k == "GetScale" then return function() return 1 end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "GetCenter" then return function() return 100, 100 end end
        if k == "IsVisible" then return function() return rawget(t, "_shown") == true end end
        if k == "IsOwned" then return function() return false end end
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
        if k == "SetFrameRef" then return function(_, n, f) rawget(t, "_attr")["frameref-" .. n] = f end end
        if k == "Execute" then return function(self, body) return W.Restricted(self, body) end end
        if k == "RegisterEvent" then return function(_, e) rawget(t, "_events")[e] = true end end
        if k == "UnregisterEvent" then return function(_, e) rawget(t, "_events")[e] = nil end end
        return function() return stub() end
    end })
end
W.stub = stub

-- Runs a secure snippet the way the restricted environment does: frame handles with only the
-- calls the game gives them, and PlayerInCombat. The game's auto hide is kept on the frame
-- (_autohide) and runs through W.AutoHide.
local function handle(f)
    if type(f) ~= "table" then return nil end
    local h = {}
    function h:Show() f:Show() end
    function h:Hide() f:Hide() end
    function h:IsShown() return f:IsShown() end
    function h:GetAttribute(n) return f:GetAttribute(n) end
    function h:GetFrameRef(n) return handle(f:GetAttribute("frameref-" .. n)) end
    function h:RegisterAutoHide(d) rawset(f, "_autohide", assert(tonumber(d))) end
    function h:UnregisterAutoHide() rawset(f, "_autohide", nil) end
    function h:AddToAutoHide(o) assert(o, "a handle"); rawset(f, "_autohideWith", true) end
    return h
end
function W.Restricted(f, body, ...)
    local fn = assert(loadstring("local self = ...\n" .. body))
    setfenv(fn, { PlayerInCombat = function() return W.combat end })
    return W.SecureRun(fn, handle(f), ...)
end
-- The mouse comes onto a frame: the template's secure _onenter first, then the hooked script.
function W.Enter(f)
    local body = f:GetAttribute("_onenter")
    if body then W.Restricted(f, body) end
    local on = f:GetScript("OnEnter")
    if on then on(f, true) end
end
-- The game's auto hide: the mouse is off the frame (and what was added to it) long enough.
function W.AutoHide(f)
    if not rawget(f, "_autohide") then return end
    rawset(f, "_autohide", nil)
    W.SecureRun(function() f:Hide() end)
end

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
    CreateFrame = function(_, name, parent)
        local f = stub()
        rawset(f, "_parent", parent)
        rawset(f, "_events", {})
        rawset(f, "_attr", {})
        rawset(f, "_name", name)
        W.frames[#W.frames + 1] = f
        return f
    end
    UIParent, GameTooltip, UISpecialFrames = stub(), stub(), {}
    -- like the game: a tooltip's title is a text, anything else is an error
    rawset(GameTooltip, "SetText", function(self, text)
        if type(text) ~= "string" and type(text) ~= "number" then error("bad argument #1 to 'SetText'", 2) end
        rawset(self, "_title", text)
    end)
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

-- spec: class, level, items (item id -> count in the bags), auras (unit -> list of { name, left }
-- or W.SECRET for a hidden one), weapon ({ main = seconds, off = seconds }), worn, instance
-- ("raid", "party" or nil), raid (list of { name, class, group }), party, tabs, hiding (the game
-- hides auras), prices (item id -> copper), db, cdb, hub, target (npc id).
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
function Fake(spec)
    spec = spec or {}
    W.Base(spec)
    W.items, W.auras, W.weapon, W.worn = spec.items or {}, spec.auras or {}, spec.weapon or {}, spec.worn or {}
    W.toasts, W.notes, W.tips, W.chat, W.lists = {}, {}, {}, {}, {}
    W.instance, W.raid, W.party, W.hiding = spec.instance, spec.raid, spec.party, spec.hiding
    W.calls = 0
    W.SECRET = W.SECRET or {}
    issecretvalue = function(v) return v == W.SECRET end
    UnitClass = function(u)
        local c = spec.class or "WARRIOR"
        if W.raid and type(u) == "string" then
            local i = tonumber(u:match("^raid(%d+)$"))
            if i and W.raid[i] then c = W.raid[i].class or c end
        end
        return "Class", c, CLASS_ID[c]
    end
    LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
        PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
    GetInventoryItemID = function(_, slot) return W.worn[slot] end
    GetWeaponEnchantInfo = function()
        local m, o = W.weapon.main, W.weapon.off
        if m == W.SECRET then return W.SECRET, W.SECRET, nil, nil, W.SECRET, W.SECRET end
        return m ~= nil, m and m * 1000 or nil, nil, nil, o ~= nil, o and o * 1000 or nil
    end
    C_Spell = { GetSpellName = function(id) return "Spell" .. id end }
    -- an item's buff has the item's own name here: "Buff<id>"
    C_Item = {
        GetItemNameByID = function(id) W.calls = W.calls + 1; return "Item" .. id end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemCount = function(id, _, uses)
            W.calls = W.calls + 1
            local n = W.items[id] or 0
            return uses and n * ((W.charges or {})[id] or 1) or n
        end,
        GetItemSpell = function(id) if (W.noSpell or {})[id] then return nil end return "Buff" .. id, id end,
        GetItemInfoInstant = function(id) return id, "Weapon", "", "", "icon", 2, (spec.weaponSub or {})[id] or 7 end,
        RequestLoadItemDataByID = function() end,
    }
    C_UnitAuras = { GetAuraDataByIndex = function(unit, i)
        W.calls = W.calls + 1
        local list = W.auras[unit] or {}
        local a = list[i]
        if a == nil then return nil end
        if a == W.SECRET then error("secret aura") end
        return { name = a.name, icon = a.icon, expirationTime = a.left and (W.now + a.left) or 0 }
    end }
    C_Secrets = { ShouldAurasBeSecret = function() if W.hiding == W.SECRET then return W.SECRET end return W.hiding and true or false end }
    IsInInstance = function() return W.instance ~= nil, W.instance or "none" end
    IsInRaid = function() return W.raid ~= nil end
    LE_PARTY_CATEGORY_INSTANCE = 2
    IsInGroup = function(category)
        if category == 2 then return W.queued == true end
        return W.raid ~= nil or W.party ~= nil
    end
    GetNumGroupMembers = function() return W.raid and #W.raid or (W.party and #W.party + 1) or 0 end
    GetRaidRosterInfo = function(i)
        local m = W.raid and W.raid[i]
        if not m then return nil end
        return m.name, 0, m.group or 1, 60, "Class", m.class or "WARRIOR"
    end
    UnitExists = function(u)
        if u == "player" then return true end
        if u == "target" then return spec.target ~= nil end
        local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
        if i then return W.raid ~= nil and W.raid[i] ~= nil end
        i = type(u) == "string" and tonumber(u:match("^party(%d+)$"))
        if i then return W.party ~= nil and W.party[i] ~= nil end
        return false
    end
    UnitIsUnit = function(a, b)
        if a == b then return true end
        local i = type(a) == "string" and tonumber(a:match("^raid(%d+)$"))
        return i ~= nil and b == "player" and W.raid ~= nil and W.raid[i] ~= nil and W.raid[i].me == true
    end
    UnitName = function(u)
        if u == "player" then return spec.name or "Tester" end
        local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
        if i and W.raid and W.raid[i] then return W.raid[i].name end
        i = type(u) == "string" and tonumber(u:match("^party(%d+)$"))
        if i and W.party and W.party[i] then return W.party[i].name end
    end
    UnitGUID = function(u)
        if u == "target" and spec.target then return "Creature-0-1-2-3-" .. spec.target .. "-0000000000" end
        if u == "player" then return "Player-1-00000001" end
        if u == "boss1" and W.boss then return "Creature-0-1-2-3-" .. W.boss .. "-0000000000" end
    end
    W.boss, W.dead, W.cooldowns, W.restock = spec.boss, false, spec.cooldowns or {}, {}
    -- item -> { start, length }, as the game gives a cooldown
    C_Container = { GetItemCooldown = function(id)
        local c = W.cooldowns[id]
        if c then return c[1], c[2], 1 end
        return 0, 0, 1
    end }
    GulliRestock = spec.restock and { api = 1, Add = function(id, n) W.restock[#W.restock + 1] = { id, n }; return true end } or nil
    UnitIsDeadOrGhost = function() return W.dead end
    local function member(u)
        local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
        return i and W.raid and W.raid[i] or {}
    end
    UnitIsConnected = function(u) return not member(u).offline end
    UnitIsVisible = function(u)
        if member(u).sight ~= nil then return member(u).sight end
        return true
    end
    C_SpecializationInfo = {
        GetSpecialization = function() return nil end,
        GetSpecializationInfo = function(i) return i, "Tab" .. i, "", "icon", "DAMAGER", 1, (spec.tabs or {})[i] or 0 end,
    }
    -- professions: spec.eng is the Engineering rank (slot 2; slot 1 is empty, as for a character
    -- with one profession)
    GetProfessions = function() return nil, spec.eng and 2 or nil end
    GetProfessionInfo = function(i) if i == 2 then return "Engineering", "icon", W.eng or spec.eng, 300, 0, 0, 202 end end
    W.eng = spec.eng
    -- the weapon's tooltip: W.enchants[inventory slot] = { "Instant Poison VI", ... }
    W.enchants = spec.enchants or {}
    ITEM_ENCHANT_TIME_LEFT_MIN = "%s (%d min)"
    C_TooltipInfo = { GetInventoryItem = function(_, inv)
        local list = W.enchants[inv]
        if list == nil then return nil end
        local lines = { { leftText = "A weapon" } }
        for _, n in ipairs(list) do lines[#lines + 1] = { leftText = n .. " (25 min)" } end
        return { lines = lines }
    end }
    GetCVarBool = function() return false end
    SendChatMessage = function(text, channel, _, to) W.chat[#W.chat + 1] = { text, channel, to } end
    C_ChatInfo = nil
    Auctionator = spec.auctionator and { API = { v1 = {
        CreateShoppingList = function(_, name, terms) W.lists[#W.lists + 1] = { name, terms } end,
        GetAuctionPriceByItemID = function(_, id) return (spec.prices or {})[id] end } } } or nil
    GulliAuction, AuxForeverAPI, NaowhForever, TSM_API, Hammerprice, AucAdvanced, ForeverProfiteer = nil, nil, nil, nil, nil, nil, nil
    GulliHUD, GulliDungeonJournal, GulliChores, GulliCraftProfit, GulliBuffAdvisor = nil, nil, nil, nil, nil
    GulliBuffAdvisorDB = spec.db
    GulliBuffAdvisorCharDB = spec.cdb
    if spec.hub then
        GulliToolkit = { Register = function(t) W.registered = t end,
                         Notify = function(key, text) W.notes[#W.notes + 1] = { key, text } end }
    end
    return W
end

W.FILES = { "Locales.lua", "Data.lua", "Core.lua", "Plan.lua", "Skin.lua", "Book.lua", "UI.lua", "Hud.lua" }
function Load()
    local ns = W.Load("Gulli-BuffAdvisor", W.FILES)
    ns.Skin.Toast = function(o) W.toasts[#W.toasts + 1] = o end
    return ns
end

dofile("tests/protected.lua")(W)

return W
