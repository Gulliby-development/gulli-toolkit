-- The window: which frames there are and how to place them, how they behave, the weapon sets and the
-- sounds. With the hub the frames are switched on in its Unlock mode; alone, right here.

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

local function build()
    frame = S.Window("GulliCombatFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    local body = frame.body
    local width = frame.inner[1]
    local page = S.ScrollPage(body, width)
    page:SetAllPoints(body)
    local p = page.inner
    local st = S.Stack(p)

    local intro = S.Text(p, 12, S.MUTED)
    intro:SetWidth(width - 10)
    intro:SetJustifyH("LEFT")
    intro:SetText(ns.alone and L.INTRO_ALONE or L.INTRO)
    st:Add(intro, 34)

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
        list:SetSize(width - 10, 44)
        st:Add(list, 44)
    end

    local scale = S.Stepper(p, function() return ns.db.scale end, function(v) ns.SetPref("scale", v) end, 10, ns.SCALE_MIN, ns.SCALE_MAX,
        function(v) return ("%d%%"):format(v) end, 120)
    local card, h = S.CompactCard(p, width - 10, {
        { L.SEC_LOOK, { toggle("combatOnly"), toggle("countdown"), toggle("hideGame"),
                        { L.OPT_SCALE, L.OPT_SCALE_TIP, control = scale, icon = ns.OPT_ICON.scale } } },
        { L.SEC_SOUND, { toggle("soundProc"), toggle("soundDrop") } },
        { L.SEC_WEAPONS, { { L.OPT_WEAPONKEY, L.OPT_WEAPONKEY_TIP, control = ns.KeyButton(p), icon = ns.OPT_ICON.weaponKey, wide = true } } },
    })
    st:Add(card, h)
    parts.settings, parts.scale = card, scale
    local hint = S.Text(p, 12, S.MUTED)
    hint:SetWidth(width - 10)
    hint:SetJustifyH("LEFT")
    hint:SetText(L.WEAPONS_HINT)
    st:Add(hint, 32)
    parts.sets = {}
    for i = 1, 2 do
        parts.sets[i] = weaponRow(p, width - 10, i)
        st:Add(parts.sets[i], 34)
    end
    page:SetContent(st:Height())
    parts.page = page
    frame:HookScript("OnShow", function() ns.Refresh() end)
end

function ns.Refresh()
    if not frame then return end
    for _, c in ipairs({ parts.frames or false, parts.settings }) do if c then c.grid:Refresh() end end
    if parts.scale.Refresh then parts.scale:Refresh() end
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
