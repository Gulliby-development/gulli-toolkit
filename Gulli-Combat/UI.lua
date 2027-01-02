-- The window: which frames there are, how big they are and how they behave; what of the class shows;
-- the weapon sets. With the hub the frames are switched on in its Unlock mode; alone, right here.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame
local parts = {}

-- The key of the weapon button --------------------------------------------------------------------

local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true, UNKNOWN = true }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function mods()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end
local function capture(b, on)
    b.capturing = on and true or false
    if not ns.InCombat() then
        b:EnableKeyboard(b.capturing)
        if b.SetPropagateKeyboardInput then b:SetPropagateKeyboardInput(not b.capturing) end
        b:EnableMouseWheel(b.capturing)
    end
    local key = ns.cdb and ns.cdb[b.what]
    b:SetText(b.capturing and L.KEY_PRESS or (key and (GetBindingText and GetBindingText(key) or key)) or L.KEY_NONE)
end
-- what: the field of cdb that holds the key; set(key) changes it.
function ns.KeyButton(parent, what, set)
    local b = S.Button(parent, 150, 28)
    b.what = what
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(self, mouse)
        if self.capturing and MOUSE[mouse] then
            set(mods() .. MOUSE[mouse])
            capture(self, false)
        elseif mouse == "RightButton" then
            set(nil)
            capture(self, false)
        elseif mouse == "LeftButton" then capture(self, not self.capturing) end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.capturing then return end
        set(mods() .. (delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
        capture(self, false)
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIER[key] then return end
        if key ~= "ESCAPE" then set(mods() .. key) end
        capture(self, false)
    end)
    b:SetScript("OnShow", function(self) capture(self, false) end)
    capture(b, false)
    return b
end

-- The window -----------------------------------------------------------------------------------------

local function toggle(key)
    local up = key:upper()
    return { L["OPT_" .. up], L["OPT_" .. up .. "_TIP"], function() return ns.db[key] end, function(v) ns.SetPref(key, v) end,
             icon = ns.OPT_ICON[key] }
end

-- What the frame of this row is, and that it shows nothing for this character when it does not.
local function frameTip(o)
    local tip = ns.Text("FR_" .. o.key:upper() .. "_TIP")
    if not o.there() then tip = tip .. " " .. L.NOT_YOURS end
    return tip
end

local function frameRows()
    local rows = {}
    for _, o in ipairs(ns.FRAMES) do
        local key = o.key
        rows[#rows + 1] = { ns.Text("FR_" .. key:upper()), frameTip(o), function() return ns.Shown(key) end,
                            function(v) ns.SetPref("show_" .. key, v and true or false) end,
                            icon = ns.OPT_ICON[key], when = o.there }
    end
    return rows
end

-- A saved weapon set: its icons and a button that saves what the hands hold now.
local function weaponRow(parent, width, i)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, 34)
    r.name = S.Text(r, 13)
    r.name:SetPoint("LEFT", 4, 0)
    r.name:SetWordWrap(false)
    r.name:SetText(L.SET:format(i))
    r.icons = {}
    for k = 1, 2 do
        r.icons[k] = S.IconBox(r, 26)
        r.icons[k]:SetPoint("LEFT", 90 + (k - 1) * 32, 0)
    end
    r.none = S.Text(r, 12, S.MUTED)
    r.none:SetPoint("LEFT", 90, 0)
    r.none:SetText(L.SET_NONE)
    r.save = S.Button(r, 200, 28)
    r.save:SetPoint("RIGHT", -4, 0)
    r.save:SetText(L.SET_SAVE)
    r.save:SetScript("OnClick", function() ns.Gear.SaveSet(i); ns.Refresh() end)
    function r:Refresh()
        local w = ns.Gear.Set(i)
        self.none:SetShown(w == nil)
        for k = 1, 2 do
            local id = w and w[k]
            self.icons[k]:SetShown(id ~= nil and id ~= false)
            if id then self.icons[k]:SetIcon(C_Item.GetItemIconByID(id)) end
        end
    end
    return r
end

-- Steppers of the page, so a change from elsewhere shows.
local function percent(v) return ("%d%%"):format(v) end
local function stepper(parent, key, step, fmt, width)
    local r = ns.RANGE[key]
    local st = S.Stepper(parent, function() return ns.db[key] end,
        function(v) ns.SetPref(key, math.floor(v / step + 0.5) * step) end, step, r[1], r[2], fmt, width or 110)
    parts.steppers[#parts.steppers + 1] = st
    return st
end

local function textLine(parent, width, text)
    local t = S.Text(parent, 12, S.MUTED)
    t:SetWidth(width - 10)
    t:SetJustifyH("LEFT")
    t:SetText(text)
    return t
end

-- The first page: which frames there are, how big each is, how they behave.
local function framesPage(p, width)
    local st = S.Stack(p)
    st:Add(textLine(p, width, ns.alone and L.INTRO_ALONE or L.INTRO), 34)
    if ns.alone then
        local card, h = S.CompactCard(p, width - 10, { { L.SEC_FRAMES, frameRows() } })
        st:Add(card, h)
        parts.frames = card
    else
        -- the hub shows and places frames for every module; the list here only says what there is
        local b = S.Button(p, width - 10, 32)
        S.Primary(b)
        b:SetText(L.UNLOCK)
        b:SetScript("OnClick", function() if GulliToolkit and GulliToolkit.Unlock then GulliToolkit.Unlock() end end)
        st:Add(b, 32)
        parts.unlock = b
        local list = CreateFrame("Frame", nil, p)
        local names = S.Text(list, 12, S.TEXT)
        names:SetPoint("TOPLEFT", 4, 0)
        names:SetWidth(width - 18)
        names:SetJustifyH("LEFT")
        names:SetSpacing(4)
        parts.names = names
        list:SetSize(width - 10, 60)
        st:Add(list, 60)
    end
    parts.scale = stepper(p, "scale", 10, percent)
    local card, h = S.CompactCard(p, width - 10, {
        { L.SEC_LOOK, { toggle("combatOnly"), toggle("countdown"), toggle("hideGame"),
                        { L.OPT_SCALE, L.OPT_SCALE_TIP, control = parts.scale, icon = ns.OPT_ICON.scale },
                        { L.OPT_ALPHA, L.OPT_ALPHA_TIP, control = stepper(p, "alpha", 10, percent), icon = ns.OPT_ICON.alpha } } },
        { ns.Text("FR_ITEMS"), { toggle("gearProcs"), toggle("potions"), toggle("fearWard") } },
    })
    st:Add(card, h)
    parts.settings = card
    local rows = {}
    for _, o in ipairs(ns.FRAMES) do
        rows[#rows + 1] = { ns.Text("FR_" .. o.key:upper()), L.SIZE_TIP, icon = ns.OPT_ICON[o.key], when = o.there,
                            control = stepper(p, "size_" .. o.key, 10, percent) }
    end
    local sizes, sh = S.CompactCard(p, width - 10, { { L.SEC_SIZE, rows } })
    st:Add(sizes, sh)
    parts.sizes = sizes
    return st:Height()
end

-- The class page: what the class rules ask, and every ability with a switch. It belongs to one
-- class and talent tab, so it is made anew when they change (ns.Refresh).
local LISTS = { "cooldowns", "debuffs", "procs" }
local function spell(key) return ns.KeyName(key) or "..." end
local function choiceRow(p, c)
    local key, up = c.key, c.key:upper()
    local label = c.values and ns.Text("CH_" .. up) or ns.Text("CH_" .. up):format(spell(c.spell))
    local row = { label, ns.Text("CH_" .. up .. "_TIP"), icon = ns.KeyIcon(c.spell or c.names[c.values[1]]), wide = true }
    if c.talent then row.when = function() return ns.Rules.Game.Talent(c.talent) ~= 0 end end
    if c.values then
        row.values, row.text = c.values, function(v) return spell(c.names[v]) end
    elseif c.step then
        row.control = stepper(p, key, c.step, function(v) return c.step < 1 and L.SEC:format(v) or ("%d"):format(v) end)
        return row
    end
    row[3], row[4] = function() return ns.db[key] end, function(v) ns.SetPref(key, v) end
    return row
end
local function classPage(p, width)
    local st = S.Stack(p)
    local sections = {}
    local choices = {}
    for _, c in ipairs(ns.ChoicesNow()) do choices[#choices + 1] = choiceRow(p, c) end
    if #choices > 0 then sections[1] = { ns.Text("FR_NEXT"), choices } end
    for _, frameKey in ipairs(LISTS) do
        local rows = {}
        for _, a in ipairs(ns.Abilities(frameKey)) do
            rows[#rows + 1] = { spell(a.key), L.ABILITY_TIP, function() return not ns.db.off[a.off] end,
                                function(v) ns.SetOff(a.off, not v) end, icon = ns.KeyIcon(a.key) }
        end
        if #rows > 0 then sections[#sections + 1] = { ns.Text("FR_" .. frameKey:upper()), rows } end
    end
    parts.class = nil
    st:Add(textLine(p, width, #sections > 0 and L.CLASS_INTRO or L.CLASS_NONE), 34)
    if #sections > 0 then
        local card, h = S.CompactCard(p, width - 10, sections)
        st:Add(card, h)
        parts.class = card
    end
    return st:Height()
end
local function classSign()
    local list = { tostring(ns.Class()), tostring(ns.Tree()) }
    for _, k in ipairs(LISTS) do for _, a in ipairs(ns.Abilities(k)) do list[#list + 1] = a.off .. "=" .. spell(a.key) end end
    return table.concat(list, " ")
end

-- The gear page: the trinkets' lists and their look, the weapon sets.
local slot = 13
local function keyRow(p, label, what, set)
    return { label, L.OPT_KEY_TIP, control = ns.KeyButton(p, what, set), icon = ns.OPT_ICON.trinketKey, wide = true }
end
local function listButton(parent, text, w, fn)
    local b = S.Button(parent, w, 28)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end
local function slotName(s) return L.TRINKET_SLOT:format(s == 13 and 1 or 2) end
local function trinketList(p, width)
    local T = ns.Trinkets
    local c = S.Card(p, L.SEC_TRINKET_LIST)
    local b = c.body
    local w = width - 2 * S.INSET
    parts.slotTabs = S.Tabs(b, { slotName(13), slotName(14) }, nil, function(i) slot = i + 12; ns.Refresh() end, 28)
    local auto = S.MiniSwitch(b)
    auto:SetPoint("TOPRIGHT", 0, 0)
    auto:SetScript("OnClick", function() ns.SetPref("autoTrinket" .. slot, not ns.db["autoTrinket" .. slot]) end)
    local word = S.Text(b, 12)
    word:SetPoint("RIGHT", auto, "LEFT", -4, 0)
    word:SetText(L.OPT_AUTOTRINKET)
    auto:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.OPT_AUTOTRINKET)
        GameTooltip:AddLine(L.OPT_AUTOTRINKET_TIP, 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    auto:SetScript("OnLeave", function() GameTooltip:Hide() end)
    parts.auto = auto
    local rows = {}
    for i = 1, T.LIST_MAX do
        local r = CreateFrame("Frame", nil, b)
        r:SetSize(w, 28)
        r:SetPoint("TOPLEFT", 0, -36 - (i - 1) * 30)
        r.pic = S.IconBox(r, 22)
        r.pic:SetPoint("LEFT", 2, 0)
        r.name = S.Text(r, 12)
        r.name:SetPoint("LEFT", 32, 0)
        r.name:SetWidth(w - 130)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.x = listButton(r, "x", 28, function() T.Remove(slot, i) end)
        r.x:SetPoint("RIGHT")
        r.down = listButton(r, "v", 28, function() T.Shift(slot, i, 1) end)
        r.down:SetPoint("RIGHT", r.x, "LEFT", -2, 0)
        r.up = listButton(r, "^", 28, function() T.Shift(slot, i, -1) end)
        r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0)
        rows[i] = r
    end
    parts.listRows = rows
    local none = S.Text(b, 12, S.MUTED)
    none:SetPoint("TOPLEFT", 4, -42)
    none:SetWidth(w - 8)
    none:SetJustifyH("LEFT")
    none:SetText(L.TRINKET_LIST_NONE)
    parts.listNone = none
    local function pickAdd(self)
        local items = {}
        local function offer(id, icon) items[#items + 1] = { text = T.Name(id), icon = icon, pick = function() T.Add(slot, id) end } end
        for _, s in ipairs({ 13, 14 }) do
            local id = ns.Gear.Worn(s)
            if id then offer(id, C_Item.GetItemIconByID(id)) end
        end
        for _, x in ipairs(ns.Gear.Trinkets(true)) do if #items < 18 then offer(x.id, x.icon) end end
        items[#items + 1] = { text = L.TRINKET_STOP, icon = "Interface\\Icons\\Spell_ChargeNegative", pick = function() T.Add(slot, T.STOP) end }
        S.PickMenu(self, items, 220)
    end
    parts.add = listButton(b, L.TRINKET_ADD, 130, pickAdd)
    parts.copy = listButton(b, L.TRINKET_COPY, 190, function(self)
        local items = {}
        for tab = 1, 3 do
            if tab ~= T.Tab() then
                items[#items + 1] = { text = L.TALENT_TAB:format(tab) , pick = function() T.Copy(tab) end }
            end
        end
        S.PickMenu(self, items, 190)
    end)
    parts.copy:SetPoint("LEFT", parts.add, "RIGHT", 8, 0)
    parts.trinketCard = c
    return c, c:Fit(36 + T.LIST_MAX * 30 + 32)
end
function parts.FillList()
    local T = ns.Trinkets
    local list = T.Lists()[slot]
    parts.auto:SetChecked(ns.db["autoTrinket" .. slot] == true)
    for i, r in ipairs(parts.listRows) do
        local id = list[i]
        r:SetShown(id ~= nil)
        if id == T.STOP then
            r.pic:SetIcon("Interface\\Icons\\Spell_ChargeNegative")
            r.name:SetText(L.TRINKET_STOP)
        elseif id then
            r.pic:SetIcon(C_Item.GetItemIconByID(id))
            r.name:SetText(T.Name(id))
        end
        r.up:SetEnabled(i > 1)
        r.down:SetEnabled(i < #list)
    end
    parts.listNone:SetShown(#list == 0)
    parts.add:ClearAllPoints()
    parts.add:SetPoint("TOPLEFT", 0, -40 - math.max(1, #list) * 30)
    parts.add:SetEnabled(#list < T.LIST_MAX)
end
local function gearPage(p, width)
    local st = S.Stack(p)
    local list, h = trinketList(p, width - 10)
    st:Add(list, h)
    local function text(prefix) return function(v) return ns.Text(prefix .. tostring(v):upper()) end end
    local function key(s) return function(k) ns.Trinkets.SetKey(s, k) end end
    local card, ch = S.CompactCard(p, width - 10, {
        { ns.Text("FR_TRINKETS"), { toggle("trinketEarly"), toggle("trinketReady"), toggle("trinketNames"), toggle("trinketColumn"),
            { L.OPT_TRINKETGAP, L.OPT_TRINKETGAP_TIP, control = stepper(p, "trinketGap", 2), icon = ns.OPT_ICON.trinketGap },
            { L.OPT_TRINKETOPEN, L.OPT_TRINKETOPEN_TIP, function() return ns.db.trinketOpen end, function(v) ns.SetPref("trinketOpen", v) end,
              values = { "click", "hover", "shift" }, text = text("OPEN_"), icon = ns.OPT_ICON.trinketOpen },
            toggle("trinketMount"),
            { L.OPT_MOUNTSLOT, L.OPT_MOUNTSLOT_TIP, function() return ns.db.trinketMountSlot end, function(v) ns.SetPref("trinketMountSlot", v) end,
              values = { 13, 14 }, text = slotName, icon = ns.OPT_ICON.trinketMount, when = function() return ns.db.trinketMount end },
            keyRow(p, L.KEY_OF:format(slotName(13)), "trinketKey13", key(13)), keyRow(p, L.KEY_OF:format(slotName(14)), "trinketKey14", key(14)) } },
        { L.SEC_WEAPONS, { { L.OPT_WEAPONKEY, L.OPT_WEAPONKEY_TIP, control = ns.KeyButton(p, "weaponKey", ns.Gear.SetKey), icon = ns.OPT_ICON.weaponKey, wide = true } } },
    })
    st:Add(card, ch)
    parts.cards[#parts.cards + 1] = card
    st:Add(textLine(p, width, L.WEAPONS_HINT), 30)
    for i = 1, 2 do
        parts.sets[i] = weaponRow(p, width - 10, i)
        st:Add(parts.sets[i], 34)
    end
    return st:Height()
end

local function onCards() return ns.Shown("cards") end
local function cardToggle(key, when)
    local row = toggle(key)
    row.when = when or onCards
    return row
end
local function cardsPage(p, width)
    local st = S.Stack(p)
    st:Add(textLine(p, width, L.CARDS_INTRO), 34)
    local card, h = S.CompactCard(p, width - 10, {
        { L.SEC_CARDS, { cardToggle("cardSeals"), cardToggle("cardAllSeals", function() return onCards() and ns.db.cardSeals end),
            cardToggle("cardWind"), cardToggle("cardExtra"), cardToggle("cardSpells"), cardToggle("cardMiss"),
            cardToggle("cardWeave", function() return onCards() and ns.Class() == "HUNTER" end) } },
        { L.SEC_CARDLOOK, { cardToggle("cardPlate"), { L.OPT_CARDTIME, L.OPT_CARDTIME_TIP, control = stepper(p, "cardTime", 0.5, function(v) return L.SEC:format(v) end),
            icon = ns.OPT_ICON.cardTime, when = onCards } } },
        { L.SEC_LOG, { cardToggle("cardLog") } },
    })
    st:Add(card, h)
    parts.cards[#parts.cards + 1] = card
    parts.log = textLine(p, width, "")
    st:Add(parts.log, 48)
    parts.reload = S.Button(p, 200, 28)
    parts.reload:SetText(L.RELOAD)
    parts.reload:SetScript("OnClick", function() ReloadUI() end)
    st:Add(parts.reload, 28)
    return st:Height()
end

local PRESETS = { "tank", "melee", "caster", "healer", "raidlead" }
local function bossPage(p, width)
    local st = S.Stack(p)
    local function tank() return ns.Marks.Tanks() end
    local function mark(key, when) local r = toggle(key); r.when = when; return r end
    local marks, mh = S.CompactCard(p, width - 10, {
        { L.SEC_MARKS, { mark("markExecute", function() return ns.Marks.ExecuteKey() ~= nil end),
            mark("markReady", function() return ns.Class() == "WARRIOR" end), mark("markLoose", tank), mark("markThreat", tank) } },
        { ns.Text("FR_RANGE"), { mark("rangeNoPvp", function() return ns.Reach.There() end) } },
    })
    st:Add(marks, mh)
    parts.cards[#parts.cards + 1] = marks
    st:Add(textLine(p, width, L.BOSS_INTRO), 34)
    local pick = S.Button(p, 220, 28)
    pick:SetText(L.BOSS_PRESET)
    pick:SetScript("OnClick", function(self)
        local items = {}
        for _, name in ipairs(PRESETS) do
            items[#items + 1] = { text = ns.Text("PRESET_" .. name:upper()), pick = function() ns.Boss.Preset(name) end }
        end
        S.PickMenu(self, items, 220)
    end)
    st:Add(pick, 28)
    local rows = {}
    for _, e in ipairs(ns.Rules.BOSS) do
        rows[#rows + 1] = { ns.Boss.Name(e), ns.Boss.Names(e), function() return ns.Boss.Picked(e) end,
                            function(v) ns.Boss.Pick(e.key, v) end, icon = ns.SpellIconOf(e.spell) }
    end
    local card, h = S.CompactCard(p, width - 10, { { ns.Text("FR_BOSS"), rows } })
    st:Add(card, h)
    parts.cards[#parts.cards + 1] = card
    return st:Height()
end

-- The sound page: a sound for each event, or a file of the player's own.
local function soundName(v)
    if v == "" then return L.SOUND_NONE end
    return v:match("^own:(.*)$") or ns.Text("SOUND_" .. v:upper())
end
local function soundsPage(p, width)
    local st = S.Stack(p)
    st:Add(textLine(p, width, L.SOUNDS_INTRO), 34)
    local rows = {}
    for _, key in ipairs(ns.SOUND_EVENTS) do
        local b = S.Button(p, 190, 28)
        b:SetScript("OnClick", function(self)
            local items = {}
            for _, v in ipairs(ns.SOUND_ORDER) do
                items[#items + 1] = { text = soundName(v), on = ns.db[key] == v, pick = function() ns.SetPref(key, v); ns.Play(ns.SoundOf(key)) end }
            end
            local own = ns.Str(strtrim(parts.own:GetText() or ""))
            if own and own:match("^[%w_%-%. ]+$") then
                items[#items + 1] = { text = own, on = ns.db[key] == "own:" .. own, pick = function() ns.SetPref(key, "own:" .. own); ns.Play(ns.SoundOf(key)) end }
            end
            S.PickMenu(self, items, 190)
        end)
        function b:Refresh() self:SetText(soundName(ns.db[key])) end
        rows[#rows + 1] = { ns.Text("OPT_" .. key:upper()), ns.Text("OPT_" .. key:upper() .. "_TIP"), control = b, icon = ns.OPT_ICON[key], wide = true }
    end
    local card, h = S.CompactCard(p, width - 10, { { L.SEC_SOUND, rows } })
    st:Add(card, h)
    parts.cards[#parts.cards + 1] = card
    st:Add(textLine(p, width, L.SOUND_OWN), 48)
    parts.own = S.Edit(p, width - 10, 28)
    for _, key in ipairs(ns.SOUND_EVENTS) do
        local own = ns.db[key]:match("^own:(.*)$")
        if own then parts.own:SetText(own) end
    end
    st:Add(parts.own, 28)
    return st:Height()
end

local MAKERS = { framesPage, classPage, gearPage, cardsPage, bossPage, soundsPage }
local pages, current = {}, 1
local function showPage(i)
    current = i
    for k, page in pairs(pages) do page:SetShown(k == i) end
    if not pages[i] then
        local width = frame.inner[1]
        local page = S.ScrollPage(frame.body, width)
        page:SetPoint("TOPLEFT", 0, -38)
        page:SetPoint("BOTTOMRIGHT")
        page:SetContent(MAKERS[i](page.inner, width))
        pages[i] = page
        if i == 2 then parts.sign = classSign() end
    end
    parts.page = pages[i]
end
function ns.ShowTab(i)
    ns.Window()
    parts.tabs:Select(i)
end

local function build()
    parts.steppers, parts.sets, parts.cards = {}, {}, {}
    frame = S.Window("GulliCombatFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    parts.tabs = S.PageTabs(frame.body, { L.TAB_FRAMES, L.TAB_CLASS, L.TAB_GEAR, L.TAB_CARDS, L.TAB_ENEMIES, L.TAB_SOUNDS }, nil, function(i)
        showPage(i)
        ns.Refresh()
    end, nil, { S.TAB.settings, ns.OPT_ICON.cooldowns, ns.OPT_ICON.trinkets, ns.OPT_ICON.cards, ns.OPT_ICON.boss, ns.OPT_ICON.soundProc })
    showPage(1)
    frame:HookScript("OnShow", function() ns.Refresh() end)
end

function ns.Refresh()
    if not frame then return end
    if current == 2 and frame:IsShown() and parts.sign ~= classSign() then
        -- another talent tab, or a name the client had to load
        pages[2]:Hide()
        pages[2] = nil
        showPage(2)
    end
    for _, c in ipairs({ parts.frames or false, parts.settings, parts.sizes, parts.class or false, unpack(parts.cards) }) do
        if c then c.grid:Refresh() end
    end
    if parts.listRows then parts.FillList() end
    if parts.log then
        local state = ns.Log.State()
        parts.log:SetText(ns.Text("LOG_" .. state:upper()))
        parts.reload:SetShown(state == "reload")
    end
    for _, r in ipairs(parts.sets) do r:Refresh() end
    if parts.names then
        local on, off = {}, {}
        for _, o in ipairs(ns.FRAMES) do
            if o.there() then table.insert(ns.Shown(o.key) and on or off, ns.Text("FR_" .. o.key:upper())) end
        end
        parts.names:SetText(L.ON_NOW:format(#on > 0 and table.concat(on, ", ") or L.NOTHING) .. "\n"
            .. L.OFF_NOW:format(#off > 0 and table.concat(off, ", ") or L.NOTHING))
    end
end

function ns.Window()
    if not frame and ns.db then build() end
    return frame
end
function ns.Toggle()
    if not ns.db then return end
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end
function ns.Parts() return parts end

-- What other addons may ask (api 1): is this module there, so Reminders leaves the hawks to it.
GulliCombat = { api = 1, HasHawks = function() return true end }
