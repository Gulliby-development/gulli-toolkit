-- Gulli-BuffAdvisor: the window. Pages Kit, Raid, Library and Settings; it only shows what
-- Core.lua says. An item is used only by the player's click on a secure button laid over a
-- button of the window (ns.UseOver), never by our own code.

local _, ns = ...
local S, L = ns.Skin, ns.L

local frame, tabs
local current = 1
local pages, builders = {}, {}
local kit, raid, lib, conf = {}, {}, {}, {}
local SPEC_W, PROFILE_W = 140, 230
local KIT, RAID, LIBRARY, SETTINGS = 1, 2, 3, 4
local ROW, STRIP, HEAD_ROW = 40, 30, 24
-- the least room the slot's words keep beside the pick's tag
local TAG_WORDS_MIN = 40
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
    elseif r.state == "view" then return "", S.FAINT
    elseif r.state == "extra" then return L.ST_EXTRA, S.FAINT end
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
    for _, r in ipairs(list.extra or {}) do if r.slot == ns.kitSlot then return r end end
    ns.kitSlot = nil
end

-- What the auction asks for an item the bags lack: one line for its tooltip, or nil.
local function auctionLine(id)
    local p = id and ns.Price(id)
    return p and L.TIP_AUCTION:format(S.MoneyText(p, true)) or nil
end

-- The rows of the right card while no slot is chosen: what the kit gives, a shopping list of
-- what the bags lack, and the profile's own picks.
local SEC_ICON = {
    gives = "Interface\\Icons\\Spell_Holy_MagicalSentry",
    why = "Interface\\Icons\\INV_Misc_Note_01", set = "Interface\\Icons\\Trade_Engineering",
    alts = "Interface\\Icons\\INV_Potion_97", profile = "Interface\\Icons\\INV_Misc_Book_09",
    reset = "Interface\\Icons\\Spell_Nature_TimeStop",
    cost = "Interface\\Icons\\INV_Misc_Coin_02",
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
    rows[#rows + 1] = { note = L.GIVES_NOTE }
    -- what one of everything costs at the auction; nothing without a price addon
    local cost, _, unknown = ns.KitCost(list)
    if cost then
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { head = L.SEC_COST, pic = SEC_ICON.cost, value = S.MoneyText(cost, true) }
        rows[#rows + 1] = { note = unknown > 0 and L.COST_UNKNOWN:format(unknown) or L.COST_NOTE }
    end
    if view then return rows end
    local _, _, missing = ns.KitTotals()
    if missing > 0 and ns.CanList() then
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { label = L.LIST_ROW, act = L.BTN_LIST, run = function()
            local n = ns.ExportList()
            kit.note = n and (n > 0 and L.LIST_DONE:format(n) or L.LIST_NONE) or nil
            ns.Refresh()
        end }
    end
    local ctx = ns.Context()
    if ns.ProfileEdited(ctx) then
        rows[#rows + 1] = GAP_ROW
        rows[#rows + 1] = { head = L.SEC_PROFILE:format(L["CTX_" .. ctx:upper()]), pic = SEC_ICON.profile }
        rows[#rows + 1] = { label = L.PROFILE_EDITED:format(L["CTX_" .. ctx:upper()]), act = L.BTN_RESET,
                            run = function() ns.ResetWithUndo(ctx) end }
    end
    return rows
end

-- The profile back to the advice, with one notice that gives the player's picks back.
function ns.ResetWithUndo(ctx)
    local was = ns.ResetProfile(ctx)
    if not (S.Toast and was and next(was.pins)) then return end
    S.Toast({ key = "profileReset", icon = SEC_ICON.reset, title = L.PROFILE_RESET_DONE:format(L["CTX_" .. ctx:upper()]),
              text = L.PROFILE_RESET_TEXT, seconds = 10,
              buttons = { { text = L.UNDO, onClick = function() ns.RestoreProfile(ctx, was) end } } })
end

-- The rows of the right card for one slot: one line of why and what to replace the item with.
function ns.DetailRows(r, env)
    local rows = {}
    if not r then return rows end
    local own = r.state ~= "view"
    rows[#rows + 1] = { text = r.pinned and L.WHY_PIN or (r.extra and L.WHY_EXTRA) or ns.Why(r, env) }
    rows[#rows + 1] = GAP_ROW
    rows[#rows + 1] = { head = L.SEC_REPLACE, pic = SEC_ICON.alts }
    -- an elixir place offers only what gives its stat (owner, 2026-12-17: no HP5 under Attack Power)
    local shown = 0
    for _, c in ipairs(r.list) do
        if shown >= 6 then break end
        local stats = r.aim and (ns.Item(c.id) or {}).stats
        if not r.aim or c.id == r.pick or (type(stats) == "table" and stats[r.aim]) then
        shown = shown + 1
        rows[#rows + 1] = { alt = c, chosen = c.id == r.pick, count = own and ns.ItemCount(c.id) or nil,
                            slot = own and r.slot or nil, pinned = r.pinned and c.id == r.pick or false }
        end
    end
    if own then rows[#rows + 1] = { hint = L.PIN_HINT } end
    return rows
end
-- A wrapped line is as high as its words need (about 56 letters a line), never a fixed gap.
local function lines(text, per)
    local _, n = tostring(text or ""):gsub("[^\128-\191]", "")
    return math.max(1, math.ceil(n / per))
end
local function detailHeight(item)
    if item.gap then return 8 end
    if item.head then return 28 end
    if item.text then return 12 + 15 * lines(item.text, 56) end
    if item.hint then return 8 + 15 * lines(item.hint, 60) end
    if item.alt then return 38 end
    if item.label then return 30 end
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
    kit.spec = S.Button(p, SPEC_W, 28)
    kit.spec:SetPoint("TOPLEFT", 0, 0)
    kit.spec.tip = L.SPEC_TIP
    S.SetButtonIcon(kit.spec, ns.SpecIcon(1), 16)
    kit.spec:SetScript("OnClick", function(self) S.PickMenu(self, specItems(self), 190) end)
    kit.spec:HookScript("OnEnter", function(self) textTip(self, L.SPEC_TIP) end)
    kit.spec:HookScript("OnLeave", hideTip)
    -- the profile: one list in place of a row of buttons
    kit.ctx = S.Button(p, PROFILE_W, 28)
    kit.ctx:SetPoint("TOPLEFT", SPEC_W + 8, 0)
    kit.ctx:SetScript("OnClick", function(self)
        local items, now = {}, ns.db.context or "auto"
        for i, c in ipairs(ns.CONTEXTS) do
            items[i] = { text = L["CTX_" .. c:upper()], icon = ns.CTX_ICON[c], on = c == now,
                         pick = function() ns.SetPref("context", c) end }
        end
        -- back to the advice, whatever the player picked in this profile, with Undo
        local ctx = ns.Context()
        items[#items + 1] = { text = L.PROFILE_RESET:format(L["CTX_" .. ctx:upper()]), icon = SEC_ICON.reset,
                              pick = function() ns.ResetWithUndo(ctx) end }
        S.PickMenu(self, items, PROFILE_W)
    end)
    kit.ctx:HookScript("OnEnter", function(self) textTip(self, L.PROFILE_HEAD, L.PROFILE_TIP) end)
    kit.ctx:HookScript("OnLeave", hideTip)
    -- the boss (only in the raid profile) takes the rest
    kit.boss = S.Button(p, math.max(90, width - SPEC_W - 8 - PROFILE_W - 8), 28)
    kit.boss:SetPoint("TOPLEFT", SPEC_W + 8 + PROFILE_W + 8, 0)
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
    -- The pick's tag stands right after the slot's words, in its short form when the whole one
    -- does not fit; where the state leaves too little room the words give way to it down to
    -- TAG_WORDS_MIN, and a row too narrow for that keeps the words (the slot's card says it).
    local function placeTag(r, pinned)
        local tag = r.tag
        r.slot:SetPoint("RIGHT", r.state, "LEFT", -6, 0)
        tag:Set(nil)
        if not pinned then return end
        local room = tonumber((r.slot:GetWidth())) or 0
        local words = tonumber((r.slot:GetStringWidth())) or 0
        for pass = 1, 2 do
            local after = pass == 1
            for _, text in ipairs({ L.PIN_MARK, L.PIN_SHORT }) do
                tag:Set(text, S.Accent())
                local w = tonumber((tag:GetWidth())) or 0
                tag:ClearAllPoints()
                tag:SetPoint("TOP", r.icon, "TOP", 0, 4)
                if after and words + 8 + w <= room then
                    tag:SetPoint("LEFT", r.slot, "LEFT", math.floor(words + 8), 0)
                    return
                elseif not after and room - w - 8 >= TAG_WORDS_MIN then
                    tag:SetPoint("RIGHT", r.state, "LEFT", -6, 0)
                    r.slot:SetPoint("RIGHT", tag, "LEFT", -6, 0)
                    return
                end
            end
        end
        tag:Set(nil)
    end
    kit.list = S.List(left.body, ROW, function(r)
        r:EnableMouse(true)
        -- a part's head (ns.KitBlocks)
        r.headText = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
        r.headText:SetPoint("BOTTOMLEFT", 6, 3)
        r.headText:SetPoint("RIGHT", -6, 0)
        r.headText:SetJustifyH("LEFT")
        r.headText:SetWordWrap(false)
        r.headLine = r:CreateTexture(nil, "ARTWORK")
        r.headLine:SetColorTexture(S.LINE[1], S.LINE[2], S.LINE[3], S.LINE[4] or 1)
        r.headLine:SetPoint("BOTTOMLEFT", 6, 0)
        r.headLine:SetPoint("BOTTOMRIGHT", -6, 0)
        r.headLine:SetHeight(1)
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
            itemTip(self, e.use or e.pick, e.state == "none" and auctionLine(e.pick) or nil)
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
        -- the player's own pick is a tag of its own, so it never reads as part of the gold stat
        r.tag = S.Badge(r)
        r.tag.text:SetWordWrap(false)
        r.name = S.Text(r, 13)
        r.name:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
        -- what the auction asks for one, small at the end of the name's line
        r.price = S.Text(r, 12, S.FAINT)
        r.price:SetPoint("BOTTOMRIGHT", -6, 2)
        r.price:SetJustifyH("RIGHT")
        r.price:SetWordWrap(false)
        r.name:SetPoint("RIGHT", r.price, "LEFT", -6, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:SetScript("OnMouseUp", function()
            if r.moreRow then
                -- the elixirs under the threshold: shown or folded
                ns.kitMore = not ns.kitMore
                ns.Refresh()
                return
            end
            if not r.entry then return end
            -- a second click on the chosen slot goes back to the overview
            ns.kitSlot = ns.kitSlot ~= r.entry.slot and r.entry.slot or nil
            ns.Refresh()
        end)
    end, function(r, e)
        local isMore = e.more ~= nil
        local isHead = e.head ~= nil or isMore
        r.moreRow = isMore
        r.headText:SetShown(isHead)
        r.headLine:SetShown(e.head ~= nil)
        for _, part in ipairs({ r.icon, r.btn, r.slot, r.name, r.price, r.state, r.mark, r.pick }) do part:SetShown(not isHead) end
        if isHead then r.tag:Hide() end
        if isMore then
            -- the elixirs that stack but give the spec next to nothing
            r.entry = nil
            S.Fill(r, S.CLEAR)
            local c = S.Accent()
            r.headText:SetText(tint((e.open and L.KIT_MORE_HIDE or L.KIT_MORE_SHOW):format(e.more), c))
            return
        end
        if isHead then
            r.entry = nil
            S.Fill(r, S.CLEAR)
            r.headText:SetText(S.Upper(L["KIT_GROUP_" .. e.head:upper()]))
            return
        end
        r.entry = e
        local id = e.use or e.pick
        local on = e.slot == ns.kitSlot
        r.pick:SetShown(on)
        S.Fill(r, on and S.RAISED or S.CLEAR)
        r.icon:SetIcon(ns.ItemIcon(id))
        local dim = e.state == "none" or e.state == "idle" or e.extra == true
        r.icon:SetAlpha(dim and 0.5 or 1)
        r.count:SetText((e.count or 0) > 0 and tostring(e.count) or "")
        -- an elixir place says the stat it aims for, with its picture, in gold
        local label = e.aim and (S.IconTag(ns.STAT_ICON[e.aim] or ns.STAT_ICON_ANY, 14) .. " " .. tint(ns.SlotLabel(e), S.GOLD))
            or L["SLOT_" .. e.slot]
        r.slot:SetText(label)
        placeTag(r, e.pinned)
        r.name:SetText(ns.ItemName(id))
        r.price:SetText(ns.PriceText(e.pick) or "")
        local text, color = ns.StateText(e)
        r.state:SetText(text)
        r.state:SetTextColor(color[1], color[2], color[3], 1)
        local mark = STATE_MARK[e.state]
        r.mark:SetTexture(mark)
        r.mark:SetShown(mark ~= nil)
    end)
    kit.list:SetAllPoints()
    kit.list.heightOf = function(item) return (item.head or item.more) and HEAD_ROW or ROW end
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
        r.cost = S.Text(r, 12, S.FAINT)
        r.cost:SetPoint("BOTTOMRIGHT", -8, 5)
        r.cost:SetJustifyH("RIGHT")
        r.cost:SetWordWrap(false)
        r.text = S.Text(r, 12)
        r.text:SetJustifyH("LEFT")
        r.pick = r:CreateTexture(nil, "ARTWORK")
        r.pick:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        r.pick:SetPoint("TOPLEFT", 1, -5)
        r.pick:SetPoint("BOTTOMLEFT", 1, 5)
        r.pick:SetWidth(3)
        r.act = S.Button(r, 110, 24)
        r.act:SetPoint("RIGHT", -6, 0)
        r.act:SetScript("OnClick", function() if r.data and r.data.run then r.data.run() end end)
        r:SetScript("OnEnter", function(self)
            if self.item then itemTip(self, self.item, self.data and self.data.count == 0 and auctionLine(self.item) or nil) end
        end)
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
        local head = it.head
        r.line:SetShown(head == nil and it.text == nil and it.hint == nil and not it.gap)
        r.bg:SetShown(not it.gap)
        r.bg:SetColorTexture(1, 1, 1, head and 0.09 or 0.035)
        r.right:SetText("")
        r.right:ClearAllPoints()
        r.right:SetPoint("RIGHT", -8, 0)
        r.cost:SetText("")
        r.pick:SetShown(it.alt ~= nil and it.chosen == true)
        r.act:SetShown(it.act ~= nil)
        if it.gap then
            r.text:SetText("")
        elseif head then
            r.text:SetPoint("LEFT", it.pic and 36 or 8, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetWordWrap(false)
            r.text:SetText(tint(S.Upper(head), S.GOLD_DIM))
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
            -- one number: how many the bags hold, and a word when there is none at all
            if it.count then
                parts[#parts + 1] = it.count > 0 and L.ALT_BAGS:format(it.count) or tint(L.ALT_NONE, S.BAD)
            end
            r.right:SetText(table.concat(parts, ", "))
            -- the auction's price small under it, or alone when the row says nothing else
            local price = ns.PriceText(id)
            if price and #parts > 0 then
                r.right:ClearAllPoints()
                r.right:SetPoint("TOPRIGHT", -8, -5)
                r.cost:SetText(price)
            elseif price then
                r.right:SetText(tint(price, S.FAINT))
            end
        elseif it.kv then
            r.text:SetPoint("LEFT", it.pic and 36 or 8, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.text:SetText(it.kv)
            r.right:SetText(it.value or "")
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
    local name = L["CTX_" .. c:upper()]
    if c == "auto" then name = name .. " (" .. L["CTX_" .. ns.Context():upper()] .. ")" end
    kit.ctx:SetText(L.PROFILE_BTN:format(name))
    S.SetButtonIcon(kit.ctx, ns.CTX_ICON[c], 16)
    local inRaid = ns.Context() == "raid"
    kit.boss:SetShown(inRaid)
    local boss = ns.Boss()
    kit.boss:SetText(boss and boss[2] or L.BOSS_ANY)
    S.SetButtonIcon(kit.boss, ns.BOSS_ANY_ICON, 16)
    plain(kit.boss.btnIcon)
    if boss then face(kit.boss.btnIcon, boss[4]) end
    local on, of, missing, lacks = ns.KitTotals()
    kit.left:SetTitle(L.SEC_KIT .. " - " .. L["CTX_" .. ns.Context():upper()],
        view and ns.ClassName(view.class) or L.KIT_HINT:format(on, of))
    kit.rows = list
    kit.list:SetData(ns.KitBlocks(list, list.extra, ns.kitMore))
    local r = selected(list)
    kit.back:SetShown(r ~= nil)
    kit.right:SetTitle(r and ns.SlotLabel(r) or L.BTN_OVERVIEW, "")
    kit.detailRows = r and ns.DetailRows(r, env) or ns.OverviewRows(list, env, view ~= nil)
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
        -- which items: the first few by name
        local names = {}
        for i = 1, math.min(3, #lacks) do names[i] = ns.ItemName(lacks[i]) end
        status = L.FOOT_NONE:format(table.concat(names, ", ") .. (#lacks > 3 and ", ..." or ""))
    elseif nxt then status = L.FOOT_NEXT:format(ns.SlotLabel(nxt))
    else status = L.FOOT_ALL end
    kit.note = nil
    kit.status:SetText(status)
end

---- Raid --------------------------------------------------------------------------------------
-- Groups in two columns, the odd ones left and the even ones right (owner's pick of 2026-12-20).
-- A member is one line: class, name, the places for food, flask and the boss's protection, then
-- every elixir as its own icon, and the ready mark. A click shows the member's card at the bottom.

local READY, NOT_READY = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"
local CLOCK = "Interface\\Icons\\INV_Misc_PocketWatch_01"
local FILTERS = { "all", "no", "mine" }
local MEMBER_H, CELL, CELL_GAP = 18, 16, 2
local GUTTER, GROUP_PAD, GROUP_GAP, COL_GAP = 30, 2, 4, 8
local GROUP_H = 5 * MEMBER_H + 2 * GROUP_PAD
local WHO_H, WHO_LEFT, WHO_ICON, WHO_CELL = 70, 176, 28, 84
-- a card cell this wide names two things its buff gives, a narrower one the first
local WHO_TWO = 76
local RAID_TOP_BOOK = 34
local CELL_ICON = { food = "food", flask = "flask", prot = "boss", elixir = "elixir1" }

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.r then return ("%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
    return (hex(S.TEXT):gsub("^|cff", ""))
end

local function say(list, why)
    if list then raid.note = L.POST_SENT:format(#list)
    else raid.note = why == "wait" and L.POST_WAIT or (why == "alone" and L.POST_ALONE or L.POST_COMBAT) end
    ns.Refresh()
end

-- A buff's own picture: the game's, else its item's, else its place's.
local function buffIcon(kind, b)
    if b and b.icon then return b.icon end
    if b and b.id then return ns.ItemIcon(b.id) end
    return ns.SLOT_ICON[CELL_ICON[kind]] or ns.SLOT_ICON.elixir1
end
-- The time a buff has left, in minutes (seconds under one); "" when it does not run out.
local function leftText(left)
    if not left then return "" end
    if left < 60 then return L.SPAN_S:format(math.floor(left)) end
    return L.SPAN_M:format(math.floor(left / 60))
end
-- What a buff gives, short: "+25" and the stat's picture, for at most `most` of its stats.
local function givesText(cell, most)
    if cell.kind == "food" then return L.SLOT_food end
    local parts = {}
    for i, g in ipairs(cell.gives or {}) do
        if i > most then break end
        if g.stat == "absorb" then
            parts[#parts + 1] = g.value .. " " .. S.IconTag(ns.SLOT_ICON.boss, 12)
        else
            parts[#parts + 1] = "+" .. g.value .. (g.pct and "%" or "") .. " "
                .. S.IconTag(ns.STAT_ICON[g.stat] or ns.STAT_ICON_ANY, 12)
        end
    end
    return table.concat(parts, "  ")
end
-- A member's buffs as tooltip lines: each one's name and the time it has left.
local function buffLines(m)
    local out = {}
    for _, b in ipairs(m.buffs or {}) do
        local left = ns.BuffLeft(b)
        local name = (b.id and ns.ItemName(b.id)) or b.name or ""
        out[#out + 1] = name .. (left and (" - " .. leftText(left)) or "")
    end
    return out
end

-- A small round mark with a clock: the buff is about to end.
local function clockMark(owner, size)
    local c = {}
    c.back = S.Circle(owner, size + 2, S.WARN, "OVERLAY", 1)
    c.tex = owner:CreateTexture(nil, "OVERLAY", nil, 2)
    c.tex:SetSize(size, size)
    c.tex:SetPoint("CENTER", c.back, "CENTER")
    c.tex:SetTexture(CLOCK)
    c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(owner, c.tex)
    function c:SetShown(on) self.back:SetShown(on); self.tex:SetShown(on) end
    return c
end

local function raidPage(body, width)
    local p = CreateFrame("Frame", nil, body)
    raid.page = p
    raid.width = width
    -- the filter and the flask switch: on the row of the page tabs, in the book on a row of their own
    raid.filter = S.Tabs(p, { L.F_ALL, L.F_NO, L.F_MINE }, nil, function(i) ns.raidFilter = FILTERS[i]; ns.Refresh() end, 28)
    raid.flask = S.SwitchLabel(p, L.OPT_NEEDFLASK, function() return ns.db.needFlask end,
        function(v) ns.raidStale = true; ns.SetPref("needFlask", v and true or false) end, 10)
    raid.flaskW = math.ceil(raid.flask.label:GetStringWidth() or 0) + 2
    raid.flask.label:SetWidth(raid.flaskW)
    raid.flask:SetScript("OnEnter", function(self) textTip(self, L.OPT_NEEDFLASK, L.TIP_NEEDFLASK) end)
    raid.flask:SetScript("OnLeave", hideTip)
    -- the strip
    raid.tell = S.Primary(S.FitButton(p, L.BTN_TELL, STRIP, 120))
    raid.tell:SetPoint("BOTTOMRIGHT", 0, 0)
    raid.tell:SetScript("OnClick", function() say(ns.Post(true)) end)
    raid.me = S.FitButton(p, L.BTN_ME, STRIP, 90)
    raid.me:SetPoint("RIGHT", raid.tell, "LEFT", -8, 0)
    raid.me:SetScript("OnClick", function() say(ns.Post(false)) end)
    raid.check = S.FitButton(p, L.BTN_CHECK, STRIP, 90)
    raid.check:SetPoint("RIGHT", raid.me, "LEFT", -8, 0)
    raid.check:SetScript("OnClick", function() ns.RaidCheck() end)
    -- one line to the chosen player of what they lack
    raid.whisper = S.FitButton(p, L.BTN_WHISPER, STRIP, 90)
    raid.whisper:SetPoint("RIGHT", raid.check, "LEFT", -8, 0)
    raid.whisper:SetScript("OnClick", function()
        local r = ns.RaidPicked()
        local text, why = ns.Whisper(r)
        if text then raid.note = L.WHISPER_SENT:format(r.name)
        else raid.note = why == "wait" and L.POST_WAIT or (why == "combat" and L.POST_COMBAT or L.WHISPER_TIP) end
        ns.Refresh()
    end)
    raid.whisper:SetScript("OnEnter", function(self) textTip(self, L.BTN_WHISPER, L.WHISPER_TIP) end)
    raid.whisper:SetScript("OnLeave", hideTip)
    raid.status = S.Text(p, 12, S.MUTED)
    raid.status:SetPoint("BOTTOMLEFT", 2, 0)
    raid.status:SetPoint("RIGHT", raid.whisper, "LEFT", -10, 0)
    raid.status:SetHeight(STRIP)
    raid.status:SetJustifyH("LEFT")
    raid.status:SetJustifyV("MIDDLE")
    raid.status:SetWordWrap(true)
    -- the groups
    local area = CreateFrame("Frame", nil, p)
    raid.area = area
    raid.groups = {}
    raid.empty = S.Empty(area)
    -- the clicked member's card
    local who = CreateFrame("Frame", nil, p)
    who:SetHeight(WHO_H)
    who:SetPoint("BOTTOMLEFT", 0, STRIP + 8)
    who:SetPoint("BOTTOMRIGHT", 0, STRIP + 8)
    S.Box(who, S.RAISED, S.CARD_EDGE, S.R_LG)
    ns.BookPage(who, S.SURFACE, S.CARD_EDGE)
    raid.who = who
    who.name = S.Text(who, 14, nil, nil, "bold")
    who.name:SetPoint("TOPLEFT", 10, -7)
    who.name:SetWidth(WHO_LEFT - 14)
    who.name:SetJustifyH("LEFT")
    who.name:SetWordWrap(false)
    who.line = S.Text(who, 12, S.MUTED)
    who.line:SetPoint("TOPLEFT", 10, -28)
    who.line:SetWidth(WHO_LEFT - 14)
    who.line:SetJustifyH("LEFT")
    who.line:SetWordWrap(false)
    who.count = S.Text(who, 12, S.FAINT)
    who.count:SetPoint("TOPLEFT", 10, -46)
    who.count:SetWidth(WHO_LEFT - 14)
    who.count:SetJustifyH("LEFT")
    who.count:SetWordWrap(false)
    who.hint = S.Text(who, 12, S.MUTED)
    who.hint:SetPoint("TOPLEFT", 12, -6)
    who.hint:SetPoint("BOTTOMRIGHT", -12, 6)
    who.hint:SetJustifyH("LEFT")
    who.hint:SetJustifyV("MIDDLE")
    who.hint:SetWordWrap(true)
    who.note = S.Text(who, 12, S.MUTED)
    who.note:SetPoint("LEFT", WHO_LEFT + 6, 0)
    who.note:SetPoint("RIGHT", -12, 0)
    who.note:SetJustifyH("LEFT")
    who.note:SetWordWrap(true)
    who.cells = {}
    return p
end

-- One cell of the member's card: a big icon, what it gives, the time left.
local function whoCell(i)
    local who = raid.who
    local c = who.cells[i]
    if c then return c end
    c = CreateFrame("Frame", nil, who)
    c:SetHeight(WHO_H - 8)
    c.icon = S.IconBox(c, WHO_ICON)
    c.icon:SetPoint("TOP", 0, -1)
    c.clock = clockMark(c.icon, 10)
    c.clock.back:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", 4, -3)
    c.gives = S.Text(c, 12)
    c.gives:SetPoint("TOPLEFT", 0, -(WHO_ICON + 3))
    c.gives:SetPoint("TOPRIGHT", 0, -(WHO_ICON + 3))
    c.gives:SetJustifyH("CENTER")
    c.gives:SetWordWrap(false)
    c.left = S.Text(c, 12, S.FAINT)
    c.left:SetPoint("TOPLEFT", 0, -(WHO_ICON + 18))
    c.left:SetPoint("TOPRIGHT", 0, -(WHO_ICON + 18))
    c.left:SetJustifyH("CENTER")
    c.left:SetWordWrap(false)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
        local d = self.data
        if not d then return end
        local left = d.left and L.ST_LEFT:format(ns.Span(d.left)) or nil
        if d.id then itemTip(self, d.id, left)
        else textTip(self, d.name or L.SLOT_food, (left and (left .. "\n") or "") .. L.RAID_FOOD_TIP) end
    end)
    c:SetScript("OnLeave", hideTip)
    who.cells[i] = c
    return c
end

-- One icon place of a member's row, made when the row first needs it.
local function rowCell(r, i)
    local c = r.cells[i]
    if c then return c end
    c = {}
    c.ring = S.Circle(r, CELL, S.RING, "BORDER", 0)
    c.bg = S.Circle(r, CELL - 2, S.INPUT, "BORDER", 1)
    c.bg:SetPoint("CENTER", c.ring, "CENTER")
    c.tex = r:CreateTexture(nil, "ARTWORK")
    c.tex:SetSize(CELL - 2, CELL - 2)
    c.tex:SetPoint("CENTER", c.ring, "CENTER")
    c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(r, c.tex)
    c.cross = r:CreateTexture(nil, "ARTWORK", nil, 1)
    c.cross:SetSize(CELL - 6, CELL - 6)
    c.cross:SetPoint("CENTER", c.ring, "CENTER")
    c.cross:SetTexture(NOT_READY)
    c.clock = clockMark(r, 7)
    c.clock.back:SetPoint("BOTTOMRIGHT", c.ring, "BOTTOMRIGHT", 3, -2)
    r.cells[i] = c
    return c
end

-- One member's row of a group: class icon, name, the icon places, the ready mark.
local function memberRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(MEMBER_H)
    r.pickBg = r:CreateTexture(nil, "BACKGROUND")
    r.pickBg:SetAllPoints()
    r.pickBg:SetColorTexture(S.FILL[1], S.FILL[2], S.FILL[3], 0.34)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(14, 14)
    r.class:SetPoint("LEFT", 3, 0)
    r.class:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.cells = {}
    r.sep = r:CreateTexture(nil, "BORDER")
    r.sep:SetSize(1, MEMBER_H - 6)
    r.sep:SetColorTexture(S.EDGE[1], S.EDGE[2], S.EDGE[3], S.EDGE[4])
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetSize(14, 14)
    r.mark:SetPoint("RIGHT", -3, 0)
    r.word = S.Text(r, 12, S.MUTED)
    r.word:SetJustifyH("LEFT")
    r.word:SetWordWrap(false)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", 21, 0)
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
        local lines = buffLines(m)
        table.insert(lines, 1, m.hidden and L.ROW_HIDDEN or (line or L.V_READY))
        textTip(self, m.name, table.concat(lines, "\n"))
    end)
    r:SetScript("OnLeave", hideTip)
    return r
end

local function groupCard(i)
    local g = raid.groups[i]
    if g then return g end
    g = CreateFrame("Frame", nil, raid.area)
    S.Box(g, S.RAISED, S.CARD_EDGE, S.R_LG)
    ns.BookPage(g, S.SURFACE, S.CARD_EDGE)
    -- the group's number and how many of it are ready, at the left of its rows
    g.head = CreateFrame("Frame", nil, g)
    g.head:SetPoint("TOPLEFT")
    g.head:SetPoint("BOTTOMLEFT")
    g.head:SetWidth(GUTTER)
    g.head:EnableMouse(true)
    g.head:SetScript("OnEnter", function(self) textTip(self, self.tip or "", L.R_READY .. ": " .. (self.count or "")) end)
    g.head:SetScript("OnLeave", hideTip)
    g.title = S.Text(g.head, 20, S.GOLD_DIM, nil, "title")
    g.title:SetPoint("TOP", 1, -22)
    g.count = S.Text(g.head, 12, S.MUTED)
    g.count:SetPoint("TOP", 1, -50)
    g.rows = {}
    for k = 1, 5 do
        local r = memberRow(g)
        r:SetPoint("TOPLEFT", GUTTER, -(GROUP_PAD + (k - 1) * MEMBER_H))
        r:SetPoint("RIGHT", -3, 0)
        g.rows[k] = r
    end
    raid.groups[i] = g
    return g
end

-- A row's cells start here: the name takes what the icons and the ready mark leave.
local function cellsLeft(rowW)
    local icons = #ns.RAID_FIXED * (CELL + CELL_GAP) + 7 + ns.RAID_ELIXIRS * (CELL + CELL_GAP)
    return rowW - icons - 3 - 14 - 4
end

local function paintMember(r, m, school, rowW)
    raid.member[r] = m
    r:SetShown(m ~= nil)
    if not m then return end
    r.pickBg:SetShown(ns.raidPick == m.name)
    r.class:SetTexture(m.class and ns.ClassIcon(m.class) or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.name:SetText("|cff" .. classHex(m.class) .. m.name .. "|r")
    local x0 = cellsLeft(rowW)
    r.name:SetWidth(math.max(20, x0 - 21 - 4))
    local cells = ns.MemberCells(m, school, ns.db.needFlask)
    r.word:ClearAllPoints()
    r.word:SetPoint("LEFT", x0, 0)
    r.word:SetPoint("RIGHT", -4, 0)
    r.word:SetText(cells and "" or L.ROW_HIDDEN)
    r.mark:SetShown(cells ~= nil)
    r.mark:SetTexture(m.verdict == "ready" and READY or NOT_READY)
    r.sep:SetShown(cells ~= nil)
    r.sep:ClearAllPoints()
    r.sep:SetPoint("LEFT", x0 + #ns.RAID_FIXED * (CELL + CELL_GAP) + 2, 0)
    local n = cells and #cells or 0
    for i = 1, math.max(n, #r.cells) do
        local d = cells and cells[i]
        local c = (d or r.cells[i]) and rowCell(r, i)
        if c then
            local st = d and d.state
            local shown = st ~= nil and st ~= "none"
            c.ring:SetShown(shown)
            c.bg:SetShown(shown and st ~= "on")
            c.tex:SetShown(st == "on")
            c.cross:SetShown(st == "no")
            c.clock:SetShown(st == "on" and d.soon or false)
            if shown then
                local x = x0 + (i - 1) * (CELL + CELL_GAP) + (i > #ns.RAID_FIXED and 7 or 0)
                c.ring:ClearAllPoints()
                c.ring:SetPoint("LEFT", x, 0)
                if st == "on" then
                    c.tex:SetTexture(buffIcon(d.kind, d.buff))
                    local col = d.soon and S.WARN or S.RING
                    c.ring:SetVertexColor(col[1], col[2], col[3], 1)
                elseif st == "no" then
                    c.ring:SetVertexColor(S.BAD[1], S.BAD[2], S.BAD[3], 0.85)
                else
                    c.ring:SetVertexColor(S.FAINT[1], S.FAINT[2], S.FAINT[3], 0.35)
                end
            end
        end
    end
end

local function grouped()
    return (IsInGroup and IsInGroup()) and true or false
end

-- The clicked member's card, or how to read the page while nobody is picked.
local function paintWho(pick, data)
    local who = raid.who
    local card = pick and ns.MemberCard(pick, data and data.school, ns.db.needFlask)
    who.hint:SetShown(card == nil)
    who.name:SetShown(card ~= nil)
    who.line:SetShown(card ~= nil)
    who.count:SetShown(card ~= nil)
    local n = card and #card.cells or 0
    if not card then
        who.hint:SetText(L.RAID_HINT)
        who.note:SetText("")
    else
        who.name:SetText("|cff" .. classHex(card.class) .. tostring(card.name) .. "|r")
        local verdict = card.hidden and L.V_HIDDEN
            or (card.verdict == "ready" and (L.V_READY .. " " .. S.IconTag(READY, 12)) or (L.V_NO .. " " .. S.IconTag(NOT_READY, 12)))
        who.line:SetText(L.GROUP_N:format(tonumber(card.group) or 1) .. ", " .. verdict)
        who.count:SetText(card.hidden and "" or L.RAID_ELIXIRS:format(card.elixirs))
        who.note:SetText(card.hidden and L.ROW_HIDDEN or (n == 0 and L.RAID_NOTHING or ""))
    end
    local room = (raid.width or 0) - WHO_LEFT - 10
    local w = n > 0 and math.min(WHO_CELL, math.floor(room / n)) or WHO_CELL
    for i = 1, math.max(n, #who.cells) do
        local d = card and card.cells[i]
        local c = (d or who.cells[i]) and whoCell(i)
        if c then
            c.data = d
            c:SetShown(d ~= nil)
            if d then
                c:ClearAllPoints()
                c:SetWidth(w)
                c:SetPoint("TOPLEFT", WHO_LEFT + (i - 1) * w, -4)
                c.icon:SetIcon(buffIcon(d.kind, d))
                c.icon:SetGlow(d.soon and S.WARN or nil)
                c.clock:SetShown(d.soon and true or false)
                c.gives:SetText(givesText(d, w >= WHO_TWO and 2 or 1))
                if (c.gives:GetStringWidth() or 0) > w - 2 then
                    -- a narrow cell: the first thing it gives, and food's picture for its word
                    c.gives:SetText(d.kind == "food" and S.IconTag(ns.SLOT_ICON.food, 12) or givesText(d, 1))
                end
                c.left:SetText(leftText(d.left))
                local col = d.soon and S.WARN or S.FAINT
                c.left:SetTextColor(col[1], col[2], col[3], 1)
            end
        end
    end
end

local function paintRaid()
    local fight = InCombatLockdown and InCombatLockdown()
    if not ns.raid or ns.raidStale then
        ns.RaidScan() -- clears raidStale once it really read the group
    end
    local data = ns.raid
    local in_group = grouped() and data ~= nil and data.total > 0
    for i, key in ipairs(FILTERS) do if key == (ns.raidFilter or "all") then raid.filter:Select(i, true) end end
    -- the filter: on the row of the page tabs, lifted clear of its line; the book has no such row
    local book = ns.IsBook()
    local top = book and RAID_TOP_BOOK or 0
    raid.filter.frame:ClearAllPoints()
    raid.filter.frame:SetPoint("TOPRIGHT", raid.page, "TOPRIGHT", 0, book and 0 or (ns.PageTop() + 3))
    -- beside the page tabs the switch keeps its words only while they fit (its tooltip has them)
    local words = true
    if not book and tabs and tabs.frame then
        local page = raid.page:GetWidth() or 0
        if page <= 0 then page = S.WIDE_W - 2 * S.PAD end
        local room = page - (tabs.frame:GetWidth() or 0) - (raid.filter.frame:GetWidth() or 0) - 16 - (raid.flask:GetWidth() or 0) - 12
        words = raid.flaskW <= room
    end
    raid.flask.label:SetShown(words)
    raid.flask:ClearAllPoints()
    raid.flask:SetPoint("RIGHT", raid.filter.frame, "LEFT", -((words and raid.flaskW or 0) + 16), 0)
    raid.area:ClearAllPoints()
    raid.area:SetPoint("TOPLEFT", 0, -top)
    raid.area:SetPoint("BOTTOMRIGHT", 0, STRIP + 8 + WHO_H + 6)
    -- the groups: the odd ones in the left column, the even ones in the right
    local groups = in_group and ns.RaidGroups(ns.raidFilter or "all") or {}
    raid.shown = groups
    raid.member = {}
    local left, right = ns.RaidColumns(groups)
    local w = math.floor(((raid.width or 0) - COL_GAP) / 2)
    local rowW = w - GUTTER - 3
    local used = 0
    for col, list in ipairs({ left, right }) do
        for k, grp in ipairs(list) do
            used = used + 1
            local g = groupCard(used)
            g:Show()
            g:ClearAllPoints()
            g:SetSize(w, GROUP_H)
            g:SetPoint("TOPLEFT", (col - 1) * (w + COL_GAP), -((k - 1) * (GROUP_H + GROUP_GAP)))
            g.title:SetText(tostring(grp.group))
            g.count:SetText(grp.ready .. "/" .. #grp.rows)
            g.head.tip, g.head.count = L.GROUP_N:format(grp.group), grp.ready .. "/" .. #grp.rows
            for i = 1, 5 do paintMember(g.rows[i], grp.rows[i], data.school, rowW) end
        end
    end
    for i = used + 1, #raid.groups do raid.groups[i]:Hide() end
    raid.empty:SetShown(not in_group or #groups == 0)
    if not in_group then raid.empty:Set(L.RAID_EMPTY, L.RAID_EMPTY_SUB)
    elseif #groups == 0 then raid.empty:Set(L.V_READY, "") end
    local pick = ns.RaidPicked()
    if not pick then ns.raidPick = nil end
    raid.who:SetShown(in_group)
    paintWho(in_group and pick or nil, data)
    local can = pick and not pick.me and ns.WhisperLine(pick, data and data.school, ns.db.needFlask) ~= nil
    raid.whisper:SetEnabled(can and not fight or false)
    raid.tell:SetEnabled(in_group and not fight)
    raid.me:SetEnabled(in_group and not fight)
    raid.check:SetEnabled(not fight)
    -- while the client still tells buff names, the check is not done: say how far it is
    local names = in_group and ns.AuraNames()
    local loading = names and names.missing > 0 and names.of > 0
        and L.RAID_LOADING:format(names.of - names.missing, names.of) or nil
    local checked = in_group and ns.raidCheckedAt and data and data.at and ((GetTime and GetTime() or 0) - ns.raidCheckedAt) < 3
        and L.RAID_CHECKED:format(data.ready, data.total) or nil
    local status = fight and L.FOOT_COMBAT or raid.note or loading or checked
        or (in_group and ns.RaidStatus(data)) or ""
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
    for k = 1, 5 do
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
    if key == "price" then return S.MoneyText(v, true) end
    return tostring(v)
end

local function paintCompare()
    local c = lib.cmp
    local pick = type(ns.libPick) == "table" and ns.libPick or {}
    local cmp = #pick == 2 and ns.Compare(pick[1], pick[2]) or nil
    local h = #pick == 0 and 0 or (cmp and (10 + 22 + 5 * CMP_ROW + 26) or 38)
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
        function(v) ns.SetPref("soonMin", v) end, 1, 0, ns.SOON_MAX, nil, 100)
    local readyPost = sw("readyPost")
    readyPost.when = function() return ns.db.readyCard and true or false end
    local left, lh, lgrid = S.CompactCard(page.inner, half, {
        { L.SEC_SET_KIT, {
            pick("context", values, "CTX_", ns.CTX_ICON.auto, function(v) return ns.CTX_ICON[v] end),
            sw("needFlask"),
            sw("autoBoss"),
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
    for _, c in ipairs({ conf.soon }) do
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
function ns.RaidShown() return ns.Shown() and current == RAID end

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
