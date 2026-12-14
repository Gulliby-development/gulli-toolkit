-- The strip over the bags: while the bags show and a crate in them can be filled from the bags,
-- a slim panel stands over them with the count ("3 of 12") and one button that fills the next
-- crate. The game lets an addon use a bag item only from the player's click, so the button is a
-- secure item button and one click fills one crate; nothing fills from an event or a timer.
-- What it shows comes from ns.StripView (Core.lua). The secure button lies on UIParent over the
-- strip's own button and changes only out of combat; it hides itself when a fight starts.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local STRIP_W, STRIP_H = 320, 46
local strip, fillBtn
local inCombat = ns.Game.InCombat

-- ---------- are the bags open ----------
-- A bag addon replaces the game's bag windows, each in its own way, and we know none by name:
-- its window is found by what every bag window has, item buttons of the worn bags that show
-- on the screen (found once, then only asked whether it shows). A game bag window counts only
-- while it is really on the screen: a bag addon may keep the game's windows "shown" under a
-- hidden parent or without alpha.

local sawGame = false  -- one of the game's own bag windows was on the screen at least once
local guess = false    -- no window known: what the game's open and close calls say
local addonBag         -- a bag addon's window
local look = false     -- the bags may have opened: worth a search for the addon's window
local sawPhantom, dismissed = false, false
local hookedWin = {}

local function gameBags()
    local list = {}
    if ContainerFrameCombinedBags then list[#list + 1] = ContainerFrameCombinedBags end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then list[#list + 1] = f end
    end
    return list
end

local function num(v) return type(v) == "number" and v or nil end
local function px(f, v) -- a frame's own length in screen pixels
    local sc = f.GetEffectiveScale and num(f:GetEffectiveScale()) or 1
    return num(v) and v * sc or nil
end

-- Whether a frame is really on the screen: visible with its parents, not transparent, not moved away.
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

-- A bag bar's slot buttons (the game's, or an action bar addon's) answer GetBagID too, and that
-- bar is always on the screen: never take it for a bag window. A real bag window holds the
-- slots of its bags, many more buttons than a bag bar ever has (backpack, four bags, reagent bag).
local BAG_BAR_NAMES = { "^MainMenuBarBackpackButton", "^CharacterBag%d+Slot", "^CharacterReagentBag%d+Slot", "^BagsBar", "^MicroButtonAndBagsBar" }
ns.BAG_WINDOW_MIN = 8

local function barName(f)
    local name = f.GetName and f:GetName()
    if type(name) ~= "string" then return false end
    for _, pat in ipairs(BAG_BAR_NAMES) do if name:find(pat) then return true end end
    return false
end

-- An item button of a worn bag that shows.
local function bagButton(f)
    if type(f) ~= "table" then return false end
    if f.IsForbidden and f:IsForbidden() == true then return false end
    local get = f.GetBagID
    if type(get) ~= "function" then return false end
    if not (f.IsObjectType and f:IsObjectType("Button") == true) then return false end
    if barName(f) then return false end
    local ok, bag = pcall(get, f)
    if not (ok and type(bag) == "number" and bag >= 0 and bag <= S.LastBag()) then return false end
    return onScreen(f)
end

-- The window a bag button stands in: its highest parent that is not as wide as the screen.
-- nil when that is a bag bar.
local function windowOf(button)
    local sw = px(UIParent, UIParent:GetWidth())
    local f, win = button, nil
    for _ = 1, 20 do
        local p = f.GetParent and f:GetParent()
        if type(p) ~= "table" or p == UIParent or p == WorldFrame then break end
        if p.IsForbidden and p:IsForbidden() == true then break end
        if barName(p) then return nil end
        local w = px(p, p.GetWidth and p:GetWidth())
        if sw and w and w > sw * 0.8 then break end
        f, win = p, p
    end
    return win
end

local refreshSoon

-- Looks once over the frames for a bag addon's window. A walk over every frame: only after a
-- sign that the bags opened, and no more once the window is known.
-- A walk over every frame costs a moment with a big UI (Esc runs CloseAllWindows every time):
-- after one that found nothing, the next waits ns.SEARCH_GAP seconds.
ns.SEARCH_GAP = 30
local searchedAt
local function findAddonBag()
    if addonBag or type(EnumerateFrames) ~= "function" then return addonBag end
    local now = GetTime and GetTime() or nil
    if now and searchedAt and now - searchedAt < ns.SEARCH_GAP then return nil end
    searchedAt = now
    local f = EnumerateFrames()
    local guard = 0
    local count, game = {}, {}
    for _, g in ipairs(gameBags()) do game[g] = true end
    while f and guard < 200000 do
        guard = guard + 1
        if bagButton(f) then
            local win = windowOf(f)
            if win and not game[win] then count[win] = (count[win] or 0) + 1 end
        end
        f = EnumerateFrames(f)
    end
    -- the window with the most bag slots, never one with as few as a bag bar
    local most = ns.BAG_WINDOW_MIN - 1
    for win, n in pairs(count) do
        if n > most then addonBag, most = win, n end
    end
    if addonBag and not hookedWin[addonBag] and addonBag.HookScript then
        hookedWin[addonBag] = true
        pcall(addonBag.HookScript, addonBag, "OnShow", function() refreshSoon() end)
        pcall(addonBag.HookScript, addonBag, "OnHide", function() refreshSoon() end)
    end
    return addonBag
end

-- A game bag window that is shown but not on the screen: a bag addon keeps it so while its
-- own window is open.
local function phantom()
    for _, f in ipairs(gameBags()) do
        if f.IsShown and f:IsShown() == true and not onScreen(f) then return true end
    end
    return false
end

-- The bag window on the screen the strip stands over: the game's highest one, else a bag
-- addon's; nil when none shows. The second value is true for a bag addon's.
function ns.BagFrame()
    local best, top
    for _, f in ipairs(gameBags()) do
        if onScreen(f) then
            sawGame = true
            local t = px(f, f.GetTop and f:GetTop()) or 0
            if not best or t > top then best, top = f, t end
        end
    end
    if best then return best, false end
    -- only while a crate is in the bags: without one the strip has nothing to show over them
    if look and not addonBag and ns.db and ns.db.strip and not ns.paused and #ns.Crates() > 0 then
        look = false
        findAddonBag()
    end
    if addonBag and onScreen(addonBag) then return addonBag, true end
    return nil
end

-- Whether the bags show. With a bag addon whose window we could not find, the game's windows
-- kept out of sight and the game's open and close calls tell, and the strip has a cross.
function ns.BagsOpen()
    if ns.BagFrame() then dismissed = false return true end
    if addonBag or sawGame then return false end
    if phantom() then sawPhantom = true return not dismissed end
    dismissed = false
    if sawPhantom then guess = false return false end
    return guess
end

local soon = false
function refreshSoon()
    if soon then return end
    soon = true
    local run = function() soon = false; ns.RefreshStrip() end
    if C_Timer and C_Timer.After then C_Timer.After(0, run) else run() end
end

-- A sign that the bags opened or closed. A bag addon may show its window a moment later.
-- A close (Esc runs CloseAllWindows) is no reason to look for that window.
local function sign(closing)
    if closing ~= true then look = true end
    refreshSoon()
    if closing ~= true and not addonBag and C_Timer and C_Timer.After then
        C_Timer.After(0.3, function() look = true; ns.RefreshStrip() end)
    end
end

local hooked = false
function ns.HookBags()
    if hooked then return end
    hooked = true
    for _, f in ipairs(gameBags()) do
        if f.HookScript then
            f:HookScript("OnShow", function() sign() end)
            f:HookScript("OnHide", function() sign(true) end)
        end
    end
    if type(hooksecurefunc) ~= "function" then return end
    local function follow(name, to, keep)
        if type(_G[name]) ~= "function" then return end
        hooksecurefunc(name, function()
            if not keep then
                if to == nil then guess = not guess else guess = to end
            end
            sign(to == false)
        end)
    end
    follow("OpenAllBags", true); follow("OpenBackpack", true)
    follow("CloseAllBags", false); follow("CloseBackpack", false); follow("CloseAllWindows", false)
    follow("ToggleAllBags"); follow("ToggleBackpack")
    follow("ToggleBag", nil, true); follow("OpenBag", nil, true); follow("CloseBag", nil, true)
end

-- ---------- the frame ----------

function ns.PlaceStrip()
    if not strip then return end
    strip:ClearAllPoints()
    local p = ns.db and ns.db.stripPoint
    local bag = ns.BagFrame()
    if type(p) == "table" then strip:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    elseif bag and not ns.moving then
        -- over the bag window; under it when the window reaches the top of the screen
        local top, sh = px(bag, bag.GetTop and bag:GetTop()), px(UIParent, UIParent:GetHeight())
        local need = px(strip, STRIP_H + 6) or 0
        if top and sh and top + need > sh then strip:SetPoint("TOPRIGHT", bag, "BOTTOMRIGHT", 0, -6)
        else strip:SetPoint("BOTTOMRIGHT", bag, "TOPRIGHT", 0, 6) end
    else strip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 500) end
end

local function tip(self)
    local v = strip and strip.view
    if not (v and v.next and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.STRIP_FILL, S.GOLD[1], S.GOLD[2], S.GOLD[3])
    GameTooltip:AddLine(ns.DisplayName(v.next.crate), 1, 1, 1)
    GameTooltip:AddLine(L.STRIP_TAKES:format(v.next.n, ns.DisplayName(v.next.item)), S.MUTED[1], S.MUTED[2], S.MUTED[3])
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.STRIP_ONE, S.FAINT[1], S.FAINT[2], S.FAINT[3], true)
    if v.left > 0 then GameTooltip:AddLine(L.STRIP_MORE:format(v.left), S.FAINT[1], S.FAINT[2], S.FAINT[3]) end
    GameTooltip:Show()
end
local function tipHide() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

local function build()
    strip = CreateFrame("Frame", "GulliCratesStrip", UIParent)
    strip:SetSize(STRIP_W, STRIP_H)
    strip:SetFrameStrata("HIGH")
    S.HudPanel(strip)
    strip.icon = S.IconBox(strip, 28, "Interface\\AddOns\\Gulli-Crates\\icon")
    strip.icon:SetPoint("LEFT", 9, 0)
    -- its own button: the look; the secure button lies over it
    strip.btn = S.Button(strip, 132, 30)
    S.Primary(strip.btn)
    strip.btn:SetPoint("RIGHT", -8, 0)
    strip.btn:SetScript("OnEnter", tip)
    strip.btn:SetScript("OnLeave", tipHide)
    -- only with a bag addon, whose closing the game may not tell us
    strip.close = S.Button(strip, 28, 28)
    strip.close:SetPoint("RIGHT", -8, 0)
    strip.close:SetText("x")
    strip.close:SetScript("OnClick", function() guess = false; dismissed = true; ns.RefreshStrip() end)
    strip.title = S.Text(strip, 13, S.GOLD, nil, "bold")
    strip.title:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 9, 1)
    strip.title:SetText(L.STRIP_TITLE)
    strip.count = S.Text(strip, 13, S.MUTED)
    strip.count:SetJustifyH("RIGHT")
    strip.count:SetWordWrap(false)
    strip.bar = S.Progress(strip, 6)
    strip.bar:SetPoint("BOTTOMLEFT", strip.icon, "BOTTOMRIGHT", 9, 1)
    S.Mover(strip, { label = L.STRIP_NAME,
        save = function(p, rp, x, y) ns.db.stripPoint = { p, rp, x, y } end,
        reset = function() ns.db.stripPoint = nil; ns.PlaceStrip() end })
    -- PLAYER_REGEN_DISABLED comes before the lockdown: the fight counts from here
    strip:SetScript("OnEvent", function(_, event)
        ns.fighting = event == "PLAYER_REGEN_DISABLED"
        ns.RefreshStrip()
    end)
    strip:RegisterEvent("PLAYER_REGEN_DISABLED")
    strip:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- only while it shows: a bag window may close or move without a sign
    local since, at = 0, nil
    strip:SetScript("OnUpdate", function(self, dt)
        since = since + (tonumber(dt) or 0)
        if since < 0.3 then return end
        since = 0
        if ns.moving then return end
        if not ns.BagsOpen() then ns.RefreshStrip() return end
        local x, y = self:GetCenter()
        local now = (tonumber(x) or 0) * 10000 + (tonumber(y) or 0)
        if at and now ~= at then ns.RefreshStrip() end
        at = now
    end)
    strip:Hide()
end

local function buildFill()
    fillBtn = CreateFrame("Button", "GulliCratesFill", UIParent, "SecureActionButtonTemplate")
    fillBtn:SetFrameStrata("DIALOG")
    fillBtn:RegisterForClicks("AnyUp", "AnyDown")
    fillBtn:SetAttribute("type", "item")
    fillBtn:SetScript("PostClick", function(self, _, down)
        if down then return end
        ns.FillClicked(self.crate)
    end)
    fillBtn:SetScript("OnEnter", tip)
    fillBtn:SetScript("OnLeave", tipHide)
    -- a fight starts: the handler runs before the lockdown
    fillBtn:SetScript("OnEvent", function(self) self:Hide() end)
    fillBtn:RegisterEvent("PLAYER_REGEN_DISABLED")
    fillBtn:Hide()
end

-- Puts the secure button over the strip's button for the crate `id`, or takes it away (id nil).
-- Only out of combat: in a fight it is hidden already and comes back after it.
local function aim(id, item, n)
    if inCombat() or ns.fighting then return end
    if not id then
        ns.aimed = nil
        if fillBtn then fillBtn:Hide() end
        return
    end
    if not fillBtn then buildFill() end
    local over = strip.btn
    local x, y = over:GetCenter()
    if type(x) ~= "number" or type(y) ~= "number" then fillBtn:Hide() ns.aimed = nil return end
    local sc, ui = over:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(sc) == "number" and type(ui) == "number" and ui > 0 then fillBtn:SetScale(sc / ui) end
    fillBtn:ClearAllPoints()
    fillBtn:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    fillBtn:SetSize(over:GetWidth(), over:GetHeight())
    fillBtn:SetAttribute("item", "item:" .. id)
    -- using a crate asks which item goes in: the game's secure click then uses this slot, and
    -- only while the crate waits for an item (SpellCanTargetItem), so nothing else is ever used
    local bag, slot = ns.StackOf(item, n)
    fillBtn:SetAttribute("target-bag", bag)
    fillBtn:SetAttribute("target-slot", slot)
    fillBtn.crate = id
    ns.aimed = id
    fillBtn:Show()
end
function ns.FillButton() return fillBtn end

local function paint(v)
    local good = v.state == "done"
    local addon = not ns.moving and not ns.BagFrame() -- no bag window found: the strip has its own cross
    strip.close:SetShown(addon and not good)
    strip.btn:SetShown(not good)
    strip.btn:ClearAllPoints()
    strip.btn:SetPoint("RIGHT", addon and -40 or -8, 0)
    local right = good and strip or strip.btn
    strip.count:ClearAllPoints()
    strip.bar:ClearAllPoints()
    strip.bar:SetPoint("BOTTOMLEFT", strip.icon, "BOTTOMRIGHT", 9, 1)
    if good then
        strip.count:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -10, -9)
        strip.bar:SetPoint("RIGHT", strip, "RIGHT", -10, 0)
        strip.count:SetText(S.Hex(S.GOOD) .. L.STRIP_ALL:format(v.done) .. "|r")
    else
        strip.count:SetPoint("TOPRIGHT", right, "TOPLEFT", -10, 1)
        strip.bar:SetPoint("RIGHT", right, "LEFT", -10, 0)
        strip.count:SetText(S.Emph(L.STRIP_COUNT:format(v.done, v.total)))
        local combat = v.state == "combat"
        strip.btn:SetText(combat and L.STRIP_COMBAT or L.STRIP_FILL)
        strip.btn:SetEnabled(not combat)
        S.SetButtonIcon(strip.btn, ns.ItemIcon(v.next.crate), 20)
        -- as wide as its text needs in this language
        local w = tonumber((strip.btn.text:GetStringWidth())) or 0
        strip.btn:SetWidth(math.max(110, math.floor(w + 46)))
    end
    strip.bar:Set(v.total > 0 and v.done / v.total or 0, good and S.GOOD or nil)
end

-- Shows, fills in or hides the strip. Safe at any time: in a fight only its own plain parts
-- change, and the secure button waits for the fight to end.
function ns.RefreshStrip()
    if not ns.db then return end
    local v = ns.StripView(ns.BagsOpen())
    if not v then
        if strip then strip.view = nil; strip:Hide() end
        if fillBtn then S.AfterCombat("CratesFill", function() aim(nil) end) end
        return
    end
    if not strip then build() end
    strip.view = v
    ns.PlaceStrip()
    paint(v)
    strip:Show()
    if strip.SetMoving then strip:SetMoving(ns.moving and true or false) end
    if ns.fighting then return end -- the secure button hid itself; it comes back after the fight
    S.AfterCombat("CratesFill", function()
        local now = strip and strip.view
        local go = now and now.state ~= "done" and not now.sample and now.next
        aim(go and go.crate or nil, go and go.item, go and go.n)
    end)
    -- the "all filled" line goes by itself
    if v.state == "done" and C_Timer and C_Timer.After then
        C_Timer.After(ns.STRIP_DONE + 0.1, function() ns.RefreshStrip() end)
    end
end

function ns.StripFrame()
    if not strip and ns.db then build(); ns.PlaceStrip() end
    return strip
end
