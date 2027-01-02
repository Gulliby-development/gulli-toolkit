-- The frames on the screen: builds one when it first shows, places it, shows what its row in
-- ns.Frame says and paints it again. A frame is never built before it is switched on.
--
-- Two kinds need care in a fight. A `quiet` frame holds an aura container of the game, whose
-- parents an addon may not show or hide then: it stays shown while it is on and goes away by its
-- alpha. A `secure` one holds buttons the game protects: it shows, hides and moves out of a fight only.

local _, ns = ...
local S = ns.Skin

local built = {}

local function place(o, f)
    if (o.secure or o.quiet) and ns.InCombat() then
        return S.AfterCombat("combat-place-" .. o.key, function() place(o, f) end)
    end
    local p = ns.db.at[o.key] or o.at
    -- a frame's own size leaves its place on the screen as it is: offsets count in the frame's units
    local own = ns.db["size_" .. o.key] / 100
    S.ApplyScale(f, ns.db.scale / 100 * own)
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[2], p[3] / own, p[4] / own)
    if not o.quiet then f:SetAlpha(ns.db.alpha / 100) end
end

function ns.PlaceFrames()
    for key, f in pairs(built) do place(ns.frameOf[key], f) end
end

local function build(o)
    local f = CreateFrame("Frame", "GulliCombat_" .. o.key, UIParent)
    f:SetSize(o.size[1], o.size[2])
    f:SetFrameStrata("MEDIUM")
    f:Hide()
    built[o.key] = f
    o.build(f)
    S.Mover(f, { label = ns.Text("FR_" .. o.key:upper()),
        save = function(p, rp, x, y)
            local own = ns.db["size_" .. o.key] / 100
            ns.db.at[o.key] = { p, rp, x * own, y * own }
        end,
        reset = function() ns.db.at[o.key] = nil; place(o, f) end })
    if o.step then
        local wait = 0
        f:SetScript("OnUpdate", function(_, dt)
            wait = wait - (dt or 0)
            if wait > 0 then return end
            wait = o.step
            ns.RefreshFrame(o.key)
        end)
    end
    place(o, f)
    -- what the game draws is asked for at once: in a fight it is too late
    if o.relay then o.relay(f) end
    return f
end

-- The frame for the hub's Unlock mode, built hidden when it is asked for.
function ns.FrameOf(key)
    local o = ns.frameOf[key]
    if not o or not ns.db then return nil end
    if not built[key] and not ns.InCombat() then build(o) end
    return built[key]
end
function ns.BuiltFrame(key) return built[key] end

-- Is the frame on, and what does it show now?
local function wants(o)
    if not o.there() then return false end
    if ns.moving then return true, o.view(true) end
    if ns.paused or not ns.Shown(o.key) then return false end
    return true, o.view(false)
end

function ns.RefreshFrame(key)
    local o = ns.frameOf[key]
    if not (o and ns.db) then return end
    local on, view = wants(o)
    local f = built[key]
    local fight = ns.InCombat()
    if not f then
        -- what the game protects or draws is built out of a fight only
        if not on or (view == nil and not o.quiet) or ((o.quiet or o.secure) and fight) then return end
        f = build(o)
    end
    if o.quiet then
        if not fight then f:SetShown(on) end
        f:SetAlpha(view ~= nil and ns.db.alpha / 100 or 0)
    elseif o.secure then
        if not fight then f:SetShown(view ~= nil) end
    else
        f:SetShown(view ~= nil)
    end
    if view ~= nil then o.paint(f, view) end
    if f.SetMoving then f:SetMoving(ns.moving and view ~= nil and not fight) end
end

function ns.RefreshFrames()
    if not ns.db then return end
    for _, o in ipairs(ns.FRAMES) do ns.RefreshFrame(o.key) end
end

-- Who plays, a setting or a pause changed: what depends on it is set up again.
function ns.Relay()
    if not ns.db then return end
    ns.FillPrefs()
    ns.RunRules()
    ns.FillHubFrames()
    for _, o in ipairs(ns.FRAMES) do
        if o.relay then o.relay(built[o.key]) end
    end
    ns.PlaceFrames()
    ns.RefreshFrames()
    if ns.Block then ns.Block.Sounds() end
    for _, fn in ipairs(ns.onRelay) do fn() end
end

-- Does the class block show now: in a fight, or always when the player wants it.
function ns.BlockShows() return ns.Fighting() or not ns.db.combatOnly end
