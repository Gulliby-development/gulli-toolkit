local _, ns = ...

-- The herb or the vein right in front of the player: light over it, and beside it the key that takes it. Taken from
-- NodeRadar 3.25.1 (Sparkle.lua), Copyright (C) 2026 ThPi, GPL-3.0-or-later, which has it from Forever Loot Sparkles
-- 1.3.1 (SoftTarget.lua, GPL-3.0-or-later, by the author of Lueur); changed by us: the game's settings go through the
-- skin's store, a closed gate gives the player's own value back, the plate with the key, calm motion.
-- The game picks one thing the player can use (the "softinteract" unit) and can give it a nameplate: the light hangs
-- on that. No nameplate and no icon of the game stays on anything else than a node.

local S, L, G, R = ns.Skin, ns.L, ns.Game, ns.Routes
local isSecret = G.Secret
local sin, cos, sqrt, random, min, max, pi = math.sin, math.cos, math.sqrt, math.random, math.min, math.max, math.pi
local floor = math.floor

local SOFT = "softinteract"
local STAR = "Interface\\AddOns\\Gulli-Gathering\\Art\\Star"
-- the game drops the target past about 15 yards, whatever is asked for; all around the player, not only ahead
local SETTINGS = { SoftTargetInteract = 3, SoftTargetInteractRange = 60, SoftTargetInteractArc = 2,
    SoftTargetInteractOnlyInRange = 0, SoftTargetIconInteract = 0, SoftTargetLowPriorityIcons = 0 }
-- the nameplate of an object, and the icon the client ties it to: on only while a node is in front
local GATES = { "SoftTargetNameplateInteract", "SoftTargetIconGameObject" }
-- from the nameplate down to the object, how far round it the glints appear, and where the plate begins
local OFFSET_Y, SPREAD, PLATE_X = -45, 46, 62
local GLINT_SIZE, GLINT_COUNT = 34, 7
local GOLD, GREY = { 1, 0.88, 0.52 }, { 0.62, 0.62, 0.62 }
local POLL, FADE_IN, BLEND = 0.12, 0.35, 0.3
-- a state shows once it held this long: no flicker at the edge of the reach
local STATE_DELAY, LOCK_DELAY = 0.15, 0.6
-- without a readable cursor or name an object this close to a known place is a node, in yards; and how close one must
-- be for the gates to stay open through a fight, since no setting changes there
local PLACE_NEAR, FIGHT_NEAR = 20, 40
-- the game picks an object up to 60 yards ahead; its place in our data may lie a little farther
local FAR_NEAR = 65
-- the game's cursor over a node: a file id, a path or an atlas name
local CURSORS = { Mine = "ore", GatherHerbs = "herb" }
local CURSOR_WORDS = { { "gather", "herb" }, { "mine", "ore" } }

local STORE = "near"
local frame, events, probe, cursorFiles
local gate
local plates, directWorks = {}, false
-- what the light shows: anchor (a nameplate), state, node, kind
local now = {}

-- Calls about another unit can fail or answer with a secret value: both count as unknown.
local function safe(fn, ...)
    if not fn then return nil end
    local ok, result = pcall(fn, ...)
    if not ok or isSecret(result) then return nil end
    return result
end

-- The game's settings ----------------------------------------------------------------------------------

-- What the player had, by setting. An entry that lost its value is dropped, else our own would stay for good.
local function store()
    if type(ns.db.nearSaved) ~= "table" then ns.db.nearSaved = {} end
    local saved = ns.db.nearSaved
    for name, s in pairs(saved) do
        if type(s) ~= "table" or type(s.was) ~= "string" then saved[name] = nil end
    end
    return saved
end
-- The toolkit's Quest item sparkle wants the same settings: with the toolkit loaded it holds them for both.
local function shared() return GulliToolkit and GulliToolkit.HoldCVars end
local function holdShared(hold, open)
    local want = {}
    for name, value in pairs(SETTINGS) do want[name] = value end
    if open then for _, name in ipairs(GATES) do want[name] = 1 end end
    hold("gathering", want)
end
local function setGate(open)
    if open == gate or G.InCombat() then return end
    gate = open
    local hold = shared()
    if hold then return holdShared(hold, open) end
    for _, name in ipairs(GATES) do
        if open then S.CVar(STORE, name, 1, store()) else S.CVarRestoreOne(name, store()) end
    end
end
local function takeSettings()
    local hold = shared()
    if hold then
        -- what a run without the toolkit left behind goes back first
        S.CVarRestore(STORE, store())
        return holdShared(hold, false)
    end
    for name, value in pairs(SETTINGS) do S.CVar(STORE, name, value, store()) end
end
local function giveSettings()
    local hold = shared()
    if hold then hold("gathering", nil) end
    if type(ns.db.nearSaved) == "table" then S.CVarRestore(STORE, ns.db.nearSaved) end
end

-- What is in front ---------------------------------------------------------------------------------------

local function readCursors()
    probe = UIParent:CreateTexture(nil, "BACKGROUND")
    probe:Hide()
    cursorFiles = {}
    if not GetFileIDFromPath then return end
    for file, kind in pairs(CURSORS) do
        for _, prefix in ipairs({ "", "Unable" }) do
            local path = "Interface\\Cursor\\" .. prefix .. file
            local id = safe(GetFileIDFromPath, path) or safe(GetFileIDFromPath, path .. ".blp")
            if id then cursorFiles[id] = { kind, prefix ~= "" } end
        end
    end
end
local function cursorName(name)
    if isSecret(name) or type(name) ~= "string" then return nil end
    name = G.Fold(name)
    for _, w in ipairs(CURSOR_WORDS) do
        if name:find(w[1], 1, true) then return w[2], name:find("unable", 1, true) ~= nil end
    end
end
-- The kind the cursor over the unit names, and whether the game refuses it. Without a kind the second value says
-- whether the game showed another cursor.
local function cursorOf(unit)
    if not probe then readCursors() end
    if not safe(SetUnitCursorTexture, probe, unit, nil, true) then return nil end
    local texture, atlas = probe:GetTexture(), probe.GetAtlas and probe:GetAtlas()
    local file = not isSecret(texture) and type(texture) == "number" and cursorFiles[texture]
    if file then return file[1], file[2] end
    local kind, blocked = cursorName(texture)
    if kind then return kind, blocked end
    kind, blocked = cursorName(atlas)
    if kind then return kind, blocked end
    return nil, not isSecret(texture) and texture ~= nil or not isSecret(atlas) and atlas ~= nil
end

-- The nearest known place within reach yards of what the character gathers, of one kind or one node if given: its
-- node and how far it is. Kept for a moment.
local seen = {}
local function placeNear(kind, reach, node)
    local t = GetTime()
    if seen.at and t - seen.at < 0.5 and t >= seen.at and seen.kind == kind and seen.reach == reach
        and seen.only == node then return seen.node, seen.yards end
    seen.at, seen.kind, seen.reach, seen.only, seen.node, seen.yards = t, kind, reach, node, nil, nil
    local map, east, north = ns.Here()
    if not (map and east) then return nil end
    local best = reach * reach
    for _, p in ipairs(R.Places(map)) do
        local k = ns.NODES[p.node][2]
        if ns.Skill(k) and (not kind or k == kind) and (not node or p.node == node) then
            local d = (p.east - east) ^ 2 + (p.north - north) ^ 2
            if d <= best then best, seen.node, seen.yards = d, p.node, sqrt(d) end
        end
    end
    return seen.node, seen.yards
end

-- kind, node (nil when not known which) and whether the skill is too low; nil for anything that is no node.
local function classify(unit)
    local kind, blocked = cursorOf(unit)
    local name, guid = safe(UnitName, unit), safe(UnitGUID, unit)
    local node = ns.NodeByName(name) or ns.NodeOfGuid(guid)
    if node then return ns.NODES[node][2], node, kind and blocked or not ns.CanGather(node) end
    -- a name, an id or a cursor the game shows says it is something else: no guess from the places
    if name or guid then return kind, nil, blocked end
    if not kind and blocked then return nil end
    node = placeNear(kind, PLACE_NEAR)
    if kind then return kind, node, blocked end
    if node then return ns.NODES[node][2], node, false end
end

-- "ready" in reach, "far" out of it, "locked" in reach but the skill is too low
local function stateOf(unit, blocked)
    local reach = safe(UnitIsInInteractRange, unit)
    if reach == false then return "far" end
    if blocked then return reach == true and "locked" or "far" end
    return "ready"
end

local function plateOf(unit) return C_NamePlate and safe(C_NamePlate.GetNamePlateForUnit, unit) end

-- true, false, or nil when the client does not say: an object does not exist to UnitExists
local function targetExists()
    local unit, object = safe(UnitExists, SOFT), safe(UnitIsGameObject, SOFT)
    if unit == true or object == true then return true end
    if unit == false and object == false then return false end
end
-- The unit to ask, its nameplate (nil while the game has not made it) and, without a unit, whether that is for not
-- knowing. Until "softinteract" gave an object's nameplate on this client, the ones on the screen are looked through.
local function resolve()
    local exists = targetExists()
    if exists == false then return nil end
    local plate = plateOf(SOFT)
    if plate then
        if not directWorks and safe(UnitIsGameObject, SOFT) == true then directWorks = true end
        return SOFT, plate
    end
    if not directWorks then
        for unit in pairs(plates) do
            if safe(UnitIsGameObject, unit) == true or safe(UnitIsUnit, unit, SOFT) == true then
                plate = plateOf(unit)
                if plate then return unit, plate end
            end
        end
    end
    if exists then return SOFT, nil end
    return nil, nil, true
end

-- The light ------------------------------------------------------------------------------------------------

local function respawn(g, burst)
    local angle, reach = random() * 2 * pi, sqrt(random())
    g.x, g.y = cos(angle) * reach * SPREAD, sin(angle) * reach * SPREAD * 0.75
    g.life, g.scale = 0.6 + 0.8 * random(), 0.5 + 0.7 * random()
    g.angle, g.turn = random() * 2 * pi, (random() - 0.5) * 2
    g.age = burst and 0 or -0.6 * random()
end
local function approach(value, target, step)
    if value < target then return min(value + step, target) end
    return max(value - step, target)
end
local function lerp(a, b, t) return a + (b - a) * t end

local function paint(g, shine, alpha, r, gr, b)
    local size = max(GLINT_SIZE * g.scale * (0.35 + 0.65 * shine), 0.01)
    g.tex:ClearAllPoints()
    g.tex:SetPoint("CENTER", frame, "CENTER", g.x, g.y + 10 * max(g.age, 0))
    g.tex:SetSize(size, size)
    g.tex:SetRotation(g.angle + g.turn * max(g.age, 0))
    g.tex:SetVertexColor(r, gr, b, min(alpha * shine, 1))
end
-- Reduce motion: the glints stand still, evenly round the node.
local function still(alpha, r, gr, b)
    for i, g in ipairs(frame.glints) do
        local a = (i - 1) / GLINT_COUNT * 2 * pi
        g.x, g.y, g.age, g.angle, g.scale = cos(a) * SPREAD * 0.7, sin(a) * SPREAD * 0.5, 0, 0, i % 2 == 0 and 0.6 or 0.9
        paint(g, 0.8, alpha, r, gr, b)
    end
end
local function animate(_, elapsed)
    elapsed = min(elapsed or 0, 0.1)
    local calm = S.Calm()
    local step = calm and 1 or elapsed
    now.appear = approach(now.appear, 1, step / FADE_IN)
    now.ready = approach(now.ready, now.state == "ready" and 1 or 0, step / BLEND)
    now.locked = approach(now.locked, now.state == "locked" and 1 or 0, step / BLEND)
    -- dimmer and slower out of reach, grey on a node the skill is too low for
    local alpha = now.appear * lerp(0.55, 1, now.ready) * (1 - 0.55 * now.locked)
    local r, gr, b = lerp(GOLD[1], GREY[1], now.locked), lerp(GOLD[2], GREY[2], now.locked), lerp(GOLD[3], GREY[3], now.locked)
    frame.plate:SetAlpha(now.appear)
    if calm then
        if now.still ~= now.state then
            now.still = now.state
            still(alpha, r, gr, b)
        end
        return
    end
    if now.still then
        now.still = nil
        for _, g in ipairs(frame.glints) do respawn(g) end
    end
    local speed = lerp(0.8, 1.2, now.ready) * (1 - 0.5 * now.locked)
    for _, g in ipairs(frame.glints) do
        g.age = g.age + elapsed * speed
        if g.age >= g.life then respawn(g) end
        paint(g, g.age > 0 and sin(pi * g.age / g.life) or 0, alpha, r, gr, b)
    end
end

-- The plate -------------------------------------------------------------------------------------------------

-- The key the player gave the game's "Interact with target", or nil.
function ns.InteractKey()
    local key = GetBindingKey and GetBindingKey("INTERACTTARGET")
    if type(key) ~= "string" or key == "" then return nil end
    return GetBindingText and GetBindingText(key, "KEY_") or key
end

-- What the plate says: key (nil when it does nothing now, or there is none), word, name, and whether the word comes
-- after the name (`after`: how far it is, or in red, `bad`, the skill it asks for).
function ns.NearView(state, kind, node, yards)
    local v = { name = node and ns.NodeName(node) or ns.KindName(kind) }
    if state == "ready" then
        v.key, v.word = ns.InteractKey(), kind == "ore" and L.NEAR_MINE or L.NEAR_PICK
    elseif state == "locked" then
        v.word, v.bad, v.after = node and L.BOOK_NEED:format(ns.NODES[node][3]) or L.BAND_HIGH, true, true
    elseif yards then
        v.word, v.after = L.YARDS:format(yards), true
    end
    return v
end

local function wide(text) return tonumber((text:GetStringWidth())) or 0 end
local function buildPlate()
    local p = CreateFrame("Frame", nil, frame)
    p:SetHeight(32)
    S.HudPanel(p)
    p.cap = CreateFrame("Frame", nil, p)
    p.cap:SetHeight(22)
    p.cap:SetPoint("LEFT", 6, 0)
    S.Box(p.cap, S.RAISED, S.GOLD_DIM, S.R_MD)
    p.key = S.Text(p.cap, 13, S.TEXT, nil, "bold")
    p.key:SetPoint("CENTER")
    p.key:SetWordWrap(false)
    p.word = S.Text(p, 13, S.MUTED)
    p.word:SetWordWrap(false)
    p.name = S.Text(p, 14, S.GOLD)
    p.name:SetWordWrap(false)
    -- as big as the rest of the screen's texts, however far the nameplate is
    if p.SetIgnoreParentScale then p:SetIgnoreParentScale(true) end
    return p
end
local function fillPlate()
    local p, v = frame.plate, ns.NearView(now.state, now.kind, now.node, now.yards)
    local x = 8
    p.cap:SetShown(v.key ~= nil)
    if v.key then
        p.key:SetText(v.key)
        local w = max(22, wide(p.key) + 12)
        p.cap:SetWidth(w)
        x = 6 + w + 8
    end
    local function put(text, value)
        text:SetText(value or "")
        text:SetShown(value ~= nil)
        if not value then return end
        text:ClearAllPoints()
        text:SetPoint("LEFT", p, "LEFT", x, 0)
        x = x + wide(text) + 6
    end
    local c = v.bad and S.BAD or S.MUTED
    p.word:SetTextColor(c[1], c[2], c[3])
    -- first what the key does, then the name; what is missing comes after the name
    if v.after then
        put(p.name, v.name)
        put(p.word, v.word)
    else
        put(p.word, v.word)
        put(p.name, v.name)
    end
    p:SetWidth(x + 4)
end

local function build()
    frame = CreateFrame("Frame")
    frame:SetSize(1, 1)
    frame:Hide()
    frame.glints = {}
    for i = 1, GLINT_COUNT do
        local t = frame:CreateTexture(nil, "OVERLAY")
        t:SetTexture(STAR)
        t:SetBlendMode("ADD")
        t:SetVertexColor(1, 1, 1, 0)
        if t.SetSnapToPixelGrid then
            t:SetSnapToPixelGrid(false)
            t:SetTexelSnappingBias(0)
        end
        frame.glints[i] = { tex = t }
    end
    frame.plate = buildPlate()
    frame:SetScript("OnUpdate", animate)
end

-- The game's own icon on that nameplate would lie over the light.
local function iconOf(plate) return plate.UnitFrame and plate.UnitFrame.SoftTargetFrame end
local function showIcon(plate, shown)
    local ok, icon = pcall(iconOf, plate)
    if ok and icon then pcall(icon.SetAlpha, icon, shown and 1 or 0) end
end

local function release()
    if not now.anchor then return end
    showIcon(now.anchor, true)
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetParent(UIParent)
    now.anchor, now.retarget = nil, nil
end
local function attach(plate, state, kind, node, yards)
    if not frame then build() end
    frame:SetParent(plate)
    -- under what the nameplate shows, so its text stays readable
    local level = safe(plate.GetFrameLevel, plate)
    if level then frame:SetFrameLevel(max(level - 1, 0)) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", plate, "CENTER", 0, OFFSET_Y)
    if frame.SetIgnoreParentAlpha then frame:SetIgnoreParentAlpha(true) end
    local p = frame.plate
    if p.SetIgnoreParentScale then
        S.ApplyScale(p, (tonumber((UIParent:GetEffectiveScale())) or 1) * S.BaseScale())
    end
    p:ClearAllPoints()
    p:SetPoint("LEFT", frame, "CENTER", PLATE_X, 0)
    showIcon(plate, false)
    now.anchor, now.state, now.pending, now.kind, now.node, now.yards = plate, state, nil, kind, node, yards
    now.ready, now.locked, now.appear, now.still = state == "ready" and 1 or 0, state == "locked" and 1 or 0, 0, nil
    for _, g in ipairs(frame.glints) do respawn(g) end
    fillPlate()
    frame:Show()
end
local function propose(state, kind, node, yards)
    if node ~= now.node or kind ~= now.kind or yards ~= now.yards then
        now.kind, now.node, now.yards = kind, node, yards
        fillPlate()
    end
    if state == now.state then now.pending = nil return end
    local t = GetTime()
    if now.pending ~= state then
        now.pending, now.since = state, t
    elseif t - now.since >= (state == "locked" and LOCK_DELAY or STATE_DELAY) then
        now.pending, now.state = nil, state
        fillPlate()
        -- every glint starts anew at once: the burst when it comes into reach
        if state == "ready" then for _, g in ipairs(frame.glints) do respawn(g, true) end end
    end
end

local function look()
    local unit, plate, unknown = resolve()
    if not unit then
        setGate(unknown == true)
        return release()
    end
    local kind, node, blocked
    if safe(UnitIsGameObject, unit) == true then kind, node, blocked = classify(unit) end
    if kind and not ns.Skill(kind) then kind = nil end
    setGate(kind ~= nil)
    -- a nameplate just asked for comes with a later look
    if not (kind and plate) then return release() end
    local state = stateOf(unit, blocked)
    local yards = state == "far" and node and select(2, placeNear(kind, FAR_NEAR, node)) or nil
    yards = yards and floor(yards + 0.5)
    if now.anchor ~= plate or now.retarget then
        release()
        attach(plate, state, kind, node, yards)
    else
        propose(state, kind, node, yards)
    end
end

-- Running ------------------------------------------------------------------------------------------------------

local EVENTS = { "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_SOFT_INTERACT_CHANGED",
    "PLAYER_REGEN_DISABLED" }
local running = false

local function onEvent(_, event, a, b)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if not isSecret(a) and a then plates[a] = true end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if isSecret(a) or not a then return end
        plates[a] = nil
        local plate = plateOf(a)
        if plate and plate == now.anchor then release() end
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        -- a nameplate handed on from one target to the next does not show the change
        if not isSecret(a) and not isSecret(b) and a and b and a ~= b then now.retarget = now.anchor ~= nil end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- the settings change for the last time before the fight: near a known place the gates stay open for the node
        -- there, elsewhere they close, since an open one gives more than nodes a nameplate
        setGate(placeNear(nil, FIGHT_NEAR) ~= nil)
    end
end

function ns.NearWanted()
    return ns.entered and not ns.paused and ns.db ~= nil and ns.db.near == true and ns.Gathers()
        and S.HasCVar("SoftTargetInteract") or false
end

-- Starts or stops it: after entering the world, a setting, a pause, a profession learned.
function ns.NearApply()
    if not ns.db then return end
    if not ns.NearWanted() then
        if running then
            running = false
            release()
            events:Hide()
            events:UnregisterAllEvents()
            wipe(plates)
        end
        gate = nil
        -- also what a crash left behind
        giveSettings()
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:Hide()
        local since = 0
        events:SetScript("OnUpdate", function(_, elapsed)
            since = since + (elapsed or 0)
            if since < POLL then return end
            since = 0
            look()
        end)
        events:SetScript("OnEvent", onEvent)
    end
    -- only at the start: a setting the player changes meanwhile stays
    if running then return end
    running, gate = true, nil
    takeSettings()
    for _, event in ipairs(EVENTS) do
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event) then
            pcall(events.RegisterEvent, events, event)
        end
    end
    events:Show()
end

function ns.NearEvent(event)
    if event == "PLAYER_LOGOUT" and ns.db then giveSettings() end
end

-- For the tests and the previews.
function ns.NearState() return now, frame end
