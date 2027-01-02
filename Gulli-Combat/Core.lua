-- Gulli Combat: what a fight needs on the screen, class by class. This file holds the settings, who
-- plays (class, talent tab, known spells), the list of frames and the events. A frame is one row
-- of ns.Frame{...} in the file that has its rules; Frames.lua shows, places and paints them all.
--
-- In a fight WoW Forever hides the player's own auras, cooldown numbers and power from an addon.
-- So nothing here depends on reading them: cooldowns and effects are drawn by the game itself
-- (a duration object, an aura container), a swing and a cast are told by events, and time is
-- counted by our own clock. A new part keeps that rule, with a test where every answer is hidden.

local ADDON, ns = ...
local L = ns.L
local G = ns.Game
local secret = G.Secret

ns.OPT_ICON = {
    cooldowns = "Interface\\Icons\\Ability_Rogue_Sprint",
    debuffs = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    procs = "Interface\\Icons\\Spell_Holy_PowerInfusion",
    power = "Interface\\Icons\\Spell_Arcane_ArcaneTorrent",
    swing = "Interface\\Icons\\INV_Sword_04",
    fight = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    hawks = "Interface\\Icons\\Ability_Hunter_Pet_Owl",
    tank = "Interface\\Icons\\Ability_Warrior_ShieldWall",
    boss = "Interface\\Icons\\Ability_Warrior_Sunder",
    trinkets = "Interface\\Icons\\INV_Jewelry_Talisman_07",
    weapons = "Interface\\Icons\\INV_Sword_39",
    combatOnly = "Interface\\Icons\\Ability_DualWield",
    scale = "Interface\\Icons\\INV_Misc_Spyglass_02",
    hideGame = "Interface\\Icons\\Ability_Rogue_Ambush",
    countdown = "Interface\\Icons\\Spell_Nature_TimeStop",
    weaponKey = "Interface\\Icons\\INV_Misc_Key_03",
    soundProc = "Interface\\Icons\\INV_Misc_Bell_01",
    soundDrop = "Interface\\Icons\\INV_Misc_Drum_01",
    next = "Interface\\Icons\\Ability_Hunter_MasterMarksman",
    alpha = "Interface\\Icons\\Spell_Nature_Invisibilty",
    items = "Interface\\Icons\\INV_Potion_27",
    range = "Interface\\Icons\\Ability_Warrior_Charge",
    totem = "Interface\\Icons\\Spell_Nature_Windfury",
    others = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    cards = "Interface\\Icons\\Spell_Holy_SealOfMight",
    gearProcs = "Interface\\Icons\\Spell_Holy_BlessingOfStrength",
    potions = "Interface\\Icons\\INV_Potion_54",
    fearWard = "Interface\\Icons\\Spell_Holy_Excorcism",
    rangeNoPvp = "Interface\\Icons\\INV_BannerPVP_02",
    markExecute = "Interface\\Icons\\INV_Sword_48",
    markReady = "Interface\\Icons\\Ability_MeleeDamage",
    markLoose = "Interface\\Icons\\Spell_Nature_Reincarnation",
    markThreat = "Interface\\Icons\\Ability_Hunter_MasterMarksman",
    cardLog = "Interface\\Icons\\INV_Misc_Book_09",
    cardPlate = "Interface\\Icons\\INV_Misc_Note_01",
    cardTime = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    cardSeals = "Interface\\Icons\\Ability_Warrior_InnerRage",
    cardAllSeals = "Interface\\Icons\\Spell_Holy_HolySmite",
    cardWind = "Interface\\Icons\\Spell_Nature_Cyclone",
    cardExtra = "Interface\\Icons\\Spell_Nature_Windfury",
    cardSpells = "Interface\\Icons\\Spell_Nature_Lightning",
    cardMiss = "Interface\\Icons\\Ability_Kick",
    autoTrinket = "Interface\\Icons\\Spell_Nature_TimeStop",
    trinketEarly = "Interface\\Icons\\INV_Misc_PocketWatch_02",
    trinketMount = "Interface\\Icons\\Ability_Mount_RidingHorse",
    trinketNames = "Interface\\Icons\\INV_Misc_Note_02",
    trinketColumn = "Interface\\Icons\\INV_Misc_Gear_02",
    trinketReady = "Interface\\Icons\\Spell_ChargePositive",
    trinketGap = "Interface\\Icons\\INV_Misc_Spyglass_01",
    trinketOpen = "Interface\\Icons\\INV_Misc_Eye_01",
    trinketKey = "Interface\\Icons\\INV_Misc_Key_04",
    soundNext = "Interface\\Icons\\Ability_Hunter_MasterMarksman",
    soundCard = "Interface\\Icons\\INV_Misc_Horn_01",
    soundMiss = "Interface\\Icons\\Ability_Kick",
    soundTank = "Interface\\Icons\\Ability_Warrior_ShieldWall",
    cardWeave = "Interface\\Icons\\Ability_MeleeDamage",
    soundThreat = "Interface\\Icons\\Ability_Physical_Taunt",
    unlock = "Interface\\Icons\\INV_Misc_Gear_01",
}

-- Every frame on the screen starts hidden (show_<key>); its switch is in the hub's Unlock mode,
-- and in our own window only while the module stands alone.
ns.DEFAULTS = {
    combatOnly = true,   -- the class block only in a fight
    scale = 100,         -- the size of every frame, in percent; size_<key> is one frame's own share of it
    alpha = 100,         -- how solid the frames are, in percent
    hideGame = false,    -- the game's own swing bars rest while ours show
    countdown = true,    -- the pull countdown in the fight timer's place
    -- the sound of each event, "" for none (Sounds.lua): a proc, a main effect that ended on the target,
    -- a new next step, a card, a missed interrupt or taunt, somebody close to pulling a tank's enemy
    soundProc = "", soundDrop = "", soundNext = "", soundCard = "", soundMiss = "", soundThreat = "", soundTank = "",
    gearProcs = true, potions = true, fearWard = true, -- what the item frame shows
    totemBuff = 0,       -- the effect of Windfury Totem as this client has it, 0 until it was seen (Totem.lua)
    rangeNoPvp = false,  -- no "out of reach" against players
    markExecute = false, markReady = false, markLoose = false, markThreat = false, -- marks at the nameplates
    -- the cards: which kinds, how long, where, and whether the combat log tells them (Log.lua)
    cardSeals = true, cardAllSeals = false, cardWind = true, cardExtra = true, cardSpells = true, cardWeave = true, cardMiss = true,
    cardTime = 2, cardPlate = true, cardLog = false,
    -- trinkets: a slot that changes by itself, 30 seconds early, the riding trinket and its slot, the look
    autoTrinket13 = false, autoTrinket14 = false, trinketEarly = true, trinketMount = false, trinketMountSlot = 14,
    trinketNames = false, trinketColumn = false, trinketReady = false, trinketGap = 6, trinketOpen = "click",
    -- what the class rules ask the player (ns.CHOICES in Kit.lua)
    sealCopies = 3, wrathNeed = 4, furyFirst = "ww", fireFill = false, weaveWindow = 0.5,
}
-- A number setting stays inside these bounds.
ns.RANGE = { scale = { 70, 160 }, alpha = { 30, 100 }, sealCopies = { 1, 3 }, wrathNeed = { 1, 4 }, weaveWindow = { 0.1, 1.5 },
    cardTime = { 1, 5 }, totemBuff = { 0, 1e9 }, trinketGap = { 0, 20 } }
ns.SIZE_MIN, ns.SIZE_MAX = 50, 200

ns.FRAMES, ns.frameOf = {}, {}
-- A frame on the screen. o: key, at = { point, relPoint, x, y } (its default place), size = { w, h },
-- there() (this character has it: class, tree, a spell), view(sample) (what it shows now, nil for
-- nothing; sample is the Unlock mode), build(f), paint(f, view), and optional: step (seconds
-- between two paints while it shows), quiet (its children are drawn by the game, so in a fight it
-- goes away by its alpha, never by Hide), secure (its buttons are secure: it changes out of a fight only).
function ns.Frame(o)
    ns.FRAMES[#ns.FRAMES + 1], ns.frameOf[o.key] = o, o
    ns.DEFAULTS["show_" .. o.key] = false
    ns.DEFAULTS["size_" .. o.key] = 100
    ns.RANGE["size_" .. o.key] = { ns.SIZE_MIN, ns.SIZE_MAX }
end

function ns.Now() return GetTime and GetTime() or time() end
function ns.Num(v) if not secret(v) and type(v) == "number" and v == v then return v end end
function ns.Str(v) if not secret(v) and type(v) == "string" and v ~= "" then return v end end
function ns.InCombat() return G.InCombat() end

-- Who plays ---------------------------------------------------------------------------------------

function ns.Class()
    if not ns.class then
        local _, class = UnitClass("player")
        ns.class = ns.Str(class)
    end
    return ns.class
end

-- The talent tab with the most points, 1 to 3; nil below level 10.
function ns.Tree()
    if ns.tree == nil then ns.tree = G.MainTalentTab() or false end
    return ns.tree or nil
end

function ns.SpellNameOf(id)
    return ns.Str(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
end
function ns.SpellIconOf(id)
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    if not secret(icon) then return icon end
end

-- The rank of a spell the character has, from its rank 1 id: WoW Forever keeps the ranks apart,
-- and asking by the name gives the known one. nil when the spell is not known.
local known = {}
function ns.KnownSpell(id)
    if known[id] == nil then
        local found = false
        if G.KnowsSpell(id) then found = id end
        local name = ns.SpellNameOf(id)
        local info = name and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
        local rank = type(info) == "table" and ns.Num(info.spellID)
        if rank and G.KnowsSpell(rank) then found = rank end
        known[id] = found
    end
    return known[id] or nil
end
function ns.Knows(id) return ns.KnownSpell(id) ~= nil end

-- A talent, a level or a new spell: who plays is asked again.
function ns.Learned()
    known, ns.tree = {}, nil
    ns.Rules.Game.Forget()
    if ns.Relay then ns.Relay() end
    if ns.Refresh then ns.Refresh() end
end

-- Settings ----------------------------------------------------------------------------------------

function ns.SetPref(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if ns.Relay then ns.Relay() end
    if ns.Refresh then ns.Refresh() end
end

function ns.Shown(key) return ns.db ~= nil and ns.db["show_" .. key] == true end

function ns.Reset()
    if not ns.db then return end
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.db.at, ns.db.off, ns.db.boss = {}, {}, {}
    ns.OffChanged()
    if ns.PlaceFrames then ns.PlaceFrames() end
    if ns.Relay then ns.Relay() end
    if ns.Refresh then ns.Refresh() end
end

function ns.Pause(on)
    ns.paused = on and true or false
    for _, fn in ipairs(ns.onPause) do fn(ns.paused) end
    if ns.Relay then ns.Relay() end
end

function ns.Move(on)
    ns.moving = on and true or false
    if ns.Relay then ns.Relay() end
end

-- What a save may hold besides the settings: the frames' places.
local ANCHOR = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
                 BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local function point(p)
    return type(p) == "table" and ANCHOR[p[1] or 0] and ANCHOR[p[2] or 0]
        and ns.Num(p[3]) and ns.Num(p[4]) and true or false
end
function ns.Mend(db)
    ns.Skin.SavedTables(db, "at", "cvars", "off", "boss", "logBack")
    ns.Skin.FillDefaults(db, ns.DEFAULTS)
    for k, v in pairs(ns.DEFAULTS) do if type(db[k]) ~= type(v) then db[k] = v end end
    for k, r in pairs(ns.RANGE) do db[k] = math.max(r[1], math.min(r[2], db[k])) end
    if db.furyFirst ~= "bt" then db.furyFirst = "ww" end
    if type(db.off) ~= "table" then db.off = {} end
    if type(db.boss) ~= "table" then db.boss = {} end
    for k, v in pairs(db.boss) do if type(k) ~= "string" or type(v) ~= "boolean" then db.boss[k] = nil end end
    if db.trinketMountSlot ~= 13 then db.trinketMountSlot = 14 end
    if db.trinketOpen ~= "hover" and db.trinketOpen ~= "shift" then db.trinketOpen = "click" end
    ns.MendSounds(db)
    for k, v in pairs(db.off) do if type(k) ~= "string" or v ~= true then db.off[k] = nil end end
    if type(db.at) ~= "table" then db.at = {} end
    if type(db.cvars) ~= "table" then db.cvars = {} end
    for k, p in pairs(db.at) do if not point(p) then db.at[k] = nil end end
end

-- Events ------------------------------------------------------------------------------------------
-- A rule file asks for an event with ns.On(event, fn); a paused module hears nothing but what
-- `always` asks for (a window that closes, the end of a fight).

local heard = {}
ns.onPause, ns.onStart, ns.onRelay = {}, {}, {} -- what runs at a pause, at the start, after a setting changed
function ns.On(event, fn, always)
    heard[event] = heard[event] or {}
    table.insert(heard[event], { fn = fn, always = always })
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if (...) ~= ADDON then return end
        if type(GulliCombatDB) ~= "table" then GulliCombatDB = {} end
        if type(GulliCombatCharDB) ~= "table" then GulliCombatCharDB = {} end
        ns.db, ns.cdb = GulliCombatDB, GulliCombatCharDB
        ns.Mend(ns.db)
        if not ns.Str(ns.cdb.weaponKey) then ns.cdb.weaponKey = nil end
        if type(ns.cdb.weapons) ~= "table" then ns.cdb.weapons = nil end
        for _, fn in ipairs(ns.onStart) do fn() end
        for e in pairs(heard) do
            if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
                pcall(self.RegisterEvent, self, e)
            end
        end
        return
    end
    for _, h in ipairs(heard[event] or {}) do
        if h.always or not ns.paused then h.fn(...) end
    end
end)

-- "In a fight" as the events tell it: at PLAYER_REGEN_DISABLED the lockdown is not there yet.
function ns.Fighting() return ns.fighting == true end
ns.On("PLAYER_REGEN_DISABLED", function() ns.fighting = true end, true)
ns.On("PLAYER_REGEN_ENABLED", function() ns.fighting = false end, true)
ns.On("PLAYER_ENTERING_WORLD", function()
    ns.fighting = ns.InCombat()
end, true)

ns.On("PLAYER_ENTERING_WORLD", function() ns.Learned() end, true)
for _, e in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "SPELLS_CHANGED",
                     "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
    -- these come in bursts, also at login
    ns.On(e, function()
        if ns.learnSoon then return end
        ns.learnSoon = true
        -- also in a fight: after a /reload in one the talents may come late, and what a fight
        -- forbids waits by itself
        C_Timer.After(0.5, function()
            ns.learnSoon = nil
            ns.Learned()
        end)
    end, true)
end
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "UNIT_ENTERED_VEHICLE" }) do
    -- a module paused in a fight hides its secure frames at the end of it
    ns.On(e, function() ns.RefreshFrames() end, e == "PLAYER_REGEN_ENABLED")
end

function ns.Slash(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "unlock" and GulliToolkit and GulliToolkit.Unlock then return GulliToolkit.Unlock() end
    ns.Toggle()
end
SLASH_GULLICOMBAT1 = "/gcb"
SLASH_GULLICOMBAT2 = "/gullicombat"
SlashCmdList.GULLICOMBAT = function(msg) ns.Slash(msg) end

function GulliCombat_Toggle() ns.Toggle() end

-- The hub's list of frames: every frame this character has. One table for good, filled again when
-- the talents change (ns.Relay), since the hub keeps what Register gave it.
ns.hubFrames = {}
function ns.FillHubFrames()
    local n = 0
    for _, o in ipairs(ns.FRAMES) do
        if o.there() then
            n = n + 1
            ns.hubFrames[n] = { key = o.key, icon = ns.OPT_ICON[o.key], label = ns.Text("FR_" .. o.key:upper()),
                get = function() return ns.Shown(o.key) end,
                set = function(v) ns.SetPref("show_" .. o.key, v and true or false) end,
                frame = function() return ns.FrameOf and ns.FrameOf(o.key) end }
        end
    end
    for i = n + 1, #ns.hubFrames do ns.hubFrames[i] = nil end
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    local function option(key)
        return { label = L["OPT_" .. key:upper()], tip = L["OPT_" .. key:upper() .. "_TIP"], icon = ns.OPT_ICON[key],
            get = function() return ns.db ~= nil and ns.db[key] == true end,
            set = function(v) ns.SetPref(key, v and true or false) end }
    end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliCombatDB", keys = ns.DEFAULTS, also = { "off", "boss" } } } end,
        key = "Combat",
        icon = "Interface\\AddOns\\Gulli-Combat\\icon",
        slash = "/gcb",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        pause = function(on) ns.Pause(on) end,
        reset = function() ns.Reset() end,
        move = function(on) ns.Move(on) end,
        frames = ns.hubFrames,
        options = { option("combatOnly"), option("countdown"), option("hideGame"), option("markExecute"), option("cardLog") },
    })
end
