-- A fake WoW client for the Gulli-Gathering tests: the shared basics plus the professions, the maps, the
-- player's place, the minimap and its tracking, loot, corpses and the map's waypoint.
local FakeApi = dofile("tests/fakeapis.lua")
local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "GetWidth" then return function() return rawget(t, "_w") or 400 end end
        if k == "GetHeight" then return function() return rawget(t, "_h") or 300 end end
        if k == "SetWidth" then return function(_, v) rawset(t, "_w", v) end end
        if k == "SetHeight" then return function(_, v) rawset(t, "_h", v) end end
        if k == "SetSize" then return function(_, w, h) rawset(t, "_w", w); rawset(t, "_h", h or w) end end
        if k == "GetSize" then return function() return t:GetWidth(), t:GetHeight() end end
        if k == "GetNumMaskTextures" then return function() return 0 end end
        if k == "SetScale" then return function(_, v) rawset(t, "_scale", v) end end
        if k == "GetScale" or k == "GetEffectiveScale" then return function() return rawget(t, "_scale") or 1 end end
        if k == "SetAlpha" then return function(_, v) rawset(t, "_alpha", v) end end
        if k == "GetAlpha" then return function() return rawget(t, "_alpha") or 1 end end
        if k == "SetPoint" then return function(_, ...) rawset(t, "_point", { ... }) end end
        if k == "GetPoint" then return function() return unpack(rawget(t, "_point") or {}) end end
        if k == "GetNumPoints" then return function() return rawget(t, "_point") and 1 or 0 end end
        if k == "SetFrameLevel" then return function(_, v) rawset(t, "_level", v) end end
        if k == "GetFrameLevel" then return function() return rawget(t, "_level") or 1 end end
        if k == "GetCenter" then return function() return 500, 400 end end
        if k == "GetChildren" or k == "GetRegions" then return function() end end
        if k == "GetParent" then return function() return rawget(t, "_parent") end end
        if k == "SetParent" then return function(_, p) rawset(t, "_parent", p) end end
        if k == "IsForbidden" or k == "IsProtected" or k == "IsMouseOver" then return function() return false end end
        if k == "IsVisible" then return function() return rawget(t, "_shown") == true end end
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
        if k == "GetTexture" then return function() return rawget(t, "_tex") end end
        if k == "SetTexture" then return function(_, v) rawset(t, "_tex", v) return true end end
        if k == "GetVertexColor" then return function() return unpack(rawget(t, "_color") or { 1, 1, 1, 1 }) end end
        if k == "SetVertexColor" then return function(_, ...) rawset(t, "_color", { ... }) end end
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

-- The world map's own order of frame levels (Blizzard_MapCanvas, Blizzard_WorldMap of the forever client): each
-- layer starts where the one before it ends, and a layer nobody knows is at the bottom.
function W.MapLevels()
    local starts, last = { DEFAULT = { 2000, 1 } }, { 2000, 1 }
    local m = {}
    function m:GetValidFrameLevel(name, index)
        name = name:gsub("^PIN_FRAME_LEVEL_", "")
        local d = name == "TOPMOST" and last or starts[name] or starts.DEFAULT
        return d[1] + math.max(1, math.min(index or 1, d[2])) - 1
    end
    for _, l in ipairs({ { "WOW_LABS_AREA" }, { "MAP_EXPLORATION" }, { "PLUNDERSTORM_CIRCLE" }, { "EVENT_OVERLAY" },
        { "GARRISON_PLOT" }, { "FOG_OF_WAR" }, { "QUEST_BLOB" }, { "SCENARIO_BLOB" }, { "MAP_HIGHLIGHT" }, { "DEBUG", 4 },
        { "DIG_SITE" }, { "DUNGEON_ENTRANCE" }, { "FLIGHT_POINT" }, { "AREA_POI" }, { "VIGNETTE", 200 },
        { "WORLD_QUEST", 500 }, { "ACTIVE_QUEST", 35 }, { "WAYPOINT_LOCATION" }, { "GROUP_MEMBER" }, { "AREA_POI_BANNER" } }) do
        last = { last[1] + last[2], l[2] or 1 }
        starts[l[1]] = last
    end
    return m
end

-- The globals every Gulli module uses. spec: locale, level, class, now, combat.
function W.Base(spec)
    W.frames, W.printed, W.timers, W.tickers = {}, {}, {}, {}
    W.now = spec.now or 100000
    W.combat = spec.combat or false
    W.level = spec.level or 60
    GetLocale = function() return spec.locale or "enUS" end
    UnitName = function(u) if u == "player" then return spec.name or "Tester" end end
    UnitClass = function() return "Priest", spec.class or "PRIEST", 5 end
    UnitLevel = function(u) if u == "player" then return W.level end return 60 end
    UnitRace = function() return "Human", spec.race or "Human" end
    UnitFactionGroup = function() return spec.faction or "Alliance" end
    GetRealmName = function() return "Realm" end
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
                NewTicker = function(every, fn)
                    local t = { every = every, fn = fn }
                    t.Cancel = function() t.gone = true end
                    W.tickers[#W.tickers + 1] = t
                    return t
                end }
    W.hooks = {}
    hooksecurefunc = function(t, name, fn)
        if type(t) == "string" then W.hooks[t] = name return end
        local was = t[name]
        rawset(t, name, function(...)
            local out = { was(...) }
            fn(...)
            return unpack(out)
        end)
    end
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

-- spec: herb, ore, skin (rank, or { rank, cap, bonus }), map (the uiMapID the player is on), east, north,
-- world (continent), facing, items, prices (item id -> copper), tracking ("herb", "ore" or an other's name),
-- finders ({ herb = true, ore = true }), mounted, dead, resting, instance, moving, casting, db, cdb, hub, indoors,
-- cvars (W.SOFT: the settings of the light), key (the game's interact key).
local LINE = { herb = 182, ore = 186, skin = 393 }
W.LINE_NAME = { [182] = "Herbalism", [186] = "Mining", [393] = "Skinning" }
function Fake(spec)
    spec = spec or {}
    W.Base(spec)
    W.map, W.east, W.north, W.world, W.facing = spec.map or 1411, spec.east, spec.north, spec.world or 1, spec.facing or 0
    W.mounted, W.dead, W.resting, W.instance = spec.mounted or false, spec.dead or false, spec.resting or false, spec.instance or false
    W.moving, W.casting, W.taxi = spec.moving or false, spec.casting, false
    W.pins, W.cleared, W.toasts, W.notes, W.maps, W.way = {}, 0, {}, {}, {}, nil
    W.skill = {}
    for kind, line in pairs(LINE) do
        local s = spec[kind]
        if s then W.skill[line] = type(s) == "table" and s or { s, 300, 0 } end
    end
    C_SkillInfo = { GetSkillLineInfoByID = function(line)
        local s = W.skill[line]
        return s and { rank = s[1], maxRank = s[2], modifier = s[3] or 0, name = W.LINE_NAME[line] } or nil
    end }
    C_Item = {
        GetItemNameByID = function(id) return "Item" .. id end,
        GetItemIconByID = function(id) return "icon" .. id end,
        GetItemQualityByID = function() return 1 end,
        RequestLoadItemDataByID = function() end,
        GetItemCount = function() return 0 end,
    }
    W.prices = spec.prices
    Auctionator = spec.prices and { API = { v1 = {
        GetAuctionPriceByItemID = function(_, id) return W.prices[id] end,
        GetAuctionAgeByItemID = function() return 0 end,
    } } } or nil
    -- the zone names are the ids; a city or a cave says its zone as its parent
    W.parents = spec.parents or {}
    C_Map = {
        GetBestMapForUnit = function() return W.map end,
        GetMapInfo = function(id)
            if id == 1414 or id == 1415 then return { mapType = 2, name = "Continent", mapID = id, parentMapID = 947 } end
            if id == 947 then return { mapType = 1, name = "Azeroth", mapID = id, parentMapID = 0 } end
            return { mapType = 3, name = "Zone" .. id, mapID = id, parentMapID = W.parents[id] or 1414 }
        end,
        GetMapLevels = function(id) local t = (spec.levels or {})[id] if t then return t[1], t[2] end return 0, 0 end,
        GetWorldPosFromMapPos = function() return nil end,
        GetPlayerMapPosition = function() return nil end,
        GetAreaInfo = function(id) return "Area" .. id end,
        SetUserWaypoint = function(p) W.pins[#W.pins + 1] = p; W.way = p end,
        GetUserWaypoint = function() return W.way and { uiMapID = W.way.map, position = { x = W.way.x, y = W.way.y } } end,
        ClearUserWaypoint = function() W.cleared = W.cleared + 1; W.way = nil end,
        OpenWorldMap = function(id) W.maps[#W.maps + 1] = id end,
    }
    C_Map.CanSetUserWaypointOnMap = function() return true end
    UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { map = id, x = x, y = y } end }
    -- what the game navigates to: a tracked quest goes before the waypoint
    W.quest, W.onWaypoint, W.flight = spec.quest or 0, false, nil
    C_SuperTrack = {
        SetSuperTrackedUserWaypoint = function(on)
            W.onWaypoint = on and true or false
            if on then W.flight = nil end
        end,
        IsSuperTrackingUserWaypoint = function() return W.onWaypoint and W.way ~= nil and W.quest == 0 end,
        GetSuperTrackedQuestID = function() return W.quest end,
        SetSuperTrackedQuestID = function(id) W.quest = id end,
        GetSuperTrackedMapPin = function() if W.flight then return 2, W.flight end end,
        SetSuperTrackedMapPin = function(_, id) W.flight, W.onWaypoint = id, false end,
        ClearSuperTrackedMapPin = function() W.flight = nil end,
    }
    W.Ground(spec)
    OpenWorldMap = function(id) W.tainted = id end
    -- the game gives north, then west
    UnitPosition = function(u) if u == "player" and W.north then return W.north, -W.east, 0, W.world end end
    GetPlayerFacing = function() return W.facing end
    -- the second value is the speed it would run at now, on the mount when it sits on one
    W.ride, W.rideSkill, W.knows = spec.ride or 7, spec.riding, spec.knows or {}
    if W.rideSkill then W.skill[762] = { W.rideSkill, W.rideSkill, 0 } end
    GetUnitSpeed = function() local v = W.mounted and W.ride or 7 return W.moving and v or 0, v, 0, 0 end
    IsPlayerMoving = function() return W.moving end
    IsMounted = function() return W.mounted end
    IsResting = function() return W.resting end
    IsInInstance = function() return W.instance, W.instance and "party" or "none" end
    IsShiftKeyDown = function() return false end
    UnitIsDeadOrGhost = function(u) if u == "player" then return W.dead end local n = W.units[u] return n ~= nil and n.dead == true end
    UnitIsDead = function(u) local n = W.units[u] return n ~= nil and n.dead == true end
    UnitOnTaxi = function() return W.taxi end
    UnitAffectingCombat = function() return W.combat end
    UnitCastingInfo = function() return W.casting end
    UnitChannelInfo = function() return nil end
    -- units: token -> { guid, name, level, dead, skin (the game's tooltip says so), hostile }
    W.units = spec.units or {}
    UnitExists = function(u) return u == "player" or W.units[u] ~= nil end
    UnitGUID = function(u) if u == "player" then return "Player-1-00000001" end return W.units[u] and W.units[u].guid end
    UnitCanAttack = function(_, u) return W.units[u] ~= nil and W.units[u].hostile == true end
    UnitName = function(u) if u == "player" then return spec.name or "Tester" end return W.units[u] and W.units[u].name end
    UnitLevel = function(u) if u == "player" then return W.level end return W.units[u] and W.units[u].level or 0 end
    UnitIsPlayer = function(u) return u == "player" end
    CheckInteractDistance = function(u) return not (W.units[u] and W.units[u].far) end
    UnitCreatureType = function() return "Beast", 1 end
    UnitPlayerControlled = function() return false end
    W.SoftTarget(spec)
    IsAltKeyDown = function() return W.alt == true end
    IsMouseButtonDown = function() return false end
    GetCursorPosition = function() return 0, 0 end
    CreateVector2D = function(x, y) return { x = x, y = y } end
    UNIT_SKINNABLE_LEATHER = "Skinnable"
    C_TooltipInfo = { GetUnit = function(u)
        local n = W.units[u]
        return n and { lines = { { leftText = n.name }, { leftText = n.skin and UNIT_SKINNABLE_LEATHER or "Corpse" } } } or nil
    end }
    -- the game's finder: one active at a time
    W.finders = {}
    local have = spec.finders or { herb = spec.herb ~= nil, ore = spec.ore ~= nil }
    W.finders[1] = { name = "Repair", type = "other", texture = 1 }
    if have.herb then W.finders[#W.finders + 1] = { name = "Find Herbs", type = "spell", spellID = 2383, texture = 2, kind = "herb" } end
    if have.ore then W.finders[#W.finders + 1] = { name = "Find Minerals", type = "spell", spellID = 2580, texture = 3, kind = "ore" } end
    W.tracking, W.swaps = spec.tracking, {}
    -- a tracking that is no spell, on or off
    W.other = spec.other or false
    W.radius = spec.radius or 233
    C_Minimap = {
        GetNumTrackingTypes = function() return #W.finders end,
        GetTrackingInfo = function(i)
            local t = W.finders[i]
            return t and { name = t.name, texture = t.texture, type = t.type, spellID = t.spellID, active = t.kind == nil and W.other == true or t.kind ~= nil and t.kind == W.tracking }
        end,
        SetTracking = function(i, on)
            local t = W.finders[i]
            if not t.kind then W.other = on return end
            W.swaps[#W.swaps + 1] = t.kind
            if not W.refuse then W.tracking = on and t.kind or nil end
        end,
        GetTrackingFilter = function(i) return W.finders[i] and { filterID = 10 + i } end,
        GetViewRadius = function() return W.radius end,
    }
    C_Spell = {
        GetSpellCooldown = function() return { isActive = W.cooling == true, startTime = 0, duration = 0 } end,
        GetSpellName = function(id) return "Spell" .. id end,
        GetSpellInfo = function(id) return { name = "Spell" .. id, spellID = id } end,
        GetSpellTexture = function(id) return "spell" .. id end,
    }
    IsPlayerSpell = function(id) return W.knows[id] or (id == 2383 and have.herb) or (id == 2580 and have.ore) or false end
    -- loot: a list of source GUIDs, one per slot
    W.loot = {}
    GetNumLootItems = function() return #W.loot end
    GetLootSourceInfo = function(i) return W.loot[i], 1 end
    GetLootSlotLink = function(i) return "|Hitem:765|h[Silverleaf]|h" end
    GetLootSlotInfo = function() return "icon", "Silverleaf", 2, nil, 1 end
    IsFishingLoot = function() return false end
    Minimap = W.stub()
    rawset(Minimap, "_w", 140); rawset(Minimap, "_h", 140); rawset(Minimap, "_shown", true)
    rawset(Minimap, "_point", { "TOPRIGHT", UIParent, "TOPRIGHT", -10, -10 })
    rawset(Minimap, "_zoom", 0)
    rawset(Minimap, "GetZoom", function(m) return rawget(m, "_zoom") end)
    rawset(Minimap, "SetZoom", function(m, z) rawset(m, "_zoom", z) end)
    rawset(Minimap, "GetZoomLevels", function() return 6 end)
    rawset(Minimap, "IsMouseEnabled", function() return true end)
    rawset(Minimap, "IsMouseWheelEnabled", function() return true end)
    for _, key in ipairs({ "ZoomIn", "ZoomOut", "ZoomHitArea" }) do rawset(Minimap, key, W.stub()) end
    if spec.dots then W.LiveMap(spec) else W.DrawMap = nil end
    MinimapCluster, MinimapBackdrop = W.stub(), W.stub()
    rawset(MinimapCluster, "ZoneTextButton", W.stub())
    rawset(MinimapCluster, "Tracking", W.stub())
    rawset(MinimapBackdrop, "ExternalEventURLButton", W.stub())
    WorldMapFrame, TomTom, GulliHUD = nil, nil, nil
    W.bindings = {}
    SetOverrideBindingClick = function(owner, _, key, name) W.bindings[key] = { owner = owner, name = name } end
    ClearOverrideBindings = function(owner)
        for k, b in pairs(W.bindings) do if b.owner == owner then W.bindings[k] = nil end end
    end
    FakeApi.CraftProfit(type(spec.needs) == "table" and { needs = spec.needs } or nil)
    if spec.needs and not GulliCraftProfit then GulliCraftProfit = { api = 1, Needs = function() return spec.needs end } end
    GulliGatheringDB, GulliGatheringCharDB = spec.db, spec.cdb
    if spec.hub then
        GulliToolkit = { Register = function(t)
            W.registered = t
            if spec.hubPaused then t.pause(true) end -- paused before the reload: told while the files still load
        end,
                         Notify = function(key, text) W.notes[#W.notes + 1] = { key, text } end }
    end
    return W
end

-- The ground --------------------------------------------------------------------------------------------------------

-- A flat piece of ground for a continent in the format of the data folders (Ground.lua): every cell for `cells` cells
-- round (west, north) lies `height` yards high, and all of it may be drawn on.
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function digits(v, n)
    local out = ""
    for _ = 1, n do
        local d = v % 64
        out, v = ALPHABET:sub(d + 1, d + 1) .. out, (v - d) / 64
    end
    return out
end
function W.Flat(west, north, height, cells, taxi)
    local cx, cy = math.floor((west + 17100) / 64), math.floor((north + 17100) / 64)
    local keys = {}
    for y = cy - cells, cy + cells do
        for x = cx - cells, cx + cells do keys[#keys + 1] = digits(x + y * 1024, 4) .. digits(0, 5) end
    end
    local list = table.concat(keys)
    -- a height for the first corner, the 63 others level with it; no block in full, no other layer, no edge
    local walk = "/" .. digits((height + 4000) * 4, 3) .. ("Y"):rep(31) .. "0" .. ("A"):rep(11) .. "AAA" .. "AAA"
    -- eight runs of 128 points tagged 4 (drawable)
    local tags = digits(8, 2) .. ("J/"):rep(8)
    return { complete = true, wc = #keys, wcells = list, walk = walk, sc = 0, scells = "", steep = "",
             tc = #keys, tb = 5, tcells = list, tags = tags, taxi = taxi or {} }
end

-- The camera of the fake game, and the frame it puts at the waypoint: always at the height of the player's feet.
-- W.camera: yaw (0 north, anticlockwise), pitch (down is above 0), zoom in yards.
local SCREEN_W, SCREEN_H, FOV = 1600, 900, 90
function W.Project(east, north, up)
    local c = W.camera
    local cy, sy, cp, sp = math.cos(c.yaw), math.sin(c.yaw), math.cos(c.pitch), math.sin(c.pitch)
    local f = { -sy * cp, cy * cp, -sp }
    local right = { cy, sy, 0 }
    local top = { right[2] * f[3], -right[1] * f[3], right[1] * f[2] - right[2] * f[1] }
    local v = { east - (W.east - c.zoom * f[1]), north - (W.north - c.zoom * f[2]),
                up - (W.height + 1.9 - c.zoom * f[3]) }
    local function dot(a) return a[1] * v[1] + a[2] * v[2] + a[3] * v[3] end
    local depth = dot(f)
    if depth <= 0.3 then return nil end
    local focal = SCREEN_H / 2 / math.tan(math.rad(FOV * 0.6) / 2)
    return SCREEN_W / 2 + focal * dot(right) / depth, SCREEN_H / 2 + focal * dot(top) / depth
end
-- where what the game navigates to is in the world: east, north, height (a waypoint lies as high as the player's
-- feet, a flight point where it is)
function W.WayAt()
    if W.quest ~= 0 then return nil end
    if W.flight then
        local t = GulliGroundData[W.world].taxi
        for i = 1, #t, 4 do if t[i] == W.flight then return -t[i + 1], t[i + 2], t[i + 3] end end
    end
    if not W.onWaypoint then return nil end
    local z = W.way and W.zone and W.zone(W.way.map)
    if not z then return nil end
    return -(z[3] - W.way.x * (z[3] - z[5])), z[2] - W.way.y * (z[2] - z[4]), W.height
end
-- The game's settings: all of them strings. spec.cvars: those the client has beside the camera's. The game refuses
-- a change of the soft target's in a fight.
function W.Settings(spec)
    W.cvars = { cameraFov = tostring(FOV), rotateMinimap = "0" }
    for name, value in pairs(spec.cvars or {}) do W.cvars[name] = value end
    C_CVar = {
        GetCVar = function(name) return W.cvars[name] end,
        SetCVar = function(name, value)
            if W.cvars[name] == nil then error("no such setting " .. name) end
            if W.combat then W.refused = name return false end
            W.cvars[name] = tostring(value)
            return true
        end,
    }
    W.refused = nil
end
-- What the player keeps in the settings the light needs.
W.SOFT = { SoftTargetInteract = "1", SoftTargetInteractRange = "10", SoftTargetInteractArc = "0",
    SoftTargetInteractOnlyInRange = "1", SoftTargetIconInteract = "1", SoftTargetLowPriorityIcons = "1",
    SoftTargetNameplateInteract = "0", SoftTargetIconGameObject = "0" }

-- What stands before the character, as the game's soft interact target: { name, guid, cursor, near, creature }.
-- An object has a nameplate only while the settings ask for one, and does not exist to UnitExists.
local CURSOR_FILES = { Mine = 101, UnableMine = 102, GatherHerbs = 103, UnableGatherHerbs = 104, Speak = 105 }
function W.Front(o)
    local was = W.front
    W.front = o
    if was and was.plate then W.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") end
    if not o then return end
    o.frame = W.stub()
    local icon = W.stub()
    rawset(o.frame, "UnitFrame", { SoftTargetFrame = icon })
    o.icon = icon
    W.Fire("PLAYER_SOFT_INTERACT_CHANGED", was and was.guid, o.guid)
end
local function frontOf(u)
    local o = W.front
    if o and (u == "softinteract" or (u == "nameplate1" and o.plate)) then return o end
end
local function plateShown(o)
    return o.creature or (W.cvars.SoftTargetNameplateInteract == "1" and W.cvars.SoftTargetIconGameObject == "1")
end
function W.SoftTarget(spec)
    W.front = nil
    W.key = spec.key
    UnitIsGameObject = function(u) local o = frontOf(u) return o ~= nil and not o.creature end
    UnitIsUnit = function(a, b) return a == b or (frontOf(a) ~= nil and frontOf(a) == frontOf(b)) end
    UnitIsInInteractRange = function(u) local o = frontOf(u) return o and o.near end
    C_NamePlate = { GetNamePlateForUnit = function(u)
        local o = frontOf(u)
        if o and plateShown(o) then return o.frame end
    end }
    SetUnitCursorTexture = function(texture, u)
        local o = frontOf(u)
        if not (o and o.cursor) then return false end
        texture:SetTexture(CURSOR_FILES[o.cursor])
        return true
    end
    GetFileIDFromPath = function(path) return CURSOR_FILES[path:match("Cursor\\(%a+)$")] end
    GetBindingKey = function(name) if name == "INTERACTTARGET" then return W.key end end
    GetBindingText = function(key) return key end
    local exists, guid, name = UnitExists, UnitGUID, UnitName
    UnitExists = function(u) local o = frontOf(u) if o then return o.creature == true end return exists(u) end
    UnitGUID = function(u) local o = frontOf(u) if o then return o.guid end return guid(u) end
    UnitName = function(u) local o = frontOf(u) if o then return o.name end return name(u) end
end

function W.Ground(spec)
    W.ground, W.loaded, W.errors, W.textures = spec.ground, {}, {}, {}
    W.height, W.camera, W.zone = spec.height or 10, { yaw = 0, pitch = 0.35, zoom = 12 }, nil
    GulliGroundData = nil
    local folder = { ["Gulli-GatheringGround_Azeroth"] = 0, ["Gulli-GatheringGround_Kalimdor"] = 1, ["Gulli-GatheringGround_Zephras"] = 2991 }
    C_AddOns = {
        IsAddOnLoadable = function(name)
            if W.ground == "off" then return false, "DISABLED" end
            if W.ground and folder[name] then return true end
            return false, "MISSING"
        end,
        LoadAddOn = function(name)
            W.loaded[#W.loaded + 1] = name
            if type(W.ground) ~= "function" then return false, "MISSING" end
            GulliGroundData = GulliGroundData or {}
            GulliGroundData[folder[name]] = W.ground()
            return true
        end,
    }
    local nav = W.stub()
    rawset(nav, "GetCenter", function()
        local e, n, up = W.WayAt()
        if e then return W.Project(e, n, up) end
    end)
    local function shows()
        local e, n, up = W.WayAt()
        local x, y = nil, nil
        if e then x, y = W.Project(e, n, up) end
        return x ~= nil and x > 0 and x < SCREEN_W and y > 0 and y < SCREEN_H
    end
    C_Navigation = {
        GetFrame = function() return nav end,
        HasValidScreenPosition = shows,
        WasClampedToScreen = function() return not shows() end,
        GetDistance = function()
            local e, n, up = W.WayAt()
            return e and math.sqrt((e - W.east) ^ 2 + (n - W.north) ^ 2 + (up - W.height) ^ 2) or 0
        end,
    }
    WorldFrame = W.stub()
    rawset(WorldFrame, "_w", SCREEN_W); rawset(WorldFrame, "_h", SCREEN_H)
    rawset(WorldFrame, "GetCenter", function() return SCREEN_W / 2, SCREEN_H / 2 end)
    GetCameraZoom = function() return W.camera.zoom end
    W.Settings(spec)
    GetBuildInfo = function() return "1.16.1", "70990", "Dec 1 2026", 16001 end
    geterrorhandler = function() return function(e) W.errors[#W.errors + 1] = e end end
    Enum = { SuperTrackingMapPinType = { TaxiNode = 2 } }
    debugprofilestop = function() return 0 end
    IsMouseButtonDown = function() return W.pressed == true end
    W.indoors, W.pressed = spec.indoors or false, false
    IsIndoors, IsSwimming, IsFalling = function() return W.indoors end, function() return false end, function() return false end
    JumpOrAscendStart = function() end
end
-- n pictures of the screen: every shown frame's OnUpdate
function W.Frames(n, dt)
    dt = dt or 0.05
    for _ = 1, n do
        W.now = W.now + dt
        for i = 1, #W.frames do
            local f = W.frames[i]
            local fn = rawget(f, "_OnUpdate")
            if fn and rawget(f, "_shown") then fn(f, dt) end
        end
        if W.DrawMap then W.DrawMap() end
    end
end

-- A minimap that is where it is put and draws what stands: spec.dots, a list of { east, north, name }. A reading under
-- the cursor answers for the map as the last frame drew it: 16 pixels across a dot, with the name kept secret unless
-- the dot has one of its own. A new size counts only from the second frame on the screen. spec.cursor: x, y.
local MAP_W, MAP_H = 1024, 768
function W.LiveMap(spec)
    W.dots, W.secret = spec.dots, setmetatable({}, { __tostring = function() error("a secret value was read") end })
    W.cursor, W.focus, W.looking, W.readings = spec.cursor or { 512, 300 }, nil, false, 0
    local m, drawn, size = Minimap, nil, 140
    local state = { mask = "home", icons = 1, strata = "LOW", clamped = true, clicks = true, motion = true, wheel = true,
        blips = 0 }
    W.mapState = state
    local function set(name, fn) rawset(m, name, fn) end
    local function corner()
        local p = rawget(m, "_point")
        if p[1] == "CENTER" then return p[4], p[5] end
        -- its own place: the top right corner
        return MAP_W + p[4] - rawget(m, "_w") / 2, MAP_H + p[5] - rawget(m, "_h") / 2
    end
    set("GetCenter", corner)
    set("GetSize", function() return rawget(m, "_w"), rawget(m, "_h") end)
    W.children, W.refuseAll = {}, nil
    set("GetNumChildren", function() return #W.children end)
    set("GetChildren", function() return unpack(W.children) end)
    -- its border, which the cover copies
    local border = m:CreateTexture()
    for name, value in pairs({ GetObjectType = "Texture", IsVisible = true, GetTexture = "border", GetAtlas = "", GetDrawLayer = "ARTWORK" }) do
        rawset(border, name, function() return value end)
    end
    set("GetRegions", function() return border end)
    set("SetMaskTexture", function(_, mask) state.mask = mask end)
    set("SetIconScale", function(_, scale) state.icons = scale end)
    set("UpdateBlips", function() state.blips = state.blips + 1 end)
    set("GetFrameStrata", function() return state.strata end)
    set("SetFrameStrata", function(_, v) state.strata = v end)
    set("IsClampedToScreen", function() return state.clamped end)
    set("SetClampedToScreen", function(_, v) state.clamped = v end)
    set("IsMouseClickEnabled", function() return state.clicks end)
    set("SetMouseClickEnabled", function(_, v) state.clicks = v end)
    set("IsMouseMotionEnabled", function() return state.motion end)
    set("SetMouseMotionEnabled", function(_, v) state.motion = v end)
    set("IsMouseWheelEnabled", function() return state.wheel end)
    set("EnableMouseWheel", function(_, v) state.wheel = v end)
    set("GetEffectiveAlpha", function() return rawget(m, "_alpha") or 1 end)
    -- everything the player would see, to compare
    function W.MapLook()
        local p = rawget(m, "_point")
        return table.concat({ p[1], p[3], p[4], p[5], rawget(m, "_w"), rawget(m, "_h"), rawget(m, "_alpha") or 1, state.icons,
            state.strata, tostring(state.clamped), tostring(state.clicks), tostring(state.motion), tostring(state.wheel), rawget(m, "_zoom"),
            tostring(W.other) }, " ")
    end
    function W.DrawMap()
        local x, y = corner()
        if x < -MAP_W or y < -MAP_H then drawn = nil return end
        drawn = { x = x, y = y, size = size, east = W.east, north = W.north }
        size = rawget(m, "_w")
    end
    C_TooltipInfo.GetMinimapMouseover = function()
        W.readings = W.readings + 1
        if W.refuseAll then return W.secret end
        if not drawn then return nil end
        local yards = W.radius / (drawn.size / 2)
        local lines = {}
        for _, dot in ipairs(W.dots) do
            local dx, dy = dot.east - drawn.east, dot.north - drawn.north
            if dx * dx + dy * dy <= 190 * 190 and math.abs(drawn.x + dx / yards - W.cursor[1]) <= 8
                and math.abs(drawn.y + dy / yards - W.cursor[2]) <= 8 then
                lines[#lines + 1] = { leftText = dot.name or W.secret }
            end
        end
        if #lines > 0 then return { type = 9, lines = lines } end
    end
    issecretvalue = function(v) return v == W.secret end
    C_Texture = { GetAtlasInfo = function(name) return { file = 1, width = 32, height = 32, name = name } end }
    GetCursorPosition = function() return W.cursor[1], W.cursor[2] end
    GetMouseFoci = function() return { W.focus or WorldFrame } end
    IsMouselooking = function() return W.looking end
    SpellIsTargeting = function() return false end
    GetCursorInfo = function() return nil end
    IsInRaid = function() return false end
    GetNumGroupMembers = function() return 0 end
end

-- Let the clock run: the timers that come due and every ticker's steps.
function W.Pass(seconds, step)
    step = step or 0.5
    local stop = W.now + seconds
    while W.now < stop do
        W.now = W.now + step
        W.RunTimers()
        for _, t in ipairs(W.tickers) do
            if not t.gone then
                t.at = t.at or (W.now - step + t.every)
                if W.now >= t.at - 1e-6 then t.at = W.now + t.every; t.fn(t) end
            end
        end
    end
end

W.FILES = { "Locales.lua", "Nodes.lua", "Data.lua", "Routes.lua", "Yields.lua", "Core.lua", "Gold.lua", "Loop.lua", "Track.lua", "Skin.lua",
    "LiveTiles.lua", "LiveMap.lua", "LiveCover.lua", "Live.lua", "Near.lua", "GroundKit.lua", "Ground.lua", "GroundTrack.lua", "GroundPath.lua", "GroundRoute.lua", "GroundMarker.lua", "GroundDots.lua",
    "Circle.lua", "Ping.lua", "FarmMap.lua", "Pins.lua", "Panel.lua", "UI.lua" }
function Load()
    local ns = W.Load("Gulli-Gathering", W.FILES)
    ns.Skin.Toast = function(o) W.toasts[#W.toasts + 1] = o return o end
    return ns
end
-- Loaded, in the world, and the moment after the loading screen has passed.
function Enter()
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.Pass(3)
    return ns
end

dofile("tests/protected.lua")(W)

return W
