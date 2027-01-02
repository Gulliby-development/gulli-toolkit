-- Effects the game draws for us: an aura container of the client's own (Blizzard_AuraContainer)
-- over a cell of ours. The game puts in the icon, the count and the time of the effect that is up
-- and leaves it empty when none is, so nothing hidden in a fight has to be read. Containers are
-- built and changed out of a fight only; while the game keeps auras closed they are tried again
-- later. How they are asked for follows HIVE Combat (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local S = ns.Skin

local A = { TRIES = 6 }
ns.Auras = A

local function load()
    local C = C_AddOns
    if not (C and C.LoadAddOn and C.IsAddOnLoaded) then return false end
    if C.IsAddOnLoaded("Blizzard_AuraContainer") then return true end
    local ok, done = pcall(C.LoadAddOn, "Blizzard_AuraContainer")
    return ok and done == true
end

-- Does the game refuse to build or change a container now?
function A.Closed()
    if ns.InCombat() then return true end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, hides = pcall(C_Secrets.ShouldAurasBeSecret)
        return not ok or ns.Game.Secret(hides) or hides ~= false
    end
    return false
end

local seconds, stacks
local function formatters()
    if seconds or not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return end
    local ok, one = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if ok and one and pcall(one.SetBreakpoints, one, { { threshold = 0, step = 1, format = "%d" } }) then seconds = one end
    local fine, two = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if fine and two and pcall(two.SetBreakpoints, two, { { threshold = 0, format = "" }, { threshold = 2, format = "%d" } }) then stacks = two end
end

local function face(b, box, size, alone, o)
    if alone then b:SetAllPoints(box) else b:SetSize(size, size) end
    b:EnableMouse(false)
    local on = b
    if (o.atleast or 1) > 1 then
        -- the game shows this bar only from so many stacks on, and the picture is its child
        on = CreateFrame("StatusBar", nil, b)
        on:SetAllPoints(b)
        b:SetApplicationBar(on, { minApplications = o.atleast, maxApplications = o.atleast })
    end
    local icon = on:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if o.icon then icon:SetTexture(o.icon) else b:SetIcon(icon) end
    if o.ring then
        local ring = CreateFrame("Frame", nil, on)
        ring:SetAllPoints(on)
        S.Box(ring, S.CLEAR, S.GOOD, S.R_LG)
    end
    if on ~= b then return end
    local swipe = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    swipe:SetAllPoints(icon)
    swipe:SetReverse(true)
    swipe:SetDrawEdge(false)
    if swipe.SetHideCountdownNumbers then swipe:SetHideCountdownNumbers(true) end
    pcall(b.SetDurationCooldown, b, swipe)
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints(b)
    over:SetFrameLevel((tonumber((swipe:GetFrameLevel())) or 0) + 2)
    local secs = S.Text(over, math.max(12, math.floor(size * 0.36)), S.TEXT, "OUTLINE")
    secs:SetPoint("CENTER")
    local count = S.Text(over, math.max(12, math.floor(size * 0.3)), S.GOLD, "OUTLINE")
    count:SetPoint("BOTTOMRIGHT", -2, 2)
    formatters()
    if not (seconds and pcall(b.SetDurationText, b, secs, { textFormatter = seconds })) then pcall(b.SetDurationText, b, secs, {}) end
    if not (stacks and pcall(b.SetApplicationCount, b, count, { formatter = stacks })) then pcall(b.SetApplicationCount, b, count, {}) end
end

local function build(cell, o)
    local box
    local ok, err = pcall(function()
        box = CreateFrame("AuraContainer", nil, cell, "CustomAuraContainerTemplate")
        box:SetAllPoints(cell)
        box:SetFrameLevel((tonumber((cell:GetFrameLevel())) or 0) + 3)
        if CustomAuraContainerAuraProcessingPolicy then box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None) end
        local set = {}
        for _, id in ipairs(o.ids) do set[id] = true end
        local slot
        if o.many then
            slot = box:AddAuraGroup("effects", o.filter, { maxFrameCount = o.many, candidateFilters = { includeSpellIDs = set },
                layout = { elementWidth = o.size, elementHeight = o.size, elementSpacing = 4 },
                initializeFrame = function(b) face(b, box, o.size, false, o) end })
        else
            -- `first`: of several that are up the one that ends first
            local sort = o.first and AuraContainerSortMethod and AuraContainerSortMethod.ExpirationOnly or nil
            slot = box:AddAuraSlot("effect", o.filter, { candidateFilters = { includeSpellIDs = set }, sortMethod = sort,
                initializeFrame = function(b) face(b, box, o.size, true, o) end })
        end
        if slot == false or box:SetUnit(o.unit) == false then error("the game refused the slot", 0) end
        box:Show()
    end)
    if not ok and box then pcall(box.Hide, box) end
    return ok and box or nil, err
end

-- Lays the effect o = { ids, unit, filter, size } over the cell, or with `many` a row of up to so
-- many of them from its left end; nil takes it away. Out of a fight
-- at once, else after it. The same effect again changes nothing; the one before only rests, since
-- the game keeps a container for good, and comes back when it is asked for again.
local cells = setmetatable({}, { __mode = "k" }) -- cell -> { key, want, ask, boxes, tries, wait }
function A.Watch(cell, o)
    local key = o and table.concat({ o.unit, o.filter, o.many or 1, o.atleast or 1, o.icon or 0, o.first and 1 or 0, table.concat(o.ids, ",") }, " ")
    local s = cells[cell]
    if not s then
        if not o then return end
        s = { boxes = {}, tries = 0 }
        cells[cell] = s
    end
    s.want, s.ask = key, o
    if s.key == key then return end
    if A.Closed() then
        if s.wait then return end
        s.wait = true
        C_Timer.After(2, function()
            S.AfterCombat("combat-aura-" .. tostring(s), function()
                s.wait = nil
                A.Watch(cell, s.ask)
            end)
        end)
        return
    end
    local was = s.key and s.boxes[s.key]
    if was then pcall(was.SetEnabled, was, false); pcall(was.Hide, was) end
    s.key = nil
    if not o then return end
    local box = s.boxes[key]
    if box then
        pcall(box.SetEnabled, box, true)
        box:Show()
    else
        if s.tries >= A.TRIES or not load() then return end
        box, A.why = build(cell, o)
        if not box then
            s.tries = s.tries + 1
            C_Timer.After(s.tries * 2, function() if s.want == key and not s.key then A.Watch(cell, s.ask) end end)
            return
        end
        s.boxes[key] = box
    end
    s.key = key
end

-- A container hears the changes of its unit's effects, not that the unit is somebody else now: the
-- old one's icons would stay. So a new target, boss or group member has every box of it read again.
function A.Refresh(unit)
    for _, s in pairs(cells) do
        local box = s.key and s.boxes[s.key]
        if box and s.ask and (unit == nil or s.ask.unit == unit) then pcall(box.UpdateAllAuras, box) end
    end
end
ns.On("PLAYER_TARGET_CHANGED", function() A.Refresh("target") end)
ns.On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() A.Refresh("boss1") end)
ns.On("GROUP_ROSTER_UPDATE", function() A.Refresh() end)

-- Does the game draw this cell now? Where it refuses, the caller shows what our own clock knows.
function A.Drawn(cell) return cells[cell] ~= nil and cells[cell].key ~= nil end

-- Sounds of effects, played by the game itself (it knows what an addon may not read).
-- trigger: a name of Enum.UnitAuraSoundTrigger; file: { soundFileID } or { soundFileName }; returns the id to take it away with.
function A.Sound(unit, id, trigger, file)
    local T = Enum and Enum.UnitAuraSoundTrigger
    if not (T and T[trigger] and C_UnitAuras and C_UnitAuras.AddAuraSound) then return nil end
    local ok, sound = pcall(C_UnitAuras.AddAuraSound, T[trigger], { unitToken = unit, spellID = id, soundFileID = file.soundFileID, soundFileName = file.soundFileName, outputChannel = "Master" })
    return ok and ns.Num(sound) or nil
end
function A.Silence(sound)
    if sound and C_UnitAuras and C_UnitAuras.RemoveAuraSound then pcall(C_UnitAuras.RemoveAuraSound, sound) end
end
