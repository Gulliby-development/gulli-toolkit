-- Cards: what one of your hits did, for a moment beside the target. Each kind has its switch:
--   cardSeals    the seal hits of a paladin's swing, released copies together
--   cardWind     Windfury's strikes
--   cardExtra    an extra attack (Hand of Justice, sword talents, Reckoning, ...)
--   cardSpells   a big hit of your class (ns.CARD_SPELLS), and the damage of a trinket you used
--   cardWeave    a hunter's step into melee: how late the next Auto Shot came after it
--   cardMiss     an interrupt or a taunt that missed, an interrupt that stopped the cast or came too late
-- Which hit was yours comes from the game's combat log by the colour of its lines (Log.lua). Without it
-- only what is sure shows: alone, the hits on the target in the moment of your swing, and in a group the
-- signs without an amount. Amounts are hidden in a fight: they go to the text unread.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local R = ns.Rules
local G = ns.Game

local C = { MAX = 4, ICON = 32, HOLY = 2, SWING = 0.12, WAIT = 0.25, WIND = 0.45, EXTRA = 0.6, SPELL = 0.4, TRIP = 6, LATE = 1.5, FONT = "Interface\\AddOns\\Gulli-Combat\\Art\\Amount.ttf" }
ns.Cards = C
C.WIND_IDS = { [439440] = true, [8516] = true, [10608] = true, [10610] = true, [10612] = true, [16361] = true }
-- class -> spells whose hit gets a card. instant: only without a cast time (a bolt at five stacks).
ns.CARD_SPELLS = {
    SHAMAN = { lightningBolt = "instant" }, HUNTER = { raptorStrike = true }, ROGUE = { deathMark = "late" },
    PALADIN = { hammerOfWrath = true }, WARRIOR = { execute = true }, PRIEST = { shadowWordDeath = true },
}
local TAUNTS = { "taunt", "growl", "mockingBlow", "challengingShout", "challengingRoar" }

-- The frame: up to four cards over each other, the newest at the bottom -------------------------------

local cards = {} -- { icon, title, hits = { texts of the game }, word, tone, ends }
C.cards = cards

-- A card stands until it fades; the same kind within a moment joins it.
function C.Show(x)
    if ns.paused or not (ns.Shown("cards") or ns.moving) then return nil end
    x.hits = x.hits or {}
    x.ends = ns.Now() + ns.db.cardTime
    table.insert(cards, x)
    if #cards > C.MAX then table.remove(cards, 1) end
    ns.RefreshFrame("cards")
    return x
end
local function touch(x) x.ends = ns.Now() + ns.db.cardTime; ns.RefreshFrame("cards") end

local function plateSide(f)
    local plate = ns.db.cardPlate and not ns.moving and ns.Dots.PlateOf("target") or nil
    if plate == f.plate then return end
    f.plate = plate
    if not plate then return ns.PlaceFrames() end
    pcall(function()
        f:ClearAllPoints()
        f:SetPoint("LEFT", plate, "RIGHT", 10, 0)
    end)
end

ns.Frame{ key = "cards", at = { "CENTER", "CENTER", 240, 60 }, size = { 220, C.MAX * (C.ICON + 4) }, step = 0.1,
    there = function() return true end,
    view = function(sample)
        if sample then return { list = { { icon = ns.SpellIconOf(20424), title = L.CARD_SEALS, word = "3 x 412", hits = {} } } } end
        local now = ns.Now()
        for i = #cards, 1, -1 do if cards[i].ends <= now then table.remove(cards, i) end end
        if #cards == 0 then return nil end
        return { list = cards, now = now }
    end,
    relay = function(f) if f then f.plate = nil end end, -- it goes back to its own place, so the plate is looked for again
    build = function(f)
        f.rows = {}
        for i = 1, C.MAX do
            local r = CreateFrame("Frame", nil, f)
            r:SetSize(220, C.ICON)
            r:SetPoint("BOTTOMLEFT", 0, (i - 1) * (C.ICON + 4))
            r.pic = CreateFrame("Frame", nil, r)
            S.HudIcon(r.pic, C.ICON)
            r.pic:SetPoint("LEFT")
            r.title = S.Text(r, 12, S.TEXT, "OUTLINE")
            r.title:SetPoint("TOPLEFT", r.pic, "TOPRIGHT", 6, 0)
            r.word = S.Text(r, 18, S.GOLD, "OUTLINE")
            r.word:SetPoint("BOTTOMLEFT", r.pic, "BOTTOMRIGHT", 6, -2)
            -- an amount each: a whole line of the log in the font that shows its number alone
            r.hits = {}
            for k = 1, 4 do
                local t = r:CreateFontString(nil, "OVERLAY")
                t:SetFont(C.FONT, 18, "OUTLINE")
                t:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
                t:SetWordWrap(false)
                t:SetPoint("LEFT", k == 1 and r.word or r.hits[k - 1], "RIGHT", k == 1 and 0 or 8, 0)
                r.hits[k] = t
            end
            f.rows[i] = r
        end
    end,
    paint = function(f, v)
        plateSide(f)
        for i, r in ipairs(f.rows) do
            local x = v.list[#v.list - i + 1]
            r:SetShown(x ~= nil)
            if x then
                r.pic:SetIcon(x.icon)
                r.title:SetText(x.title)
                local c = x.tone or S.GOLD
                r.word:SetText(x.word or "")
                r.word:SetTextColor(c[1], c[2], c[3], 1)
                for k, t in ipairs(r.hits) do
                    local hit = x.hits[k]
                    if hit == nil or not pcall(t.SetText, t, hit) then t:SetText("") end
                end
                r:SetAlpha(v.now and math.min(1, (x.ends - v.now) / 0.4) or 1)
            end
        end
    end }

-- What happened ----------------------------------------------------------------------------------------

local swing, wind, extra, spell, seals, weave
function C.Clear() swing, wind, extra, spell, seals, weave = nil, nil, nil, nil, nil, nil end
local function want(key) return ns.db[key] and ns.Shown("cards") and not ns.paused end
local function logged() return ns.Log.State() == "ready" end
-- Nobody else can have hit the target: alone and without a pet.
local function alone() return not (IsInGroup and IsInGroup()) and not (UnitExists and G.Plain(UnitExists("pet")) == true) end

local function sealCard(s)
    if #s.hits == 0 or (#s.hits < 2 and not ns.db.cardAllSeals) then return end
    local key = R.Seal.Now(ns.Now())
    C.Show{ icon = key and ns.KeyIcon(key) or ns.SpellIconOf(20424), hits = s.hits,
        title = #s.hits > 1 and L.CARD_SEALS .. " x" .. #s.hits or L.CARD_SEALS }
    ns.PlayEvent("soundCard")
end
ns.On("PLAYER_SWING", function(_, kind)
    kind = ns.Num(kind)
    if kind ~= 0 and kind ~= 1 then return end
    swing = { at = ns.Now(), kind = kind }
    if ns.Class() == "PALADIN" and want("cardSeals") then
        local s = { at = ns.Now(), hits = {} }
        seals = s
        C_Timer.After(C.WAIT, function() if seals == s then seals = nil end; sealCard(s) end)
    end
end)

local function windfury()
    if not want("cardWind") then return end
    local now = ns.Now()
    if wind and now - wind.at < C.EXTRA then return end
    wind = { at = now, card = C.Show{ icon = ns.SpellIconOf(8232), title = L.CARD_WIND } }
    ns.PlayEvent("soundCard")
end
ns.On("SPELL_UPDATE_COOLDOWN", function(id) if C.WIND_IDS[ns.Num(id) or 0] then windfury() end end)

local function extraAttack()
    local now = ns.Now()
    if not want("cardExtra") or wind and now - wind.at < C.EXTRA or extra and now - extra.at < 0.1 then return end
    extra = { at = now, card = C.Show{ icon = ns.SpellIconOf(16459), title = L.CARD_EXTRA } }
    ns.PlayEvent("soundCard")
end
ns.On("COMBAT_TEXT_UPDATE", function(kind) if ns.Str(kind) == "EXTRA_ATTACKS" then extraAttack() end end)

-- Interrupts and taunts.
local kick
local function casting()
    for _, fn in ipairs({ UnitCastingInfo or false, UnitChannelInfo or false }) do
        if fn then
            local ok, name = pcall(fn, "target")
            if not ok then return nil end
            if G.Secret(name) or name ~= nil then return true end
        end
    end
    return false
end
local WORD = { stopped = "KICK_STOPPED", missed = "KICK_MISSED", late = "KICK_LATE" }
local function answer(what)
    if not what or not kick then return end
    if want("cardMiss") then
        C.Show{ icon = ns.KeyIcon(kick), title = ns.KeyName(kick) or "", word = L[WORD[what]], tone = what == "stopped" and S.GOOD or S.BAD }
    end
    if what == "missed" then ns.PlayEvent("soundMiss") end
    kick = nil
end
local function taunted(keys)
    for _, key in ipairs(keys) do for _, t in ipairs(TAUNTS) do if key == t then return key end end end
end
local taunt
ns.On("UNIT_SPELLCAST_START", function(unit, _, id) if unit == "player" then C.cast = ns.Num(id) end end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
    id = ns.Num(id)
    if unit ~= "player" or not id or not (ns.Shown("cards") or ns.db.soundMiss ~= "") then return end
    if C.WIND_IDS[id] then return windfury() end
    local now, name = ns.Now(), ns.SpellNameOf(id)
    local keys = R.KeysFor(id, name) or {}
    local key = R.Interrupt.Cast(id, now, casting(), name)
    if key then
        kick, C.kickAt = key, now
        C_Timer.After(R.Interrupt.WAIT + 0.05, function() answer(R.Interrupt.Tick(ns.Now())) end)
    end
    local t = taunted(keys)
    if t then taunt = { key = t, at = now } end
    local list = ns.CARD_SPELLS[ns.Class() or ""] or {}
    for _, k in ipairs(keys) do
        local how = list[k]
        if how and want("cardSpells") and not (how == "instant" and C.cast == id) then
            -- a mark bursts when it ends, six seconds later
            spell = { key = k, at = how == "late" and now + 6 or now, wait = C.SPELL }
        end
    end
    for _, slot in ipairs(ns.Gear.SLOTS) do
        local item = ns.Gear.Worn(slot)
        local use = item and R.TRINKET_USE[item]
        if use and use.b == id and want("cardSpells") then
            spell = { at = now, wait = C.SPELL, icon = C_Item.GetItemIconByID(item), title = ns.Trinkets.Name(item) }
        end
    end
    if ns.Class() == "HUNTER" and want("cardWeave") then
        for _, k in ipairs(keys) do
            local left = k == "raptorStrike" and R.Swings.Left(R.Swings.RANGED, now)
            if left then weave = now + left end
        end
    end
    C.cast = nil
end)
ns.On("PLAYER_SWING", function(_, kind)
    if ns.Num(kind) ~= R.Swings.RANGED or not weave then return end
    local late = ns.Now() - weave
    weave = nil
    -- longer than that it was no step into melee and back
    if late > C.TRIP or not want("cardWeave") then return end
    C.Show{ icon = ns.KeyIcon("raptorStrike"), title = ns.Text("OPT_CARDWEAVE"), word = ("+%.1f"):format(math.max(0, late)),
        tone = late <= C.LATE and S.GOOD or S.WARN }
end)
ns.On("UNIT_SPELLCAST_INTERRUPTED", function(unit) if unit == "target" then answer(R.Interrupt.Cut(ns.Now())) end end)
ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) if unit == "target" then answer(R.Interrupt.Cut(ns.Now())) end end)
local function missed(kind)
    local now = ns.Now()
    if taunt and now - taunt.at <= R.Interrupt.WAIT and R.Interrupt.MISS[kind] then
        if want("cardMiss") then C.Show{ icon = ns.KeyIcon(taunt.key), title = ns.KeyName(taunt.key) or "", word = L.KICK_MISSED, tone = S.BAD } end
        ns.PlayEvent("soundMiss")
        taunt = nil
        return
    end
    answer(R.Interrupt.Miss(kind, now))
end

local function spellCard(hit)
    C.Show{ icon = spell.icon or ns.KeyIcon(spell.key), title = spell.title or ns.KeyName(spell.key) or "", hits = { hit } }
    ns.PlayEvent("soundCard")
    spell = nil
end
-- A line of your own in the combat log. text may be hidden: it is only handed on.
function C.Line(text, kind)
    local now = ns.Now()
    if kind == "SPELL_EXTRA_ATTACKS" then return extraAttack() end
    local miss = kind:match("^SPELL_MISSED_(%u+)$")
    if miss then return missed(miss) end
    if kind ~= "SWING_DAMAGE" and kind ~= "SPELL_DAMAGE" then return end
    for _, x in ipairs({ wind or false, kind == "SWING_DAMAGE" and extra or false }) do
        if x and x.card and now - x.at <= C.WIND and #x.card.hits < 4 then
            table.insert(x.card.hits, text)
            return touch(x.card)
        end
    end
    if kind ~= "SPELL_DAMAGE" then return end
    if spell and now >= spell.at - 0.3 and now - spell.at <= spell.wait then return spellCard(text) end
    if seals and now - seals.at <= C.SWING then table.insert(seals.hits, text) end
end
ns.On("UNIT_COMBAT", function(unit, what, _, amount, school)
    if unit ~= "target" then return end
    what, school = ns.Str(what), ns.Num(school)
    if logged() then return end -- the log tells it better
    -- anybody's hit or miss, so it is yours only while nobody else is there; a swing's answer comes later
    if not alone() then return end
    if what and R.Interrupt.MISS[what] then
        local at = math.max(C.kickAt or 0, taunt and taunt.at or 0)
        if ns.Now() - at <= C.WAIT then missed(what) end
        return
    end
    if what ~= "WOUND" then return end
    local now = ns.Now()
    if spell and school ~= 1 and now >= spell.at - 0.3 and now - spell.at <= spell.wait then return spellCard(C.Number(amount)) end
    if seals and school == C.HOLY and now - seals.at <= C.SWING then table.insert(seals.hits, C.Number(amount)) end
end)
-- An amount as a text the widget may show, hidden or not.
function C.Number(v)
    if G.Secret(v) then return v end -- never asked anything, not even whether it is there
    v = ns.Num(v)
    return v and ("%d"):format(v) or ""
end

-- The log's lines are many, so they are heard only while a card needs them.
local ear
ns.onRelay[#ns.onRelay + 1] = function()
    local on = (ns.Shown("cards") or ns.db.soundMiss ~= "") and not ns.paused and ns.db.cardLog
    if on and not ear then
        ear = CreateFrame("Frame")
        ear:SetScript("OnEvent", function(_, _, text, r, g, b)
            local kind = ns.Log.Kind(r, g, b)
            if kind and logged() then C.Line(text, kind) end
        end)
    end
    if ear then
        if on and (not C_EventUtils or C_EventUtils.IsEventValid("COMBAT_LOG_MESSAGE")) then pcall(ear.RegisterEvent, ear, "COMBAT_LOG_MESSAGE")
        else ear:UnregisterAllEvents() end
    end
end
ns.On("PLAYER_REGEN_ENABLED", C.Clear, true)
