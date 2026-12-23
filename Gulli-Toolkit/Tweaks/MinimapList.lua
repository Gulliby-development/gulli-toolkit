-- Minimap buttons: the buttons other addons put round the minimap go into one list behind one
-- button of ours. A row shows the addon's icon and name, its tooltip is the addon's own, and a
-- click on it goes to the addon's button. Our own Gulli buttons and the game's stay where they are.
-- Switching the tweak off gives every button its place back.

local _, ns = ...

local active, listener
local holder, panel, mapButton
local collected = {}   -- button -> what it had: parent, points, scale, strata, level, alpha, methods
local names = {}       -- button -> the name shown
local rows = {}
local parked
local titles

local ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local ROW_H, ROW_W, PER_COLUMN = 26, 190, 14

-- Other addons that gather minimap buttons: with one of them loaded we take nothing.
ns.MML_OTHERS = { "MinimapButtonButton", "MBB", "MiniMapDroplist", "MinimapButtonBag", "HidingBar",
                  "ButtonBin", "MinimapButtonFrame", "Mappy" }

-- The game's own buttons and the pins of map addons: never ours to take.
local SKIP_EXACT = {
    GameTimeFrame = true, TimeManagerClockButton = true, QueueStatusMinimapButton = true,
    GarrisonLandingPageMinimapButton = true, ExpansionLandingPageMinimapButton = true,
    AddonCompartmentFrame = true, HelpOpenTicketButton = true, HelpOpenWebTicketButton = true,
    FeedbackUIButton = true, MinimapBackdrop = true, MinimapCluster = true,
}
local SKIP_PREFIX = { "Gulli", "MiniMap", "Minimap", "GameTime", "TimeManager", "QueueStatus",
    "GarrisonLandingPage", "ExpansionLandingPage", "LFGMinimap", "BattlefieldMinimap",
    "AddonCompartment", "SexyMap", "MinimapButtonButton", "MBB", "HidingBar" }
local SKIP_FIND = { "Pin", "Questie", "HandyNotes", "GatherMate", "TomTom", "Arrow", "Ping",
    "Blip", "Node", "Icon%d+$" }

local plain = ns.Game.Plain
local secret = ns.Game.Secret

local function plainName(f)
    if type(f) ~= "table" or not f.GetName then return nil end
    local ok, n = pcall(f.GetName, f)
    n = ok and plain(n)
    if type(n) ~= "string" or n == "" then return nil end
    return n
end

local function locked()
    if not InCombatLockdown then return false end
    local ok, v = pcall(InCombatLockdown)
    return not ok or secret(v) or v == true
end

local function protected(f)
    if not f.IsProtected then return false end
    local ok, v = pcall(f.IsProtected, f)
    return not ok or secret(v) or v == true
end

local function loaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
    if not f then return false end
    local ok, v = pcall(f, name)
    return ok and v == true
end

-- The name of a loaded addon that gathers minimap buttons, or nil.
function ns.MinimapOtherCollector()
    for _, n in ipairs(ns.MML_OTHERS) do
        if loaded(n) then return n end
    end
end

function ns.MinimapSkipName(name)
    if type(name) ~= "string" then return true end
    if SKIP_EXACT[name] then return true end
    -- LibDBIcon's buttons are what we are here for, whatever their addon is called.
    if name:find("^LibDBIcon10_") then return name:find("^LibDBIcon10_Gulli") ~= nil end
    for _, p in ipairs(SKIP_PREFIX) do
        if name:sub(1, #p) == p then return true end
    end
    for _, p in ipairs(SKIP_FIND) do
        if name:find(p) then return true end
    end
    return false
end

local function size(f)
    if not f.GetWidth then return 0, 0 end
    local ok, w, h = pcall(function() return f:GetWidth(), f:GetHeight() end)
    w, h = ok and plain(w), ok and plain(h)
    if type(w) ~= "number" or type(h) ~= "number" then return 0, 0 end
    return w, h
end

local function script(f, name)
    if not f.GetScript then return nil end
    local ok, fn = pcall(f.GetScript, f, name)
    return ok and fn or nil
end

local function isOurs(f)
    if f == holder or f == panel or f == mapButton then return true end
    for _, r in ipairs(rows) do if f == r then return true end end
    return false
end

-- A button another addon put at the minimap: named, clickable, the size of a minimap button,
-- and not one of the game's, ours or a map addon's pins.
function ns.MinimapCandidate(f)
    if type(f) ~= "table" or collected[f] or isOurs(f) then return false end
    if f.IsForbidden and f:IsForbidden() then return false end
    local name = plainName(f)
    if not name or ns.MinimapSkipName(name) then return false end
    local button = f.IsObjectType and f:IsObjectType("Button")
    if not button and not script(f, "OnClick") and not script(f, "OnMouseUp") then return false end
    local w, h = size(f)
    if w < 16 or w > 64 or h < 16 or h > 64 then return false end
    if protected(f) then return false end
    return true
end

-- A LibDataBroker object behind a LibDBIcon button.
local function broker(f)
    local o = rawget(f, "dataObject")
    if type(o) == "table" then return o end
    local name = plainName(f)
    local key = name and name:match("^LibDBIcon10_(.+)$")
    local lib = key and rawget(_G, "LibStub") and LibStub("LibDataBroker-1.1", true)
    if lib and lib.GetDataObjectByName then
        local ok, obj = pcall(lib.GetDataObjectByName, lib, key)
        if ok and type(obj) == "table" then return obj end
    end
end

local function clean(s)
    s = plain(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return s ~= "" and s or nil
end

local function key(s) return (s or ""):lower():gsub("[^%w]", "") end

-- Folder name (letters and digits only, lower case) -> the addon's title.
local function titleMap()
    if titles then return titles end
    titles = {}
    local A = C_AddOns
    local count = (A and A.GetNumAddOns) or rawget(_G, "GetNumAddOns")
    local info = (A and A.GetAddOnInfo) or rawget(_G, "GetAddOnInfo")
    if not count or not info then return titles end
    local ok, n = pcall(count)
    for i = 1, ok and tonumber(n) or 0 do
        local ok2, folder, title = pcall(info, i)
        if ok2 and type(folder) == "string" then
            titles[key(folder)] = clean(title) or folder
        end
    end
    return titles
end

-- The name a row shows: the addon's title when the button's name gives its folder, else the
-- button's name without the words every minimap button has.
function ns.MinimapButtonName(f)
    if names[f] then return names[f] end
    local raw = plainName(f) or "?"
    local guess = raw:gsub("^LibDBIcon10_", ""):gsub("^MinimapButton_", "")
    guess = guess:gsub("_?[Mm]ini[Mm]ap[Bb]utton$", ""):gsub("_?[Mm]ini[Mm]ap$", ""):gsub("_?[Bb]utton$", "")
    local t = titleMap()
    local shown = t[key(guess)]
    if not shown then
        local k = key(guess)
        for folder, title in pairs(t) do
            if #folder >= 4 and #k >= 4 and (folder:find(k, 1, true) == 1 or k:find(folder, 1, true) == 1) then
                shown = title; break
            end
        end
    end
    if not shown then
        shown = guess:gsub("_", " "):gsub("(%l)(%u)", "%1 %2")
        if shown == "" then shown = raw end
    end
    names[f] = shown
    return shown
end

local function texturePath(t)
    if type(t) ~= "table" or not t.GetTexture then return nil end
    local ok, p = pcall(t.GetTexture, t)
    p = ok and plain(p)
    if p == nil or p == 136430 or p == 136467 then return nil end
    if type(p) == "string" then
        local low = p:lower()
        if low:find("trackingborder", 1, true) or low:find("ui%-minimap%-background")
            or low:find("tempportraitalphamask", 1, true) or low:find("minimap\\minimap", 1, true) then
            return nil
        end
    end
    return p
end

-- The addon's picture: the broker's icon, else the button's icon texture, else its first artwork.
function ns.MinimapButtonIcon(f)
    local o = broker(f)
    if o and plain(o.icon) then return o.icon end
    for _, k in ipairs({ "icon", "Icon", "texture", "Texture" }) do
        local p = texturePath(rawget(f, k))
        if p then return p end
    end
    local name = plainName(f)
    if name then
        local p = texturePath(rawget(_G, name .. "Icon")) or texturePath(rawget(_G, name .. "IconTexture"))
        if p then return p end
    end
    if f.GetRegions then
        local ok, regs = pcall(function() return { f:GetRegions() } end)
        for _, r in ipairs(ok and regs or {}) do
            if r.GetObjectType and r:GetObjectType() == "Texture" and r.GetDrawLayer and r:GetDrawLayer() == "ARTWORK" then
                local p = texturePath(r)
                if p then return p end
            end
        end
    end
    return UNKNOWN
end

local function noop() end
local TAKEN = { "SetPoint", "ClearAllPoints", "SetParent", "SetFrameStrata", "SetFrameLevel", "SetAlpha", "SetScale" }

-- The real methods: a taken button's own fields are our no-ops.
local function real(f, m)
    local mt = getmetatable(f)
    local idx = mt and mt.__index
    local fn = type(idx) == "table" and idx[m] or nil
    if type(fn) ~= "function" and type(idx) == "function" then fn = idx(f, m) end
    return fn or noop
end

local function call(f, m, ...)
    local ok = pcall(real(f, m), f, ...)
    return ok
end

local function tuck(f)
    if not collected[f] or f == parked or not holder then return end
    call(f, "SetParent", holder)
    call(f, "ClearAllPoints")
    call(f, "SetPoint", "CENTER", holder, "CENTER", 0, 0)
    call(f, "SetAlpha", collected[f].alpha or 1)
end

local function take(f)
    if collected[f] or locked() or protected(f) then return false end
    local s = { methods = {}, points = {} }
    local function get(m) local ok, v = pcall(f[m], f); return ok and v or nil end
    s.parent, s.scale, s.alpha = get("GetParent"), get("GetScale"), get("GetAlpha")
    s.strata, s.level = get("GetFrameStrata"), get("GetFrameLevel")
    local n = tonumber(get("GetNumPoints")) or 0
    for i = 1, n do
        local ok, p = pcall(function() return { f:GetPoint(i) } end)
        if ok then s.points[#s.points + 1] = p end
    end
    for _, m in ipairs(TAKEN) do s.methods[m] = rawget(f, m) end
    collected[f] = s
    -- Addons place their buttons again (LibDBIcon on a minimap change): those calls do nothing now.
    for _, m in ipairs(TAKEN) do rawset(f, m, noop) end
    tuck(f)
    return true
end

local function release(f)
    local s = collected[f]
    if not s then return end
    collected[f] = nil
    for _, m in ipairs(TAKEN) do rawset(f, m, s.methods[m]) end
    call(f, "SetParent", s.parent or Minimap)
    if s.scale then call(f, "SetScale", s.scale) end
    if s.alpha then call(f, "SetAlpha", s.alpha) end
    if s.strata then call(f, "SetFrameStrata", s.strata) end
    if s.level then call(f, "SetFrameLevel", s.level) end
    call(f, "ClearAllPoints")
    for _, p in ipairs(s.points) do pcall(f.SetPoint, f, unpack(p)) end
end

function ns.MinimapReleaseAll()
    if parked then parked = nil end
    local list = {}
    for f in pairs(collected) do list[#list + 1] = f end
    for _, f in ipairs(list) do release(f) end
end

local function parents()
    local out = {}
    for _, n in ipairs({ "Minimap", "MinimapBackdrop", "MinimapCluster", "MiniMapTracking" }) do
        local p = rawget(_G, n)
        if type(p) == "table" then out[#out + 1] = p end
    end
    return out
end

-- Takes every button another addon put at the minimap. `from` replaces the frames looked in (tests).
function ns.MinimapScan(from)
    if not active or locked() then return 0 end
    if ns.MinimapOtherCollector() then
        ns.MinimapReleaseAll()
        return 0
    end
    local n = 0
    local lib = rawget(_G, "LibStub") and LibStub("LibDBIcon-1.0", true)
    if not from and lib and lib.GetButtonList and lib.GetMinimapButton then
        local ok, list = pcall(lib.GetButtonList, lib)
        for _, name in ipairs(ok and type(list) == "table" and list or {}) do
            local ok2, b = pcall(lib.GetMinimapButton, lib, name)
            if ok2 and ns.MinimapCandidate(b) and take(b) then n = n + 1 end
        end
    end
    for _, p in ipairs(from or parents()) do
        if p.GetChildren then
            local ok, kids = pcall(function() return { p:GetChildren() } end)
            for _, f in ipairs(ok and kids or {}) do
                if ns.MinimapCandidate(f) and take(f) then n = n + 1 end
            end
        end
    end
    -- A button its addon moved back by the real method goes back into the list.
    for f in pairs(collected) do tuck(f) end
    return n
end

-- The rows of the list: the buttons taken that their addon shows, by name.
function ns.MinimapEntries()
    local out = {}
    for f in pairs(collected) do
        local ok, shown = pcall(f.IsShown, f)
        if ok and shown then out[#out + 1] = f end
    end
    table.sort(out, function(a, b) return ns.Game.Fold(ns.MinimapButtonName(a)) < ns.Game.Fold(ns.MinimapButtonName(b)) end)
    return out
end

-- A click on a row goes to the addon's button. The button lies under the row meanwhile, so a
-- menu the addon opens at its button opens at the list.
function ns.MinimapForward(f, mouse, row)
    if not f or not collected[f] then return false end
    if row and not locked() then
        if parked and parked ~= f then local p = parked; parked = nil; tuck(p) end
        parked = f
        call(f, "SetParent", row)
        call(f, "ClearAllPoints")
        call(f, "SetPoint", "CENTER", row, "CENTER", 0, 0)
        call(f, "SetAlpha", 0)
        if row.GetFrameLevel then call(f, "SetFrameLevel", math.max(0, (row:GetFrameLevel() or 1) - 1)) end
    end
    if f.IsObjectType and f:IsObjectType("Button") and f.Click and not (locked() and protected(f)) then
        return (pcall(f.Click, f, mouse))
    end
    local done = false
    for _, s in ipairs({ "OnMouseDown", "OnClick", "OnMouseUp" }) do
        local fn = script(f, s)
        if fn then pcall(fn, f, mouse, s == "OnClick" or nil); done = true end
    end
    local o = broker(f)
    if not done and o and type(o.OnClick) == "function" then
        pcall(o.OnClick, f, mouse); done = true
    end
    return done
end

local function tipFor(row, f)
    local o = broker(f)
    if GameTooltip and o and type(o.OnTooltipShow) == "function" then
        GameTooltip:SetOwner(row, "ANCHOR_LEFT")
        pcall(o.OnTooltipShow, GameTooltip)
        GameTooltip:Show()
        return
    end
    if o and type(o.OnEnter) == "function" then pcall(o.OnEnter, row); return end
    local fn = script(f, "OnEnter")
    if fn then
        pcall(fn, f)
        if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() then
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("RIGHT", row, "LEFT", -4, 0)
        end
    end
end

local function untip(f)
    local fn = script(f, "OnLeave")
    if fn then pcall(fn, f) end
    local o = broker(f)
    if o and type(o.OnLeave) == "function" then pcall(o.OnLeave, f) end
    if GameTooltip then GameTooltip:Hide() end
end

local function row(i)
    if rows[i] then return rows[i] end
    local S = ns.Skin
    local r = CreateFrame("Button", nil, panel)
    r:SetSize(ROW_W, ROW_H)
    r:RegisterForClicks("AnyUp")
    r.hi = r:CreateTexture(nil, "BACKGROUND")
    r.hi:SetAllPoints()
    r.hi:SetColorTexture(1, 1, 1, 0.08)
    r.hi:Hide()
    r.icon = S.IconBox(r, ROW_H - 6)
    r.icon:SetPoint("LEFT", 4, 0)
    r.text = S.Text(r, 12, S.TEXT)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetJustifyH("LEFT")
    if r.text.SetWordWrap then r.text:SetWordWrap(false) end
    r:SetScript("OnEnter", function(self) self.hi:Show(); tipFor(self, self.btn) end)
    r:SetScript("OnLeave", function(self) self.hi:Hide(); untip(self.btn) end)
    r:SetScript("OnClick", function(self, mouse) ns.MinimapForward(self.btn, mouse, self) end)
    rows[i] = r
    return r
end

local function setIcon(box, path)
    if box.SetIcon then box:SetIcon(path) elseif box.icon and box.icon.SetTexture then box.icon:SetTexture(path)
    elseif box.SetTexture then box:SetTexture(path) end
end

local function place()
    if not panel or not mapButton then return end
    panel:ClearAllPoints()
    local x, y = mapButton:GetCenter()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    x, y, w, h = tonumber(plain(x)) or 0, tonumber(plain(y)) or 0, tonumber(plain(w)) or 0, tonumber(plain(h)) or 0
    local right, top = x > w / 2, y > h / 2
    local v, hz = top and "TOP" or "BOTTOM", right and "RIGHT" or "LEFT"
    panel:SetPoint(v .. hz, mapButton, (top and "BOTTOM" or "TOP") .. (right and "LEFT" or "RIGHT"), 0, 0)
end

local function fill()
    local L = ns.L
    local list = ns.MinimapEntries()
    for _, r in ipairs(rows) do r:Hide(); r.btn = nil end
    local other = ns.MinimapOtherCollector()
    if #list == 0 then
        panel.empty:SetText(other and L.MML_OTHER:format(other) or L.MML_EMPTY)
        panel.empty:Show()
        panel:SetSize(ROW_W + 16, 40 + 28)
        return
    end
    panel.empty:Hide()
    local cols = math.ceil(#list / PER_COLUMN)
    local per = math.ceil(#list / cols)
    for i, f in ipairs(list) do
        local r = row(i)
        r.btn = f
        setIcon(r.icon, ns.MinimapButtonIcon(f))
        r.text:SetText(ns.MinimapButtonName(f))
        local c, k = math.floor((i - 1) / per), (i - 1) % per
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", panel, "TOPLEFT", 8 + c * ROW_W, -32 - k * ROW_H)
        r:Show()
    end
    panel:SetSize(cols * ROW_W + 16, 40 + per * ROW_H)
end

local function buildPanel()
    if panel then return panel end
    local S, L = ns.Skin, ns.L
    panel = CreateFrame("Frame", "GulliToolkitMinimapListPanel", UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    S.Box(panel, S.BG, S.EDGE, S.R_LG)
    panel.title = S.Text(panel, 12, S.GOLD, nil, "bold")
    panel.title:SetPoint("TOPLEFT", 10, -9)
    panel.title:SetPoint("RIGHT", -10, 0)
    panel.title:SetJustifyH("LEFT")
    if panel.title.SetWordWrap then panel.title:SetWordWrap(false) end
    panel.title:SetText(L.MML_TITLE)
    panel.empty = S.Text(panel, 12, S.MUTED)
    panel.empty:SetPoint("TOPLEFT", 10, -34)
    panel.empty:SetPoint("RIGHT", -10, 0)
    panel.empty:SetJustifyH("LEFT")
    panel:SetScript("OnHide", function()
        if parked then local p = parked; parked = nil; tuck(p) end
    end)
    panel:Hide()
    if UISpecialFrames then
        local listed = false
        for _, n in ipairs(UISpecialFrames) do if n == "GulliToolkitMinimapListPanel" then listed = true end end
        if not listed then table.insert(UISpecialFrames, "GulliToolkitMinimapListPanel") end
    end
    return panel
end

function ns.MinimapListToggle(show)
    if not active then return end
    buildPanel()
    if show == nil then show = not panel:IsShown() end
    if not show then panel:Hide(); return end
    ns.MinimapScan()
    titles = nil
    local S = ns.Skin
    if S.UIScale then panel:SetScale(S.UIScale()) end
    fill()
    place()
    panel:Show()
end

local function angle(get)
    local a = tonumber(get and get("angle"))
    if a then return a end
    local S = ns.Skin
    return (ns.FreeAngle and ns.FreeAngle(S.MapStep(1))) or 225
end

local function placeButton(a)
    local S = ns.Skin
    local x, y = S.MapOffset(a, S.MapRadius(1), S.MapSquare())
    mapButton:ClearAllPoints()
    mapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function buildButton(get)
    local S, L = ns.Skin, ns.L
    if not mapButton then
        mapButton = S.MapButton({
            name = "GulliToolkitMinimapList", icon = ICON,
            click = function() ns.MinimapListToggle() end,
            drag = function(a)
                placeButton(a)
                ns.SetTweakOpt("minimapList", "angle", a)
            end,
            tip = function()
                return { { title = L.MML_TITLE }, { text = L.MML_COUNT:format(#ns.MinimapEntries()) },
                         { text = L.MML_CLICK }, { text = L.MML_DRAG } }
            end,
        })
    end
    placeButton(angle(get))
    mapButton:Show()
end

local function onEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if panel and panel:IsShown() then panel:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.MinimapScan()
    end
end

local frame
local function later(t)
    if C_Timer and C_Timer.After then C_Timer.After(t, function() ns.MinimapScan() end) end
end

ns.AddTweak({
    key = "minimapList", group = "ui", icon = ICON,
    enable = function(get)
        active = true
        titles = nil
        if not frame then
            frame = CreateFrame("Frame")
            frame:SetScript("OnEvent", onEvent)
        end
        ns.TweakListen(frame, "PLAYER_REGEN_DISABLED")
        ns.TweakListen(frame, "PLAYER_REGEN_ENABLED")
        if not holder then
            holder = CreateFrame("Frame", nil, UIParent)
            holder:SetSize(1, 1)
            holder:SetPoint("CENTER")
        end
        holder:Hide()
        buildButton(get)
        -- Addons make their buttons at login and a while after: look again a few times.
        ns.MinimapScan()
        for _, t in ipairs({ 2, 8, 20 }) do later(t) end
        local lib = rawget(_G, "LibStub") and LibStub("LibDBIcon-1.0", true)
        if lib and lib.RegisterCallback then
            listener = listener or {}
            pcall(lib.RegisterCallback, listener, "LibDBIcon_IconCreated", function() later(0.1) end)
        end
    end,
    changed = function(opt, value)
        if opt == "angle" and mapButton and tonumber(value) then placeButton(tonumber(value)) end
    end,
    disable = function()
        active = false
        if frame then frame:UnregisterAllEvents() end
        if panel then panel:Hide() end
        if mapButton then mapButton:Hide() end
        local lib = rawget(_G, "LibStub") and LibStub("LibDBIcon-1.0", true)
        if listener and lib and lib.UnregisterCallback then
            pcall(lib.UnregisterCallback, listener, "LibDBIcon_IconCreated")
        end
        -- The buttons go back to the minimap; a fight waits for its end.
        local S = ns.Skin
        if S and S.AfterCombat then S.AfterCombat("minimapList", function()
            if not active then ns.MinimapReleaseAll() end
        end) else ns.MinimapReleaseAll() end
    end,
})
