-- At a vendor: sells the gray items and repairs the gear, each only while its switch is on.
-- Protected items (Gulli Toolkit) are never sold.

local ADDON, ns = ...
local L = ns.L

local J = ns.J
local BATCH = J.BATCH
local STEP = J.STEP
local LEARN = 2 -- an item sold by hand this often is suggested for the "always sell" list

local money = ns.Game.PlayerMoney
local function say(msg) print("|cff9ad0ffGulli Merchant|r: " .. msg) end
local function notify(msg) if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Merchant", msg) end end

-- Money for chat lines: the game layer's one rule (Game.lua).
ns.Money = ns.Game.ChatMoney

-- For the stat tiles: copper is left out once there is gold, so the value stays big.
function ns.ShortMoney(copper)
    copper = math.floor(copper or 0)
    if copper >= 10000 then copper = copper - copper % 100 end
    return ns.Money(copper)
end

-- What a visit sells and earns, for the window.
ns.session = { sold = 0, value = 0, repair = 0 }
ns.DEFAULTS = { sell = true, repair = true, guild = true, safe = false, unusable = false, deKeep = true }
-- Items unticked in the window: kept this session.
ns.skip = {}

-- The visits to vendors, newest first (at most VISITS_MAX): when, who, what was sold and what the
-- repair cost. A visit that sold and repaired nothing is not kept. db.total adds up every visit.
ns.VISITS_MAX = 20
local visit

local function npcName()
    if not UnitName then return nil end
    local ok, name = pcall(UnitName, "npc")
    if not ok or (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return nil end
    return name
end

-- A vendor opens: a new visit starts, kept once something is counted on it. A sale that ends
-- after the vendor closed still counts on it.
function ns.StartVisit()
    visit = { at = time and time() or 0, who = npcName(), sold = 0, value = 0, repair = 0 }
end

-- Counts a sale (n items for copper) or a repair (copper) on this visit and on the totals.
function ns.CountVisit(kind, n, copper)
    if not ns.db then return end
    local t = ns.db.total
    if not visit then ns.StartVisit() end
    if kind == "sold" then
        visit.sold, visit.value = visit.sold + n, visit.value + copper
        t.sold, t.value = t.sold + n, t.value + copper
    else
        visit.repair = visit.repair + copper
        t.repair = t.repair + copper
    end
    local list = ns.db.visits
    if list[1] ~= visit then
        table.insert(list, 1, visit)
        t.visits = t.visits + 1
        while #list > ns.VISITS_MAX do table.remove(list) end
    end
end

-- How worn the gear is: the whole of it and the most worn piece, in percent; nil without gear
-- that wears.
function ns.Durability()
    if not GetInventoryItemDurability then return nil end
    local cur, max, low = 0, 0, nil
    for slot = 1, 19 do
        local c, m = GetInventoryItemDurability(slot)
        if c and m and m > 0 then
            cur, max = cur + c, max + m
            local p = c / m
            if not low or p < low then low = p end
        end
    end
    if max == 0 then return nil end
    return math.floor(cur / max * 100 + 0.5), math.floor(low * 100 + 0.5)
end

-- What a sale sells: gray items and the "always sell" list, and bound gear the class cannot
-- use while that switch is on; only items with a price, never protected ones.
-- Returns { { bag, slot, id, count, value, why, ... } } and their total value.
-- The third value counts the gear kept for an enchanter (`deKeep`): its disenchant brings more
-- than the vendor pays (J.BetterDisenchant; the idea is DustFlip's, MIT, see Skin.lua).
function ns.Junk()
    local out, total, kept = {}, 0, 0
    for _, it in ipairs(J.Scan()) do
        local tier, why = J.Tier(it, { unusable = ns.db and ns.db.unusable, deKeep = ns.db and ns.db.deKeep })
        if why == "disenchant" then kept = kept + 1 end
        if (tier == 1 or why == "unusable") and it.price > 0 and not it.locked then
            it.why = why
            it.checked = not ns.skip[it.id]
            if it.checked then total = total + it.value end
            out[#out + 1] = it
        end
    end
    table.sort(out, function(a, b)
        if a.checked ~= b.checked then return a.checked end
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    return out, total, kept
end

-- The ticked part of ns.Junk, cut to 12 with the safe switch.
function ns.ToSell()
    local junk = ns.Junk()
    local out, total = {}, 0
    for _, it in ipairs(junk) do
        if it.checked and not (ns.db.safe and #out >= BATCH) then
            out[#out + 1] = it
            total = total + it.value
        end
    end
    return out, total
end

-- Sells the junk in steps, then calls done(sold, value). With the safe switch on it sells no
-- more than the 12 the vendor can buy back. Returns how many items and their value.
function ns.SellJunk(done, quiet)
    local junk, total = ns.ToSell()
    if #junk == 0 then if done then done(0, 0) end return 0, 0 end
    J.Sell(junk, function(sold, value)
        ns.session.sold = ns.session.sold + sold
        ns.session.value = ns.session.value + value
        if sold > 0 then ns.CountVisit("sold", sold, value) end
        if not quiet and sold > 0 then
            local msg = L.SOLD:format(sold, ns.Money(value))
            if sold > BATCH then msg = msg .. " " .. L.BUYBACK end
            say(msg)
        end
        if ns.Refresh then ns.Refresh() end
        if done then done(sold, value) end
    end)
    return #junk, total
end

-- Repairs everything: from the guild bank when allowed and the switch is on, else from
-- the player's money. Returns the cost and where it came from ("guild", "own"), or nil and
-- "money" when the money is short. `quiet` leaves the chat line out (the visit prints one).
function ns.Repair(quiet)
    if not (CanMerchantRepair and CanMerchantRepair()) then return nil end
    local cost, can = GetRepairAllCost()
    if not can or (cost or 0) <= 0 then return nil end
    if ns.db.guild and IsInGuild and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
        local limit = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
        -- The rank's limit says nothing about what the guild bank holds.
        local held = GetGuildBankMoney and GetGuildBankMoney()
        if (limit == -1 or limit >= cost) and (not held or held >= cost) then
            RepairAllItems(true)
            ns.session.repair = ns.session.repair + cost
            ns.CountVisit("repair", 1, cost)
            if not quiet then say(L.REPAIRED_GUILD:format(ns.Money(cost))) end
            notify(L.REPAIRED_GUILD:format(ns.Money(cost)))
            return cost, "guild"
        end
    end
    if money() < cost then
        if not quiet then say(L.NO_MONEY:format(ns.Money(cost))) end
        return nil, "money", cost
    end
    RepairAllItems()
    ns.session.repair = ns.session.repair + cost
    ns.CountVisit("repair", 1, cost)
    if not quiet then say(L.REPAIRED:format(ns.Money(cost))) end
    return cost, "own"
end

-- One chat line for a visit: what was sold and what the repair cost.
function ns.VisitLine(sold, value, cost, from, short)
    local parts = {}
    if sold > 0 then
        parts[#parts + 1] = L.SOLD:format(sold, ns.Money(value)) .. (sold > BATCH and (" " .. L.BUYBACK) or "")
    end
    if cost then parts[#parts + 1] = (from == "guild" and L.REPAIRED_GUILD or L.REPAIRED):format(ns.Money(cost)) end
    if short then parts[#parts + 1] = L.NO_MONEY:format(ns.Money(short)) end
    if #parts == 0 then return nil end
    return table.concat(parts, " ")
end

-- A vendor opens: repair now if the money is there, else sell first, since the junk may pay
-- for it. One chat line at the end.
function ns.Visit()
    local cost, from, need
    if ns.db.repair then cost, from, need = ns.Repair(true) end
    local short = from == "money"
    if short then cost, from = nil, nil end
    local function report(sold, value)
        local missing = nil
        if short then
            cost, from, missing = ns.Repair(true)
            if from == "money" then missing = missing or need; cost, from = nil, nil else missing = nil end
        end
        local line = ns.VisitLine(sold, value, cost, from, missing)
        if line then say(line) end
        if missing then notify(L.NO_MONEY:format(ns.Money(missing))) end
        if ns.Refresh then ns.Refresh() end
    end
    if ns.db.sell then
        ns.SellJunk(function(sold, value)
            if short and sold > 0 then
                -- The money of the sale comes a moment later.
                C_Timer.After(STEP * 2, function() report(sold, value) end)
            else
                report(sold, value)
            end
        end, true)
    else
        report(0, 0)
    end
end

-- Learning: an item the player sells by hand at a vendor, LEARN times, is suggested for the
-- "always sell" list. Only a suggestion: the player adds it in the window.
-- What a sale never takes (quest items, keys, tools) is no suggestion either: Quest Cleaner sells
-- quest items at a vendor by itself.
local function neverSold(id)
    local _, _, _, _, _, class, sub = ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(id)
    return J.Never({ id = id, classID = class, subclassID = sub })
end

function ns.SoldByHand(id)
    if not id or J.Selling() or J.IsAlways(id) or neverSold(id) then return end
    local _, _, quality = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
    if quality == 0 then return end
    ns.db.manual[id] = (ns.db.manual[id] or 0) + 1
end

function ns.Suggestions()
    local out = {}
    for id, n in pairs(ns.db.manual) do
        if n >= LEARN and not J.IsAlways(id) and not ns.db.dismissed[id] and not neverSold(id) then
            out[#out + 1] = id
        end
    end
    table.sort(out)
    return out
end

function ns.Dismiss(id) ns.db.dismissed[id] = true; ns.db.manual[id] = nil end

-- Adds or removes an item of the "always sell" list from an item link or id.
function ns.MarkFromText(text)
    local id = tonumber(text) or tonumber((text or ""):match("item:(%d+)"))
    if not id then return nil end
    if J.Protected(id) then say(L.IS_PROTECTED) return nil end
    local on = not J.IsAlways(id)
    J.SetAlways(id, on)
    return id, on
end

local function hookManualSales()
    local function onUse(bag, slot)
        if ns.paused or not J.atVendor or J.Selling() then return end
        ns.SoldByHand((J.SlotInfo(bag, slot)))
    end
    if C_Container and C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", onUse)
    elseif UseContainerItem then hooksecurefunc("UseContainerItem", onUse) end
end

-- A saved number, or 0 when the save holds something else.
local function num(v) return type(v) == "number" and v == v and math.abs(v) < math.huge and v or 0 end

-- The visits, the totals and the counts of sales by hand, as the player's file has them.
local function mendCounts(db)
    if type(db.manual) ~= "table" then db.manual = {} end
    for id, n in pairs(db.manual) do
        if type(id) ~= "number" or type(n) ~= "number" then db.manual[id] = nil end
    end
    local visits = {}
    if type(db.visits) == "table" then
        for _, v in ipairs(db.visits) do
            if type(v) == "table" then
                visits[#visits + 1] = { at = num(v.at), who = type(v.who) == "string" and v.who or nil,
                    sold = num(v.sold), value = num(v.value), repair = num(v.repair) }
            end
        end
    end
    db.visits = visits
    local t = type(db.total) == "table" and db.total or {}
    db.total = { sold = num(t.sold), value = num(t.value), repair = num(t.repair), visits = num(t.visits) }
end

-- The vendor closed, also when the player walked away and the client sent no MERCHANT_CLOSED.
local function vendorClosed()
    ns.atVendor, J.atVendor = false, false
    if ns.Refresh then ns.Refresh() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliMerchantDB) ~= "table" then GulliMerchantDB = {} end
        ns.db = GulliMerchantDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        if type(ns.db.junk) ~= "table" then ns.db.junk = {} end
        if type(ns.db.dismissed) ~= "table" then ns.db.dismissed = {} end
        mendCounts(ns.db)
        J.Attach(ns.db.junk)
        J.OnChange(function() if ns.Refresh then ns.Refresh() end end)
        J.InstallMarks({ JUNK_TIP = L.JUNK_TIP, ALWAYS_TIP = L.ALWAYS_TIP, MARKED = L.MARKED, UNMARKED = L.UNMARKED })
        hookManualSales()
        self:RegisterEvent("MERCHANT_SHOW")
        ns.Skin.ClosesWith("merchant", vendorClosed)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
        return
    end
    if ns.paused then return end
    if event == "MERCHANT_SHOW" then
        ns.atVendor = true
        J.atVendor = true
        ns.StartVisit()
        if ns.ShowVendorButton then ns.ShowVendorButton() end
        -- Shift skips everything once.
        if not (IsShiftKeyDown and IsShiftKeyDown()) then ns.Visit() end
    end
    if ns.Refresh then ns.Refresh() end
end)

SLASH_GULLIMERCHANT1 = "/gmc"
SLASH_GULLIMERCHANT2 = "/gullimerchant"
SlashCmdList.GULLIMERCHANT = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "sell" then
        if ns.atVendor then ns.SellJunk() else say(L.NO_VENDOR) end
    elseif cmd == "junk" and rest ~= "" then
        local id, on = ns.MarkFromText(rest)
        if id then say((on and L.MARKED or L.UNMARKED):format(rest)) end
    else
        ns.Toggle()
    end
end

function GulliMerchant_Toggle() ns.Toggle() end

-- The same switches as in the window, so the Gulli Toolkit hub can show them.
-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    sell = "Interface\\Icons\\INV_Misc_Coin_02",
    repair = "Interface\\Icons\\Trade_BlackSmithing",
    guild = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    safe = "Interface\\Icons\\Spell_Nature_TimeStop",
    unusable = "Interface\\Icons\\INV_Gauntlets_04",
    deKeep = "Interface\\Icons\\INV_Enchant_Disenchant",
}

local function option(key, label)
    return { label = label, icon = ns.OPT_ICON[key], tip = ns.L["TIP_" .. key], get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) if ns.db then ns.db[key] = on and true or false end end }
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliMerchantDB", keys = ns.DEFAULTS, also = { "junk" } } } end,
        pause = function(on)
            ns.paused = on
            if on and ns.HideVendorButton then ns.HideVendorButton() end
        end,
        key = "Merchant",
        icon = "Interface\\AddOns\\Gulli-Merchant\\icon",
        slash = "/gmc",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = {
            option("sell", ns.L.OPT_SELL),
            option("repair", ns.L.OPT_REPAIR),
            option("guild", ns.L.OPT_GUILD),
            option("safe", ns.L.OPT_SAFE),
            option("unusable", ns.L.OPT_UNUSABLE),
            option("deKeep", ns.L.OPT_DEKEEP),
        },
        -- Rows on the hub's Tweaks page.
        tweaks = {
            { key = "repair", group = "loot", label = ns.L.TWK_REPAIR, desc = ns.L.TWK_REPAIR_D,
              icon = ns.OPT_ICON.repair, shift = true,
              get = function() return ns.db ~= nil and ns.db.repair == true end,
              set = function(on) if ns.db then ns.db.repair = on and true or false end end },
            { key = "sell", group = "loot", label = ns.L.TWK_SELL, desc = ns.L.TWK_SELL_D,
              icon = ns.OPT_ICON.sell, shift = true,
              get = function() return ns.db ~= nil and ns.db.sell == true end,
              set = function(on) if ns.db then ns.db.sell = on and true or false end end },
        },
        -- what this session sold, else the junk waiting in the bags
        summary = function()
            if not ns.db then return nil end
            if ns.session.sold > 0 then
                return ns.L.SUMMARY_SOLD:format(ns.session.sold, ns.Money(ns.session.value)), ns.OPT_ICON.sell
            end
            local junk = ns.Junk()
            if #junk == 0 then return nil end
            local value = 0
            for _, it in ipairs(junk) do if it.checked then value = value + it.value end end
            return ns.L.SUMMARY_JUNK:format(#junk, ns.Money(value)), ns.OPT_ICON.sell
        end,
        reset = function()
            if not ns.db then return end
            for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
            if ns.Refresh then ns.Refresh() end
        end,
    })
end
