local _, ns = ...

-- The herb or the vein right in front of the player: light over it, and beside it the key that takes it. Taken from
-- NodeRadar 3.25.1 (Sparkle.lua), Copyright (C) 2026 ThPi, GPL-3.0-or-later, which has it from Forever Loot Sparkles
-- 1.3.1 (SoftTarget.lua, GPL-3.0-or-later, by the author of Lueur); changed by us: the game's settings go through the
-- skin's store, a closed gate gives the player's own value back, the light and the label are our own: the glow of the
-- toolkit's Quest item sparkle (Tweaks/QuestSparkle.lua) in the colour of what the node gives the skill.
-- The game picks one thing the player can use (the "softinteract" unit) and can give it a nameplate: the light hangs
-- on that. No nameplate and no icon of the game stays on anything else than a node.
-- The game gives herbs and veins only before the character, whatever the settings say (tried in the game on 2027-01-02),
-- so behind it the light stands where our data has the place: once the light saw the node from the front, or the
-- scanner (Live.lua) says that it grows. The drawing on the ground knows where that is on the screen (Dots.Spot);
-- where it does not work the circle round the feet points there (Circle.lua, ns.NearLost).

local S, L, G, R = ns.Skin, ns.L, ns.Game, ns.Routes
local isSecret = G.Secret
local sin, cos, sqrt, min, max = math.sin, math.cos, math.sqrt, math.min, math.max
local floor = math.floor

local SOFT = "softinteract"
-- the light's pictures: the same files as the toolkit's, since this addon works without it (tools/skin/sparkle_art.py)
local ART = "Interface\\AddOns\\Gulli-Gathering\\Art\\"
-- the game drops the target past about 15 yards, whatever is asked for; all around the player, not only ahead
local SETTINGS = { SoftTargetInteract = 3, SoftTargetInteractRange = 60, SoftTargetInteractArc = 2,
    SoftTargetInteractOnlyInRange = 0, SoftTargetIconInteract = 0, SoftTargetLowPriorityIcons = 0 }
-- the nameplate of an object, and the icon the client ties it to: on only while a node is in front
local GATES = { "SoftTargetNameplateInteract", "SoftTargetIconGameObject" }
-- from the nameplate down to the object, how wide the light is, and where the label begins
local OFFSET_Y, SIZE, PLATE_X = -45, 115, 62
-- nameplates shrink with distance: the light follows, within bounds
local SCALE_MIN, SCALE_MAX = 0.6, 1.2
local BRIGHT = 0.87
-- a node nobody can name yet has no colour of its own
local PLAIN = { 1, 0.84, 0.25 }
local POLL, ARRIVE, BLEND, FLASH, LEAVE = 0.12, 0.45, 0.3, 0.5, 0.4
-- a state shows once it held this long: no flicker at the edge of the reach
local STATE_DELAY, LOCK_DELAY = 0.15, 0.6
-- without a readable cursor or name an object this close to a known place is a node, in yards; and how close one must
-- be for the gates to stay open through a fight, since no setting changes there
local PLACE_NEAR, FIGHT_NEAR = 20, 40
-- behind the character: how far the light goes, how far from its place in the data a node seen in front may be, how long
-- it counts as standing, and what is right before the character (half the angle, yards), where the game would give it;
-- half the angle in which a node the game gives may stand
local BEHIND, SEEN_NEAR, SEEN_KEEP, AHEAD, AHEAD_NEAR, FRONT = 20, 15, 120, 25 * math.pi / 180, 10, 75 * math.pi / 180
local GONE, SPOT_HOLD, LOST = 1, 0.4, 0.6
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
local running = false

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

local function takes(kind) return ns.Skill(kind) ~= nil or ns.db.noProf == true and (ns.Extra(kind) or ns.KindOn(kind)) end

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
        if takes(k) and (not kind or k == kind) and (not node or p.node == node) then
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

local function approach(value, target, step)
    if value < target then return min(value + step, target) end
    return max(value - step, target)
end
local function lerp(a, b, t) return a + (b - a) * t end

-- What a node gives the skill: "high" also when the game refuses it or the profession is missing, nil while nobody knows which node it is.
local function bandOf(state, node, kind)
    if state == "locked" or not ns.Skill(kind) then return "high" end
    return node and ns.Band(node) or nil
end
local function colorOf(band) return band and ns.BandColor(band) or PLAIN end

local function put(t, size, x, y, c, white, alpha, angle)
    size = max(size, 0.01)
    t:SetSize(size, size)
    t:ClearAllPoints()
    t:SetPoint("CENTER", frame, "CENTER", x, y)
    t:SetVertexColor(lerp(c[1], 1, white), lerp(c[2], 1, white), lerp(c[3], 1, white), max(0, min(alpha, 1)))
    if angle then t:SetRotation(angle) end
end
local BLACK = { 0, 0, 0 }
-- One frame of the light: wide layers in the node's colour, thin lines nearer to white, over a dark veil so it shows
-- on snow and sand too. `quiet` stands still at its end state.
local function draw(quiet)
    local t, c, r = frame.light, colorOf(now.band), now.ready
    local arrive = 1 - (1 - now.appear) ^ 3
    local a, size = BRIGHT * arrive, SIZE * (1 + 0.45 * (1 - arrive))
    if now.leaving then
        local left = 1 - now.leaving / LEAVE
        a, size = a * left ^ 2, size * (1 + 0.35 * (1 - left ^ 3))
    end
    -- the quest light of the toolkit stands here already: one glow is enough
    if now.quest then a = 0 end
    local phase, spin, flash = now.phase, quiet and 0 or now.spin, now.flash
    local breath = quiet and 0.5 or 0.5 + 0.5 * sin(phase)
    local twinkle = quiet and 0.7 or 0.5 + 0.5 * sin(phase * 2.3 + 1.3)
    put(t.shade, size * 1.15, 0, 0, BLACK, 0, a * 0.3)
    put(t.halo, size * (0.96 + 0.07 * breath), 0, 0, c, 0, a * lerp(0.5, 0.8, r) * (0.8 + 0.2 * breath))
    local wisp = a * (lerp(0.28, 0.45, r) + 0.3 * flash)
    put(t.wisp1, size * 1.03, 0, 0, c, 0.55, wisp, 0.22 * spin)
    put(t.wisp2, size * 0.93, 0, 0, c, 0.55, wisp * 0.8, 2.1 - 0.31 * spin)
    put(t.ring, size, 0, 0, c, 0.55, a * (lerp(0.25, 0.7, r) + 0.25 * flash))
    put(t.comet, size, 0, 0, c, 0.55, a * lerp(0.45, 0.95, r), spin)
    for i, mote in ipairs(frame.motes) do
        local angle, glint = -0.6 * spin + i * 2 * math.pi / 3, 0.5 + 0.5 * sin(phase * 3.1 + i * 2.1)
        put(mote, size * (0.1 + 0.05 * glint), cos(angle) * size * 0.37, sin(angle) * size * 0.37, c, 0.55,
            a * r * (0.45 + 0.55 * glint))
    end
    put(t.flare, size * (0.34 + 0.1 * r + 0.04 * twinkle + 0.3 * flash + 0.5 * (1 - arrive)), 0, 0, c, 0.75,
        a * (lerp(0.35, 0.9, r) * (0.7 + 0.3 * twinkle) + 0.4 * flash), 0.1 * sin(phase * 0.5))
    -- a ring goes out now and then, and one closes on the node when it comes into reach
    local w = now.wave
    local p = w and not quiet and w.age / w.long
    if p and p < 1 then
        local fade = w.inward and (p < 0.7 and p / 0.7 or (1 - p) / 0.3) or (1 - p) ^ 1.5
        put(t.wave, size * lerp(w.from, w.to, 1 - (1 - p) ^ 2), 0, 0, c, 0.55, a * w.peak * fade)
    else
        now.wave = nil
        t.wave:SetVertexColor(1, 1, 1, 0)
    end
end

-- How bright a state is: full in reach, dimmer with a skill too low or out of reach.
local READY = { ready = 1, locked = 0.5, behind = 0.5, far = 0 }
local function drop()
    now.leaving = nil
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetParent(UIParent)
end
-- The light behind the character goes with the picture of the world.
local function followSpot()
    local x, y = ns.Kit.GroundDots.Spot(now.spot)
    if not x then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end
local function animate(_, elapsed)
    elapsed = min(elapsed or 0, 0.1)
    if now.spot and not now.leaving then followSpot() end
    if now.leaving then
        now.leaving = now.leaving + elapsed
        if now.leaving >= LEAVE or S.Calm() then return drop() end
        frame.plate:SetAlpha(1 - now.leaving / LEAVE)
        return draw()
    end
    if S.Calm() then
        -- Reduce motion and a fight: the light stands still, drawn again only when it says something else
        now.appear, now.ready, now.flash, now.wave = 1, READY[now.state], 0, nil
        local key = now.state .. (now.band or "") .. (now.quest and "q" or "")
        if now.still ~= key then
            now.still = key
            frame.plate:SetAlpha(1)
            draw(true)
        end
        return
    end
    now.still = nil
    now.appear = approach(now.appear, 1, elapsed / ARRIVE)
    now.ready = approach(now.ready, READY[now.state], elapsed / BLEND)
    now.flash = approach(now.flash, 0, elapsed / FLASH)
    now.phase = now.phase + elapsed * 2 * math.pi / lerp(3.4, 1.7, now.ready)
    now.spin = now.spin - elapsed * lerp(0.55, 1.6, now.ready)
    now.ping = now.ping - elapsed
    if now.wave then now.wave.age = now.wave.age + elapsed end
    if now.ping <= 0 then
        now.ping = lerp(3.8, 2.4, now.ready)
        now.wave = now.wave or { age = 0, from = 0.55, to = 1.45, long = 1, peak = 0.55 }
    end
    frame.plate:SetAlpha(now.appear)
    draw()
end

-- The label -------------------------------------------------------------------------------------------------

-- The key the player gave the game's "Interact with target", or nil.
function ns.InteractKey()
    local key = GetBindingKey and GetBindingKey("INTERACTTARGET")
    if type(key) ~= "string" or key == "" then return nil end
    return GetBindingText and GetBindingText(key, "KEY_") or key
end

-- What the label says: key (nil when it does nothing now, or there is none), name, line (the profession with the skill the
-- node asks for, and how far it is while out of reach), band and the mark that says the same without the colour.
function ns.NearView(state, kind, node, yards)
    local v = { name = node and ns.NodeName(node) or ns.KindName(kind), band = bandOf(state, node, kind) }
    if state == "ready" and ns.Skill(kind) then v.key = ns.InteractKey() end
    v.mark = v.band == "high" and ART .. "Lock" or v.band and ns.BAND_ART[v.band] or nil
    if node then
        v.line = L.NEAR_SKILL:format(ns.ProfName(kind), ns.NODES[node][3])
    elseif v.band == "high" then
        v.line = L.BAND_HIGH
    end
    if state == "far" and yards then
        local far = L.YARDS:format(yards)
        v.line = v.line and v.line .. S.DOT .. far or far
    end
    return v
end

local function wide(text) return tonumber((text:GetStringWidth())) or 0 end
local MARK = 14
-- The colour of the letters: lighter than the light, so red and green read on grass.
local function textColor(band)
    local c = colorOf(band)
    return { lerp(c[1], 1, 0.35), lerp(c[2], 1, 0.35), lerp(c[3], 1, 0.35) }
end
-- No panel behind it: the letters have a dark edge of their own.
local function buildPlate()
    local p = CreateFrame("Frame", nil, frame)
    p:SetHeight(38)
    p.cap = CreateFrame("Frame", nil, p)
    p.cap:SetHeight(24)
    p.cap:SetPoint("LEFT", 0, 0)
    S.Box(p.cap, { 0, 0, 0, 0.66 }, { 1, 1, 1, 0.8 }, S.R_MD)
    p.key = S.Text(p.cap, 14, S.TEXT, nil, "bold")
    p.key:SetPoint("CENTER")
    p.name = S.Text(p, 16, S.TEXT, "OUTLINE", "bold")
    p.line = S.Text(p, 13, S.TEXT, "OUTLINE", "bold")
    for _, t in ipairs({ p.key, p.name, p.line }) do t:SetWordWrap(false) end
    -- the mark on a dark twin, as the letters have their edge
    p.under, p.mark = p:CreateTexture(nil, "ARTWORK"), p:CreateTexture(nil, "OVERLAY")
    p.under:SetPoint("CENTER", p.mark, "CENTER")
    -- as big as the rest of the screen's texts, however far the nameplate is
    if p.SetIgnoreParentScale then p:SetIgnoreParentScale(true) end
    return p
end
local function fillPlate()
    local p, v = frame.plate, ns.NearView(now.state, now.kind, now.node, now.yards)
    local c, x = textColor(v.band), 0
    p.cap:SetShown(v.key ~= nil)
    if v.key then
        p.key:SetText(v.key)
        x = max(24, wide(p.key) + 12)
        p.cap:SetWidth(x)
        x = x + 8
    end
    p.name:SetText(v.name)
    p.name:SetTextColor(c[1], c[2], c[3], 1)
    p.name:ClearAllPoints()
    p.name:SetPoint("LEFT", p, "LEFT", x, v.line and 9 or 0)
    p.line:SetText(v.line or "")
    p.line:SetTextColor(c[1], c[2], c[3], 1)
    p.line:ClearAllPoints()
    p.line:SetPoint("LEFT", p, "LEFT", x, -9)
    for _, t in ipairs({ p.under, p.mark }) do
        t:SetShown(v.mark ~= nil)
        if v.mark then t:SetTexture(v.mark) end
    end
    -- the padlock has a wide empty edge of its own
    local size = v.band == "high" and 22 or MARK
    p.mark:SetSize(size, size)
    p.under:SetSize(size + 4, size + 4)
    local low = v.line and wide(p.line) or 0
    if v.mark then
        p.under:SetVertexColor(0, 0, 0, 0.9)
        p.mark:SetVertexColor(c[1], c[2], c[3], 1)
        p.mark:ClearAllPoints()
        p.mark:SetPoint("LEFT", p, "LEFT", x + low + 5, v.line and -9 or 0)
        low = low + 5 + size
    end
    p:SetWidth(x + max(wide(p.name), low))
end

local function build()
    frame = CreateFrame("Frame")
    frame:SetSize(1, 1)
    frame:Hide()
    frame.light, frame.motes = {}, {}
    local function layer(file, where, sub, blend)
        local t = frame:CreateTexture(nil, where, nil, sub)
        t:SetTexture(ART .. file)
        t:SetBlendMode(blend or "ADD")
        t:SetVertexColor(1, 1, 1, 0)
        if t.SetSnapToPixelGrid then
            t:SetSnapToPixelGrid(false)
            t:SetTexelSnappingBias(0)
        end
        return t
    end
    local l = frame.light
    l.shade = layer("GlowSoft", "BACKGROUND", -1, "BLEND")
    l.halo = layer("GlowHalo", "BACKGROUND", 1)
    l.wisp1, l.wisp2 = layer("GlowWisp", "BACKGROUND", 2), layer("GlowWisp", "BACKGROUND", 2)
    l.wave = layer("GlowRing", "BORDER", 0)
    l.ring, l.comet = layer("GlowRing", "ARTWORK", 0), layer("GlowComet", "ARTWORK", 1)
    for i = 1, 3 do frame.motes[i] = layer("GlowSoft", "OVERLAY", 0) end
    l.flare = layer("GlowFlare", "OVERLAY", 2)
    frame.plate = buildPlate()
    frame:SetScript("OnUpdate", animate)
end

-- The game's own icon on that nameplate would lie over the light.
local function iconOf(plate) return plate.UnitFrame and plate.UnitFrame.SoftTargetFrame end
local function showIcon(plate, shown)
    local ok, icon = pcall(iconOf, plate)
    if ok and icon then pcall(icon.SetAlpha, icon, shown and 1 or 0) end
end

-- The light shrinks with its nameplate, but not below what can still be seen.
local function fitScale(plate)
    local ps, us = safe(plate.GetEffectiveScale, plate), safe(UIParent.GetEffectiveScale, UIParent)
    if type(ps) ~= "number" or type(us) ~= "number" or ps <= 0 or us <= 0 then return end
    frame:SetScale(max(SCALE_MIN, min(SCALE_MAX, ps / us)) * us / ps)
end
-- Whether the toolkit's quest light stands on this nameplate.
local function questLight(plate)
    return GulliToolkit and GulliToolkit.SparkleOn and safe(GulliToolkit.SparkleOn, plate) == true or nil
end

-- The light goes: it fades where it stood, or at once.
local function release(atOnce)
    if not now.anchor then
        if atOnce and now.leaving then drop() end
        return
    end
    showIcon(now.anchor, true)
    now.anchor, now.retarget, now.spot, ns.Kit.shines = nil, nil, nil, nil
    local x, y = nil, nil
    if not atOnce and not S.Calm() then
        local ok, cx, cy = pcall(frame.GetCenter, frame)
        if ok and not isSecret(cx) and not isSecret(cy) then x, y = tonumber(cx), tonumber(cy) end
    end
    local es, us = safe(frame.GetEffectiveScale, frame), safe(UIParent.GetEffectiveScale, UIParent)
    if not (x and y and type(es) == "number" and type(us) == "number" and es > 0 and us > 0) then return drop() end
    frame:ClearAllPoints()
    frame:SetParent(UIParent)
    frame:SetScale(es / us)
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    now.leaving = 0
end
-- On a nameplate, or with `spot` at a place behind the character (the nameplate is then the screen).
local function attach(plate, state, kind, node, yards, place, spot)
    if not frame then build() end
    -- the same node, only from the other side: it does not arrive again
    local same = place ~= nil and now.place == place and now.leaving ~= nil
    now.leaving = nil
    frame:SetParent(plate)
    fitScale(plate)
    -- under what the nameplate shows, so its text stays readable
    local level = safe(plate.GetFrameLevel, plate)
    if level then frame:SetFrameLevel(max(level - 1, 0)) end
    frame:ClearAllPoints()
    now.spot, now.place, ns.Kit.shines = spot, place, place
    if spot then
        frame:SetFrameStrata("BACKGROUND")
        followSpot()
    else
        frame:SetPoint("CENTER", plate, "CENTER", 0, OFFSET_Y)
    end
    if frame.SetIgnoreParentAlpha then frame:SetIgnoreParentAlpha(true) end
    local p = frame.plate
    if p.SetIgnoreParentScale then
        S.ApplyScale(p, (tonumber((UIParent:GetEffectiveScale())) or 1) * S.BaseScale())
    end
    p:ClearAllPoints()
    p:SetPoint("LEFT", frame, "CENTER", PLATE_X, 0)
    showIcon(plate, false)
    now.anchor, now.state, now.pending, now.kind, now.node, now.yards = plate, state, nil, kind, node, yards
    now.band, now.quest = bandOf(state, node, kind), questLight(plate)
    now.ready, now.appear, now.still, now.flash, now.wave = 0, same and 1 or 0, nil, 0, nil
    now.phase, now.spin, now.ping = now.phase or 0, now.spin or 0, 1
    fillPlate()
    frame:Show()
end
local function propose(state, kind, node, yards)
    fitScale(now.anchor)
    now.quest = questLight(now.anchor)
    -- the skill may have gone up meanwhile
    local band = bandOf(now.state, node, kind)
    if node ~= now.node or kind ~= now.kind or yards ~= now.yards or band ~= now.band then
        now.kind, now.node, now.yards, now.band = kind, node, yards, band
        fillPlate()
    end
    if state == now.state then now.pending = nil return end
    local t = GetTime()
    if now.pending ~= state then
        now.pending, now.since = state, t
    elseif t - now.since >= (state == "locked" and LOCK_DELAY or STATE_DELAY) then
        now.pending, now.state, now.band = nil, state, bandOf(state, node, kind)
        fillPlate()
        -- it flares when it comes into reach
        if state ~= "far" then
            now.flash, now.wave = 1, { age = 0, from = 1.5, to = 1, long = 0.35, peak = 0.9, inward = true }
        end
    end
end

-- Behind the character --------------------------------------------------------------------------------------

-- The places the light saw a node at, each { when, from how far }; the one right before the character where the game gives none now.
local stood, empty, emptyAt = {}, nil, nil
local lost, lostAt

local function yardsOf(p, east, north) return sqrt((p.east - east) ^ 2 + (p.north - north) ^ 2) end
-- How far off the way the character faces a place lies, 0 to pi; nil when the game does not tell.
local function offOf(p, east, north)
    local facing = safe(GetPlayerFacing)
    if type(facing) ~= "number" then return nil end
    return math.abs((math.atan2(east - p.east, p.north - north) - facing + math.pi) % (2 * math.pi) - math.pi)
end
-- The known place of a node seen in front: the nearest one that is in front, since two may lie close together.
local function placeOf(node)
    local map, east, north = ns.Here()
    if not (node and map and east) then return nil end
    local best, far = nil, SEEN_NEAR
    for _, p in ipairs(R.Places(map)) do
        if p.node == node and math.abs(p.east - east) <= far and math.abs(p.north - north) <= far then
            local yards = yardsOf(p, east, north)
            -- (right at the feet the angle says nothing)
            if yards <= far and (yards < 1 or (offOf(p, east, north) or 0) <= FRONT) then best, far = p, yards end
        end
    end
    return best, far
end
-- One plant stands at one place: its neighbours of the same node are forgotten.
local function forgetNear(p)
    for q in pairs(stood) do
        if q.node == p.node and q.map == p.map and yardsOf(q, p.east, p.north) <= SEEN_NEAR then stood[q] = nil end
    end
end
local function saw(p, yards)
    local s = stood[p] or { 0, 0 }
    s[1], s[2] = GetTime(), max(s[2], yards)
    forgetNear(p)
    stood[p] = s
end
-- Gathered by the player.
function ns.NearTaken(p) forgetNear(p) end
-- The nearest place that has something standing and is not right ahead. `other`: the game has something else picked,
-- which says nothing about what is ahead.
local function findBehind(other)
    local map, east, north = ns.Here()
    if not (map and east) then return nil end
    local t, best, far = GetTime(), nil, BEHIND
    local front
    local function try(p, seenFrom)
        local yards = yardsOf(p, east, north)
        if yards > far or not takes(ns.NODES[p.node][2]) then return end
        if yards <= max(AHEAD_NEAR, seenFrom or 0) and (offOf(p, east, north) or math.pi) <= AHEAD then
            front = p
            return
        end
        best, far = p, yards
    end
    for p, s in pairs(stood) do
        if t - s[1] > SEEN_KEEP or p.map ~= map or ns.Bare(p) then stood[p] = nil else try(p, s[2]) end
    end
    for _, p in ipairs(ns.Standing()) do
        if p.map == map then try(p) end
    end
    -- looked at, and the game gives nothing: somebody took it
    if front ~= empty or other then empty, emptyAt = front, t end
    if front and t - emptyAt >= GONE then stood[front] = nil end
    return best
end
-- Nothing in front: the light goes to what stands behind, or out.
local function behind(other)
    local place = findBehind(other)
    ns.Kit.behind = place
    if not place then
        lost = nil
        return release()
    end
    local t = GetTime()
    local x, _, outside = ns.Kit.GroundDots.Spot(place)
    if x or outside then lost = nil
    elseif lost ~= place then lost, lostAt = place, t end
    local kind = ns.NODES[place.node][2]
    if x then
        now.spotAt = t
        if now.spot ~= place then
            release()
            return attach(UIParent, "behind", kind, place.node, nil, place, place)
        end
    elseif now.spot ~= place or t - now.spotAt > SPOT_HOLD then
        return release()
    end
    propose("behind", kind, place.node)
end
-- The place behind the character that the light cannot stand at, since nothing can be drawn in the world now.
function ns.NearLost()
    return running and lost and GetTime() - lostAt >= LOST and lost or nil
end

local function look()
    local unit, plate, unknown = resolve()
    if not unit then
        setGate(unknown == true)
        return behind()
    end
    local kind, node, blocked
    if safe(UnitIsGameObject, unit) == true then kind, node, blocked = classify(unit) end
    if kind and not takes(kind) then kind = nil end
    setGate(kind ~= nil)
    if not kind then return behind(true) end
    ns.Kit.behind, lost, empty = nil, nil, nil
    local place, from = placeOf(node)
    if place then saw(place, from) end
    -- a nameplate just asked for comes with a later look
    if not plate then return release() end
    local state = stateOf(unit, blocked)
    local yards = state == "far" and node and select(2, placeNear(kind, FAR_NEAR, node)) or nil
    yards = yards and floor(yards + 0.5)
    if now.anchor ~= plate or now.retarget then
        release()
        attach(plate, state, kind, node, yards, place)
    else
        propose(state, kind, node, yards)
        -- its place may be known only from nearer by
        if place then now.place, ns.Kit.shines = place, place end
    end
end

-- Running ------------------------------------------------------------------------------------------------------

local EVENTS = { "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_SOFT_INTERACT_CHANGED",
    "PLAYER_REGEN_DISABLED" }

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
    return ns.entered and not ns.paused and ns.db ~= nil and ns.db.near == true and ns.Looks()
        and S.HasCVar("SoftTargetInteract") or false
end

-- Starts or stops it: after entering the world, a setting, a pause, a profession learned.
function ns.NearApply()
    if not ns.db then return end
    if not ns.NearWanted() then
        if running then
            running = false
            release(true)
            events:Hide()
            events:UnregisterAllEvents()
            wipe(plates)
            wipe(stood)
            ns.Kit.behind, lost = nil, nil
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
