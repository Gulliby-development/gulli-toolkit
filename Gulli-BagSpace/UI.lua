-- The window: how many slots to free, the plan with a tick per item, and OK.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, space, want, list, empty, card, ok, strip, settingsCard
local plan
local STRIP_H = 52

-- Disenchant next (Disenchant.lua): the strip over the settings, only for an enchanter with the
-- switch on. Its button is the look only: one secure button on UIParent lies over it while the
-- mouse is on it and casts Disenchant on the queue's first item, so each press is the player's.
local nextBtn, nextItem
local function buildNext()
    nextBtn = CreateFrame("Button", "GulliBagSpaceDisenchantNext", UIParent, "SecureActionButtonTemplate")
    nextBtn:SetFrameStrata("TOOLTIP")
    -- the left button only: a right click casts nothing (Skip is a button of its own)
    nextBtn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    nextBtn:SetAttribute("type", "spell")
    nextBtn:SetAttribute("spell", ns.DISENCHANT)
    nextBtn:SetScript("PostClick", function(self, button, down)
        if down or not nextItem then return end
        ns.NoteDisenchantTry(nextItem.id)
    end)
    nextBtn:SetScript("OnEnter", function() if strip and strip.tip then strip.tip(strip.btn) end end)
    nextBtn:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
        if not InCombatLockdown() then self:Hide() end
    end)
    nextBtn:SetScript("OnUpdate", function(self)
        if InCombatLockdown() then return end
        local over = strip and strip.btn
        if not over or not over:IsVisible() or not (over:IsMouseOver() or self:IsMouseOver()) then self:Hide() end
    end)
    nextBtn:Hide()
end

-- A fight starts (the handler runs before the lockdown), or the queue is gone.
function ns.HideNext()
    if InCombatLockdown() then return end
    nextItem = nil
    if nextBtn then nextBtn:Hide() end
end

-- Lays the secure button over the strip's button for the queue's first item. Out of combat only.
function ns.NextOver()
    if InCombatLockdown() or not (strip and strip.btn and strip:IsShown()) then return false end
    local it = ns.DisenchantQueue()[1]
    if not it then ns.HideNext() return false end
    if not nextBtn then buildNext() end
    local over = strip.btn
    local x, y = over:GetCenter()
    x, y = tonumber(x), tonumber(y)
    if not x or not y then ns.HideNext() return false end
    local scale = (tonumber(over:GetEffectiveScale()) or 1) / (tonumber(UIParent:GetEffectiveScale()) or 1)
    nextBtn:SetScale(scale > 0 and scale or 1)
    nextBtn:ClearAllPoints()
    nextBtn:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    nextBtn:SetSize(tonumber(over:GetWidth()) or 100, tonumber(over:GetHeight()) or 30)
    nextBtn:SetAttribute("target-bag", it.bag)
    nextBtn:SetAttribute("target-slot", it.slot)
    nextItem = it
    nextBtn:Show()
    return true
end

-- The bags changed: the slot the button was aimed at may hold another item now.
function ns.AimNext()
    if not nextBtn or InCombatLockdown() then return end
    if nextBtn:IsShown() then ns.NextOver() else nextItem = nil end
end
function ns.NextButton() return nextBtn, nextItem end

local function itemName(id)
    local get = C_Item and C_Item.GetItemNameByID
    local ok, text = pcall(function() return get and get(id) or (GetItemInfo and GetItemInfo(id)) end)
    return ok and type(text) == "string" and text or "..."
end

-- What the strip says: { shown, item, more, warn, lines (the tooltip) }.
function ns.NextView()
    local v = { shown = ns.db ~= nil and ns.db.deQueue == true and ns.KnowsDisenchant() }
    if not v.shown then return v end
    local queue = ns.DisenchantQueue()
    v.item, v.more = queue[1], math.max(0, #queue - 1)
    v.warn = ns.SalvagerMissing()
    local lines = {}
    if v.item then
        lines[#lines + 1] = { L.DE_TIP_WORTH, S.MoneyText(v.item.worth) }
        lines[#lines + 1] = { L.DE_TIP_OTHER, S.MoneyText(v.item.other) }
    end
    if v.warn then lines[#lines + 1] = { L.DE_SALVAGER, nil, S.WARN } end
    local stats = ns.DisenchantStats()
    if stats.n == 0 then
        lines[#lines + 1] = { L.DE_LOG_NONE, nil, S.MUTED }
    else
        lines[#lines + 1] = { L.DE_LOG:format(stats.n), nil, S.GOLD }
        for i = 1, math.min(8, #stats.mats) do
            local m = stats.mats[i]
            lines[#lines + 1] = { itemName(m[1]), "x" .. m[2] }
        end
    end
    v.lines = lines
    return v
end

local function refreshStrip()
    if not strip then return end
    local v = ns.NextView()
    strip:SetShown(v.shown)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    card:SetPoint("BOTTOMRIGHT", v.shown and strip or settingsCard, "TOPRIGHT", 0, S.GAP)
    if not v.shown then ns.HideNext() return end
    strip.view = v
    local it = v.item
    strip.iconBox:SetShown(it ~= nil)
    strip.btn:SetEnabled(it ~= nil)
    strip.skip:SetShown(it ~= nil)
    if it then
        strip.iconBox.tex:SetTexture(it.icon)
        strip.name:SetText(S.QualityHex(it.quality) .. (it.name or "...") .. "|r" ..
            (v.more > 0 and ("  " .. S.Hex(S.FAINT) .. L.DE_MORE:format(v.more) .. "|r") or ""))
        strip.note:SetText(v.warn and L.DE_SALVAGER or L.DE_GAIN:format(S.MoneyText(it.worth), S.MoneyText(it.other)))
        local c = v.warn and S.WARN or S.MUTED
        strip.note:SetTextColor(c[1], c[2], c[3], 1)
    else
        strip.name:SetText(S.Hex(S.MUTED) .. L.DE_NONE .. "|r")
        local n = ns.DisenchantStats().n
        strip.note:SetText(n > 0 and L.DE_LOG:format(n) or L.DE_LOG_NONE)
        strip.note:SetTextColor(S.FAINT[1], S.FAINT[2], S.FAINT[3], 1)
        ns.HideNext()
    end
    ns.AimNext()
end

local function makeRow(r)
    r.check = S.Check(r, 26)
    r.check:SetPoint("LEFT", -4, 0)
    r.check:SetScript("OnClick", function(self)
        local it = self:GetParent().item
        it.checked = not it.checked
        self:SetChecked(it.checked)
        -- An item unticked by the player stays out of later plans (until /gbs reset).
        if it.tier < 3 then ns.SetKept(it, not it.checked) end
        ns.Refresh(false)
    end)
    r.iconBox = S.IconBox(r, 22)
    r.iconBox:SetPoint("LEFT", r.check, "RIGHT", 4, 0)
    r.icon = r.iconBox.tex
    r.value = S.Text(r, 12, S.MUTED)
    r.value:SetPoint("RIGHT", -4, 0)
    r.value:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
end

local function fillRow(r, it)
    r.item = it
    r.check:SetChecked(it.checked)
    r.icon:SetTexture(it.icon)
    local tags = {}
    if it.why == "always" then tags[#tags + 1] = L.TAG_ALWAYS end
    if it.why == "unusable" then tags[#tags + 1] = L.TAG_UNUSABLE end
    if it.ah then tags[#tags + 1] = L.TAG_AH:format(S.MoneyText(it.ah)) end
    if it.boe then tags[#tags + 1] = L.TAG_BOE end
    if it.tier == 3 and #tags == 0 then tags[#tags + 1] = L.MAYBE end
    r.name:SetText(S.QualityHex(it.quality) .. it.name .. "|r" .. (it.count > 1 and (" x" .. it.count) or "") ..
        (#tags > 0 and ("  " .. S.Hex(S.FAINT) .. table.concat(tags, ", ") .. "|r") or ""))
    r.value:SetText(it.value > 0 and S.MoneyText(it.value) or "")
end

-- rebuild: true makes a new plan from the bags, false keeps the ticks.
function ns.Refresh(rebuild)
    if not frame or not frame:IsShown() then return end
    if rebuild ~= false or not plan then plan = ns.Plan(ns.db.want) end
    space:SetText(L.SPACE:format(plan.free, plan.total))
    refreshStrip()
    list:SetData(plan.items)
    local slots, value = ns.Summary(plan)
    empty:SetShown(#plan.items == 0)
    empty:Set(plan.merged > 0 and L.ONLY_MERGE:format(plan.merged) or L.NOTHING)
    card:SetTitle(L.SUMMARY:format(slots, plan.merged), value > 0 and S.MoneyText(value) or "")
    ok:SetText(ns.atMerchant and L.SELL or L.DELETE)
    if ns.atMerchant then S.Primary(ok) else S.Danger(ok) end
    ok:SetEnabled(slots > 0)
    local selling = ns.ToSell(plan)
    if plan.leftover then
        frame.footer:SetStatus(L.LEFTOVER:format(#plan.items), S.WARN)
    elseif selling > 12 then
        frame.footer:SetStatus(L.NOTE_SELL_MANY:format(selling), S.WARN)
    else
        local kept = ns.KeptCount()
        frame.footer:SetStatus((ns.atMerchant and L.NOTE_SELL or L.NOTE_DELETE) ..
            (kept > 0 and ("\n" .. L.KEPT:format(kept)) or ""))
    end
end

local function build()
    frame = S.Window("GulliBagSpaceFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    local ft = S.Footer(frame)
    ok = ft:Add(S.Button(ft, 120, 32))
    ok:SetScript("OnClick", function()
        local done = plan
        local sold = ns.Run(done)
        -- A moment later: what the game kept is offered again; else a fresh plan.
        C_Timer.After(sold > 0 and (1 + sold / 12 * 0.25) or 1, function()
            local left = ns.Leftover(done)
            if #left > 0 and frame:IsShown() then
                plan = { merges = {}, merged = 0, items = left, free = done.free, total = done.total,
                         want = done.want, leftover = true }
                local free, total = ns.Space()
                plan.free, plan.total = free, total
                ns.Refresh(false)
            else
                ns.Refresh(true)
            end
        end)
    end)

    local body = frame.body
    -- The toolbar: free slots on the left, "Free up [n] Plan" on the right.
    space = S.Text(body, 15)
    space:SetPoint("TOPLEFT", 0, -6)
    local planBtn = S.FitButton(body, L.PLAN, 30, 80)
    planBtn:SetPoint("TOPRIGHT", 0, 0)
    want = S.Edit(body, 48, 30)
    want:SetPoint("RIGHT", planBtn, "LEFT", -8, 0)
    want:SetNumeric(true)
    want:SetMaxLetters(3)
    local label = S.Text(body, 12, S.MUTED)
    label:SetPoint("RIGHT", want, "LEFT", -8, 0)
    label:SetText(L.WANT)
    local function apply()
        local n = tonumber(want:GetText())
        if n and n > 0 then ns.db.want = n end
        want:SetText(tostring(ns.db.want))
        want:ClearFocus()
        ns.Refresh(true)
    end
    want:SetScript("OnEnterPressed", apply)
    planBtn:SetScript("OnClick", apply)

    if ns.CanSort() then
        local sortBtn = S.FitButton(body, L.SORT, 30, 70)
        sortBtn:SetPoint("RIGHT", label, "LEFT", -12, 0)
        sortBtn:SetScript("OnClick", function() ns.SortBags() end)
    end

    local rows = {}
    for _, key in ipairs({ "unusable", "deKeep", "counter", "popup", "bank", "disenchant", "deValue", "deQueue" }) do
        rows[#rows + 1] = { L["OPT_" .. key:upper()], L["TIP_" .. key], function() return ns.db[key] end, function(v)
            ns.db[key] = v
            if key == "counter" then ns.UpdateCounter() end
            if key == "disenchant" and not v then ns.HideDisenchant() end
            if key == "bank" then ns.RefreshBank(v) end
            ns.Refresh(true)
        end, icon = ns.OPT_ICON[key], short = L["S_" .. key] }
    end
    rows[#rows + 1] = { L.DE_KEY, L.DE_KEY_D, control = ns.KeyButton(body), icon = ns.OPT_ICON.disenchant, wide = true }
    local sh
    settingsCard, sh = S.CompactCard(body, frame.inner[1], { { nil, rows } }, 2)
    settingsCard:SetPoint("BOTTOMLEFT")
    settingsCard:SetPoint("BOTTOMRIGHT")
    settingsCard:SetHeight(sh)

    strip = CreateFrame("Frame", nil, body)
    S.Box(strip, S.SURFACE, S.CARD_EDGE, S.R_LG)
    strip:SetPoint("BOTTOMLEFT", settingsCard, "TOPLEFT", 0, S.GAP)
    strip:SetPoint("BOTTOMRIGHT", settingsCard, "TOPRIGHT", 0, S.GAP)
    strip:SetHeight(STRIP_H)
    strip.iconBox = S.IconBox(strip, 28, ns.OPT_ICON.disenchant)
    strip.iconBox:SetPoint("LEFT", S.INSET, 0)
    strip.btn = S.FitButton(strip, L.DE_NEXT, 30, 100)
    strip.btn:SetPoint("RIGHT", -S.INSET, 0)
    S.SetButtonIcon(strip.btn, ns.OPT_ICON.disenchant)
    strip.btn:SetWidth((tonumber(strip.btn:GetWidth()) or 100) + 24) -- room for the icon
    strip.skip = S.FitButton(strip, L.DE_SKIP, 30, 60)
    strip.skip:SetPoint("RIGHT", strip.btn, "LEFT", -6, 0)
    strip.skip:SetScript("OnClick", function()
        local v = strip.view
        if v and v.item then ns.SkipDisenchant(v.item.id); ns.Refresh(true) end
    end)
    strip.name = S.Text(strip, 12)
    strip.name:SetPoint("BOTTOMLEFT", strip, "LEFT", S.INSET + 36, 1)
    strip.name:SetPoint("RIGHT", strip.skip, "LEFT", -8, 0)
    strip.name:SetJustifyH("LEFT")
    strip.name:SetWordWrap(false)
    strip.note = S.Text(strip, 12, S.MUTED)
    strip.note:SetPoint("TOPLEFT", strip, "LEFT", S.INSET + 36, -2)
    strip.note:SetPoint("RIGHT", strip.skip, "LEFT", -8, 0)
    strip.note:SetJustifyH("LEFT")
    strip.note:SetWordWrap(false)
    strip.tip = function(owner)
        local v = strip.view
        if not (v and v.lines and GameTooltip) then return end
        GameTooltip:SetOwner(owner, "ANCHOR_TOP")
        GameTooltip:SetText(v.item and v.item.name or L.OPT_DEQUEUE, 1, 0.82, 0)
        for _, l in ipairs(v.lines) do
            local c = l[3] or S.TEXT
            if l[2] then GameTooltip:AddDoubleLine(l[1], l[2], S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
            else GameTooltip:AddLine(l[1], c[1], c[2], c[3], true) end
        end
        GameTooltip:Show()
    end
    strip:EnableMouse(true)
    strip:SetScript("OnEnter", function(self) self.tip(self) end)
    strip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    strip.btn:SetScript("OnEnter", function(self) ns.NextOver(); strip.tip(self) end)
    strip.btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    strip.skip:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.DE_SKIP_TIP, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    strip.skip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    card = S.Card(body, " ")
    card:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    card:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT", 0, S.GAP)
    list = S.List(card.body, 34, makeRow, fillRow)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT", -10, 0)
    empty = S.Empty(card.body)

    frame:SetScript("OnShow", function()
        want:SetText(tostring(ns.db.want))
        ns.Refresh(true)
    end)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then
        ns.Refresh(true)
    end
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then
        build()
        -- In the hub the window is shown by the hub, not by ns.Toggle.
        frame:HookScript("OnShow", function(self)
            if not self.docked then return end
            ns.Refresh(true)
        end)
    end
    return frame
end

-- The free slots on the backpack button.
function ns.UpdateCounter()
    local b = MainMenuBarBackpackButton
    if not b or not b.CreateFontString then return end
    if not b.gulliFree then
        b.gulliFree = S.Text(b, 12, S.TEXT, "OUTLINE")
        b.gulliFree:SetPoint("TOP", 0, -2)
    end
    local free = ns.Space()
    b.gulliFree:SetText(ns.db.counter and tostring(free) or "")
    local c = free <= ns.db.warnAt and S.BAD or S.TEXT
    b.gulliFree:SetTextColor(c[1], c[2], c[3], 1)
end

-- "Inventory is full": a Gulli HUD notice whose button sells or deletes the cheapest junk.
-- With a loot window open it offers as many slots as the loot needs (two items that fit no stack
-- are two slots). A vendor sells them all in one click; elsewhere each click deletes one, and the
-- notice stays with what is still missing until everything fits.
local popup, left, forLoot
local function shown() return popup and popup:IsShown() end

function ns.ShowPopup(n)
    local short = ns.LootShort()
    forLoot = short ~= nil
    n = math.max(1, n or short or 1)
    local items = ns.FreeItems(n)
    if #items == 0 then return end
    local names = {}
    for i = 1, math.min(2, #items) do names[#names + 1] = items[i].name or "?" end
    if #items > 2 then names[#names] = names[#names] .. ", ..." end
    local text = #items == 1 and L.POPUP_TEXT:format(names[1])
        or L.POPUP_TEXT_N:format(#items, table.concat(names, ", "))
    left = #items
    local many = #items > 1 and not ns.atMerchant
    popup = S.Toast({ key = "full", icon = items[1].icon, kind = "warn", title = L.POPUP_TITLE,
        text = text, seconds = many and 30 or 10,
        buttons = { { text = ns.atMerchant and L.SELL or L.DELETE, primary = true, keep = many, onClick = function()
            local sold, deleted = ns.FreeSome(ns.FreeItems(left))
            left = math.max(0, left - (sold or 0) - (deleted or 0))
            if left == 0 and popup then popup:Hide() end
        end } } })
    return popup
end

-- After a bag change: show what is still missing, or go when the loot fits.
function ns.UpdatePopup()
    if not shown() then return end
    local short = forLoot and ns.LootShort() or left
    if not short or short <= 0 or InCombatLockdown() then popup:Hide(); return end
    ns.ShowPopup(short)
end

function ns.LootClosed() if forLoot and shown() then popup:Hide() end end

function ns.HidePopup() if popup then popup:Hide() end end

-- Disenchant with a key. While the tooltip of a bag item that can be disenchanted shows, the key
-- the player picked (deKey) is bound to one secure button that casts Disenchant on that slot;
-- the binding goes when the tooltip hides, in a fight, or when the slot changes. A key binding
-- works over any bag frame, also one whose addon takes the mouse buttons for itself.
local de, deBag, deSlot, deId
local deOwner = CreateFrame("Frame")

function ns.DisenchantButton()
    if de then return de end
    if InCombatLockdown() then return nil end
    de = CreateFrame("Button", "GulliBagSpaceDisenchant", UIParent, "SecureActionButtonTemplate")
    de:SetSize(1, 1)
    de:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 10, -10)
    de:RegisterForClicks("AnyUp", "AnyDown")
    de:SetAttribute("type", "spell")
    de:SetAttribute("spell", ns.DISENCHANT)
    -- which item the press was for, so a refusal of the game can be remembered
    de:HookScript("PostClick", function() if deId then ns.NoteDisenchantTry(deId) end end)
    de:Show()
    return de
end

-- The bag slot the key is bound for now, or nil.
function ns.Armed() return deBag, deSlot end

-- In combat lockdown a binding cannot change: PLAYER_REGEN_DISABLED disarms before it.
function ns.HideDisenchant()
    if InCombatLockdown() then return end
    if deBag then ClearOverrideBindings(deOwner) end
    deBag, deSlot, deId = nil, nil, nil
end

function ns.ArmDisenchant(bag, slot)
    if InCombatLockdown() then return end
    local key = ns.db and ns.db.deKey
    local it = key and ns.DisenchantTarget(bag, slot)
    if not it then return ns.HideDisenchant() end
    if bag == deBag and slot == deSlot and it.id == deId then return end
    local b = ns.DisenchantButton()
    if not b then return end
    b:SetAttribute("target-bag", bag)
    b:SetAttribute("target-slot", slot)
    ClearOverrideBindings(deOwner)
    S.BindKey(deOwner, true, key, "GulliBagSpaceDisenchant", "LeftButton")
    deBag, deSlot, deId = bag, slot, it.id
end

-- The slot changed under an armed binding (the item went, the bags were sorted).
function ns.CheckArmed()
    if deBag and ns.J.SlotInfo(deBag, deSlot) ~= deId then ns.HideDisenchant() end
end

local function keyText(key)
    if not key then return L.KEY_NONE end
    return GetBindingText and GetBindingText(key) or key
end

-- A count of a material on average: "1.2", a whole number without its ".0".
local function avg(n)
    local text = ("%.1f"):format(n)
    return (text:gsub("%.0$", ""))
end

-- The lines of what a disenchant of this item brings, for an enchanter (the `deValue` switch):
-- the worth at the auction when the materials have prices, and each material with its count on
-- average under it. Any tooltip, in a fight too: it only reads the item.
function ns.DisenchantValueLines(id)
    local out = {}
    if not (ns.db and ns.db.deValue and id and ns.KnowsDisenchant()) then return out end
    local ok, worth, mats, boosted = pcall(ns.DisenchantValue, id)
    if not ok or not mats then return out end
    local name = C_Item and C_Item.GetItemNameByID
    out[1] = { group = "price", icon = ns.OPT_ICON.disenchant, left = boosted and L.TIP_DE_BOOSTED or L.TIP_DE_VALUE,
               right = worth and S.MoneyText(math.floor(worth + 0.5)) or nil, color = S.MUTED }
    for _, m in ipairs(mats) do
        local okName, text = pcall(function() return name and name(m[1]) or (GetItemInfo and GetItemInfo(m[1])) end)
        out[#out + 1] = { group = "price", sub = true, left = okName and type(text) == "string" and text or "...",
                          right = "x" .. avg(m[2]), color = S.MUTED, rcolor = S.TEXT }
    end
    return out
end

-- The tooltip of an item: what its disenchant brings, and for a bag item the key is armed for its
-- slot, with the line that names the key.
function ns.DisenchantTip(id, tip)
    local out = ns.DisenchantValueLines(id)
    if not tip or tip ~= GameTooltip then return out end
    if InCombatLockdown() then return out end
    local bag, slot = ns.BagPlace(tip.GetOwner and tip:GetOwner(), id)
    if bag then ns.ArmDisenchant(bag, slot) else ns.HideDisenchant() end
    if not deBag or deId ~= id then return out end
    out[#out + 1] = { group = "note", icon = ns.OPT_ICON.disenchant, left = S.Cap(L.TIP_DE:format(keyText(ns.db.deKey))),
                      color = S.MUTED }
    return out
end

function ns.InstallDisenchant()
    if ns.deInstalled then return end
    ns.deInstalled = true
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnHide", function() ns.HideDisenchant() end)
    end
    if S.TipProvider then S.TipProvider("item", "BagSpace", ns.DisenchantTip) end
end

-- The key button of the window: a click waits for a key or a mouse button, a right-click clears it.
local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function mods()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end

local function capture(b, on)
    b.capturing = on
    b:EnableKeyboard(on)
    if b.EnableMouseWheel then b:EnableMouseWheel(on) end
    if b.SetPropagateKeyboardInput and not InCombatLockdown() then b:SetPropagateKeyboardInput(not on) end
    b:SetText(on and L.KEY_PRESS or keyText(ns.db.deKey))
end

function ns.SetDeKey(key)
    ns.HideDisenchant()
    ns.db.deKey = S.KeyBase(key)
end

function ns.KeyButton(parent)
    local b = S.Button(parent, 150, 28)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(self, mouse)
        if self.capturing and MOUSE[mouse] then
            ns.SetDeKey(mods() .. MOUSE[mouse])
            capture(self, false)
        elseif mouse == "RightButton" then
            ns.SetDeKey(nil)
            capture(self, false)
        elseif mouse == "LeftButton" then
            capture(self, not self.capturing)
        end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.capturing then return end
        ns.SetDeKey(mods() .. (delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
        capture(self, false)
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIER[key] then return end
        if key ~= "ESCAPE" then ns.SetDeKey(mods() .. key) end
        capture(self, false)
    end)
    b:SetScript("OnShow", function(self) capture(self, false) end)
    capture(b, false)
    return b
end
