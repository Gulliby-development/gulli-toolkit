-- Shop dot: hides the blue notification dot on the Shop button of the micro menu, and with
-- `all` the dots of every micro button. A button's dot is its NotificationOverlay, which the
-- game only shows or hides: we set its alpha to 0 and give back the alpha it had when the tweak
-- stops. Nothing is hooked, hidden or given a script, so the game's own logic stays as it is.

local _, ns = ...

local KEY = "shopDot"
local SHOP = "StoreMicroButton"
-- The micro buttons of WoW Forever by name; the micro menu's children cover any other.
ns.MICRO_BUTTONS = {
    "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton", "TalentMicroButton",
    "QuestLogMicroButton", "GuildMicroButton", "LFDMicroButton", "PVPMicroButton",
    "CollectionsMicroButton", "LegacyMicroButton", SHOP, "MainMenuMicroButton", "HelpMicroButton",
}

local get
local changed = {} -- overlay -> the alpha it had before we set it to 0

local function overlayOf(button)
    local o = type(button) == "table" and rawget(button, "NotificationOverlay")
    if type(o) == "table" and o.SetAlpha and o.GetAlpha then return o end
end

-- Every micro button with a dot: { overlay, shop }.
function ns.ShopDotOverlays()
    local list, seen = {}, {}
    local function add(button, shop)
        local o = overlayOf(button)
        if o and not seen[o] then
            seen[o] = true
            list[#list + 1] = { o, shop }
        end
    end
    for _, name in ipairs(ns.MICRO_BUTTONS) do add(_G[name], name == SHOP) end
    local menu = _G.MicroMenu
    if type(menu) == "table" and menu.GetChildren then
        local ok, kids = pcall(function() return { menu:GetChildren() } end)
        for _, b in ipairs(ok and kids or {}) do add(b, b == _G[SHOP]) end
    end
    return list
end

local function hide(o)
    if changed[o] ~= nil then return end
    local ok, a = pcall(o.GetAlpha, o)
    if not ok or type(a) ~= "number" or (issecretvalue and issecretvalue(a)) then a = 1 end
    changed[o] = a
    pcall(o.SetAlpha, o, 0)
end

local function restore(o)
    if changed[o] == nil then return end
    pcall(o.SetAlpha, o, changed[o])
    changed[o] = nil
end

-- Sets every dot as the tweak and its option say.
function ns.ShopDotApply()
    local on, all = get ~= nil, get and get("all")
    for _, e in ipairs(ns.ShopDotOverlays()) do
        if on and (e[2] or all) then hide(e[1]) else restore(e[1]) end
    end
end

local frame

ns.AddTweak({
    key = KEY, group = "ui", icon = "Interface\\Icons\\INV_Misc_Gift_01",
    defaults = { all = false },
    panel = {
        { kind = "switch", key = "all", label = ns.L.TWP_SHOPDOT_ALL },
    },
    enable = function(g)
        get = g
        ns.ShopDotApply()
        -- The micro menu may be built after login (a UI addon, the game's own layout).
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", function() ns.ShopDotApply() end)
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    end,
    disable = function()
        get = nil
        if frame then frame:UnregisterAllEvents() end
        ns.ShopDotApply()
    end,
    changed = function(_, _, g) get = g; ns.ShopDotApply() end,
})
