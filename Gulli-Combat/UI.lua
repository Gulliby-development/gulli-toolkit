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
    local key = ns.cdb and ns.cdb.weaponKey
    b:SetText(b.capturing and L.KEY_PRESS or (key and (GetBindingText and GetBindingText(key) or key)) or L.KEY_NONE)
end
function ns.KeyButton(parent)
    local b = S.Button(parent, 150, 28)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function(self, mouse)
        if self.capturing and MOUSE[mouse] then
            ns.Gear.SetKey(mods() .. MOUSE[mouse])
            capture(self, false)
        elseif mouse == "RightButton" then
            ns.Gear.SetKey(nil)
            capture(self, false)
        elseif mouse == "LeftButton" then capture(self, not self.capturing) end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if not self.capturing then return end
        ns.Gear.SetKey(mods() .. (delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"))
        capture(self, false)
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIER[key] then return end
        if key ~= "ESCAPE" then ns.Gear.SetKey(mods() .. key) end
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
        { L.SEC_SOUND, { toggle("soundProc"), toggle("soundDrop") } },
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

local function weaponsPage(p, width)
    local st = S.Stack(p)
    st:Add(textLine(p, width, L.WEAPONS_HINT), 34)
    local card, h = S.CompactCard(p, width - 10, {
        { L.SEC_WEAPONS, { { L.OPT_WEAPONKEY, L.OPT_WEAPONKEY_TIP, control = ns.KeyButton(p), icon = ns.OPT_ICON.weaponKey, wide = true } } },
    })
    st:Add(card, h)
    parts.keyCard = card
    for i = 1, 2 do
        parts.sets[i] = weaponRow(p, width - 10, i)
        st:Add(parts.sets[i], 34)
    end
    return st:Height()
end

local MAKERS = { framesPage, classPage, weaponsPage }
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
    parts.steppers, parts.sets = {}, {}
    frame = S.Window("GulliCombatFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    parts.tabs = S.PageTabs(frame.body, { L.TAB_FRAMES, L.TAB_CLASS, L.TAB_WEAPONS }, nil, function(i)
        showPage(i)
        ns.Refresh()
    end, nil, { S.TAB.settings, ns.OPT_ICON.cooldowns, ns.OPT_ICON.weapons })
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
    for _, c in ipairs({ parts.frames or false, parts.settings, parts.sizes, parts.class or false, parts.keyCard or false }) do
        if c then c.grid:Refresh() end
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
