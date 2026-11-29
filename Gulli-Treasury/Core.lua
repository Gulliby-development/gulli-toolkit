-- Treasury: a catalog of what the game gives outside the dungeons. Every profession recipe with
-- the slot of what it makes and where it comes from, what each reputation gives at each
-- standing, and a wish list of both. It only reads the game and sets map pins; it never buys,
-- learns or crafts anything.

local ADDON, ns = ...
local L = ns.L

ns.DEFAULTS = { filter = "all" }
ns.FILTERS = { "all", "miss", "can" }
ns.ICON = "Interface\\AddOns\\Gulli-Treasury\\icon"
local TI = "Interface\\Icons\\"
ns.LINE_ICON = {
    [171] = TI .. "Trade_Alchemy", [164] = TI .. "Trade_BlackSmithing", [333] = TI .. "Trade_Engraving",
    [202] = TI .. "Trade_Engineering", [165] = TI .. "Trade_LeatherWorking", [197] = TI .. "Trade_Tailoring",
    [185] = TI .. "INV_Misc_Food_15", [129] = TI .. "Spell_Holy_SealOfSacrifice", [186] = TI .. "Trade_Mining",
}
-- The kinds of a recipe's source, as Data.lua numbers them.
ns.KINDS = { "starter", "trainer", "vendor", "rep", "quest", "drop", "other" }
ns.KIND_ICON = {
    starter = TI .. "INV_Misc_Book_09", trainer = TI .. "INV_Misc_Book_11", vendor = TI .. "INV_Misc_Coin_02",
    rep = TI .. "INV_BannerPVP_02", quest = "Interface\\GossipFrame\\AvailableQuestIcon",
    drop = TI .. "INV_Misc_Bag_10", other = TI .. "INV_Misc_QuestionMark",
}
ns.SLOT_ICON = {
    head = TI .. "INV_Helmet_03", neck = TI .. "INV_Jewelry_Necklace_07", shoulder = TI .. "INV_Shoulder_09",
    back = TI .. "INV_Misc_Cape_02", chest = TI .. "INV_Chest_Chain_05", wrist = TI .. "INV_Bracer_07",
    hands = TI .. "INV_Gauntlets_05", waist = TI .. "INV_Belt_03", legs = TI .. "INV_Pants_06",
    feet = TI .. "INV_Boots_05", finger = TI .. "INV_Jewelry_Ring_03", trinket = TI .. "INV_Jewelry_Talisman_07",
    weapon = TI .. "INV_Sword_04", twohand = TI .. "INV_Axe_09", offhand = TI .. "INV_Shield_06",
    ranged = TI .. "INV_Weapon_Bow_07", ammo = TI .. "INV_Ammo_Arrow_02", bag = TI .. "INV_Misc_Bag_08",
    shirt = TI .. "INV_Shirt_White_01", use = TI .. "INV_Potion_54", mat = TI .. "INV_Fabric_Linen_01",
    misc = TI .. "INV_Misc_Gear_01",
}
-- What an enchant gives (Data.fx, written by the generator from its English name): the game
-- shows every enchant with the same picture, so each effect has one here.
ns.ENCHANTING = 333
ns.FX_ICON = {
    agility = TI .. "Spell_Holy_BlessingOfAgility", stamina = TI .. "Spell_Holy_WordFortitude",
    strength = TI .. "Spell_Holy_BlessingOfStrength", intellect = TI .. "Spell_Holy_MagicalSentry",
    spirit = TI .. "Spell_Holy_DivineSpirit", stats = TI .. "Spell_Nature_Regeneration",
    mana = TI .. "Spell_Frost_ManaRecharge", fire_res = TI .. "Spell_Fire_FireArmor",
    frost_res = TI .. "Spell_Frost_FrostWard", nature_res = TI .. "Spell_Nature_ResistNature",
    shadow_res = TI .. "Spell_Shadow_AntiShadow", resist = TI .. "Spell_Frost_WizardMark",
    fire = TI .. "Spell_Fire_FlameBolt", frost = TI .. "Spell_Frost_FrostBolt02",
    shadow = TI .. "Spell_Shadow_ShadowBolt", holy = TI .. "Spell_Holy_HolyBolt",
    arcane = TI .. "Spell_Nature_WispSplode", nature = TI .. "Spell_Nature_Lightning",
    healing = TI .. "Spell_Holy_FlashHeal", spell = TI .. "Spell_Holy_MindVision",
    crusader = TI .. "Spell_Holy_HolySmite", fiery = TI .. "Spell_Fire_Immolation",
    icy = TI .. "Spell_Frost_FrostShock", lifesteal = TI .. "Spell_Shadow_LifeDrain",
    unholy = TI .. "Spell_Shadow_CurseOfMannoroth", slay = TI .. "Ability_Hunter_BeastSoothe",
    crit = TI .. "Ability_CriticalStrike", speed = TI .. "Ability_Rogue_Sprint",
    haste = TI .. "Spell_Nature_BloodLust", skinning = TI .. "INV_Misc_Pelt_Wolf_01",
    mining = TI .. "Trade_Mining", herbalism = TI .. "Trade_Herbalism", fishing = TI .. "Trade_Fishing",
    riding = TI .. "Spell_Nature_Swiftness", threat = TI .. "Spell_Nature_Reincarnation",
    stealth = TI .. "Ability_Stealth", subtlety = TI .. "Ability_Rogue_Feint",
    dodge = TI .. "Spell_Nature_Invisibilty", absorb = TI .. "Spell_Shadow_AntiMagicShell",
    deflect = TI .. "Ability_Parry", block = TI .. "Ability_Defend", armor = TI .. "Ability_Warrior_DefensiveStance",
    strike = TI .. "Ability_Warrior_SavageBlow",
}
-- The skill tiers a slot's recipes are shown in, highest first: { key, the first skill of it }.
ns.TIERS = { { key = "master", from = 301 }, { key = "artisan", from = 226 }, { key = "expert", from = 151 },
             { key = "journeyman", from = 76 }, { key = "apprentice", from = 1 } }
-- What a reputation item is (Data.lua's letters).
ns.ITEM_KIND = { r = "recipe", m = "mount", p = "pet", t = "toy", g = "gear", b = "bag", o = "other" }
-- Reputation earned at the start of each standing, counted from Neutral.
ns.REP_AT = { [4] = 0, [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
-- States that mean the character has it already.
ns.GOT = { known = true, have = true }

-- Game API wrappers -----------------------------------------------------------------------------

local CI = C_Item or {}
local MAP = C_Map or {}

local function readable(v) return not (issecretvalue and issecretvalue(v)) end

local function spellName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then name = GetSpellInfo(id) end
    return (type(name) == "string" and name ~= "") and name or nil
end
local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellTexture then return GetSpellTexture(id) end
end
local function itemCount(id)
    return (CI.GetItemCount and CI.GetItemCount(id, true)) or 0
end
-- skill line -> { rank, cap, name, icon } for the professions the character has.
local function professions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local list = { GetProfessions() } -- may hold gaps
        for i = 1, 6 do
            local p = list[i]
            if p then
                local name, icon, rank, cap, _, _, line = GetProfessionInfo(p)
                if line and (rank or 0) > 0 then out[line] = { rank, cap or rank, name, icon } end
            end
        end
    end
    local T = C_TradeSkillUI
    if T and T.GetProfessionInfoBySkillLineID then
        for _, line in ipairs(ns.Data.lines) do
            if not out[line] then
                local ok, i = pcall(T.GetProfessionInfoBySkillLineID, line)
                if ok and type(i) == "table" and (i.skillLevel or 0) > 0 then
                    out[line] = { i.skillLevel, i.maxSkillLevel or i.skillLevel, i.professionName }
                end
            end
        end
    end
    return out
end
local function lineName(line)
    local T = C_TradeSkillUI
    if T and T.GetTradeSkillDisplayName then
        local ok, name = pcall(T.GetTradeSkillDisplayName, line)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return L["PROF_" .. line]
end
-- Does the game say the character knows this recipe (only asked for a profession it has).
local function recipeLearned(spell)
    local T = C_TradeSkillUI
    if T and T.GetRecipeInfo then
        local ok, info = pcall(T.GetRecipeInfo, spell)
        if ok and type(info) == "table" then return info.learned == true end
    end
    if IsPlayerSpell then return IsPlayerSpell(spell) == true end
    if IsSpellKnown then return IsSpellKnown(spell) == true end
    return false
end
-- reaction (1..8), reputation earned, name; nil for a faction the character never met.
local function faction(id)
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, d = pcall(R.GetFactionDataByID, id)
        if ok and type(d) == "table" and type(d.reaction) == "number" and d.reaction > 0 then
            return d.reaction, d.currentStanding or 0, d.name
        end
        return nil
    end
    if GetFactionInfoByID then
        local name, _, standing, _, _, value = GetFactionInfoByID(id)
        if name and standing then return standing, value or 0, name end
    end
end
local function currency(id)
    local C = C_CurrencyInfo
    if C and C.GetCurrencyInfo then
        local ok, i = pcall(C.GetCurrencyInfo, id)
        if ok and type(i) == "table" then return i.quantity or 0, i.name, i.iconFileID end
    end
    return 0
end
local function itemLink(id)
    local _, link
    if CI.GetItemInfo then _, link = CI.GetItemInfo(id)
    elseif GetItemInfo then _, link = GetItemInfo(id) end
    return type(link) == "string" and link or nil
end
local function spellLink(id)
    local link
    if C_Spell and C_Spell.GetSpellLink then link = C_Spell.GetSpellLink(id)
    elseif GetSpellLink then link = GetSpellLink(id) end
    return type(link) == "string" and link or nil
end
local function side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Horde" and "H") or (f == "Alliance" and "A") or ""
end
local function now() return GetTime and GetTime() or 0 end

-- Characters ------------------------------------------------------------------------------------

local function liveRealm()
    local r = GetRealmName and GetRealmName()
    if type(r) == "string" and r ~= "" then return r end
end
local function savedRealm(chars, name)
    local found
    for key in pairs(chars or {}) do
        local n, r = key:match("^(.-)%-(.+)$")
        if n == name then
            if found and found ~= r then return nil end
            found = r
        end
    end
    return found
end
-- This character's realm: the game's, else the one saved for this name, else the last one seen.
function ns.Realm()
    local realm = liveRealm()
    if realm then
        if ns.db then ns.db.realm = realm end
        return realm
    end
    return ns.db and (savedRealm(ns.db.chars, UnitName("player")) or ns.db.realm) or nil
end
function ns.CharKey()
    return (UnitName("player") or "?") .. "-" .. (ns.Realm() or "")
end
-- Moves an entry saved with an empty realm ("Name-") onto that name's realm.
function ns.MergeRealmless()
    local chars = ns.db and ns.db.chars
    if not chars then return end
    ns.Realm()
    local moves = {}
    for key in pairs(chars) do
        local name = key:match("^(.-)%-$")
        local realm = name and (savedRealm(chars, name) or ns.db.realm)
        if realm then moves[#moves + 1] = { key, name .. "-" .. realm } end
    end
    for _, m in ipairs(moves) do
        local c, other = chars[m[1]], chars[m[2]]
        if other then
            for line, rank in pairs(c.skills or {}) do
                if (other.skills[line] or 0) < rank then other.skills[line] = rank end
            end
            for spell in pairs(c.known or {}) do other.known[spell] = true end
        else
            chars[m[2]] = c
        end
        chars[m[1]] = nil
    end
end
-- This character's saved entry: its professions and the recipes the game said it knows.
function ns.Me()
    local chars = ns.db.chars
    local key = ns.CharKey()
    local c = chars[key]
    if not c then
        c = { skills = {}, known = {} }
        chars[key] = c
    end
    c.name = UnitName("player")
    c.class = select(2, UnitClass("player"))
    return c, key
end

-- What the game says now, kept until an event says it changed -------------------------------------

ns.cache = {}
function ns.Invalidate() ns.cache = {} end
function ns.Cached(key, fn)
    local v = ns.cache[key]
    if v == nil then
        v = fn()
        ns.cache[key] = v
    end
    return v
end

function ns.Professions()
    return ns.Cached("profs", function()
        local p = professions()
        if ns.db then
            local me = ns.Me()
            me.skills = {}
            for line, v in pairs(p) do me.skills[line] = v[1] end
        end
        return p
    end)
end
function ns.Rank(line)
    local p = ns.Professions()[line]
    return p and p[1] or 0
end
function ns.LineName(line) return lineName(line) end

function ns.Learned(spell)
    local known = ns.Cached("known", function() return {} end)
    local v = known[spell]
    if v == nil then
        -- what the game said once stays: it answers only after the profession window was open
        local me = ns.db and ns.Me()
        v = recipeLearned(spell) or (me ~= nil and me.known[spell] == true)
        known[spell] = v
        if v and me then me.known[spell] = true end
    end
    return v
end
-- Another character of the account that knows the recipe: its name, or nil.
function ns.AltKnows(spell)
    local mine = ns.CharKey()
    for key, c in pairs(ns.db and ns.db.chars or {}) do
        if key ~= mine and not key:match("%-$") and c.known and c.known[spell] then
            return c.name or key:match("^(.-)%-") or key, c.class
        end
    end
end

-- A faction's standing: { reaction, earned, name, met }.
function ns.Standing(id)
    return ns.Cached("f" .. id, function()
        local reaction, earned, name = faction(id)
        local row = ns.factionRow[id]
        return { reaction = reaction or 4, earned = earned or 0, met = reaction ~= nil,
                 name = name or (row and row[2]) or ("#" .. id) }
    end)
end
function ns.StandingName(n)
    local g = _G["FACTION_STANDING_LABEL" .. n]
    return (type(g) == "string" and g ~= "") and g or L["ST" .. n]
end
function ns.Currency(id)
    return ns.Cached("c" .. id, function()
        local have, name, icon = currency(id)
        return { have = have, name = name, icon = icon }
    end)
end

-- Items -----------------------------------------------------------------------------------------

ns.ASK_AGAIN = 30
ns.asked, ns.failed = {}, {}
function ns.Ask(id)
    if not id or id <= 0 or ns.failed[id] or not CI.RequestLoadItemDataByID then return end
    local at = ns.asked[id]
    if at and now() - at < ns.ASK_AGAIN then return end
    ns.asked[id] = now()
    CI.RequestLoadItemDataByID(id)
end
function ns.ItemName(id)
    local name = CI.GetItemNameByID and CI.GetItemNameByID(id)
    if name then return name end
    ns.Ask(id)
    local names = ns.Data.names
    if names[id] then return names[id] end
    if ns.failed[id] then return L.ITEM_ID:format(id) end
    return "..."
end
function ns.OnItemInfo(id, success)
    if not (id and ns.asked[id]) then return false end
    if success == false then ns.failed[id] = true end
    return true
end
function ns.ItemIcon(id)
    return (CI.GetItemIconByID and CI.GetItemIconByID(id)) or TI .. "INV_Misc_QuestionMark"
end
function ns.ItemQuality(id)
    return (CI.GetItemQualityByID and CI.GetItemQualityByID(id)) or 1
end

-- The data, indexed -------------------------------------------------------------------------------

-- r = { spell, item, count, learn, yellow, grey, slot, kind, ref, line, reagents = { { id, n } } }
local function index()
    local D = ns.Data
    ns.bySpell, ns.repAll, ns.repRows, ns.factionRow, ns.lineRows = {}, {}, {}, {}, {}
    for _, line in ipairs(D.lines) do
        local rows = {}
        for _, raw in ipairs(D.recipes[line] or {}) do
            local r = { spell = raw[1], item = raw[2], count = raw[3], learn = raw[4], yellow = raw[5],
                        grey = raw[6], slot = D.slots[raw[7]], kind = ns.KINDS[raw[8]], ref = raw[9],
                        line = line, reagents = {} }
            for i = 10, #raw, 2 do r.reagents[#r.reagents + 1] = { raw[i], raw[i + 1] } end
            rows[#rows + 1] = r
            ns.bySpell[r.spell] = r
        end
        table.sort(rows, function(a, b)
            if a.learn ~= b.learn then return a.learn > b.learn end
            return a.spell < b.spell
        end)
        ns.lineRows[line] = rows
    end
    -- line 0: every profession at once, for looking a thing up without knowing who makes it
    local all = {}
    for _, line in ipairs(D.lines) do
        for _, r in ipairs(ns.lineRows[line]) do all[#all + 1] = r end
    end
    table.sort(all, function(a, b)
        if a.learn ~= b.learn then return a.learn > b.learn end
        return a.spell < b.spell
    end)
    ns.lineRows[0] = all
    for _, f in ipairs(D.factions) do
        ns.factionRow[f[1]] = f
        local rows = {}
        for _, raw in ipairs(D.rep[f[1]] or {}) do
            local e = { item = raw[1], standing = raw[2], cost = raw[3], cur = raw[4], npc = raw[5],
                        kind = ns.ITEM_KIND[raw[6]] or "other", slot = D.slots[raw[7]], line = raw[8],
                        spell = raw[9], faction = f[1], side = f[3] }
            rows[#rows + 1] = e
            ns.repAll[e.item] = ns.repAll[e.item] or {}
            table.insert(ns.repAll[e.item], e)
        end
        ns.repRows[f[1]] = rows
    end
end

-- The faction entry of an item for this character: a faction of its side, the lowest standing
-- first (the two trade camps sell the same patterns, each to its side).
function ns.Entry(item)
    local best, mine = nil, side()
    for _, e in ipairs(ns.repAll[item] or {}) do
        if e.side == "" or mine == "" or e.side == mine then
            if not best or e.standing < best.standing then best = e end
        end
    end
    return best
end

function ns.RecipeName(r)
    local name = spellName(r.spell)
    if name then return name end
    if r.item > 0 then return ns.ItemName(r.item) end
    return "#" .. r.spell
end
function ns.RecipeIcon(r)
    if r.item > 0 then return ns.ItemIcon(r.item) end
    local fx = ns.Data.fx and ns.Data.fx[r.spell]
    return (fx and ns.FX_ICON[fx]) or spellIcon(r.spell) or ns.LINE_ICON[r.line]
end

-- An enchant: a recipe of Enchanting that makes no item.
function ns.IsEnchant(r) return r.item == 0 and r.line == ns.ENCHANTING end

-- "Enchant Bracer - Minor Health" in two parts: what it gives and the words before it, which
-- every enchant of a slot repeats. The client's languages part them with a dash, a colon or
-- brackets; a name with none of them comes back whole.
function ns.NameParts(name)
    name = tostring(name or "")
    local a, b = name:match("^(.-)%s+%-%s+(.+)$")
    if not a then a, b = name:match("^(.-):%s+(.+)$") end
    if not a then a, b = name:match("^(.-)%s*%((.+)%)%s*$") end
    if a and a ~= "" and b ~= "" then return b, a end
    return name, nil
end

-- The beginning most enchants of a list share ("Enchant Bracer"): the list's head says it already.
function ns.MainPrefix(rows)
    local n, best, top = {}, nil, 0
    for _, r in ipairs(rows) do
        if ns.IsEnchant(r) then
            local _, prefix = ns.NameParts(ns.RecipeName(r))
            if prefix then
                n[prefix] = (n[prefix] or 0) + 1
                if n[prefix] > top then best, top = prefix, n[prefix] end
            end
        end
    end
    return best
end

-- A recipe's name for a row: an enchant without the repeated beginning. `main` is the
-- beginning its list shares (ns.MainPrefix): an enchant that begins another way keeps the words
-- that differ as the second value ("Off-Hand" among the shield enchants). Without a list of
-- one slot (main == false) the second value is the slot's name.
function ns.ShortName(r, main)
    local name = ns.RecipeName(r)
    if not ns.IsEnchant(r) then return name, nil end
    local rest, prefix = ns.NameParts(name)
    if not prefix then return name, nil end
    if main == false or main == nil then return rest, L["SLOT_" .. r.slot:upper()] end
    if prefix == main then return rest, nil end
    -- the words of this beginning that the shared one does not start with
    local own, shared = {}, {}
    for w in main:gmatch("%S+") do shared[#shared + 1] = w end
    local i, same = 0, true
    for w in prefix:gmatch("%S+") do
        i = i + 1
        if same and shared[i] == w then else same = false; own[#own + 1] = w end
    end
    return rest, (#own > 0) and table.concat(own, " ") or prefix
end

-- A link for the chat: the made item's, an enchant's spell, a reputation item's own.
function ns.LinkOf(x)
    if x.reagents then
        if x.item > 0 then return itemLink(x.item) end
        return spellLink(x.spell)
    end
    return itemLink(x.item)
end
-- Puts the link into the open chat box (Shift-click on a row). The retail client links through
-- ChatFrameUtil.InsertLink, an older one through ChatEdit_InsertLink.
function ns.LinkToChat(x)
    local link = ns.LinkOf(x)
    if not link then return false end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) ~= false end
    if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) ~= false end
    return false
end

-- Lowercase for a search, Cyrillic too (string.lower knows only Latin).
function ns.Fold(s)
    s = tostring(s or ""):lower()
    s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end)
    s = s:gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end)
    return s
end
-- Every word of the search is somewhere in the text.
function ns.Matches(text, find)
    if not find or find == "" then return true end
    text = ns.Fold(text)
    for word in ns.Fold(find):gmatch("%S+") do
        if not text:find(word, 1, true) then return false end
    end
    return true
end

-- Recipes ---------------------------------------------------------------------------------------

-- The faction entry a recipe's pattern asks for, or nil.
function ns.RecipeRep(r)
    return r.kind == "rep" and ns.Entry(r.ref) or nil
end

-- A recipe for this character: known, alt (the profession is on another character that knows
-- it), noprof, skill (learn), rep (the entry), can (a trainer or a vendor has it now) or hunt
-- (a drop, a quest or unknown: nothing to wait for).
function ns.RecipeState(r)
    local rank = ns.Rank(r.line)
    if rank <= 0 then
        local who, class = ns.AltKnows(r.spell)
        if who then return "alt", who, class end
        return "noprof"
    end
    if r.kind == "starter" or ns.Learned(r.spell) then return "known" end
    if rank < r.learn then return "skill", r.learn end
    local e = ns.RecipeRep(r)
    if e then
        if ns.Standing(e.faction).reaction < e.standing then return "rep", e end
        return "can"
    end
    if r.kind == "trainer" or r.kind == "vendor" then return "can" end
    return "hunt"
end

local function passes(state, filter)
    if filter == "miss" then return not ns.GOT[state] end
    if filter == "can" then return state == "can" end
    return true
end

-- The recipes of a profession (line 0: of every profession). opts: slot (a key of Data.slots), filter (ns.FILTERS), find.
-- Returns the rows (each with state, arg) and the count of each slot before the slot filter.
function ns.Recipes(line, opts)
    opts = opts or {}
    local out, slots, total = {}, {}, 0
    for _, r in ipairs(ns.lineRows[line] or {}) do
        local state, arg, arg2 = ns.RecipeState(r)
        if passes(state, opts.filter) and ns.Matches(ns.RecipeName(r), opts.find) then
            slots[r.slot] = (slots[r.slot] or 0) + 1
            total = total + 1
            if not opts.slot or opts.slot == r.slot then
                r.state, r.arg, r.arg2 = state, arg, arg2
                out[#out + 1] = r
            end
        end
    end
    return out, slots, total
end

-- How a list of recipes is cut into blocks (owner's OK of 2026-11-29): by slot while every slot
-- shows; one slot of one profession by skill tier; one slot of every profession, and a search
-- (it looks through every profession), by profession.
function ns.BlockMode(line, slot, find)
    if find and find ~= "" then return "line" end
    if not slot then return "slot" end
    return line == 0 and "line" or "tier"
end
function ns.TierOf(learn)
    for _, t in ipairs(ns.TIERS) do
        if learn >= t.from then return t.key end
    end
    return ns.TIERS[#ns.TIERS].key
end
-- The rows in blocks: { { kind (the mode), key, rows, known, from, to (a tier's skills) }, ... }
-- in window order; `first` (a profession) leads the blocks by profession. The rows keep their
-- order inside a block.
function ns.RecipeBlocks(rows, mode, first)
    local by, order = {}, {}
    if mode == "slot" then
        for _, key in ipairs(ns.Data.slots) do order[#order + 1] = key end
    elseif mode == "line" then
        if first and first ~= 0 then order[1] = first end
        for _, line in ipairs(ns.Data.lines) do
            if line ~= first then order[#order + 1] = line end
        end
    else
        for i, t in ipairs(ns.TIERS) do
            order[i] = t.key
            by[t.key] = { kind = mode, key = t.key, rows = {}, known = 0, from = t.from,
                          to = ns.TIERS[i - 1] and ns.TIERS[i - 1].from - 1 or nil }
        end
    end
    for _, r in ipairs(rows) do
        local key = (mode == "slot" and r.slot) or (mode == "line" and r.line) or ns.TierOf(r.learn)
        local b = by[key]
        if not b then
            b = { kind = mode, key = key, rows = {}, known = 0 }
            by[key] = b
        end
        b.rows[#b.rows + 1] = r
        if ns.GOT[r.state] then b.known = b.known + 1 end
    end
    local out = {}
    for _, key in ipairs(order) do
        if by[key] and #by[key].rows > 0 then out[#out + 1] = by[key] end
    end
    return out
end

-- The slots a profession's list has, in window order: { { key, count }, ... }.
function ns.SlotList(slots)
    local out = {}
    for _, key in ipairs(ns.Data.slots) do
        if slots[key] then out[#out + 1] = { key = key, count = slots[key] } end
    end
    return out
end

-- Who sells a pattern to this character: names of the vendors of its side.
function ns.Vendors(pattern)
    local out, mine = {}, side()
    for _, who in ipairs(ns.Data.pat[pattern] or {}) do
        local name, s = who:match("^(.*)|(%a+)$")
        if name and (s == "AH" or mine == "" or s:find(mine, 1, true)) then out[#out + 1] = name end
    end
    return out
end

-- Where a recipe comes from: { kind, who, npc (a key of Data.npc), faction, standing, cost, cur }.
function ns.Source(r)
    local src = { kind = r.kind }
    if r.kind == "trainer" then
        src.cost = r.ref
    elseif r.kind == "vendor" then
        local v = ns.Vendors(r.ref)
        src.who, src.npc = v[1], v[1]
        src.more = #v - 1
    elseif r.kind == "rep" then
        local e = ns.Entry(r.ref)
        if e then
            src.faction, src.standing, src.cost, src.cur, src.npc = e.faction, e.standing, e.cost, e.cur, e.npc
            local n = ns.Data.npc[e.npc]
            src.who = n and n[1] ~= "" and n[1] or nil
        end
    end
    if src.npc and not ns.Data.npc[src.npc] then src.npc = nil end
    return src
end

-- The lines under the game's tooltip of a recipe: its skill levels (the window has no skill
-- filter: the levels show on the mouse).
function ns.SkillLines(r)
    local out = { { L.TIP_LEARN, tostring(r.learn) } }
    if r.yellow > 0 and r.grey > 0 then
        out[#out + 1] = { L.TIP_COLORS, L.TIP_COLORS_V:format(r.yellow, math.floor((r.yellow + r.grey) / 2), r.grey) }
    end
    local rank = ns.Rank(r.line)
    if rank > 0 then out[#out + 1] = { L.TIP_YOURS, tostring(rank) } end
    return out
end

-- Reputations -----------------------------------------------------------------------------------

-- An item of a faction for this character: known (its recipe), have (in the bags or the bank),
-- rep (the standing is short), noprof (a pattern of a profession the character lacks),
-- cost (the currency is short) or can.
function ns.RepState(e)
    if e.spell > 0 then
        local r = ns.bySpell[e.spell]
        if ns.Rank(e.line) > 0 and (ns.Learned(e.spell) or (r and r.kind == "starter")) then return "known" end
    elseif itemCount(e.item) > 0 then
        return "have"
    end
    local st = ns.Standing(e.faction)
    if st.reaction < e.standing then return "rep" end
    if e.spell > 0 and ns.Rank(e.line) <= 0 then return "noprof" end
    if e.cur > 0 and e.cost > ns.Currency(e.cur).have then return "cost" end
    return "can"
end

-- How the factions are grouped and ordered (owner's request of 2026-11-29): the favourites on
-- top with a star (the trade camp is one until the player takes the star away), then the
-- factions that sell recipes, the other ones of the world, the battlegrounds' and the cities';
-- inside a group the one for the highest level first.
ns.FACTION_GROUPS = { "fav", "craft", "world", "pvp", "city" }
ns.MAIN_FACTIONS = { [2586] = true, [2587] = true }       -- the trade camps (Craftsman's Writs)
ns.PVP_FACTIONS = { [729] = true, [730] = true, [509] = true, [510] = true, [889] = true, [890] = true,
                    [2798] = true, [2799] = true }        -- Alterac, Arathi, Warsong, Darkspear Islands
ns.CRAFT_MIN = 3                                          -- recipes that make a faction a crafting one
-- The level a faction is worked on at, where the data cannot tell (an estimate, only for the order).
ns.FACTION_LEVEL = { [609] = 60, [529] = 60, [576] = 60, [589] = 60, [2765] = 60, [2747] = 60,
                     [87] = 45, [21] = 45, [92] = 35, [93] = 35, [470] = 25 }

-- A faction's level for the order: the table's, else from the skill of the recipes it sells
-- (300 is level 60), else the top level of the zone its vendor stands in.
function ns.FactionLevel(id)
    if ns.FACTION_LEVEL[id] then return ns.FACTION_LEVEL[id] end
    local top, zone = 0, 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        local r = e.spell > 0 and ns.bySpell[e.spell]
        if r and r.learn > top then top = r.learn end
        local n = ns.Data.npc[e.npc]
        if zone == 0 and n and n[2] > 0 and MAP.GetMapLevels then
            local _, _, _, max = MAP.GetMapLevels(n[2])
            if type(max) == "number" then zone = max end
        end
    end
    if top > 0 then return math.min(60, math.ceil(top / 5)) end
    return zone
end

function ns.FactionGroup(id)
    if ns.IsFav(id) then return "fav" end
    if ns.PVP_FACTIONS[id] then return "pvp" end
    local row = ns.factionRow[id]
    if row and row[4] == "city" then return "city" end
    local recipes = 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        if e.spell > 0 then recipes = recipes + 1 end
    end
    return (ns.MAIN_FACTIONS[id] or recipes >= ns.CRAFT_MIN) and "craft" or "world"
end

-- The star: the player's own choice, else the trade camp.
function ns.IsFav(id)
    local v = ns.db and ns.db.fav and ns.db.fav[id]
    if v ~= nil then return v end
    return ns.MAIN_FACTIONS[id] == true
end
function ns.SetFav(id, on)
    ns.db.fav = ns.db.fav or {}
    ns.db.fav[id] = on and true or false
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

-- The factions of the player's side, in window order (ns.FACTION_GROUPS, the highest level
-- first), each with its standing and how many of its items can be taken now.
function ns.Factions()
    return ns.Cached("factions", function()
        local out, mine = {}, side()
        local place = {}
        for i, g in ipairs(ns.FACTION_GROUPS) do place[g] = i end
        for i, f in ipairs(ns.Data.factions) do
            if f[3] == "" or mine == "" or f[3] == mine then
                local st = ns.Standing(f[1])
                local can, n = 0, 0
                for _, e in ipairs(ns.repRows[f[1]]) do
                    n = n + 1
                    if ns.RepState(e) == "can" then can = can + 1 end
                end
                out[#out + 1] = { id = f[1], name = st.name, group = ns.FactionGroup(f[1]), reaction = st.reaction,
                                  earned = st.earned, met = st.met, count = n, can = can,
                                  level = ns.FactionLevel(f[1]), fav = ns.IsFav(f[1]), at = i }
            end
        end
        table.sort(out, function(a, b)
            if a.group ~= b.group then return place[a.group] < place[b.group] end
            if a.level ~= b.level then return a.level > b.level end
            if a.count ~= b.count then return a.count > b.count end
            return a.at < b.at
        end)
        return out
    end)
end

-- How far a standing's bar is filled, 0..1.
function ns.StandingShare(reaction, earned)
    local from, to = ns.REP_AT[reaction], ns.REP_AT[reaction + 1]
    if not from then return reaction < 4 and 0 or 1 end
    if not to then return 1 end
    return math.max(0, math.min(1, (earned - from) / (to - from)))
end

-- What a faction gives, standing by standing. opts: filter, find, line (only the patterns of
-- that profession; 0 only what is no pattern). Returns the list for the window (a `head` per
-- standing with its band: open, next with `need` reputation, or closed; then its items; one
-- `here` line after the last open standing), the professions its patterns are of
-- ({ line, count }) and the count shown.
function ns.Ladder(id, opts)
    opts = opts or {}
    local st = ns.Standing(id)
    local bands, lines, shown = {}, {}, 0
    for _, e in ipairs(ns.repRows[id] or {}) do
        e.state = ns.RepState(e)
        if passes(e.state, opts.filter) and ns.Matches(ns.ItemName(e.item), opts.find) then
            lines[e.line] = (lines[e.line] or 0) + 1
            if opts.line == nil or opts.line == e.line then
                local b = bands[e.standing]
                if not b then
                    b = {}
                    bands[e.standing] = b
                end
                b[#b + 1] = e
                shown = shown + 1
            end
        end
    end
    local out, marked = {}, false
    for standing = 4, 8 do
        local b = bands[standing]
        if standing > st.reaction and not marked then
            marked = true
            out[#out + 1] = { here = true, reaction = st.reaction, earned = st.earned }
        end
        if b then
            local band = (standing <= st.reaction and "open") or (standing == st.reaction + 1 and "next") or "closed"
            local need = math.max(0, (ns.REP_AT[standing] or 0) - st.earned)
            out[#out + 1] = { head = standing, band = band, need = need, count = #b }
            for _, e in ipairs(b) do out[#out + 1] = e end
        end
    end
    local profs = {}
    for _, line in ipairs(ns.Data.lines) do
        if lines[line] then profs[#profs + 1] = { line = line, count = lines[line] } end
    end
    if lines[0] and #profs > 0 then profs[#profs + 1] = { line = 0, count = lines[0] } end
    return out, profs, shown
end

-- Places ----------------------------------------------------------------------------------------

-- Where an NPC of the data stands: { who, map (a uiMapID) or zone (an area's name), x, y }.
function ns.Spot(key)
    local n = key and ns.Data.npc[key]
    if not n then return nil end
    local spot = { who = n[1], x = n[3], y = n[4] }
    if n[2] > 0 then
        spot.map = n[2]
        local info = MAP.GetMapInfo and MAP.GetMapInfo(n[2])
        spot.zone = info and info.name or nil
    else
        local name = MAP.GetAreaInfo and MAP.GetAreaInfo(-n[2])
        spot.zone = (type(name) == "string" and name ~= "") and name or nil
    end
    return spot
end

-- Opens the world map, out of combat only, through the game's own event (an addon's own
-- OpenWorldMap taints the map's pins).
function ns.OpenMap(id)
    if not id or (InCombatLockdown and InCombatLockdown()) then return false end
    if MAP.OpenWorldMap then
        MAP.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    else
        return false
    end
    if ns.BehindMap then ns.BehindMap() end
    return true
end

local KALIMDOR, EASTERN, COSMIC = 1414, 1415, 946
local mapOfZone
function ns.SetPin(spot, open)
    if not (spot and MAP.SetUserWaypoint and UiMapPoint) then return false end
    local id = spot.map
    if not id and spot.zone and MAP.GetMapChildrenInfo then
        if not mapOfZone then
            mapOfZone = {}
            for _, c in ipairs({ KALIMDOR, EASTERN, COSMIC }) do
                for _, m in ipairs(MAP.GetMapChildrenInfo(c, nil, true) or {}) do
                    if m.name and not mapOfZone[m.name] then mapOfZone[m.name] = m.mapID end
                end
            end
        end
        id = mapOfZone[spot.zone]
    end
    if not id then return false end
    MAP.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, spot.x / 100, spot.y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    if TomTom and TomTom.AddWaypoint then
        TomTom:AddWaypoint(id, spot.x / 100, spot.y / 100, { title = spot.who, from = "Gulli-Treasury" })
    end
    if open then ns.OpenMap(id) end
    return true
end

function ns.WowheadURL(kind, id)
    return "https://www.wowhead.com/forever/" .. kind .. "=" .. id
end

-- The wish list ---------------------------------------------------------------------------------
-- A wish is a recipe ("s<spell>") or a reputation item ("i<item>"); a pattern a faction sells
-- is the wish of its recipe, so it is one wish from either page.

function ns.WishKey(x)
    if x.spell and x.spell > 0 then return "s" .. x.spell end
    return "i" .. x.item
end
function ns.Wished(x) return ns.cdb ~= nil and ns.cdb.want[ns.WishKey(x)] ~= nil end
function ns.SetWish(x, on)
    local key = ns.WishKey(x)
    ns.cdb.want[key] = on and (ns.cdb.want[key] or time()) or nil
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

ns.WISH_GROUPS = { "can", "grow", "hunt", "got" }
local WISH_GROUP = { can = "can", skill = "grow", rep = "grow", noprof = "grow", cost = "grow", alt = "grow",
                     hunt = "hunt", known = "got", have = "got" }

-- The wishes in groups: what can be taken now, what waits for skill or reputation, what must be
-- found, what the character has by now. Returns the list (a `head` per group) and the counts.
function ns.Wishes()
    local by, counts = {}, {}
    for key in pairs(ns.cdb and ns.cdb.want or {}) do
        local kind, id = key:match("^(%a)(%d+)$")
        id = tonumber(id)
        local w
        if kind == "s" and ns.bySpell[id] then
            local r = ns.bySpell[id]
            local state, arg, arg2 = ns.RecipeState(r)
            w = { recipe = r, state = state, arg = arg, arg2 = arg2, name = ns.RecipeName(r), key = key }
        elseif kind == "i" and ns.Entry(id) then
            local e = ns.Entry(id)
            w = { entry = e, state = ns.RepState(e), name = ns.ItemName(id), key = key }
        end
        if w then
            local g = WISH_GROUP[w.state] or "hunt"
            by[g] = by[g] or {}
            by[g][#by[g] + 1] = w
            counts[g] = (counts[g] or 0) + 1
        end
    end
    local out, total = {}, 0
    for _, g in ipairs(ns.WISH_GROUPS) do
        if by[g] then
            table.sort(by[g], function(a, b) return a.name < b.name end)
            out[#out + 1] = { head = g, count = #by[g] }
            for _, w in ipairs(by[g]) do out[#out + 1] = w end
            total = total + #by[g]
        end
    end
    return out, counts, total
end

-- The hub's home line: what of the wish list can be taken now.
function ns.Summary()
    if not ns.cdb or not next(ns.cdb.want) then return nil end
    local _, counts, total = ns.Wishes()
    local can = counts.can or 0
    if can > 0 then
        return L.SUM_CAN:format(can), ns.ICON, { tone = "good", value = tostring(can), label = L.SUM_CAN_LABEL }
    end
    local left = total - (counts.got or 0)
    if left <= 0 then return nil end
    return L.SUM_WANT:format(left), ns.ICON, { quiet = true }
end

function ns.SetPref(key, value)
    ns.db[key] = value
    if ns.Refresh then ns.Refresh() end
end

function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.cdb.want = {}
    ns.db.fav = nil
    ns.Invalidate()
    if ns.Refresh then ns.Refresh() end
end

function ns.Slash(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "reset" then
        ns.Reset()
        print(L.CHAT_RESET)
        return
    end
    ns.Toggle()
    if msg == "rep" and ns.ShowPage then ns.ShowPage(2) end
    if msg == "want" and ns.ShowPage then ns.ShowPage(3) end
end

-- Events ----------------------------------------------------------------------------------------

-- Events come in bursts: one redraw, a moment after the last one.
local function later()
    ns.Invalidate()
    if ns.pending then return end
    ns.pending = true
    C_Timer.After(0.5, function()
        ns.pending = nil
        ns.Invalidate()
        if ns.Refresh then ns.Refresh() end
    end)
end
ns.Later = later

local EVENTS = { "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_LIST_UPDATE",
                 "UPDATE_FACTION", "CURRENCY_DISPLAY_UPDATE", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED" }

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        GulliTreasuryDB = GulliTreasuryDB or {}
        GulliTreasuryCharDB = GulliTreasuryCharDB or {}
        ns.db, ns.cdb = GulliTreasuryDB, GulliTreasuryCharDB
        for k, v in pairs(ns.DEFAULTS) do
            if ns.db[k] == nil then ns.db[k] = v end
        end
        ns.db.chars = ns.db.chars or {}
        ns.cdb.want = ns.cdb.want or {}
        for _, e in ipairs(EVENTS) do
            local ok = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
            if ok then pcall(self.RegisterEvent, self, e) end
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.MergeRealmless()
        later()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if ns.OnItemInfo(a1, a2) then later() end
    else
        later()
    end
end)

index()

SLASH_GULLITREASURY1 = "/gtr"
SLASH_GULLITREASURY2 = "/treasury"
SlashCmdList.GULLITREASURY = function(msg) ns.Slash(msg) end

function GulliTreasury_Toggle() ns.Toggle() end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        key = "Treasury",
        icon = ns.ICON,
        slash = "/gtr",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        reset = function() ns.Reset() end,
    })
end
