-- The hub of the Gulli modules. A module is a normal addon that also works alone; when this
-- addon is loaded, the module registers here and the hub can open it, list it and switch it.

local ADDON, ns = ...
local L = ns.L

local Toolkit = GulliToolkit or {}
GulliToolkit = Toolkit
Toolkit.modules = Toolkit.modules or {}
Toolkit.api = 1

-- Modules we make, shown in the hub even before they are installed.
ns.KNOWN = { "QuestCleaner", "MobFinder", "Attune", "GroupBuffs", "Bulletin", "PartyQuests", "InstanceLimit",
             "BagSpace", "DungeonPrep", "QuickChat", "Chores", "Restock", "Merchant", "Mail",
             "AutoQuest", "Tooltip", "XP", "Loot", "Social", "Reminders", "CraftProfit", "Legacy", "Crates", "FarmTrack", "Fishing", "WorthIt", "VendorFlip", "MyBisList", "CraftsmansWrit", "SimpleMacros", "Treasury", "BuffAdvisor", "Gathering",
             "Combat" }

-- The hub's categories in sidebar order. A known module has its category here; another module
-- names one of these keys in Register (category = "Items") or in its TOC (## X-Gulli-Category).
ns.CATEGORIES = { "Quests", "Group", "Items", "Crafts", "Social", "Info" }
ns.CATEGORY_OF = {
    QuestCleaner = "Quests", AutoQuest = "Quests", PartyQuests = "Quests", WorthIt = "Quests",
    GroupBuffs = "Group", DungeonPrep = "Group", InstanceLimit = "Group", Attune = "Group", Loot = "Group", MyBisList = "Group", BuffAdvisor = "Group",
    BagSpace = "Items", Restock = "Items", Merchant = "Items", Mail = "Items", Crates = "Items", FarmTrack = "Items", VendorFlip = "Items",
    CraftProfit = "Crafts", CraftsmansWrit = "Crafts", Treasury = "Crafts", Fishing = "Crafts", Gathering = "Crafts",
    Bulletin = "Social", QuickChat = "Social", Social = "Social",
    XP = "Info", Legacy = "Info", Tooltip = "Info", MobFinder = "Info", Reminders = "Info", Chores = "Info", SimpleMacros = "Info", Combat = "Info",
}

-- Game API wrappers: the C_AddOns namespace with a fallback to the old globals.
local A = C_AddOns or {}
local function numAddOns() return (A.GetNumAddOns or GetNumAddOns)() end
local function addOnInfo(i) return (A.GetAddOnInfo or GetAddOnInfo)(i) end
local function metadata(name, field) return (A.GetAddOnMetadata or GetAddOnMetadata)(name, field) end
local function isLoaded(name) return (A.IsAddOnLoaded or IsAddOnLoaded)(name) end
local function player() return UnitName("player") end
-- Clients differ on how they name "this character" in the enable calls: by name, or by GUID.
-- Both forms are tried; a form the client does not know only fails or changes nothing.
local function charForms()
    local out = {}
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) == "string" and guid ~= "" then out[#out + 1] = guid end
    out[#out + 1] = player()
    return out
end
-- The enable state for this character: 0 off, above 0 on. The lowest answer of the forms wins,
-- so an answer for "some characters" never hides that this one is off.
local function enableState(name)
    local low
    for _, c in ipairs(charForms()) do
        local ok, s
        if A.GetAddOnEnableState then ok, s = pcall(A.GetAddOnEnableState, name, c)
        elseif GetAddOnEnableState then ok, s = pcall(GetAddOnEnableState, c, name) end
        if ok and type(s) == "number" and (not low or s < low) then low = s end
    end
    return low or 0
end
local function version() return metadata(ADDON, "Version") end
-- UpdateAddOnMemoryUsage walks the whole memory of every loaded addon: with a big UI it stops
-- the game for up to a second. So the hub never asks for it while it draws: the numbers come
-- from the last measure, taken at a loading screen (the game stands still there anyway) or
-- when the player clicks the memory figure. Between measures GetAddOnMemoryUsage is cheap.
local memoryAt
local function measureMemory()
    local update = A.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
    if not update then return false end
    pcall(update)
    memoryAt = time and time() or 0
    return true
end
ns.MeasureMemory = measureMemory
-- When the numbers were measured (time()), nil before the first measure.
function ns.MemoryAt() return memoryAt end
local function memoryKB(name)
    local get = A.GetAddOnMemoryUsage or GetAddOnMemoryUsage
    if not get or not memoryAt then return nil end
    local ok, kb = pcall(get, name)
    return ok and tonumber(kb) or nil
end
-- Whether the game would load the addon for this character, and why not ("DISABLED",
-- "INTERFACE_VERSION", "DEP_DISABLED"...).
local function loadable(name)
    local f = A.IsAddOnLoadable or IsAddOnLoadable
    if not f then return true end
    local first, firstReason
    for _, c in ipairs(charForms()) do
        local ok, can, reason = pcall(f, name, c)
        if ok then
            if reason == "DISABLED" then return false, reason end
            if first == nil then first, firstReason = can, reason end
        end
    end
    if first == nil then return true end
    return first, firstReason
end
-- One state: the game's. The change goes to this character by name and to every character
-- (clients differ on what a call without a name means), and it is saved at once: without
-- SaveAddOns the game can drop it, and the module stays off after the reload.
local function setEnabled(name, on)
    local f = on and (A.EnableAddOn or EnableAddOn) or (A.DisableAddOn or DisableAddOn)
    for _, c in ipairs(charForms()) do pcall(f, name, c) end
    pcall(f, name)
    local save = A.SaveAddOns or SaveAddOns
    if save then save() end
end
-- On for this character, as the game's AddOns list shows it.
local function isOn(name)
    local _, reason = loadable(name)
    return enableState(name) > 0 and reason ~= "DISABLED"
end

-- Whether another addon runs or is switched on for this character (the first-run window reads it).
function ns.AddonActive(name)
    local ok, loaded = pcall(isLoaded, name)
    if ok and loaded then return true end
    local okOn, on = pcall(isOn, name)
    return okOn and on == true
end

-- Folder names of every addon on disk, for the first-run window.
function ns.AddonNames()
    local out = {}
    for i = 1, numAddOns() do
        local name = addOnInfo(i)
        if name then out[#out + 1] = name end
    end
    return out
end

function ns.Print(msg)
    print("|cff9ad0ffGulli Toolkit|r: " .. msg)
end

-- GulliToolkit.Register(info) or GulliToolkit:Register(info).
-- info: key (required, "QuestCleaner"), open (function), and optional title, desc, icon, slash,
-- category (a key of ns.CATEGORIES) and options: switches the hub shows beside the module,
-- { { label = "Sell gray items", get = function() return db.sell end, set = function(on) ... end,
--     icon = "Interface\\Icons\\INV_Misc_Coin_02", tip = "Sells gray items at a vendor." } }
-- (icon and tip optional). More optional fields: window (see AGENTS.md), summary = function()
-- return text[, icon[, stat]] end (one short line for the hub's home page; stat is an optional
-- table for its tile, see ns.TileOf), session = function() return { ... } end (the graph of the
-- home page's session card, see ns.SessionOf), move = function(on) end
-- (show or hide the module's frames with their movers for the hub's Unlock mode; a frame that
-- is off shows too, so it can be placed), frames = { { key, label, icon, get, set } } (the
-- frames the Unlock mode lists, see ns.Frames) and reset = function() end (back to the defaults).
-- pause = function(on) end stops the module at once (events, frames, anything it does on its own)
-- and starts it again; the hub's switch then needs no reload.
function Toolkit.Register(a, b)
    local info = (a == Toolkit) and b or a
    if type(info) ~= "table" or type(info.key) ~= "string" or info.key == "" then return false end
    Toolkit.modules[info.key] = info
    if Toolkit.IsPaused(info.key) and type(info.pause) == "function" then ns.Try(info.key, info.pause, true) end
    if ns.PlacePins then ns.PlacePins() end
    if ns.Refresh then ns.Refresh() end
    return true
end

-- Calls a function a module gave us. A module that breaks never stops the hub, and its error is
-- not lost: it goes to the error log (/gulli errors) under the module's name. Returns what pcall
-- returns.
function ns.Try(key, fn, ...)
    local n, args = select("#", ...), { ... }
    local function run() return fn(unpack(args, 1, n)) end
    return (function(ok, err, ...)
        if not ok and ns.RecordError then
            local addon = ns.ErrorSource(err) or (type(key) == "string" and "Gulli-" .. key) or nil
            pcall(ns.RecordError, err, ns.tryStack, "error", addon)
        end
        ns.tryStack = nil
        return ok, err, ...
    end)(xpcall(run, function(e)
        ns.tryStack = debugstack and debugstack(2) or nil
        return e
    end))
end

-- Paused modules: GulliToolkitDB.paused[key] = true. A paused module is loaded but does nothing.
function Toolkit.IsPaused(key)
    local db = GulliToolkitDB
    return db ~= nil and db.paused ~= nil and db.paused[key] == true
end

local function setPaused(info, key, on)
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.paused) ~= "table" then GulliToolkitDB.paused = {} end
    GulliToolkitDB.paused[key] = on or nil
    if info and type(info.pause) == "function" then ns.Try(info.key, info.pause, on) end
end

-- Items no module may sell, delete or move: GulliToolkitDB.protected[itemID] = true.
-- A module asks with GulliToolkit.IsProtected(itemID) before it touches a bag item.
local function itemID(item)
    if type(item) == "number" then return item end
    if type(item) == "string" then return tonumber(item:match("item:(%d+)") or item) end
end

function Toolkit.IsProtected(item)
    local id = itemID(item)
    local db = GulliToolkitDB
    return id ~= nil and db ~= nil and db.protected ~= nil and db.protected[id] == true
end

function Toolkit.Protect(item, on)
    local id = itemID(item)
    if not id then return false end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.protected) ~= "table" then GulliToolkitDB.protected = {} end
    GulliToolkitDB.protected[id] = on and true or nil
    if ns.Refresh then ns.Refresh() end
    return true
end

-- An item's name the client may not have loaded yet: kept once known, and asked for while
-- not, so a page shows its name, never "item:123", and redraws when the game sends it.
-- An item the server refused (GET_ITEM_INFO_RECEIVED without success) is not asked for again:
-- each refusal would redraw the page, which would ask once more, without end.
ns.itemNames, ns.itemWaiting, ns.itemFailed = {}, {}, {}
function ns.ItemName(id)
    id = tonumber(id)
    if not id then return nil end
    local known = ns.itemNames[id]
    if known then return known end
    local get = (C_Item and C_Item.GetItemNameByID) or (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = get and get(id)
    if type(name) == "string" and name ~= "" then
        ns.itemNames[id] = name
        return name
    end
    if ns.itemFailed[id] then return nil end
    ns.itemWaiting[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
end

-- GET_ITEM_INFO_RECEIVED for an item a page waits for: one redraw for a burst of them.
function ns.OnItemInfo(id, success)
    id = tonumber(id)
    if not id or not ns.itemWaiting[id] then return end
    ns.itemWaiting[id] = nil
    if success == false then ns.itemFailed[id] = true end
    if ns.itemRedraw then return end
    ns.itemRedraw = true
    local function redraw()
        ns.itemRedraw = nil
        if ns.Refresh then ns.Refresh() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, redraw) else redraw() end
end

function ns.Protected()
    local ids = {}
    for id in pairs((GulliToolkitDB and GulliToolkitDB.protected) or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

-- A short line from a module for the hub ("2 dungeon entries left"). The newest come first.
ns.FEED_MAX = 20
function Toolkit.Notify(key, text)
    if type(text) ~= "string" or ns.Game.Secret(text) or text == "" then return false end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.feed) ~= "table" then GulliToolkitDB.feed = {} end
    local feed = GulliToolkitDB.feed
    table.insert(feed, 1, { t = time(), key = key, text = text })
    while #feed > ns.FEED_MAX do table.remove(feed) end
    if ns.Refresh then ns.Refresh() end
    return true
end

function ns.Feed()
    return (GulliToolkitDB and GulliToolkitDB.feed) or {}
end

function Toolkit.ClearFeed()
    if GulliToolkitDB then GulliToolkitDB.feed = {} end
    if ns.Refresh then ns.Refresh() end
end

-- How long ago a feed line came, short: "now", "5 min", "3 h", "2 d".
function ns.Ago(t, now)
    local s = math.max(0, (now or time()) - (tonumber(t) or 0))
    if s < 60 then return L.AGO_NOW end
    if s < 3600 then return L.AGO_MIN:format(math.floor(s / 60)) end
    if s < 86400 then return L.AGO_H:format(math.floor(s / 3600)) end
    return L.AGO_D:format(math.floor(s / 86400))
end

function Toolkit.Open(key)
    if key then return ns.OpenModule(key) end
    ns.Toggle()
    return true
end

-- Addons on disk that say they are Gulli modules: key -> addon folder name.
local installedCache
local function installed()
    -- what is on disk does not change until a reload: walk the AddOns list once
    if installedCache then return installedCache end
    local found = {}
    for i = 1, numAddOns() do
        local name = addOnInfo(i)
        local key = name and metadata(name, "X-Gulli-Module")
        if key and key ~= "" then found[key] = name end
    end
    installedCache = found
    return found
end
-- For the tests: the AddOns list changed.
function ns.ForgetInstalled() installedCache = nil end

local function stripColors(s)
    return s and s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

-- A module's name without the family prefix: "Gulli-Zeta" and "Gulli Zeta" read "Zeta".
function ns.ShortName(s)
    if not s then return nil end
    local short = s:gsub("^Gulli[%- ]+", "")
    if short == "" then return s end
    return short
end

local function isCategory(c)
    for _, k in ipairs(ns.CATEGORIES) do if k == c then return true end end
end

local function categoryOf(key, info, addon)
    if info and isCategory(info.category) then return info.category end
    if ns.CATEGORY_OF[key] then return ns.CATEGORY_OF[key] end
    local toc = addon and metadata(addon, "X-Gulli-Category")
    if isCategory(toc) then return toc end
    return "Other"
end

-- The module's switches that the hub can show: each needs a label, get and set.
local function optionsOf(info)
    local out = {}
    if not info or type(info.options) ~= "table" then return out end
    for _, o in ipairs(info.options) do
        if type(o) == "table" and type(o.label) == "string" and type(o.get) == "function"
            and type(o.set) == "function" then
            out[#out + 1] = o
        end
    end
    return out
end

local function known(key)
    for _, k in ipairs(ns.KNOWN) do if k == key then return true end end
end

-- One row per installed module for the hub, the known ones first:
-- { key, addon, title, desc, icon, slash, category, options,
--   state = "ready" | "off" | "reload" | "blocked", on, info, reason }.
-- A module that is not installed has no row: it shows up once it is installed.
function ns.List()
    local disk = installed()
    local keys, seen = {}, {}
    local function add(k) if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for _, k in ipairs(ns.KNOWN) do add(k) end
    local extra = {}
    for k in pairs(disk) do if not known(k) then extra[#extra + 1] = k end end
    for k in pairs(Toolkit.modules) do if not known(k) and not disk[k] then extra[#extra + 1] = k end end
    table.sort(extra)
    for _, k in ipairs(extra) do add(k) end

    local rows = {}
    for _, k in ipairs(keys) do
        local info, addon = Toolkit.modules[k], disk[k]
        if info or addon then
            local row = { key = k, addon = addon, info = info }
            -- The hub's own name comes first, so every known module reads the same way.
            local title = ns.T.en["M_" .. k] and L["M_" .. k]
            if not title then title = info and info.title end
            if not title and addon then title = stripColors(metadata(addon, "Title")) end
            row.title = ns.ShortName(title) or k
            row.desc = (info and info.desc) or (ns.T.en["D_" .. k] and L["D_" .. k]) or (addon and metadata(addon, "Notes")) or ""
            row.icon = (info and info.icon) or (addon and metadata(addon, "IconTexture"))
            row.slash = info and info.slash
            row.category = categoryOf(k, info, addon)
            row.options = optionsOf(info)
            row.version = addon and metadata(addon, "Version") or nil
            -- New after an update: the version differs from the one the player last opened. The
            -- first version seen is only noted, so a fresh install does not mark everything.
            local seenDB = GulliToolkitDB and GulliToolkitDB.seen
            if row.version and seenDB then
                if seenDB[k] == nil then seenDB[k] = row.version
                elseif seenDB[k] ~= row.version then row.new = true end
            end
            if addon then
                -- The switch is the game's enable state, never a copy of our own. A module that
                -- runs but is switched off, or is switched on but not running, waits for a reload.
                local ok, reason = loadable(addon)
                local loaded = info ~= nil or isLoaded(addon)
                row.on, row.running = isOn(addon), loaded
                row.loadOn = row.on
                row.canPause = info ~= nil and type(info.pause) == "function"
                if loaded then
                    row.state = row.on and "ready" or "reload"
                    -- A paused module runs but does nothing: its switch is off, no reload needed.
                    if row.state == "ready" and row.canPause and Toolkit.IsPaused(k) then
                        row.on, row.paused = false, true
                    end
                elseif not row.on then
                    row.state = "off"
                elseif ok ~= false then
                    row.state = "reload"
                else
                    -- Switched on but the game will not load it (out of date, a missing dependency).
                    row.state, row.reason = "blocked", reason
                end
            else
                row.state, row.on, row.running = "ready", true, true
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- Rows grouped by category in sidebar order, "Other" last: { { key = "Quests", rows = {...} } }.
function ns.Groups(rows)
    local by, out = {}, {}
    for _, r in ipairs(rows) do
        by[r.category] = by[r.category] or {}
        table.insert(by[r.category], r)
    end
    for _, c in ipairs(ns.CATEGORIES) do
        if by[c] then out[#out + 1] = { key = c, rows = by[c] } end
    end
    if by.Other then out[#out + 1] = { key = "Other", rows = by.Other } end
    return out
end

-- Switched-on and total modules per category and for "All": { All = { on = 3, total = 20 }, ... }.
function ns.Counts(rows)
    local c = { All = { on = 0, total = 0 } }
    for _, r in ipairs(rows) do
        c[r.category] = c[r.category] or { on = 0, total = 0 }
        for _, t in ipairs({ c.All, c[r.category] }) do
            t.total = t.total + 1
            if r.on then t.on = t.on + 1 end
        end
    end
    return c
end

-- The rows the hub shows: category ("All" or a key), state ("all", "on", "off") and a search
-- over the name, the line about it, the key, the slash command and the module's switches.
function ns.Filter(rows, category, state, query)
    query = ns.Game.Fold(query or ""):match("^%s*(.-)%s*$")
    local out = {}
    for _, r in ipairs(rows) do
        local ok = (query ~= "" or category == "All" or r.category == category)
            and (state == "all" or (state == "on") == (r.on == true))
        if ok and query ~= "" then
            local parts = { r.title or "", r.desc or "", r.key, r.slash or "" }
            for _, o in ipairs(r.options or {}) do
                parts[#parts + 1] = o.label
                if type(o.tip) == "string" then parts[#parts + 1] = o.tip end
            end
            local text = ns.Game.Fold(table.concat(parts, "\n"))
            ok = text:find(query, 1, true) ~= nil
        end
        if ok then out[#out + 1] = r end
    end
    return out
end

-- The hub's scale. The window grows with the screen (at most 1.6 times, up to 90% of its
-- height), so its text stays readable at a small UI scale; the player's own -/+ (0.7 to 1.3)
-- multiplies that, and the result always fits the screen.
function ns.HubScale(user, screenW, screenH, w, h)
    user = math.max(0.7, math.min(1.3, tonumber(user) or 1))
    local sw, sh = screenW or w, screenH or h
    local base = math.max(1, math.min(1.6, sh / 768))
    local auto = math.min(base, sw * 0.96 / w, sh * 0.9 / h)
    return math.min(auto * user, sw * 0.98 / w, sh * 0.98 / h)
end

-- The game's own name for why it did not load an addon (ADDON_INTERFACE_VERSION is "Out of
-- date"), else the code itself.
function ns.ReasonText(reason)
    if not reason then return "?" end
    local text = _G["ADDON_" .. reason]
    return type(text) == "string" and text or reason
end

-- The minimap button: GulliToolkitDB.minimap = { hide = true|nil, angle = degrees }.
-- 0 degrees is right of the minimap, 90 is above it; the default sits at the lower left.
ns.MINIMAP_ANGLE = 225

function ns.MinimapAngle()
    local m = GulliToolkitDB and GulliToolkitDB.minimap
    return (m and tonumber(m.angle)) or ns.MINIMAP_ANGLE
end

function ns.MinimapShown()
    local m = GulliToolkitDB and GulliToolkitDB.minimap
    return not (m and m.hide)
end

function ns.SetMinimap(field, value)
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.minimap) ~= "table" then GulliToolkitDB.minimap = {} end
    GulliToolkitDB.minimap[field] = value
    if ns.PlaceMinimap then ns.PlaceMinimap() end
end

-- Reduce motion: every Gulli window, toast and HUD icon stops animating (S.Calm reads it).
function ns.Calm()
    return GulliToolkitDB ~= nil and GulliToolkitDB.calm == true
end

function ns.SetCalm(on)
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    GulliToolkitDB.calm = on and true or nil
    if ns.SyncCalm then ns.SyncCalm() end
end

-- Where the button goes: its offset from the minimap's centre. A square minimap puts it on
-- the edge of the square, a round one on the circle.
function ns.MinimapOffset(angle, radius, square)
    local a = math.rad(angle)
    local x, y = math.cos(a), math.sin(a)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    return x * radius, y * radius
end

-- The angle of the cursor around the minimap's centre, 0 to 360.
function ns.AngleTo(cx, cy, px, py)
    return math.deg(math.atan2(py - cy, px - cx)) % 360
end

-- Module buttons at the minimap: GulliToolkitDB.pins = { [module key] = angle, or false when
-- the player took the button away }; pinRings = { [module key] = 2 } for a button on the second
-- ring. A module the player never switched follows ns.PIN_DEFAULT (owner's decision of
-- 2026-11-20: a module shows its button unless the player turned it off); a module's button
-- shows only while the module runs.
ns.PIN_TRIES = 40
-- The modules whose button shows until the player turns it off; true: every module.
ns.PIN_DEFAULT = { CraftProfit = true, Crates = true, DungeonPrep = true, GroupBuffs = true,
                   WorthIt = true, VendorFlip = true, MyBisList = true, CraftsmansWrit = true, SimpleMacros = true, Treasury = true, BuffAdvisor = true, Combat = true }

function ns.PinDefault(key)
    return ns.PIN_DEFAULT == true or (type(ns.PIN_DEFAULT) == "table" and ns.PIN_DEFAULT[key] == true)
end

function ns.Pinned(key)
    local p = GulliToolkitDB and GulliToolkitDB.pins
    local v = p and p[key]
    if v == false then return false end
    if v ~= nil then return true end
    return ns.PinDefault(key)
end

function ns.PinAngle(key)
    local p = GulliToolkitDB and GulliToolkitDB.pins
    return p and tonumber(p[key]) or nil
end

function ns.PinRing(key)
    local r = GulliToolkitDB and GulliToolkitDB.pinRings
    return r and tonumber(r[key]) or 1
end

-- The first place beside the hub's button that no button has: steps of `step` degrees away
-- from it, up the left side first; when the ring is full, the second ring (steps of `step2`).
-- Returns the angle and the ring.
function ns.FreeAngle(step, step2)
    step = step or 26
    local hub = ns.MinimapAngle()
    local function try(ring, st)
        local used = ring == 1 and { hub } or {}
        for key, a in pairs(GulliToolkitDB and GulliToolkitDB.pins or {}) do
            if tonumber(a) and ns.PinRing(key) == ring then used[#used + 1] = tonumber(a) end
        end
        for i = 1, math.min(ns.PIN_TRIES, math.floor(360 / st) - 1) do
            local a = (hub - i * st) % 360
            local free = true
            for _, u in ipairs(used) do
                local d = math.abs(a - u) % 360
                if math.min(d, 360 - d) < st - 0.5 then free = false end
            end
            if free then return a end
        end
    end
    local a = try(1, step)
    if a then return a, 1 end
    a = try(2, step2 or math.max(1, math.floor(step * 0.7)))
    if a then return a, 2 end
    return (hub - step) % 360, 1
end

function ns.SetPinned(key, on, step)
    if not key then return end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.pins) ~= "table" then GulliToolkitDB.pins = {} end
    if on then
        if not tonumber(GulliToolkitDB.pins[key]) then
            local a, ring = ns.FreeAngle(step or ns.pinStep, ns.pinStep2)
            ns.SetPinAngle(key, a, ring, true)
        end
    else
        GulliToolkitDB.pins[key] = false
        if GulliToolkitDB.pinRings then GulliToolkitDB.pinRings[key] = nil end
    end
    if ns.PlacePins then ns.PlacePins() end
    if ns.Refresh then ns.Refresh() end
end

-- Moves a module's button: an angle, and the ring when it changes. force: also when the
-- player had taken it away (SetPinned puts it back).
function ns.SetPinAngle(key, angle, ring, force)
    if not force and not ns.Pinned(key) then return end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.pins) ~= "table" then GulliToolkitDB.pins = {} end
    GulliToolkitDB.pins[key] = angle
    if ring then
        if type(GulliToolkitDB.pinRings) ~= "table" then GulliToolkitDB.pinRings = {} end
        GulliToolkitDB.pinRings[key] = ring > 1 and ring or nil
    end
end

-- The module buttons the minimap shows now: the pinned modules that run and can be opened.
-- A module that is off, paused or waits for a reload keeps its pin and gets the button back.
function ns.Pins(rows)
    local out = {}
    for _, r in ipairs(rows or ns.List()) do
        if ns.Pinned(r.key) and r.state == "ready" and r.on and r.info and type(r.info.open) == "function" then
            out[#out + 1] = r
        end
    end
    return out
end

function ns.PinnedCount(rows)
    local n = 0
    for _, r in ipairs(rows or ns.List()) do if ns.Pinned(r.key) then n = n + 1 end end
    return n
end

-- The module's line of the home page, for its button's tooltip; nil when it has nothing to say.
function ns.SummaryOf(row)
    local fn = row and not row.paused and row.info and row.info.summary
    if type(fn) ~= "function" then return nil end
    local ok, text = ns.Try(row.key, fn)
    if ok and type(text) == "string" and text ~= "" then return text end
end

function ns.Version()
    return version() or ""
end

function ns.OpenModule(key)
    local want = (key or ""):lower()
    for k, info in pairs(Toolkit.modules) do
        if k:lower() == want and type(info.open) == "function" then
            info.open()
            return true
        end
    end
    return false
end

-- Switch a module on or off in the game's AddOns list; it takes effect after a reload.
-- Returns false when the game did not take the change.
function ns.SetEnabled(row, on)
    if not row.addon then return end
    setEnabled(row.addon, on)
    local took = isOn(row.addon) == on
    -- The first setup switches many at once and reports them in one line (ns.ApplySetup).
    if not took and not ns.quietSwitch then ns.Print(L.SWITCH_FAILED:format(row.title or row.key)) end
    if ns.Refresh then ns.Refresh() end
    return took
end

-- The hub's switch: a module that runs and can pause stops or starts at once; any other module is
-- switched in the game's AddOns list and waits for a reload. Switching on also ends a pause.
function ns.Switch(row, on)
    if not row then return false end
    if row.canPause and row.loadOn then
        setPaused(row.info, row.key, not on)
        if ns.PlacePins then ns.PlacePins() end
        if ns.Refresh then ns.Refresh() end
        return true
    end
    if on and Toolkit.IsPaused(row.key) then setPaused(row.info, row.key, false) end
    if not row.addon then return false end
    return ns.SetEnabled(row, on)
end

-- Load or do not load the module at all (the game's AddOns list, after a reload), for the card.
function ns.SetLoaded(row, on)
    if on and Toolkit.IsPaused(row.key) then setPaused(row.info, row.key, false) end
    return ns.SetEnabled(row, on)
end

-- What the game answers about one module, for a bug report (/gulli debug <module>).
function ns.Debug(key)
    local want = (key or ""):lower()
    for _, row in ipairs(ns.List()) do
        if row.addon and (row.key:lower() == want or row.addon:lower() == want) then
            local lines = { row.addon .. ": loaded=" .. tostring(isLoaded(row.addon)) .. " on=" .. tostring(row.on)
                            .. " state=" .. tostring(row.state) }
            for _, c in ipairs(charForms()) do
                local okS, st = pcall(A.GetAddOnEnableState or function() end, row.addon, c)
                local okL, can, why = pcall(A.IsAddOnLoadable or IsAddOnLoadable or function() end, row.addon, c)
                lines[#lines + 1] = (c:find("%-") and "guid" or "name") .. ": enable=" .. tostring(okS and st or "error")
                    .. " loadable=" .. tostring(okL and can or "error") .. " " .. tostring(why)
            end
            local okA, all = pcall(A.GetAddOnEnableState or function() end, row.addon)
            lines[#lines + 1] = "all: enable=" .. tostring(okA and all or "error")
            for _, l in ipairs(lines) do ns.Print(l) end
            return lines
        end
    end
end

-- A reload is needed when a row's switch and what runs disagree.
function ns.NeedsReload()
    for _, row in ipairs(ns.List()) do
        if row.state == "reload" then return true end
    end
    return false
end

-- How long the hub's last open took, step by step, for /gulli perf: { total, steps = { { name,
-- ms } } }. A module's own work (its summary, session, window) is a step named by the module.
local function clock() return debugprofilestop and debugprofilestop() or nil end
ns.perf = nil
function ns.PerfStart()
    ns.perfRec = { steps = {}, at = clock() }
end
function ns.PerfAdd(name, ms)
    local rec = ns.perfRec
    if not rec or not ms then return end
    for _, st in ipairs(rec.steps) do
        if st.name == name then st.ms = st.ms + ms; return end
    end
    rec.steps[#rec.steps + 1] = { name = name, ms = ms }
end
-- Runs fn and counts its time as the step `name` of the open being measured.
function ns.PerfRun(name, fn, ...)
    local t0 = ns.perfRec and clock()
    local a, b, c, d = fn(...)
    if t0 then ns.PerfAdd(name, clock() - t0) end
    return a, b, c, d
end
function ns.PerfEnd()
    local rec = ns.perfRec
    if not rec then return end
    local now = clock()
    rec.total = (now and rec.at) and (now - rec.at) or 0
    table.sort(rec.steps, function(a, b) return a.ms > b.ms end)
    ns.perf, ns.perfRec = rec, nil
end
function ns.PrintPerf()
    local rec = ns.perf
    if not rec then ns.Print(L.PERF_NONE); return end
    ns.Print(L.PERF_HEAD:format(math.floor(rec.total + 0.5)))
    for i = 1, math.min(8, #rec.steps) do
        local st = rec.steps[i]
        ns.Print("  " .. st.name .. ": " .. math.floor(st.ms + 0.5) .. " ms")
    end
end

-- Calls a module's function (its summary or session) in a pcall, counts its time for /gulli perf,
-- and then gives the frame back when the hub's drawing job has spent its slice, so twenty
-- modules never add up to one long frame. The tick is outside the pcall: a coroutine cannot
-- yield across it in Lua 5.1.
local function callModule(r, what, fn)
    local t0 = ns.perfRec and clock()
    local ok, a, b, c = ns.Try(r.key, fn)
    if t0 then ns.PerfAdd(r.title or r.key, clock() - t0) end
    local S = ns.Skin
    if S and S.JobTick then S.JobTick() end
    return ok, a, b, c
end
ns.CallModule = callModule

-- The home page ---------------------------------------------------------------------------------

-- One short line per module that gives a summary ("Level 24 in 1 h 10 min"), for the hub's home
-- page: { { row, text, icon } }. Every module that runs counts, also one that waits for a reload
-- after it was switched off. A summary that fails or says nothing is left out.
function ns.Summaries(rows)
    local out = {}
    for _, r in ipairs(rows or ns.List()) do
        local fn = not r.paused and r.info and r.info.summary
        if type(fn) == "function" then
            local ok, text, icon, stat = callModule(r, "summary", fn)
            if ok and type(text) == "string" and text ~= "" then
                out[#out + 1] = { row = r, text = text, icon = (type(icon) == "string" and icon) or r.icon,
                                  stat = type(stat) == "table" and stat or nil }
            end
        end
    end
    return out
end

-- What a summary's tile shows: the key number big, a short label after it, and how it is
-- toned. The number is the one the line starts with ("3 junk items" -> 3, "junk items"); a
-- module may say more in the third value of its summary:
-- { value = 8 (the number, when the line does not start with it), label = "to pick up",
--   tone = "bad" | "warn" | "good", pips = { have, of } (small marks instead of the label),
--   ready = "BAGS" (the Ready check that shows the same: the tile gives way to it),
--   quiet = true (nothing to do: the first tile to go when there are too many) }.
function ns.TileOf(s)
    local stat = s.stat or {}
    local first = (s.text:match("^[^\n]*")) or s.text
    local value, label = first:match("^(%d[%d%.,/]*)%s+(.+)$")
    if stat.value ~= nil then value, label = tostring(stat.value), first end
    if type(stat.label) == "string" and stat.label ~= "" then label = stat.label end
    local pips
    if type(stat.pips) == "table" and tonumber(stat.pips[1]) and tonumber(stat.pips[2]) then
        local of = math.max(1, math.min(ns.PIPS_MAX, math.floor(tonumber(stat.pips[2]))))
        pips = { math.max(0, math.min(of, math.floor(tonumber(stat.pips[1])))), of }
    end
    local tone = stat.tone
    if tone ~= "bad" and tone ~= "warn" and tone ~= "good" then tone = nil end
    return { row = s.row, icon = s.icon, text = s.text, value = value, label = label or first,
             tone = tone, pips = pips, quiet = stat.quiet and true or false,
             ready = type(stat.ready) == "string" and stat.ready or nil }
end
ns.PIPS_MAX = 10
ns.TILES_MAX = 6

-- The tiles of the home page: what needs the player first (bad, then warn), the quiet ones
-- last, at most ns.TILES_MAX. A tile gives way to the Ready check that shows the same
-- (shown: check key -> true) and to the session card of its own module (skip: module key).
local TONE_RANK = { bad = 1, warn = 2 }
function ns.Tiles(rows, shown, skip, max)
    local out = {}
    for i, s in ipairs(ns.Summaries(rows)) do
        local t = ns.TileOf(s)
        if t.row.key ~= skip and not (t.ready and shown and shown[t.ready]) then
            t.rank, t.i = t.quiet and 4 or TONE_RANK[t.tone or ""] or 3, i
            out[#out + 1] = t
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.i < b.i
    end)
    for i = #out, (max or ns.TILES_MAX) + 1, -1 do out[i] = nil end
    return out
end

-- What a module gives the session card of the home page through `session`:
-- { value = "19k", unit = "XP / h", line = "Level 48 in 1 h 30 min", span = "1 h 12 min",
--   bars = { numbers, oldest first, at most ns.SESSION_BARS }, progress = { value = 0..1,
--   extra = 0..1 (a lighter part after it), left = "47", right = "77%" },
--   at = when it last gained (time()), tile = { icon, value, label } (its small tile while
--   another source leads), facts = { short texts for the quiet line }, tip = { icon, head, value,
--   rows = { { left, right } } } (its part of the card's tooltip) }.
-- value makes it a source that can lead the card; a module with only a tile gives no value.
-- The card itself is ns.SessionCard (Session.lua), which adds the core's own honor and gold.
ns.SESSION_BARS = 12
local function text(v) return v ~= nil and tostring(v) or nil end
function ns.SessionOf(r)
    local fn = r and r.running and not r.paused and r.info and r.info.session
    if type(fn) ~= "function" then return nil end
    local ok, d = callModule(r, "session", fn)
    if not ok or type(d) ~= "table" then return nil end
    local tile
    if type(d.tile) == "table" and d.tile.value ~= nil then
        tile = { icon = d.tile.icon or r.icon, value = tostring(d.tile.value), label = tostring(d.tile.label or r.title or "") }
    end
    -- what the looted items would bring: the card adds it to the gold (never a secret value); below
    -- zero when crafting cost more than it made
    local worth = d.worth
    if type(worth) ~= "number" or (issecretvalue and issecretvalue(worth)) or worth ~= worth
        or worth == math.huge or worth == -math.huge then worth = nil end
    if d.value == nil and not tile and not worth then return nil end
    local bars = {}
    if type(d.bars) == "table" then
        local from = math.max(1, #d.bars - ns.SESSION_BARS + 1)
        for i = from, #d.bars do bars[#bars + 1] = math.max(0, tonumber(d.bars[i]) or 0) end
    end
    local pr
    if type(d.progress) == "table" and tonumber(d.progress.value) then
        local v = math.max(0, math.min(1, tonumber(d.progress.value)))
        pr = { value = v, extra = math.max(0, math.min(1 - v, tonumber(d.progress.extra) or 0)),
               left = tostring(d.progress.left or ""), right = tostring(d.progress.right or "") }
    end
    local facts = {}
    if type(d.facts) == "table" then
        for _, f in ipairs(d.facts) do if type(f) == "string" and f ~= "" then facts[#facts + 1] = f end end
    end
    local tip
    if type(d.tip) == "table" and d.tip.head ~= nil then
        tip = { icon = d.tip.icon or r.icon, head = tostring(d.tip.head), value = tostring(d.tip.value or ""), rows = {} }
        if type(d.tip.rows) == "table" then
            for _, row in ipairs(d.tip.rows) do
                if type(row) == "table" and row[1] ~= nil then
                    tip.rows[#tip.rows + 1] = { tostring(row[1]), tostring(row[2] or ""), row[3] and true or false }
                end
            end
        end
    end
    return { row = r, value = text(d.value), unit = tostring(d.unit or ""), line = tostring(d.line or ""),
             span = tostring(d.span or ""), bars = bars, progress = pr, at = tonumber(d.at), tile = tile,
             facts = facts, tip = tip, worth = worth }
end

-- The Recent feed for the home page: lines of one module that follow each other are one row,
-- the newest text with how many there were. { key, text, t, n }
function ns.FeedRows()
    local out = {}
    for _, e in ipairs(ns.Feed()) do
        local last = out[#out]
        if last and last.key == e.key then
            last.n = last.n + 1
        else
            out[#out + 1] = { key = e.key, text = e.text, t = e.t, n = 1 }
        end
    end
    return out
end

-- The ring of the Ready card: `ticks` marks around a circle, a run per check (in the list's
-- order) with one mark left dark between two checks. tick -> true (met), false (not), nil (gap).
function ns.RingTicks(list, ticks)
    local out, n = {}, #list
    for i, c in ipairs(list) do
        local from, to = math.floor((i - 1) * ticks / n) + 1, math.floor(i * ticks / n)
        if n > 1 then to = to - 1 end
        for k = from, to do out[k] = c.ok and true or false end
    end
    return out
end

-- The state of the whole set for the home page: how many modules are on and run, which wait for
-- a reload, which the game refuses, which were updated, and the memory they use (heaviest first).
function ns.Overview(rows)
    rows = rows or ns.List()
    local o = { on = 0, total = 0, running = 0, reload = {}, blocked = {}, new = {}, paused = {}, heavy = {}, kb = 0 }
    local get = memoryAt and (A.GetAddOnMemoryUsage or GetAddOnMemoryUsage)
    for _, r in ipairs(rows) do
        o.total = o.total + 1
        if r.on then o.on = o.on + 1 end
        if r.running and not r.paused then o.running = o.running + 1 end
        if r.state == "reload" then o.reload[#o.reload + 1] = r end
        if r.state == "blocked" then o.blocked[#o.blocked + 1] = r end
        if r.paused then o.paused[#o.paused + 1] = r end
        if r.new and r.running then o.new[#o.new + 1] = r end
        if r.running and r.addon and get then
            local ok, kb = pcall(get, r.addon)
            kb = ok and tonumber(kb)
            if kb and kb > 0 then
                o.kb = o.kb + kb
                o.heavy[#o.heavy + 1] = { row = r, kb = kb }
            end
        end
    end
    table.sort(o.heavy, function(a, b) return a.kb > b.kb end)
    o.errors = #ns.Errors()
    return o
end

-- Kilobytes as "820 KB" or "2.4 MB".
function ns.Size(kb)
    if kb >= 1024 then return string.format("%.1f MB", kb / 1024) end
    return string.format("%d KB", math.floor(kb + 0.5))
end

-- The module the hub showed last (it opens there next time), nil for the home page.
function ns.Last()
    return GulliToolkitDB and GulliToolkitDB.last
end

function ns.SetLast(key)
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    GulliToolkitDB.last = key
end

-- The player opened the module: it is no longer new.
function ns.MarkSeen(row)
    if not (row and row.version) then return end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.seen) ~= "table" then GulliToolkitDB.seen = {} end
    GulliToolkitDB.seen[row.key] = row.version
end

-- Sets of modules for a kind of play, switched on together; the other modules go off.
ns.PRESETS = {
    { key = "Quests", icon = "Interface\\Icons\\INV_Scroll_03", modules = { "QuestCleaner", "AutoQuest", "PartyQuests", "DungeonPrep", "Tooltip", "XP", "Merchant" } },
    { key = "Trade", icon = "Interface\\Icons\\INV_Misc_Coin_01", modules = { "BagSpace", "Restock", "Merchant", "Mail", "CraftProfit", "Tooltip", "Chores" } },
    { key = "Dungeons", icon = "Interface\\Icons\\INV_Misc_Key_14", modules = { "GroupBuffs", "DungeonPrep", "InstanceLimit", "Attune", "Loot", "Bulletin",
                                    "PartyQuests", "Reminders", "Merchant" } },
    { key = "Minimum", icon = "Interface\\Icons\\INV_Misc_Gear_01", modules = { "Merchant", "Tooltip", "XP" } },
}

local function presetOf(key)
    for _, p in ipairs(ns.PRESETS) do if p.key == key then return p end end
end

-- Switches the preset's modules on and every other installed module off. Returns how many
-- switches changed; they take effect after a reload.
function ns.ApplyPreset(key)
    local p = presetOf(key)
    if not p then return 0 end
    local want = {}
    for _, k in ipairs(p.modules) do want[k] = true end
    local n = 0
    for _, row in ipairs(ns.List()) do
        if row.addon and row.on ~= (want[row.key] == true) then
            ns.Switch(row, want[row.key] == true)
            n = n + 1
        end
    end
    return n
end

-- Every installed module of a category on or off at once.
function ns.SetGroup(category, on)
    local n = 0
    for _, row in ipairs(ns.List()) do
        if row.addon and row.category == category and row.on ~= on then
            ns.Switch(row, on)
            n = n + 1
        end
    end
    return n
end

-- Frames on the screen. Each running module lists its frames in Register `frames`:
-- { key, label, icon, get = function() shown end, set = function(on) end }; a frame without
-- get and set is a notice that only gets a place. ns.Frames() gives every one with its module
-- (`module`, `title`, `label` the hub's FR_<Module> text when it has one), the hub's notice
-- stack last.
function ns.Frames()
    local out = {}
    for _, row in ipairs(ns.List()) do
        local info = Toolkit.modules[row.key]
        if info and row.running and not row.paused and type(info.frames) == "table" then
            for _, fr in ipairs(info.frames) do
                if type(fr) == "table" then
                    local own = ns.T.en["FR_" .. row.key] and L["FR_" .. row.key]
                    out[#out + 1] = { module = row.key, key = fr.key or row.key, title = row.title,
                                      -- a module with several frames names each one itself
                                      label = (#info.frames > 1 and fr.label) or own or fr.label or row.title,
                                      icon = row.icon or fr.icon,
                                      get = type(fr.get) == "function" and fr.get or nil,
                                      set = type(fr.set) == "function" and fr.set or nil }
                end
            end
        end
    end
    out[#out + 1] = { module = "Toolkit", key = "toasts", title = L.FR_ALL, label = L.FR_TOASTS,
                      icon = "Interface\\Icons\\INV_Letter_15" }
    return out
end

local function shown(fr)
    if not fr.get then return nil end
    local ok, v = ns.Try(fr.module, fr.get)
    return ok and v and true or false
end
ns.FrameShown = shown

-- How many frames that can be hidden show now, and how many there are.
function ns.FrameCount(frames)
    local on, total = 0, 0
    for _, fr in ipairs(frames or ns.Frames()) do
        if fr.get then
            total = total + 1
            if shown(fr) then on = on + 1 end
        end
    end
    return on, total
end

-- Shows or hides one frame through its module.
function ns.SetFrameShown(fr, on)
    if fr.set then ns.Try(fr.module, fr.set, on and true or false) end
    if ns.RefreshUnlock then ns.RefreshUnlock() end
end

-- The place of the notice stack, saved in GulliToolkitDB.toastAt and read by every Skin copy.
function ns.ApplyToastPlace()
    GulliHUD = GulliHUD or {}
    GulliHUD.toastAt = GulliToolkitDB and GulliToolkitDB.toastAt or nil
    local S = ns.Skin
    if S and S.RestackToasts then S.RestackToasts() end
end

-- The Unlock mode (owner's decision, EllesmereUI-like): every frame of every running module
-- shows with its mover over a grid, a panel lists them with their switches, and the mode ends
-- with Save (keep) or Cancel (every place and switch as before). Frames are locked outside it.
-- ns.SetMoving(true) starts it, ns.SetMoving(false) saves, ns.SetMoving(false, true) cancels.
-- Returns how many modules have frames to move, or nil when a fight refuses the start: the
-- modules' secure buttons cannot change in combat (ADDON_ACTION_BLOCKED).
ns.moving = false
function ns.SetMoving(on, cancel)
    on = on and true or false
    local S = ns.Skin
    if on and not ns.moving and InCombatLockdown and InCombatLockdown() then
        ns.Print(L.UNLOCK_COMBAT)
        return nil
    end
    if on and not ns.moving then
        ns.toastBefore = GulliToolkitDB and GulliToolkitDB.toastAt or false
        ns.before = {}
        for _, fr in ipairs(ns.Frames()) do
            if fr.get then ns.before[fr.module .. "." .. fr.key] = { fr = fr, on = shown(fr) } end
        end
    elseif not on and ns.moving then
        if cancel then
            if S and S.MoversRestore then S.MoversRestore() end
            for _, b in pairs(ns.before or {}) do
                if shown(b.fr) ~= b.on then ns.Try(b.fr.module, b.fr.set, b.on) end
            end
            if ns.toastBefore ~= nil then
                if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
                GulliToolkitDB.toastAt = ns.toastBefore or nil
                ns.ApplyToastPlace()
            end
        elseif S and S.MoversCommit then
            S.MoversCommit()
        end
        ns.before, ns.toastBefore = nil, nil
    end
    ns.moving = on
    local n = 0
    for _, info in pairs(Toolkit.modules) do
        if type(info.move) == "function" and ns.Try(info.key, info.move, ns.moving) then n = n + 1 end
    end
    if ns.MoveOverlay then ns.MoveOverlay(ns.moving) end
    if ns.Refresh then ns.Refresh() end
    return n
end

-- For a module's own "Place on the screen" button: opens the Unlock mode.
function Toolkit.Unlock()
    if not ns.moving then ns.SetMoving(true) end
    return true
end

-- The module's own defaults again.
function ns.Reset(row)
    local fn = row and row.info and row.info.reset
    if type(fn) ~= "function" then return false end
    local ok = ns.Try(row.key, fn)
    if ns.Refresh then ns.Refresh() end
    return ok
end

function ns.Memory(row)
    local kb = row and row.addon and memoryKB(row.addon)
    if not kb then return nil end
    return ns.Size(kb)
end

-- Export and import of every Gulli setting as one line of text --------------------------------

-- The saved variables of the toolkit and every installed module.
function ns.SavedNames()
    local names, seen = { "GulliToolkitDB" }, { GulliToolkitDB = true }
    local addons = { ADDON }
    for _, a in pairs(installed()) do addons[#addons + 1] = a end
    for _, a in ipairs(addons) do
        for _, field in ipairs({ "SavedVariables", "SavedVariablesPerCharacter" }) do
            for n in tostring(metadata(a, field) or ""):gmatch("[%w_]+") do
                if n:match("^Gulli") and not seen[n] then seen[n] = true; names[#names + 1] = n end
            end
        end
    end
    table.sort(names)
    return names
end

-- "|" starts an escape in the game's edit boxes, so it never appears in the text.
local ESC = { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["|"] = "\\p" }
local UNESC = { ["\\"] = "\\", ['"'] = '"', n = "\n", p = "|" }

local function write(v, out, depth)
    local t = type(v)
    if t == "string" then
        out[#out + 1] = '"' .. v:gsub('[\\"\n|]', ESC) .. '"'
    elseif t == "number" then
        out[#out + 1] = (v == math.floor(v) and math.abs(v) < 2 ^ 53) and string.format("%d", v)
            or string.format("%.14g", v)
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    elseif t == "table" and depth < 30 then
        local keys = {}
        for k in pairs(v) do
            if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            local before = #out
            write(k, out, depth + 1)
            out[#out + 1] = "="
            write(v[k], out, depth + 1)
            if out[#out] == "=" then
                for i = #out, before + 1, -1 do out[i] = nil end
            else
                out[#out + 1] = ";"
            end
        end
        out[#out + 1] = "}"
    end
end

function ns.Serialize(v)
    local out = {}
    write(v, out, 0)
    return table.concat(out)
end

-- Limits of a line to import: settings are small, so anything bigger is not ours (or a bomb).
ns.IMPORT_MAX = 512 * 1024   -- characters
ns.IMPORT_NODES = 50000      -- values in the whole line
ns.IMPORT_STRING = 4096      -- characters of one text
ns.IMPORT_DEPTH = 8          -- tables inside a setting

local function finite(n) return n == n and n ~= math.huge and n ~= -math.huge end

-- The parser itself; it yields now and then, so the caller can spread it over frames.
local function parse(s)
    local pos, nodes = 1, 0
    local find, sub = string.find, string.sub
    local function fail() error("bad", 0) end
    local function str()
        local buf = {}
        pos = pos + 1
        while true do
            local i = find(s, '[\\"]', pos)
            if not i then fail() end
            buf[#buf + 1] = sub(s, pos, i - 1)
            if sub(s, i, i) == '"' then
                pos = i + 1
                local out = table.concat(buf)
                if #out > ns.IMPORT_STRING then fail() end
                return out
            end
            local e = UNESC[sub(s, i + 1, i + 1)]
            if not e then fail() end
            buf[#buf + 1] = e
            pos = i + 2
        end
    end
    local value
    value = function(depth)
        if depth > 30 then fail() end
        nodes = nodes + 1
        if nodes > ns.IMPORT_NODES then fail() end
        if nodes % 2000 == 0 then coroutine.yield(pos / #s) end
        local c = sub(s, pos, pos)
        if c == '"' then return str() end
        if c == "T" then pos = pos + 1; return true end
        if c == "F" then pos = pos + 1; return false end
        if c == "{" then
            pos = pos + 1
            local t = {}
            while sub(s, pos, pos) ~= "}" do
                local k = value(depth + 1)
                if type(k) ~= "string" and type(k) ~= "number" then fail() end
                if sub(s, pos, pos) ~= "=" then fail() end
                pos = pos + 1
                t[k] = value(depth + 1)
                if sub(s, pos, pos) ~= ";" then fail() end
                pos = pos + 1
            end
            pos = pos + 1
            return t
        end
        local num = s:match("^%-?[%d%.]+[eE]?[%-+]?%d*", pos)
        local n = num and tonumber(num)
        if not n or not finite(n) then fail() end
        pos = pos + #num
        return n
    end
    local v = value(0)
    if pos ~= #s + 1 then fail() end
    return v
end

-- Reads what ns.Serialize wrote; anything else is refused. Never runs the text. Inside a job
-- (S.Job) it gives the frame back now and then; alone it runs at once.
function ns.Deserialize(s)
    if type(s) ~= "string" or #s > ns.IMPORT_MAX then return nil end
    local co = coroutine.create(parse)
    local ok, res = coroutine.resume(co, s)
    while ok and coroutine.status(co) ~= "dead" do
        local S = ns.Skin
        if S and S.JobTick then S.JobTick(tonumber(res) or 0) end
        ok, res = coroutine.resume(co)
    end
    if not ok then return nil end
    return res
end

-- What is exported: settings only, never a character's data, histories, prices or caches
-- (owner's decision of 2026-12-04, audit B7). Each entry names a saved variable, optionally a
-- table inside it (`path`), and its keys: `keys` maps a name to its default (the value must
-- have the default's type), `also` lists more names (the value must have the live value's type).
-- A module gives its own entries through `export` in Register (a function, read when needed);
-- a module that gives none exports nothing.
local CORE_EXPORT = {
    db = "GulliToolkitDB",
    keys = { scale = 1, calm = false, protected = {}, minimap = {}, pins = {}, pinRings = {},
             paused = {}, ready = {}, unlock = {}, tweaks = {} },
}

function ns.ExportSpecs()
    local specs = { CORE_EXPORT }
    for key, info in pairs(Toolkit.modules) do
        if type(info.export) == "function" then
            local ok, list = ns.Try(key, info.export)
            if ok and type(list) == "table" then
                for _, e in ipairs(list) do
                    if type(e) == "table" and type(e.db) == "string" and e.db:match("^Gulli[%w_]*DB$") then
                        specs[#specs + 1] = e
                    end
                end
            end
        end
    end
    return specs
end

-- A copy of a setting's table with only plain values: no functions, no loops, no inf.
local function scrub(v, depth, budget)
    local t = type(v)
    if t == "boolean" then return v end
    if t == "number" then return finite(v) and v or nil end
    if t == "string" then return #v <= ns.IMPORT_STRING and v or nil end
    if t ~= "table" or depth > ns.IMPORT_DEPTH then return nil end
    local out = {}
    for k, x in pairs(v) do
        budget.n = budget.n - 1
        if budget.n < 0 then return nil end
        if (type(k) == "string" and #k <= 200) or (type(k) == "number" and finite(k)) then
            out[k] = scrub(x, depth + 1, budget)
        end
    end
    return out
end

local function walk(root, path)
    if type(root) ~= "table" then return nil end
    if path == nil then return root end
    local t = root[path]
    return type(t) == "table" and t or nil
end

-- The values of one entry that fit: right type, plain, within the limits. live is the table the
-- module has now (for the type of an `also` name), or nil.
local function pick(e, from, live, budget)
    local out, n = {}, 0
    local function take(name, want)
        local v = from[name]
        if v == nil then return end
        if want and type(v) ~= want then return end
        if not want and type(v) ~= "boolean" and type(v) ~= "number" and type(v) ~= "string" and type(v) ~= "table" then return end
        v = scrub(v, 1, budget)
        if v ~= nil then out[name] = v; n = n + 1 end
    end
    if type(e.keys) == "table" then
        for name, default in pairs(e.keys) do
            if type(name) == "string" then take(name, type(default)) end
        end
    end
    if type(e.also) == "table" then
        for _, name in ipairs(e.also) do
            if type(name) == "string" then
                local cur = live and live[name]
                take(name, cur ~= nil and type(cur) or nil)
            end
        end
    end
    return out, n
end

local PREFIX, OLD_PREFIX = "GULLI2:", "GULLI1:"

-- Every Gulli setting as one line to copy to another computer, phone or handheld. Only the
-- settings: what a character did, saw or bought stays where it is.
function ns.Export()
    local all, budget = {}, { n = ns.IMPORT_NODES }
    for _, e in ipairs(ns.ExportSpecs()) do
        local from = walk(_G[e.db], e.path)
        if from then
            local vals, n = pick(e, from, from, budget)
            if n > 0 then
                all[e.db] = all[e.db] or {}
                if e.path then
                    all[e.db][e.path] = all[e.db][e.path] or {}
                    for k, v in pairs(vals) do all[e.db][e.path][k] = v end
                else
                    for k, v in pairs(vals) do all[e.db][k] = v end
                end
            end
        end
    end
    return PREFIX .. ns.Serialize(all)
end

-- What a line holds that the installed modules take, as a list of { db, path, key, value }, or
-- nil and why ("big" or "bad"). Reads GULLI2 and the older GULLI1 (which held whole tables).
function ns.ReadImport(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    local body
    if text:sub(1, #PREFIX) == PREFIX then body = text:sub(#PREFIX + 1)
    elseif text:sub(1, #OLD_PREFIX) == OLD_PREFIX then body = text:sub(#OLD_PREFIX + 1)
    else return nil, "bad" end
    if #body > ns.IMPORT_MAX then return nil, "big" end
    local all = ns.Deserialize(body)
    if type(all) ~= "table" then return nil, "bad" end
    local list, budget = {}, { n = ns.IMPORT_NODES }
    for _, e in ipairs(ns.ExportSpecs()) do
        local from = walk(all[e.db], e.path)
        if from then
            local vals = pick(e, from, walk(_G[e.db], e.path), budget)
            for k, v in pairs(vals) do
                list[#list + 1] = { db = e.db, path = e.path, key = k, value = v }
            end
        end
    end
    return list
end

-- Loads a line from ns.Export. Nothing live changes: the settings wait in
-- GulliToolkitDB.pendingImport and go into each saved variable when its addon loads after the
-- reload, before the module starts. Returns the number of saved variables that will change, or
-- nil and why ("big", "bad").
function ns.Import(text)
    local list, why = ns.ReadImport(text)
    if not list then return nil, why end
    local dbs, n = {}, 0
    for _, x in ipairs(list) do
        if not dbs[x.db] then dbs[x.db] = true; n = n + 1 end
    end
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    GulliToolkitDB.pendingImport = #list > 0 and { at = time and time() or 0, list = list } or nil
    return n
end

-- The same from a click: parsed as a job, so a long line never stops the game. done(n, why).
function ns.ImportJob(text, done)
    local S = ns.Skin
    if not (S and S.Job) then return done(ns.Import(text)) end
    S.Job("gulliImport", function() return { ns.Import(text) } end,
        function(r) done(r[1], r[2]) end,
        function() done(nil, "bad") end)
end

-- Lays the waiting settings into the saved variables that exist now (the addon that owns them
-- just loaded). What was laid in leaves the list; the rest waits for its addon.
function ns.ApplyImport()
    local db = GulliToolkitDB
    local p = db and db.pendingImport
    if type(p) ~= "table" or type(p.list) ~= "table" then return 0 end
    local left, done = {}, 0
    for _, x in ipairs(p.list) do
        local root = type(x) == "table" and type(x.db) == "string" and x.db:match("^Gulli[%w_]*DB$") and _G[x.db]
        if type(root) == "table" and type(x.key) == "string" then
            local t = root
            if x.path then
                if type(root[x.path]) ~= "table" then root[x.path] = {} end
                t = root[x.path]
            end
            t[x.key] = x.value
            done = done + 1
        elseif type(x) == "table" then
            left[#left + 1] = x
        end
    end
    -- a module that never comes back (uninstalled) does not keep its part for ever
    if #left == 0 or (time and p.at and time() - p.at > 7 * 86400) then db.pendingImport = nil
    else p.list = left end
    return done
end

-- Versions in the group --------------------------------------------------------------------------

-- -1, 0 or 1 by the numbers of two versions ("1.10.0" is newer than "1.9.2").
function ns.CompareVersions(a, b)
    local pa, pb = {}, {}
    for n in tostring(a or ""):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b or ""):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

ns.VERSION_PREFIX = "GulliTK"

-- Our versions as addon messages, at most 240 characters each: "V|Core=1.6.0|XP=1.4.0".
function ns.VersionMessages()
    local parts = { "Core=" .. (version() or "0") }
    for _, row in ipairs(ns.List()) do
        if row.state == "ready" and row.version then parts[#parts + 1] = row.key .. "=" .. row.version end
    end
    local out, cur = {}, "V"
    for _, p in ipairs(parts) do
        if #cur + 1 + #p > 240 then out[#out + 1] = cur; cur = "V" end
        cur = cur .. "|" .. p
    end
    out[#out + 1] = cur
    return out
end

-- Newer versions a group member has: { { key, theirs, ours } }, each told once per session.
local told = {}
function ns.ReadVersions(msg)
    local newer = {}
    if type(msg) ~= "string" or msg:sub(1, 2) ~= "V|" then return newer end
    local mine = { Core = version() }
    for _, row in ipairs(ns.List()) do
        if row.state == "ready" then mine[row.key] = row.version end
    end
    for key, ver in msg:gmatch("|([%w_]+)=([%d%.]+)") do
        if mine[key] and ns.CompareVersions(ver, mine[key]) > 0
            and (not told[key] or ns.CompareVersions(ver, told[key]) > 0) then
            told[key] = ver
            newer[#newer + 1] = { key = key, theirs = ver, ours = mine[key] }
        end
    end
    return newer
end

local function sendVersions()
    local C = C_ChatInfo
    local channel = ns.Game.GroupChannel()
    if not (C and C.SendAddonMessage) or not channel then return false end
    for _, m in ipairs(ns.VersionMessages()) do pcall(C.SendAddonMessage, ns.VERSION_PREFIX, m, channel) end
    return true
end

-- At most once a minute, so a busy raid roster does not flood the channel. A change that comes
-- sooner is told when the minute is over, so somebody who joined then hears of it too; a look
-- outside a group sends nothing and starts no minute.
ns.VERSION_GAP = 60
local lastSent, sendWaits = 0, false
function ns.SendVersions()
    local wait = ns.VERSION_GAP - (time() - lastSent)
    if wait <= 0 then
        if sendVersions() then lastSent = time() end
    elseif not sendWaits and C_Timer and C_Timer.After then
        sendWaits = true
        C_Timer.After(wait, function() sendWaits = false; ns.SendVersions() end)
    end
end

function ns.OnVersions(msg)
    for _, n in ipairs(ns.ReadVersions(msg)) do
        local name = n.key == "Core" and L.TITLE or (ns.T.en["M_" .. n.key] and L["M_" .. n.key]) or n.key
        ns.Print(L.NEWER_VERSION:format(name, n.theirs, n.ours))
    end
end

-- /gulli help: the toolkit's commands, then each module's.
-- Errors of our own addons, kept in GulliToolkitDB.errors (newest first) so the player can copy
-- them into a bug report. Only errors whose message or stack names a Gulli-<Name> file count.
ns.ERRORS_MAX = 50

local function errorList()
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.errors) ~= "table" then GulliToolkitDB.errors = {} end
    return GulliToolkitDB.errors
end

function ns.Errors()
    return GulliToolkitDB and GulliToolkitDB.errors or {}
end

function ns.ClearErrors()
    if GulliToolkitDB then GulliToolkitDB.errors = {} end
end

-- The Gulli addon a message or stack points at, such as "Gulli-XP" for ".../Gulli-XP/Core.lua:12".
function ns.ErrorSource(msg, stack)
    local text = tostring(msg or "") .. "\n" .. tostring(stack or "")
    return text:match("(Gulli%-%w+)[\\/][%w_\\/]+%.lua")
end

-- addon is given for the game's blocked calls, which name it; else it is read from the text.
function ns.RecordError(msg, stack, kind, addon)
    if issecretvalue and (issecretvalue(msg) or issecretvalue(stack)) then return end
    msg = tostring(msg or "")
    addon = addon or ns.ErrorSource(msg, stack)
    if not addon or not addon:match("^Gulli%-") then return end
    local list = errorList()
    msg = msg:sub(1, 500)
    for i, e in ipairs(list) do
        if e.msg == msg and e.addon == addon then
            e.count, e.at = (e.count or 1) + 1, time()
            table.remove(list, i)
            table.insert(list, 1, e)
            return e
        end
    end
    local ok, version = pcall(metadata, addon, "Version")
    local e = { at = time(), addon = addon, msg = msg, count = 1, kind = kind or "error",
                version = ok and version or nil, stack = stack and tostring(stack):sub(1, 1500) or nil }
    table.insert(list, 1, e)
    while #list > ns.ERRORS_MAX do table.remove(list) end
    return e
end

-- The text to paste into a bug report: the client, then every error with its first stack lines.
function ns.ErrorsText()
    local out = {}
    local version, build = "", ""
    if GetBuildInfo then version, build = GetBuildInfo() end
    out[1] = "Gulli errors: " .. #ns.Errors() .. ", client " .. tostring(version) .. " (" .. tostring(build) .. ")"
        .. ", locale " .. tostring(GetLocale and GetLocale() or "?")
    for _, e in ipairs(ns.Errors()) do
        out[#out + 1] = ""
        out[#out + 1] = string.format("[%s] %s %s, %dx, %s", e.kind or "error", e.addon, e.version or "?",
            e.count or 1, date and date("%Y-%m-%d %H:%M", e.at or 0) or tostring(e.at))
        out[#out + 1] = e.msg
        local n = 0
        for l in tostring(e.stack or ""):gmatch("[^\n]+") do
            n = n + 1
            if n > 8 then break end
            out[#out + 1] = "  " .. l
        end
    end
    return table.concat(out, "\n")
end

-- Chains to the handler that was set before (the game's error window or another addon), so the
-- player sees errors as before; ours only takes a copy.
function ns.HookErrors()
    if ns.errorsHooked or not (geterrorhandler and seterrorhandler) then return end
    ns.errorsHooked = true
    local old, busy = geterrorhandler(), false
    seterrorhandler(function(msg, ...)
        if not busy then
            busy = true
            pcall(ns.RecordError, msg, debugstack and debugstack(3) or nil, "error")
            busy = false
        end
        if old then return old(msg, ...) end
    end)
end
ns.HookErrors()

function ns.HelpLines()
    local lines = { L.HELP, L.HELP_MORE, L.SETUP_HELP }
    for _, row in ipairs(ns.List()) do
        if row.slash and row.state == "ready" then lines[#lines + 1] = row.slash .. "  " .. row.title end
    end
    return lines
end

-- The hub's own saved table as the player's file has it may be broken or old: what is not of its
-- kind is dropped here, once at the start, so no reader has to check it again. A new saved field
-- of the hub gets its row in one of these lists.
local DB_TABLES = { "protected", "feed", "errors", "seen", "paused", "minimap", "pins", "pinRings", "ready",
                    "unlock", "toastAt", "tweaks", "tweakCVars", "tweakMacros", "sparkleSaved", "sparkleLoot",
                    "pendingImport" }
local DB_NUMBERS = { "scale", "scaleV" }
local DB_ROWS = { "feed", "errors", "tweaks", "tweakCVars", "tweakMacros" } -- tables of tables

local function goodNumber(v) return type(v) == "number" and v == v and v < math.huge and v > -math.huge end

function ns.MendDB(db)
    for _, k in ipairs(DB_TABLES) do
        if db[k] ~= nil and type(db[k]) ~= "table" then db[k] = nil end
    end
    for _, k in ipairs(DB_NUMBERS) do
        if db[k] ~= nil and not goodNumber(db[k]) then db[k] = nil end
    end
    for _, k in ipairs(DB_ROWS) do
        for id, row in pairs(db[k] or {}) do
            if type(row) ~= "table" then db[k][id] = nil end
        end
    end
    -- the two lists stay without gaps, newest first, each line with what the hub shows of it
    local function lines(name, text, more)
        if not db[name] then return end
        local out = {}
        for i = 1, table.maxn(db[name]) do
            local e = db[name][i]
            if e and type(e[text]) == "string" and (not more or type(e[more]) == "string") then
                for _, k in ipairs({ "t", "at", "count" }) do
                    if e[k] ~= nil and not goodNumber(e[k]) then e[k] = nil end
                end
                out[#out + 1] = e
            end
        end
        db[name] = out
    end
    lines("feed", "text")
    lines("errors", "msg", "addon")
    for id in pairs(db.protected or {}) do
        if type(id) ~= "number" then db.protected[id] = nil end
    end
    for k, v in pairs(db.ready or {}) do
        local d = ns.READY_DEFAULTS and ns.READY_DEFAULTS[k]
        if d ~= nil and (type(v) ~= type(d) or (type(v) == "number" and not goodNumber(v))) then db.ready[k] = nil end
    end
    for name, s in pairs(db.tweakCVars or {}) do
        if type(s.owner) ~= "string" then db.tweakCVars[name] = nil end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
ns.events = events -- the skin guards its start (S.GuardStart)
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(self, event, a, b, c, d)
    if event == "GET_ITEM_INFO_RECEIVED" then
        ns.OnItemInfo(a, b)
        return
    end
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if type(a) == "string" then
            ns.RecordError(event .. ": " .. tostring(b), debugstack and debugstack(2) or nil, "blocked", a)
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- Nothing moves in combat: a fight ends the Unlock mode and keeps what was done.
        if ns.moving then ns.SetMoving(false); ns.Print(L.MOVE_OFF) end
        return
    end
    if event == "CHAT_MSG_ADDON" then
        -- Only a member of the group tells us of a newer version (anyone can whisper one).
        if a ~= ns.VERSION_PREFIX or not ns.Skin.CommAccept(b, c, d) then return end
        if not ns.Skin.IsMe(d) then ns.OnVersions(b) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        measureMemory()
        -- a module that had no saved table at its load made one by now
        ns.ApplyImport()
    end
    if event == "PLAYER_ENTERING_WORLD" and ns.firstRun then
        -- Every addon is loaded now, so the window sees what else the player runs.
        ns.firstRun = false
        if ns.OpenSetup then
            if C_Timer and C_Timer.After then C_Timer.After(2, function() ns.OpenSetup(true) end)
            else ns.OpenSetup(true) end
        end
    end
    if event ~= "ADDON_LOADED" then
        ns.SendVersions()
        return
    end
    if a ~= ADDON then
        -- settings imported before the reload go into this addon's saved tables before it starts
        if GulliToolkitDB and GulliToolkitDB.pendingImport then ns.ApplyImport() end
        return
    end
    -- No saved settings yet: the toolkit runs for the first time, so the setup window opens.
    ns.firstRun = GulliToolkitDB == nil
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    ns.Skin.SavedTables(GulliToolkitDB, "seen", "minimap", "pins", "pinRings", "protected", "tweaks", "feed", "errors",
        "paused", "ready", "toastAt", "tweakCVars", "sparkleSaved", "sparkleLoot", "unlock", "pendingImport")
    if not GulliToolkitDB.seen then GulliToolkitDB.seen = {} end
    -- The hub sizes itself to the screen since Gulli Hearth: a scale saved before would now
    -- push it past the screen, so it starts from 100% once.
    ns.MendDB(GulliToolkitDB)
    if (GulliToolkitDB.scaleV or 0) < 1 then GulliToolkitDB.scale, GulliToolkitDB.scaleV = nil, 1 end
    ns.ApplyImport()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.VERSION_PREFIX)
    end
    for key, info in pairs(Toolkit.modules) do
        if Toolkit.IsPaused(key) and type(info.pause) == "function" then ns.Try(key, info.pause, true) end
    end
    if ns.RegisterSettings then ns.RegisterSettings() end
    if ns.BuildMinimap then ns.BuildMinimap() end
end)

SLASH_GULLITOOLKIT1 = "/gulli"
SLASH_GULLITOOLKIT2 = "/gullitoolkit"
SlashCmdList.GULLITOOLKIT = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Toggle()
    elseif msg:lower():match("^protect") then
        local link = msg:match("^%S+%s+(.+)$")
        local id = link and itemID(link)
        if not id then ns.Print(L.PROTECT_HINT); return end
        local on = not Toolkit.IsProtected(id)
        Toolkit.Protect(id, on)
        ns.Print((on and L.PROTECT_ON or L.PROTECT_OFF):format(link))
    elseif msg:lower() == "minimap" then
        local on = not ns.MinimapShown()
        ns.SetMinimap("hide", (not on) or nil)
        ns.Print(on and L.MINIMAP_ON or L.MINIMAP_OFF)
    elseif msg:lower() == "move" or msg:lower() == "unlock" then
        if ns.SetMoving(not ns.moving) then ns.Print(ns.moving and L.MOVE_ON or L.MOVE_OFF) end
    elseif msg:lower():match("^debug%s") then
        if not ns.Debug(msg:match("^%S+%s+(.+)$")) then ns.Print(L.UNKNOWN:format(msg)) end
    elseif msg:lower() == "errors" then
        ns.Print(L.ERRORS_COUNT:format(#ns.Errors()))
        if ns.OpenErrors then ns.OpenErrors() end
    elseif msg:lower() == "tweaks" then
        if ns.OpenTweaks then ns.OpenTweaks() end
    elseif msg:lower() == "setup" then
        if ns.OpenSetup then ns.OpenSetup() end
    elseif msg:lower() == "perf" then
        ns.PrintPerf()
    elseif msg:lower() == "help" then
        for _, l in ipairs(ns.HelpLines()) do ns.Print(l) end
    elseif not ns.OpenModule(msg) then
        ns.Print(L.UNKNOWN:format(msg))
        ns.Print(L.HELP)
    end
end

function GulliToolkit_Toggle()
    ns.Toggle()
end
