-- A hunter's hawks (WoW Forever's Summon Hawk, Beast Mastery): how many fly now and how long each
-- one has left, for the hawk bar (HawkBar.lua draws it). Each hawk lasts ns.HAWK_SECONDS, at most
-- ns.HAWK_MAX fly at once and a new one replaces the oldest. The game's own state comes first:
-- the default UI shows the hawks like totems, so a totem slot whose spell, name or icon is the
-- spell's is a hawk, and once one was read there the totem slots are the truth (they also see a
-- hawk dismissed or killed). Until then the casts the game confirmed count, each for its full time.

local _, ns = ...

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
        if ok and (secret(have) or (have and (secret(start) or secret(dur)))) then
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

-- The game confirmed a cast of the player: a hawk, or Dismiss Pet, which sends the hawks away
-- too. Returns true when the bar has something new to show.
function ns.OnHawkCast(spellID)
    if not isHunter() then return false end
    if ns.IsHawkSpell(spellID) then
        ns.hawkCast = true
        local t = now()
        prune(t)
        ns.hawkCasts[#ns.hawkCasts + 1] = t
        prune(t)
        return true
    end
    if sameSpell(spellID, { ns.DISMISS_PET }, ns.SpellNameOf and ns.SpellNameOf(ns.DISMISS_PET)) then
        ns.hawkCasts = {}
        return true
    end
    return false
end

-- The hunter died: no hawk flies on.
function ns.HawksGone() ns.hawkCasts = {} end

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
        table.sort(casts)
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

-- The bar shows while its switch is on and the hunter knows the spell, and in the Unlock mode.
function ns.HawkBarShown()
    if not ns.db then return false end
    if ns.moving and isHunter() then return true end
    return ns.db.hawks == true and ns.HawkKnown()
end

-- What the bar draws: { count, max, slots = { { left, frac } or false } }. In the Unlock mode,
-- with nothing flying, two sample hawks.
function ns.HawkView(t)
    local list = ns.Hawks(t)
    local sample = ns.moving and #list == 0
    if sample then
        list = {}
        for _, s in ipairs(ns.HAWK_SAMPLE) do list[#list + 1] = { left = s, frac = s / ns.HAWK_SECONDS } end
    end
    local slots = {}
    for i = 1, ns.HAWK_MAX do slots[i] = list[i] or false end
    return { count = #list, max = ns.HAWK_MAX, slots = slots, sample = sample }
end
