-- The rules: a template of Data.lua becomes a macro body for this character (names from the
-- client, a branch whose spell is not known drops out, the player's options), and the sync that
-- writes those bodies into the character's own macros, only out of combat. A macro the player
-- edited is theirs from then on and is never written again.

local ADDON, ns = ...
local L = ns.L

ns.DEFAULTS = { mod = "shift", mouse = true, focus = true, self = true, auto = true, toast = true }
-- The options a macro may have, in the order the window shows them.
ns.OPTS = { "mouse", "focus", "self", "attack", "pet", "cancel", "chan" }
ns.GLOBAL_OPTS = { mouse = true, focus = true, self = true }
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
    ALL_NEXT = "Interface\\Icons\\Ability_Hunter_SniperShot",
    ALL_FOCUS = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    ALL_ASSIST = "Interface\\Icons\\Ability_Hunter_Pathfinding",
    ALL_HEARTH = "Interface\\Icons\\INV_Misc_Rune_01",
}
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
    attack = "Interface\\Icons\\Ability_DualWield",
    pet = "Interface\\Icons\\Ability_Hunter_BeastCall",
    cancel = "Interface\\Icons\\Ability_Druid_CatForm",
    chan = "Interface\\Icons\\Spell_Shadow_SiphonMana",
    pick = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
    auto = "Interface\\Icons\\Spell_ChargePositive",
    toast = "Interface\\Icons\\INV_Letter_15",
    mod = "Interface\\Icons\\INV_Misc_Key_03",
    tweaks = "Interface\\Icons\\INV_Misc_Food_15",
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

-- Known by its id, or another rank of it known by name (Forever keeps the ranks apart).
function ns.Known(id)
    if C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook then
        if C_SpellBook.IsSpellKnownOrInSpellBook(id) then return true end
    elseif C_SpellBook and C_SpellBook.IsSpellKnown then
        if C_SpellBook.IsSpellKnown(id) then return true end
    end
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    local name = ns.SpellName(id)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID then
            if C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook then
                return C_SpellBook.IsSpellKnownOrInSpellBook(info.spellID) and true or false
            end
            return true
        end
    end
    return false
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
    F = { "[MOD,harm,nodead]", "[@focus,harm,nodead]", "[harm,nodead]" },
    D = { "[@mouseover,help,dead]", "[help,dead]" },
}

-- The target groups of {T} or {T:extra} for these options.
function ns.Targets(kind, extra, opt, mod)
    local out = {}
    for _, g in ipairs(BASE[kind] or {}) do
        local skip = false
        if g:find("@mouseover", 1, true) and not opt("mouse") then skip = true end
        if g == "[mod:alt,@player]" and (extra or not opt("self") or mod == "alt") then skip = true end
        if kind == "F" and not opt("focus") and g ~= "[harm,nodead]" then skip = true end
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

-- The pick of a macro with choices: the player's if known, else the first known.
function ns.Pick(def, picks)
    if not def.picks then return nil end
    local i = picks and picks[def.key]
    local p = i and def.picks[i]
    if p and ns.Known(p[1]) then return i end
    for j, q in ipairs(def.picks) do if ns.Known(q[1]) then return j end end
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

-- One token of an argument: its text, or nil when its spell or item is not there.
local function token(kind, num, def, pick)
    local n = tonumber(num)
    if kind == "" then
        if n and ns.Known(n) then return ns.SpellName(n) end
    elseif kind == "p" then
        return n and ns.SpellName(n)
    elseif kind == "r" then
        if n and ns.Known(n) then
            local name = ns.SpellName(n)
            local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(n)
            if name and sub and sub ~= "" then return name .. "(" .. sub .. ")" end
            return name
        end
    elseif kind == "a" then
        local id = firstKnown(def.alts and def.alts[n or 1])
        return id and ns.SpellName(id)
    elseif kind == "P" then
        local p = pick and def.picks[pick]
        local id = p and p[num == "2" and 2 or 1]
        if id and ns.Known(id) then return ns.SpellName(id) end
    end
end

-- The best item of a list in the bags, else the one the highest known spell makes.
function ns.BestItem(list)
    for _, it in ipairs(ns.ITEMS[list] or {}) do
        if itemCount(it[1]) > 0 then return it[1] end
    end
    for _, it in ipairs(ns.ITEMS[list] or {}) do
        if ns.Known(it[2]) then return it[1] end
    end
end

-- Every $ and & token of a text; nil when one is not there.
local function resolve(text, def, pick)
    local missing = false
    local out = text:gsub("%$(%a?)(%d*)", function(kind, num)
        local v = token(kind, num, def, pick)
        if not v then missing = true return "" end
        return v
    end)
    out = out:gsub("&(%a+)", function(list)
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
        if m and g ~= "[mod:alt,@player]" then mod = m end
    end
    return mod and (L[MOD_LABEL[mod]] .. ": " .. name) or name
end

local LINE_TOKENS = {
    ["{FS}"] = { "focus", "/focus [@focus,noexists][@focus,dead]" },
    ["{ATK}"] = { "attack", "/startattack [harm,nodead]" },
    ["{PET}"] = { "pet", "/petattack [harm,nodead]" },
    ["{CF}"] = { "cancel", "/cancelform" },
}

-- Which options a template has.
function ns.Applies(def)
    local t = def.text
    return {
        mouse = t:find("{H") or t:find("{X") or t:find("{D") or nil,
        focus = t:find("{F") or nil,
        self = t:find("{H[}:]") or nil,
        attack = t:find("{ATK}", 1, true) or nil,
        pet = t:find("{PET}", 1, true) or nil,
        cancel = t:find("{CF}", 1, true) or nil,
        chan = def.chan and true or nil,
    }
end

-- The body of a template for this character: body, parts (the spells for the window) or nil
-- and why ("unknown", "long", "empty"). opt(name) says whether an option is on.
function ns.Build(def, opt, mod, pick)
    if not ns.Main(def) then return nil, "unknown" end
    mod = mod or "shift"
    local order = ns.ModOrder(mod)
    local chanName = def.chan and opt("chan") and ns.Known(def.chan) and ns.SpellName(def.chan)
    local lines, parts, seen = {}, {}, {}
    local function part(p) if p and p ~= "" and not seen[p] then seen[p] = true; parts[#parts + 1] = p end end
    for raw in (def.text .. "|"):gmatch("([^|]*)|") do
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
                local kept = {}
                for clause in (rest .. ";"):gmatch("([^;]*);") do
                    local groups, arg = splitClause(clause)
                    local text = resolve(arg, def, pick)
                    if text and text ~= "" then
                        if chanName and cmd == "/cast" then groups = addCondition(groups, "nochanneling:" .. chanName) end
                        kept[#kept + 1] = table.concat(groups) .. (#groups > 0 and " " or "") .. text
                        if cmd == "/cast" then part(partOf(groups, (text:gsub("^!", "")))) end
                    end
                end
                if #kept > 0 then lines[#lines + 1] = cmd .. " " .. table.concat(kept, "; ") end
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
                    part(table.concat(names, " > "))
                end
            elseif line ~= "" then
                local text = resolve(line, def, pick)
                if text then lines[#lines + 1] = text end
            end
        end
    end
    if #lines == 0 then return nil, "empty" end
    local body = "#showtooltip\n" .. table.concat(lines, "\n")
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

function ns.Icon(def)
    if ns.FIXED_ICON[def.key] then return ns.FIXED_ICON[def.key] end
    local m = ns.Main(def)
    if type(m) == "number" then return ns.SpellIcon(m) end
    local id = type(def.main) == "number" and def.main or tonumber(def.text:match("%$r?(%d+)"))
    if not id and type(def.main) == "table" then id = def.main[1] end
    return (id and ns.SpellIcon(id)) or ns.KIND_ICON[def.kind]
end

-- Saved state ----------------------------------------------------------------------------------

function ns.Opt(key, o)
    local cdb = ns.cdb
    local own = cdb and cdb.opts[key]
    if own and own[o] ~= nil then return own[o] end
    if ns.GLOBAL_OPTS[o] then return ns.db[o] ~= false end
    return true
end

function ns.SetOpt(key, o, value)
    ns.cdb.opts[key] = ns.cdb.opts[key] or {}
    ns.cdb.opts[key][o] = value and true or false
    ns.Sync()
end

function ns.SetPick(key, i)
    ns.cdb.picks[key] = i
    ns.Sync()
end

function ns.SetPref(key, value)
    ns.db[key] = value
    ns.Sync()
    if ns.Refresh then ns.Refresh() end
end

-- The templates of this character's class and every class, on its side.
function ns.Defs()
    local class, side = ns.Class(), ns.Faction()
    local out = {}
    for _, d in ipairs(ns.MACROS) do
        if (d.class == class or d.class == "ALL") and (not d.faction or d.faction == side) then out[#out + 1] = d end
    end
    return out
end

function ns.Def(key)
    for _, d in ipairs(ns.MACROS) do if d.key == key then return d end end
end

-- A body too long with long spell names drops Alt on yourself, then the mouseover, before it
-- gives up.
local SHORTER = { {}, { self = true }, { self = true, mouse = true } }
function ns.BodyOf(def)
    local pick = ns.Pick(def, ns.cdb.picks)
    local body, why, parts
    for _, off in ipairs(SHORTER) do
        body, why, parts = ns.Build(def, function(o) return not off[o] and ns.Opt(def.key, o) end, ns.db.mod, pick)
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

-- Our macro of a template: its index, and whether the player changed it.
function ns.Find(key)
    local made = ns.cdb.made[key]
    if not made then return nil end
    local idx = GetMacroIndexByName and GetMacroIndexByName(made.name) or 0
    if not idx or idx == 0 then return nil end
    if made.edited then return idx, true end
    local body = GetMacroBody and GetMacroBody(idx)
    if body and trim(body) ~= trim(made.body) then
        made.edited = true
        return idx, true
    end
    return idx, false
end

local function uniqueName(base)
    local name = ns.Cut(base)
    if not GetMacroIndexByName or GetMacroIndexByName(name) == 0 then return name end
    for i = 2, 9 do
        local n = ns.Cut(base, ns.MAX_NAME - 2) .. " " .. i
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
        if edited or not body or body == made.body then return end
        EditMacro(idx, made.name, nil, body)
        made.body = body
        return "edit"
    end
    if not body then return end
    if charMacros() >= ns.MaxChar() then return "full" end
    local name = uniqueName(ns.Label(def))
    if not name then return "full" end
    local idx = CreateMacro(name, ns.ICON, body, true)
    if not idx then return "full" end
    ns.cdb.made[key] = { name = name, body = body }
    return "new", name, idx
end

local function deleteOurs(key)
    local idx, edited = ns.Find(key)
    if idx and not edited and DeleteMacro then DeleteMacro(idx) end
    ns.cdb.made[key] = nil
end

-- Turns a macro on or off by the player's hand.
function ns.SetOn(key, on)
    ns.cdb.on[key] = on and true or false
    ns.cdb.seen[key] = true
    if not on then
        if InCombatLockdown() then ns.pendingOff = ns.pendingOff or {}; ns.pendingOff[key] = true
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
               "ACTIVE_TALENT_GROUP_CHANGED" }

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, event, a1)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        GulliSimpleMacrosDB = GulliSimpleMacrosDB or {}
        GulliSimpleMacrosCharDB = GulliSimpleMacrosCharDB or {}
        ns.db, ns.cdb = GulliSimpleMacrosDB, GulliSimpleMacrosCharDB
        for k, v in pairs(ns.DEFAULTS) do if ns.db[k] == nil then ns.db[k] = v end end
        for _, k in ipairs({ "on", "made", "seen", "opts", "picks" }) do ns.cdb[k] = ns.cdb[k] or {} end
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
        ns.ready = true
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
        key = "SimpleMacros",
        icon = "Interface\\AddOns\\Gulli-SimpleMacros\\icon",
        slash = "/gsm",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        pause = function(on)
            ns.paused = on
            if not on and ns.cdb then ns.Soon() end
        end,
        options = { option("mouse"), option("focus"), option("self"), option("auto") },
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
