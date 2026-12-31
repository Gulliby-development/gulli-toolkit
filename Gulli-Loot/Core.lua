-- Group loot rolls by the player's rules: one rule per item, one per item type, one per quality
-- (gray, white, green). Bind-on-pickup items and items without a rule stay with the player, and
-- so do protected items (Gulli Toolkit) unless their own rule says otherwise. Every decision goes
-- into a short log with its reason and, later, who won.

local ADDON, ns = ...
local L = ns.L

ns.ROLL = { pass = 0, need = 1, greed = 2 }
-- For an item whose look the player can collect the game shows this in place of Greed.
ns.TRANSMOG = 4
ns.ROLL_NAME = { [0] = "pass", [1] = "need", [2] = "greed" }
-- For a quality or a type. "safe" is Need when the item fits you (you can need it and, for
-- gear, it beats what you wear), else Greed. Need on everything is only an item's own rule.
ns.RULES = { "ask", "safe", "greed", "pass" }
ns.ITEM_RULES = { "ask", "need", "greed", "pass" }
ns.QUALITIES = { 0, 1, 2 }
-- Item types with a rule of their own, by the game's item class id.
ns.TYPES = { { key = "RECIPE", class = 9 }, { key = "TRADE", class = 7 }, { key = "CONSUMABLE", class = 0 },
             { key = "QUEST", class = 12 } }
ns.LOG_MAX = 30
ns.DEFAULTS = {
    on = true, fastLoot = false, soloConfirm = false,
    window = false,   -- our loot window instead of the game's
    rollScale = 100,  -- the size of the group loot rolls, in percent
    rollMove = false, -- the group loot rolls stand where the player placed them
    feed = false,     -- the panel of what was just looted
    feedCompact = false, -- one line per item instead of two
    feedRows = 5,        -- lines shown at most
    feedWidth = 240,     -- the panel's width; a longer line is cut
    feedBare = false,    -- no background and no frame, only the lines
    rollWindow = false,  -- one window for all group rolls in place of the game's roll frames
    rollers = false,  -- the group's choices under the roll frames
    real = false,     -- the icon after a boss that leaves a Tarnished Undermine Real
}
-- Settings of older versions: fixed now, dropped on load (ns.Migrate).
local GONE = { "report", "where", "greedUnusable", "needUpgrade", "feedPrice", "feedNotes", "feedTotal" }

-- Equip slots by the item's equip location, for the upgrade check.
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local function protected(id)
    return GulliToolkit and GulliToolkit.IsProtected and GulliToolkit.IsProtected(id) or false
end
local function say(msg) print("|cff9ad0ffGulli Loot|r: " .. msg) end

local function itemInfo(item)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    return f(item)
end
-- The item class id (9 recipe, 7 trade goods...) and the equip location.
local function itemClass(id)
    if C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, equip, _, class = C_Item.GetItemInfoInstant(id)
        return class, equip
    end
    local r = { itemInfo(id) }
    return r[12], r[9]
end
local function itemLevel(item)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local lvl = C_Item.GetDetailedItemLevelInfo(item)
        if lvl then return lvl end
    end
    local _, _, _, lvl = itemInfo(item)
    return lvl
end

-- Something to wear, by its item id.
function ns.IsGear(id)
    local _, equip = itemClass(id)
    return equip ~= nil and SLOTS[equip] ~= nil
end

-- True when the item would be better than what is worn in its slot (by item level).
function ns.Upgrade(item, id)
    local _, equip = itemClass(id)
    local slots = equip and SLOTS[equip]
    local lvl = itemLevel(item)
    if not slots or not lvl then return false end
    local main = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    local mainEquip = main and select(2, itemClass(main))
    -- a weapon for the off hand is of use only to a character that can hold two
    local oneHand = CanDualWield and not CanDualWield() and (equip == "INVTYPE_WEAPON" or equip == "INVTYPE_WEAPONOFFHAND")
    for _, slot in ipairs(slots) do
        if not (slot == 17 and oneHand) then
            local worn = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            -- the off hand is empty beside a two-hander: the item has to beat that weapon
            if slot == 17 and not worn and mainEquip == "INVTYPE_2HWEAPON" then worn = main end
            if not worn then return true end
            local w = itemLevel(worn)
            if w and lvl > w then return true end
        end
    end
    return false
end

local QUALITY = { [0] = "pass", [1] = "ask", [2] = "ask" }
local POINT = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
                BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local function validPoint(p)
    return type(p) == "table" and POINT[p[1]] and POINT[p[2]] and type(p[3]) == "number" and type(p[4]) == "number"
end

-- The player's file may be broken: what the rules cannot read goes, the rest stays.
local function mendSaves(db, cdb)
    local known = { ask = true, need = true, safe = true, greed = true, pass = true }
    if type(db.quality) ~= "table" then
        db.quality = {}
        for q, rule in pairs(QUALITY) do db.quality[q] = rule end
    end
    for _, key in ipairs({ "quality", "types", "items" }) do
        if type(db[key]) ~= "table" then db[key] = {} end
        for id, rule in pairs(db[key]) do
            if type(id) ~= "number" or not known[rule] or (key == "items" and rule == "safe") then db[key][id] = nil end
        end
    end
    local log = {}
    for _, e in ipairs(type(db.log) == "table" and db.log or {}) do
        if type(e) == "table" and #log < ns.LOG_MAX then
            if type(e.id) ~= "number" then e.id = nil end
            if type(e.link) ~= "string" then e.link = nil end
            if type(e.quality) ~= "number" then e.quality = nil end
            if not known[e.rule] then e.rule = nil end
            if type(e.reason) ~= "string" then e.reason = nil end
            if type(e.winner) ~= "string" then e.winner = nil end
            if type(e.t) ~= "number" then e.t = 0 end
            log[#log + 1] = e
        end
    end
    db.log = log
    for _, key in ipairs({ "lootPoint", "rollPoint", "rollWinPoint", "feedPoint", "realPoint" }) do
        if not validPoint(db[key]) then db[key] = nil end
    end
    if type(db.realLearned) ~= "table" then db.realLearned = nil end
    if type(cdb.realGot) ~= "table" then cdb.realGot = {} end
    for id, t in pairs(cdb.realGot) do if type(t) ~= "number" then cdb.realGot[id] = nil end end
end

-- Older saves: the two green switches became the "safe" rule for green, "need" for a whole
-- quality or type is "safe" too, and the settings that are fixed now go.
function ns.Migrate(db)
    if (db.needUpgrade or db.greedUnusable) and (db.quality[2] or "ask") == "ask" then db.quality[2] = "safe" end
    for q, rule in pairs(db.quality) do if rule == "need" then db.quality[q] = "safe" end end
    for class, rule in pairs(db.types) do if rule == "need" then db.types[class] = "safe" end end
    for _, key in ipairs(GONE) do db[key] = nil end
end

-- The rule for a roll and its reason. rule: "need", "greed", "pass", or nil to leave it to the
-- player. reason: "item", "type", "quality", "fits", "nofit", "bop", "protected", "ask", "off".
function ns.Decide(id, quality, bop, canNeed, canGreed, link)
    local db = ns.db
    if not db.on then return nil, "off" end
    local rule, reason = id and db.items[id], "item"
    if rule == "ask" then return nil, "ask" end
    if not rule then
        if bop then return nil, "bop" end
        if id and protected(id) then return nil, "protected" end
        local class = id and itemClass(id)
        rule, reason = class and db.types[class], "type"
        if not rule then
            rule, reason = db.quality[quality], "quality"
        end
        if not rule or rule == "ask" then return nil, "ask" end
        if rule == "safe" then
            local gear = ns.IsGear(id)
            if canNeed and (not gear or (link and ns.Upgrade(link, id))) then rule, reason = "need", "fits"
            else rule, reason = "greed", "nofit" end
        end
    end
    if rule == "need" and not canNeed then rule = "greed" end
    if rule == "greed" and not canGreed then return nil, reason end
    return rule, reason
end

---- The log of rolls ---------------------------------------------------------------

-- Adds a roll to the log (newest first, at most LOG_MAX), saved between sessions.
local function log(e)
    table.insert(ns.db.log, 1, e)
    for i = #ns.db.log, ns.LOG_MAX + 1, -1 do ns.db.log[i] = nil end
    if ns.Refresh then ns.Refresh() end
end

-- Chat lines for rolls are gathered for a moment and printed as one line per rule.
local batch
local function report(rule, link)
    if not (C_Timer and C_Timer.After) then
        say(L.ROLLED:format(L["RULE_" .. rule:upper()], link))
        return
    end
    if not batch then
        batch = {}
        C_Timer.After(1, function()
            local parts = {}
            for _, r in ipairs(ns.ITEM_RULES) do
                if batch[r] then parts[#parts + 1] = L.ROLLED:format(L["RULE_" .. r:upper()], table.concat(batch[r], ", ")) end
            end
            batch = nil
            if #parts > 0 then say(table.concat(parts, "; ")) end
        end)
    end
    batch[rule] = batch[rule] or {}
    table.insert(batch[rule], link)
end

local pending = {}

function ns.OnRoll(rollID)
    pending[rollID] = nil -- the game uses the numbers again: an older roll answers nothing here
    local _, name, _, quality, bop, canNeed, canGreed, _, _, _, _, _, canTransmog = GetLootRollItemInfo(rollID)
    local link = GetLootRollItemLink(rollID)
    local id = link and tonumber(link:match("item:(%d+)"))
    local rule, reason
    if IsShiftKeyDown and IsShiftKeyDown() then
        reason = "shift"
    else
        rule, reason = ns.Decide(id, quality, bop, canNeed, canGreed or canTransmog, link)
    end
    log({ id = id, link = link or name, quality = quality, rule = rule, reason = reason, t = time and time() or 0 })
    if not rule then return nil end
    local roll = ns.ROLL[rule]
    if rule == "greed" and canTransmog then roll = ns.TRANSMOG end
    pending[rollID] = roll
    if ns.RollAsked then ns.RollAsked(rollID, roll == ns.TRANSMOG and "transmog" or rule) end
    RollOnLoot(rollID, roll)
    report(rule, link or name or "?")
    return rule
end

-- The game asks to confirm a roll on a bind-on-pickup item; only rolls we made are confirmed.
function ns.OnConfirm(rollID, rollType)
    if pending[rollID] ~= nil and pending[rollID] == rollType then
        pending[rollID] = nil
        ConfirmLootRoll(rollID, rollType)
        if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_LOOT_ROLL") end
        return true
    end
    return false
end

-- "Name won: [Item]" in the loot chat: who won the newest logged roll of that item.
function ns.OnLootMessage(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    local who, link
    local S = ns.Skin
    link = S.FormatMatch(LOOT_ROLL_YOU_WON, msg)
    if link then who = UnitName("player") else who, link = S.FormatMatch(LOOT_ROLL_WON, msg) end
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then
        link = LOOT_ROLL_ALL_PASSED and S.FormatMatch(LOOT_ROLL_ALL_PASSED, msg)
        id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id and ns.RollWinner then ns.RollWinner(id, nil) end
        return
    end
    if ns.RollWinner then ns.RollWinner(id, S.FormatMatch(LOOT_ROLL_YOU_WON, msg) and ns.Game.FullName("player") or who) end
    for _, e in ipairs(ns.db.log) do
        if e.id == id and not e.winner then
            e.winner = who
            if who == UnitName("player") and GulliToolkit and GulliToolkit.Notify then
                GulliToolkit.Notify("Loot", L.WON:format(link))
            end
            if ns.Refresh then ns.Refresh() end
            return e
        end
    end
end

---- Rules ---------------------------------------------------------------------------

function ns.SetItem(id, rule)
    ns.db.items[id] = rule
    if ns.Refresh then ns.Refresh() end
end

function ns.SetType(class, rule)
    ns.db.types[class] = rule ~= "ask" and rule or nil
    if ns.Refresh then ns.Refresh() end
end

function ns.SetPref(key, value)
    ns.db[key] = value
    if (key == "window" or key == "fastLoot") and ns.ApplyWindow then ns.ApplyWindow() end
    if (key == "rollScale" or key == "rollMove") and ns.PlaceRolls then ns.PlaceRolls() end
    if key == "feed" and ns.SetFeed then ns.SetFeed(value) end
    if key:find("^feed%u") and ns.FeedRestyle then ns.FeedRestyle() end
    if (key == "rollWindow" or key == "rollScale") and ns.ApplyRollWindow then ns.ApplyRollWindow() end
    if key == "rollers" and ns.SetRollers then ns.SetRollers(value) end
    if key == "real" and ns.SetReal then ns.SetReal(value) end
    if ns.Refresh then ns.Refresh() end
end

-- The item name for sorting and the list, or "#id" until the game knows it.
function ns.ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name then name = itemInfo(id) end
    return name or ("#" .. id)
end

-- The item rules as a list sorted by name: { { id, rule } }; filter: part of the name.
function ns.Items(filter)
    local out = {}
    filter = filter and filter ~= "" and ns.Game.Fold(filter) or nil
    for id, rule in pairs(ns.db.items) do
        local name = ns.ItemName(id)
        if not filter or ns.Game.Fold(name):find(filter, 1, true) then
            out[#out + 1] = { id = id, rule = rule, name = name }
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

-- The item rules for the Items page, rule by rule: a { head = rule, count = n } entry, then that
-- rule's items by name. Need first, the items left to the player last.
ns.ITEM_GROUPS = { "need", "greed", "pass", "ask" }
function ns.ItemGroups(filter)
    local by = {}
    for _, e in ipairs(ns.Items(filter)) do
        by[e.rule] = by[e.rule] or {}
        table.insert(by[e.rule], e)
    end
    local out = {}
    for _, rule in ipairs(ns.ITEM_GROUPS) do
        local list = by[rule]
        if list then
            out[#out + 1] = { head = rule, count = #list }
            for _, e in ipairs(list) do out[#out + 1] = e end
        end
    end
    return out
end

-- What the addon would do with this item now, as one line (for /glt test).
function ns.Test(link)
    local id = link and tonumber(link:match("item:(%d+)") or link:match("^(%d+)$"))
    if not id then return L.TEST_BAD end
    local _, l, quality, _, _, _, _, _, _, _, _, _, _, bind = itemInfo(id)
    local rule, reason = ns.Decide(id, quality or 1, bind == 1, true, true, l or link)
    return L.TEST:format(l or link, rule and L["RULE_" .. rule:upper()] or L.RULE_ASK, L["WHY_" .. reason:upper()])
end

---- Looting on your own ---------------------------------------------------------------

-- Whether Fast loot takes this loot: the switch is on and the game would loot automatically anyway.
function ns.FastLootNow()
    if not ns.db or not ns.db.fastLoot or ns.paused or not GetNumLootItems then return false end
    local auto = GetCVarBool and GetCVarBool("autoLootDefault")
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then auto = not auto end
    return auto and true or false
end

-- Fast loot: takes every slot at once when the game would loot automatically anyway.
function ns.FastLoot()
    if not ns.FastLootNow() then return 0 end
    local n = GetNumLootItems()
    for i = n, 1, -1 do LootSlot(i) end
    return n
end

-- Alone, the bind-on-pickup question when you loot is answered for you.
function ns.OnBindConfirm(slot)
    if not ns.db.soloConfirm or (IsInGroup and IsInGroup()) then return false end
    ConfirmLootSlot(slot)
    if StaticPopup_Hide then StaticPopup_Hide("LOOT_BIND") end
    return true
end

---- Slash commands and events ---------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliLootDB) ~= "table" then GulliLootDB = {} end
        ns.db = GulliLootDB
        if type(GulliLootCharDB) ~= "table" then GulliLootCharDB = {} end
        ns.cdb = GulliLootCharDB
        mendSaves(ns.db, ns.cdb)
        -- Before the switch, a placed roll frame was moved: it stays so.
        if ns.db.rollMove == nil and ns.db.rollPoint then ns.db.rollMove = true end
        ns.Migrate(ns.db)
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        for _, e in ipairs({ "START_LOOT_ROLL", "CONFIRM_LOOT_ROLL", "CHAT_MSG_LOOT", "LOOT_READY", "LOOT_BIND_CONFIRM",
                             "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED",
                             "PLAYER_MONEY", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE" }) do
            self:RegisterEvent(e)
        end
        if hooksecurefunc and HandleModifiedItemClick then
            -- Alt-click on an item anywhere (bags, a roll frame, a chat link) gives it a rule.
            hooksecurefunc("HandleModifiedItemClick", function(link)
                if not ns.paused and IsAltKeyDown and IsAltKeyDown() and ns.OnAltClick then ns.OnAltClick(link) end
            end)
        end
        return
    end
    -- Paused from the hub: only the closing events still run, so nothing stays open.
    if ns.paused and not event:find("_CLOSED$") then return end
    if ns.OnFeedEvent and (event == "LOOT_READY" or event == "LOOT_OPENED" or event == "LOOT_CLOSED"
        or event == "CHAT_MSG_LOOT" or event == "PLAYER_MONEY" or event == "BAG_UPDATE_DELAYED"
        or event == "QUEST_LOG_UPDATE") then
        ns.OnFeedEvent(event, a1)
        if event == "PLAYER_MONEY" or event == "BAG_UPDATE_DELAYED" or event == "QUEST_LOG_UPDATE" then return end
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if ns.ApplyWindow then ns.ApplyWindow() end
        if ns.PlaceRolls then ns.PlaceRolls() end
        if ns.ApplyRollWindow then ns.ApplyRollWindow() end
        return
    elseif event == "LOOT_OPENED" or event == "LOOT_SLOT_CLEARED" or event == "LOOT_SLOT_CHANGED"
        or event == "LOOT_CLOSED" then
        if ns.OnLootEvent then ns.OnLootEvent(event, a1) end
        return
    end
    if event == "START_LOOT_ROLL" then
        if ns.PlaceRolls then ns.PlaceRolls() end
        if ns.RollerBegin then ns.RollerBegin(a1) end -- before our rule answers it
        ns.OnRoll(a1)
    elseif event == "CONFIRM_LOOT_ROLL" then
        if not ns.OnConfirm(a1, a2) and ns.RollConfirm then ns.RollConfirm(a1) end
    elseif event == "CHAT_MSG_LOOT" then ns.OnLootMessage(a1)
    elseif event == "LOOT_READY" then
        -- before LOOT_OPENED, which is what shows the game's loot window
        if ns.QuietLoot then ns.QuietLoot() end
        ns.FastLoot()
    elseif event == "LOOT_BIND_CONFIRM" then ns.OnBindConfirm(a1) end
end)

-- Alt-click: a new item gets "Greed", one with a rule goes to the next rule; the line says which.
function ns.OnAltClick(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not id then return end
    local cur = ns.db.items[id]
    local rule = "greed"
    if cur then
        for i, r in ipairs(ns.ITEM_RULES) do
            if r == cur then rule = ns.ITEM_RULES[i % #ns.ITEM_RULES + 1] end
        end
    end
    ns.SetItem(id, rule)
    say(L.SET:format(link, L["RULE_" .. rule:upper()]))
end

SLASH_GULLILOOT1 = "/glt"
SLASH_GULLILOOT2 = "/gulliloot"
SlashCmdList.GULLILOOT = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%a+)%s*(.-)%s*$")
    cmd = cmd and cmd:lower()
    local id = rest and tonumber(rest:match("item:(%d+)") or rest:match("^(%d+)$"))
    if cmd == "test" then
        say(ns.Test(rest))
    elseif cmd and ns.ROLL[cmd] or cmd == "ask" then
        if not id then say(L.TEST_BAD); return end
        ns.SetItem(id, cmd)
        say(L.SET:format(rest, L["RULE_" .. cmd:upper()]))
    elseif cmd == "remove" and id then
        ns.SetItem(id, nil)
    elseif cmd == "on" or cmd == "off" then
        ns.SetPref("on", cmd == "on")
        say(cmd == "on" and L.NOW_ON or L.NOW_OFF)
    else
        ns.Toggle()
    end
end

function GulliLoot_Toggle() ns.Toggle() end

ns.OPT_ICON = {
    on = "Interface\\Icons\\INV_Misc_Bag_10",
    fastLoot = "Interface\\Icons\\Ability_Rogue_Sprint",
    window = "Interface\\Icons\\INV_Misc_Bag_08",
    rollScale = "Interface\\Icons\\INV_Misc_Dice_01",
    soloConfirm = "Interface\\Icons\\INV_Misc_Key_03",
    rollMove = "Interface\\Icons\\INV_Misc_Dice_02",
    feed = "Interface\\Icons\\INV_Misc_Note_01",
    feedCompact = "Interface\\Icons\\INV_Misc_Note_02",
    feedRows = "Interface\\Icons\\INV_Misc_Note_05",
    feedWidth = "Interface\\Icons\\INV_Misc_Note_03",
    feedBare = "Interface\\Icons\\INV_Misc_Gem_Crystal_02",
    rollWindow = "Interface\\Icons\\INV_Misc_Dice_02",
    rollers = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    real = "Interface\\Icons\\INV_Misc_Coin_19",
}

local function option(key, label, tip)
    return { label = label, tip = tip, icon = ns.OPT_ICON[key],
             get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) if ns.db then ns.SetPref(key, on and true or false) end end }
end

-- A row the hub's Tweaks page shows: the same saved key as the window.
local function tweak(key, label, desc)
    local o = option(key, label, desc)
    o.key, o.group, o.desc, o.tip = key, "loot", desc, nil
    return o
end

-- The loot feed's row on the Tweaks page opens the same settings as the Rules page.
local function feedTweak()
    local o = tweak("feed", L.OPT_FEED, L.OPT_FEED_D)
    local function part(kind, key, label, tip, more)
        local p = { kind = kind, key = key, label = label, tip = tip,
            get = function() return ns.db ~= nil and ns.db[key] end,
            set = function(v) if ns.db then ns.SetPref(key, v) end end }
        for k, v in pairs(more or {}) do p[k] = v end
        return p
    end
    o.panel = {
        part("switch", "feedCompact", L.OPT_FEED_COMPACT, L.OPT_FEED_COMPACT_D),
        part("switch", "feedBare", L.OPT_FEED_BARE, L.OPT_FEED_BARE_D),
        part("step", "feedRows", L.OPT_FEED_ROWS, L.OPT_FEED_ROWS_D, { step = 1, min = 1, max = ns.FEED_ROWS_MAX or 8 }),
        part("step", "feedWidth", L.OPT_FEED_WIDTH, L.OPT_FEED_WIDTH_D,
            { step = ns.FEED_WIDTH_STEP or 10, min = ns.FEED_WIDTH_MIN or 160, max = ns.FEED_WIDTH_MAX or 400 }),
    }
    return o
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliLootDB", keys = ns.DEFAULTS, also = { "quality", "types", "items", "lootMax", "rollWinMax" } } } end,
        pause = function(on)
            ns.paused = on
            if on and ns.FeedClear then ns.FeedClear() end
            if on and ns.RealClear then ns.RealClear() end
            if ns.ApplyWindow then ns.ApplyWindow() end
            if ns.PlaceRolls then ns.PlaceRolls() end
            if ns.ApplyRollWindow then ns.ApplyRollWindow() end
            if ns.RollersPaint then ns.RollersPaint() end
        end,
        key = "Loot",
        move = function(on)
            if ns.MoveFrames then ns.MoveFrames(on) end
            if ns.MoveFeed and not (on and InCombatLockdown and InCombatLockdown()) then ns.MoveFeed(on) end
            if ns.MoveRollers and not (on and InCombatLockdown and InCombatLockdown()) then ns.MoveRollers(on) end
            if ns.MoveRollWindow and not (on and InCombatLockdown and InCombatLockdown()) then ns.MoveRollWindow(on) end
            if ns.MoveReal and not (on and InCombatLockdown and InCombatLockdown()) then ns.MoveReal(on) end
        end,
        frames = {
            { key = "window", label = L.FR_WINDOW, icon = ns.OPT_ICON.window,
              frame = function() return ns.LootWindowFrame and ns.LootWindowFrame() end },
            { key = "rolls", label = L.FR_ROLLS, icon = ns.OPT_ICON.rollScale },
            { key = "rollWindow", label = L.OPT_ROLLWINDOW, icon = ns.OPT_ICON.rollWindow,
              get = function() return ns.db ~= nil and ns.db.rollWindow == true end,
              set = function(on) if ns.db then ns.SetPref("rollWindow", on and true or false) end end,
              frame = function() return ns.RollWindowFrame and ns.RollWindowFrame() end },
            { key = "feed", label = L.FR_FEED, icon = ns.OPT_ICON.feed,
              get = function() return ns.db ~= nil and ns.db.feed == true end,
              set = function(on) if ns.db then ns.SetPref("feed", on and true or false) end end,
              frame = function() return ns.FeedFrame and ns.FeedFrame() end },
            { key = "real", label = L.FR_REAL, icon = ns.OPT_ICON.real,
              get = function() return ns.db ~= nil and ns.db.real == true end,
              set = function(on) if ns.db then ns.SetPref("real", on and true or false) end end,
              frame = function() return ns.RealFrame and ns.RealFrame() end },
        },
        icon = "Interface\\AddOns\\Gulli-Loot\\icon",
        slash = "/glt",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = {
            option("on", L.OPT_ON, L.OPT_ON_D),
            option("fastLoot", L.OPT_FAST, L.OPT_FAST_D),
            option("window", L.OPT_WINDOW, L.OPT_WINDOW_D),
        },
        tweaks = {
            tweak("fastLoot", L.OPT_FAST, L.OPT_FAST_D),
            tweak("window", L.OPT_WINDOW, L.OPT_WINDOW_D),
            tweak("soloConfirm", L.OPT_SOLO, L.OPT_SOLO_D),
            feedTweak(),
            tweak("rollMove", L.OPT_ROLLMOVE, L.OPT_ROLLMOVE_D),
            tweak("rollWindow", L.OPT_ROLLWINDOW, L.OPT_ROLLWINDOW_D),
            tweak("rollers", L.OPT_ROLLERS, L.OPT_ROLLERS_D),
            tweak("real", L.OPT_REAL, L.OPT_REAL_D),
        },
        summary = function()
            if not ns.db then return nil end
            if not ns.db.on then return L.NOW_OFF end
            local n = 0
            for _ in pairs(ns.db.items) do n = n + 1 end
            return L.SUMMARY:format(n)
        end,
        reset = function()
            if not ns.db then return end
            for k in pairs(ns.db) do ns.db[k] = nil end
            mendSaves(ns.db, ns.cdb)
            for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
            -- what is on the screen follows at once, not after the next reload
            if ns.ApplyWindow then ns.ApplyWindow() end
            if ns.PlaceRolls then ns.PlaceRolls() end
            if ns.SetFeed then ns.SetFeed(ns.db.feed) end
            if ns.ApplyRollWindow then ns.ApplyRollWindow() end
            if ns.SetRollers then ns.SetRollers(ns.db.rollers) end
            if ns.SetReal then ns.SetReal(ns.db.real) end
            for _, place in ipairs({ "PlaceLoot", "PlaceRollWindow", "PlaceFeed", "PlaceReal" }) do if ns[place] then ns[place]() end end
            if ns.Refresh then ns.Refresh() end
        end,
    })
end
