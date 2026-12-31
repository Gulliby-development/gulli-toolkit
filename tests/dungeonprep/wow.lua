-- A fake WoW client for the Gulli-DungeonPrep tests: the shared basics plus quests, bags and gear.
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

-- spec.items: { [id] = { name, quality, ilvl, equipLoc, classID, subclassID } }; spec.counts: item id -> count;
-- spec.worn: { [slot] = item id }; spec.instance = "party"|"none"; spec.complete: quest id set;
-- spec.party: { { name, quests = { [id] = true } } }; spec.ammo; spec.className.
-- spec.done / spec.active: quest id sets; spec.raceID, spec.classID; spec.bags: { [bag] = { size, slots } };
-- spec.durability: { [slot] = { cur, max } }; spec.hearth = { start, duration }.
function Fake(spec)
    W.Base(spec)
    W.done, W.active = spec.done or {}, spec.active or {}
    GulliDungeonPrepDB = spec.db
    UnitRace = function() return "Human", "Human", spec.raceID or 1 end
    UnitGUID = function(unit) if unit == "player" then return spec.guid or "Player-1-00000001" end return W.guids and W.guids[unit] or nil end
    UnitClass = function() return "Warrior", spec.className or "WARRIOR", spec.classID or 1 end
    W.complete, W.instance, W.shared = spec.complete or {}, spec.instance or "none", {}
    local party = spec.party or {}
    W.watched = {}
    C_QuestLog = {
        IsQuestFlaggedCompleted = function(id) return W.done[id] == true end,
        IsOnQuest = function(id) return W.active[id] == true end,
        IsComplete = function(id) return W.complete[id] == true end,
        GetTitleForQuestID = function() return nil end,
        GetQuestObjectives = function(id)
            return (spec.objectives or {})[id] or {}
        end,
        GetQuestWatchType = function(id) return W.watched[id] end,
        AddQuestWatch = function(id) W.watched[id] = 0 end,
        RemoveQuestWatch = function(id) W.watched[id] = nil end,
        IsUnitOnQuest = function(unit, id)
            local m = party[tonumber(unit:match("party(%d)") or 0)]
            return m ~= nil and m.quests[id] == true
        end,
        SetSelectedQuest = function(id) W.selectedQuest = id end,
    }
    IsInGroup = function() return #party > 0 end
    UnitExists = function(unit) return party[tonumber(unit:match("party(%d)") or 0)] ~= nil end
    UnitName = function(unit)
        local m = party[tonumber((unit or ""):match("party(%d)") or 0)]
        if m then return m.name end
        if unit == "player" then return "Tester" end
    end
    QuestLogPushQuest = function() W.shared[#W.shared + 1] = W.selectedQuest end
    IsInInstance = function() return W.instance ~= "none", W.instance end
    GetQuestLogRewardXP = function(id) return id == 168 and 1450 or 0 end
    GetQuestLogRewardMoney = function(id) return id == 168 and 2500 or 0 end
    GetInventoryItemCount = function(_, slot) return slot == 0 and (spec.ammo or 0) or 0 end
    local items, counts, worn = spec.items or {}, spec.counts or {}, spec.worn or {}
    GetInventoryItemLink = function(_, slot) return worn[slot] end
    TomTom = spec.tomtom and { AddWaypoint = function(_, map, x, y, opts) W.tomtom = { map, x, y, opts.title } end } or nil
    -- spec.map: { best = uiMapID, maps = { [id] = { name, mapType, parentMapID } }, pos = { x, y } }.
    local map = spec.map or {}
    W.pins = {}
    C_Map = {
        GetAreaInfo = function(id) return spec.areas and spec.areas[id] end,
        GetBestMapForUnit = function() return map.best end,
        GetMapInfo = function(id)
            local m = map.maps and map.maps[id]
            return m and { mapID = id, name = m[1], mapType = m[2], parentMapID = m[3] or 0 }
        end,
        GetPlayerMapPosition = function()
            if map.pos then return { GetXY = function() return map.pos[1], map.pos[2] end } end
        end,
        GetMapChildrenInfo = function(parent)
            local out = {}
            for id, m in pairs(map.maps or {}) do
                if m[3] == parent then out[#out + 1] = { mapID = id, name = m[1], mapType = m[2] } end
            end
            return out
        end,
        SetUserWaypoint = function(p) W.pins[#W.pins + 1] = p; W.way = p end,
        ClearUserWaypoint = function() W.way = nil end,
        GetUserWaypoint = function() return W.way and { uiMapID = W.way.map, position = { x = W.way.x, y = W.way.y } } end,
    }
    UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { map = id, x = x, y = y } end }
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
    local bags = spec.bags or {}
    C_Container = {
        GetContainerNumSlots = function(b) return bags[b] and bags[b].size or 0 end,
        GetContainerNumFreeSlots = function(b)
            local x = bags[b]
            if not x then return 0, 0 end
            local used = 0
            for _ in pairs(x.slots) do used = used + 1 end
            return x.size - used, 0
        end,
        GetContainerItemInfo = function(b, s)
            local x = bags[b] and bags[b].slots[s]
            return x and { itemID = x[1], stackCount = x[2] }
        end,
        GetItemCooldown = function() return (spec.hearth or {})[1] or 0, (spec.hearth or {})[2] or 0 end,
    }
    -- the game's names of the item kinds the Loot page shows
    local SUB = { [2] = { [0] = "One-Handed Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns",
                          [4] = "One-Handed Maces", [5] = "Two-Handed Maces", [6] = "Polearms", [7] = "One-Handed Swords",
                          [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers",
                          [18] = "Crossbows", [19] = "Wands" },
                  [9] = { [0] = "Book", [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering",
                          [4] = "Blacksmithing", [5] = "Cooking", [6] = "Alchemy", [7] = "First Aid",
                          [8] = "Enchanting", [9] = "Fishing" } }
    for k, v in pairs({ HEAD = "Head", NECK = "Neck", SHOULDER = "Shoulder", CHEST = "Chest", ROBE = "Chest",
                        WAIST = "Waist", LEGS = "Legs", FEET = "Feet", WRIST = "Wrist", HAND = "Hands",
                        FINGER = "Finger", TRINKET = "Trinket", CLOAK = "Back", SHIELD = "Off Hand",
                        HOLDABLE = "Held In Off-hand", WEAPON = "One-Hand", ["2HWEAPON"] = "Two-Hand" }) do
        _G["INVTYPE_" .. k] = v
    end
    C_Item = {
        GetItemSubClassInfo = function(c, s) return SUB[c] and SUB[c][s] end,
        GetItemInfoInstant = function(id)
            if id == 4540 then return id, "", "", "", 1, 0, 5 end
            local i = items[id]
            if i and i[5] then return id, "", "", i[4] or "", 1, i[5], i[6] or 0 end
            return id, "", "", "", 1, 15, 0
        end,
        GetItemInfo = function(id)
            local i = items[id]
            if not i then return nil end
            return i[1], "link" .. id, i[2], i[3], 1, "", "", 1, i[4], i[7] or ("icon" .. id), 0, i[5], i[6]
        end,
        GetItemCount = function(id) return counts[id] or 0 end,
        RequestLoadItemDataByID = function() end,
    }
    GetInventoryItemDurability = function(slot)
        local d = spec.durability and spec.durability[slot]
        if d then return d[1], d[2] end
    end
    return W
end

function Load()
    return W.Load("Gulli-DungeonPrep", { "Locales.lua", "Data.lua", "Data_de.lua", "Data_es.lua", "Data_fr.lua", "Data_pl.lua", "Data_pt.lua", "Data_ru.lua", "Data_zh.lua", "JournalData.lua", "JournalNames_de.lua", "JournalNames_es.lua", "JournalNames_fr.lua", "JournalNames_pl.lua", "JournalNames_pt.lua", "JournalNames_ru.lua", "JournalNames_zh.lua", "MapData.lua", "PosData.lua", "Core.lua", "Journal.lua", "Contents.lua", "Map.lua", "Run.lua", "Sight.lua", "Locate.lua", "Tactics.lua", "Assign.lua", "TacticsText.lua", "TacticsText_de.lua", "TacticsText_es.lua", "TacticsText_fr.lua", "TacticsText_pl.lua", "TacticsText_pt.lua", "TacticsText_ru.lua", "TacticsText_zh.lua", "TacticsNotes.lua", "TacticsNotes_de.lua", "TacticsNotes_es.lua", "TacticsNotes_fr.lua", "TacticsNotes_pl.lua", "TacticsNotes_pt.lua", "TacticsNotes_ru.lua", "TacticsNotes_zh.lua", "Skin.lua", "Book.lua", "Home.lua", "UI.lua", "TacticsUI.lua", "AssignUI.lua", "Tracker.lua", "RunTracker.lua" })
end

dofile("tests/protected.lua")(W)

return W
