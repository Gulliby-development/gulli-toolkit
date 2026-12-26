local addonName, ns = ...
local B = ns.Buffs

-- The rules: who is in the group, what each one is missing, and in which order to buff.
-- Nothing here casts; UI.lua puts the plan on the secure buttons.

ns.DEFAULTS = {
    who = "target",      -- off | group | target (the group and a friendly player you target)
    show = "never",      -- missing | always | never (frames on the screen start hidden)
    combat = true,       -- keep buffing in combat from the list made before it
    low = 60,            -- seconds left at which a buff counts as running low (0: only when gone)
    groupMin = 3,        -- party members missing a buff before the group spell is used (0: never)
    thorns = "tanks",    -- self | tanks | all
    pets = true,         -- buff hunter and warlock pets too
    mana = 0,            -- below this share of mana (percent) only buff yourself (0: off)
    where = "always",    -- always | norest (not in cities and inns) | instance
    readyCheck = true,   -- on a ready check: show the bar and play a sound
    marks = true,        -- a small icon on the game's party and raid frames
    labels = true,       -- the caption beside the big button (spell and on whom); off: icons only
    focus = true,        -- the unit under the mouse, then the target, come first
    raidGroups = "all",  -- the raid groups you buff, see ns.RAID_GROUPS
    perSize = false,     -- "Buff again when" and "Group spells" kept per group size
    fadeAlert = true,    -- in a fight: a notice when one of your own buffs falls off
    thank = false,       -- a passer-by outside the group who buffs you gets one buff back
}
for k, v in pairs(B.CHOICE_DEFAULT) do ns.DEFAULTS[k] = v end
ns.WHO = { "group", "target", "off" }
ns.SHOW = { "missing", "always", "never" }
ns.SHOW_PICK = { "missing", "always" } -- the window's choice; "never" is the hub's switch
ns.LOW = { 0, 60, 180, 300 }
ns.GROUP_MIN = { 2, 3, 4, 5, 0 }
ns.THORNS = { "self", "tanks", "all" }
ns.MANA = { 0, 20, 30, 40, 50 }
ns.WHERE = { "always", "norest", "instance" }
ns.SIZES = { "solo", "party", "raid" }
-- Raid groups to buff, as "first-last".
ns.RAID_GROUPS = { "all", "1-2", "3-4", "5-6", "7-8", "1-4", "5-8" }
ns.SKIP_SECONDS = 20
ns.THANK_SECONDS = 120   -- how long a passer-by who buffed you waits for a buff back

local db

function ns.DB()
    if not db then
        if type(GulliGroupBuffsCharDB) ~= "table" then GulliGroupBuffsCharDB = {} end
        db = GulliGroupBuffsCharDB
        ns.Skin.FillDefaults(db, ns.DEFAULTS)
        if type(db.showWas) ~= "string" then db.showWas = nil end
        -- Frames on the screen start hidden: older saves hide the bar once and keep their
        -- choice for the hub's switch. The hub's Unlock mode places it, so no lock of its own.
        if not db.hudHidden then
            db.showWas = db.show ~= "never" and db.show or nil
            db.show, db.hudHidden = "never", true
        end
        db.locked, db.hud = nil, nil
        -- The owner wants a targeted friendly player offered by default: move the old default once.
        if not db.whoTarget then
            db.whoTarget = true
            if db.who == "group" then db.who = "target" end
        end
        ns.Mend(db)
    end
    return db
end

-- The saved tables as the rest reads them: a broken value is dropped, so its default counts.
function ns.Mend(d)
    local function only(t, kind)
        if type(t) ~= "table" then return {} end
        for k, v in pairs(t) do if type(k) ~= "string" or type(v) ~= kind then t[k] = nil end end
        return t
    end
    -- A setting of another kind than its default.
    for k, v in pairs(ns.DEFAULTS) do if type(d[k]) ~= type(v) then d[k] = v end end
    d.watch, d.bless = only(d.watch, "boolean"), only(d.bless, "string")
    if type(d.size) ~= "table" then d.size = {} end
    for _, k in ipairs(ns.SIZES) do d.size[k] = only(d.size[k], "number") end
    if type(d.key) ~= "string" then d.key = nil end
    local p = d.point
    if type(p) ~= "table" or type(p[1]) ~= "string" or type(p[2]) ~= "number" or type(p[3]) ~= "number"
        or (p[4] ~= nil and type(p[4]) ~= "string") then
        d.point = nil
    end
end

-- The group size now: solo, party or raid.
function ns.Size()
    if IsInRaid and IsInRaid() then return "raid" end
    if GetNumSubgroupMembers and GetNumSubgroupMembers() > 0 then return "party" end
    return "solo"
end

-- A setting that can differ by group size ("low", "groupMin"), when perSize is on.
function ns.Setting(key, size)
    local d = ns.DB()
    if d.perSize then
        local v = d.size[size or ns.Size()][key]
        if v ~= nil then return v end
    end
    return d[key]
end

---- Game wrappers: the C_ call first, the old global as a fallback --------------

local function spellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        return info and info.name
    end
    return GetSpellInfo and (GetSpellInfo(id))
end
ns.SpellName = spellName

local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id)
end
ns.SpellIcon = spellIcon

-- A spell the client calls passive (WoW Forever's Omen of Clarity) works by itself: nothing to cast.
local function passive(id)
    if not (C_Spell and C_Spell.IsSpellPassive) then return false end
    local ok, yes = pcall(C_Spell.IsSpellPassive, id)
    return ok and not ns.Game.Secret(yes) and yes == true
end

local function knownId(id)
    return ns.Game.KnowsSpell(id) == true and not passive(id)
end

-- Known by its id, or another rank of it known by name: WoW Forever keeps the ranks apart, so
-- a warrior who learned Battle Shout rank 2 no longer knows rank 1's id (as Simple Macros).
local function known(id)
    if knownId(id) then return true end
    local name = id and spellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        local other = ok and type(info) == "table" and info.spellID
        if other and other ~= id and knownId(other) then return true end
    end
    return false
end
ns.Known = known

-- The highest rank you know of a spell (rank 1 id, then its higher ranks), nil when none.
local function bestKnown(id, ranks)
    local best = id and known(id) and id or nil
    for _, r in ipairs(ranks or {}) do if knownId(r) then best = r end end
    return best
end
ns.BestKnown = bestKnown

-- Usable now, or only short of mana (worth waiting for). False without the reagent.
-- A game answer, or nil when it is a secret value (the game hides it in some places).
local val = ns.Game.Plain

-- Calls a game function; nil when it fails or answers with a secret value.
local function ask(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return val(a), val(b)
end

ns.Ask = ask

local function usable(name)
    local ok, noMana
    if C_Spell and C_Spell.IsSpellUsable then ok, noMana = ask(C_Spell.IsSpellUsable, name)
    elseif IsUsableSpell then ok, noMana = ask(IsUsableSpell, name)
    else return true end
    return (ok or noMana) and true or false
end

-- False only when the game says the unit is out of range; nil (cannot tell) counts as in range.
local function inRange(name, unit)
    if unit == "player" then return true end
    local r
    if C_Spell and C_Spell.IsSpellInRange then r = ask(C_Spell.IsSpellInRange, name, unit)
    elseif IsSpellInRange then r = ask(IsSpellInRange, name, unit) end
    return not (r == false or r == 0)
end

local function now() return GetTime and GetTime() or 0 end

local secret = ns.Game.Secret

-- The unit's buffs as name -> seconds left (math.huge: no end), and how many of them the
-- game hides (secret values). One hidden aura must not hide the rest.
-- Aura list -> name -> "mine" or "other", for the buffs whose caster the game told.
local sourceOf = setmetatable({}, { __mode = "k" })

-- "mine", "other" or nil (the game did not say) for one aura's caster.
local function caster(mine, src)
    if mine ~= nil and not secret(mine) then return mine and "mine" or "other" end
    if src ~= nil and not secret(src) then
        local ok, me = pcall(UnitIsUnit, src, "player")
        if ok and not secret(me) then return me and "mine" or "other" end
    end
end

local function readAuras(unit)
    local out, hidden, t = {}, 0, now()
    local from = {}
    sourceOf[out] = from
    for i = 1, 40 do
        local name, expires, refused, who
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            -- A secret aura raises an error for a tainted addon in a fight: it counts as hidden.
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if ok and not a then break end
            if ok then
                name, expires = a.name, a.expirationTime
                who = caster(a.isFromPlayerOrPlayerPet, a.sourceUnit)
            else refused = true end
        elseif UnitBuff then
            local n, _, _, _, _, e, src = UnitBuff(unit, i)
            if not n then break end
            name, expires = n, e
            who = caster(nil, src)
        else
            break
        end
        if refused or secret(name) then
            hidden = hidden + 1
        elseif name then
            local left = (secret(expires) or not expires or expires == 0) and math.huge or (expires - t)
            if not out[name] or out[name] < left then out[name] = left end
            if who and from[name] ~= "mine" then from[name] = who end
        end
    end
    return out, hidden
end

-- Who cast this buff on the unit: "mine", "other", or nil when the game did not say.
function ns.CasterOf(auras, name)
    local from = sourceOf[auras]
    return from and from[name]
end

-- Asks the game for one buff by name: true and seconds left when the unit has it.
local function byName(unit, name)
    local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL")
    if not ok then return nil end
    if not a then return false end
    local e = a.expirationTime
    if secret(e) or not e or e == 0 then return true, math.huge end
    return true, e - now()
end

-- Does the game hide auras now? C_Secrets says so (a boss fight, also the moment of the pull,
-- before the lockdown); a client without the call is taken as hiding them in every fight.
-- While it hides them the game can leave buffs out of the list without a sign.
function ns.AurasHidden()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
        if ok and secret(v) then return true end
        if ok and v ~= nil then return v and true or false end
    end
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

-- The unit's buffs, as readAuras. When the game hides some of them, each of `names` that
-- did not show is asked for by name; nil when the game cannot tell (the unit is left alone).
function ns.Auras(unit, names)
    local ok, out, hidden = pcall(readAuras, unit)
    if not ok then return nil end
    local hiding = ns.AurasHidden()
    if hidden == 0 and not hiding then return out end
    -- In a fight the game hides names, so a miss by name proves nothing there either.
    local fighting = hiding or (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    if not (names and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then
        -- Without a way to ask by name, only a list the game showed whole counts.
        if hidden == 0 and next(out) then return out end
        return nil
    end
    -- While the game hides auras, "not found" proves nothing: then only a found buff counts,
    -- and a unit with nothing found is left alone (no false alarm at the pull).
    local found = false
    for _, n in ipairs(names) do
        if out[n] then found = true
        else
            local has, left = byName(unit, n)
            if has == nil then return nil end
            if has then out[n], found = left, true end
        end
    end
    if fighting and not found then return nil end
    return out
end

local function role(unit)
    if UnitGroupRolesAssigned then
        local r = ask(UnitGroupRolesAssigned, unit)
        if r == "TANK" or r == "HEALER" then return r end
    end
    if ask(GetPartyAssignment, "MAINTANK", unit) then return "TANK" end
end
ns.Role = role

---- Units -----------------------------------------------------------------------

-- Is raid group n one of those you buff?
function ns.InRaidGroups(n, value)
    value = value or ns.DB().raidGroups
    if value == "all" or not n then return true end
    local a, b = (value or ""):match("^(%d)%-(%d)$")
    if not a then return true end
    return n >= tonumber(a) and n <= tonumber(b)
end

-- The units to look at, you first: { unit = "raid3", group = 2 } (group: the party number,
-- nil for a target outside the group; pet = true for a pet, right after its owner).
function ns.Units()
    local d = ns.DB()
    local list = {}
    if d.who == "off" then return list end
    local function add(unit, group, petUnit)
        list[#list + 1] = { unit = unit, group = group }
        if d.pets and petUnit and ask(UnitExists, petUnit) then
            list[#list + 1] = { unit = petUnit, group = group, pet = true }
        end
    end
    local inRaid = IsInRaid and IsInRaid()
    if inRaid then
        local mine = 1
        local n = GetNumGroupMembers()
        local rest = {}
        for i = 1, n do
            local unit = "raid" .. i
            local _, _, sub = GetRaidRosterInfo(i)
            sub = val(sub)
            if ask(UnitIsUnit, unit, "player") then mine = sub or 1
            elseif ns.InRaidGroups(sub or 1) then rest[#rest + 1] = { unit = unit, group = sub or 1, i = i } end
        end
        add("player", mine, "pet")
        for _, u in ipairs(rest) do add(u.unit, u.group, "raidpet" .. u.i) end
    else
        add("player", 1, "pet")
        local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
        for i = 1, n do add("party" .. i, 1, "partypet" .. i) end
    end
    if d.who == "target" and ask(UnitExists, "target") and ask(UnitIsPlayer, "target")
        and ask(UnitIsFriend, "player", "target") and not ask(UnitIsUnit, "target", "player")
        and not ask(UnitInParty, "target") and not ask(UnitInRaid, "target") then
        list[#list + 1] = { unit = "target" }
    end
    if d.thank then ns.AddThanked(list) end
    return list
end

---- Return the buff -------------------------------------------------------------

-- Passer-by GUID -> { at = when they buffed you }. Never a member of your party or raid.
local thanked = {}
ns.thanked = thanked

local function stranger(unit)
    return ask(UnitExists, unit) and ask(UnitIsPlayer, unit) and ask(UnitIsFriend, "player", unit)
        and not ask(UnitIsUnit, unit, "player") and not ask(UnitInParty, unit) and not ask(UnitInRaid, unit)
        and true or false
end

-- UNIT_AURA of the player, out of combat: a friendly player outside the group who put a buff
-- on you is noted for one buff back. Only what the game shows plainly (no secret values).
function ns.NoteBuffs(info)
    if not (ns.DB().thank and type(info) == "table" and type(info.addedAuras) == "table") then return end
    for _, a in ipairs(info.addedAuras) do
        local src = type(a) == "table" and val(a.sourceUnit)
        if type(src) == "string" and val(a.isHelpful) ~= false and stranger(src) then
            local g = ask(UnitGUID, src)
            if type(g) == "string" then thanked[g] = { at = now() } end
        end
    end
end

-- A buff of ours landed on them: they are thanked.
function ns.Thanked(guid)
    if guid then thanked[guid] = nil end
end

-- A unit token for this GUID now: target, focus, mouseover, then the name plates.
local TOKENS = { "target", "focus", "mouseover" }
for i = 1, 40 do TOKENS[#TOKENS + 1] = "nameplate" .. i end
function ns.TokenOf(guid)
    for _, unit in ipairs(TOKENS) do
        if ask(UnitGUID, unit) == guid then return unit end
    end
end

-- Adds the passers-by who buffed you and are still near (a unit token) to the units to buff.
function ns.AddThanked(list)
    local t = now()
    for guid, e in pairs(thanked) do
        if t - e.at > ns.THANK_SECONDS then
            thanked[guid] = nil
        else
            local unit = ns.TokenOf(guid)
            if unit and stranger(unit) then
                local dup = false
                for _, u in ipairs(list) do
                    if ask(UnitIsUnit, u.unit, unit) then dup = true; u.thanks = true end
                end
                if not dup then list[#list + 1] = { unit = unit, thanks = true } end
            elseif unit then
                thanked[guid] = nil   -- joined your group or is no friend: not a passer-by any more
            end
        end
    end
end

-- A check the game hides (a secret value) does not count against the unit.
local function alive(unit)
    if not ask(UnitExists, unit) then return false end
    if ask(UnitIsConnected, unit) == false then return false end
    if ask(UnitIsDeadOrGhost, unit) then return false end
    if ask(UnitIsVisible, unit) == false then return false end
    return true
end

---- What to watch ---------------------------------------------------------------

-- The player's buff families with names resolved: { key, name, cast, names = {..}, group, who }.
function ns.Families()
    local d = ns.DB()
    local _, class = UnitClass("player")
    local out = {}
    for _, f in ipairs(B.CLASS[class] or {}) do
        local on = d.watch[f.key]
        if on == nil then on = not f.off end
        if on then
            local fam = { key = f.key, who = f.who, weapon = f.weapon }
            if f.who == "blessing" then
                fam.options = {}
                for _, b in ipairs(B.BLESSINGS) do
                    if known(b.id) then
                        local names = { spellName(b.id) }
                        for _, a in ipairs(b.also) do names[#names + 1] = spellName(a) end
                        local o = { name = spellName(b.id), id = b.id, names = names }
                        local g = bestKnown(b.also[1], b.alsoRanks)
                        if g and spellName(g) then o.group, o.groupId = spellName(g), g end
                        fam.options[b.key] = o
                    end
                end
                if next(fam.options) then out[#out + 1] = fam end
            else
                local id = f.id
                if f.choice then
                    id = nil
                    for _, c in ipairs(B.CHOICES[f.choice]) do
                        if c.key == d[f.choice] or (d[f.choice] == "auto" and known(c.id)) then id = c.id end
                    end
                end
                if id and not known(id) and f.ranks then
                    for _, r in ipairs(f.ranks) do if known(r) then id = r end end
                end
                if id and known(id) and spellName(id) then
                    fam.id, fam.name = id, spellName(id)
                    fam.names = { fam.name }
                    -- The group version counts as this buff whoever gave it, so its name is
                    -- watched even when you cannot cast it; it is cast only when you know it.
                    local gname = f.group and spellName(f.group)
                    if gname and gname ~= fam.name then fam.names[2] = gname end
                    local g = bestKnown(f.group, f.groupRanks)
                    if g and spellName(g) then fam.group, fam.groupId = spellName(g), g end
                    if f.anyOf then
                        for _, c in ipairs(B.CHOICES[f.choice]) do
                            local n = known(c.id) and spellName(c.id)
                            if n and n ~= fam.name then fam.names[#fam.names + 1] = n end
                        end
                    end
                    out[#out + 1] = fam
                end
            end
        end
    end
    return out
end

-- The blessing this unit should get, or nil.
function ns.BlessingFor(unit)
    local d = ns.DB()
    local r = role(unit)
    local key = r and d.bless[r]
    if key == nil and r then key = B.BLESS_DEFAULT[r] end
    if key == "class" or key == nil then
        local _, class = ask(UnitClass, unit)
        if not class then return nil end
        key = d.bless[class]
        if key == nil then key = B.BLESS_DEFAULT[class] end
    end
    if key ~= "off" then return key end
end

local function hasTank(units)
    for _, u in ipairs(units) do
        if role(u.unit) == "TANK" then return true end
    end
    return false
end

-- Does this family go on this unit at all?
local function applies(fam, unit, ctx, pet)
    if pet then
        -- Pets get the buffs for everyone, and the mana ones when they have mana.
        if fam.who == "all" then return true end
        if fam.who == "mana" then return ask(UnitPowerType, unit) == 0 end
        return false
    end
    if fam.who == "self" then return unit == "player" end
    if fam.who == "mana" then
        local _, class = ask(UnitClass, unit)
        return not (class and B.NO_MANA[class])
    end
    if fam.who == "thorns" then
        local t = ctx.db.thorns
        if t == "all" then return true end
        if t == "tanks" and ctx.tank then return role(unit) == "TANK" end
        return unit == "player"
    end
    return true
end

local function present(names, auras, low)
    if not names then return false end
    for _, n in ipairs(names) do
        local left = auras[n]
        if left and left > low then return true end
    end
    return false
end

ns.Present = present

-- Your next blessing for a unit whose chosen one another paladin gave (the game says so),
-- while none of yours is on it: the first of B.BLESS_NEXT you know that is not there.
function ns.NextBlessing(fam, chosen, unit, auras, low)
    local opt = fam.options[chosen]
    local by
    for _, n in ipairs(opt.names) do
        local c = auras[n] and auras[n] > low and ns.CasterOf(auras, n)
        if c == "mine" then return nil end
        if c == "other" then by = true end
    end
    if not by then return nil end
    for _, o in pairs(fam.options) do
        for _, n in ipairs(o.names) do
            if auras[n] and ns.CasterOf(auras, n) == "mine" then return nil end
        end
    end
    local _, class = ask(UnitClass, unit)
    local r = role(unit)
    for _, key in ipairs(B.BLESS_NEXT) do
        if key == "own" then key = class and B.BLESS_DEFAULT[class] end
        local o = key and key ~= chosen and fam.options[key]
        local fits = o and not (key == "wisdom" and class and B.NO_MANA[class])
            and not (key == "might" and B.CASTERS[class or ""])
            and not (key == "sanctuary" and r ~= "TANK")
        if fits and not present(o.names, auras, 0) then return o end
    end
end

local function weaponMissing(low)
    if not GetWeaponEnchantInfo then return false end
    local has, ms = GetWeaponEnchantInfo()
    if secret(has) or secret(ms) then return false end -- not known is not missing
    if not has then return true end
    return (ms or 0) / 1000 <= low
end

---- Camp Benefits and other auras that block a weaker buff ------------------------

-- Forever's camp gives stats in one aura (spell CAMP_SPELL, lines such as "First Aid Kit:
-- Stamina increased by 34."). Since the hotfix of 2026-12-18 a class buff of the same stat
-- always lands and holds the camp's part at 0 until it ends, even a weaker rank, so a buff
-- the camp already covers is not missing: casting it would only lower the stat.
ns.CAMP_SPELL = 1229741
-- Rank 1 id -> the stat it raises (1 Strength .. 5 Spirit) and { spell id, amount, level } per rank.
ns.STAT_BUFFS = {
    [1243] = { stat = 3, ranks = { { 1243, 3, 1 }, { 1244, 8, 12 }, { 1245, 20, 24 }, { 2791, 32, 36 },
                                   { 10937, 43, 48 }, { 10938, 54, 60 } } },       -- Fortitude
    [21562] = { stat = 3, ranks = { { 21562, 43, 48 }, { 21564, 54, 60 } } },   -- Prayer of Fortitude
    [14752] = { stat = 5, ranks = { { 14752, 17, 30 }, { 14818, 23, 40 }, { 14819, 33, 50 },
                                    { 27841, 40, 60 } } },                        -- Divine Spirit
    [27681] = { stat = 5, ranks = { { 27681, 40, 60 } } },                      -- Prayer of Spirit
    [1459] = { stat = 4, ranks = { { 1459, 2, 1 }, { 1460, 7, 14 }, { 1461, 15, 28 }, { 10156, 22, 42 },
                                   { 10157, 31, 56 } } },                         -- Arcane Intellect
    [23028] = { stat = 4, ranks = { { 23028, 31, 56 } } },                      -- Arcane Brilliance
}
local STAT_EN = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
local BLOCK_SECONDS = 600

local function statOf(text)
    local low = ns.Game.Fold(text)
    for i = 1, 5 do
        for _, n in ipairs({ _G["SPELL_STAT" .. i .. "_NAME"], STAT_EN[i] }) do
            if type(n) == "string" and n ~= "" and (text:find(n, 1, true) or low:find(ns.Game.Fold(n), 1, true)) then
                return i
            end
        end
    end
end

-- The unit's camp aura: stat -> amount, and the seconds it has left; nil without one.
function ns.CampStats(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or not a then return nil end
        if not secret(a.spellId) and a.spellId == ns.CAMP_SPELL then
            local e = a.expirationTime
            local left = (e and not secret(e) and e > 0) and (e - now()) or math.huge
            local stats = {}
            local tip = C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID and a.auraInstanceID
                and C_TooltipInfo.GetUnitBuffByAuraInstanceID(unit, a.auraInstanceID)
            for _, line in ipairs(tip and tip.lines or {}) do
                local t = line.leftText
                if type(t) == "string" and not secret(t) then
                    local s, n = statOf(t), nil
                    for d in t:gmatch("%d+") do n = tonumber(d) end
                    if s and n then stats[s] = math.max(stats[s] or 0, n) end
                end
            end
            return stats, left
        end
    end
end

-- What the buff of this rank 1 id gives: the best rank the player knows, else (asking
-- someone else) the best rank for the player's level.
function ns.BuffAmount(id)
    local e = ns.STAT_BUFFS[id]
    if not e then return nil end
    local best
    for _, r in ipairs(e.ranks) do
        if ns.Game.KnowsSpell(r[1]) then best = r[2] end
    end
    if not best then
        local level = UnitLevel and UnitLevel("player") or 60
        for _, r in ipairs(e.ranks) do
            if r[3] <= level then best = r[2] end
        end
    end
    return best, e.stat
end

-- True when the unit already has an equal or stronger effect of this buff's stat.
function ns.Covered(unit, id, low)
    local amount, stat = ns.BuffAmount(id)
    if not amount then return false end
    local stats, left = ns.CampStats(unit)
    return stats ~= nil and (stats[stat] or 0) >= amount and left > (low or 0)
end

-- A buff the game refused on a unit ("A more powerful spell is already active") is left
-- alone while the camp aura lasts, or BLOCK_SECONDS when it is something else.
local bounced = {}
local function bounceKey(unit, spell)
    -- A secret GUID or name cannot key a table: then the unit has no key.
    local g = ask(UnitGUID, unit) or ask(UnitName, unit)
    return g and spell and (tostring(g) .. "|" .. spell)
end

function ns.Bounced(unit, spell)
    local k = unit and bounceKey(unit, spell)
    if not k then return end
    local _, left = ns.CampStats(unit)
    bounced[k] = now() + ((left and left < math.huge) and left or BLOCK_SECONDS)
end

function ns.IsBounced(unit, spell)
    local k = bounceKey(unit, spell)
    local t = k and bounced[k]
    if t and t > now() then return true end
    if k then bounced[k] = nil end
    return false
end

---- Units skipped after a failed cast -------------------------------------------

local skipped = {}

local function unitKey(unit)
    return ask(UnitGUID, unit) or ask(UnitName, unit)
end

-- Leaves a unit out of the plan for a while after a cast on it failed (line of sight, a
-- stronger buff, a bad target), so the button does not stick on one person.
function ns.Skip(unit, seconds)
    local k = unit and unitKey(unit)
    if k then skipped[k] = now() + (seconds or ns.SKIP_SECONDS) end
end

function ns.Skipped(unit)
    local k = unitKey(unit)
    local t = k and skipped[k]
    if t and t > now() then return true end
    if k then skipped[k] = nil end
    return false
end

-- The player's mana share in percent, nil for a class without mana.
local function manaShare()
    if not UnitPower or not UnitPowerMax then return nil end
    if UnitPowerType and UnitPowerType("player") ~= 0 then return nil end
    local max, cur = UnitPowerMax("player", 0), UnitPower("player", 0)
    if secret(max) or secret(cur) then return nil end
    if not max or max <= 0 then return nil end
    return cur / max * 100
end

---- The plan --------------------------------------------------------------------

-- Every missing buff in casting order, you first, then each member in group order:
-- { unit, spell, icon, key, group = true when a group spell covers several }.
-- The second value lists the ones out of range now (they still go into the combat list).
function ns.Plan()
    local d = ns.DB()
    local units = ns.Units()
    local fams = ns.Families()
    local ctx = { db = d, tank = hasTank(units) }
    local low, groupMin = ns.Setting("low"), ns.Setting("groupMin")
    local info = { families = #fams, skipped = 0, hidden = 0, stronger = 0 }
    ns.info = info
    -- Every buff name the plan may look for, for units whose auras the game partly hides.
    local watched = {}
    for _, fam in ipairs(fams) do
        for _, n in ipairs(fam.names or {}) do watched[#watched + 1] = n end
        for _, opt in pairs(fam.options or {}) do
            for _, n in ipairs(opt.names or {}) do watched[#watched + 1] = n end
        end
    end
    local need = {}
    -- One unit's needs; an error from the game (a hidden value in an instance) leaves only
    -- that unit out.
    local function check(u, auras)
        local found = {}
        for _, fam in ipairs(fams) do
            if fam.who == "blessing" then
                local bkey = not u.pet and ns.BlessingFor(u.unit)
                local opt = bkey and fam.options[bkey]
                local _, cls = ask(UnitClass, u.unit)
                if opt and not present(opt.names, auras, low) and not ns.IsBounced(u.unit, opt.name) then
                    found[#found + 1] = { unit = u.unit, sub = u.group, key = fam.key,
                                          spell = opt.name, id = opt.id, names = opt.names,
                                          bless = opt, bclass = cls }
                elseif opt then
                    -- Another paladin gave this one: your own slot takes your next blessing.
                    local nxt = ns.NextBlessing(fam, bkey, u.unit, auras, low)
                    if nxt and not ns.IsBounced(u.unit, nxt.name) then
                        found[#found + 1] = { unit = u.unit, sub = u.group, key = fam.key,
                                              spell = nxt.name, id = nxt.id, names = nxt.names,
                                              bless = nxt, instead = true }
                    end
                end
            elseif applies(fam, u.unit, ctx, u.pet) then
                local missing
                if fam.weapon then missing = weaponMissing(low)
                else
                    missing = not present(fam.names, auras, low)
                    if missing and (ns.IsBounced(u.unit, fam.name) or ns.Covered(u.unit, fam.id, low)) then
                        missing = false
                        info.stronger = info.stronger + 1
                    end
                end
                if missing then
                    found[#found + 1] = { unit = u.unit, sub = u.group, key = fam.key,
                                          spell = fam.name, id = fam.id, fam = fam,
                                          names = not fam.weapon and fam.names or nil }
                end
            end
        end
        return found
    end
    -- "skipped", "hidden", the unit's missing buffs, or nil (dead, offline, out of sight).
    local function look(u)
        if not alive(u.unit) then return nil end
        if ns.Skipped(u.unit) then return "skipped" end
        local auras = ns.Auras(u.unit, watched)
        if not auras then return "hidden" end
        local found = check(u, auras)
        -- A passer-by gets one buff back, not all of yours.
        if u.thanks and not (u.unit == "target" and d.who == "target") and found[2] then
            found = { found[1] }
        end
        for _, e in ipairs(found) do e.thanks = u.thanks end
        return found
    end
    for _, u in ipairs(units) do
        local ok, r = pcall(look, u)
        if not ok or r == "hidden" then info.hidden = info.hidden + 1
        elseif r == "skipped" then info.skipped = info.skipped + 1
        elseif r then
            for _, e in ipairs(r) do need[#need + 1] = e end
        end
    end

    -- Who misses what, before group spells merge it: for the marks on the group frames.
    local byUnit = {}
    for _, e in ipairs(need) do
        if not byUnit[e.unit] then byUnit[e.unit] = spellIcon(e.id) end
    end

    -- A group spell replaces the single casts of one party when enough of it needs one. On
    -- WoW Forever Prayer of Fortitude, Arcane Brilliance and Gift of the Wild reach the whole
    -- raid (owner, 2026-12-13), so in a raid the raid is one party: one cast, not one per group.
    if groupMin and groupMin > 0 and IsInRaid and IsInRaid() then
        for _, e in ipairs(need) do if e.sub then e.sub = 0 end end
    end
    if groupMin and groupMin > 0 then
        for _, fam in ipairs(fams) do
            if fam.group and not usable(fam.group) then info.reagent = fam.group end
            if fam.group and usable(fam.group) then
                local count = {}
                for _, e in ipairs(need) do
                    if e.fam == fam and e.sub then count[e.sub] = (count[e.sub] or 0) + 1 end
                end
                local subs = {}
                for sub in pairs(count) do subs[#subs + 1] = sub end
                table.sort(subs)
                for _, sub in ipairs(subs) do
                    local c = count[sub]
                    if c >= groupMin then
                        -- Cast it on you when you are in that party, else on the first one in range.
                        local at, target, kept = nil, nil, {}
                        for i, e in ipairs(need) do
                            if e.fam == fam and e.sub == sub then
                                at = at or #kept + 1
                                if e.unit == "player" then target = e.unit
                                elseif not target and inRange(fam.group, e.unit) then target = e.unit end
                            else
                                kept[#kept + 1] = e
                            end
                        end
                        if not target then
                            for _, e in ipairs(need) do
                                if e.fam == fam and e.sub == sub then target = e.unit; break end
                            end
                        end
                        table.insert(kept, at, { unit = target, sub = sub, key = fam.key,
                            spell = fam.group, id = fam.groupId, group = true, covers = c,
                            names = fam.names })
                        need = kept
                    end
                end
            end
        end
    end

    -- A Greater Blessing covers every member of one class: it replaces the single blessings
    -- of a class when groupMin of it need the same one and the spell is usable (has its
    -- reagent). One Greater per class, for the blessing most of it gets; a member a role rule
    -- gives another one (Kings on the tank) keeps a single cast, which goes after the Greater
    -- and replaces it on that member, as a raid's assignments do (owner, 2026-12-13).
    if groupMin and groupMin > 0 then
        local count, order = {}, {}
        for _, e in ipairs(need) do
            local o = e.bless
            if o and o.group and e.bclass and not e.instead then
                local k = e.bclass .. "|" .. o.group
                if not count[k] then count[k] = 0; order[#order + 1] = k end
                count[k] = count[k] + 1
            end
        end
        -- Only the blessing most of a class needs (the first on a tie) may become its Greater.
        local best = {}
        for _, k in ipairs(order) do
            local cls = k:match("^([^|]+)")
            if not best[cls] or count[k] > count[best[cls]] then best[cls] = k end
        end
        local top = {}
        for _, k in ipairs(order) do
            if best[k:match("^([^|]+)")] == k then top[#top + 1] = k end
        end
        order = top
        for _, k in ipairs(order) do
            if count[k] >= groupMin then
                local at, target, kept, first = nil, nil, {}, nil
                for _, e in ipairs(need) do
                    local o = e.bless
                    if o and o.group and e.bclass and (e.bclass .. "|" .. o.group) == k then
                        first = first or e
                        at = at or #kept + 1
                        if not target and inRange(o.group, e.unit) then target = e.unit end
                    else
                        kept[#kept + 1] = e
                    end
                end
                if usable(first.bless.group) then
                    table.insert(kept, at, { unit = target or first.unit, key = first.key,
                        spell = first.bless.group, id = first.bless.groupId, group = true,
                        covers = count[k], names = first.names })
                    need = kept
                else
                    info.reagent = first.bless.group
                end
            end
        end
    end

    -- A group spell covers several people at once, so it goes before every single cast.
    local groups, singles = {}, {}
    for _, e in ipairs(need) do
        if e.group then groups[#groups + 1] = e else singles[#singles + 1] = e end
    end
    for _, e in ipairs(singles) do groups[#groups + 1] = e end
    need = groups

    -- Low on mana: only what goes on you.
    local share = d.mana and d.mana > 0 and manaShare()
    if share and share < d.mana then
        local mine = {}
        for _, e in ipairs(need) do
            if e.unit == "player" then mine[#mine + 1] = e end
        end
        info.mana = #mine < #need
        need = mine
    end

    -- The unit under the mouse, then the target, go first (a stable move to the front).
    if d.focus then
        local front, rest = {}, {}
        for _, focus in ipairs({ "mouseover", "target" }) do
            if ask(UnitExists, focus) then
                for i, e in ipairs(need) do
                    if e and e.unit ~= "player" and ask(UnitIsUnit, e.unit, focus) then
                        front[#front + 1] = e
                        need[i] = false
                    end
                end
            end
        end
        for _, e in ipairs(need) do if e then rest[#rest + 1] = e end end
        for _, e in ipairs(rest) do front[#front + 1] = e end
        need = front
    end

    local plan, far = {}, {}
    for _, e in ipairs(need) do
        e.fam, e.removedAt, e.bless, e.bclass = nil, nil, nil, nil
        e.icon = spellIcon(e.id)
        if inRange(e.spell, e.unit) then plan[#plan + 1] = e else far[#far + 1] = e end
    end
    return plan, far, byUnit
end

-- Why the bar has nothing to cast, as text keys with their numbers: { { "ST_FAR", 2 }, ... }.
-- Empty when there is something to cast and nothing worth a word.
function ns.Status(plan, far)
    local d = ns.DB()
    local info = ns.info or {}
    local out = {}
    local function add(key, n) out[#out + 1] = { key, n } end
    if d.who == "off" then add("ST_OFF"); return out end
    local _, class = UnitClass("player")
    if not B.CLASS[class] then add("ST_NO_CLASS"); return out end
    if (info.families or 0) == 0 then add("ST_NONE_KNOWN"); return out end
    if info.mana then add("ST_MANA", d.mana) end
    if #plan == 0 and #far > 0 then add("ST_FAR", #far) end
    if (info.skipped or 0) > 0 then add("ST_SKIPPED", info.skipped) end
    if (info.hidden or 0) > 0 then add("ST_HIDDEN", info.hidden) end
    if (info.stronger or 0) > 0 then add("ST_STRONGER", info.stronger) end
    if info.reagent then add("ST_REAGENT", info.reagent) end
    if not ns.PlaceOK() then add("ST_PLACE") end
    return out
end

-- Does the bar show here? (The key works everywhere.)
function ns.PlaceOK()
    local w = ns.DB().where
    if w == "norest" then return not (IsResting and IsResting()) end
    if w == "instance" then
        local inside, kind = false, nil
        if IsInInstance then inside, kind = IsInInstance() end
        return inside and (kind == "party" or kind == "raid") or false
    end
    return true
end

-- In a fight: your own buffs that are gone now and that the combat list does not cover
-- (the key cannot be aimed anew until the fight ends). Only what the game shows for you:
-- a hidden aura is never reported, and a buff that only runs low is not gone.
function ns.SelfFaded(list)
    local saved = ns.info
    local ok, plan, far = pcall(ns.Plan)
    ns.info = saved
    if not ok then return {} end
    local covered = {}
    for _, e in ipairs(list or {}) do
        if e.unit == "player" then covered[e.spell] = true end
    end
    local out = {}
    for _, t in ipairs({ plan or {}, far or {} }) do
        for _, e in ipairs(t) do
            if e.unit == "player" and not e.group and not covered[e.spell] and e.names then
                local auras = ns.Auras("player", e.names)
                if auras and not present(e.names, auras, 0) then out[#out + 1] = e end
            end
        end
    end
    return out
end

-- The list the key walks through in combat: what is in range first, then the rest.
function ns.CombatList(plan, far, max)
    local list = {}
    for _, src in ipairs({ plan, far }) do
        for _, e in ipairs(src) do
            -- A name plate token moves to someone else in a fight: no buffs back there.
            if #list < (max or 40) and not e.thanks then list[#list + 1] = e end
        end
    end
    return list
end

---- Toolkit and slash commands -------------------------------------------------

-- The hub's show switch: "never", or back to what the player chose before.
function ns.SetShown(on)
    local d = ns.DB()
    if on then
        if d.show == "never" then d.show = d.showWas or "missing" end
    elseif d.show ~= "never" then
        d.showWas, d.show = d.show, "never"
    end
    if ns.Refresh then ns.Refresh() end
end

SLASH_GULLIGROUPBUFFS1 = "/ggb"
SlashCmdList.GULLIGROUPBUFFS = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "lock" or msg == "unlock" or msg == "move" then
        if GulliToolkit and GulliToolkit.Unlock then GulliToolkit.Unlock() end
    elseif msg == "status" then
        local plan, far = ns.Plan()
        local lines = {}
        for _, st in ipairs(ns.Status(plan, far)) do
            lines[#lines + 1] = st[2] and ns.L[st[1]]:format(st[2]) or ns.L[st[1]]
        end
        if #plan > 0 then table.insert(lines, 1, ns.L.ST_NEXT:format(#plan)) end
        if #lines == 0 then lines[1] = ns.L.ALL_DONE end
        for _, line in ipairs(lines) do print("|cff9ad0ffGulli-GroupBuffs|r: " .. line) end
    elseif msg == "help" then
        print("|cff9ad0ffGulli-GroupBuffs|r: " .. ns.L.HELP .. " " .. ns.L.HELP_STATUS)
    elseif ns.Toggle then
        ns.Toggle()
    end
end

function GulliGroupBuffs_Toggle()
    if ns.Toggle then ns.Toggle() end
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliGroupBuffsCharDB", keys = ns.DEFAULTS, also = { "key", "size", "watch", "bless" } } } end,
        key = "GroupBuffs",
        desc = ns.L.DESC,
        icon = "Interface\\AddOns\\Gulli-GroupBuffs\\icon",
        open = function() GulliGroupBuffs_Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        slash = "/ggb",
        move = function(on) if ns.Move then ns.Move(on) end end,
        frames = { { key = "bar", icon = "Interface\\AddOns\\Gulli-GroupBuffs\\icon",
                     get = function() return ns.DB().show ~= "never" end,
                     set = function(on) ns.SetShown(on) end,
                     frame = function() return ns.BarFrame and ns.BarFrame() end } },
        summary = function()
            local plan, far = ns.Plan()
            -- the third value tones the hub's tile: red while a buff is missing
            if #plan + #far == 0 then return ns.L.ALL_DONE, nil, { quiet = true } end
            return ns.L.SUMMARY:format(#plan + #far), nil, { tone = "bad" }
        end,
    })
end

-- The saved variables are there: read and mended under the skin's guard (Skin.lua wraps this
-- frame), so a start that fails stops only this module.
local f = CreateFrame("Frame")
ns.events = f
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, _, name)
    if name ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    ns.DB()
end)
