-- Gulli-BuffAdvisor: the window. Pages Kit, Raid, Library and Settings; it only shows what
-- Core.lua says. An item is used only by the player's click on a secure button laid over a
-- button of the window (ns.UseOver), never by our own code.

local _, ns = ...
local S, L = ns.Skin, ns.L

local frame, tabs
local current = 1
local pages, builders = {}, {}
local kit, raid, lib, conf = {}, {}, {}, {}
local BOSS_ROOM = 150     -- what the boss button needs to keep a boss's name
local KIT, RAID, LIBRARY, SETTINGS = 1, 2, 3, 4
local ROW, STRIP = 40, 30
local LEFT_W = 330

local function hex(c) return S.Hex(c) end
local function tint(text, c) return hex(c) .. tostring(text) .. "|r" end

-- Seconds as "1 h 20 min", "12 min" or "40 s".
function ns.Span(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    if sec >= 3600 then
        local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
        return L.SPAN_H:format(h) .. (m > 0 and (" " .. L.SPAN_M:format(m)) or "")
    elseif sec >= 60 then
        return L.SPAN_M:format(math.floor(sec / 60))
    end
    return L.SPAN_S:format(sec)
end

-- A slot's state in words and its colour.
function ns.StateText(r)
    if r.state == "on" then
        if r.left then return L.ST_LEFT:format(ns.Span(r.left)), S.GOOD end
        return L.ST_ON, S.GOOD
    elseif r.state == "soon" then return L.ST_SOON:format(ns.Span(r.left or 0)), S.WARN
    elseif r.state == "bag" then return L.ST_BAG:format(r.count or 0), S.TEXT
    elseif r.state == "none" then return L.ST_NONE, S.BAD
    elseif r.state == "unsure" then return L.ST_UNSURE, S.MUTED
    elseif r.state == "view" then return "", S.FAINT end
    return L.ST_IDLE, S.FAINT
end
-- The mark beside the state, so it never shows by colour alone.
local STATE_MARK = {
    on = "Interface\\RaidFrame\\ReadyCheck-Ready", soon = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    none = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}

local function itemTip(owner, id, more)
    if not (GameTooltip and id) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) else GameTooltip:SetText(ns.ItemName(id)) end
    if more then GameTooltip:AddLine(more, 0.6, 0.8, 1, true) end
    GameTooltip:Show()
end
local function textTip(owner, title, text)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(tostring(title or ""), 1, 0.82, 0)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

---- The secure click --------------------------------------------------------------------------
-- One secure button on UIParent lies over the button under the mouse and uses the item; it is
-- placed and aimed only out of a fight and goes when the fight starts.

local overlay
local function buildOverlay()
    overlay = CreateFrame("Button", "GulliBuffAdvisorUse", UIParent, "SecureActionButtonTemplate")
    overlay:SetFrameStrata("TOOLTIP")
    overlay:RegisterForClicks("AnyUp", "AnyDown")
    overlay:SetScript("PostClick", function(self, button, down)
        local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
        if (down and true or false) ~= keyDown then return end
        local owner = self.owner
        local click = owner and owner:GetScript("OnClick")
        if click then click(owner, button) end
        ns.Invalidate("bags")
        ns.RefreshSoon()
    end)
    overlay:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
    overlay:SetScript("OnLeave", function(self)
        hideTip()
        if not (InCombatLockdown and InCombatLockdown()) then self:Hide() end
    end)
    overlay:SetScript("OnUpdate", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        local owner = self.owner
        if not owner then return end
        if not owner:IsVisible() or not (owner:IsMouseOver() or self:IsMouseOver()) then self:Hide() end
    end)
    overlay:SetScript("OnEvent", function(self) self:Hide() end)
    overlay:RegisterEvent("PLAYER_REGEN_DISABLED")
    overlay:Hide()
end

-- Lays the secure button over btn with the click of `action` (ns.UseAction). False in a fight
-- or without an action.
function ns.UseOver(btn, action, tip)
    if type(action) ~= "table" then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not overlay then buildOverlay() end
    local x, y = btn:GetCenter()
    x, y = tonumber(x), tonumber(y)
    if not x or not y then return false end
    local scale = (tonumber(btn:GetEffectiveScale()) or 1) / (tonumber(UIParent:GetEffectiveScale()) or 1)
    overlay:SetScale(scale > 0 and scale or 1)
    overlay:ClearAllPoints()
    overlay:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    overlay:SetSize(tonumber(btn:GetWidth()) or 30, tonumber(btn:GetHeight()) or 30)
    overlay:SetAttribute("type1", action.type)
    overlay:SetAttribute("item1", action.item)
    overlay:SetAttribute("macrotext1", action.macrotext)
    overlay.owner, overlay.tip = btn, tip
    overlay:Show()
    return true
end
function ns.UseOverlay() return overlay end

---- Kit ---------------------------------------------------------------------------------------

-- The spec list: the character's own specs on top, then the other classes; a class opens its
-- specs in the same menu.
local specItems
local function classSpecs(owner, class)
    local view = ns.View()
    local items = { { text = "« " .. L.SPEC_BACK, pick = function() S.PickMenu(owner, specItems(owner), 190) end } }
    for i in ipairs(ns.Specs(class)) do
        items[#items + 1] = { text = ns.SpecName(i, class), icon = ns.SpecIcon(i, class),
            on = view ~= nil and view.class == class and view.spec == i,
            pick = function() ns.SetView(class, i) end }
    end
    return items
end
specItems = function(owner)
    local items, view = {}, ns.View()
    local now, mine = ns.SpecIndex(), ns.PlayerClass()
    for i in ipairs(ns.Specs()) do
        items[#items + 1] = { text = ns.SpecName(i), icon = ns.SpecIcon(i), on = not view and i == now,
                              pick = function() ns.SetSpec(i) end }
    end
    for _, class in ipairs(ns.CLASSES) do
        if class ~= mine and ns.Specs(class)[1] then
            items[#items + 1] = { text = ns.ClassName(class) .. " »", icon = ns.ClassIcon(class),
                on = view ~= nil and view.class == class,
                pick = function() S.PickMenu(owner, classSpecs(owner, class), 190) end }
        end
    end
    return items
end
ns.SpecItems = specItems

local function raidName(raid)
    local api = rawget(_G, "GulliDungeonJournal")
    if type(api) == "table" and type(api.Name) == "function" then
        local ok, n = pcall(api.Name, raid.key)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    return L["RAID_" .. raid.key]
end

local function bossItems()
    local now = ns.Boss()
    local items = { { text = L.BOSS_ANY, on = not now, pick = function() ns.SetBoss(nil) end } }
    for _, r in ipairs(ns.RAIDS) do
        local name = raidName(r)
        for _, b in ipairs(r.bosses) do
            local text = b[2]
            if #ns.RAIDS > 1 then text = text .. tint("  " .. name, S.FAINT) end
            items[#items + 1] = { text = text, on = now ~= nil and now[1] == b[1], pick = function() ns.SetBoss(b[1]) end }
        end
    end
    return items
end

local function selected(list)
    for _, r in ipairs(list) do if r.slot == ns.kitSlot then return r end end
    for _, r in ipairs(list) do
        if r.state == "bag" or r.state == "soon" or r.state == "none" then ns.kitSlot = r.slot; return r end
    end
    ns.kitSlot = list[1] and list[1].slot
    return list[1]
end

-- The rows of the right card for one slot: why, the alternatives, where to get it.
function ns.DetailRows(r, env)
    local rows = {}
    if not r then return rows end
    rows[#rows + 1] = { head = L.SEC_WHY }
    rows[#rows + 1] = { text = ns.Why(r, env) }
    rows[#rows + 1] = { head = L.SEC_ALTS }
    for i, c in ipairs(r.list) do
        if i > 6 then break end
        rows[#rows + 1] = { alt = c, chosen = c.id == r.pick, count = ns.ItemCount(c.id), price = ns.Price(c.id) }
    end
    rows[#rows + 1] = { head = L.SEC_SOURCE }
    local src = ns.Source(r.pick)
    if src.auction then rows[#rows + 1] = { kv = L.SRC_AUCTION, value = S.MoneyText(src.auction, true) } end
    if src.recipe then
        rows[#rows + 1] = { kv = L.SRC_CRAFT:format(src.recipe.prof or "?"),
                            value = src.craft and S.MoneyText(src.craft, true) or tint(L.NO_PRICE, S.FAINT) }
        for _, g in ipairs(src.recipe.reagents) do rows[#rows + 1] = { reagent = g } end
        if src.recipe.guess then rows[#rows + 1] = { note = L.SRC_GUESS, color = S.WARN } end
        if src.learned then rows[#rows + 1] = { note = L.SRC_LEARNED, color = S.GOOD }
        else
            local c = src.crafters and src.crafters[1]
            if c then rows[#rows + 1] = { note = L.SRC_CRAFTER:format(c.name, c.skill) } end
        end
        if src.cheaper and (src.save or 0) > 0 then
            local fmt = src.cheaper == "craft" and L.SRC_CHEAPER_CRAFT or L.SRC_CHEAPER_BUY
            rows[#rows + 1] = { note = fmt:format(S.MoneyText(src.save, true)), color = S.GOOD }
        end
    end
    if not src.auction and not src.recipe then rows[#rows + 1] = { note = L.SRC_NONE } end
    return rows
end
local DETAIL_H = { head = 26, text = 44, alt = 38, kv = 24, reagent = 24, note = 22 }
local function detailHeight(item)
    for k, h in pairs(DETAIL_H) do if item[k] then return h end end
    return 24
end

local function useTip(r)
    return function(self)
        itemTip(self, r.use, L.HUD_TIP_USE:format(ns.ItemName(r.use)))
    end
end

local function kitPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    kit.page = p
    -- the control row
    kit.spec = S.Button(p, 140, 28)
    kit.spec:SetPoint("TOPLEFT", 0, 0)
    kit.spec.tip = L.SPEC_TIP
    S.SetButtonIcon(kit.spec, ns.SpecIcon(1), 16)
    kit.spec:SetScript("OnClick", function(self) S.PickMenu(self, specItems(self), 190) end)
    kit.spec:HookScript("OnEnter", function(self) textTip(self, L.SPEC_TIP) end)
    kit.spec:HookScript("OnLeave", hideTip)
    local ctx = {}
    local ctxIcons = {}
    for i, c in ipairs(ns.CONTEXTS) do ctx[i] = L["CTX_" .. c:upper()]; ctxIcons[i] = ns.CTX_ICON[c] end
    kit.mode = S.Tabs(p, { L.MODE_BEST, L.MODE_BUDGET }, nil, function(i) ns.SetPref("budget", i == 2) end, 28)
    ns.ClothTabs(kit.mode)
    kit.mode.frame:ClearAllPoints()
    local modeW = kit.mode.frame:GetWidth()
    local function pickCtx(i) ns.SetPref("context", ns.CONTEXTS[i]) end
    kit.ctx = S.Tabs(p, ctx, nil, pickCtx, 28, ctxIcons)
    -- the icons go first when the boss button would lose its name (long words of a language)
    if width - 140 - 8 - kit.ctx.frame:GetWidth() - 8 - 8 - modeW < BOSS_ROOM then
        kit.ctx.frame:Hide()
        kit.ctx = S.Tabs(p, ctx, nil, pickCtx, 28)
    end
    ns.ClothTabs(kit.ctx)
    kit.ctx.frame:ClearAllPoints()
    kit.ctx.frame:SetPoint("TOPLEFT", 140 + 8, 0)
    local ctxW = kit.ctx.frame:GetWidth()
    kit.mode.frame:SetPoint("TOPLEFT", width - modeW, 0)
    kit.mode.buttons[2].tip = L.TIP_BUDGET
    -- the boss takes what the two tracks leave
    kit.boss = S.Button(p, math.max(90, width - 140 - 8 - ctxW - 8 - 8 - modeW), 28)
    kit.boss:SetPoint("TOPLEFT", 140 + 8 + ctxW + 8, 0)
    kit.boss:SetScript("OnClick", function(self) S.PickMenu(self, bossItems(), 300) end)
    kit.boss:HookScript("OnEnter", function(self) textTip(self, L.BOSS_TIP) end)
    kit.boss:HookScript("OnLeave", hideTip)
    -- the bottom strip: what is next, the shopping list, the click that uses the next item
    kit.use = S.Primary(S.Button(p, 220, STRIP))
    kit.use:SetPoint("BOTTOMRIGHT", 0, 0)
    kit.use:SetScript("OnClick", function() end)
    kit.use:HookScript("OnEnter", function(self)
        local nxt = not ns.View() and ns.Next() or nil
        if nxt then ns.UseOver(self, ns.UseAction(nxt), useTip(nxt)) end
    end)
    kit.shop = S.FitButton(p, L.BTN_LIST, STRIP, 110)
    kit.shop:SetPoint("RIGHT", kit.use, "LEFT", -8, 0)
    kit.shop:SetScript("OnClick", function()
        local n = ns.ExportList()
        kit.note = n and (n > 0 and L.LIST_DONE:format(n) or L.LIST_NONE) or nil
        ns.Refresh()
    end)
    kit.shop:HookScript("OnEnter", function(self) textTip(self, L.BTN_LIST, L.LIST_TIP) end)
    kit.shop:HookScript("OnLeave", hideTip)
    kit.status = S.Text(p, 12, S.MUTED)
    kit.status:SetPoint("BOTTOMLEFT", 2, 8)
    kit.status:SetPoint("RIGHT", kit.shop, "LEFT", -10, 0)
    kit.status:SetJustifyH("LEFT")
    kit.status:SetWordWrap(false)
    -- the slots
    local left = S.Card(p, L.SEC_KIT, "", ns.SLOT_ICON.flask)
    left:SetPoint("TOPLEFT", 0, -(28 + S.GAP))
    left:SetPoint("BOTTOMLEFT", 0, STRIP + S.GAP)
    left:SetWidth(LEFT_W)
    ns.BookPage(left, S.SURFACE, S.CARD_EDGE)
    ns.BookFont(left.title, 16, true, 12, "bold")
    kit.left = left
    kit.list = S.List(left.body, ROW, function(r)
        r:EnableMouse(true)
        r.pick = r:CreateTexture(nil, "ARTWORK")
        r.pick:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        r.pick:SetPoint("TOPLEFT", 0, -6)
        r.pick:SetPoint("BOTTOMLEFT", 0, 6)
        r.pick:SetWidth(2)
        r.icon = S.IconBox(r, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.btn = CreateFrame("Button", nil, r)
        r.btn:SetAllPoints(r.icon)
        r.btn:SetScript("OnClick", function() end)
        r.btn:SetScript("OnEnter", function(self)
            local e = r.entry
            if not e then return end
            if e.use and (e.state == "bag" or e.state == "soon") and ns.UseOver(self, ns.UseAction(e), useTip(e)) then return end
            itemTip(self, e.use or e.pick)
        end)
        r.btn:SetScript("OnLeave", hideTip)
        r.count = S.Text(r.icon, 12, S.TEXT, "OUTLINE", "bold")
        r.count:SetPoint("BOTTOMRIGHT", 3, -3)
        r.mark = r:CreateTexture(nil, "ARTWORK")
        r.mark:SetSize(14, 14)
        r.mark:SetPoint("TOPRIGHT", -4, -5)
        r.slot = S.Text(r, 12, S.FAINT)
        r.slot:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
        r.slot:SetWordWrap(false)
        r.state = S.Text(r, 12)
        r.state:SetPoint("RIGHT", r.mark, "LEFT", -4, 0)
        r.state:SetJustifyH("RIGHT")
        r.state:SetWordWrap(false)
        r.slot:SetPoint("RIGHT", r.state, "LEFT", -6, 0)
        r.slot:SetJustifyH("LEFT")
        r.name = S.Text(r, 13)
        r.name:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
        r.name:SetPoint("RIGHT", -6, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:SetScript("OnMouseUp", function()
            if r.entry then ns.kitSlot = r.entry.slot; ns.Refresh() end
        end)
    end, function(r, e)
        r.entry = e
        local id = e.use or e.pick
        local on = e.slot == ns.kitSlot
        r.pick:SetShown(on)
        S.Fill(r, on and S.RAISED or S.CLEAR)
        r.icon:SetIcon(ns.ItemIcon(id))
        r.icon:SetAlpha((e.state == "none" or e.state == "idle") and 0.5 or 1)
        r.count:SetText((e.count or 0) > 0 and tostring(e.count) or "")
        r.slot:SetText(L["SLOT_" .. e.slot])
        r.name:SetText(ns.ItemName(id))
        local text, color = ns.StateText(e)
        r.state:SetText(text)
        r.state:SetTextColor(color[1], color[2], color[3], 1)
        local mark = STATE_MARK[e.state]
        r.mark:SetTexture(mark)
        r.mark:SetShown(mark ~= nil)
    end)
    kit.list:SetAllPoints()
    -- the chosen slot
    local right = S.Card(p, "", "")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    right:SetPoint("BOTTOMRIGHT", 0, STRIP + S.GAP)
    ns.BookPage(right, S.SURFACE, S.CARD_EDGE)
    ns.BookFont(right.title, 18, true, 12, "bold")
    kit.right = right
    kit.detail = S.List(right.body, 24, function(r)
        r:EnableMouse(true)
        r.icon = S.IconBox(r, 20)
        r.icon:SetPoint("LEFT", 2, 0)
        r.right = S.Text(r, 12, S.MUTED)
        r.right:SetPoint("RIGHT", -4, 0)
        r.right:SetJustifyH("RIGHT")
        r.right:SetWordWrap(false)
        r.text = S.Text(r, 12)
        r.text:SetJustifyH("LEFT")
        r:SetScript("OnEnter", function(self) if self.item then itemTip(self, self.item) end end)
        r:SetScript("OnLeave", hideTip)
    end, function(r, it)
        local id
        r.text:ClearAllPoints()
        r.text:SetWordWrap(it.text ~= nil)
        r.line:SetShown(it.head == nil and it.text == nil)
        r.right:SetText("")
        if it.head then
            r.text:SetPoint("BOTTOMLEFT", 2, 4)
            r.text:SetPoint("RIGHT", -4, 0)
            r.text:SetText(tint(S.Upper(it.head), S.GOLD_DIM))
        elseif it.text then
            r.text:SetPoint("TOPLEFT", 2, -2)
            r.text:SetPoint("BOTTOMRIGHT", -4, 2)
            r.text:SetText(it.text)
        elseif it.alt then
            id = it.alt.id
            -- the name over what it gives
            r.text:SetPoint("LEFT", 30, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetWordWrap(true)
            r.text:SetText(ns.ItemName(id) .. "\n" .. tint(ns.Effect(it.alt.it), S.FAINT))
            local parts = {}
            if it.chosen then parts[#parts + 1] = tint(L.ALT_PICK, S.GOLD) end
            if (it.count or 0) > 0 then parts[#parts + 1] = L.ALT_BAGS:format(it.count) end
            if it.price then parts[#parts + 1] = S.MoneyText(it.price, true) end
            r.right:SetText(table.concat(parts, ", "))
        elseif it.kv then
            r.text:SetPoint("LEFT", 2, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(it.kv)
            r.right:SetText(it.value or "")
        elseif it.reagent then
            local g = it.reagent
            id = g.id
            r.text:SetPoint("LEFT", 30, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(g.n .. " x " .. ns.ItemName(g.id))
            local parts = {}
            if (g.have or 0) > 0 then parts[#parts + 1] = L.SRC_HAVE:format(g.have) end
            parts[#parts + 1] = g.price and S.MoneyText(g.price * g.n, true) or tint(L.NO_PRICE, S.FAINT)
            r.right:SetText(table.concat(parts, ", "))
        else
            r.text:SetPoint("LEFT", 2, 0)
            r.text:SetPoint("RIGHT", -4, 0)
            r.text:SetText(tint(it.note or "", it.color or S.MUTED))
        end
        r.item = id
        r.icon:SetShown(id ~= nil)
        if id then r.icon:SetIcon(ns.ItemIcon(id)) end
    end)
    kit.detail.heightOf = detailHeight
    kit.detail:SetAllPoints()
    kit.empty = S.Empty(right.body)
    return p
end

local function paintKit()
    local list, env = ns.ShownKit()
    local view = ns.View()
    if view then
        kit.spec:SetText(ns.SpecName(view.spec, view.class))
        S.SetButtonIcon(kit.spec, ns.SpecIcon(view.spec, view.class), 16)
    else
        kit.spec:SetText(ns.SpecName(ns.SpecIndex()))
        S.SetButtonIcon(kit.spec, ns.SpecIcon(ns.SpecIndex()), 16)
    end
    local c = ns.db.context or "auto"
    for i, key in ipairs(ns.CONTEXTS) do if key == c then kit.ctx:Select(i, true) end end
    kit.mode:Select(ns.db.budget and 2 or 1, true)
    local inRaid = ns.Context() == "raid"
    kit.boss:SetShown(inRaid)
    local boss = ns.Boss()
    kit.boss:SetText(boss and boss[2] or L.BOSS_ANY)
    local on, of, missing, cost = ns.KitTotals()
    kit.left:SetTitle(L.SEC_KIT .. " - " .. L["CTX_" .. ns.Context():upper()],
        view and ns.ClassName(view.class) or L.KIT_HINT:format(on, of))
    kit.rows = list
    kit.list:SetData(list)
    local r = selected(list)
    kit.right:SetTitle(r and ns.ItemName(r.pick) or "", "")
    kit.detailRows = ns.DetailRows(r, env)
    kit.detail:SetData(kit.detailRows)
    kit.empty:SetShown(r == nil)
    if not r then kit.empty:Set(L.LIB_EMPTY, "") end
    -- the strip
    local nxt = not view and ns.Next() or nil
    local fight = InCombatLockdown and InCombatLockdown()
    kit.use:SetText(nxt and L.BTN_USE:format(ns.ItemName(nxt.use)) or L.BTN_USE_NONE)
    -- as wide as its item's name asks for (a plain button: the secure one only lies over it)
    kit.use:SetWidth(math.max(220, math.min(380, math.floor((tonumber(kit.use.text:GetStringWidth()) or 0) + 32))))
    kit.use:SetEnabled(nxt ~= nil and not fight)
    kit.shop:SetShown(ns.CanList() and not view)
    kit.shop:SetEnabled(missing > 0)
    local status
    if view then status = L.FOOT_VIEW:format(ns.ClassName(view.class), ns.SpecName(view.spec, view.class))
    elseif fight then status = L.FOOT_COMBAT
    elseif kit.note then status = kit.note
    elseif missing > 0 then
        status = cost and L.FOOT_COST:format(missing, S.MoneyText(cost, true)) or L.FOOT_MISSING:format(missing)
    elseif nxt then status = L.FOOT_NEXT:format(L["SLOT_" .. nxt.slot])
    else status = L.FOOT_ALL end
    kit.note = nil
    kit.status:SetText(status)
end

---- Raid --------------------------------------------------------------------------------------

local READY, NOT_READY = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"
local FILTERS = { "all", "no", "mine" }
local COLS = { "COL_FOOD", "COL_ELIXIR", "COL_FLASK", "COL_PROT" }
local COL_W, VERDICT_W = 84, 110

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.r then return ("%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
    return hex(S.TEXT)
end

local function say(list, why)
    if list then raid.note = L.POST_SENT:format(#list)
    else raid.note = why == "wait" and L.POST_WAIT or (why == "alone" and L.POST_ALONE or L.POST_COMBAT) end
    ns.Refresh()
end

local function raidPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    raid.page = p
    raid.tiles = S.StatRow(p, { L.R_READY, L.R_NOFOOD, L.R_NOPROT, L.R_HIDDEN }, 58,
        { READY, ns.SLOT_ICON.food, ns.SLOT_ICON.boss, "Interface\\Icons\\INV_Misc_QuestionMark" })
    raid.tiles:SetPoint("TOPLEFT", 0, 0)
    raid.tiles:SetPoint("TOPRIGHT", 0, 0)
    raid.tiles:Layout(width)
    raid.filter = S.Tabs(p, { L.F_ALL, L.F_NO, L.F_MINE }, 110, function(i) ns.raidFilter = FILTERS[i]; ns.Refresh() end, 28)
    raid.filter.frame:ClearAllPoints()
    raid.filter.frame:SetPoint("TOPLEFT", 0, -(58 + S.GAP))
    raid.flask = S.SwitchLabel(p, L.OPT_NEEDFLASK, function() return ns.db.needFlask end,
        function(v) ns.raidStale = true; ns.SetPref("needFlask", v and true or false) end, 220)
    raid.flask:SetPoint("TOPRIGHT", -200, -(58 + S.GAP + 3))
    -- the strip
    raid.tell = S.Primary(S.FitButton(p, L.BTN_TELL, STRIP, 130))
    raid.tell:SetPoint("BOTTOMRIGHT", 0, 0)
    raid.tell:SetScript("OnClick", function() say(ns.Post(true)) end)
    raid.me = S.FitButton(p, L.BTN_ME, STRIP, 100)
    raid.me:SetPoint("RIGHT", raid.tell, "LEFT", -8, 0)
    raid.me:SetScript("OnClick", function() say(ns.Post(false)) end)
    raid.check = S.FitButton(p, L.BTN_CHECK, STRIP, 100)
    raid.check:SetPoint("RIGHT", raid.me, "LEFT", -8, 0)
    raid.check:SetScript("OnClick", function() ns.raidStale = true; ns.Refresh() end)
    raid.status = S.Text(p, 12, S.MUTED)
    raid.status:SetPoint("BOTTOMLEFT", 2, 0)
    raid.status:SetPoint("RIGHT", raid.check, "LEFT", -10, 0)
    raid.status:SetHeight(STRIP)
    raid.status:SetJustifyH("LEFT")
    raid.status:SetJustifyV("MIDDLE")
    raid.status:SetWordWrap(true)
    -- the list
    local card = S.Card(p)
    card:SetPoint("TOPLEFT", 0, -(58 + S.GAP + 28 + S.GAP))
    card:SetPoint("BOTTOMRIGHT", 0, STRIP + S.GAP)
    ns.BookPage(card, S.SURFACE, S.CARD_EDGE)
    raid.card = card
    raid.heads = {}
    for i, key in ipairs(COLS) do
        local t = S.Text(card.body, 12, S.GOLD_DIM, nil, "bold")
        t:SetPoint("TOPRIGHT", -(VERDICT_W + (#COLS - i) * COL_W + 8), 0)
        t:SetWidth(COL_W)
        t:SetJustifyH("CENTER")
        t:SetWordWrap(false)
        t:SetText(S.Upper(L[key]))
        raid.heads[i] = t
    end
    local holder = CreateFrame("Frame", nil, card.body)
    holder:SetPoint("TOPLEFT", 0, -20)
    holder:SetPoint("BOTTOMRIGHT")
    raid.list = S.List(holder, 26, function(r)
        r.group = S.Text(r, 12, S.FAINT)
        r.group:SetPoint("LEFT", 4, 0)
        r.group:SetWidth(22)
        r.name = S.Text(r, 13)
        r.name:SetPoint("LEFT", 30, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.verdict = S.Text(r, 12)
        r.verdict:SetPoint("RIGHT", -8, 0)
        r.verdict:SetWidth(VERDICT_W - 8)
        r.verdict:SetJustifyH("RIGHT")
        r.verdict:SetWordWrap(false)
        r.marks, r.nums = {}, {}
        for i = 1, #COLS do
            local m = r:CreateTexture(nil, "ARTWORK")
            m:SetSize(16, 16)
            m:SetPoint("CENTER", r, "RIGHT", -(VERDICT_W + (#COLS - i) * COL_W + 8 + COL_W / 2), 0)
            r.marks[i] = m
            local n = S.Text(r, 12, S.MUTED)
            n:SetPoint("LEFT", m, "RIGHT", 3, 0)
            r.nums[i] = n
        end
        r.name:SetPoint("RIGHT", r.marks[1], "LEFT", -10, 0)
    end, function(r, m)
        r.group:SetText(tostring(m.group or ""))
        r.name:SetText("|cff" .. classHex(m.class) .. m.name .. "|r")
        local vals = { m.food, m.elixirs > 0, m.flask, m.prot }
        local school = ns.raid and ns.raid.school
        for i = 1, #COLS do
            local shown = not m.hidden and (i < 4 or school ~= nil)
            r.marks[i]:SetShown(shown)
            r.marks[i]:SetTexture(vals[i] and READY or NOT_READY)
            r.nums[i]:SetText((shown and i == 2 and m.elixirs > 1) and tostring(m.elixirs) or "")
        end
        local c = m.verdict == "ready" and S.GOOD or (m.verdict == "no" and S.BAD or S.MUTED)
        r.verdict:SetText(L["V_" .. m.verdict:upper()])
        r.verdict:SetTextColor(c[1], c[2], c[3], 1)
    end)
    raid.list:SetAllPoints()
    raid.empty = S.Empty(card.body)
    return p
end

local function grouped()
    return (IsInGroup and IsInGroup()) and true or false
end

local function paintRaid()
    local fight = InCombatLockdown and InCombatLockdown()
    if not ns.raid or ns.raidStale then
        ns.raidStale = nil
        ns.RaidScan()
    end
    local data = ns.raid
    local in_group = grouped() and data ~= nil and data.total > 0
    for i, key in ipairs(FILTERS) do if key == (ns.raidFilter or "all") then raid.filter:Select(i, true) end end
    local t = raid.tiles.tiles
    t[1]:Set(data and (data.ready .. "/" .. data.total) or "-", S.GOOD)
    t[2]:Set(data and tostring(data.noFood) or "-", data and data.noFood > 0 and S.BAD or S.TEXT)
    t[3]:Set((data and data.school) and tostring(data.noProt) or "-", data and data.noProt > 0 and S.BAD or S.TEXT)
    t[4]:Set(data and tostring(data.hidden) or "-", S.MUTED)
    raid.list:SetData(in_group and ns.RaidRows(ns.raidFilter or "all") or {})
    raid.empty:SetShown(not in_group)
    if not in_group then raid.empty:Set(L.RAID_EMPTY, L.RAID_EMPTY_SUB) end
    for _, h in ipairs(raid.heads) do h:SetShown(in_group) end
    raid.heads[4]:SetShown(in_group and data.school ~= nil)
    raid.tell:SetEnabled(in_group and not fight)
    raid.me:SetEnabled(in_group and not fight)
    raid.check:SetEnabled(not fight)
    local status = fight and L.FOOT_COMBAT or raid.note or (in_group and L.RAID_STATUS:format(data.ready, data.total)) or ""
    raid.note = nil
    raid.status:SetText(status)
end

---- Library -----------------------------------------------------------------------------------

local function libraryPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    lib.page = p
    local labels = {}
    local typeIcons = {}
    for i, t in ipairs(ns.TYPES) do labels[i] = L["T_" .. t]; typeIcons[i] = ns.TYPE_ICON[t] end
    local part = math.floor((width - 4) / #labels)
    local function pickType(i) ns.libType = ns.TYPES[i]; ns.Refresh() end
    lib.types = S.Tabs(p, labels, part, pickType, 28, typeIcons)
    -- a language whose words do not fit beside an icon gets the words alone
    local tight = false
    for _, b in ipairs(lib.types.buttons) do
        if b.text and (b.text:GetStringWidth() or 0) > part - 36 then tight = true end
    end
    if tight then
        lib.types.frame:Hide()
        lib.types = S.Tabs(p, labels, part, pickType, 28)
    end
    ns.ClothTabs(lib.types)
    lib.types.frame:ClearAllPoints()
    lib.types.frame:SetPoint("TOPLEFT", 0, 0)
    lib.find = S.Edit(p, 220, 28)
    lib.find:SetPoint("TOPLEFT", 0, -(28 + S.GAP))
    S.Placeholder(lib.find, L.LIB_SEARCH)
    lib.find:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        ns.libFind = type(text) == "string" and text or ""
        if lib.list then ns.RefreshSoon() end
    end)
    lib.new = S.SwitchLabel(p, L.LIB_NEW, function() return ns.db.onlyNew end,
        function(v) ns.SetPref("onlyNew", v and true or false) end, 220)
    lib.new:SetPoint("LEFT", lib.find, "RIGHT", 14, 0)
    lib.count = S.Text(p, 12, S.MUTED)
    lib.count:SetPoint("TOPRIGHT", -2, -(28 + S.GAP + 7))
    lib.count:SetJustifyH("RIGHT")
    local card = S.Card(p)
    card:SetPoint("TOPLEFT", 0, -(28 + S.GAP + 28 + S.GAP))
    card:SetPoint("BOTTOMRIGHT")
    ns.BookPage(card, S.SURFACE, S.CARD_EDGE)
    lib.card = card
    lib.list = S.List(card.body, 38, function(r)
        r:EnableMouse(true)
        r.icon = S.IconBox(r, 26)
        r.icon:SetPoint("LEFT", 2, 0)
        r.level = S.Text(r, 12, S.FAINT)
        r.level:SetPoint("RIGHT", -6, 0)
        r.level:SetJustifyH("RIGHT")
        r.level:SetWordWrap(false)
        -- what it gives, on a line of its own under the name
        r.fx = S.Text(r, 12, S.MUTED)
        r.fx:SetPoint("BOTTOMLEFT", 36, 4)
        r.fx:SetPoint("RIGHT", r, "RIGHT", -96, 0)
        r.fx:SetJustifyH("LEFT")
        r.fx:SetWordWrap(false)
        r.name = S.Text(r, 13)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:SetScript("OnEnter", function(self) if self.item then itemTip(self, self.item) end end)
        r:SetScript("OnLeave", hideTip)
    end, function(r, it)
        r.name:ClearAllPoints()
        if it.head then
            r.item = nil
            r.icon:Hide()
            r.name:SetPoint("BOTTOMLEFT", 2, 5)
            r.name:SetPoint("RIGHT", -60, 0)
            r.name:SetText(tint(S.Upper(it.head), S.GOLD_DIM))
            r.fx:SetText("")
            r.level:SetText(tostring(it.n))
        else
            r.item = it.id
            r.icon:Show()
            r.icon:SetIcon(ns.ItemIcon(it.id))
            r.name:SetPoint("TOPLEFT", 36, -4)
            r.name:SetPoint("RIGHT", -96, 0)
            r.name:SetText(ns.ItemName(it.id) .. (it.it.new and tint("  " .. L.LIB_NEW, S.GOLD_DIM) or ""))
            r.fx:SetText(ns.Effect(it.it))
            r.level:SetText((it.it.level or 0) > 1 and L.LIB_LEVEL:format(it.it.level) or "")
        end
    end)
    lib.list.heightOf = function(it) return it.head and 28 or 38 end
    lib.list:SetAllPoints()
    lib.empty = S.Empty(card.body)
    return p
end

local function paintLibrary()
    local rows, _, total = ns.Library({ type = ns.libType or "all", new = ns.db.onlyNew, find = ns.libFind })
    for i, t in ipairs(ns.TYPES) do if t == (ns.libType or "all") then lib.types:Select(i, true) end end
    lib.new:SetChecked(ns.db.onlyNew and true or false)
    lib.rows = rows
    lib.list:SetData(rows)
    lib.count:SetText(L.LIB_COUNT:format(total))
    lib.empty:SetShown(total == 0)
    if total == 0 then lib.empty:Set(L.LIB_EMPTY, L.LIB_EMPTY_SUB) end
end

---- Settings ----------------------------------------------------------------------------------

-- The settings: two cards side by side. Left what the kit and the notices do; right the
-- button on the screen, with a small picture of how its list unfolds, drawn from the same
-- places the real list takes (ns.HudPlaces).
local PREVIEW_N, PREVIEW_H = 5, 230
local PREVIEW_LEFT = { 2520, false, 3480, 1740, 600 }     -- sample seconds left per icon

local function previewIcon(parent, size)
    local b = CreateFrame("Frame", nil, parent)
    S.HudIcon(b, size)
    b.time = S.Text(b, 12, S.TEXT, "OUTLINE")
    b.time:SetWordWrap(false)
    return b
end

local PREVIEW_AT = {
    RIGHT = { "LEFT", "RIGHT", 4, 0 }, LEFT = { "RIGHT", "LEFT", -4, 0 },
    TOP = { "BOTTOM", "TOP", 0, 2 }, BOTTOM = { "TOP", "BOTTOM", 0, -2 },
}
local function paintPreview()
    local pv = conf.preview
    if not (pv and ns.HudPlaces) then return end
    local box = ns.HUD_BOX
    local cells, around = ns.HudPlaces(PREVIEW_N, ns.HudLayout(), ns.HudDir(), "RIGHT")
    if not conf.pvMain then
        conf.pvHold = CreateFrame("Frame", nil, pv)
        conf.pvHold:SetSize(1, 1)
        conf.pvHold:SetPoint("CENTER")
        conf.pvMain = previewIcon(conf.pvHold, box.main)
        conf.pvMain:SetIcon("Interface\\AddOns\\Gulli-BuffAdvisor\\icon")
        conf.pvIcons = {}
    end
    local main, shown = conf.pvMain, conf.pvIcons
    main:ClearAllPoints()
    -- a long list is shown smaller, so the whole of it is in the picture
    local room = conf.pvRoom or 300
    conf.pvHold:SetScale(math.max(0.5, math.min(1, (PREVIEW_H - 16) / around.h, (room - 16) / around.w)))
    main:SetPoint("CENTER", conf.pvHold, "CENTER", -around.x, -around.y)
    for i, c in ipairs(cells) do
        local b = shown[i]
        if not b then
            b = previewIcon(conf.pvHold, box.size)
            b:SetIcon(ns.SLOT_ICON[ns.SLOTS[i]])
            shown[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("CENTER", main, "CENTER", c.x, c.y)
        local left = PREVIEW_LEFT[i]
        local m = left and math.floor(left / 60 + 0.5)
        b.time:SetText(m and (c.tiny and L.HUD_M or L.SPAN_M):format(m) or "")
        local at = PREVIEW_AT[c.cap]
        b.time:ClearAllPoints()
        b.time:SetPoint(at[1], b, at[2], at[3], at[4])
        b:SetState(left and (left <= 600 and "soon" or "ok") or "need")
        b:SetDone(left and left > 600 or false)
    end
end

local function settingsPage(body, width)
    local page = S.ScrollPage(body, width)
    conf.page = page
    local function sw(key)
        local up = key:upper()
        return { L["OPT_" .. up], L["TIP_" .. up], function() return ns.db[key] end,
                 function(v) ns.SetPref(key, v and true or false) end, icon = ns.OPT_ICON[key] }
    end
    local function pick(key, values, prefix, icon, valueIcon)
        return { L["OPT_" .. key:upper()], L["TIP_" .. key:upper()], function() return ns.db[key] end,
                 function(v) ns.SetPref(key, v); ns.Refresh() end, icon = icon, values = values,
                 text = function(v) return L[prefix .. tostring(v or ns.db[key] or values[1]):upper()] end,
                 valueIcon = valueIcon }
    end
    local values = {}
    for i, c in ipairs(ns.CONTEXTS) do values[i] = c end
    local half = math.floor((width - S.GAP) / 2)
    conf.soon = S.Stepper(page.inner, function() return ns.db.soonMin end,
        function(v) ns.SetPref("soonMin", v) end, 1, 0, 15, nil, 100)
    local left, lh, lgrid = S.CompactCard(page.inner, half, {
        { L.SEC_SET_KIT, {
            pick("context", values, "CTX_", ns.CTX_ICON.auto, function(v) return ns.CTX_ICON[v] end),
            sw("budget"),
            sw("needFlask"),
        } },
        { L.SEC_SET_NOTE, {
            sw("notify"),
            { L.OPT_SOON, L.TIP_SOON, icon = ns.OPT_ICON.soonMin, control = conf.soon },
            sw("tooltip"),
        } },
    }, 1)
    -- a ring goes all round the button: it has no side
    local dirRow = pick("hudDir", ns.HUD_DIRS, "DIR_", ns.OPT_ICON.hudDir)
    dirRow.when = function() return ns.HudLayout() ~= "ring" end
    local right, rh, rgrid = S.CompactCard(page.inner, half, {
        { L.SEC_SET_HUD, {
            pick("hudLayout", ns.HUD_LAYOUTS, "LAY_", ns.OPT_ICON.hudLayout),
            dirRow,
        } },
    }, 1)
    -- under the two cells: the picture, then where the button is switched on
    local inner = half - 2 * S.INSET
    local top = rh - 2 * S.INSET + 8
    local head = S.Text(right.body, 12, S.GOLD_DIM, nil, "bold")
    head:SetPoint("TOPLEFT", 0, -top)
    head:SetText(S.Upper(L.SET_PREVIEW))
    local pv = CreateFrame("Frame", nil, right.body)
    pv:SetSize(inner, PREVIEW_H)
    pv:SetPoint("TOPLEFT", 0, -(top + 20))
    S.Box(pv, S.INPUT, S.EDGE, S.R_MD)
    if pv.SetClipsChildren then pv:SetClipsChildren(true) end
    conf.preview, conf.pvRoom = pv, inner
    local note, nh = S.Paragraph(right.body, L.SET_HUD_NOTE, inner, 12)
    note:SetPoint("TOPLEFT", pv, "BOTTOMLEFT", 0, -8)
    conf.note = note
    local h = math.max(lh, rh + 8 + 20 + PREVIEW_H + 8 + math.max(nh or 0, 30) + 4)
    left:SetSize(half, lh)
    right:SetSize(half, h)
    left:SetPoint("TOPLEFT", 0, 0)
    right:SetPoint("TOPLEFT", half + S.GAP, 0)
    conf.card, conf.grid, conf.hudCard, conf.hudGrid = left, lgrid, right, rgrid
    page:SetContent(h)
    paintPreview()
    return page
end

local function paintSettings()
    if conf.soon and conf.soon.Refresh then conf.soon:Refresh() end
    for _, g in ipairs({ conf.grid, conf.hudGrid }) do
        if type(g) == "table" and g.Refresh then g:Refresh() end
    end
    paintPreview()
end

---- The window --------------------------------------------------------------------------------

builders[KIT], builders[RAID], builders[LIBRARY], builders[SETTINGS] = kitPage, raidPage, libraryPage, settingsPage
local painters = { paintKit, paintRaid, paintLibrary, paintSettings }
local TAB_LABELS

-- Where a page starts under the body's top: under the page tabs, and in the book, whose tabs
-- are bookmarks on the cover, right under the flourish.
local function pageTop() return ns.IsBook() and 10 or (30 + S.GAP) end
function ns.PageTop() return pageTop() end

local function placePage(p)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", 0, -pageTop())
    p:SetPoint("BOTTOMRIGHT")
end

-- A page is built when it first shows.
local function ensure(i)
    if pages[i] or not frame then return pages[i] end
    local p = builders[i](frame.body, frame.inner[1])
    placePage(p)
    pages[i] = p
    return p
end

local function dressBook()
    local on = ns.BookDress(frame)
    tabs.frame:SetShown(not on)
    if ns.pagesBook ~= on then
        ns.pagesBook = on
        for j = 1, SETTINGS do if pages[j] then placePage(pages[j]) end end
    end
    if on then ns.BookTabs(TAB_LABELS, current, function(i) tabs:Select(i) end) end
    return on
end

function ns.Shown() return frame ~= nil and frame:IsShown() end

function ns.RefreshWindow()
    if not ns.db or not ns.Shown() then return end
    dressBook()
    ensure(current)
    painters[current]()
end

local function build()
    frame = S.Window("GulliBuffAdvisorFrame", L.TITLE, S.WIDE_W, S.DOCK_H, { sub = "/gba" })
    local body = frame.body
    ns.BookScale(frame)
    ns.BookFont(frame.title, 20, true, 16, "title")
    TAB_LABELS = { L.TAB_KIT, L.TAB_RAID, L.TAB_LIBRARY, L.TAB_SETTINGS }
    local rule = ns.Flourish(body)
    rule:SetPoint("TOPLEFT", 0, 11)
    rule:SetPoint("TOPRIGHT", 0, 11)
    ns.BookOnly(rule)
    tabs = S.PageTabs(body, TAB_LABELS, nil, function(i)
        current = i
        ensure(i)
        for j = 1, SETTINGS do
            if pages[j] then pages[j]:SetShown(j == i) end
        end
        if S.pickMenu then S.pickMenu:Hide() end
        if i == RAID then ns.raidStale = true end
        ns.RefreshWindow()
    end, nil, { ns.SLOT_ICON.flask, S.TAB.group, S.TAB.list, S.TAB.settings })
    frame:HookScript("OnShow", function() ns.raidStale = true; ns.RefreshWindow() end)
    frame:HookScript("OnHide", function()
        if S.pickMenu then S.pickMenu:Hide() end
        if overlay and not (InCombatLockdown and InCombatLockdown()) then overlay:Hide() end
    end)
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

function ns.Toggle()
    if ns.paused then return end
    if S.ToggleWindow(ns.Window()) then ns.RefreshWindow() end
end

function ns.ShowPage(i)
    ns.Window()
    if builders[i] then tabs:Select(i) end
end

-- For the tests and the previews.
function ns.Parts() return kit, raid, lib, conf, tabs end
