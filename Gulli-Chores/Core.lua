-- A to-do list for every character. Each character saves a snapshot when it plays; the list
-- works out what is waiting now: mail that runs out, crafting cooldowns, the trainer, rested
-- XP, repairs and bag space. It also keeps the bags and the bank for Gulli Tooltip.

local ADDON, ns = ...
local L = ns.L

local DAY = 86400
-- Crafting cooldowns worth coming back for. key: CD_<X> ("... is ready") or a CRAFT_<X> name;
-- line: the profession's skill line; spells: recipe spell -> seconds of its cooldown (the
-- transmutes share one, so one entry is enough); made: the item it makes, for the icon; item: an
-- item with a cooldown of its own. A cooldown of another recipe comes from Gulli Craft Profit,
-- which learns it from the game. A new cooldown goes here, with its CRAFT_ text. An entry
-- without a line is no craft of a profession but a talent of a Legacy tree (group names it,
-- icon is its picture): Legacy points are spent per character, so each one has its own.
-- shared: its spells share one cooldown, so the longest one read is the group's (after an
-- Arcanite the elemental transmutes wait two days too).
ns.CRAFTS = {
    { key = "CD_TRANSMUTE", line = 171, shared = true, spells = {
        [11479] = 2 * DAY, [11480] = 2 * DAY, [17187] = 2 * DAY,          -- Iron to Gold, Mithril to Truesilver, Arcanite
        [17559] = DAY, [17560] = DAY, [17561] = DAY, [17562] = DAY,       -- the elemental transmutes
        [17563] = DAY, [17564] = DAY, [17565] = DAY, [17566] = DAY,
        [25146] = DAY } },                                                -- Elemental Fire
    { key = "CD_LEGIONITE", line = 171, made = 251290, spells = { [1317279] = DAY } }, -- WoW Forever
    { key = "CD_MOONCLOTH", line = 197, made = 14342, spells = { [18560] = 4 * DAY } },
    { key = "CD_HIDE", line = 165, made = 15407, spells = { [19047] = 3 * DAY } },     -- Cured Rugged Hide
    { key = "CD_SALT", line = 165, item = 15846 },                                      -- Salt Shaker
    { key = "CD_STUDY", group = "GROUP_LEGACY", icon = 133740, spells = { [1225469] = 23 * 3600 } }, -- Dedicated Study
}
-- recipe spell -> its cooldown's key and seconds; cooldown key -> the text key of its group
-- cooldown key -> the longest cooldown of its spells (a reading is never longer than that);
-- cooldown item -> its entry
ns.CD_KEY, ns.CD_SECONDS, ns.CD_GROUP, ns.CD_LONGEST, ns.CD_ITEM = {}, {}, {}, {}, {}
ns.LEGACY_TREES = { 1187, 1188, 1189 } -- the Professions, Adventure and Progression trees
for _, cr in ipairs(ns.CRAFTS) do
    ns.CD_GROUP[cr.key] = cr.group
    if cr.item then ns.CD_ITEM[cr.item] = cr end
    for spell, sec in pairs(cr.spells or {}) do
        ns.CD_KEY[spell], ns.CD_SECONDS[spell] = cr.key, sec
        if sec > (ns.CD_LONGEST[cr.key] or 0) then ns.CD_LONGEST[cr.key] = sec end
    end
end

local RESTED_PER_8H = 0.05 -- of a level, in an inn; a quarter of it outside
local RESTED_MAX = 1.5
local HEARTHSTONE = 6948
ns.RESTED_MAX = RESTED_MAX
-- Legacy's Well Rested (Adventure tree): each rank makes rested XP grow 4% faster and raises
-- its cap by 4% (20% at 5/5). Kept per character as `c.wellRested`, since an alt is offline.
ns.WELL_RESTED, ns.WELL_RESTED_STEP, ns.WELL_RESTED_RANKS = 1225478, 0.04, 5

-- The tasks in the order the list shows them; each one has a switch in the settings.
ns.TASKS = { "EXPIRE", "CD", "AUCTION", "TRAINER", "PROF", "MAIL", "RESTED", "REPAIR", "BAGS" }
-- Settings in GulliChoresDB; each change goes through ns.SetPref.
-- Alerts: alerts the chat line and the hub's Recent, toast a notice card, sound a sound, soonMin
-- minutes before a cooldown is ready one more notice (0 = none), hiddenAlerts also for hidden
-- characters. hud is the show switch of the ready icon, the hub's (frames in Register).
-- notify is the master switch of everything told while playing; alerts, toast and sound are its
-- ways. cardGap is the pause between two notice cards in minutes (one of ns.GAPS, 0 = none).
-- showHidden lists the hidden characters in the Overview. nagMin: while something on the list
-- waits, a reminder of it this often in minutes (one of ns.NAGS, 0 = never).
ns.DEFAULTS = { login = true, notify = true, alerts = true, toast = true, sound = true, soonMin = 15,
                cardGap = 15, nagMin = 60, hiddenAlerts = false, hud = false, repairAt = 30, bagsAt = 2, mailDays = 3,
                filter = "all", showHidden = false }
ns.SOON_MAX = 120
-- The pauses the player can pick between two notice cards, in minutes: none, then up to 4 hours.
ns.GAPS = { 0, 5, 15, 30, 60, 120, 240 }
-- How often a reminder of what still waits comes, in minutes: never, then up to 2 hours.
ns.NAGS = { 0, 15, 20, 30, 60, 120 }
-- The notice card of Chores is this big (other notices are S.TOAST_W by S.TOAST_H, 360 by 64):
-- who on top, and under it what happened and when, in two lines that hold the longest sentence
-- of any language.
ns.ALERT_W, ns.ALERT_H = 420, 72
-- An alt's mail that runs out within this long is told at once, with a notice at login.
ns.MAIL_URGENT = DAY
-- Two readings of one cooldown differ by a second or two (whole seconds of time(), fractions of
-- GetTime()); readings this close are the same run of the cooldown.
ns.CYCLE_SLACK = 60
ns.FILTERS = { "all", "realm", "faction" }

-- Game API wrappers.
local secret = ns.Game.Secret
local function knows(spell) return IsPlayerSpell and IsPlayerSpell(spell) or false end
-- The start and length of a spell's cooldown; nil while the game hides them (in a fight the
-- client gives secret values, which must not be tested or counted with).
local function spellCooldown(spell)
    if C_Spell and C_Spell.GetSpellCooldown then
        local c = C_Spell.GetSpellCooldown(spell)
        if not c then return 0, 0 end
        local start, duration = c.startTime, c.duration
        if secret(start) or secret(duration) then return nil end
        return start or 0, duration or 0
    elseif GetSpellCooldown then
        local start, duration = GetSpellCooldown(spell)
        if secret(start) or secret(duration) then return nil end
        return start or 0, duration or 0
    end
    return 0, 0
end
local function itemCooldown(id)
    local get = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not get then return 0, 0 end
    local start, duration = get(id)
    if secret(start) or secret(duration) then return nil end
    return start or 0, duration or 0
end
local function itemCount(id, bank)
    return ((C_Item and C_Item.GetItemCount) or GetItemCount)(id, bank) or 0
end
-- The spell an item casts when used (the Salt Shaker's), or nil.
local itemSpells = {}
local function itemSpell(id)
    if itemSpells[id] == nil then
        local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        local _, spell = nil, nil
        if get then _, spell = get(id) end
        if type(spell) ~= "number" or secret(spell) then return nil end
        itemSpells[id] = spell
    end
    return itemSpells[id]
end
local function numSlots(bag)
    local get = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    return get and get(bag) or 0
end
-- The item id and count in a bag slot.
local function slotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount or 1 end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count
    end
end
local function freeSlots()
    local free = 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local f, family = ((C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots)(bag)
        if (family or 0) == 0 then free = free + (f or 0) end
    end
    return free
end
local function bindLocation() return GetBindLocation and GetBindLocation() or nil end
local function faction() return UnitFactionGroup and UnitFactionGroup("player") or nil end
-- { { name, skill, cap } } of the professions, from the game, else from Gulli Craft Profit.
local function professions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        -- A slot without a profession is nil (WoW Forever has no archaeology, the third slot), so
        -- the answer has gaps: every slot is looked at, never ipairs.
        local slots = { GetProfessions() }
        for k = 1, select("#", GetProfessions()) do
            local i = slots[k]
            if i then
                local name, icon, rank, max, _, _, line = GetProfessionInfo(i)
                if name then out[#out + 1] = { name = name, icon = icon, skill = rank or 0, cap = max or 0, line = line } end
            end
        end
        if #out > 0 then return out end
    end
    local api = GulliCraftProfit and GulliCraftProfit.Professions
    local ok, list = false, nil
    if type(api) == "function" then ok, list = pcall(api) end
    for _, p in ipairs(ok and type(list) == "table" and list or {}) do
        if type(p) == "table" and type(p.name) == "string" and p.skill then
            out[#out + 1] = { name = p.name, icon = p.icon, skill = p.skill, cap = p.cap or 0 }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
-- Raid and dungeon lockouts that hold now: { { name, til, raid, done, of, id } } in real time
-- (the bosses killed of all, and the instance id, when the game gives them).
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function lockouts(now)
    if not (GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
    local out = {}
    for i = 1, GetNumSavedInstances() or 0 do
        local name, _, reset, _, locked, _, _, isRaid, _, _, total, done, _, id = GetSavedInstanceInfo(i)
        if type(name) == "string" and not secret(name) and locked and (num(reset) or 0) > 0 then
            out[#out + 1] = { name = name, til = now + reset, raid = isRaid and true or nil,
                              done = num(done), of = num(total), id = num(id) }
        end
    end
    table.sort(out, function(a, b) return a.til < b.til end)
    return out
end
-- Bag slots in the bank: the character's bank tabs where the client has them (container -1 is
-- the keyring there), else the bank itself and its bags.
local function bankBags()
    local B = Enum and Enum.BagIndex
    if B and B.CharacterBankTab_1 then
        local tabs = {}
        for i = 1, 9 do tabs[#tabs + 1] = B["CharacterBankTab_" .. i] end
        return tabs
    end
    local out = { BANK_CONTAINER or -1 }
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do out[#out + 1] = b end
    return out
end
local function countItems(bags)
    local out = {}
    for _, bag in ipairs(bags) do
        for slot = 1, numSlots(bag) do
            local id, n = slotItem(bag, slot)
            if id and not secret(id) then out[id] = (out[id] or 0) + (n or 1) end
        end
    end
    return out
end

-- The average item level of what is worn, or nil.
local function itemLevel()
    if not GetAverageItemLevel then return nil end
    local avg, worn = GetAverageItemLevel()
    local v = tonumber(worn) or tonumber(avg)
    if v and v > 0 then return math.floor(v + 0.5) end
end

-- The start of this game week (the last weekly reset) in real time, or nil.
local function weekStart(now)
    local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
    local left = f and tonumber((f()))
    if not left then return nil end
    -- whole minutes, so two snapshots of one week give the same start
    local t = now + left - 7 * 86400
    return t - t % 60
end

-- Reputations: factionID (or name) -> { n = name, r = standing 1..8, v = into it, m = its size }.
-- The game lists only open groups, so a faction it does not list now keeps the last reading.
local function reputations(old)
    local out = {}
    for k, v in pairs(old or {}) do out[k] = v end
    local R = C_Reputation
    local n = (R and R.GetNumFactions and R.GetNumFactions()) or (GetNumFactions and GetNumFactions()) or 0
    for i = 1, n do
        if R and R.GetFactionDataByIndex then
            local d = R.GetFactionDataByIndex(i)
            if d and d.name and (not d.isHeader or d.isHeaderWithRep) and d.reaction then
                local lo, hi = d.currentReactionThreshold or 0, d.nextReactionThreshold or 0
                out[d.factionID or d.name] = { n = d.name, r = d.reaction,
                    v = math.max(0, (d.currentStanding or 0) - lo), m = math.max(0, hi - lo) }
            end
        elseif GetFactionInfo then
            local name, _, standing, lo, hi, value, _, _, header, _, hasRep, _, _, id = GetFactionInfo(i)
            if name and (not header or hasRep) and standing then
                out[id or name] = { n = name, r = standing, v = math.max(0, (value or 0) - (lo or 0)),
                    m = math.max(0, (hi or 0) - (lo or 0)) }
            end
        end
    end
    return out
end

-- What a character earned (or spent, below 0) this game week; nil when it did not play this week.
function ns.WeekGain(c, now)
    local wk = weekStart(now or time())
    if not (wk and c.wk and c.wkMoney and c.wk >= wk - 60) then return nil end
    return (c.money or 0) - c.wkMoney
end
ns.WeekStart = weekStart

-- The realm the game gives now, or nil: some WoW Forever sessions give an empty realm name.
local function liveRealm()
    local r = GetRealmName and GetRealmName()
    if type(r) == "string" and r ~= "" then return r end
end

-- The one realm every saved character has, or nil when there are none or several.
local function onlyRealm(chars)
    local found
    for key, c in pairs(chars or {}) do
        local r = type(c) == "table" and type(c.realm) == "string" and c.realm ~= "" and c.realm
            or (not tostring(key):match("^Player%-") and tostring(key):match("^.-%-(.+)$"))
        if r then
            if found and found ~= r then return nil end
            found = r
        end
    end
    return found
end

-- This character's realm: the game's, else the last one seen, else the one realm all saved
-- characters share (a save from before the last one seen was kept).
function ns.Realm()
    if ns.db and not ns.db.realm and not liveRealm() then ns.db.realm = onlyRealm(ns.db.chars) end
    return ns.Skin.Char(ns.db).realm
end

-- The whole name: WoW Forever names have a surname ("Bullet Rainy") that UnitName leaves out.
function ns.FullName() return ns.Skin.FullName() end

-- The name a character shows with: the whole name, with its surname, when it is known.
function ns.Who(c) return c and (c.full or c.name) or nil end

-- A character's key: its GUID (the skin's S.Char), so two characters with one first name never
-- share an entry, and an empty realm name or a moment without the surname changes nothing.
function ns.CharKey() return ns.Skin.Char(ns.db).key end

-- Moves the marks of one character key to another: hidden, quiet, and the told and muted
-- cooldowns and the tasks not wanted for it ("<key>:<cooldown or task>").
local function moveMarks(from, to)
    for _, set in ipairs({ "hidden", "quiet" }) do
        local t = ns.db[set]
        if t and t[from] then t[to], t[from] = t[from], nil end
    end
    for _, set in ipairs({ "alerted", "mute", "skip" }) do
        local t, renamed = ns.db[set] or {}, {}
        for id, v in pairs(t) do
            if id:sub(1, #from + 1) == from .. ":" then renamed[id] = v end
        end
        for id, v in pairs(renamed) do
            local nid = to .. id:sub(#from + 1)
            if type(v) == "number" then
                if (tonumber(t[nid]) or 0) < v then t[nid] = v end
            else
                t[nid] = v
            end
            t[id] = nil
        end
    end
end

-- Moves one entry to another key: the newer snapshot wins and keeps what only the older one has.
local function moveChar(from, to)
    local chars = ns.db.chars
    local c, other = chars[from], chars[to]
    if other then
        local new, old = c, other
        if (other.t or 0) > (c.t or 0) then new, old = other, c end
        for k, v in pairs(old) do if new[k] == nil then new[k] = v end end
        chars[to] = new
    else
        chars[to] = c
    end
    chars[from] = nil
    moveMarks(from, to)
    return chars[to]
end

-- What older versions saved under this character's name moves to its GUID once: the whole name
-- ("Bullet Rainy-Realm", 1.17.1), the first name (1.17.0 and older), an empty realm ("Bullet-")
-- or "?". An entry whose surname or class says it is another character stays; the marks go along.
function ns.MergeRealmless()
    local chars = ns.db and ns.db.chars
    if not chars then return end
    ns.Realm() -- notes the realm the game gives now
    local me = ns.Skin.Char(ns.db)
    if not me.id then return end
    for _, from in ipairs(ns.Skin.OldCharKeys(chars, me)) do
        local o = chars[from]
        if type(o) == "table" and not (o.full and me.full and o.full ~= me.full)
            and not (o.class and me.class and o.class ~= me.class) then
            local realm = from:match("%-(.+)$")
            moveChar(from, me.key)
            local c = chars[me.key]
            if (c.realm or "") == "" then c.realm = (realm and realm ~= "?") and realm or me.realm end
        end
    end
end

-- 1.17.1 moved first-name entries by hand; MergeRealmless does it now for every older key.
function ns.MoveFirstName() ns.MergeRealmless() end

-- The learned recipes with a cooldown that Gulli Craft Profit saw: recipe spell -> { name, prof, cd, ready }.
local function craftProfitCooldowns()
    local out = {}
    local api = GulliCraftProfit and GulliCraftProfit.Learned
    local ok, learned = false, nil
    if type(api) == "function" then ok, learned = pcall(api) end
    for rid, r in pairs(ok and type(learned) == "table" and learned or {}) do
        if type(rid) == "number" and type(r) == "table" then
            out[rid] = { name = r.name, prof = r.prof, cd = tonumber(r.cd), ready = tonumber(r.ready) }
        end
    end
    return out
end

-- GetTime counts milliseconds in 32 bits: a start the game gives ahead of the clock began
-- 2^32 ms (about 49.7 days) earlier. Time left is never more than the cooldown itself (max).
-- A start of 0 is no cooldown; a start below 0 (after the wrap or as the game gives it) is a
-- cooldown that began before the computer did, so it runs (the Salt Shaker after a relog).
ns.CLOCK_WRAP = 4294967.296
local function readyAt(start, duration, now, clock, max)
    if start == nil or duration == nil or secret(start) or secret(duration) then return nil end
    if start > clock then start = start - ns.CLOCK_WRAP end
    local left = (start ~= 0 and duration > 1.5) and (start + duration - clock) or 0
    left = math.min(left, duration, max or duration)
    return now + math.max(0, math.floor(left)), left > 0
end

function ns.HasProf(profs, name)
    for _, p in ipairs(profs or {}) do if p.name == name then return true end end
    return false
end

local function profName(profs, line)
    for _, p in ipairs(profs or {}) do if line and p.line == line then return p.name end end
end
-- false when the profession of that skill line is surely gone (every profession tells its line).
local function hasLine(profs, line)
    if #profs == 0 then return true end
    for _, p in ipairs(profs) do
        if p.line == nil or p.line == line then return true end
    end
    return false
end

-- Whether this character took the Legacy talent that teaches a spell: true, false (its node has
-- no rank: the points were taken back), or nil when the game does not tell. The trees are walked
-- at most every few seconds, since a snapshot follows many events.
local talents = { at = -100, known = {}, ranks = {} }
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end
local function readTalents()
    local T, known, ranks = C_Traits, {}, {}
    if not T then return known, ranks end
    for _, tree in ipairs(ns.LEGACY_TREES) do
        local cfg = call(T.GetConfigIDByTreeID, tree)
        local nodes = cfg and call(T.GetTreeNodes, tree)
        for _, node in ipairs(type(nodes) == "table" and nodes or {}) do
            local info = call(T.GetNodeInfo, cfg, node)
            for _, entry in ipairs(type(info) == "table" and info.entryIDs or {}) do
                local e = call(T.GetEntryInfo, cfg, entry)
                local d = type(e) == "table" and e.definitionID and call(T.GetDefinitionInfo, e.definitionID)
                local spell = type(d) == "table" and d.spellID
                if type(spell) == "number" and not secret(spell) and (ns.CD_KEY[spell] or spell == ns.WELL_RESTED) then
                    local rank = tonumber(info.currentRank or info.activeRank or info.ranksPurchased) or 0
                    known[spell] = known[spell] or rank > 0
                    ranks[spell] = math.max(ranks[spell] or 0, rank)
                end
            end
        end
    end
    return known, ranks
end
local function freshTalents()
    local clock = GetTime and GetTime() or 0
    if clock - talents.at > 5 or clock < talents.at then
        talents.at = clock
        talents.known, talents.ranks = readTalents()
    end
end
function ns.TalentKnown(spell)
    freshTalents()
    local tree = talents.known[spell]
    if tree ~= nil then return tree end
    if knows(spell) or call(C_SpellBook and C_SpellBook.IsSpellKnown, spell) then return true end
    return nil
end
function ns.ForgetTalents() talents.at = -100 end

-- This character's rank of Well Rested: the node's rank in the Legacy trees (also 0 there),
-- else 1 when only the spellbook knows it ("guess" as the second value), else nil: the game
-- tells nothing, and the rank read before stays.
function ns.WellRestedRank()
    freshTalents()
    local rank = talents.ranks[ns.WELL_RESTED]
    if rank then return math.max(0, math.min(rank, ns.WELL_RESTED_RANKS)) end
    if knows(ns.WELL_RESTED) or call(C_SpellBook and C_SpellBook.IsSpellKnown, ns.WELL_RESTED) then return 1, "guess" end
    return nil
end

-- What Well Rested gives a character: 1 without it, 1.2 at 5/5 (speed and cap alike).
function ns.RestedBonus(c)
    return 1 + math.max(0, math.min(tonumber(c and c.wellRested) or 0, ns.WELL_RESTED_RANKS)) * ns.WELL_RESTED_STEP
end
-- The rested tile's label ("Rested 120%" with Well Rested, so the talent shows), the line
-- that explains it (nil without the talent) and the talent's percent (the card lights it).
function ns.RestedLabel(c)
    local rank = math.max(0, math.min(tonumber(c and c.wellRested) or 0, ns.WELL_RESTED_RANKS))
    if rank == 0 then return L.TILE_RESTED, nil end
    local pct = math.floor(ns.RestedBonus(c) * 100 + 0.5)
    local name = (C_Spell and C_Spell.GetSpellName) and C_Spell.GetSpellName(ns.WELL_RESTED)
        or (GetSpellInfo and GetSpellInfo(ns.WELL_RESTED))
    if type(name) ~= "string" or name == "" or secret(name) then name = L.WELL_RESTED end
    return L.TILE_RESTED_BONUS:format(pct),
        L.TIP_WELL_RESTED:format(name, rank, ns.WELL_RESTED_RANKS, pct - 100, math.floor(ns.RestedMax(c) * 100 + 0.5)),
        pct
end
-- The most rested XP a character can hold, as a share of a level (1.5, 1.8 at 5/5).
function ns.RestedMax(c) return RESTED_MAX * ns.RestedBonus(c) end

-- The game's name of a cooldown, saved so another character shows it in the same words.
local function gameName(cr)
    if cr.key == "CD_TRANSMUTE" then return nil end
    if cr.item then
        local get = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
        local n = get and get(cr.item)
        return type(n) == "string" and n ~= "" and n or nil
    end
    local spell = next(cr.spells)
    local n = (C_Spell and C_Spell.GetSpellName) and C_Spell.GetSpellName(spell) or (GetSpellInfo and GetSpellInfo(spell))
    return type(n) == "string" and n ~= "" and n or nil
end

-- Every crafting cooldown of this character as real time, so another character can check it:
-- c.cooldowns key -> ready, c.cdProf key -> profession, c.cdNames key -> name. A recipe counts as
-- learned once the game, its cooldown, Gulli Craft Profit or the profession window said so
-- (c.cdSpells, kept until the profession is gone); c.cdTrade keeps what the profession window or
-- a craft said (spell -> ready), since the spell cooldown may not show a recipe's.
function ns.ReadCooldowns(c, old, now, clock)
    old = old or {}
    local spells, trade = old.cdSpells or {}, old.cdTrade or {}
    local cp = craftProfitCooldowns()
    c.cooldowns, c.cdProf, c.cdNames, c.cdSpells, c.cdTrade = {}, {}, {}, {}, {}
    local was = old.cooldowns or {}
    -- ready, running, hidden: hidden when the game would not tell (a fight) and nothing else did
    -- The game's own running cooldown wins over what a craft or the profession window noted
    -- (a wrong count, or a cooldown the game made longer or shorter, puts itself right); what
    -- they noted counts only while the spell cooldown shows nothing.
    local function spellReady(spell)
        local s, d = spellCooldown(spell)
        local key = ns.CD_KEY[spell]
        local r, running = readyAt(s, d, now, clock, key and ns.CD_LONGEST[key])
        local hidden = r == nil
        local t = trade[spell]
        if running then
            if t and t > now then c.cdTrade[spell] = r end
        elseif t and t > now then
            c.cdTrade[spell] = t
            if not r or t > r then r = t end
        end
        return r, running, hidden
    end
    -- the soonest of a craft's spells, or the latest of spells that share one cooldown
    local function pick(cr, best, r)
        if not r then return best end
        if not best then return r end
        if cr.shared then return math.max(best, r) end
        return math.min(best, r)
    end
    for _, cr in ipairs(ns.CRAFTS) do
        local best, hidden
        if cr.item then
            if itemCount(cr.item) > 0 then
                local s, d = itemCooldown(cr.item)
                best = readyAt(s, d, now, clock)
                hidden = best == nil
            elseif itemCount(cr.item, true) > 0 then
                -- in the bank: the game may not tell its cooldown there, so the last reading stays
                hidden = true
            end
        elseif not cr.line then
            -- A talent: taken (the tree or the spellbook says so, its cooldown runs, or it was
            -- seen before and nothing says it is gone). Its node without a rank ends it.
            for spell in pairs(cr.spells) do
                local r, running, hid = spellReady(spell)
                local known = ns.TalentKnown(spell)
                if known or (known == nil and (running or spells[spell] or c.cdTrade[spell])) then
                    c.cdSpells[spell] = true
                    if hid then hidden = true end
                    best = pick(cr, best, r)
                else
                    c.cdTrade[spell] = nil
                end
            end
        elseif hasLine(c.profs, cr.line) then
            for spell in pairs(cr.spells) do
                local r, running, hid = spellReady(spell)
                if knows(spell) or running or spells[spell] or cp[spell] or c.cdTrade[spell] then
                    c.cdSpells[spell] = true
                    if hid then hidden = true end
                    best = pick(cr, best, r)
                end
            end
        end
        -- What the game hides stays as the last snapshot read it: never gone, never "ready".
        if hidden and was[cr.key] and (not best or was[cr.key] > best) then best = was[cr.key] end
        if best then
            c.cooldowns[cr.key] = best
            c.cdProf[cr.key] = profName(c.profs, cr.line)
            c.cdNames[cr.key] = gameName(cr)
        end
    end
    -- A recipe the profession window showed with a cooldown stays while its profession does.
    c.cdOther = {}
    for rid, o in pairs(old.cdOther or {}) do
        if not ns.CD_KEY[rid] and not cp[rid] and (o.prof == nil or #c.profs == 0 or ns.HasProf(c.profs, o.prof)) then
            c.cdOther[rid] = o
            local key = "R" .. rid
            local r, _, hid = spellReady(rid)
            c.cooldowns[key], c.cdProf[key], c.cdNames[key] = r or (hid and was[key]) or now, o.prof, o.name
        end
    end
    for rid, r in pairs(cp) do
        if not ns.CD_KEY[rid] and (r.cd or 0) > 0 then
            local key = "R" .. rid
            local got, _, hid = spellReady(rid)
            local ready = got or (hid and was[key]) or now
            if r.ready and r.ready > ready then ready = r.ready end
            c.cooldowns[key], c.cdProf[key], c.cdNames[key] = ready, r.prof, r.name
        end
    end
    -- "Ready" is one moment: a cooldown that was ready in the last snapshot keeps the time it
    -- became ready, so an alert told for it is told once and the window knows how long it waits.
    for key, ready in pairs(c.cooldowns) do
        local before = was[key]
        if before and before <= now and ready <= now then c.cooldowns[key] = before end
    end
end

-- The cooldowns of this character read again at once, when the player points at a cooldown
-- item or spell (its tooltip): what the game says then puts a wrong count right, in the saved
-- data and in the window. At most once a second; nothing while paused or leaving.
ns.SYNC_GAP = 1
function ns.SyncCooldowns()
    if ns.paused or ns.leaving or not ns.db then return false end
    local c = ns.db.chars[ns.CharKey()]
    if not (c and c.t) then return false end
    local clock = GetTime and GetTime() or 0
    if ns.syncAt and clock >= ns.syncAt and clock - ns.syncAt < ns.SYNC_GAP then return false end
    ns.syncAt = clock
    local old = { cooldowns = c.cooldowns, cdSpells = c.cdSpells, cdTrade = c.cdTrade, cdOther = c.cdOther }
    ns.ReadCooldowns(c, old, time(), clock)
    local changed = false
    for k, v in pairs(c.cooldowns) do if (old.cooldowns or {})[k] ~= v then changed = true end end
    for k in pairs(old.cooldowns or {}) do if c.cooldowns[k] == nil then changed = true end end
    if changed then
        if ns.Refresh then ns.Refresh() end
        if ns.UpdateHud then ns.UpdateHud() end
    end
    return changed
end
-- The tooltip of a cooldown item or of a cooldown spell: it adds no line, it only reads again.
function ns.TipSync(kind, id)
    if type(id) ~= "number" or secret(id) then return nil end
    if (kind == "item" and ns.CD_ITEM[id]) or (kind == "spell" and ns.CD_KEY[id]) then ns.SyncCooldowns() end
    return nil
end

-- Once: 1.14.0 and 1.14.1 did not undo the game's clock wrap, so they saved cooldowns of
-- 50 days. Drop what is longer than it can be.
function ns.FixCooldowns()
    if ns.db.cdFix then return end
    local longest = {}
    for spell, sec in pairs(ns.CD_SECONDS) do
        local k = ns.CD_KEY[spell]
        if sec > (longest[k] or 0) then longest[k] = sec end
    end
    for _, c in pairs(ns.db.chars) do
        local t = c.t or 0
        for k, ready in pairs(c.cooldowns or {}) do
            local most = longest[k] or 7 * 86400
            if ready - t > most then
                c.cooldowns[k] = nil
                if c.cdProf then c.cdProf[k] = nil end
                if c.cdNames then c.cdNames[k] = nil end
            end
        end
        for spell, ready in pairs(c.cdTrade or {}) do
            if ready - t > (ns.CD_SECONDS[spell] or 7 * 86400) then c.cdTrade[spell] = nil end
        end
        if c.hearth and c.hearth - t > 3600 then c.hearth = t end
    end
    ns.db.cdFix = 1
end

-- What the game tells about this character is gone while it leaves the world: at PLAYER_LOGOUT
-- the WoW Forever client gives no money, no bags, no bag slots and full gear. A snapshot then
-- keeps what the last one read (ns.leaving, or no bag slot at all, which a loaded character
-- never has: the backpack is always there).
ns.KEEP_UNLOADED = { "money", "items", "free", "durability", "rested", "resting", "lockouts",
                     "profs", "hearth", "bind", "level", "faction", "class", "maxLevel", "mail" }
local function loaded(items, free)
    if ns.leaving then return false end
    if (free or 0) > 0 then return true end
    return next(items or {}) ~= nil
end

-- What only its own event changes and costs the most to read: every bag slot and every faction.
-- A light snapshot (the one that follows an event) reads them again only when their event came.
ns.dirty = { bags = true, reps = true }

-- Takes this character's snapshot. What the game only shows at the mailbox or the bank, and
-- what the player wrote, stays from the last one; so does everything the game no longer tells.
-- light: the bags and the reputations are read only when ns.dirty names them.
function ns.Snapshot(light)
    if ns.paused then return ns.db.chars[ns.CharKey()] end
    ns.MergeRealmless()
    local key = ns.CharKey()
    -- logging out only keeps what was read: it never starts an entry of its own
    if ns.leaving and not (ns.db.chars[key] and ns.db.chars[key].t) then return end
    ns.MoveFirstName(key)
    local old = ns.db.chars[key] or {}
    if not old.t then light = false end
    local _, class = UnitClass("player")
    local now, clock = time(), GetTime()
    local level = UnitLevel("player")
    local c = { name = (UnitName("player")), full = ns.FullName() or old.full, class = class or old.class,
                level = (level and level > 0) and level or old.level or 0, t = now,
                realm = ns.Realm() or old.realm, faction = faction() or old.faction,
                trainer = old.trainer, note = old.note, bank = old.bank, mailUntil = old.mailUntil,
                mailItems = old.mailItems, cod = old.cod, played = old.played, playedAt = old.playedAt,
                lockouts = old.lockouts, money = GetMoney and GetMoney() or 0 }
    local max = UnitXPMax and UnitXPMax("player") or 0
    local rested = GetXPExhaustion and GetXPExhaustion() or 0
    c.rested = max > 0 and (rested or 0) / max or 0
    local wr, guess = ns.WellRestedRank()
    if guess and (old.wellRested or 0) > 0 then wr = old.wellRested end
    c.wellRested = wr or old.wellRested
    c.resting = IsResting and IsResting() or false
    c.maxLevel = (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) <= c.level
    c.mail = HasNewMail and HasNewMail() or false
    c.free = freeSlots()
    local lowest = 100
    for slot = 1, 18 do
        local cur, mx = GetInventoryItemDurability(slot)
        if cur and mx and mx > 0 then lowest = math.min(lowest, math.floor(cur * 100 / mx)) end
    end
    c.durability = lowest
    c.profs = professions()
    if itemCount(HEARTHSTONE) > 0 then
        local start, duration = itemCooldown(HEARTHSTONE)
        local ready = readyAt(start, duration, now, clock)
        -- a ready hearthstone keeps the time it became ready; a hidden reading keeps the last one
        if ready and old.hearth and old.hearth <= now and ready <= now then ready = old.hearth end
        c.hearth = ready or old.hearth or now
    end
    c.bind = bindLocation() or old.bind
    c.lockouts = lockouts(now) or old.lockouts
    local worn = {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do worn[#worn + 1] = bag end
    -- No free slot at all may mean the bags are gone (leaving the game): then they are read
    -- anyway, which costs nothing when there is no slot.
    if light and not ns.dirty.bags and old.items and c.free > 0 then
        c.items = old.items
    else
        c.items = countItems(worn)
        ns.dirty.bags = nil
    end
    if not loaded(c.items, c.free) and old.t then
        for _, k in ipairs(ns.KEEP_UNLOADED) do c[k] = old[k] end
        c.rested = old.rested or 0
        -- rested XP grows from the last good reading, so its time stays too
        c.t = old.t
        ns.dirty.bags = true
        -- spell cooldowns read as ready then: keep what was read (a craft of this session is in it)
        for _, k in ipairs({ "cooldowns", "cdProf", "cdNames", "cdSpells", "cdTrade", "cdOther" }) do c[k] = old[k] end
    else
        ns.ReadCooldowns(c, old, now, clock)
    end
    c.ilvl = itemLevel() or old.ilvl
    if light and not ns.dirty.reps and old.reps then
        c.reps = old.reps
    else
        c.reps = reputations(old.reps)
        ns.dirty.reps = nil
    end
    c.auctions = old.auctions
    local wk = weekStart(now)
    if wk and old.wk == wk and old.wkMoney then
        c.wk, c.wkMoney = wk, old.wkMoney
    elseif wk then
        c.wk, c.wkMoney = wk, c.money
    end
    ns.db.chars[key] = c
    return c
end

-- Money, bag room and gear wear are saved at once on their own events: the snapshot follows
-- two seconds later, and the player may leave the game before it. Only while the character is
-- still there (the same rule as the snapshot's: a free slot or a backpack).
function ns.QuickRead(event)
    local c = ns.db and ns.db.chars[ns.CharKey()]
    if not (c and c.t) or ns.leaving or ns.paused then return false end
    local free = freeSlots()
    if free <= 0 and numSlots(0) <= 0 then return false end
    if event == "PLAYER_MONEY" then
        if GetMoney then c.money = GetMoney() or c.money end
    elseif event == "BAG_UPDATE_DELAYED" then
        c.free = free
    elseif event == "UPDATE_INVENTORY_DURABILITY" then
        local lowest = 100
        for slot = 1, 18 do
            local cur, mx = GetInventoryItemDurability(slot)
            if cur and mx and mx > 0 then lowest = math.min(lowest, math.floor(cur * 100 / mx)) end
        end
        c.durability = lowest
    else
        return false
    end
    return true
end

-- The profession window: which of the cooldown recipes this character learned, and when each
-- is ready (the window tells a recipe's cooldown even where the spell cooldown does not).
function ns.ReadTrade()
    local T = C_TradeSkillUI
    local c = ns.db and ns.db.chars[ns.CharKey()]
    if not (c and T and T.GetRecipeInfo) then return end
    -- Another player's window (a link, the guild, an NPC) says nothing about this character.
    for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
        if T[f] then
            local ok, yes = pcall(T[f])
            if ok and yes then return end
        end
    end
    c.cdSpells, c.cdTrade, c.cdOther = c.cdSpells or {}, c.cdTrade or {}, c.cdOther or {}
    local now = time()
    -- Every other learned recipe of this window whose cooldown runs: c.cdOther rid -> name, prof.
    if T.GetAllRecipeIDs and T.GetRecipeCooldown then
        local ok, ids = pcall(T.GetAllRecipeIDs)
        local prof
        if T.GetBaseProfessionInfo then
            local ok2, pi = pcall(T.GetBaseProfessionInfo)
            prof = ok2 and type(pi) == "table" and pi.professionName or nil
        end
        for _, rid in ipairs(ok and type(ids) == "table" and ids or {}) do
            if not ns.CD_KEY[rid] then
                local ok2, info = pcall(T.GetRecipeInfo, rid)
                local ok3, left = pcall(T.GetRecipeCooldown, rid)
                left = ok3 and tonumber(left)
                if ok2 and type(info) == "table" and info.learned and left and left > 0 then
                    c.cdOther[rid] = { name = info.name, prof = prof }
                    c.cdTrade[rid] = now + math.ceil(left)
                end
            end
        end
    end
    for spell in pairs(ns.CD_KEY) do
        local ok, info = pcall(T.GetRecipeInfo, spell)
        if ok and type(info) == "table" and info.learned then
            c.cdSpells[spell] = true
            if T.GetRecipeCooldown then
                local ok2, left = pcall(T.GetRecipeCooldown, spell)
                left = ok2 and tonumber(left)
                if left and left > 0 then
                    c.cdTrade[spell] = now + math.ceil(left)
                elseif not (ns.casts[spell] and (c.cdTrade[spell] or 0) > now) then
                    -- Right after a craft the window still tells the old "ready": the craft wins.
                    c.cdTrade[spell] = nil
                end
            end
        end
    end
end

-- Cooldown crafts cast in this session: the profession window's answer may lag behind them.
ns.casts = {}

-- The profession window shows: the game's data of a closed window is old.
function ns.TradeOpen()
    if ns.tradeOpen then return true end
    for _, name in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
        local fr = _G[name]
        if type(fr) == "table" and fr.IsShown and fr:IsShown() then return true end
    end
    return false
end

-- A craft of this character that has a cooldown: it is learned and waits from now on.
function ns.OnCast(spell)
    if secret(spell) then return false end
    -- a cooldown item used (the Salt Shaker): the snapshot that follows reads its cooldown
    for id in pairs(ns.CD_ITEM) do
        if spell ~= nil and itemSpell(id) == spell then return true end
    end
    local sec = ns.CD_SECONDS[spell]
    if not sec then
        local r = craftProfitCooldowns()[spell]
        sec = r and r.cd
    end
    local c = ns.db and ns.db.chars[ns.CharKey()]
    if not (sec and sec > 0 and c) then return false end
    c.cdSpells, c.cdTrade = c.cdSpells or {}, c.cdTrade or {}
    c.cdSpells[spell], c.cdTrade[spell] = true, time() + sec
    ns.casts[spell] = true
    return true
end

-- A cooldown's name: the game's, saved with the character, else ours.
function ns.CdName(c, key)
    local n = c and c.cdNames and c.cdNames[key]
    if n then return n end
    return L["CRAFT_" .. key:gsub("^CD_", "")]
end

-- The task line of a ready cooldown.
function ns.CdTask(c, key)
    if ns.T.en[key] then return L[key] end
    return L.CD_READY:format(ns.CdName(c, key))
end

-- The cooldowns of a character: { { key, name, prof, ready } }, ready first, then the soonest.
function ns.Cooldowns(c, now)
    now = now or time()
    local out = {}
    for key, ready in pairs(c.cooldowns or {}) do
        local group = ns.CD_GROUP[key]
        out[#out + 1] = { key = key, name = ns.CdName(c, key),
                          prof = (c.cdProf and c.cdProf[key]) or (group and L[group]) or nil,
                          ready = ready, done = ready <= now }
    end
    table.sort(out, function(a, b)
        if a.done ~= b.done then return a.done end
        if not a.done and a.ready ~= b.ready then return a.ready < b.ready end
        return a.name < b.name
    end)
    return out
end

-- Every visible character's cooldowns for the Cooldowns tab: { { charKey, char, key, name, prof,
-- ready, done } }, ready first, then the soonest; and how many are ready and on how many characters.
function ns.CdList(now)
    now = now or time()
    local out, ready, crafters, waiting = {}, 0, 0, {}
    for _, e in ipairs(ns.Chars()) do
        local list = ns.Cooldowns(e.char, now)
        if #list > 0 then crafters = crafters + 1 end
        for _, cd in ipairs(list) do
            cd.charKey, cd.char, cd.me = e.key, e.char, e.me
            out[#out + 1] = cd
            if cd.done then ready = ready + 1; waiting[e.key] = true end
        end
    end
    table.sort(out, function(a, b)
        if a.done ~= b.done then return a.done end
        if not a.done and a.ready ~= b.ready then return a.ready < b.ready end
        if a.charKey ~= b.charKey then return a.charKey < b.charKey end
        return a.name < b.name
    end)
    local chars = 0
    for _ in pairs(waiting) do chars = chars + 1 end
    return out, ready, chars, crafters
end

-- A cooldown that has been ready this long waits for somebody: the window says for how long.
ns.CD_LATE = DAY

-- The Cooldowns tab in groups: a head { head = "NOW" | "TODAY" | "LATER", n } before the rows
-- of each group (ready, ready within a day, later). A row ready for ns.CD_LATE has late = true.
function ns.CdGroups(now)
    now = now or time()
    local rows, ready, chars, crafters = ns.CdList(now)
    local counts = {}
    for _, e in ipairs(rows) do
        e.group = e.done and "NOW" or (e.ready - now <= DAY and "TODAY" or "LATER")
        e.late = e.done and now - e.ready >= ns.CD_LATE
        counts[e.group] = (counts[e.group] or 0) + 1
    end
    local out, last = {}, nil
    for _, e in ipairs(rows) do
        if e.group ~= last then
            last = e.group
            out[#out + 1] = { head = last, n = counts[last] }
        end
        out[#out + 1] = e
    end
    return out, ready, chars, crafters
end

-- At the mailbox: when the first letter with items or money runs out, and how many ask for COD.
function ns.ReadMail()
    local c = ns.db.chars[ns.CharKey()] or ns.Snapshot()
    local n = GetInboxNumItems and GetInboxNumItems() or 0
    local soonest, items, cod
    items, cod = 0, 0
    for i = 1, n do
        local _, _, _, _, money, codAmount, daysLeft, itemCount = GetInboxHeaderInfo(i)
        if (itemCount or 0) > 0 or (money or 0) > 0 then
            items = items + 1
            if daysLeft and (not soonest or daysLeft < soonest) then soonest = daysLeft end
        end
        if (codAmount or 0) > 0 then cod = cod + 1 end
    end
    c.mailUntil = soonest and (time() + math.floor(soonest * 86400)) or nil
    c.mailItems, c.cod = items, cod
    ns.SettleAuctions(c, time())
    return c
end

-- At the mailbox the auctions that ended are seen to: they leave the count, so "auctions ended"
-- does not wait for the next visit to the auction house. Money of sold ones arrives within the
-- hour, so an hour after the last look at the auction house it is in the mail too.
function ns.SettleAuctions(c, now)
    local a = c and c.auctions
    if type(a) ~= "table" then return end
    local left, ended = {}, 0
    for _, t in ipairs(a.endsAll or { a.ends }) do
        if t <= now then ended = ended + 1 else left[#left + 1] = t end
    end
    if ended > 0 then
        a.active = math.max(0, (a.active or 0) - ended)
        a.endsAll, a.ends = left, left[1]
    end
    if (a.sold or 0) > 0 and now - (a.t or 0) >= 3600 then a.sold, a.money = 0, 0 end
end

-- At the bank: what the bank holds, for the tooltip of Gulli Tooltip.
function ns.ReadBank()
    local c = ns.db.chars[ns.CharKey()] or ns.Snapshot()
    c.bank = countItems(bankBags())
    return c
end

-- At the auction house: this character's own auctions. { active, sold, money (of the sold ones,
-- before the auction's cut), ends (when the first one on sale ends), endsAll (when each one
-- ends, the first first), t }.
function ns.ReadAuctions(now)
    local A = C_AuctionHouse
    if not (A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then return nil end
    now = now or time()
    local c = ns.db.chars[ns.CharKey()] or ns.Snapshot()
    local a = { active = 0, sold = 0, money = 0, t = now, endsAll = {} }
    for i = 1, A.GetNumOwnedAuctions() or 0 do
        local info = A.GetOwnedAuctionInfo(i)
        if type(info) == "table" then
            if info.status == 1 then
                a.sold = a.sold + 1
                a.money = a.money + (tonumber(info.buyoutAmount) or tonumber(info.bidAmount) or 0) * (info.quantity or 1)
            else
                a.active = a.active + 1
                local left = tonumber(info.timeLeftSeconds)
                if left and left > 0 then a.endsAll[#a.endsAll + 1] = now + left end
            end
        end
    end
    table.sort(a.endsAll)
    a.ends = a.endsAll[1]
    c.auctions = a
    return a
end
-- Asked once the auction house's own first queries are through (S.AuctionLater): asked at once,
-- it took the place of the game's favorites search, whose list then kept spinning.
function ns.AskAuctions()
    local A = C_AuctionHouse
    if not (A and A.QueryOwnedAuctions) then return end
    local S = ns.Skin
    if not (S and S.AuctionLater) then pcall(A.QueryOwnedAuctions, {}); return end
    S.AuctionLater("choresOwned", function()
        if ns.paused then return end
        S.AuctionSend(A.QueryOwnedAuctions, {})
    end)
end

-- A short time span: "3 d", "5 h", "12 min".
-- A cooldown's time left: days with hours, hours, or under an hour.
function ns.CdSpan(sec)
    sec = math.max(0, math.floor(sec))
    local d, h = math.floor(sec / 86400), math.floor(sec % 86400 / 3600)
    if d > 0 then return h > 0 and (L.DAYS:format(d) .. " " .. L.HOURS:format(h)) or L.DAYS:format(d) end
    if h > 0 then return L.HOURS:format(h) end
    return "< " .. L.HOURS:format(1)
end

-- A short wait to the minute: "14 min", "1 h 29 min" (ns.Span says only "1 h" for that).
function ns.SpanExact(sec)
    sec = math.max(0, math.floor(sec))
    if sec < 3600 or sec >= 86400 then return ns.Span(sec) end
    local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
    return m > 0 and (L.HOURS:format(h) .. " " .. L.MINUTES:format(m)) or L.HOURS:format(h)
end

function ns.Span(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 86400 then return L.DAYS:format(math.floor(sec / 86400)) end
    if sec >= 3600 then return L.HOURS:format(math.floor(sec / 3600)) end
    return L.MINUTES:format(math.max(1, math.floor(sec / 60)))
end

local function restRate(c) return RESTED_PER_8H / 8 * (c.resting and 1 or 0.25) * ns.RestedBonus(c) end

-- Rested XP now, as a share of a level, counting the time since the snapshot.
function ns.RestedNow(c, now)
    now = now or time()
    local hours = math.max(0, now - (c.t or now)) / 3600
    return math.min(ns.RestedMax(c), (c.rested or 0) + hours * restRate(c))
end

-- Seconds until rested XP is full (0 when it is; nil at the top level).
function ns.RestedFullIn(c, now)
    if c.maxLevel then return nil end
    local left = ns.RestedMax(c) - ns.RestedNow(c, now)
    if left <= 0 then return 0 end
    return math.ceil(left / restRate(c) * 3600)
end

-- New class spells come at even levels, so an odd level alone does not send you to the trainer.
function ns.TrainerDue(c)
    return c.trainer ~= nil and (c.level or 0) > c.trainer and math.floor(c.level / 2) * 2 > c.trainer
end

local function on(key) return not (ns.db and ns.db.off and ns.db.off[key]) end
local function pref(key)
    local v = ns.db and ns.db[key]
    if v == nil then return ns.DEFAULTS[key] end
    return v
end

-- A kind of task the player does not want for one character (a bank alt always has mail and
-- full bags): GulliChoresDB.skip["<char key>:<task key>"].
function ns.Skipped(charKey, taskKey)
    return charKey ~= nil and ns.db ~= nil and ns.db.skip ~= nil and ns.db.skip[charKey .. ":" .. taskKey] == true
end
function ns.SetSkip(charKey, taskKey, skip)
    if type(ns.db.skip) ~= "table" then ns.db.skip = {} end
    ns.db.skip[charKey .. ":" .. taskKey] = skip and true or nil
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.Refresh then ns.Refresh() end
end
-- Every kind comes back for a character.
function ns.ClearSkip(charKey)
    for id in pairs(ns.db.skip or {}) do
        if id:sub(1, #charKey + 1) == charKey .. ":" then ns.db.skip[id] = nil end
    end
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.Refresh then ns.Refresh() end
end

-- What is waiting for a character: { { key, text, cd, icon } }, the most useful first; cd is the
-- cooldown's text key, icon the profession's own for a full rank. With the character's key the
-- kinds skipped for it are left out; the second value is how many tasks that left out.
function ns.Tasks(c, now, charKey)
    now = now or time()
    local out, skipped = {}, 0
    local function add(key, text, cd, icon)
        if not on(key) then return end
        if ns.Skipped(charKey, key) then skipped = skipped + 1; return end
        out[#out + 1] = { key = key, text = text, cd = cd, icon = icon }
    end
    if c.mailUntil and c.mailUntil > now and c.mailUntil - now < pref("mailDays") * 86400 then
        add("EXPIRE", L.TASK_EXPIRE:format(ns.Span(c.mailUntil - now)))
    end
    local cds = {}
    for text, ready in pairs(c.cooldowns or {}) do
        if ready <= now then cds[#cds + 1] = { key = "CD", text = ns.CdTask(c, text), cd = text } end
    end
    table.sort(cds, function(a, b) return a.text < b.text end)
    for _, t in ipairs(cds) do add(t.key, t.text, t.cd) end
    local a = c.auctions
    if a and (a.active or 0) > 0 and a.ends and a.ends <= now then add("AUCTION", L.TASK_AUCTION) end
    if ns.TrainerDue(c) then add("TRAINER", L.TASK_TRAINER) end
    for _, p in ipairs(c.profs or {}) do
        if (p.cap or 0) > 0 and p.cap < 300 and (p.skill or 0) >= p.cap then
            add("PROF", L.TASK_PROF:format(p.name, p.skill, p.cap), nil, p.icon)
        end
    end
    if c.mail then add("MAIL", L.TASK_MAIL) end
    if not c.maxLevel and ns.RestedNow(c, now) >= ns.RestedMax(c) then add("RESTED", L.TASK_RESTED) end
    if (c.durability or 100) < pref("repairAt") then add("REPAIR", L.TASK_REPAIR:format(c.durability)) end
    if (c.free or 99) <= pref("bagsAt") then add("BAGS", L.TASK_BAGS:format(c.free)) end
    return out, skipped
end

-- When the next cooldown of a character is ready (nil when none is running).
function ns.NextReady(c, now)
    now = now or time()
    local best
    for _, ready in pairs(c.cooldowns or {}) do
        if ready > now and (not best or ready < best) then best = ready end
    end
    return best
end

-- The region a realm name tells, to show instead of the realm: WoW Forever is realmless, so
-- "CAMWOW EU5 Realm 4 PvP" is just EU. Its region word (EU5, US1, CN2, ...) gives EU, US or CH
-- (China); a realm without one shows as it is.
local REGIONS = { EU = "EU", US = "US", NA = "US", CN = "CH", CH = "CH" }
function ns.Region(realm)
    if type(realm) ~= "string" or realm == "" then return nil end
    for word in realm:gmatch("[%w]+") do
        local r = REGIONS[(word:match("^(%a%a)%d*$") or ""):upper()]
        if r then return r end
    end
    return realm
end

-- Does a character pass the region or faction filter?
function ns.Passes(c, filter)
    filter = filter or pref("filter")
    if filter == "realm" then return c.realm == nil or ns.Region(c.realm) == ns.Region(ns.Realm()) end
    if filter == "faction" then return c.faction == nil or c.faction == faction() end
    return true
end

-- The characters, this one first. Hidden ones (bank alts) come last, and only with all = true.
function ns.Chars(all)
    local me = ns.CharKey()
    local hidden = ns.db.hidden or {}
    local list = {}
    for key, c in pairs(ns.db.chars) do
        if key == me or ((all or not hidden[key]) and ns.Passes(c)) then
            list[#list + 1] = { key = key, char = c, me = key == me, hidden = hidden[key] == true }
        end
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.hidden ~= b.hidden then return b.hidden end
        return (a.char.level or 0) > (b.char.level or 0) or ((a.char.level or 0) == (b.char.level or 0) and a.key < b.key)
    end)
    return list
end

-- The overview table: one row per visible character, sorted by a column of ns.COLUMNS.
ns.COLUMNS = { "name", "level", "ilvl", "rested", "money", "durability", "free", "cd", "tasks" }
function ns.Overview(col, desc, now)
    now = now or time()
    local rows = {}
    for _, e in ipairs(ns.Chars(pref("showHidden") == true)) do
        local c = e.char
        rows[#rows + 1] = { key = e.key, char = c, me = e.me, hidden = e.hidden,
            name = ns.Who(c) or e.key, level = c.level or 0, ilvl = c.ilvl or 0,
            rested = c.maxLevel and -1 or ns.RestedNow(c, now), restedMax = ns.RestedMax(c), money = c.money or 0,
            durability = c.durability or 100, free = c.free or 0,
            cd = ns.NextReady(c, now) or math.huge, tasks = #ns.Tasks(c, now, e.key) }
        for _, ready in pairs(c.cooldowns or {}) do
            if ready <= now then rows[#rows].cd = 0 end
        end
    end
    col = col or "name"
    table.sort(rows, function(a, b)
        local x, y = a[col], b[col]
        if x == y then return a.key < b.key end
        if desc then return x > y end
        return x < y
    end)
    return rows
end

-- The state colour of an overview cell: "GOOD", "WARN", "BAD", "MUTED" or nil (plain).
-- Gear and bags turn red at the player's own task limits, or below a floor that always warns.
ns.TONE_GEAR_GOOD, ns.TONE_FREE_GOOD, ns.TONE_FREE_BAD = 90, 10, 5
ns.TONE_TASKS_WARN, ns.TONE_TASKS_BAD = 3, 6
function ns.Tone(col, v, max)
    if col == "durability" then
        if v >= ns.TONE_GEAR_GOOD then return "GOOD" end
        return v < pref("repairAt") and "BAD" or "WARN"
    elseif col == "free" then
        if v > ns.TONE_FREE_GOOD then return "GOOD" end
        return (v < ns.TONE_FREE_BAD or v <= pref("bagsAt")) and "BAD" or "WARN"
    elseif col == "tasks" then
        if v >= ns.TONE_TASKS_BAD then return "BAD" end
        return v >= ns.TONE_TASKS_WARN and "WARN" or nil
    elseif col == "rested" then
        if v >= (max or RESTED_MAX) then return "GOOD" end
        return v <= 0 and "MUTED" or nil
    elseif col == "cd" then
        -- a cooldown that runs is the normal state: only a ready one has a colour
        return v == 0 and "GOOD" or nil
    end
end

-- What the characters earned this week together, the hidden ones too (a bank alt is hidden and
-- holds the gold); nil when none played this week.
function ns.WeekTotal(now)
    local sum
    for _, e in ipairs(ns.Chars(true)) do
        local g = ns.WeekGain(e.char, now)
        if g then sum = (sum or 0) + g end
    end
    return sum
end

-- Every faction any visible character has: { { key, name, best = { charKey, char, rep }, all } },
-- the best standing first. all: { { charKey, char, rep } }, the best first.
function ns.Reps()
    local by, out = {}, {}
    for _, e in ipairs(ns.Chars()) do
        for k, r in pairs(e.char.reps or {}) do
            local f = by[k]
            if not f then f = { key = k, name = r.n, all = {} }; by[k] = f; out[#out + 1] = f end
            f.all[#f.all + 1] = { charKey = e.key, char = e.char, rep = r }
        end
    end
    local function better(a, b)
        if a.rep.r ~= b.rep.r then return a.rep.r > b.rep.r end
        if a.rep.v ~= b.rep.v then return a.rep.v > b.rep.v end
        return a.charKey < b.charKey
    end
    for _, f in ipairs(out) do
        table.sort(f.all, better)
        f.best = f.all[1]
    end
    table.sort(out, function(a, b)
        if a.best.rep.r ~= b.best.rep.r then return a.best.rep.r > b.best.rep.r end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

-- Lower case for a search, Cyrillic too (string.lower knows only ASCII).
ns.Fold = ns.Game.Lower

-- The Reputation tab as a table: the factions (ns.Reps, only those whose name has `find`) with
-- cells[i] = the standing of the i-th character of cols, or false. cols are the first `max`
-- visible characters that have reputations, the played one first; more is how many did not fit
-- (they are still in each faction's all).
ns.REP_COLS = 5
function ns.RepTable(find, max)
    max = max or ns.REP_COLS
    local cols, more = {}, 0
    for _, e in ipairs(ns.Chars()) do
        if next(e.char.reps or {}) ~= nil then
            if #cols < max then cols[#cols + 1] = e else more = more + 1 end
        end
    end
    local q = ns.Fold(strtrim(find or ""))
    local rows = {}
    for _, f in ipairs(ns.Reps()) do
        if q == "" or ns.Fold(f.name):find(q, 1, true) then
            local by = {}
            for _, x in ipairs(f.all) do by[x.charKey] = x.rep end
            f.cells = {}
            for i, e in ipairs(cols) do f.cells[i] = by[e.key] or false end
            rows[#rows + 1] = f
        end
    end
    return rows, cols, more
end

-- Money per region of the characters, the hidden ones too: { { realm = region, money } }, the
-- most first.
function ns.RealmGold()
    local by = {}
    for _, e in ipairs(ns.Chars(true)) do
        local r = ns.Region(e.char.realm or e.key:match("%-(.*)$")) or "?"
        by[r] = (by[r] or 0) + (e.char.money or 0)
    end
    local out = {}
    for r, m in pairs(by) do out[#out + 1] = { realm = r, money = m } end
    table.sort(out, function(a, b) return a.money > b.money end)
    return out
end

function ns.SetHidden(key, hide)
    if type(ns.db.hidden) ~= "table" then ns.db.hidden = {} end
    ns.db.hidden[key] = hide and true or nil
    if ns.Refresh then ns.Refresh() end
end

-- Forgets a character for good (owner's request of 2026-12-12, after a click and a Yes): its
-- entry and every mark of it. The character played is never forgotten, since its next snapshot
-- would only bring it back. Returns true when it was removed.
function ns.Forget(key)
    if type(key) ~= "string" or key == ns.CharKey() then return false end
    if not (ns.db.chars and ns.db.chars[key]) then return false end
    ns.db.chars[key] = nil
    for _, set in ipairs({ "hidden", "quiet" }) do
        if type(ns.db[set]) == "table" then ns.db[set][key] = nil end
    end
    for _, set in ipairs({ "alerted", "mute", "skip" }) do
        local t = ns.db[set]
        if type(t) == "table" then
            local gone = {}
            for id in pairs(t) do
                if type(id) == "string" and id:sub(1, #key + 1) == key .. ":" then gone[#gone + 1] = id end
            end
            for _, id in ipairs(gone) do t[id] = nil end
        end
    end
    if ns.held then
        for i = #ns.held, 1, -1 do
            if type(ns.held[i]) == "table" and ns.held[i].charKey == key then table.remove(ns.held, i) end
        end
    end
    if ns.Refresh then ns.Refresh() end
    return true
end

-- A note keeps at most this many letters (letters, not bytes: a Cyrillic one takes two).
ns.NOTE_MAX = 60
function ns.SetNote(key, text)
    local c = ns.db.chars[key]
    if not c then return end
    text = strtrim(text or "")
    local n = 0
    for at in text:gmatch("()[^\128-\191]") do
        n = n + 1
        if n > ns.NOTE_MAX then text = strtrim(text:sub(1, at - 1)); break end
    end
    c.note = text ~= "" and text or nil
    if ns.Refresh then ns.Refresh() end
end

function ns.SetPref(key, value)
    ns.db[key] = value
    if ns.Refresh then ns.Refresh() end
end

function ns.SetTask(key, value)
    if type(ns.db.off) ~= "table" then ns.db.off = {} end
    ns.db.off[key] = (not value) and true or nil
    if ns.Refresh then ns.Refresh() end
end
function ns.TaskOn(key) return on(key) end
function ns.Pref(key) return pref(key) end

-- Back to the defaults: the settings and the task switches. What the player chose for single
-- characters (hidden, no alerts, a muted cooldown, a task not wanted) is no setting and stays.
function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.db.off = {}
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.Refresh then ns.Refresh() end
end

-- A character is never removed, by a button or by itself (owner's decision of 2026-12-03):
-- one the player no longer wants to see is hidden, and shows again from the hidden ones.

-- Once: an entry a logout wrote under the first name alone (before 1.17.2), beside the real
-- one with the surname. It has nothing a character has (no money, no bag slot, no item), so
-- it is hidden; it stays saved like every character.
function ns.HideGhosts()
    if ns.db.ghostFix then return end
    ns.db.ghostFix = 1
    for key, c in pairs(ns.db.chars) do
        if not c.full and (c.money or 0) == 0 and (c.free or 0) == 0 and next(c.items or {}) == nil then
            for other, o in pairs(ns.db.chars) do
                if other ~= key and o.full and o.name == c.name and (o.realm or "") == (c.realm or "") then
                    ns.db.hidden[key] = true
                    break
                end
            end
        end
    end
end

-- What waits on the other characters: { "Name: task" }, the first task of each and how many
-- more it has; and how many characters did not fit. A character without alerts is left out.
ns.LOGIN_MAX = 4
local function waiting(now, withMe)
    local parts, more, count = {}, 0, 0
    for _, e in ipairs(ns.Chars(withMe and pref("hiddenAlerts"))) do
        if (withMe or not e.me) and ns.AlertsOn(e.key) then
            local tasks = ns.Tasks(e.char, now, e.key)
            count = count + #tasks
            if #tasks > 0 then
                if #parts < ns.LOGIN_MAX then
                    parts[#parts + 1] = (ns.Who(e.char) or e.key) .. ": " .. tasks[1].text ..
                        (#tasks > 1 and (" (+" .. (#tasks - 1) .. ")") or "")
                else
                    more = more + 1
                end
            end
        end
    end
    return parts, more, count
end

-- At login: one line about what waits on the other characters.
function ns.LoginSummary()
    if not pref("login") then return nil end
    local parts, more = waiting()
    if #parts == 0 then return nil end
    local msg = L.LOGIN:format(table.concat(parts, ", ") .. (more > 0 and (", " .. L.LOGIN_MORE:format(more)) or ""))
    print("|cff9ad0ffGulli Chores|r: " .. msg)
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Chores", msg) end
    return msg
end

-- One line for the hub's home page.
function ns.Summary()
    if not ns.db then return nil end
    local tasks, chars = 0, 0
    for _, e in ipairs(ns.Chars()) do
        local n = #ns.Tasks(e.char, nil, e.key)
        if n > 0 then tasks, chars = tasks + n, chars + 1 end
    end
    -- nothing to do: the hub's tile is the first to give way to others
    if tasks == 0 then return L.NOTHING_ALL, nil, { quiet = true } end
    return L.SUMMARY:format(tasks, chars)
end

-- Alerts can be switched off for one character (quiet) or one cooldown of one character (mute,
-- "<char key>:<cooldown key>").
function ns.AlertsOn(charKey, cdKey)
    if ns.db.quiet and ns.db.quiet[charKey] then return false end
    return not (cdKey and ns.db.mute and ns.db.mute[charKey .. ":" .. cdKey])
end
function ns.SetQuiet(charKey, quiet)
    if type(ns.db.quiet) ~= "table" then ns.db.quiet = {} end
    ns.db.quiet[charKey] = quiet and true or nil
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.Refresh then ns.Refresh() end
end
function ns.SetMute(charKey, cdKey, mute)
    if type(ns.db.mute) ~= "table" then ns.db.mute = {} end
    ns.db.mute[charKey .. ":" .. cdKey] = mute and true or nil
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.Refresh then ns.Refresh() end
end

-- The characters whose alerts count: the visible ones, and the hidden ones with hiddenAlerts.
local function alertChars()
    local out = {}
    for _, e in ipairs(ns.Chars(pref("hiddenAlerts"))) do
        if ns.AlertsOn(e.key) then out[#out + 1] = e end
    end
    return out
end

-- The cooldowns ready now that alerts count: { { charKey, char, key, name, me } }, the played
-- character's first (they can be used at once), then by name.
function ns.ReadyNow(now)
    now = now or time()
    local out = {}
    if ns.paused then return out end
    for _, e in ipairs(alertChars()) do
        for key, ready in pairs(e.char.cooldowns or {}) do
            if ready <= now and on("CD") and ns.AlertsOn(e.key, key) and not ns.Skipped(e.key, "CD") then
                out[#out + 1] = { charKey = e.key, char = e.char, key = key, name = ns.CdName(e.char, key), me = e.me }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if ns.Who(a.char) ~= ns.Who(b.char) then return (ns.Who(a.char) or "") < (ns.Who(b.char) or "") end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

-- Lines for the minimap button's tooltip in the hub: what is ready, then the next one.
ns.TIP_MAX = 8
function ns.TipLines(now)
    now = now or time()
    local lines = {}
    local ready = ns.ReadyNow(now)
    for i, r in ipairs(ready) do
        if i > ns.TIP_MAX then
            lines[#lines + 1] = { text = L.TIP_MORE:format(#ready - ns.TIP_MAX) }
            break
        end
        lines[#lines + 1] = { text = L.ALERT:format(ns.Who(r.char) or r.charKey, ns.CdTask(r.char, r.key)), color = "GOOD" }
    end
    local best, who
    for _, e in ipairs(alertChars()) do
        local t = ns.NextReady(e.char, now)
        if t and (not best or t < best) then best, who = t, e end
    end
    if best then lines[#lines + 1] = { text = L.TIP_NEXT:format(ns.Who(who.char) or who.key, ns.CdSpan(best - now)) } end
    return lines
end

local function sameRun(told, ready) return type(told) == "number" and math.abs(told - ready) <= ns.CYCLE_SLACK end
-- The most pressing first: mail that runs out, a ready cooldown, ended auctions, a cooldown
-- ready soon, full rested XP.
local RANK = { EXPIRE = 1, CD = 2, AUCTION = 3, SOON = 4, RESTED = 5 }
local function pressing(a, b)
    if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) < (b.rank or 0) end
    if a.me ~= b.me then return a.me and true or false end
    return (a.text or "") < (b.text or "")
end

-- The pause between two notice cards in seconds, and a pause of the list as the settings show it.
function ns.Gap()
    local v = tonumber(pref("cardGap")) or ns.DEFAULTS.cardGap
    return math.max(0, math.min(v, ns.GAPS[#ns.GAPS])) * 60
end
function ns.GapText(v)
    v = tonumber(v) or 0
    if v <= 0 then return L.GAP_NONE end
    if v % 60 == 0 then return L.HOURS:format(v / 60) end
    return L.MINUTES:format(v)
end

-- A notice that waited for its card is read again when the card comes: a cooldown used
-- meanwhile, and a warning whose cooldown is ready by now (its own notice says that), are
-- left out, and a time left is counted again.
local function fresh(n, now)
    if n.nag then return ns.NagNotice(now) end
    if not n.rank then return n end
    local c = n.charKey and ns.db.chars[n.charKey]
    if not c then return nil end
    if n.rank == RANK.CD or n.rank == RANK.SOON then
        local r = c.cooldowns and c.cooldowns[n.key]
        if not r or not n.ready or not sameRun(n.ready, r) then return nil end
        if n.rank == RANK.CD then return r <= now and n or nil end
        if r <= now then return nil end
        n.what = L.SOON:format(n.name or ns.CdName(c, n.key), ns.SpanExact(r - now))
    elseif n.rank == RANK.EXPIRE then
        if not c.mailUntil or c.mailUntil <= now then return nil end
        n.what = L.TASK_EXPIRE:format(ns.Span(c.mailUntil - now))
    else
        return n
    end
    n.text = L.ALERT:format(n.who, n.what)
    return n
end

-- The reminder of everything that still waits (nagMin), the played character's tasks too:
-- nil when nothing waits. Its title counts the tasks, its line names the first ones.
function ns.NagNotice(now)
    local parts, more, count = waiting(now, true)
    if count == 0 then return nil end
    local who = L.NAG_TITLE:format(count)
    local what = table.concat(parts, ", ") .. (more > 0 and (", " .. L.LOGIN_MORE:format(more)) or "")
    return { nag = true, key = "NAG", who = who, what = what, text = L.ALERT:format(who, what), rank = 9 }
end

-- The interval of that reminder in seconds, 0 when it is off.
function ns.NagGap()
    local v = tonumber(pref("nagMin")) or ns.DEFAULTS.nagMin
    return math.max(0, math.min(v, ns.NAGS[#ns.NAGS])) * 60
end
function ns.NagText(v)
    v = tonumber(v) or 0
    if v <= 0 then return L.SOON_OFF end
    return ns.GapText(v)
end

-- Every minute: while something waits, a reminder of it once nagMin minutes have passed since
-- the last one, or since it began to wait (or since login). Never in a fight, while paused or
-- with telling off; it goes through ns.Tell, so its card follows the pause between cards.
function ns.CheckNag(now)
    if ns.paused or not ns.db then return nil end
    now = now or time()
    local gap = ns.NagGap()
    if gap <= 0 or not pref("notify") then ns.nagAt = now return nil end
    if InCombatLockdown and InCombatLockdown() then return nil end
    local n = ns.NagNotice(now)
    if not n then ns.nagAt = now return nil end
    if not ns.nagAt or ns.nagAt > now then ns.nagAt = now return nil end
    if now - ns.nagAt < gap then return nil end
    ns.nagAt = now
    ns.Tell({ n }, nil, now)
    return n
end

-- The card and the sound of a list of notices, the ways that are switched on.
local function present(list)
    if pref("toast") and ns.ShowAlert then ns.ShowAlert(list) end
    if pref("sound") and PlaySound then
        PlaySound((SOUNDKIT and SOUNDKIT.UI_PROFESSIONS_WINDOW_OPEN) or (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960, "Master")
    end
end

-- Shows the notices that wait for their card, all in one, once the pause since the last card
-- (GulliChoresDB.cardAt) is over; until then they stay. Returns the notices shown.
function ns.ShowHeld(now)
    local held = ns.held
    if not held or #held == 0 then return nil end
    now = now or time()
    local last, gap = ns.db.cardAt, ns.Gap()
    if gap > 0 and type(last) == "number" and now >= last and now - last < gap then return nil end
    local list = {}
    for _, n in ipairs(held) do
        local f = fresh(n, now)
        if f then list[#list + 1] = f end
    end
    ns.held = {}
    if #list == 0 then return nil end
    table.sort(list, pressing)
    ns.db.cardAt = now
    present(list)
    return list
end

-- Tells a list of notices the ways the player switched on: a chat line and the hub's Recent
-- (alerts) at once, a notice card (toast) and a sound (sound) no more often than the pause the
-- player set (cardGap): a notice that comes sooner waits (ns.held) and joins the next card.
-- ways = { chat = false } leaves the lines out, { now = true } shows this list at once and
-- leaves the pause alone (the settings' example).
function ns.Tell(list, ways, now)
    if #list > 0 and pref("alerts") and not (ways and ways.chat == false) then
        for _, n in ipairs(list) do
            print("|cff9ad0ffGulli Chores|r: " .. n.text)
            if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Chores", n.text) end
        end
    end
    if ways and ways.now then
        if #list > 0 then present(list) end
        return
    end
    ns.held = ns.held or {}
    for _, n in ipairs(list) do
        local id = (n.charKey or "") .. ":" .. (n.key or n.text or "") .. (n.soon and ":soon" or "")
        local at = #ns.held + 1
        for i, h in ipairs(ns.held) do
            if h.id == id then at = i break end
        end
        n.id = id
        ns.held[at] = n
    end
    return ns.ShowHeld(now)
end

-- The Test button of the settings: one sample notice, the ways that are switched on.
function ns.TestAlert()
    local c = ns.db.chars[ns.CharKey()] or {}
    local who = ns.Who(c) or UnitName("player") or "?"
    ns.Tell({ { text = L.ALERT:format(who, L.CD_TRANSMUTE), who = who, what = L.CD_TRANSMUTE, key = "CD_TRANSMUTE",
        charKey = ns.CharKey(), test = true } }, { now = true })
end

-- What the notice card shows of a list of notices: the first one's character as its title and
-- what happened, with the time, as the line under it, which wraps (the title is one line, so
-- a whole sentence there lost its end, the time). Third, how many more there are. A notice
-- without who and what gives its text as the title.
function ns.AlertCard(list)
    local first = list and list[1]
    if not first then return nil end
    local more = #list > 1 and L.TOAST_MORE:format(#list - 1) or nil
    if first.who and first.what then return first.who, first.what, more end
    return first.text, nil, more
end

-- While playing, each thing is told once, when its state changes: a cooldown that became ready
-- (or will be in soonMin minutes), on any character; and on the others an alt's mail that runs
-- out within a day, auctions that ended and rested XP that became full. What was told is kept
-- by its time (GulliChoresDB.alerted), so the same run of a cooldown is never told twice, a
-- second more or less (ns.CYCLE_SLACK). In a fight nothing is told: it waits for the fight's
-- end. The chat line comes at once, the card no more often than the player's pause (ns.Tell). quiet only marks what there is now as told. Returns the notices told and, second, the
-- notices found: { { text, who, what, key, charKey, soon, me } }.
function ns.CheckAlerts(now, quiet)
    if ns.paused or not ns.db then return {}, {} end
    now = now or time()
    if not quiet and InCombatLockdown and InCombatLockdown() then
        ns.alertWait = true
        return {}, {}
    end
    if type(ns.db.alerted) ~= "table" then ns.db.alerted = {} end
    local told = ns.db.alerted
    local out = {}
    local soon = (tonumber(pref("soonMin")) or 0) * 60
    for _, e in ipairs(alertChars()) do
        local c = e.char
        local who = ns.Who(c) or e.key
        -- text is the chat line; the notice card shows who and what apart (ns.AlertCard).
        -- ready and name let a notice that waits for its card be read again (fresh).
        local function add(rank, key, what, isSoon, ready, name)
            out[#out + 1] = { rank = rank, text = L.ALERT:format(who, what), who = who, what = what, key = key,
                charKey = e.key, me = e.me, soon = isSoon, ready = ready, name = name }
        end
        for cd, ready in pairs(c.cooldowns or {}) do
            local id = e.key .. ":" .. cd
            local wanted = on("CD") and ns.AlertsOn(e.key, cd) and not ns.Skipped(e.key, "CD")
            if ready <= now then
                if not sameRun(told[id], ready) and wanted then
                    add(RANK.CD, cd, ns.CdTask(c, cd), nil, ready)
                end
                told[id] = ready
            elseif soon > 0 and ready - now <= soon then
                if not sameRun(told[id .. ":soon"], ready) and wanted then
                    add(RANK.SOON, cd, L.SOON:format(ns.CdName(c, cd), ns.SpanExact(ready - now)), true, ready,
                        ns.CdName(c, cd))
                end
                told[id .. ":soon"] = ready
            end
        end
        -- Rested XP: told when it becomes full, again only after it was not full. Never for
        -- the character played, whose XP bar shows it.
        local id = e.key .. ":RESTED"
        if ns.RestedFullIn(c, now) ~= 0 then
            told[id] = nil
        elseif not e.me and not told[id] then
            told[id] = now
            if on("RESTED") and not ns.Skipped(e.key, "RESTED") then
                add(RANK.RESTED, "RESTED", L.TASK_RESTED)
            end
        end
        if not e.me and c.mailUntil and c.mailUntil > now and c.mailUntil - now <= ns.MAIL_URGENT then
            id = e.key .. ":MAIL"
            if not sameRun(told[id], c.mailUntil) and on("EXPIRE") and not ns.Skipped(e.key, "EXPIRE") then
                add(RANK.EXPIRE, "EXPIRE", L.TASK_EXPIRE:format(ns.Span(c.mailUntil - now)))
            end
            told[id] = c.mailUntil
        end
        local a = c.auctions
        if not e.me and type(a) == "table" and (a.active or 0) > 0 and a.ends and a.ends <= now then
            id = e.key .. ":AUCTION"
            if not sameRun(told[id], a.ends) and on("AUCTION") and not ns.Skipped(e.key, "AUCTION") then
                add(RANK.AUCTION, "AUCTION", L.TASK_AUCTION)
            end
            told[id] = a.ends
        end
    end
    table.sort(out, pressing)
    if quiet then return {}, out end
    if not pref("notify") then
        ns.held = nil
        return {}, out
    end
    -- also with nothing new: a notice that waited for its card may be due now
    ns.Tell(out, nil, now)
    if #out == 0 then return {}, out end
    if ns.UpdateHud then ns.UpdateHud() end
    return out, out
end

-- At login the line in chat says what waits. A notice card comes on top of it only for what
-- cannot wait (an alt's mail about to run out); without the line, for everything that became
-- ready while the player was away, which nothing else would tell.
function ns.LoginNotice(found)
    if not pref("notify") or ns.paused then return {} end
    local list = {}
    for _, n in ipairs(found or {}) do
        if not pref("login") or n.key == "EXPIRE" then list[#list + 1] = n end
    end
    ns.Tell(list, { chat = false })
    return list
end

-- Once a session: marks of characters and cooldowns that are gone leave the list of what was told.
function ns.PruneAlerted()
    local told = ns.db.alerted or {}
    for id in pairs(told) do
        local keep = false
        for key, c in pairs(ns.db.chars) do
            if id:sub(1, #key + 1) == key .. ":" then
                local rest = id:sub(#key + 2)
                local cd = rest:gsub(":soon$", "")
                if rest == "RESTED" or rest == "MAIL" or rest == "AUCTION" or (c.cooldowns and c.cooldowns[cd]) then
                    keep = true
                    break
                end
            end
        end
        if not keep then told[id] = nil end
    end
end

-- Played time without the two lines the game prints in chat for it. The client has no
-- ChatFrame_DisplayTimePlayed to replace (its chat frames print from their own handler), so
-- the chat frames stop listening for the answer while we ask and listen again right after it.
local playedWait
local function playedDone()
    local frames = playedWait
    playedWait = nil
    for _, cf in ipairs(frames or {}) do cf:RegisterEvent("TIME_PLAYED_MSG") end
end
function ns.AskPlayed()
    if not RequestTimePlayed or playedWait or ns.paused then return end
    playedWait = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local cf = _G["ChatFrame" .. i]
        if type(cf) == "table" and cf.IsEventRegistered and cf.UnregisterEvent and cf:IsEventRegistered("TIME_PLAYED_MSG") then
            cf:UnregisterEvent("TIME_PLAYED_MSG")
            playedWait[#playedWait + 1] = cf
        end
    end
    RequestTimePlayed()
    -- no answer: the chat listens again anyway
    C_Timer.After(10, function() playedDone() end)
end
function ns.OnPlayed(total)
    -- on the next frame, when this answer went past the chat frames
    if playedWait then C_Timer.After(0, function() playedDone() end) end
    local c = ns.db.chars[ns.CharKey()]
    if c and tonumber(total) then c.played, c.playedAt = tonumber(total), time() end
end
-- A character's played time: the one played counts on from the last answer.
function ns.Played(c, key, now)
    if not (c and c.played) then return nil end
    if key == ns.CharKey() and c.playedAt then return c.played + math.max(0, (now or time()) - c.playedAt) end
    return c.played
end

local pending = false
local function soon()
    if pending then return end
    pending = true
    C_Timer.After(2, function()
        pending = false
        ns.Snapshot(true)
        if ns.Refresh then ns.Refresh() end
    end)
end

-- Once a session: the first look at this character, the tooltips and the minute's clock. first
-- is the game's word that this is a login. A module that was off then starts here when it is
-- switched on: nothing is said about what waited before, it is only marked.
function ns.Greet(first)
    if ns.greeted then return end
    ns.greeted = true
    local c = ns.db.chars[ns.CharKey()]
    if not c or not c.trainer then
        -- First time: count the trainer as visited now, so only new levels ask for it.
        c = ns.Snapshot()
        if c then c.trainer = UnitLevel("player") end
    end
    if first then
        ns.LoginSummary()
        -- What waits at login was just said; from here on only what changes is told.
        local _, found = ns.CheckAlerts(nil, true)
        C_Timer.After(5, function()
            ns.AskPlayed()
            ns.LoginNotice(found)
        end)
    elseif not (c and c.played) then
        -- a reload says nothing again; played time is asked only when it is not known
        C_Timer.After(5, function() ns.AskPlayed() end)
    end
    if RequestRaidInfo then RequestRaidInfo() end
    local S = ns.Skin
    if S and S.TipProvider then
        S.TipProvider("item", "Chores", function(id) return ns.TipSync("item", id) end)
        S.TipProvider("spell", "Chores", function(id) return ns.TipSync("spell", id) end)
    end
    local pruned
    C_Timer.NewTicker(60, function()
        if ns.paused then return end
        if not pruned then pruned = true; ns.PruneAlerted() end
        ns.CheckAlerts()
        ns.CheckNag()
        if ns.UpdateHud then ns.UpdateHud() end
    end)
    ns.nagAt = time()
    if ns.UpdateHud then ns.UpdateHud() end
end

-- The hub's switch stops the module at once: no snapshot, no alert, no icon on the screen.
function ns.Pause(on)
    ns.paused = on and true or false
    if ns.paused then ns.held = nil end
    if ns.UpdateHud then ns.UpdateHud() end
    if ns.paused or not ns.db then return end
    if ns.inWorld and not ns.greeted then
        ns.Snapshot()
        ns.Greet(false)
        ns.CheckAlerts(nil, true)
    end
    if ns.atBank then ns.ReadBank() end
    soon()
end

-- The saved variables may be broken or old: what is of another kind than the module writes goes
-- before anything reads it. A character stays whatever its fields are.
local CHAR_KIND = {
    table = { "cooldowns", "cdSpells", "cdProf", "cdNames", "cdTrade", "cdOther", "profs", "items", "bank",
              "reps", "auctions", "lockouts" },
    number = { "t", "level", "money", "free", "durability", "rested", "trainer", "hearth", "mailUntil",
               "mailItems", "cod", "played", "playedAt", "ilvl", "wk", "wkMoney", "wellRested" },
    string = { "name", "full", "realm", "faction", "class", "bind", "note" },
}
local function keepKind(t, kind, keyKind)
    for k, v in pairs(t) do
        if type(v) ~= kind or v ~= v or (keyKind and type(k) ~= keyKind) then t[k] = nil end
    end
end
function ns.CleanSaved()
    local db = ns.db
    for _, set in ipairs({ "chars", "off", "hidden", "alerted", "quiet", "mute", "skip" }) do
        if type(db[set]) ~= "table" then db[set] = {} end
    end
    keepKind(db.chars, "table", "string")
    keepKind(db.alerted, "number", "string")
    for _, set in ipairs({ "off", "hidden", "quiet", "mute", "skip" }) do keepKind(db[set], "boolean", "string") end
    for _, c in pairs(db.chars) do
        for kind, fields in pairs(CHAR_KIND) do
            for _, k in ipairs(fields) do
                if c[k] ~= nil and (type(c[k]) ~= kind or c[k] ~= c[k]) then c[k] = nil end
            end
        end
        for _, k in ipairs({ "cooldowns", "cdTrade" }) do if c[k] then keepKind(c[k], "number") end end
        for _, k in ipairs({ "items", "bank" }) do if c[k] then keepKind(c[k], "number", "number") end end
        for _, k in ipairs({ "cdProf", "cdNames" }) do if c[k] then keepKind(c[k], "string") end end
        if c.cdOther then keepKind(c.cdOther, "table", "number") end
        if c.reps then
            keepKind(c.reps, "table")
            for k, r in pairs(c.reps) do if type(r.r) ~= "number" then c.reps[k] = nil end end
        end
        for _, k in ipairs({ "profs", "lockouts" }) do
            local list = {}
            for _, x in ipairs(c[k] or {}) do
                if type(x) == "table" and type(x.name) == "string" then list[#list + 1] = x end
            end
            if c[k] then c[k] = list end
        end
        local a = c.auctions
        if a then
            for _, k in ipairs({ "active", "sold", "money", "t" }) do a[k] = tonumber(a[k]) or 0 end
            if type(a.ends) ~= "number" then a.ends = nil end
            if type(a.endsAll) ~= "table" then a.endsAll = nil else keepKind(a.endsAll, "number", "number") end
        end
    end
    local p = db.hudPoint
    if p ~= nil and not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
        and type(p[3]) == "number" and type(p[4]) == "number") then db.hudPoint = nil end
    for k, v in pairs(ns.DEFAULTS) do if type(db[k]) ~= type(v) then db[k] = nil end end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliChoresDB) ~= "table" then GulliChoresDB = {} end
        ns.db = GulliChoresDB
        ns.CleanSaved()
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        if ns.Skin.AuctionWatch then ns.Skin.AuctionWatch() end -- our searches wait for the game's own
        ns.MergeRealmless()
        ns.FixCooldowns()
        ns.HideGhosts()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "TRAINER_SHOW", "PLAYER_LEVEL_UP",
                             "UPDATE_PENDING_MAIL", "MAIL_CLOSED", "BAG_UPDATE_DELAYED", "PLAYER_UPDATE_RESTING",
                             "UPDATE_INVENTORY_DURABILITY", "TRADE_SKILL_CLOSE", "PLAYER_MONEY",
                             "MAIL_INBOX_UPDATE", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED",
                             "UPDATE_INSTANCE_INFO", "TIME_PLAYED_MSG", "SKILL_LINES_CHANGED",
                             "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
                             "AUCTION_HOUSE_SHOW", "OWNED_AUCTIONS_UPDATED", "UPDATE_FACTION",
                             "PLAYER_REGEN_ENABLED", "TRAIT_CONFIG_UPDATED" }) do
            self:RegisterEvent(e)
        end
        -- only the player's own casts: in a raid everybody's would call in here
        if self.RegisterUnitEvent then
            self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        else
            self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        end
        ns.Skin.ClosesWith("bank", function() ns.atBank = false end)
        return
    end
    if event == "TRADE_SKILL_SHOW" then ns.tradeOpen = true end
    if event == "TRADE_SKILL_CLOSE" then ns.tradeOpen = false end
    if event == "BANKFRAME_OPENED" then ns.atBank = true end
    if event == "PLAYER_ENTERING_WORLD" then ns.inWorld = true; ns.atBank = false end
    if ns.paused then return end
    if event == "PLAYER_LOGOUT" then
        -- the game has already let go of money and bags: keep the last snapshot as it is
        ns.leaving = true
        ns.Snapshot()
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spell = select(2, ...)
        if a1 ~= "player" or not ns.OnCast(spell) then return end
    end
    if event == "TRADE_SKILL_SHOW" or (event == "TRADE_SKILL_LIST_UPDATE" and ns.TradeOpen()) then ns.ReadTrade() end
    if event == "TIME_PLAYED_MSG" then ns.OnPlayed(a1); return end
    if event == "AUCTION_HOUSE_SHOW" then ns.AskAuctions(); return end
    if event == "OWNED_AUCTIONS_UPDATED" then ns.ReadAuctions(); if ns.Refresh then ns.Refresh() end; return end
    if event == "MAIL_INBOX_UPDATE" then ns.ReadMail(); if ns.Refresh then ns.Refresh() end; return end
    if event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
        -- away from the bank its slots read as empty: what was read there stays
        if ns.atBank then ns.ReadBank() end
        return
    end
    if event == "BAG_UPDATE_DELAYED" then
        ns.dirty.bags = true
        if ns.atBank then ns.ReadBank() end -- a stack put into the bank or taken out
    end
    if event == "UPDATE_FACTION" then ns.dirty.reps = true end
    if event == "TRAIT_CONFIG_UPDATED" then ns.ForgetTalents() end -- a Legacy talent taken or given back
    if event == "PLAYER_MONEY" or event == "BAG_UPDATE_DELAYED" or event == "UPDATE_INVENTORY_DURABILITY" then
        ns.QuickRead(event)
    end
    if event == "PLAYER_REGEN_ENABLED" and ns.alertWait then
        -- what a fight held back is told a moment after it
        ns.alertWait = nil
        C_Timer.After(1, function() ns.CheckAlerts(); if ns.UpdateHud then ns.UpdateHud() end end)
    end
    if event == "TRAINER_SHOW" then
        -- a profession trainer's window says nothing about the class spells
        local trade = IsTradeskillTrainer and IsTradeskillTrainer()
        if not trade then
            local c = ns.db.chars[ns.CharKey()] or ns.Snapshot()
            if c then c.trainer = UnitLevel("player") end
        end
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.dirty.bags, ns.dirty.reps = true, true
        ns.Greet((...) ~= true) -- a1 is isInitialLogin, the next one isReloadingUi
    end
    soon()
end)

SLASH_GULLICHORES1 = "/gch"
SLASH_GULLICHORES2 = "/gullichores"
SlashCmdList.GULLICHORES = function() ns.Toggle() end

function GulliChores_Toggle() ns.Toggle() end

-- For the modules that read the characters (Gulli Tooltip, Craft Profit, Mail). api 1; a new
-- field is optional for readers. CharKey: this character's key (its GUID since 1.18; kept for
-- older readers of GulliChoresDB). Chars(): every character as a new table each call: key, me,
-- name, full, realm, faction, class, level, items and bank (item id -> count, read only) and
-- profs ({ { line, skill } }). Readers use Chars, never GulliChoresDB.
GulliChores = { api = 1, CharKey = function() return ns.db and ns.CharKey() or nil end }
function GulliChores.Chars()
    local out = {}
    if not (ns.db and type(ns.db.chars) == "table") then return out end
    local me = ns.CharKey()
    for key, c in pairs(ns.db.chars) do
        if type(c) == "table" and not tostring(key):match("%-$") then
            local profs = {}
            for _, p in ipairs(type(c.profs) == "table" and c.profs or {}) do
                if type(p) == "table" and p.line then profs[#profs + 1] = { line = p.line, skill = p.skill or 0 } end
            end
            out[#out + 1] = { key = key, me = key == me, name = c.name, full = c.full or c.name, realm = c.realm,
                              faction = c.faction, class = c.class, level = c.level,
                              items = type(c.items) == "table" and c.items or {},
                              bank = type(c.bank) == "table" and c.bank or {}, profs = profs }
        end
    end
    return out
end

-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    login = "Interface\\Icons\\INV_Scroll_03",
    notify = "Interface\\Icons\\INV_Misc_Bell_01",
    alerts = "Interface\\Icons\\Ability_Warrior_BattleShout",
    toast = "Interface\\Icons\\INV_Misc_Note_01",
    sound = "Interface\\Icons\\INV_Misc_Drum_01",
    soonMin = "Interface\\Icons\\Spell_Nature_TimeStop",
    cardGap = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    nagMin = "Interface\\Icons\\INV_Misc_Note_05",
    hiddenAlerts = "Interface\\Icons\\Ability_Stealth",
    hud = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    showHidden = "Interface\\Icons\\Ability_Stealth",
    AUCTION = "Interface\\Minimap\\Tracking\\Auctioneer",
    EXPIRE = "Interface\\Icons\\INV_Letter_15",
    CD = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    TRAINER = "Interface\\Icons\\INV_Misc_Book_09",
    PROF = "Interface\\Icons\\Trade_Tailoring",
    MAIL = "Interface\\Icons\\INV_Letter_15",
    RESTED = "Interface\\Icons\\Spell_Nature_Sleep",
    REPAIR = "Interface\\Icons\\Trade_BlackSmithing",
    BAGS = "Interface\\Icons\\INV_Misc_Bag_08",
}

local function option(key, task)
    local get = task and function() return ns.db ~= nil and on(key) end
        or function() return ns.db ~= nil and pref(key) == true end
    local set = task and function(v) if ns.db then ns.SetTask(key, v) end end
        or function(v) if ns.db then ns.SetPref(key, v and true or false) end end
    return { label = L["OPT_" .. key:upper()], tip = L["TIP_" .. key:upper()], icon = ns.OPT_ICON[key], get = get, set = set }
end
ns.Option = option

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliChoresDB", keys = ns.DEFAULTS, also = { "off" } } } end,
        key = "Chores",
        icon = "Interface\\AddOns\\Gulli-Chores\\icon",
        slash = "/gch",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        tip = function() return ns.TipLines() end,
        frames = { { key = "ready", label = L.HUD_LABEL, icon = ns.OPT_ICON.hud,
                     get = function() return ns.db ~= nil and pref("hud") == true end,
                     set = function(v) if ns.db then ns.SetPref("hud", v and true or false); if ns.UpdateHud then ns.UpdateHud() end end end,
                     frame = function() return ns.HudFrame and ns.HudFrame() end } },
        move = function(on) if ns.MoveHud then ns.MoveHud(on) end end,
        reset = function() ns.Reset() end,
        pause = function(on) ns.Pause(on) end,
        options = { option("login"), option("notify"), option("EXPIRE", true), option("RESTED", true) },
    })
end
