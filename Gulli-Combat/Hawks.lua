-- A hunter's hawks (WoW Forever's Summon Hawk, Beast Mastery): how many fly now and how long each
-- one has left, and the hawk bar: an icon per hawk with its seconds and a thin bar that drains under
-- it, nothing else (owner's request of 2026-12-06). The bar was Gulli Reminders' until 2026-12-31;
-- Reminders steps back while this module is there, and its switch and place come over once. Each hawk lasts ns.HAWK_SECONDS, at most
-- ns.HAWK_MAX fly at once and a new one replaces the oldest. The game's own state comes first:
-- the default UI shows the hawks like totems, so a totem slot whose spell, name or icon is the
-- spell's is a hawk, and once one was read there the totem slots are the truth (they also see a
-- hawk dismissed or killed). Until then the casts the game confirmed count, each for its full time.

local _, ns = ...
local S = ns.Skin

ns.HAWK_SPELLS = { 1293241, 1293527 } -- Summon Hawk, rank 1 and rank 4; other ranks match by name
ns.HAWK_SECONDS = 18
ns.HAWK_MAX = 2
ns.DISMISS_PET = 2641
ns.HAWK_SAMPLE = { 13, 5 } -- seconds left of the two hawks the Unlock mode shows

ns.hawkCasts = {}       -- start times of the hawks cast, oldest first (the fallback)
ns.hawkTotems = false   -- a hawk was read from the totem slots this session

local function now() return GetTime and GetTime() or time() end
local secret = ns.Game.Secret

local function isHunter()
    local _, class = UnitClass("player")
    return class == "HUNTER"
end
ns.IsHunter = isHunter

local hawkName, hawkIcon
local function hawkLook()
    if not hawkName and ns.SpellNameOf then
        for _, id in ipairs(ns.HAWK_SPELLS) do
            local n = ns.SpellNameOf(id)
            if n and not secret(n) then hawkName, hawkIcon = n, ns.SpellIconOf(id); break end
        end
    end
    return hawkName, hawkIcon
end
function ns.HawkIcon()
    local _, icon = hawkLook()
    return icon or "Interface\\Icons\\Ability_Hunter_Pet_Owl"
end

local function sameSpell(id, list, first)
    if not id or secret(id) then return false end
    for _, k in ipairs(list) do if k == id then return true end end
    local n = first and ns.SpellNameOf and ns.SpellNameOf(id)
    return n ~= nil and not secret(n) and n == first
end

function ns.IsHawkSpell(id)
    return sameSpell(id, ns.HAWK_SPELLS, (hawkLook()))
end

-- The hunter knows Summon Hawk (any rank), or cast it in this session.
function ns.HawkKnown()
    if not isHunter() then return false end
    if ns.hawkCast then return true end
    for _, id in ipairs(ns.HAWK_SPELLS) do
        if ns.Knows and ns.Knows(id) then return true end
    end
    return false
end

-- The hawks in the totem slots: a list of { start, duration } or nil when none is there, and as a
-- second value true when the game hid a slot (in a fight it hands the totem slots back as secret
-- values), so the slots tell nothing now.
function ns.HawkTotems()
    if not GetTotemInfo then return nil end
    local name, icon = hawkLook()
    local out, hidden
    local slots = GetNumTotemSlots and tonumber((GetNumTotemSlots())) or tonumber(MAX_TOTEMS) or 4
    for slot = 1, slots do
        local ok, have, tName, start, dur, tIcon, _, tSpell = pcall(GetTotemInfo, slot)
        if not ok or secret(have) or (have and (secret(start) or secret(dur))) then
            hidden = true
        elseif ok and have and type(start) == "number" and type(dur) == "number" and dur > 0 then
            local hawk = (tSpell and ns.IsHawkSpell(tSpell))
                or (name and not secret(tName) and tName == name)
                or (icon and not secret(tIcon) and tIcon == icon)
            if hawk then
                out = out or {}
                out[#out + 1] = { start = start, dur = dur }
            end
        end
    end
    return out, hidden
end

local function prune(t)
    local keep = {}
    for _, s in ipairs(ns.hawkCasts) do
        if s + ns.HAWK_SECONDS > t then keep[#keep + 1] = s end
    end
    while #keep > ns.HAWK_MAX do table.remove(keep, 1) end
    ns.hawkCasts = keep
end

local function addHawk(t)
    ns.hawkCast = true
    prune(t)
    ns.hawkCasts[#ns.hawkCasts + 1] = t
    prune(t)
end

-- The spell id of a cast from its cast GUID ("Cast-3-0-0-0-<spell>-<id>"), when the game left
-- the GUID readable.
local function spellOfGUID(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    return tonumber(guid:match("^Cast%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

-- In a fight the game may hide the spell id of the player's own casts and the totem slots alike
-- (owner's report of 2026-12-06: a third hawk cast in a fight did not replace the oldest). Then a
-- cast whose spell cannot be read and a totem slot change at the same moment are a new hawk:
-- whichever comes first waits ns.HAWK_PAIR seconds for the other.
ns.HAWK_PAIR = 0.5
ns.HAWK_GRACE = 1.5 -- seconds a cast waits for its totem slot
local pendCast, pendTotem = false, false

local function pair(t)
    if pendCast and pendTotem and math.abs(pendCast - pendTotem) <= ns.HAWK_PAIR then
        pendCast, pendTotem = false, false
        addHawk(t)
        return true
    end
    return false
end

-- The game confirmed a cast of the player: a hawk, or Dismiss Pet, which sends the hawks away
-- too. Returns true when the bar has something new to show.
function ns.OnHawkCast(spellID, castGUID)
    if not isHunter() then return false end
    local t = now()
    if spellID == nil or secret(spellID) then spellID = spellOfGUID(castGUID) end
    if spellID == nil then
        if not ns.HawkKnown() then return false end
        pendCast = t
        return pair(t)
    end
    if ns.IsHawkSpell(spellID) then
        pendCast, pendTotem = false, false
        addHawk(t)
        return true
    end
    if sameSpell(spellID, { ns.DISMISS_PET }, ns.SpellNameOf and ns.SpellNameOf(ns.DISMISS_PET)) then
        ns.hawkCasts = {}
        return true
    end
    return false
end

-- A totem slot changed. While the game hides the slots, it is a new hawk when a cast the game
-- would not name came at the same moment. Returns true when it counted one.
function ns.OnHawkTotem()
    if not isHunter() then return false end
    local _, hidden = ns.HawkTotems()
    if not hidden then pendTotem = false; ns.Hawks(); return false end
    local t = now()
    -- A hawk that runs out now, or one whose cast was just counted, changes its slot too: that
    -- is no new hawk.
    for _, c in ipairs(ns.hawkCasts) do
        if math.abs(c + ns.HAWK_SECONDS - t) <= ns.HAWK_PAIR then return false end
        if t - c >= 0 and t - c <= ns.HAWK_PAIR then return false end
    end
    pendTotem = t
    return pair(t)
end

-- A fight begins: note the hawks from the slots while they can still be read.
function ns.HawksFightStart()
    if isHunter() then ns.Hawks() end
end

-- The hunter died: no hawk flies on.
function ns.HawksGone() ns.hawkCasts = {}; pendCast, pendTotem = false, false end

-- The hawks that fly now, the one with the most time left first: { left, frac } each.
function ns.Hawks(t)
    t = t or now()
    local out = {}
    local totems, hidden = ns.HawkTotems()
    if totems then ns.hawkTotems = true end
    if ns.hawkTotems and not hidden then
        -- The slots are the truth; the casts follow them, so a fight that hides the slots
        -- goes on from the same hawks.
        local casts = {}
        for _, h in ipairs(totems or {}) do
            local left = h.start + h.dur - t
            if left > 0 then
                out[#out + 1] = { left = left, frac = left / h.dur }
                casts[#casts + 1] = t + left - ns.HAWK_SECONDS
            end
        end
        -- A hawk cast a moment ago that the slots do not show yet stays (owner's report of
        -- 2026-12-06: a hawk that started the fight was read away before its slot came, and the
        -- fight then hid the slots).
        for _, c in ipairs(ns.hawkCasts) do
            if t - c >= 0 and t - c < ns.HAWK_GRACE then
                local seen = false
                for _, k in ipairs(casts) do
                    if math.abs(k - c) <= ns.HAWK_GRACE then seen = true; break end
                end
                if not seen then
                    casts[#casts + 1] = c
                    local left = c + ns.HAWK_SECONDS - t
                    out[#out + 1] = { left = left, frac = left / ns.HAWK_SECONDS }
                end
            end
        end
        table.sort(casts)
        while #casts > ns.HAWK_MAX do table.remove(casts, 1) end
        ns.hawkCasts = casts
    else
        prune(t)
        for _, s in ipairs(ns.hawkCasts) do
            local left = s + ns.HAWK_SECONDS - t
            out[#out + 1] = { left = left, frac = left / ns.HAWK_SECONDS }
        end
    end
    table.sort(out, function(a, b) return a.left > b.left end)
    while #out > ns.HAWK_MAX do table.remove(out) end
    return out
end

-- What the bar draws: { count, slots = { { left, frac } or false } }; with nothing flying the
-- Unlock mode shows two sample hawks.
function ns.HawkView(sample, t)
    local list = ns.Hawks(t)
    if sample and #list == 0 then
        for _, s in ipairs(ns.HAWK_SAMPLE) do list[#list + 1] = { left = s, frac = s / ns.HAWK_SECONDS } end
    end
    local slots = {}
    for i = 1, ns.HAWK_MAX do slots[i] = list[i] or false end
    return { count = #list, slots = slots }
end

local ICON, GAP = 36, 6

ns.Frame{ key = "hawks", at = { "CENTER", "CENTER", -170, -205 }, size = { ICON * 2 + GAP, ICON + 8 }, step = 0.1,
    there = function() return isHunter() and (ns.moving or ns.HawkKnown()) end,
    view = function(sample) return ns.HawkView(sample) end,
    build = function(f)
        f.slots = {}
        for i = 1, ns.HAWK_MAX do
            local b = CreateFrame("Frame", nil, f)
            S.HudIcon(b, ICON)
            b:SetPoint("TOPLEFT", (i - 1) * (ICON + GAP), 0)
            local track = CreateFrame("Frame", nil, f)
            track:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4)
            track:SetSize(ICON, 4)
            S.Box(track, S.INPUT, S.EDGE, 2)
            b.fill = track:CreateTexture(nil, "ARTWORK")
            b.fill:SetPoint("TOPLEFT", 1, -1)
            b.fill:SetPoint("BOTTOMLEFT", 1, 1)
            f.slots[i] = b
        end
    end,
    paint = function(f, v)
        for i, b in ipairs(f.slots) do
            local h = v.slots[i]
            b:SetIcon(ns.HawkIcon())
            b:SetDone(not h)
            b.fill:SetShown(h and h.frac > 0 or false)
            if h then
                local low = h.left <= 5
                local c = low and S.WARN or S.GOOD
                b:SetMid(tostring(math.ceil(h.left)), low and S.WARN or S.TEXT)
                b:SetState(low and "soon" or "ok")
                b.fill:SetWidth(math.max(1, (ICON - 2) * math.min(1, h.frac)))
                b.fill:SetColorTexture(c[1], c[2], c[3], 1)
            else
                b:SetMid("")
                b:SetState(nil)
            end
        end
    end }

ns.On("PLAYER_TOTEM_UPDATE", function() ns.OnHawkTotem(); ns.RefreshFrame("hawks") end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, guid, id)
    if unit == "player" and ns.OnHawkCast(id, guid) then ns.RefreshFrame("hawks") end
end)
ns.On("PLAYER_DEAD", function() ns.HawksGone(); ns.RefreshFrame("hawks") end)
ns.On("PLAYER_REGEN_DISABLED", function() ns.HawksFightStart() end)

-- The switch and the place the player had in Reminders come over once.
ns.On("PLAYER_LOGIN", function()
    if ns.db.hawksMoved or type(GulliReminders) ~= "table" or type(GulliReminders.HawkBar) ~= "function" then return end
    local ok, h = pcall(GulliReminders.HawkBar)
    if not ok or type(h) ~= "table" then return end
    ns.db.hawksMoved = true
    if h.shown == true then ns.db.show_hawks = true end
    if type(h.point) == "table" and not ns.db.at.hawks then
        ns.db.at.hawks = { h.point[1], h.point[2], h.point[3], h.point[4] }
        ns.Mend(ns.db) -- a broken place is dropped
    end
    ns.Relay()
end, true)
