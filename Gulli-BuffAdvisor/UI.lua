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
    elseif r.state == "off" then return L.ST_OFF, S.FAINT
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
            items[#items + 1] = { text = text, on = now ~= nil and now[1] == b[1], pick = function() ns.SetBoss(b[1]) end,
                                  icon = ns.BOSS_ANY_ICON, display = b[4] }
        end
    end
    items[1].icon = ns.BOSS_ANY_ICON
    return items
end
-- A boss's face, as Dungeon Journal draws it: the creature's portrait by its display id.
local function plain(tex) tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
local function face(tex, display)
    if not (tex and display and display > 0 and SetPortraitTextureFromCreatureDisplayID) then return false end
    local ok = pcall(SetPortraitTextureFromCreatureDisplayID, tex, display)
    if ok then tex:SetTexCoord(0, 1, 0, 1) end
    return ok
end
-- The boss list: the skin's menu, then each boss's face over its row's icon. The menu's rows are
-- shared with every other list, so their icons get their cut back when it hides.
local function bossMenu(owner)
    local items = bossItems()
    S.PickMenu(owner, items, 300)
    local m = S.pickMenu
    if not (m and m:IsShown() and m.owner == owner) then return end
    if not rawget(m, "gbaFaces") then
        rawset(m, "gbaFaces", true)
        m:HookScript("OnHide", function(self)
            for _, r in ipairs(self.rows) do if r.pic and r.pic.tex then plain(r.pic.tex) end end
        end)
    end
    for i, it in ipairs(items) do
        local r = m.rows[i]
        local tex = r and r.pic and r.pic.tex
        if tex then
            plain(tex)
            if it.display then face(tex, it.display) end
        end
    end
end

-- The slot the player chose; with none the right card is the overview of the whole kit.
local function selected(list)
    for _, r in ipairs(list) do if r.slot == ns.kitSlot then return r end end
    ns.kitSlot = nil
end

local function money(copper) return copper and S.MoneyText(copper, true) or tint(L.NO_PRICE, S.FAINT) end

-- The rows of the right card while no slot is chosen: what the kit gives, the stock for the
-- evening with what to buy, and the profile's own picks.
local SEC_ICON = {
    gives = "Interface\\Icons\\Spell_Holy_MagicalSentry", evening = "Interface\\Icons\\INV_Misc_Bag_10",
    why = "Interface\\Icons\\INV_Misc_Note_01", set = "Interface\\Icons\\Trade_Engineering",
    alts = "Interface\\Icons\\INV_Potion_97", source = "Interface\\Icons\\INV_Misc_Coin_02",
    craft = "Interface\\Icons\\Trade_Alchemy", profile = "Interface\\Icons\\INV_Misc_Book_09",
}
ns.SEC_ICON = SEC_ICON
local GAP_ROW = { gap = true }

function ns.OverviewRows(list, env, view)
    local rows = {}
    local gives = ns.KitStats(list, env)
    rows[#rows + 1] = { head = L.SEC_GIVES, pic = SEC_ICON.gives }
    for i, st in ipairs(gives.stats) do
        if i > 6 then break end
        rows[#rows + 1] = { kv = L["STAT_" .. st.stat] or st.stat, value = "+" .. tostring(math.floor(st.value + 0.5)),
                            pic = ns.STAT_ICON[st.stat] or ns.STAT_ICON_ANY }
    end
    if gives.hour > 0 then rows[#rows + 1] = { kv = L.GIVES_HOUR, value = money(gives.hour), pic = ns.OPT_ICON.budget } end
    rows[#rows + 1] = { note = L.GIVES_NOTE }
    if view then return rows end
    local stock, total = ns.Evening()
    rows[#rows + 1] = GAP_ROW
    rows[#rows + 1] = { hoursHead = L.SEC_EVENING, pic = SEC_ICON.evening }
    for _, row in ipairs(stock) do
        rows[#rows + 1] = { stock = row }
    end
    if total.buy > 0 then
        rows[#rows + 1] = { kv = L.EV_TOTAL:format(total.buy), value = total.cost > 0 and money(total.cost) or "" }
        if ns.CanList() then
            rows[#rows + 1] = { label = L.EV_LIST, act = L.BTN_LIST, run = function()
                local n = ns.EveningList()
                kit.note = n and (n > 0 and L.LIST_DONE:format(n) or L.LIST_NONE) or nil
                ns.Refresh()
            end }
        end
    else
        rows[#rows + 1] = { note = L.EV_ENOUGH, color = S.GOOD }
    end
    if env and env.budget then
        local over = total.cost > (env.budgetCopper or 0)
        rows[#rows + 1] = { kv = L.BUDGET_KV, pic = ns.OPT_ICON.budgetGold,
                            value = tint(L.BUDGET_OF:format(money(total.cost), money(env.budgetCopper or 0)), over and S.WARN or S.TEXT) }
    end
    if ns.CanRestock() and #stock > 0 then
        rows[#rows + 1] = { label = L.EV_RESTOCK, act = L.BTN_RESTOCK, run = function()
            local n = ns.EveningRestock()
            kit.note = n and L.RESTOCK_DONE:format(n) or nil
            ns.Refresh()
        end }
    end
    local ctx = ns.Context()
    if ns.ProfileEdited(ctx) then
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { head = L.SEC_PROFILE:format(L["CTX_" .. ctx:upper()]), pic = SEC_ICON.profile }
        rows[#rows + 1] = { label = L.PROFILE_EDITED:format(L["CTX_" .. ctx:upper()]), act = L.BTN_RESET,
                            run = function() ns.ResetProfile(ctx) end }
    end
    return rows
end

-- The rows of the right card for one slot, block by block: why (what it gives, stat by stat),
-- the slot's setting in the profile, the alternatives, where to get it.
function ns.DetailRows(r, env)
    local rows = {}
    if not r then return rows end
    local own = r.state ~= "view"
    rows[#rows + 1] = { head = L.SEC_WHY, pic = SEC_ICON.why }
    for _, fx in ipairs(ns.EffectRows(ns.Item(r.pick) or {})) do
        rows[#rows + 1] = { kv = fx.label, value = fx.value, pic = fx.stat and ns.STAT_ICON[fx.stat] or ns.STAT_ICON_ANY }
    end
    rows[#rows + 1] = { text = ns.WhyNote(r, env) }
    if own then
        local slot = r.slot
        local ctx = ns.Context()
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { head = L.SEC_PROFILE:format(L["CTX_" .. ctx:upper()]), pic = SEC_ICON.set, setting = true }
        rows[#rows + 1] = { label = L.SLOT_USE, pic = ns.SLOT_ICON[slot], setting = true,
                            switch = { function() return not ns.Profile().off[slot] end,
                                       function(v) ns.SetSlotOff(slot, not v) end } }
        local st = ns.Stock(slot)
        if st then
            rows[#rows + 1] = { kv = L.STOCK_KV:format(ns.Hours()), value = L.EV_HAVE:format(st.have, st.need),
                                pic = SEC_ICON.evening, setting = true }
        end
    end
    rows[#rows + 1] = GAP_ROW
    rows[#rows + 1] = { head = L.SEC_ALTS, pic = SEC_ICON.alts }
    for i, c in ipairs(r.list) do
        if i > 6 then break end
        rows[#rows + 1] = { alt = c, chosen = c.id == r.pick, count = ns.ItemCount(c.id), info = ns.AltInfo(r, c),
                            slot = own and r.slot or nil, pinned = r.pinned and c.id == r.pick or false }
    end
    if own then rows[#rows + 1] = { hint = L.PIN_HINT } end
    rows[#rows + 1] = GAP_ROW
    rows[#rows + 1] = { head = L.SEC_SOURCE, pic = SEC_ICON.source }
    local src = ns.Source(r.pick)
    if src.auction then rows[#rows + 1] = { kv = L.SRC_AUCTION, value = S.MoneyText(src.auction, true),
                                            pic = "Interface\\Minimap\\Tracking\\Auctioneer" } end
    if not src.auction and not src.recipe then rows[#rows + 1] = { note = L.SRC_NONE } end
    if src.recipe then
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { head = L.SRC_CRAFT:format(src.recipe.prof or "?"), pic = SEC_ICON.craft,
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
    return rows
end
-- A wrapped line is as high as its words need (about 56 letters a line), never a fixed gap.
local function lines(text, per)
    local _, n = tostring(text or ""):gsub("[^\128-\191]", "")
    return math.max(1, math.ceil(n / per))
end
local function detailHeight(item)
    if item.gap then return 8 end
    if item.hoursHead then return 34 end
    if item.head then return 28 end
    if item.text then return 12 + 15 * lines(item.text, 56) end
    if item.hint then return 8 + 15 * lines(item.hint, 60) end
    if item.alt then return 38 end
    if item.label then return 30 end
    if item.stock then return 26 end
    if item.note then return 22 end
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
    kit.boss:SetScript("OnClick", function(self) bossMenu(self) end)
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
    kit.status = S.Text(p, 12, S.MUTED)
    kit.status:SetPoint("BOTTOMLEFT", 2, 8)
    kit.status:SetPoint("RIGHT", kit.use, "LEFT", -10, 0)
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
        r.name:SetPoint("RIGHT", -62, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        -- how far the stock goes for the evening
        r.stock = S.Progress(r, 6)
        r.stock:SetWidth(50)
        r.stock:SetPoint("BOTTOMRIGHT", -6, 8)
        r:SetScript("OnMouseUp", function()
            if not r.entry then return end
            -- a second click on the chosen slot goes back to the overview
            ns.kitSlot = ns.kitSlot ~= r.entry.slot and r.entry.slot or nil
            ns.Refresh()
        end)
    end, function(r, e)
        r.entry = e
        local id = e.use or e.pick
        local on = e.slot == ns.kitSlot
        r.pick:SetShown(on)
        S.Fill(r, on and S.RAISED or S.CLEAR)
        r.icon:SetIcon(ns.ItemIcon(id))
        local dim = e.state == "none" or e.state == "idle" or e.state == "off"
        r.icon:SetAlpha(dim and 0.5 or 1)
        r.count:SetText((e.count or 0) > 0 and tostring(e.count) or "")
        r.slot:SetText(L["SLOT_" .. e.slot] .. (e.pinned and tint("  " .. L.PIN_MARK, S.GOLD) or ""))
        r.name:SetText(e.state == "off" and tint(ns.ItemName(id), S.FAINT) or ns.ItemName(id))
        local st = e.state ~= "view" and e.state ~= "off" and ns.Stock(e.slot) or nil
        r.stock:SetShown(st ~= nil)
        -- the name takes the bar's room when the slot has no stock to show
        r.name:SetPoint("RIGHT", st and -62 or -6, 0)
        -- a long name wins over the bar: the stock is in the card and the overview too
        if st and (r.name:GetStringWidth() or 0) > r:GetWidth() - 46 - 62 and r:GetWidth() > 0 then
            st = nil
            r.stock:Hide()
            r.name:SetPoint("RIGHT", -6, 0)
        end
        if st then
            local share = st.need > 0 and st.have / st.need or 1
            r.stock:Set(share, share >= 1 and S.GOOD or (st.have > 0 and S.WARN or S.BAD))
        end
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
    -- the way back from a slot to the overview
    kit.back = S.Return(S.FitButton(right, "« " .. L.BTN_OVERVIEW, 24, 90))
    kit.back:SetPoint("TOPRIGHT", -S.INSET, -6)
    kit.back:SetScript("OnClick", function() ns.kitSlot = nil; ns.Refresh() end)
    right.title:SetPoint("RIGHT", kit.back, "LEFT", -8, 0)
    -- the evening's hours: one stepper, set into the head of the stock while it shows
    kit.hours = S.Stepper(right.body, function() return ns.Hours() end,
        function(v) ns.SetPref("evening", v) end, 1, ns.EVENING_MIN, ns.EVENING_MAX,
        function(v) return L.SPAN_H:format(v) end, 110)
    kit.hours:Hide()
    kit.detail = S.List(right.body, 24, function(r)
        r:EnableMouse(true)
        -- a block: a band for its head, a veil behind its rows
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.icon = S.IconBox(r, 20)
        r.icon:SetPoint("LEFT", 8, 0)
        r.right = S.Text(r, 12, S.MUTED)
        r.right:SetPoint("RIGHT", -8, 0)
        r.right:SetJustifyH("RIGHT")
        r.right:SetWordWrap(false)
        r.text = S.Text(r, 12)
        r.text:SetJustifyH("LEFT")
        r.pick = r:CreateTexture(nil, "ARTWORK")
        r.pick:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        r.pick:SetPoint("TOPLEFT", 1, -5)
        r.pick:SetPoint("BOTTOMLEFT", 1, 5)
        r.pick:SetWidth(3)
        -- how strong a candidate is beside the slot's best
        r.bar = S.Progress(r, 6)
        r.bar:SetWidth(70)
        r.bar:SetPoint("BOTTOMRIGHT", -8, 4)
        r.act = S.Button(r, 110, 24)
        r.act:SetPoint("RIGHT", -6, 0)
        r.act:SetScript("OnClick", function() if r.data and r.data.run then r.data.run() end end)
        r.sw = S.MiniSwitch(r)
        r.sw:SetPoint("RIGHT", -6, 0)
        r.sw:SetScript("OnClick", function(self)
            local d = r.data and r.data.switch
            if d then d[2](not d[1]()) end
        end)
        r:SetScript("OnEnter", function(self) if self.item then itemTip(self, self.item) end end)
        r:SetScript("OnLeave", hideTip)
        r:SetScript("OnMouseUp", function(self)
            local d = self.data
            if not (d and d.alt and d.slot) then return end
            -- the player's own pick of the profile; a click on it gives the choice back
            ns.PinItem(d.slot, not d.pinned and d.alt.id or nil)
        end)
    end, function(r, it)
        local id
        r.data = it
        r.text:ClearAllPoints()
        r.text:SetWordWrap(it.text ~= nil or it.hint ~= nil)
        local head = it.head or it.hoursHead
        r.line:SetShown(head == nil and it.text == nil and it.hint == nil and not it.gap)
        r.bg:SetShown(not it.gap)
        -- a setting's block is warm, so it reads as something to switch
        if it.setting then r.bg:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], head and 0.16 or 0.07)
        else r.bg:SetColorTexture(1, 1, 1, head and 0.09 or 0.035) end
        r.right:SetText("")
        r.right:ClearAllPoints()
        r.right:SetPoint("RIGHT", -8, 0)
        r.pick:SetShown(it.alt ~= nil and it.chosen == true)
        r.bar:SetShown(it.alt ~= nil)
        r.act:SetShown(it.act ~= nil)
        r.sw:SetShown(it.switch ~= nil)
        if it.hoursHead then
            kit.hours:SetParent(r)
            kit.hours:ClearAllPoints()
            kit.hours:SetPoint("RIGHT", -4, 0)
            kit.hours:Show()
            kit.hours:Refresh()
            kit.hoursRow = r
        elseif kit.hoursRow == r then
            kit.hoursRow = nil
            kit.hours:Hide()
        end
        if it.gap then
            r.text:SetText("")
        elseif head then
            r.text:SetPoint("LEFT", it.pic and 36 or 8, 0)
            if it.hoursHead then r.text:SetPoint("RIGHT", -124, 0) else r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0) end
            r.text:SetWordWrap(false)
            r.text:SetText(tint(S.Upper(head), it.setting and S.GOLD or S.GOLD_DIM))
            r.right:SetText(it.value or "")
        elseif it.hint then
            r.text:SetPoint("TOPLEFT", 8, -4)
            r.text:SetPoint("BOTTOMRIGHT", -8, 2)
            r.text:SetText(tint(it.hint, S.FAINT))
        elseif it.label then
            r.text:SetPoint("LEFT", it.pic and 36 or 8, 0)
            r.text:SetPoint("RIGHT", -(it.act and 118 or 46), 0)
            r.text:SetText(it.label)
            if it.act then r.act:SetText(it.act) end
            if it.switch then r.sw:SetChecked(it.switch[1]()) end
        elseif it.stock then
            local st = it.stock
            id = st.id
            r.text:SetPoint("LEFT", 36, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(ns.ItemName(id))
            local parts = { tint(L.EV_HAVE:format(st.have, st.need), st.buy > 0 and S.TEXT or S.GOOD) }
            if st.buy > 0 then
                parts[#parts + 1] = tint(L.EV_BUY:format(st.buy), S.WARN)
                if st.cost then parts[#parts + 1] = S.MoneyText(st.cost, true) end
            end
            r.right:SetText(table.concat(parts, ", "))
        elseif it.text then
            r.text:SetPoint("TOPLEFT", 8, -5)
            r.text:SetPoint("BOTTOMRIGHT", -8, 5)
            r.text:SetText(tint(it.text, S.MUTED))
        elseif it.alt then
            id = it.alt.id
            -- the name over what it gives
            r.text:SetPoint("LEFT", 36, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetWordWrap(true)
            r.text:SetText(ns.ItemName(id) .. "\n" .. tint(ns.Effect(it.alt.it), S.FAINT))
            local parts = {}
            if it.pinned then parts[#parts + 1] = tint(L.PIN_MARK, S.GOLD)
            elseif it.chosen then parts[#parts + 1] = tint(L.ALT_PICK, S.GOLD) end
            if (it.count or 0) > 0 then parts[#parts + 1] = L.ALT_BAGS:format(it.count) end
            local info = it.info or {}
            if info.hour then parts[#parts + 1] = L.ALT_HOUR:format(S.MoneyText(info.hour, true))
            elseif info.price then parts[#parts + 1] = S.MoneyText(info.price, true) end
            r.right:ClearAllPoints()
            r.right:SetPoint("TOPRIGHT", -8, -5)
            r.right:SetText(table.concat(parts, ", "))
            r.bar:Set(info.share or 0, it.chosen and S.GOLD or nil)
        elseif it.kv then
            r.text:SetPoint("LEFT", it.pic and 36 or 8, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(it.kv)
            r.right:SetText(it.value or "")
        elseif it.reagent then
            local g = it.reagent
            id = g.id
            r.text:SetPoint("LEFT", 36, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(g.n .. " x " .. ns.ItemName(g.id))
            local parts = {}
            if (g.have or 0) > 0 then parts[#parts + 1] = L.SRC_HAVE:format(g.have) end
            parts[#parts + 1] = g.price and S.MoneyText(g.price * g.n, true) or tint(L.NO_PRICE, S.FAINT)
            r.right:SetText(table.concat(parts, ", "))
        else
            r.text:SetPoint("LEFT", 8, 0)
            r.text:SetPoint("RIGHT", -8, 0)
            r.text:SetText(tint(it.note or "", it.color or S.MUTED))
        end
        r.item = id
        r.icon:SetShown(id ~= nil or it.pic ~= nil)
        if id then r.icon:SetIcon(ns.ItemIcon(id)) elseif it.pic then r.icon:SetIcon(it.pic) end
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
    S.SetButtonIcon(kit.boss, ns.BOSS_ANY_ICON, 16)
    plain(kit.boss.btnIcon)
    if boss then face(kit.boss.btnIcon, boss[4]) end
    local on, of, missing, cost = ns.KitTotals()
    kit.left:SetTitle(L.SEC_KIT .. " - " .. L["CTX_" .. ns.Context():upper()],
        view and ns.ClassName(view.class) or L.KIT_HINT:format(on, of))
    kit.rows = list
    kit.list:SetData(list)
    local r = selected(list)
    kit.back:SetShown(r ~= nil)
    kit.right:SetTitle(r and L["SLOT_" .. r.slot] or L.BTN_OVERVIEW, "")
    kit.detailRows = r and ns.DetailRows(r, env) or ns.OverviewRows(list, env, view ~= nil)
    kit.hoursRow = nil
    kit.hours:Hide()
    kit.detail:SetData(kit.detailRows)
    kit.empty:SetShown(false)
    -- the strip
    local nxt = not view and ns.Next() or nil
    local fight = InCombatLockdown and InCombatLockdown()
    kit.use:SetText(nxt and L.BTN_USE:format(ns.ItemName(nxt.use)) or L.BTN_USE_NONE)
    -- as wide as its item's name asks for (a plain button: the secure one only lies over it)
    kit.use:SetWidth(math.max(220, math.min(380, math.floor((tonumber(kit.use.text:GetStringWidth()) or 0) + 32))))
    kit.use:SetEnabled(nxt ~= nil and not fight)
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
local MEMBER_H, PIP = 22, 14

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
    -- one line to the chosen player of what they lack
    raid.whisper = S.FitButton(p, L.BTN_WHISPER, 28, 110)
    raid.whisper:SetPoint("TOPRIGHT", 0, -(58 + S.GAP))
    raid.whisper:SetScript("OnClick", function()
        local r = ns.RaidPicked()
        local text, why = ns.Whisper(r)
        if text then raid.note = L.WHISPER_SENT:format(r.name)
        else raid.note = why == "wait" and L.POST_WAIT or (why == "combat" and L.POST_COMBAT or L.WHISPER_TIP) end
        ns.Refresh()
    end)
    raid.whisper:SetScript("OnEnter", function(self) textTip(self, L.BTN_WHISPER, L.WHISPER_TIP) end)
    raid.whisper:SetScript("OnLeave", hideTip)
    raid.flask = S.SwitchLabel(p, L.OPT_NEEDFLASK, function() return ns.db.needFlask end,
        function(v) ns.raidStale = true; ns.SetPref("needFlask", v and true or false) end, 220)
    raid.flask:SetPoint("LEFT", raid.filter.frame, "RIGHT", 14, 0)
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
    -- the groups
    local card = S.Card(p)
    card:SetPoint("TOPLEFT", 0, -(58 + S.GAP + 28 + S.GAP))
    card:SetPoint("BOTTOMRIGHT", 0, STRIP + S.GAP)
    ns.BookPage(card, S.SURFACE, S.CARD_EDGE)
    raid.card = card
    raid.cardW = width - 2 * S.INSET
    raid.legend = S.Text(card.body, 12, S.FAINT)
    raid.legend:SetPoint("BOTTOMLEFT", 2, 0)
    raid.legend:SetPoint("BOTTOMRIGHT", -2, 0)
    raid.legend:SetJustifyH("LEFT")
    raid.legend:SetWordWrap(false)
    raid.legend:SetText(L.RAID_LEGEND)
    raid.groups = {}
    raid.empty = S.Empty(card.body)
    return p
end

-- One member's row of a group card: class icon, name, five small icons.
local function memberRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(MEMBER_H)
    r.pickBg = r:CreateTexture(nil, "BACKGROUND")
    r.pickBg:SetAllPoints()
    r.pickBg:SetColorTexture(S.FILL[1], S.FILL[2], S.FILL[3], 0.34)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(16, 16)
    r.class:SetPoint("LEFT", 3, 0)
    r.class:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.pips, r.cross = {}, {}
    for i = #ns.PIPS, 1, -1 do
        local t = r:CreateTexture(nil, "ARTWORK")
        t:SetSize(PIP, PIP)
        t:SetPoint("RIGHT", -(3 + (#ns.PIPS - i) * (PIP + 3)), 0)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.pips[i] = t
        local x = r:CreateTexture(nil, "OVERLAY")
        x:SetSize(PIP - 2, PIP - 2)
        x:SetPoint("CENTER", t, "CENTER", 0, 0)
        x:SetTexture(NOT_READY)
        r.cross[i] = x
    end
    r.word = S.Text(r, 12, S.MUTED)
    r.word:SetPoint("RIGHT", -4, 0)
    r.word:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", 23, 0)
    r.name:SetPoint("RIGHT", r.pips[1], "LEFT", -5, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
        local m = raid.member[self]
        if not m then return end
        ns.raidPick = (ns.raidPick ~= m.name) and m.name or nil
        ns.Refresh()
    end)
    r:SetScript("OnEnter", function(self)
        local m = raid.member[self]
        if not m then return end
        local data = ns.raid
        local line = ns.WhisperLine(m, data and data.school, ns.db.needFlask)
        textTip(self, m.name, m.hidden and L.V_HIDDEN or (line or L.V_READY))
    end)
    r:SetScript("OnLeave", hideTip)
    return r
end

local function groupCard(i)
    local g = raid.groups[i]
    if g then return g end
    g = CreateFrame("Frame", nil, raid.card.body)
    S.Box(g, S.RAISED, S.CARD_EDGE, S.R_LG)
    g.title = S.Text(g, 12, S.GOLD_DIM, nil, "bold")
    g.title:SetPoint("TOPLEFT", 8, -6)
    g.title:SetPoint("RIGHT", -44, 0)
    g.title:SetJustifyH("LEFT")
    g.title:SetWordWrap(false)
    g.count = S.Text(g, 12, S.MUTED)
    g.count:SetPoint("TOPRIGHT", -8, -6)
    g.rows = {}
    for k = 1, 5 do
        local r = memberRow(g)
        r:SetPoint("TOPLEFT", 4, -(24 + (k - 1) * MEMBER_H))
        r:SetPoint("RIGHT", -4, 0)
        g.rows[k] = r
    end
    raid.groups[i] = g
    return g
end

local function paintMember(r, m, school)
    raid.member[r] = m
    r:SetShown(m ~= nil)
    if not m then return end
    r.pickBg:SetShown(ns.raidPick == m.name)
    r.class:SetTexture(m.class and ns.ClassIcon(m.class) or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.name:SetText("|cff" .. classHex(m.class) .. m.name .. "|r")
    local pips = ns.MemberPips(m, school, ns.db.needFlask)
    r.word:SetText(pips and "" or L.V_HIDDEN)
    for i, slot in ipairs(ns.PIPS) do
        local st = pips and pips[i]
        local t, x = r.pips[i], r.cross[i]
        t:SetShown(st ~= nil)
        x:SetShown(st == "no")
        if st then
            t:SetTexture(ns.SLOT_ICON[slot])
            t:SetDesaturated(st ~= "on")
            t:SetAlpha(st == "on" and 1 or (st == "no" and 0.55 or 0.22))
        end
    end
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
    -- the group cards: four in a row, two while the group is small
    local groups = in_group and ns.RaidGroups(ns.raidFilter or "all") or {}
    raid.shown = groups
    raid.member = {}
    local cols = #groups <= 2 and 2 or 4
    local gap = 8
    local w = math.floor((raid.cardW - (cols - 1) * gap) / cols)
    local h = 24 + 5 * MEMBER_H + 6
    for i = 1, math.max(#groups, #raid.groups) do
        local g = groups[i] and groupCard(i) or raid.groups[i]
        if g then
            g:SetShown(groups[i] ~= nil)
            if groups[i] then
                local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
                g:ClearAllPoints()
                g:SetSize(w, h)
                g:SetPoint("TOPLEFT", col * (w + gap), -(row * (h + gap)))
                g.title:SetText(S.Upper(L.GROUP_N:format(groups[i].group)))
                g.count:SetText(groups[i].ready .. "/" .. #groups[i].rows)
                for k = 1, 5 do paintMember(g.rows[k], groups[i].rows[k], data.school) end
            end
        end
    end
    raid.legend:SetShown(in_group)
    raid.empty:SetShown(not in_group or #groups == 0)
    if not in_group then raid.empty:Set(L.RAID_EMPTY, L.RAID_EMPTY_SUB)
    elseif #groups == 0 then raid.empty:Set(L.V_READY, "") end
    local pick = ns.RaidPicked()
    if not pick then ns.raidPick = nil end
    local can = pick and not pick.me and ns.WhisperLine(pick, data and data.school, ns.db.needFlask) ~= nil
    raid.whisper:SetText(pick and L.BTN_WHISPER_TO:format(pick.name) or L.BTN_WHISPER)
    raid.whisper:SetWidth(math.max(110, math.floor((raid.whisper.text:GetStringWidth() or 0) + 28)))
    raid.whisper:SetEnabled(can and not fight or false)
    raid.tell:SetEnabled(in_group and not fight)
    raid.me:SetEnabled(in_group and not fight)
    raid.check:SetEnabled(not fight)
    local status = fight and L.FOOT_COMBAT or raid.note or (in_group and L.RAID_STATUS:format(data.ready, data.total)) or ""
    raid.note = nil
    raid.status:SetText(status)
end

---- Library -----------------------------------------------------------------------------------

local LIB_ROW, LIB_COLS, LIB_VIEW_H = 22, 3, 400
local CMP_LABEL, CMP_ROW = 150, 20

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
        if lib.view then lib.off = 0; ns.RefreshSoon() end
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
    -- The blocks stand in three columns on one sheet behind a clipping window; only the cells
    -- in sight have frames (lib.cells), so 300 items cost a few dozen rows.
    lib.cardW = width - 2 * S.INSET
    lib.off = 0
    lib.cells = {}
    lib.view = CreateFrame("Frame", nil, card.body)
    lib.view:SetPoint("TOPLEFT")
    lib.view:SetPoint("BOTTOMRIGHT")
    lib.view:SetClipsChildren(true)
    lib.view:EnableMouseWheel(true)
    lib.view:SetScript("OnMouseWheel", function(_, delta) ns.LibScroll(-delta * 3 * LIB_ROW) end)
    lib.sheet = CreateFrame("Frame", nil, lib.view)
    lib.sheet:SetPoint("TOPLEFT")
    lib.sheet:SetSize(lib.cardW, 10)
    -- the comparison, at the card's bottom while an item is picked
    local c = CreateFrame("Frame", nil, card.body)
    c:SetPoint("BOTTOMLEFT")
    c:SetPoint("BOTTOMRIGHT")
    S.Box(c, S.RAISED, S.CARD_EDGE, S.R_LG)
    c:Hide()
    lib.cmp = c
    c.close = S.FitButton(c, L.BTN_CLOSE, 24, 80)
    c.close:SetPoint("TOPRIGHT", -6, -5)
    c.close:SetScript("OnClick", function() ns.libPick = nil; ns.Refresh() end)
    c.title = S.Text(c, 12, S.GOLD_DIM, nil, "bold")
    c.title:SetPoint("TOPLEFT", 10, -10)
    c.title:SetWidth(CMP_LABEL - 10)
    c.title:SetJustifyH("LEFT")
    c.title:SetWordWrap(false)
    local colW = math.floor((lib.cardW - CMP_LABEL - 100) / 2)
    c.heads = {}
    for i = 1, 2 do
        local h = S.Text(c, 13)
        h:SetPoint("TOPLEFT", CMP_LABEL + (i - 1) * colW, -10)
        h:SetWidth(colW - 10)
        h:SetJustifyH("LEFT")
        h:SetWordWrap(false)
        c.heads[i] = h
    end
    c.hint = S.Text(c, 12, S.MUTED)
    c.hint:SetPoint("TOPLEFT", CMP_LABEL + colW, -10)
    c.hint:SetWidth(colW + 90)
    c.hint:SetJustifyH("LEFT")
    c.hint:SetWordWrap(false)
    c.rows = {}
    for k = 1, 6 do
        local y = -(10 + 22 + (k - 1) * CMP_ROW)
        local row = { label = S.Text(c, 12, S.MUTED), vals = {} }
        row.label:SetPoint("TOPLEFT", 10, y)
        row.label:SetWidth(CMP_LABEL - 14)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        for i = 1, 2 do
            local v = S.Text(c, 12)
            v:SetPoint("TOPLEFT", CMP_LABEL + (i - 1) * colW, y)
            v:SetWidth(colW - 10)
            v:SetJustifyH("LEFT")
            v:SetWordWrap(false)
            row.vals[i] = v
        end
        c.rows[k] = row
    end
    c.verdict = S.Text(c, 12)
    c.verdict:SetPoint("BOTTOMLEFT", 10, 8)
    c.verdict:SetPoint("RIGHT", -10, 0)
    c.verdict:SetJustifyH("LEFT")
    c.verdict:SetWordWrap(false)
    lib.empty = S.Empty(card.body)
    return p
end

-- A click picks an item to compare: one, then a second; a third starts anew, a click on a
-- picked one lets it go.
function ns.LibClick(id)
    local pick = type(ns.libPick) == "table" and ns.libPick or {}
    if pick[1] == id then pick = { pick[2] }
    elseif pick[2] == id then pick = { pick[1] }
    elseif #pick < 2 then pick[#pick + 1] = id
    else pick = { id } end
    ns.libPick = #pick > 0 and pick or nil
    ns.Refresh()
end

-- The picture of a Library block (its effect) and what one of its items gives of it.
function ns.LibIcon(key)
    return ns.STAT_ICON[key] or ns.SLOT_ICON[key] or ns.TYPE_ICON[key] or ns.STAT_ICON_ANY
end
function ns.LibValue(it, key)
    local v = type(it) == "table" and type(it.stats) == "table" and tonumber(it.stats[key]) or nil
    if not v then return nil end
    return tint("+" .. v .. ((key == "CRIT" or key == "HIT") and "%" or ""), S.MUTED)
end

local function libCell(i)
    local r = lib.cells[i]
    if r then return r end
    r = CreateFrame("Button", nil, lib.sheet)
    r:SetHeight(LIB_ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND", nil, -1)
    r.bg:SetPoint("TOPLEFT")
    r.bg:SetPoint("BOTTOMRIGHT", 0, 1)
    r.pickBg = r:CreateTexture(nil, "BACKGROUND")
    r.pickBg:SetAllPoints(r.bg)
    r.pickBg:SetColorTexture(S.FILL[1], S.FILL[2], S.FILL[3], 0.34)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.right = S.Text(r, 12, S.MUTED)
    r.right:SetPoint("RIGHT", -6, 0)
    r.right:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
        local d = lib.cellData[self]
        if d and d.id then ns.LibClick(d.id) end
    end)
    r:SetScript("OnEnter", function(self)
        local d = lib.cellData[self]
        if d and d.id then
            itemTip(self, d.id, ns.Effect(d.it) .. (d.it.new and ("\n* " .. L.LIB_NEW) or "") .. ((d.have or 0) > 0 and ("\n" .. S.Cap(L.ALT_BAGS:format(d.have))) or ""))
        end
    end)
    r:SetScript("OnLeave", hideTip)
    lib.cells[i] = r
    return r
end

local function cmpValue(key, v)
    if v == nil then return tint("-", S.FAINT) end
    if key == "dur" then return (tonumber(v) or 0) > 0 and ns.Span(v) or tint("-", S.FAINT) end
    if key == "price" or key == "hour" then return S.MoneyText(v, true) end
    return tostring(v)
end

local function paintCompare()
    local c = lib.cmp
    local pick = type(ns.libPick) == "table" and ns.libPick or {}
    local cmp = #pick == 2 and ns.Compare(pick[1], pick[2]) or nil
    local h = #pick == 0 and 0 or (cmp and (10 + 22 + 6 * CMP_ROW + 26) or 38)
    c:SetShown(h > 0)
    c:SetHeight(math.max(h, 1))
    lib.view:ClearAllPoints()
    lib.view:SetPoint("TOPLEFT")
    lib.view:SetPoint("BOTTOMRIGHT", 0, h > 0 and (h + 6) or 0)
    lib.cmpH = h > 0 and (h + 6) or 0
    if h == 0 then return end
    c.title:SetText(S.Upper(L.CMP_TITLE))
    for i = 1, 2 do
        local id = pick[i]
        c.heads[i]:SetShown(id ~= nil)
        if id then c.heads[i]:SetText(S.IconTag(ns.ItemIcon(id), 14) .. " " .. ns.ItemName(id)) end
    end
    c.hint:SetShown(cmp == nil)
    c.hint:SetText(L.CMP_PICK)
    c.verdict:SetShown(cmp ~= nil)
    for k, row in ipairs(c.rows) do
        local d = cmp and cmp.rows[k]
        row.label:SetShown(d ~= nil)
        for i = 1, 2 do row.vals[i]:SetShown(d ~= nil) end
        if d then
            row.label:SetText(L["CMP_" .. d.key])
            for i, side in ipairs({ "a", "b" }) do
                local text = cmpValue(d.key, d[side])
                if d.win == side then text = S.IconTag(READY, 12) .. " " .. tint(text, S.GOOD) end
                row.vals[i]:SetText(text)
            end
        end
    end
    if cmp then
        local col = cmp.clash and S.WARN or S.GOOD
        c.verdict:SetText(cmp.clash and L.CMP_CLASH or L.CMP_STACK)
        c.verdict:SetTextColor(col[1], col[2], col[3], 1)
    end
end

-- Draws the cells in sight; the layout (lib.rows) is kept from the last paint.
local function drawLibrary()
    local viewH = lib.viewH - (lib.cmpH or 0)
    local max = math.max(0, (lib.tall or 0) - viewH)
    lib.off = math.max(0, math.min(lib.off or 0, max))
    lib.sheet:ClearAllPoints()
    lib.sheet:SetPoint("TOPLEFT", 0, lib.off)
    lib.cellData = {}
    local picked = {}
    for _, id in ipairs(type(ns.libPick) == "table" and ns.libPick or {}) do picked[id] = true end
    local n = 0
    for _, d in ipairs(lib.rows or {}) do
        if d.y + LIB_ROW > lib.off and d.y < lib.off + viewH then
            n = n + 1
            local r = libCell(n)
            lib.cellData[r] = d
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", d.x, -d.y)
            r:SetWidth(lib.colW)
            r:Show()
            r.name:ClearAllPoints()
            r.icon:Show()
            r.name:SetPoint("LEFT", 28, 0)
            r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            if d.head then
                -- the block's head: a band with the effect's picture
                r.bg:SetColorTexture(1, 1, 1, 0.10)
                r.icon:SetTexture(ns.LibIcon(d.key))
                r.pickBg:Hide()
                r.name:SetText(tint(S.Upper(d.head), S.GOLD))
                r.right:SetText(tint(tostring(d.n), S.FAINT))
            else
                r.bg:SetColorTexture(1, 1, 1, 0.035)
                r.icon:SetTexture(ns.ItemIcon(d.id))
                r.pickBg:SetShown(picked[d.id] == true)
                r.name:SetText(ns.ItemName(d.id) .. (d.it.new and tint(" *", S.GOLD) or ""))
                local value = ns.LibValue(d.it, d.key)
                local have = (d.have or 0) > 0 and tint("x" .. d.have, S.GOOD) or nil
                r.right:SetText(have and value and (value .. "  " .. have) or have or value or "")
            end
        end
    end
    for i = n + 1, #lib.cells do lib.cells[i]:Hide() end
end
function ns.LibScroll(by)
    if not lib.view then return end
    lib.off = (lib.off or 0) + by
    drawLibrary()
end

local function paintLibrary()
    local blocks, _, total = ns.LibraryBlocks({ type = ns.libType or "all", new = ns.db.onlyNew, find = ns.libFind })
    for i, t in ipairs(ns.TYPES) do if t == (ns.libType or "all") then lib.types:Select(i, true) end end
    lib.new:SetChecked(ns.db.onlyNew and true or false)
    local gap = 14
    lib.colW = math.floor((lib.cardW - (LIB_COLS - 1) * gap) / LIB_COLS)
    local placed, tall = ns.LibraryColumns(blocks, LIB_COLS, 0.5)
    local rows = {}
    for _, pl in ipairs(placed) do
        local x, y = (pl.col - 1) * (lib.colW + gap), pl.top * LIB_ROW
        rows[#rows + 1] = { head = pl.block.title, key = pl.block.key, n = #pl.block.rows, x = x, y = y }
        for k, it in ipairs(pl.block.rows) do
            rows[#rows + 1] = { id = it.id, it = it.it, have = it.have, key = pl.block.key, x = x, y = y + k * LIB_ROW }
        end
    end
    lib.rows, lib.tall = rows, tall * LIB_ROW
    local h = lib.card.body:GetHeight()
    lib.viewH = (type(h) == "number" and h > 50) and h or LIB_VIEW_H
    lib.sheet:SetHeight(math.max(lib.tall, 10))
    paintCompare()
    drawLibrary()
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
    conf.evening = S.Stepper(page.inner, function() return ns.Hours() end,
        function(v) ns.SetPref("evening", v) end, 1, ns.EVENING_MIN, ns.EVENING_MAX,
        function(v) return L.SPAN_H:format(v) end, 110)
    conf.prot = S.Stepper(page.inner, function() return ns.db.protBoss end,
        function(v) ns.SetPref("protBoss", v) end, 1, 0, ns.PROT_MAX, nil, 100)
    conf.budget = S.Stepper(page.inner, function() return ns.BudgetGold() end,
        function(v) ns.SetPref("budgetGold", v) end, ns.BUDGET_STEP, ns.BUDGET_MIN, ns.BUDGET_MAX,
        function(v) return S.MoneyText(v * 10000, true) end, 130)
    if conf.budget.AllowTyping then conf.budget:AllowTyping(L.TIP_BUDGETGOLD) end
    local budgetRow = { L.OPT_BUDGETGOLD, L.TIP_BUDGETGOLD, icon = ns.OPT_ICON.budgetGold, control = conf.budget }
    budgetRow.when = function() return ns.db.budget and true or false end
    local readyPost = sw("readyPost")
    readyPost.when = function() return ns.db.readyCard and true or false end
    local left, lh, lgrid = S.CompactCard(page.inner, half, {
        { L.SEC_SET_KIT, {
            pick("context", values, "CTX_", ns.CTX_ICON.auto, function(v) return ns.CTX_ICON[v] end),
            sw("budget"),
            budgetRow,
            sw("needFlask"),
            sw("autoBoss"),
        } },
        { L.SEC_SET_EVENING, {
            { L.OPT_EVENING, L.TIP_EVENING, icon = ns.OPT_ICON.evening, control = conf.evening },
            { L.OPT_PROTBOSS, L.TIP_PROTBOSS, icon = ns.OPT_ICON.protBoss, control = conf.prot },
        } },
        { L.SEC_SET_NOTE, {
            sw("notify"),
            { L.OPT_SOON, L.TIP_SOON, icon = ns.OPT_ICON.soonMin, control = conf.soon },
            sw("tooltip"),
            sw("readyCard"),
            readyPost,
            sw("deathNote"),
        } },
    }, 1)
    -- a ring goes all round the button: it has no side
    local dirRow = pick("hudDir", ns.HUD_DIRS, "DIR_", ns.OPT_ICON.hudDir)
    dirRow.when = function() return ns.HudLayout() ~= "ring" end
    local right, rh, rgrid = S.CompactCard(page.inner, half, {
        { L.SEC_SET_HUD, {
            pick("hudLayout", ns.HUD_LAYOUTS, "LAY_", ns.OPT_ICON.hudLayout),
            dirRow,
            sw("hudAnim"),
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
    for _, c in ipairs({ conf.soon, conf.evening, conf.prot }) do
        if c and c.Refresh then c:Refresh() end
    end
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
