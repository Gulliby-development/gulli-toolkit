-- The rules: a template of Data.lua becomes a macro body for this character (names from the
-- client, a branch whose spell is not known drops out, the player's options), and the sync that
-- writes those bodies into the character's own macros, only out of combat. A macro the player
-- edited is theirs from then on and is never written again.

local ADDON, ns = ...
local L = ns.L

ns.DEFAULTS = { mod = "shift", mouse = true, focus = true, self = true, next = true, auto = true, toast = true }
-- A macro's own options, in the order its card shows them.
ns.OPTS = { "attack", "pet", "cancel", "chan", "leave", "shift", "forms", "pp", "low" }
-- The key and the targets: one general value for every macro (ns.db), which a macro follows
-- until the player gives it a value of its own (ns.cdb.opts[key]).
ns.SHARED = { "mod", "mouse", "focus", "self", "next" }
ns.GLOBAL_OPTS = { mouse = true, focus = true, self = true, next = true }
ns.MODS = { "shift", "ctrl", "alt" }
ns.ICON = "INV_MISC_QUESTIONMARK"
ns.MAX_BODY = 255
ns.MAX_NAME = 16
ns.AUTO_MAX = 14  -- macros auto-add makes at most
ns.KEEP_FREE = 2  -- character macro slots auto-add leaves to the player
ns.DELAY = 1      -- seconds a burst of events waits before one sync

-- Icons of the macros that cast no spell of their own.
ns.FIXED_ICON = {
    ALL_TRINKETS = "Interface\\Icons\\INV_Jewelry_Talisman_07",
    ALL_TRINKET1 = "Interface\\Icons\\INV_Jewelry_Talisman_01",
    ALL_TRINKET2 = "Interface\\Icons\\INV_Jewelry_Talisman_05",
    ALL_ATTACK = "Interface\\Icons\\INV_Sword_04",
    ALL_NEXT = "Interface\\Icons\\Ability_Hunter_SniperShot",
    ALL_FOCUS = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    ALL_ASSIST = "Interface\\Icons\\Ability_Hunter_Pathfinding",
    ALL_HEARTH = "Interface\\Icons\\INV_Misc_Rune_01",
    HUN_PETATTACK = "Interface\\Icons\\Ability_GhoulFrenzy",
    HUN_PETFOLLOW = "Interface\\Icons\\Ability_Tracking",
    HUN_PETMOVE = "Interface\\Icons\\Ability_Hunter_Pet_Goto",
    WLK_PET = "Interface\\Icons\\Ability_GhoulFrenzy",
    ROG_POISON_MH = "Interface\\Icons\\Ability_Poisons",
    ROG_POISON_OH = "Interface\\Icons\\Ability_Rogue_DualWeild",
    PAL_DUMMY = "Interface\\Icons\\INV_Crate_06",
}
-- A macro that casts no spell gets this picture on the bar; the question mark would stay a "?".
ns.BAR_ICON = {
    ALL_NEXT = "Ability_Hunter_SniperShot", ALL_FOCUS = "Ability_Hunter_MarkedForDeath",
    ALL_ASSIST = "Ability_Hunter_Pathfinding", HUN_PETATTACK = "Ability_GhoulFrenzy",
    HUN_PETFOLLOW = "Ability_Tracking", HUN_PETMOVE = "Ability_Hunter_Pet_Goto", HUN_GROWL = "Ability_Physical_Taunt",
    WLK_PET = "Ability_GhoulFrenzy",
}
-- A macro whose body may cast nothing (the melee case of ALL_ATTACK) gets this picture only
-- then; else #showtooltip shows the spell it shoots.
ns.BAR_ICON_NOCAST = { ALL_ATTACK = "INV_Sword_04" }
function ns.BarIcon(key, body)
    if ns.BAR_ICON[key] then return ns.BAR_ICON[key] end
    local icon = ns.BAR_ICON_NOCAST[key]
    if icon and not (body and body:find("\n/cast ", 1, true)) then return icon end
end
-- The macros that use one worn item: the window shows that item's own icon while one is worn.
ns.SLOT_OF = { ALL_TRINKET1 = 13, ALL_TRINKET2 = 14 }
ns.KIND_ICON = {
    h = "Interface\\Icons\\Spell_Holy_FlashHeal", x = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    f = "Interface\\Icons\\Ability_Kick", c = "Interface\\Icons\\Ability_DualWield",
    s = "Interface\\Icons\\Ability_Warrior_DefensiveStance", p = "Interface\\Icons\\Ability_Hunter_BeastCall",
    u = "Interface\\Icons\\INV_Misc_Bag_08",
}
ns.KINDS = { "h", "x", "f", "c", "s", "p", "u" }
ns.OPT_ICON = {
    mouse = "Interface\\Icons\\Ability_Hunter_SniperShot",
    focus = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    self = "Interface\\Icons\\Spell_Holy_Renew",
    next = "Interface\\Icons\\Ability_Rogue_FindWeakness",
    attack = "Interface\\Icons\\Ability_DualWield",
    pet = "Interface\\Icons\\Ability_Hunter_BeastCall",
    cancel = "Interface\\Icons\\Ability_Druid_CatForm",
    chan = "Interface\\Icons\\Spell_Shadow_SiphonMana",
    leave = "Interface\\Icons\\Ability_Druid_TravelForm",
    pp = "Interface\\Icons\\INV_Misc_Bag_11",
    low = "Interface\\Icons\\Spell_Holy_GreaterHeal",
    shift = "Interface\\Icons\\Spell_Nature_WispSplode",
    forms = "Interface\\Icons\\Ability_Racial_BearForm",
    pick = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
    auto = "Interface\\Icons\\Spell_ChargePositive",
    toast = "Interface\\Icons\\INV_Letter_15",
    mod = "Interface\\Icons\\INV_Misc_Key_03",
    tweaks = "Interface\\Icons\\INV_Misc_Food_15",
    own = "Interface\\Icons\\INV_Misc_Note_01",
}

local function say(text) print("|cff9ad0ffGulli Simple Macros|r: " .. text) end
ns.Say = say

-- Game reads ------------------------------------------------------------------------------------

function ns.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

function ns.SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, t = pcall(C_Spell.GetSpellTexture, id)
        if ok and t then return t end
    end
    if GetSpellTexture then return GetSpellTexture(id) end
end

-- While another class is looked at, or a macro that is not learned yet, every spell the client
-- can name counts as known: the window shows what the macro would be.
local pretend = false
function ns.Pretend(fn, ...)
    local was = pretend
    pretend = true
    local r = { pcall(fn, ...) }
    pretend = was
    if not r[1] then error(r[2], 0) end
    return r[2], r[3], r[4]
end

-- This very id is learned. The spellbook also lists the spells still to learn, so being in it
-- proves nothing: the last question leaves those out (includeFutureSpells false).
local function knownId(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    local book = C_SpellBook
    if book and book.IsSpellKnown and book.IsSpellKnown(id) then return true end
    if book and book.FindSpellBookSlotForSpell then
        local ok, slot = pcall(book.FindSpellBookSlotForSpell, id, false, true, false, false)
        if ok and slot then return true end
    end
    return false
end

-- Known by its id, or another rank of it known by name (Forever keeps the ranks apart).
function ns.Known(id)
    if pretend then return ns.SpellName(id) ~= nil end
    if knownId(id) then return true end
    local name = ns.SpellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID then return knownId(info.spellID) end
    end
    return false
end

-- This very rank, by its id alone.
function ns.KnownRank(id)
    if pretend then return ns.SpellName(id) ~= nil end
    return knownId(id)
end

local function itemCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    if GetItemCount then return GetItemCount(id) or 0 end
    return 0
end

-- The form or stance number of any of these spells, as the game counts them now.
function ns.FormIndex(ids)
    local n = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i = 1, n do
        local r = { GetShapeshiftFormInfo(i) }
        local sid = r[4]
        for _, id in ipairs(ids) do if sid == id then return i end end
    end
end

local SUBCLASS_EN = { ["2:15"] = "Daggers", ["2:16"] = "Thrown", ["2:18"] = "Crossbows", ["2:3"] = "Guns",
                      ["2:2"] = "Bows", ["4:6"] = "Shields" }
function ns.SubclassName(class, sub)
    if C_Item and C_Item.GetItemSubClassInfo then
        local ok, n = pcall(C_Item.GetItemSubClassInfo, class, sub)
        if ok and n and n ~= "" then return n end
    end
    return SUBCLASS_EN[class .. ":" .. sub]
end

function ns.Faction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and "H" or "A"
end

function ns.Class()
    local _, c = UnitClass("player")
    return c
end

-- The roles of the talent tab with the most points; under 10 points the character deals damage.
function ns.Roles()
    local class = ns.Class()
    local roles = ns.TAB_ROLES[class]
    if not (roles and GetNumTalentTabs and GetTalentTabInfo) then return "d" end
    local best, most = nil, 9
    for i = 1, GetNumTalentTabs() or 0 do
        local r = { pcall(GetTalentTabInfo, i) }
        if r[1] then
            local points = type(r[6]) == "number" and r[6] or (type(r[4]) == "number" and r[4]) or 0
            if points > most then best, most = i, points end
        end
    end
    return best and roles[best] or "d"
end

-- Templates ------------------------------------------------------------------------------------

-- The modifier chosen first, then the two others.
function ns.ModOrder(mod)
    local out = { mod }
    for _, m in ipairs(ns.MODS) do if m ~= mod then out[#out + 1] = m end end
    return out
end

local BASE = {
    H = { "[mod:alt,@player]", "[@mouseover,help,nodead]", "[help,nodead]", "[@player]" },
    HO = { "[@mouseover,help,nodead]", "[help,nodead]" },
    HX = { "[@mouseover,help,nodead]", "[@mouseover,harm,nodead]", "[help,nodead]", "[harm,nodead]", "[@player]" },
    X = { "[@mouseover,harm,nodead]", "[harm,nodead]" },
    F = { "[MOD]", "[@focus,harm,nodead]", "[@mouseover,harm,nodead]", "[harm,nodead]" },
    D = { "[@mouseover,help,dead]", "[help,dead]" },
    -- a friend: the unit under the mouse, the focus, the target, yourself (Power Infusion)
    HF = { "[@mouseover,help,nodead]", "[@focus,help,nodead]", "[help,nodead]", "[@player]" },
    -- an enemy, and with the key held the focus (a DoT or a taunt on a second enemy)
    XF = { "[MOD,@focus,harm,nodead]", "[@mouseover,harm,nodead]", "[harm,nodead]" },
}

-- The target groups of {T} or {T:extra} for these options.
function ns.Targets(kind, extra, opt, mod)
    local out = {}
    for _, g in ipairs(BASE[kind] or {}) do
        local skip = false
        if g:find("@mouseover", 1, true) and not opt("mouse") then skip = true end
        if g == "[mod:alt,@player]" and (extra or not opt("self") or mod == "alt") then skip = true end
        -- without the focus a focus macro goes to the unit under the mouse, then to the target
        if not opt("focus") and (g:find("@focus", 1, true) or (kind == "F" and g:find("MOD", 1, true))) then skip = true end
        if not skip then
            g = g:gsub("MOD", "mod:" .. mod)
            if extra and extra ~= "" then g = g:sub(1, -2) .. "," .. extra .. "]" end
            out[#out + 1] = g
        end
    end
    return table.concat(out)
end

local function firstKnown(list)
    for _, id in ipairs(list or {}) do if ns.Known(id) then return id end end
end

-- Can a choice be taken now: its spell is known, or its item list has an item.
function ns.PickThere(p)
    if p.list then return ns.BestItem(p.list) ~= nil end
    return ns.Known(p[1])
end

-- A choice's name and picture: its spell's, or for an item list its text and the item's icon.
function ns.PickLabel(p)
    if p.list then
        local id = ns.BestItem(p.list)
        local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
            or (GetItemIcon and GetItemIcon(id))) or nil
        return L[p.label], icon
    end
    return ns.SpellName(p[1]), ns.SpellIcon(p[1])
end

-- The pick of a macro with choices: the player's if known, else the first known.
function ns.Pick(def, picks)
    if not def.picks then return nil end
    local i = picks and picks[def.key]
    local p = i and def.picks[i]
    if p and ns.PickThere(p) then return i end
    for j, q in ipairs(def.picks) do if ns.PickThere(q) then return j end end
end

-- The spell a macro needs (an id), true when it needs none, nil when it is not learned.
function ns.Main(def)
    local m = def.main
    if m == true then return true end
    if m == nil then
        local id = tonumber(def.text:match("%$r?(%d+)"))
        return id and ns.Known(id) and id or nil
    end
    if type(m) == "number" then return ns.Known(m) and m or nil end
    if type(m) == "string" then
        local n = tonumber(m:match("^a(%d+)$"))
        return n and firstKnown(def.alts and def.alts[n]) or nil
    end
    if type(m) == "table" then return firstKnown(m) end
end

-- The spell a name in a macro stands for, so the window can show its icon.
ns.spellOf = {}
local function named(id, text)
    local name = text or ns.SpellName(id)
    if name then ns.spellOf[name] = id end
    return name
end

-- One token of an argument: its text, or nil when its spell or item is not there.
local function token(kind, num, def, pick)
    local n = tonumber(num)
    if kind == "" then
        if n and ns.Known(n) then return named(n) end
    elseif kind == "p" then
        return n and named(n)
    elseif kind == "r" then
        if n and ns.Known(n) then
            local name = ns.SpellName(n)
            local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(n)
            if name and sub and sub ~= "" then return named(n, name .. "(" .. sub .. ")") end
            return named(n)
        end
    elseif kind == "R" then
        -- one rank on purpose (a cheap heal): only that very rank, never another by its name
        if n and ns.KnownRank(n) then
            local name = ns.SpellName(n)
            local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(n)
            if name and sub and sub ~= "" then return named(n, name .. "(" .. sub .. ")") end
        end
    elseif kind == "a" then
        local id = firstKnown(def.alts and def.alts[n or 1])
        return id and named(id)
    elseif kind == "P" then
        local p = pick and def.picks[pick]
        local id = p and p[num == "2" and 2 or 1]
        if id and ns.Known(id) then return named(id) end
    end
end

-- Pet food: the game layer's G.PetFood (shared with Reminders' hungry pet reminder).
ns.PET_FULL = ns.Game.PET_FULL

function ns.PetFood()
    if not (C_PetInfo and C_PetInfo.CanPetEatItem) then return nil end
    -- with the pet away the macro keeps the food it had while that is still in the bags
    local kept = ns.cdb and ns.cdb.petFood
    if UnitExists and not UnitExists("pet") then
        return kept and itemCount(kept) > 0 and kept or nil
    end
    local best, wait = ns.Game.PetFood()
    ns.petWait = wait or nil
    if ns.cdb and best then ns.cdb.petFood = best end
    return best
end

-- Items picked by a rule of their own instead of a list.
ns.ITEM_PICK = { petfood = ns.PetFood }

-- The best item of a list in the bags, else the one the highest known spell makes.
function ns.BestItem(list)
    if ns.ITEM_PICK[list] then return ns.ITEM_PICK[list]() end
    local items = ns.ITEMS[list] or {}
    for _, it in ipairs(items) do
        if itemCount(it[1]) > 0 then return it[1] end
    end
    for _, it in ipairs(items) do
        if it[2] and ns.Known(it[2]) then return it[1] end
    end
    -- a bought item (a poison, a target dummy): the lowest of the list until the bags hold one,
    -- so the macro is whole from the start
    if items.any and #items > 0 then return items[#items][1] end
end

function ns.ItemName(id)
    if C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        if ok and n and n ~= "" then return n end
    end
    if GetItemInfo then return (GetItemInfo(id)) end
end

-- Every $ and & token of a text; nil when one is not there.
local function resolve(text, def, pick)
    local missing = false
    local out = text:gsub("%$(%a?)(%d*)", function(kind, num)
        local v = token(kind, num, def, pick)
        if not v then missing = true return "" end
        return v
    end)
    -- %n<list>: the name of the list's item (a target dummy is targeted by it)
    out = out:gsub("%%n(%l+)", function(list)
        local id = ns.BestItem(list)
        local name = id and ns.ItemName(id)
        if not name then missing = true return "" end
        return name
    end)
    out = out:gsub("&(%a+)", function(list)
        -- &P: the item list of the player's pick
        if list == "P" then
            local p = pick and def.picks and def.picks[pick]
            list = p and p.list or ""
        end
        local id = ns.BestItem(list)
        if not id then missing = true return "" end
        return "item:" .. id
    end)
    if missing then return nil end
    return out
end

-- A clause of /cast: its condition groups and its argument.
local function splitClause(c)
    local groups = {}
    c = c:gsub("^%s+", "")
    while c:sub(1, 1) == "[" do
        local g = c:match("^%b[]")
        if not g then break end
        groups[#groups + 1] = g
        c = c:sub(#g + 1):gsub("^%s+", "")
    end
    return groups, (c:gsub("%s+$", ""))
end

local function addCondition(groups, cond)
    if #groups == 0 then return { "[" .. cond .. "]" } end
    local out = {}
    for i, g in ipairs(groups) do
        out[i] = g == "[]" and ("[" .. cond .. "]") or (g:sub(1, -2) .. "," .. cond .. "]")
    end
    return out
end

local MOD_LABEL = { shift = "MOD_shift", ctrl = "MOD_ctrl", alt = "MOD_alt" }

-- The spell a part of the window's line names, with its modifier.
local function partOf(groups, name)
    local mod
    for _, g in ipairs(groups) do
        local m = g:match("mod:(%a+)")
        -- the key of a focus group only picks who gets the spell, not which spell
        if m and g ~= "[mod:alt,@player]" and not g:find("@focus", 1, true) then mod = m end
    end
    return mod and (L[MOD_LABEL[mod]] .. ": " .. name) or name, mod
end

local LINE_TOKENS = {
    ["{FS}"] = { "focus", "/focus [@focus,noexists][@focus,dead]" },
    ["{ATK}"] = { "attack", "/startattack [harm,nodead]" },
    ["{PET}"] = { "pet", "/petattack [harm,nodead]" },
    ["{CF}"] = { "cancel", "/cancelform" },
    -- spamming a damage macro: a dead target goes, and the nearest enemy comes
    ["{NX}"] = { "next", "/targetenemy [noexists][dead]" },
}

-- A clause holds always when it has no group, or only an empty one or one on yourself.
local function hasCondition(groups)
    for _, g in ipairs(groups) do
        if g == "[]" or g == "[@player]" then return false end
    end
    return #groups > 0
end

-- The macro's main spell when the line casts it, else the line's first spell.
local function tipName(def, names)
    local m = ns.Main(def)
    local main = type(m) == "number" and ns.SpellName(m)
    for _, n in ipairs(names) do if n == main then return n end end
    return names[1]
end

-- The channelled spells a macro waits for (def.chan: one id or a list), by name: the ones the
-- character knows, joined by "/", which [channeling:A/B] reads as any of them.
function ns.ChanNames(def)
    local ids = type(def.chan) == "table" and def.chan or { def.chan }
    local out = {}
    for _, id in ipairs(ids) do
        local n = ns.Known(id) and ns.SpellName(id)
        if n then out[#out + 1] = n end
    end
    return #out > 0 and table.concat(out, "/") or nil
end

-- Which options a template has.
function ns.Applies(def)
    local t = def.text
    return {
        mod = t:find("{M[23]?}") or t:find("{NM}", 1, true) or t:find("{F") or t:find("{XF") or nil,
        mouse = t:find("{H") or t:find("{X") or t:find("{D") or t:find("{F[}:]") or nil,
        focus = t:find("{F") or t:find("{XF") or t:find("{HF") or nil,
        self = t:find("{H}", 1, true) or nil,
        attack = t:find("{ATK}", 1, true) or nil,
        pet = t:find("{PET}", 1, true) or nil,
        cancel = t:find("{CF}", 1, true) or nil,
        chan = def.chan and true or nil,
        next = t:find("{NX}", 1, true) or nil,
        leave = t:find("{?leave}", 1, true) or nil,
        pp = t:find("{?pp}", 1, true) or nil,
        low = t:find("{?low}", 1, true) or nil,
        shift = t:find("{?shift}", 1, true) or nil,
        forms = t:find("{?forms}", 1, true) or nil,
    }
end

-- The body of a template for this character: body, parts (the spells for the window) or nil
-- and why ("unknown", "long", "empty"). opt(name) says whether an option is on. parts.rows has
-- the same spells apart: { name, mod } for a cast, { seq = { names } } for a sequence.
function ns.Build(def, opt, mod, pick)
    if not ns.Main(def) then return nil, "unknown" end
    mod = mod or "shift"
    local order = ns.ModOrder(mod)
    local chanName = def.chan and opt("chan") and ns.ChanNames(def)
    local lines, parts, seen = {}, { rows = {} }, {}
    -- the spell #showtooltip names: only when the first /cast has a condition on every spell,
    -- since the game shows a "?" while none of them holds (no target)
    local tip
    local function part(p, row)
        if p and p ~= "" and not seen[p] then
            seen[p] = true
            parts[#parts + 1] = p
            parts.rows[#parts.rows + 1] = row
        end
    end
    for raw in (def.text .. "|"):gmatch("([^|]*)|") do
        -- {?name}line: the line is there only while the macro's option is on
        -- ({?!name}line: only while it is off)
        -- {?k123}line: only while the spell (a talent) is known
        local neg, cond, rest = raw:match("^{%?(!?)(%w+)}(.*)$")
        local extra = cond ~= nil and neg == ""
        if cond then
            local talent = tonumber(cond:match("^k(%d+)$"))
            local on
            if talent then on, extra = ns.Known(talent), false else on = opt(cond) end
            raw = ((on and true or false) == (neg == "")) and rest or ""
        end
        local lt = LINE_TOKENS[raw]
        if lt then
            if opt(lt[1]) then lines[#lines + 1] = lt[2] end
        else
            local line = raw:gsub("{M}", "mod:" .. order[1]):gsub("{M2}", "mod:" .. order[2])
                :gsub("{M3}", "mod:" .. order[3]):gsub("{NM}", "nomod:" .. order[1])
            line = line:gsub("%%f([%d%+]+)", function(list)
                local ids = {}
                for id in list:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
                return tostring(ns.FormIndex(ids) or 9)
            end)
            line = line:gsub("%%e(%d+):(%d+)", function(c, s)
                return ns.SubclassName(tonumber(c), tonumber(s)) or "?"
            end)
            line = line:gsub("{(%u+):?([^{}]*)}", function(kind, extra)
                if not BASE[kind] then return nil end
                return ns.Targets(kind, extra ~= "" and extra or nil, opt, mod)
            end)
            local cmd, rest = line:match("^(/%a+)%s*(.*)$")
            if cmd == "/cast" or cmd == "/use" then
                local kept, names, always = {}, {}, false
                for clause in (rest .. ";"):gmatch("([^;]*);") do
                    local groups, arg = splitClause(clause)
                    local text = resolve(arg, def, pick)
                    if text and text ~= "" then
                        names[#names + 1] = (text:gsub("^!", ""))
                        if not hasCondition(groups) then always = true end
                        kept[#kept + 1] = table.concat(groups) .. (#groups > 0 and " " or "") .. text
                        if cmd == "/cast" then
                            local name = text:gsub("^!", "")
                            local p, m = partOf(groups, name)
                            part(p, { name = name, mod = m })
                        end
                    end
                end
                if #kept > 0 then
                    lines[#lines + 1] = cmd .. " " .. table.concat(kept, "; ")
                    -- a line behind an option never names the macro (Pick Pocket before the opener)
                    if tip == nil and cmd == "/cast" and not extra then tip = not always and tipName(def, names) or false end
                end
            elseif cmd == "/castsequence" then
                local groups, arg = splitClause(rest)
                local reset, list = arg:match("^(reset=%S+)%s+(.*)$")
                list = list or arg
                local kept = {}
                for entry in (list .. ","):gmatch("([^,]*),") do
                    local text = resolve((entry:gsub("^%s+", ""):gsub("%s+$", "")), def, pick)
                    if text and text ~= "" then kept[#kept + 1] = text end
                end
                if #kept > 0 then
                    lines[#lines + 1] = "/castsequence " .. table.concat(groups) .. (#groups > 0 and " " or "")
                        .. (reset and (reset .. " ") or "") .. table.concat(kept, ", ")
                    local names = {}
                    for i, k in ipairs(kept) do names[i] = (k:gsub("^!", "")) end
                    part(table.concat(names, " > "), { seq = names })
                end
            elseif line ~= "" then
                local text = resolve(line, def, pick)
                if text then lines[#lines + 1] = text end
            end
        end
    end
    if #lines == 0 then return nil, "empty" end
    -- do not clip the channel: the whole macro waits, so a target change
    -- in it waits too
    if chanName then table.insert(lines, 1, "/stopmacro [channeling:" .. chanName .. "]") end
    local text = table.concat(lines, "\n")
    local body = "#showtooltip" .. (tip and (" " .. tip) or "") .. "\n" .. text
    -- the name is a help, never worth losing a line for
    if #body > ns.MAX_BODY then body = "#showtooltip\n" .. text end
    if #body > ns.MAX_BODY then return nil, "long", parts end
    return body, parts
end

-- Cuts a name to the byte limit without splitting a letter.
function ns.Cut(name, max)
    max = max or ns.MAX_NAME
    if #name <= max then return name end
    local cut = name:sub(1, max)
    while #cut > 0 do
        local last = cut:byte(#cut)
        if last < 0x80 then break end
        -- the start byte of the last letter, and whether the letter is whole
        local i = #cut
        while i > 1 and cut:byte(i) >= 0x80 and cut:byte(i) < 0xC0 do i = i - 1 end
        local lead = cut:byte(i)
        local len = lead >= 0xF0 and 4 or lead >= 0xE0 and 3 or lead >= 0xC0 and 2 or 1
        if #cut - i + 1 == len then break end
        cut = cut:sub(1, i - 1)
    end
    return (cut:gsub("%s+$", ""))
end

-- A macro's name from its label. A long label that ends in a number keeps the number, so
-- "Trinket 1" and "Trinket 2" never get the same name in a language with long words.
function ns.Name(label, max)
    max = max or ns.MAX_NAME
    local base, n = label:match("^(.-)%s+(%d+)$")
    if base and #label > max then return ns.Cut(base, max - #n - 1) .. " " .. n end
    return ns.Cut(label, max)
end

-- The name shown in the window: the title of a macro of several spells, else its spell.
function ns.Label(def)
    if def.title then return L[def.title] end
    local m = ns.Main(def)
    if type(m) == "number" then return ns.SpellName(m) end
    local id = type(def.main) == "number" and def.main or tonumber(def.text:match("%$r?(%d+)"))
    if not id and type(def.main) == "table" then id = def.main[1] end
    if not id and type(def.main) == "string" and def.alts then
        local n = tonumber(def.main:match("%d+"))
        id = def.alts[n] and def.alts[n][#def.alts[n]]
    end
    return id and ns.SpellName(id) or def.key
end

-- Can this client name the macro's spell at all? A template whose spell the game does not have
-- can never be learned, so the window leaves it out (/gsm missing still names it).
function ns.Named(def)
    if def.title or def.main == true then return true end
    local ids = {}
    local m = def.main
    if type(m) == "number" then ids[1] = m
    elseif type(m) == "table" then ids = m
    elseif type(m) == "string" then ids = def.alts and def.alts[tonumber(m:match("%d+")) or 1] or {}
    else ids[1] = tonumber(def.text:match("%$r?(%d+)")) end
    for _, id in ipairs(ids) do if ns.SpellName(id) then return true end end
    return false
end

function ns.Icon(def)
    local slot = ns.SLOT_OF[def.key]
    local worn = slot and GetInventoryItemTexture and GetInventoryItemTexture("player", slot)
    if worn then return worn end
    for _, id in ipairs(def.pickIcon or {}) do
        if ns.Known(id) then return ns.SpellIcon(id) end
    end
    if ns.FIXED_ICON[def.key] then return ns.FIXED_ICON[def.key] end
    local m = ns.Main(def)
    if type(m) == "number" then return ns.SpellIcon(m) end
    local id = type(def.main) == "number" and def.main or tonumber(def.text:match("%$r?(%d+)"))
    if not id and type(def.main) == "table" then id = def.main[1] end
    return (id and ns.SpellIcon(id)) or ns.KIND_ICON[def.kind]
end

-- Saved state ----------------------------------------------------------------------------------

local VALID_MOD = { shift = true, ctrl = true, alt = true }

-- The general value of a shared setting: the one every macro follows.
function ns.General(o)
    if o == "mod" then return VALID_MOD[ns.db.mod] and ns.db.mod or "shift" end
    return ns.db[o] ~= false
end

-- A macro's own value of a setting, nil while it follows the general one.
function ns.OptOwn(key, o)
    local own = ns.cdb and ns.cdb.opts[key]
    local v = own and own[o]
    if o == "mod" then return VALID_MOD[v] and v or nil end
    if type(v) == "boolean" then return v end
end

function ns.Opt(key, o)
    local own = ns.OptOwn(key, o)
    if own ~= nil then return own end
    if o == "mod" or ns.GLOBAL_OPTS[o] then return ns.General(o) end
    -- a macro that only waits for another spell's channel starts without it (chanOff)
    local d = ns.Def(key)
    if o == "chan" and d and d.chanOff then return false end
    -- an option a template starts without (def.off)
    if d and d.off and d.off[o] then return false end
    return true
end

-- Is this a template of the character's own class? Another class's macros are only looked at:
-- nothing of them is saved or made.
function ns.Mine(key)
    for _, d in ipairs(ns.Defs()) do if d.key == key then return true end end
    return false
end

-- Sets a macro's own value. For a shared setting (the key, mouseover, focus, Alt on yourself)
-- nil takes the own value away: the macro follows the general one again.
function ns.SetOpt(key, o, value)
    if not ns.Mine(key) then return end
    local own = ns.cdb.opts[key] or {}
    ns.cdb.opts[key] = own
    if o == "mod" then own.mod = VALID_MOD[value] and value or nil
    elseif value == nil and ns.GLOBAL_OPTS[o] then own[o] = nil
    else own[o] = value and true or false end
    if next(own) == nil then ns.cdb.opts[key] = nil end
    ns.Sync()
end

-- How many macros of this character have a shared setting of their own.
function ns.OwnCount()
    local n = 0
    for key in pairs(ns.cdb and ns.cdb.opts or {}) do
        for _, o in ipairs(ns.SHARED) do
            if ns.OptOwn(key, o) ~= nil then n = n + 1 break end
        end
    end
    return n
end

-- Every macro follows the general settings again; its other options stay.
function ns.ClearOwn()
    for key, own in pairs(ns.cdb.opts) do
        for _, o in ipairs(ns.SHARED) do own[o] = nil end
        if next(own) == nil then ns.cdb.opts[key] = nil end
    end
    ns.Sync()
    if ns.Refresh then ns.Refresh() end
end

-- The character's saves as the player's file has them, which may be broken or old: what is not
-- of its kind goes, so nothing below has to ask again.
function ns.Mend(cdb)
    for _, k in ipairs({ "on", "made", "seen", "opts", "picks" }) do
        if type(cdb[k]) ~= "table" then cdb[k] = {} end
    end
    for key, m in pairs(cdb.made) do
        if type(m) ~= "table" or type(m.name) ~= "string" or type(m.body) ~= "string" then cdb.made[key] = nil end
    end
    for key, own in pairs(cdb.opts) do if type(own) ~= "table" then cdb.opts[key] = nil end end
    for key, i in pairs(cdb.picks) do if type(i) ~= "number" then cdb.picks[key] = nil end end
    if type(cdb.petFood) ~= "number" then cdb.petFood = nil end
end

-- Until 1.2.0 a switch always wrote the macro's own value. One that says the same as the
-- general setting was never a choice against it: it follows the general one from now on.
function ns.Migrate()
    local cdb = ns.cdb
    if cdb.optsV == 2 then return end
    cdb.optsV = 2
    for key, own in pairs(cdb.opts) do
        for o in pairs(ns.GLOBAL_OPTS) do
            if own[o] ~= nil and own[o] == ns.General(o) then own[o] = nil end
        end
        if next(own) == nil then cdb.opts[key] = nil end
    end
end

function ns.SetPick(key, i)
    if not ns.Mine(key) then return end
    ns.cdb.picks[key] = i
    ns.Sync()
end

function ns.SetPref(key, value)
    ns.db[key] = value
    ns.Sync()
    if ns.Refresh then ns.Refresh() end
end

-- The templates of a class (the character's own when none is named) and of every class, on
-- the character's side.
function ns.Defs(class)
    local side = ns.Faction()
    class = class or ns.Class()
    local out = {}
    for _, d in ipairs(ns.MACROS) do
        if (d.class == class or (d.class == "ALL" and not (d.notFor and d.notFor[class]))) and (not d.faction or d.faction == side) then out[#out + 1] = d end
    end
    return out
end

function ns.Def(key)
    for _, d in ipairs(ns.MACROS) do if d.key == key then return d end end
end

-- A body too long with long spell names drops Alt on yourself, then the mouseover, then the
-- next target and the channel wait, before it gives up.
local SHORTER = { {}, { self = true }, { self = true, mouse = true }, { self = true, mouse = true, next = true },
    { self = true, mouse = true, next = true, chan = true } }
function ns.BodyOf(def)
    local pick = ns.Pick(def, ns.cdb.picks)
    local body, why, parts
    -- the focus of a DoT, a taunt or a friendly spell is an extra: it goes before anything else
    local side = def.text:find("{XF", 1, true) or def.text:find("{HF", 1, true)
    local steps = SHORTER
    if side then
        steps = { {} }
        for _, off in ipairs(SHORTER) do
            local o2 = { focus = true }
            for k in pairs(off) do o2[k] = true end
            steps[#steps + 1] = o2
        end
    end
    for _, off in ipairs(steps) do
        body, why, parts = ns.Build(def, function(o) return not off[o] and ns.Opt(def.key, o) end,
            ns.Opt(def.key, "mod"), pick)
        if why ~= "long" then return body, why, parts end
    end
    return body, why, parts
end

local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function charMacros()
    if not GetNumMacros then return 0 end
    local _, n = GetNumMacros()
    return n or 0
end
ns.CharMacros = charMacros

function ns.MaxChar() return MAX_CHARACTER_MACROS or 30 end

-- The index of the character's own macro of this name: a general macro may have the same name,
-- and the game's search by name would give that one. Of two alike the one with our text wins.
local function charMacro(name, body)
    if not GetMacroInfo then
        local idx = GetMacroIndexByName and GetMacroIndexByName(name) or 0
        return idx and idx > 0 and idx or nil
    end
    local base, first = MAX_ACCOUNT_MACROS or 120, nil
    for i = base + 1, base + charMacros() do
        if GetMacroInfo(i) == name then
            if trim(GetMacroBody and GetMacroBody(i)) == trim(body) then return i end
            first = first or i
        end
    end
    return first
end

-- Our macro of a template: its index, and whether the player changed it.
function ns.Find(key)
    local made = ns.cdb.made[key]
    if not made then return nil end
    local idx = charMacro(made.name, made.body)
    if not idx then return nil end
    if made.edited then return idx, true end
    local body = GetMacroBody and GetMacroBody(idx)
    if body and trim(body) ~= trim(made.body) then
        made.edited = true
        return idx, true
    end
    return idx, false
end

local function uniqueName(base)
    local name = ns.Name(base)
    if not GetMacroIndexByName or GetMacroIndexByName(name) == 0 then return name end
    for i = 2, 9 do
        local n = ns.Name(base, ns.MAX_NAME - 2) .. " " .. i
        if GetMacroIndexByName(n) == 0 then return n end
    end
end

-- Writes one template's macro: makes it, or brings an unchanged one up to date.
local function write(def)
    local key = def.key
    local body = ns.BodyOf(def)
    local made = ns.cdb.made[key]
    if made then
        local idx, edited = ns.Find(key)
        if not idx then
            -- the player deleted it: that turns it off
            ns.cdb.made[key], ns.cdb.on[key] = nil, false
            return "gone"
        end
        local icon = ns.BarIcon(key, body)
        if edited or not body or (body == made.body and made.icon == icon) then return end
        -- a macro that casts a spell again takes the question mark back, which shows that spell
        EditMacro(idx, made.name, icon or (made.icon and ns.ICON) or nil, body)
        made.body, made.icon = body, icon
        return "edit"
    end
    if not body then return end
    if charMacros() >= ns.MaxChar() then return "full" end
    local name = uniqueName(ns.Label(def))
    if not name then return "full" end
    local icon = ns.BarIcon(key, body)
    local idx = CreateMacro(name, icon or ns.ICON, body, true)
    if not idx then return "full" end
    ns.cdb.made[key] = { name = name, body = body, icon = icon }
    return "new", name, idx
end

local function deleteOurs(key)
    local idx, edited = ns.Find(key)
    if idx and not edited and DeleteMacro then DeleteMacro(idx) end
    ns.cdb.made[key] = nil
end

-- The player types in the game's macro window: it saves the text to the place the macro had in
-- the list, and a macro of ours made or deleted meanwhile moves the places, so the text would
-- land in another macro. The save itself (UPDATE_MACROS) and the window's close sync again.
local function typing()
    local m = MacroFrame
    if not (m and m.IsShown and m:IsShown() and rawget(m, "textChanged")) then return false end
    if not ns.macroHook and m.HookScript then
        ns.macroHook = true
        m:HookScript("OnHide", function() ns.Soon() end)
    end
    return true
end

-- Right after a login the game may not have the character's macros yet. None at all while we
-- made some reads as "the player deleted them" and would turn every one off for good, so that
-- answer counts only once macros were seen, or it stayed so for a while.
ns.LOAD_WAIT = 10
local function loading()
    if charMacros() > 0 then ns.macrosSeen = true end
    if ns.macrosSeen or next(ns.cdb.made) == nil then return false end
    if not ns.loadWait and C_Timer and C_Timer.After then
        ns.loadWait = true
        C_Timer.After(ns.LOAD_WAIT, function() ns.macrosSeen = true; ns.Sync() end)
    end
    return true
end

function ns.MustWait() return typing() or loading() end

-- Turns a macro on or off by the player's hand.
function ns.SetOn(key, on)
    if not ns.Mine(key) then return end
    ns.cdb.on[key] = on and true or false
    ns.cdb.seen[key] = true
    if not on then
        if InCombatLockdown() or ns.MustWait() then ns.pendingOff = ns.pendingOff or {}; ns.pendingOff[key] = true
        else deleteOurs(key) end
    end
    ns.Sync()
    if ns.Refresh then ns.Refresh() end
end

local function hasRole(def, roles)
    return def.role == "a" or (def.role and roles:find(def.role, 1, true))
end

-- The templates auto-add would turn on now, in catalogue order.
function ns.AutoPicks()
    local out = {}
    if not ns.db.auto then return out end
    local roles = ns.Roles()
    local ours = 0
    for _ in pairs(ns.cdb.made) do ours = ours + 1 end
    local free = ns.MaxChar() - charMacros() - ns.KEEP_FREE
    for _, d in ipairs(ns.Defs()) do
        if #out >= free or ours + #out >= ns.AUTO_MAX then break end
        if not ns.cdb.seen[d.key] and ns.cdb.on[d.key] == nil and hasRole(d, roles) and ns.BodyOf(d) then
            out[#out + 1] = d
        end
    end
    return out
end

-- The sync: auto-add, then every macro that is on is made or brought up to date. Only out of
-- combat; in a fight it waits for its end.
function ns.Sync()
    -- nothing before the game has given the character's macros
    if ns.paused or not ns.cdb or not ns.ready then return end
    if InCombatLockdown() then ns.pending = true return end
    ns.pending = nil
    if ns.MustWait() then return end
    for key in pairs(ns.pendingOff or {}) do if not ns.cdb.on[key] then deleteOurs(key) end end
    ns.pendingOff = nil
    for _, d in ipairs(ns.AutoPicks()) do
        ns.cdb.on[d.key], ns.cdb.seen[d.key] = true, true
        ns.fresh[#ns.fresh + 1] = d.key
    end
    local added, full = {}, false
    for _, d in ipairs(ns.Defs()) do
        if ns.cdb.on[d.key] then
            local what, name, idx = write(d)
            if what == "new" then added[#added + 1] = { key = d.key, name = name, idx = idx }
            elseif what == "full" then full = true end
        end
    end
    ns.full = full
    if #added > 0 then ns.Announce(added) end
    if ns.Refresh then ns.Refresh() end
    return added
end

-- One notice for the macros auto-add made (the ones the player turned on need none).
function ns.Announce(added)
    local auto = {}
    local fresh = {}
    for _, k in ipairs(ns.fresh) do fresh[k] = true end
    for _, a in ipairs(added) do if fresh[a.key] then auto[#auto + 1] = a end end
    ns.fresh = {}
    if #auto == 0 or not ns.db.toast or not (ns.Skin and ns.Skin.Toast) then return end
    local S = ns.Skin
    if #auto == 1 then
        local a = auto[1]
        S.Toast{ key = "GulliSimpleMacros", icon = ns.Icon(ns.Def(a.key)), title = L.NEW_ONE:format(a.name),
                 text = L.NEW_TEXT, buttons = { { text = L.PICK_UP, primary = true,
                 onClick = function() ns.PickUp(a.key) end } } }
    else
        S.Toast{ key = "GulliSimpleMacros", icon = "Interface\\AddOns\\Gulli-SimpleMacros\\icon",
                 title = L.NEW_MANY:format(#auto), text = L.NEW_TEXT,
                 buttons = { { text = L.SHOW, primary = true, onClick = function() ns.Toggle() end } } }
    end
end

-- Puts our macro on the cursor, for an action bar.
function ns.PickUp(key)
    if InCombatLockdown() then return end
    local idx = ns.Find(key)
    if idx and PickupMacro then PickupMacro(idx) end
end

-- A sync a moment after a burst of events.
function ns.Soon()
    if ns.waiting then return end
    ns.waiting = true
    local run = function() ns.waiting = nil; ns.Sync() end
    if C_Timer and C_Timer.After then C_Timer.After(ns.DELAY, run) else run() end
end

-- What the window shows of one template.
function ns.Info(def)
    local body, why, parts = ns.BodyOf(def)
    if body then parts = why; why = nil end
    local idx, edited = nil, false
    if ns.cdb.made[def.key] then idx, edited = ns.Find(def.key) end
    return {
        def = def, key = def.key, label = ns.Label(def), icon = ns.Icon(def), body = body, why = why,
        parts = parts or {}, on = ns.cdb.on[def.key] == true, made = idx ~= nil, edited = edited,
        applies = ns.Applies(def),
    }
end

-- The window ------------------------------------------------------------------------------------
-- One panel: the classes, the filters, the kinds as blocks and the chosen macro's card. These
-- are its rules; UI.lua only draws them.

ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ns.ROLE_ORDER = { "t", "h", "d" }
-- The states the list can be cut down to.
ns.STATES = { "all", "on", "off", "lock", "edit" }
ns.filter = { find = "", state = "all" }  -- and role (t, h, d), kind (a key of ns.KINDS)
ns.sel = {}                               -- class -> the macro its card shows

-- The class the window shows: the character's own, or another one to look at only.
function ns.ViewClass()
    return ns.view or ns.Class()
end

function ns.Foreign()
    return ns.ViewClass() ~= ns.Class()
end

function ns.SetView(class)
    ns.view = (class and class ~= ns.Class()) and class or nil
    -- the kinds and the role sets are the class's own
    ns.filter.kind, ns.filter.role = nil, nil
    if ns.Refresh then ns.Refresh() end
end

function ns.SetFilter(key, value)
    if key == "find" then value = tostring(value or "") end
    if ns.filter[key] == value then return end
    ns.filter[key] = value
    if ns.Refresh then ns.Refresh() end
end

function ns.Select(key)
    ns.sel[ns.ViewClass()] = key
    if ns.Refresh then ns.Refresh() end
end

-- The roles a class has a starter set for, tank first; one role alone needs no filter.
function ns.ClassRoles(class)
    local has = {}
    for _, tab in ipairs(ns.TAB_ROLES[class] or {}) do
        for r in tab:gmatch(".") do has[r] = true end
    end
    local out = {}
    for _, r in ipairs(ns.ROLE_ORDER) do if has[r] then out[#out + 1] = r end end
    return out
end

-- Lower case, Cyrillic too (string.lower knows only Latin letters).
function ns.Fold(text)
    local s = tostring(text or ""):lower()
    s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end)
    s = s:gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end)
    s = s:gsub("\208\129", "\209\145")
    return s
end

-- What the window shows of another class's template: what the macro would be, to look at.
function ns.ViewInfo(def)
    local body, why, parts = ns.Pretend(ns.BodyOf, def)
    if body then parts = why; why = nil end
    return {
        def = def, key = def.key, label = ns.Pretend(ns.Label, def), icon = ns.Pretend(ns.Icon, def), body = body,
        why = why, parts = parts or {}, on = false, made = false, edited = false, applies = ns.Applies(def),
        foreign = true,
    }
end

-- Every macro of a class, in catalogue order.
function ns.Infos(class)
    class = class or ns.ViewClass()
    local own = class == ns.Class()
    local out = {}
    for _, d in ipairs(ns.Defs(class)) do
        if ns.Named(d) then out[#out + 1] = own and ns.Info(d) or ns.ViewInfo(d) end
    end
    return out
end

-- One word for a macro's state: view (another class), lock (not learned), edit (the player
-- changed it), long (does not fit), on, off.
function ns.StateOf(info)
    if info.foreign then return "view" end
    if info.why == "unknown" then return "lock" end
    if info.edited then return "edit" end
    if info.why == "long" then return "long" end
    return info.on and "on" or "off"
end

-- What each key of a macro casts, for its card: { cap, name, icon, spell } with cap "press",
-- a modifier or "" (one more spell of the row above), { step, name, icon, spell } for a
-- sequence, { hint } for a line of words. Second value: the macro is a sequence.
function ns.KeyRows(info, parts)
    parts = parts or info.parts or {}
    local plain, mods, seqs = {}, {}, {}
    for _, r in ipairs(parts.rows or {}) do
        if r.seq then seqs[#seqs + 1] = r elseif r.mod then mods[#mods + 1] = r else plain[#plain + 1] = r end
    end
    local rows = {}
    local function add(cap, name, step)
        local id = ns.spellOf[name]
        rows[#rows + 1] = { cap = cap, step = step, name = name, spell = id, icon = (id and ns.SpellIcon(id)) or info.icon }
    end
    local function steps(list) for i, name in ipairs(list) do add(nil, name, i) end end
    if #seqs > 0 and #plain == 0 and #mods == 0 then
        steps(seqs[1].seq)
        return rows, true
    end
    if #plain == 0 then
        -- a focus macro: the press goes to the focus, the same key with the modifier to the target
        local one = info.def.kind == "f" and #mods > 0
        for _, r in ipairs(mods) do if r.mod ~= mods[1].mod then one = false end end
        if one then
            for i, r in ipairs(mods) do add(i == 1 and "press" or "", r.name) end
            rows[#rows + 1] = { hint = L.FOCUS_HINT:format(L["MOD_" .. mods[1].mod]) }
            for _, r in ipairs(seqs) do steps(r.seq) end
            return rows, false
        end
        rows[#rows + 1] = { cap = "press", name = info.label, icon = info.icon }
    end
    for i, r in ipairs(plain) do add(i == 1 and "press" or "", r.name) end
    for _, r in ipairs(mods) do add(r.mod, r.name) end
    for _, r in ipairs(seqs) do steps(r.seq) end
    -- a macro whose name does not say what it presses (which trinket slot) says so in a line
    if info.def.note then rows[#rows + 1] = { hint = L[info.def.note] } end
    -- a DoT or a taunt: the same key held sends it to the focus
    if info.def.text:find("{XF", 1, true) and ns.Opt(info.key, "focus") then
        rows[#rows + 1] = { hint = L.FOCUS_KEY_HINT:format(L["MOD_" .. ns.Opt(info.key, "mod")]) }
    end
    return rows, false
end

-- What the card shows of a macro: its text, its length and its keys. A macro that is not
-- learned yet shows what it will be; one the player changed shows the player's text.
function ns.CardOf(info)
    if info.card then return info.card end
    local body, parts = info.body, info.parts
    if not body and info.why == "unknown" then
        local b, why, p = ns.Pretend(ns.BodyOf, info.def)
        if b then body, parts = b, why else parts = p or parts end
    end
    if info.edited then
        local idx = ns.Find(info.key)
        local own = idx and GetMacroBody and GetMacroBody(idx)
        if own and own ~= "" then body = own end
    end
    local rows, seq = ns.KeyRows(info, parts)
    info.card = { body = body, len = body and #body or 0, rows = rows, seq = seq }
    return info.card
end

-- The icons of the other spells of a macro, for its row: at most three, each once.
function ns.Extras(info)
    local seen, out = { [tostring(info.icon)] = true }, {}
    for _, r in ipairs(ns.CardOf(info).rows) do
        local icon = r.icon and tostring(r.icon)
        if icon and not seen[icon] and #out < 3 then
            seen[icon] = true
            out[#out + 1] = r.icon
        end
    end
    return out
end

-- A macro's own options: its spell choice first, then the others in window order.
function ns.OptionsOf(info)
    local out = {}
    if info.def.picks then out[#out + 1] = "pick" end
    for _, o in ipairs(ns.OPTS) do if info.applies[o] then out[#out + 1] = o end end
    return out
end

-- The shared settings a macro has (its key, mouseover, focus, Alt on yourself), each
-- { key, own, general, value }: own is nil while the macro follows the general value.
function ns.SharedOf(info)
    local out = {}
    local t = info.def.text
    for _, o in ipairs(ns.SHARED) do
        local has = info.applies[o]
        -- a key that only parts the focus from the target means nothing without the focus
        if o == "mod" and has and not (t:find("{M[23]?}") or t:find("{NM}", 1, true)) then
            has = ns.Opt(info.key, "focus")
        end
        if has then
            out[#out + 1] = { key = o, own = ns.OptOwn(info.key, o), general = ns.General(o), value = ns.Opt(info.key, o) }
        end
    end
    return out
end

-- Does the list show a macro under these filters (its kind aside)? The search also finds a
-- macro by a spell inside it.
function ns.Shows(info, f)
    f = f or ns.filter
    if f.role and not hasRole(info.def, f.role) then return false end
    local state = f.state or "all"
    if not info.foreign and state ~= "all" then
        if state == "on" and not info.on then return false end
        if state == "off" and (info.on or info.why == "unknown") then return false end
        if state == "lock" and info.why ~= "unknown" then return false end
        if state == "edit" and not info.edited then return false end
    end
    local find = ns.Fold((tostring(f.find or ""):match("^%s*(.-)%s*$")))
    if find == "" then return true end
    if ns.Fold(info.label):find(find, 1, true) then return true end
    for _, r in ipairs(ns.CardOf(info).rows) do
        if r.name and ns.Fold(r.name):find(find, 1, true) then return true end
    end
    return false
end

-- The list of the window: the kinds as blocks { kind, items } (a learned macro before one that
-- is not), the same macros in a row (list), the count of each kind and of all before the kind
-- filter, and every macro of the class (all).
function ns.View(f)
    f = f or ns.filter
    local all = ns.Infos()
    local byKind, counts, total = {}, {}, 0
    for _, info in ipairs(all) do
        if ns.Shows(info, f) then
            local kind = info.def.kind
            counts[kind], total = (counts[kind] or 0) + 1, total + 1
            if not f.kind or f.kind == kind then
                byKind[kind] = byKind[kind] or { {}, {} }
                local part = byKind[kind][info.why == "unknown" and 2 or 1]
                part[#part + 1] = info
            end
        end
    end
    local blocks, list = {}, {}
    for _, kind in ipairs(ns.KINDS) do
        local b = byKind[kind]
        if b then
            local items = b[1]
            for _, info in ipairs(b[2]) do items[#items + 1] = info end
            for _, info in ipairs(items) do list[#list + 1] = info end
            blocks[#blocks + 1] = { kind = kind, items = items }
        end
    end
    return { blocks = blocks, list = list, counts = counts, total = total, all = all }
end

-- The macro the card shows: the chosen one while the list has it, else the list's first that
-- is on (else its first); with an empty list the chosen one stays. The card is never empty.
function ns.Chosen(view)
    local class = ns.ViewClass()
    local key = ns.sel[class]
    for _, info in ipairs(view.list) do if info.key == key then return info end end
    if #view.list > 0 then
        local pick = view.list[1]
        for _, info in ipairs(view.list) do if info.on then pick = info break end end
        ns.sel[class] = pick.key
        return pick
    end
    for _, info in ipairs(view.all) do if info.key == key then return info end end
    return view.all[1]
end

-- Two columns of blocks with these heights: the indexes of the left and of the right one. The
-- taller column is as low as it can be; while both fit under `limit`, a split that keeps the
-- blocks in their order wins.
function ns.SplitColumns(heights, gap, limit)
    local n = #heights
    local best, bestKey
    for mask = 0, 2 ^ n - 1 do
        local a, b, ha, hb = {}, {}, 0, 0
        local m = mask
        for i = 1, n do
            if m % 2 == 0 then a[#a + 1] = i; ha = ha + heights[i] else b[#b + 1] = i; hb = hb + heights[i] end
            m = math.floor(m / 2)
        end
        if #a > 0 then
            ha, hb = ha + gap * (#a - 1), hb + gap * math.max(0, #b - 1)
            local top = math.max(ha, hb)
            local fits = top <= limit
            local ordered = (#b == 0 or a[#a] < b[1]) and 0 or 1
            local key = { fits and 0 or 1, fits and ordered or 0, top, a[1] == 1 and 0 or 1 }
            local less = bestKey == nil
            if bestKey then
                for i = 1, 4 do
                    if key[i] ~= bestKey[i] then less = key[i] < bestKey[i] break end
                end
            end
            if less then best, bestKey = { a, b }, key end
        end
    end
    if not best then return {}, {}, 0 end
    return best[1], best[2], bestKey[3]
end

-- Template spells this client has no name for (a check of Data.lua against the game).
function ns.Missing()
    local out = {}
    for _, d in ipairs(ns.MACROS) do
        local function check(id) if not ns.SpellName(id) then out[#out + 1] = d.key .. ":" .. id end end
        for id in d.text:gmatch("%$%a?(%d+)") do check(tonumber(id)) end
        for _, list in ipairs(d.alts or {}) do for _, id in ipairs(list) do check(id) end end
        for _, p in ipairs(d.picks or {}) do for _, id in ipairs(p) do check(id) end end
    end
    return out
end

-- How many of our macros there are, for the hub.
function ns.Count()
    local n = 0
    for _ in pairs(ns.cdb and ns.cdb.made or {}) do n = n + 1 end
    return n
end

-- Events --------------------------------------------------------------------------------------

local SYNC = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_TALENT_UPDATE",
               "CHARACTER_POINTS_CHANGED", "UPDATE_SHAPESHIFT_FORMS", "BAG_UPDATE_DELAYED", "UPDATE_MACROS",
               "ACTIVE_TALENT_GROUP_CHANGED", "UNIT_PET", "UNIT_LEVEL", "PET_STABLE_CLOSED", "GET_ITEM_INFO_RECEIVED" }

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliSimpleMacrosDB) ~= "table" then GulliSimpleMacrosDB = {} end
        if type(GulliSimpleMacrosCharDB) ~= "table" then GulliSimpleMacrosCharDB = {} end
        ns.db, ns.cdb = GulliSimpleMacrosDB, GulliSimpleMacrosCharDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        ns.Mend(ns.cdb)
        ns.Migrate()
        ns.fresh = {}
        for _, e in ipairs(SYNC) do
            if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
                pcall(self.RegisterEvent, self, e)
            end
        end
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_MACROS" then ns.ready = true end
    if ns.paused then return end
    -- the pet's macro follows the pet; a food whose level the client still loads waits for it
    if (event == "UNIT_PET" and a1 ~= "player") or (event == "UNIT_LEVEL" and a1 ~= "pet")
        or (event == "GET_ITEM_INFO_RECEIVED" and not ns.petWait) then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if ns.pending or ns.pendingOff then ns.Sync() end
        return
    end
    ns.Soon()
end)

SLASH_GULLISIMPLEMACROS1 = "/gsm"
SLASH_GULLISIMPLEMACROS2 = "/gullisimplemacros"
SlashCmdList.GULLISIMPLEMACROS = function(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "update" then
        ns.ready, ns.macrosSeen = true, true
        if InCombatLockdown() then say(L.COMBAT_WAIT) end
        ns.Sync()
        if not InCombatLockdown() then say(L.UPDATED) end
    elseif cmd == "missing" then
        local m = ns.Missing()
        say(#m == 0 and L.MISSING_NONE or L.MISSING:format(table.concat(m, ", ")))
    else
        ns.Toggle()
    end
end

function GulliSimpleMacros_Toggle() ns.Toggle() end

local function option(key)
    return { label = L["OPT_" .. key], icon = ns.OPT_ICON[key], tip = L["D_" .. key],
             get = function() return ns.db ~= nil and ns.db[key] ~= false end,
             set = function(on) if ns.db then ns.SetPref(key, on and true or false) end end }
end

do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliSimpleMacrosDB", keys = ns.DEFAULTS } } end,
        key = "SimpleMacros",
        icon = "Interface\\AddOns\\Gulli-SimpleMacros\\icon",
        slash = "/gsm",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        pause = function(on)
            ns.paused = on
            if not on and ns.cdb then ns.Soon() end
        end,
        options = { option("mouse"), option("focus"), option("self"), option("next"), option("auto") },
        summary = function()
            if not ns.cdb then return nil end
            local n = ns.Count()
            if n == 0 then return nil end
            return L.SUMMARY:format(n), "Interface\\AddOns\\Gulli-SimpleMacros\\icon"
        end,
        reset = function()
            if not ns.db then return end
            for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
            if ns.cdb then ns.cdb.opts, ns.cdb.picks = {}, {} end
            ns.Sync()
            if ns.Refresh then ns.Refresh() end
        end,
    })
end
