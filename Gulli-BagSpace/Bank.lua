-- The bank helper (switch `bank`): at the bank, a slim column on the bank window's right edge
-- with an icon per item that belongs there (one per item id, the stacks added up). A click puts
-- that item away, the button under the icons puts them all away step by step from that click,
-- a right-click keeps an item out of the column for good (`bankNever`). It never moves
-- quest items, keys, tools, set items, protected items or what Gulli Restock keeps in the bags.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local J = ns.J

ns.BANK_COLS = 3         -- at most this many columns of icons; Bank all still takes the rest
ns.BANK_STEP = 0.2       -- seconds between two moves of Bank all
-- The reasons, in list order. A new reason gets a key here, a BANK_<KEY> text and a test.
ns.BANK_WHY = { "stack", "goods", "recipe", "later", "alt" }
local ORDER = {}
for i, k in ipairs(ns.BANK_WHY) do ORDER[k] = i end

local ITEM_CONSUMABLE, ITEM_GEM, ITEM_WEAPON, ITEM_ARMOR, ITEM_GOODS, ITEM_RECIPE = 0, 3, 2, 4, 7, 9
-- Gear every class wears: never "for another character".
local ANYONE = { INVTYPE_CLOAK = true, INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true,
                 INVTYPE_HOLDABLE = true, INVTYPE_BODY = true, INVTYPE_TABARD = true }

local C = C_Container or {}
local function numSlots(bag) return (C.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0 end
local function useItem(bag, slot) (C.UseContainerItem or UseContainerItem)(bag, slot) end
local function minLevel(id)
    local _, _, _, _, req = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
    return req or 0
end

-- The bank's containers: the bank tabs of the newer client, else the old bank and its bags.
function ns.BankContainers()
    local B = Enum and Enum.BagIndex
    if B and B.CharacterBankTab_1 then
        local out = {}
        for i = 1, 6 do if B["CharacterBankTab_" .. i] then out[#out + 1] = B["CharacterBankTab_" .. i] end end
        return out
    end
    local out = { BANK_CONTAINER or -1 }
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do out[#out + 1] = b end
    return out
end

-- What Gulli Restock keeps in the bags (its list for this character), item id -> true.
local function restocked()
    local api = GulliRestock and GulliRestock.ListIds
    local ok, ids = false, nil
    if type(api) == "function" then ok, ids = pcall(api) end
    return ok and type(ids) == "table" and ids or {}
end

local function cannotWear(it)
    local _, class = UnitClass("player")
    local can = J.CAN_USE[class or ""]
    if not can or ANYONE[it.equipLoc or ""] then return false end
    if it.classID == ITEM_ARMOR then return it.subclassID ~= nil and it.subclassID ~= 0 and not can.armor[it.subclassID] end
    if it.classID == ITEM_WEAPON then return it.subclassID ~= nil and not can.weapon[it.subclassID] end
    return false
end

-- Why an item belongs in the bank, or nil. inBank: item id -> true for what the bank holds.
function ns.BankWhy(it, inBank, keep)
    if not it or it.locked or J.Never(it) or (it.quality or 1) == 0 or J.IsAlways(it.id) then return nil end
    if (ns.db.bankNever or {})[it.id] or (keep and keep[it.id]) then return nil end
    if inBank[it.id] and it.classID ~= ITEM_WEAPON and it.classID ~= ITEM_ARMOR then return "stack" end
    if it.classID == ITEM_GOODS or it.classID == ITEM_GEM then return "goods" end
    if it.classID == ITEM_RECIPE then return "recipe" end
    local level = UnitLevel("player") or 1
    if (it.classID == ITEM_WEAPON or it.classID == ITEM_ARMOR or it.classID == ITEM_CONSUMABLE)
        and minLevel(it.id) > level then
        return "later"
    end
    -- Bound gear the class cannot wear is junk (sold); unbound gear may go to another character.
    if (it.classID == ITEM_WEAPON or it.classID == ITEM_ARMOR) and it.bound == false and cannotWear(it) then
        return "alt"
    end
    return nil
end

-- The list: { bag, slot, id, name, icon, count, quality, link, why }, by reason, then name.
function ns.BankPlan()
    local inBank = {}
    for _, b in ipairs(ns.BankContainers()) do
        for slot = 1, numSlots(b) do
            local id = J.SlotInfo(b, slot)
            if id then inBank[id] = true end
        end
    end
    local keep, out = restocked(), {}
    for _, b in ipairs(ns.Bags()) do
        for slot = 1, numSlots(b) do
            local it = J.Item(b, slot)
            local why = ns.BankWhy(it, inBank, keep)
            if why then
                out[#out + 1] = { bag = b, slot = slot, id = it.id, name = it.name, icon = it.icon, count = it.count,
                                  quality = it.quality, link = it.link, why = why }
            end
        end
    end
    table.sort(out, function(a, c)
        if a.why ~= c.why then return ORDER[a.why] < ORDER[c.why] end
        if a.name ~= c.name then return a.name < c.name end
        return a.bag * 100 + a.slot < c.bag * 100 + c.slot
    end)
    return out
end

-- Puts one entry into the bank (the game puts a used bag item there while the bank is open).
function ns.BankOne(e)
    if not ns.atBank or (InCombatLockdown and InCombatLockdown()) then return false end
    local id = J.SlotInfo(e.bag, e.slot)
    if id ~= e.id then return false end
    useItem(e.bag, e.slot)
    return true
end

-- Bank all, from its click: one move per short step, stopped when the bank closes.
local queue = {}
local function step()
    local e = table.remove(queue, 1)
    if not e or not ns.atBank then wipe(queue); if ns.RefreshBank then ns.RefreshBank() end return end
    ns.BankOne(e)
    if C_Timer then C_Timer.After(ns.BANK_STEP, step) else step() end
end
function ns.BankAll(list)
    local idle = #queue == 0
    for _, e in ipairs(list or ns.BankPlan()) do queue[#queue + 1] = e end
    if idle and #queue > 0 then step() end
    return #queue
end
function ns.BankQueued() return #queue end

-- Right-click: never offer this item again (until /gbs reset).
function ns.NeverBank(id)
    if type(ns.db.bankNever) ~= "table" then ns.db.bankNever = {} end
    ns.db.bankNever[id] = true
    if ns.RefreshBank then ns.RefreshBank() end
end

-- The plan by item: { id, icon, count, quality, why, entries }, in the plan's order.
function ns.BankGroups(list)
    local out, at = {}, {}
    for _, e in ipairs(list or ns.BankPlan()) do
        local g = at[e.id]
        if not g then
            g = { id = e.id, icon = e.icon, count = 0, quality = e.quality, why = e.why, entries = {} }
            at[e.id] = g
            out[#out + 1] = g
        end
        g.count = g.count + (e.count or 1)
        g.entries[#g.entries + 1] = e
    end
    return out
end

---- The column on the bank window ------------------------------------------------------------
-- It stands on the right edge of the bank window that is on the screen and follows it: the
-- game's own, a bank addon's we know by name, else the window of a bank item button that shows
-- (found once: bank addons name their windows each in their own way). Its icons are as big as
-- the bank's slots.

ns.BANK_WINDOWS = { "EUI_BankFrame" } -- bank addon windows by name, read from the addon's code
ns.BANK_SLOT = 37                     -- a slot's size when no bank slot can be measured
local GAP, PAD = 2, 3
local column, allBtn
local found, slotRef, hooked = nil, nil, {}

local function num(v) return type(v) == "number" and v or nil end
local function px(f, v)
    local sc = f and f.GetEffectiveScale and num(f:GetEffectiveScale()) or 1
    return num(v) and v * sc or nil
end
local function onScreen(f)
    if type(f) ~= "table" or not f.IsVisible then return false end
    if f.IsForbidden and f:IsForbidden() == true then return false end
    if f:IsVisible() ~= true then return false end
    local a = f.GetEffectiveAlpha and num(f:GetEffectiveAlpha())
    if a and a <= 0.05 then return false end
    local l, r = px(f, f.GetLeft and f:GetLeft()), px(f, f.GetRight and f:GetRight())
    local t, b = px(f, f.GetTop and f:GetTop()), px(f, f.GetBottom and f:GetBottom())
    local sw, sh = px(UIParent, UIParent:GetWidth()), px(UIParent, UIParent:GetHeight())
    if l and r and t and b and sw and sh and (r <= 0 or l >= sw or t <= 0 or b >= sh) then return false end
    return true
end

local function bankBag(bag)
    if type(bag) ~= "number" then return false end
    for _, b in ipairs(ns.BankContainers()) do if b == bag then return true end end
    return false
end
local function bankButton(f)
    if type(f) ~= "table" or (f.IsForbidden and f:IsForbidden() == true) then return false end
    if type(f.GetBagID) ~= "function" then return false end
    if not (f.IsObjectType and f:IsObjectType("Button") == true) then return false end
    local ok, bag = pcall(f.GetBagID, f)
    return ok and bankBag(bag) and onScreen(f)
end
-- The window a bank button stands in: its highest parent that is not as wide as the screen.
local function windowOf(button)
    local sw = px(UIParent, UIParent:GetWidth())
    local f, win = button, nil
    for _ = 1, 20 do
        local p = f.GetParent and f:GetParent()
        if type(p) ~= "table" or p == UIParent or p == WorldFrame then break end
        if p.IsForbidden and p:IsForbidden() == true then break end
        local w = px(p, p.GetWidth and p:GetWidth())
        if sw and w and w > sw * 0.8 then break end
        f, win = p, p
    end
    return win
end

-- One walk over the frames for a bank slot that shows: its size, and its window.
local function search()
    if type(EnumerateFrames) ~= "function" then return end
    local f, guard = EnumerateFrames(), 0
    while f and guard < 200000 do
        guard = guard + 1
        if bankButton(f) then
            slotRef = f
            local win = windowOf(f)
            if win and win ~= BankFrame then found = win end
            return
        end
        f = EnumerateFrames(f)
    end
end

-- The bank window on the screen, or nil.
function ns.BankWindow()
    for _, name in ipairs(ns.BANK_WINDOWS) do
        local f = _G[name]
        if onScreen(f) then return f end
    end
    if onScreen(BankFrame) then return BankFrame end
    if onScreen(found) then return found end
    return nil
end

-- A bank slot's size in the column's units.
function ns.BankSlotSize()
    local f = slotRef
    if f and onScreen(f) then
        local w = px(f, num(f:GetWidth()))
        local mine = column and num(column:GetEffectiveScale()) or 1
        if w and w > 12 and mine > 0 then return math.floor(w / mine + 0.5) end
    end
    return ns.BANK_SLOT
end

local function tip(self)
    local g = self.group
    if not g or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local e = g.entries[1]
    if GameTooltip.SetBagItem then GameTooltip:SetBagItem(e.bag, e.slot) end
    GameTooltip:AddLine(L["BANK_" .. g.why:upper()], 1, 0.82, 0, true)
    GameTooltip:AddLine(L.BANK_TIP, 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local function makeIcon(i)
    local b = CreateFrame("Button", nil, column)
    S.HudIcon(b, ns.BANK_SLOT)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, mouse)
        local g = self.group
        if not g then return end
        if mouse == "RightButton" then ns.NeverBank(g.id) return end
        ns.BankAll(g.entries)
    end)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", hideTip)
    column.icons[i] = b
    return b
end

local function build()
    column = CreateFrame("Frame", "GulliBagSpaceBank", UIParent)
    column:SetFrameStrata("HIGH")
    column:EnableMouse(true)
    S.HudPanel(column)
    column.icons = {}
    allBtn = CreateFrame("Button", nil, column)
    S.HudIcon(allBtn, ns.BANK_SLOT)
    allBtn:SetIcon("Interface\\Minimap\\Tracking\\Banker")
    allBtn.icon:SetTexCoord(0, 1, 0, 1)
    allBtn:SetScript("OnClick", function() ns.BankAll() end)
    allBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.BANK_ALL, 1, 1, 1)
        GameTooltip:AddLine(L.BANK_TITLE:format(self.n or 0), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    allBtn:SetScript("OnLeave", hideTip)
    column.all = allBtn
    column:Hide()
end

function ns.BankFrame()
    if not column then build() end
    return column
end

local function short(n)
    if n >= 10000 then return math.floor(n / 1000) .. "k" end
    return tostring(n)
end

local function follow(win)
    if not win or hooked[win] or not win.HookScript then return end
    hooked[win] = true
    pcall(win.HookScript, win, "OnShow", function() if ns.atBank then ns.RefreshBank(true) end end)
    pcall(win.HookScript, win, "OnHide", function() if column then column:Hide() end end)
    pcall(win.HookScript, win, "OnSizeChanged", function() if column and column:IsShown() then ns.RefreshBank() end end)
end

-- Draws the column; hides it when nothing is left, the bank is closed or its window hidden.
function ns.RefreshBank(open)
    if not ns.db or not ns.db.bank or not ns.atBank then if column then column:Hide() end return end
    if not open and not (column and column:IsShown()) then return end
    local groups = ns.BankGroups()
    if #groups == 0 then if column then column:Hide() end return end
    local win = ns.BankWindow()
    if not win then if column then column:Hide() end return end
    follow(win)
    ns.BankFrame()
    local size = ns.BankSlotSize()
    local winH = num(win:GetHeight()) or 400
    local rows = math.max(4, math.floor((winH - 2 * PAD + GAP) / (size + GAP)) - 1)
    local cols = math.min(ns.BANK_COLS, math.ceil(#groups / rows))
    if cols == 1 then rows = #groups end
    local shown = math.min(#groups, rows * cols)
    for i = 1, math.max(shown, #column.icons) do
        local b = column.icons[i] or (i <= shown and makeIcon(i))
        if b then
            local g = i <= shown and groups[i] or nil
            b.group = g
            b:SetShown(g ~= nil)
            if g then
                b:SetSize(size, size)
                b:ClearAllPoints()
                local c, r = math.floor((i - 1) / rows), (i - 1) % rows
                b:SetPoint("TOPLEFT", column, "TOPLEFT", PAD + c * (size + GAP), -PAD - r * (size + GAP))
                b:SetIcon(g.icon)
                b:SetCount(g.count > 1 and short(g.count) or "")
            end
        end
    end
    local used = math.min(rows, shown)
    allBtn.n = #groups
    allBtn:SetSize(size, size)
    allBtn:ClearAllPoints()
    allBtn:SetPoint("TOPLEFT", column, "TOPLEFT", PAD, -PAD - used * (size + GAP) - GAP)
    allBtn:SetDone(#queue > 0)
    column:SetSize(2 * PAD + cols * size + (cols - 1) * GAP, 2 * PAD + (used + 1) * (size + GAP) + GAP)
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", win, "TOPRIGHT", 2, 0)
    column:Show()
end

function ns.BankOpened()
    ns.atBank = true
    ns.RefreshBank(true)
    -- A bank addon draws its window and slots a moment after the bank opens.
    if ns.db and ns.db.bank and C_Timer and C_Timer.After then
        C_Timer.After(0.2, function()
            if not ns.atBank then return end
            if not (slotRef and onScreen(slotRef)) then search() end
            ns.RefreshBank(true)
        end)
    end
end
function ns.BankClosed()
    ns.atBank = false
    wipe(queue)
    if column then column:Hide() end
end

if S.ClosesWith then S.ClosesWith("bank", ns.BankClosed) end
