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

local sawGame = false -- the game's own bag windows showed at least once
local guess = false   -- with a bag addon: what the game's open and close calls say

local function gameBags()
    local list = {}
    if ContainerFrameCombinedBags then list[#list + 1] = ContainerFrameCombinedBags end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then list[#list + 1] = f end
    end
    return list
end

-- The game's bag window that shows, the highest on the screen; nil when none shows.
function ns.BagFrame()
    local best, top
    for _, f in ipairs(gameBags()) do
        if f.IsShown and f:IsShown() then
            local t = f.GetTop and tonumber((f:GetTop())) or 0
            if not best or (t or 0) > top then best, top = f, t or 0 end
        end
    end
    return best
end

-- Whether the bags show. A bag addon that replaces the game's windows is followed by the
-- game's open and close calls alone, so the strip then has a cross of its own.
function ns.BagsOpen()
    if ns.BagFrame() then return true end
    if sawGame then return false end
    return guess
end

local soon = false
local function refreshSoon()
    if soon then return end
    soon = true
    local run = function() soon = false; ns.RefreshStrip() end
    if C_Timer and C_Timer.After then C_Timer.After(0, run) else run() end
end

local hooked = false
function ns.HookBags()
    if hooked then return end
    hooked = true
    for _, f in ipairs(gameBags()) do
        if f.HookScript then
            f:HookScript("OnShow", function() sawGame = true; refreshSoon() end)
            f:HookScript("OnHide", function() refreshSoon() end)
        end
    end
    if type(hooksecurefunc) ~= "function" then return end
    local function follow(name, to)
        if type(_G[name]) ~= "function" then return end
        hooksecurefunc(name, function()
            if to == nil then guess = not guess else guess = to end
            refreshSoon()
        end)
    end
    follow("OpenAllBags", true); follow("OpenBackpack", true)
    follow("CloseAllBags", false); follow("CloseBackpack", false); follow("CloseAllWindows", false)
    follow("ToggleAllBags"); follow("ToggleBackpack")
end

-- ---------- the frame ----------

function ns.PlaceStrip()
    if not strip then return end
    strip:ClearAllPoints()
    local p = ns.db and ns.db.stripPoint
    local bag = ns.BagFrame()
    if type(p) == "table" then strip:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    elseif bag and not ns.moving then strip:SetPoint("BOTTOMRIGHT", bag, "TOPRIGHT", 0, 6)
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
    strip.close:SetScript("OnClick", function() guess = false; ns.RefreshStrip() end)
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
local function aim(id)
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
    fillBtn.crate = id
    ns.aimed = id
    fillBtn:Show()
end
function ns.FillButton() return fillBtn end

local function paint(v)
    local good = v.state == "done"
    local addon = not ns.moving and not ns.BagFrame() -- a bag addon: the strip has its own cross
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
        aim(now and now.state ~= "done" and not now.sample and now.next.crate or nil)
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
