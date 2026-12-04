-- Consumable macros: general (account-wide) macros that always use the best food, drink, buff
-- food, bandage and potion in the bags. Each character writes its own picks into them at login
-- and after the bags change, only out of combat (the game refuses macro changes in a fight), so
-- one macro on a bar works for every character. The player drags them onto a bar from the macro
-- window; unticking one deletes it, switching the tweak off leaves them as they are. A copy an
-- older version made per character becomes the general one, on the same bar buttons.

local _, ns = ...
local L = ns.L

local KEY = "macros"
local QUESTION = 134400 -- INV_Misc_QuestionMark; #showtooltip shows the item instead
local WAIT = 0.5

-- Items best first within a level: { item id, level it needs }. The highest level the character
-- may use wins; at the same level, the earlier entry (conjured before bought).
local FOOD = {
    { 19301, 51 }, { 13724, 45 }, { 8076, 45 }, { 8950, 45 }, { 8952, 45 }, { 8932, 45 }, { 8953, 45 },
    { 8948, 45 }, { 8957, 45 }, { 21552, 45 },
    { 8075, 35 }, { 4601, 35 }, { 4599, 35 }, { 3927, 35 }, { 4602, 35 }, { 4608, 35 }, { 4594, 35 },
    { 1487, 25 }, { 4544, 25 }, { 3771, 25 }, { 1707, 25 }, { 4539, 25 }, { 4607, 25 }, { 4593, 25 },
    { 1114, 15 }, { 4542, 15 }, { 3770, 15 }, { 422, 15 }, { 4538, 15 }, { 4606, 15 }, { 4592, 15 },
    { 1113, 5 }, { 4541, 5 }, { 2287, 5 }, { 414, 5 }, { 4537, 5 }, { 4605, 5 },
    { 5349, 1 }, { 4540, 1 }, { 117, 1 }, { 2070, 1 }, { 4536, 1 }, { 4604, 1 }, { 787, 1 },
}
local DRINK = {
    { 19301, 51 }, { 8079, 55 }, { 13724, 45 }, { 8078, 45 }, { 8766, 45 },
    { 8077, 35 }, { 1645, 35 }, { 3772, 25 }, { 1708, 25 }, { 2136, 15 }, { 1205, 15 },
    { 2288, 5 }, { 1179, 5 }, { 5350, 1 }, { 159, 1 },
}
local BANDAGE = {
    { 14530, 0 }, { 14529, 0 }, { 8545, 0 }, { 8544, 0 }, { 6451, 0 }, { 6450, 0 }, { 3531, 0 },
    { 3530, 0 }, { 2581, 0 }, { 1251, 0 },
}
local HEALTH = {
    { 19013, 48 }, { 19012, 48 }, { 9421, 48 }, { 13446, 45 }, { 19011, 36 }, { 19010, 36 }, { 5510, 36 },
    { 3928, 35 }, { 19009, 24 }, { 19008, 24 }, { 5509, 24 }, { 1710, 21 }, { 19007, 12 }, { 19006, 12 },
    { 5511, 12 }, { 929, 12 }, { 19005, 1 }, { 19004, 1 }, { 5512, 1 }, { 858, 3 }, { 118, 1 },
}
-- Mage food and water: with `conjured` on, any of them in the bags comes before bought food.
local CONJURED = {
    [5349] = true, [1113] = true, [1114] = true, [1487] = true, [8075] = true, [8076] = true,
    [5350] = true, [2288] = true, [2136] = true, [3772] = true, [8077] = true, [8078] = true, [8079] = true,
}
ns.CONJURED = CONJURED

-- Buff food (Well Fed): { item id, level it needs, stats }, read from Wowhead's WoW Forever
-- item pages (Forever changed many of the classic bonuses: Grilled Squid gives crit there). The
-- game's own required level wins when the client has the item. Stats: str, agi, sta, int, spi,
-- ap (attack power), sp (spell damage), heal (healing power), crit (percent). A new food goes
-- here; foods for movement, fishing, herbalism or armour are left out.
local BUFF = {
    { 238637, 55, { str = 25, sta = 10 } }, -- Prowler Steak
    { 238638, 55, { agi = 25, sta = 10 } }, -- Filet o' Flank
    { 238639, 55, { sp = 25, heal = 55, sta = 10 } }, -- Sunrise Omelette
    { 238641, 55, { ap = 20, sp = 23, heal = 44, sta = 10 } }, -- Specklefin Feast
    { 238642, 55, { ap = 20, sp = 23, heal = 44, sta = 10 } }, -- Grand Lobster Banquet
    { 13933, 45, { sp = 28 } }, -- Lobster Stew
    { 13934, 45, { ap = 40 } }, -- Mightfish Steak
    { 13935, 45, { sp = 28 } }, -- Baked Salmon
    { 20452, 45, { str = 20 } }, -- Smoked Desert Dumplings
    { 21023, 45, { sta = 25 } }, -- Dirge's Kickin' Chimaerok Chops
    { 249870, 45, { heal = 44 } }, -- Sage's Tea
    { 249876, 45, { spi = 20 } }, -- Wicked Smoothie
    { 250066, 45, { int = 20 } }, -- Soaring Pamplona
    { 250067, 45, { int = 20 } }, -- Bat Hachee
    { 250068, 45, { sta = 20 } }, -- Savory Turtle Stew
    { 250069, 45, { agi = 20 } }, -- Flank au Poivre
    { 250070, 45, { str = 20 } }, -- Bear Bruscitti
    { 250071, 45, { str = 20 } }, -- Steaming Stag Steak
    { 250072, 45, { agi = 20 } }, -- Swiftstrike Steak
    { 250075, 45, { int = 20 } }, -- Prehistoric Pulled Raptor
    { 16971, 40, { sta = 12, spi = 12 } }, -- Clamlette Surprise
    { 6887, 35, { sp = 22 } }, -- Spotted Yellowtail
    { 12212, 35, { agi = 15 } }, -- Jungle Stew
    { 12218, 35, { sta = 15 } }, -- Monster Omelet
    { 13927, 35, { ap = 30 } }, -- Cooked Glossy Mightfish
    { 13928, 35, { crit = 1 } }, -- Grilled Squid
    { 13929, 35, { crit = 1 } }, -- Hot Smoked Bass
    { 13931, 35, { sp = 22 } }, -- Nightfin Soup
    { 13932, 35, { ap = 40 } }, -- Poached Sunscale Salmon
    { 16766, 35, { sta = 15 } }, -- Undermine Clam Chowder
    { 17222, 35, { sta = 15 } }, -- Spider Sausage
    { 18045, 35, { agi = 15 } }, -- Tender Wolf Steak
    { 18254, 35, { int = 15 } }, -- Runn Tum Tuber Surprise
    { 249869, 35, { heal = 33 } }, -- Sunny Tea
    { 249875, 35, { spi = 15 } }, -- Spicy Smoothie
    { 250065, 35, { str = 15 } }, -- Savory Stag Sliders
    { 250076, 35, { int = 15 } }, -- Raptor Rouladen
    { 21217, 30, { sp = 7 } }, -- Sagefish Delight
    { 3728, 25, { agi = 10 } }, -- Tasty Lion Steak
    { 4457, 25, { int = 10 } }, -- Barbecued Buzzard Wing
    { 6038, 25, { sta = 10 } }, -- Giant Clam Scorcho
    { 8364, 25, { ap = 20 } }, -- Mithril Head Trout
    { 12215, 25, { sta = 10 } }, -- Heavy Kodo Stew
    { 12216, 25, { int = 10 } }, -- Spiced Chili Crab
    { 13851, 25, { agi = 10 } }, -- Hot Wolf Ribs
    { 20074, 25, { agi = 10 } }, -- Heavy Crocolisk Stew
    { 249868, 25, { heal = 22 } }, -- Triage Tea
    { 249874, 25, { spi = 10 } }, -- Calcified Smoothie
    { 250073, 25, { int = 10 } }, -- Raging Raptor Ribs
    { 250074, 25, { str = 10 } }, -- Bear Brisket
    { 250078, 25, { sta = 10 } }, -- Giant Scrambled Eggs
    { 274971, 25, { sp = 14 } }, -- Briny Seafood Stew
    { 274976, 25, { str = 10 } }, -- Plain Ol' Paletusk
    { 3663, 16, { sta = 3 } }, -- Murloc Fin Soup
    { 1017, 15, { agi = 5 } }, -- Seasoned Wolf Kabob
    { 2685, 15, { str = 5 } }, -- Succulent Pork Ribs
    { 3664, 15, { agi = 5 } }, -- Crocolisk Gumbo
    { 3665, 15, { sta = 5 } }, -- Curiously Tasty Omelet
    { 3666, 15, { sta = 5 } }, -- Gooey Spider Cake
    { 3727, 15, { agi = 5 } }, -- Hot Lion Chops
    { 3729, 15, { sta = 5 } }, -- Soothing Turtle Bisque
    { 5480, 15, { str = 5 } }, -- Lean Venison
    { 5527, 15, { sta = 5 } }, -- Goblin Deviled Clams
    { 12209, 15, { agi = 5 } }, -- Lean Wolf Steak
    { 12210, 15, { int = 5 } }, -- Roast Raptor
    { 12214, 15, { sta = 5 } }, -- Mystery Stew
    { 249867, 15, { heal = 11 } }, -- Root Tea
    { 249873, 15, { spi = 5 } }, -- Mrrggl Smrrthle
    { 21072, 10, { sp = 4 } }, -- Smoked Sagefish
    { 5477, 9, { int = 1 } }, -- Strider Stew
    { 6290, 7, { ap = 2 } }, -- Brilliant Smallfish
    { 724, 5, { str = 3 } }, -- Goretusk Liver Pie
    { 1082, 5, { int = 3 } }, -- Redridge Goulash
    { 2683, 5, { int = 3 } }, -- Crab Cake
    { 2684, 5, { agi = 3 } }, -- Coyote Steak
    { 2687, 5, { str = 3 } }, -- Dry Pork Ribs
    { 2888, 5, { str = 1 } }, -- Beer Basted Boar Ribs
    { 3220, 5, { str = 3 } }, -- Blood Sausage
    { 3662, 5, { agi = 3 } }, -- Crocolisk Steak
    { 3726, 5, { str = 3 } }, -- Big Bear Steak
    { 4592, 5, { ap = 10 } }, -- Longjaw Mud Snapper
    { 5095, 5, { sp = 1 } }, -- Rainbow Fin Albacore
    { 5479, 5, { sta = 3 } }, -- Crispy Lizard Tail
    { 5526, 5, { sta = 3 } }, -- Clam Chowder
    { 12213, 5, { sta = 3 } }, -- Carrion Surprise
    { 249866, 5, { heal = 7 } }, -- Royal Tea
    { 249872, 5, { spi = 3 } }, -- Slimy Smoothie
    { 250077, 5, { int = 3 } }, -- Twice-Spiced Raptor Slice
    { 250080, 5, { sta = 3 } }, -- Breakfast Omelette
    { 263509, 5, { sta = 1 } }, -- Skywall Souffle
    { 263512, 5, { int = 1 } }, -- Pincer Bites
    { 787, 1, { ap = 6 } }, -- Slitherskin Mackerel
    { 2680, 1, { agi = 1 } }, -- Spiced Wolf Meat
    { 2681, 1, { str = 1 } }, -- Roasted Boar Meat
    { 2682, 1, { int = 1 } }, -- Cooked Crab Claw
    { 5472, 1, { sta = 1 } }, -- Kaldorei Spider Kabob
    { 5474, 1, { sta = 1 } }, -- Roasted Kodo Meat
    { 5525, 1, { sta = 1 } }, -- Boiled Clams
    { 6888, 1, { sta = 1 } }, -- Herb Baked Egg
    { 6890, 1, { str = 1 } }, -- Smoked Bear Meat
    { 11584, 1, { sta = 2, spi = 2 } }, -- Cactus Apple Surprise
    { 12224, 1, { int = 1 } }, -- Crispy Bat Wing
    { 17197, 1, { sta = 2, spi = 2 } }, -- Gingerbread Cookie
    { 17198, 1, { sta = 2, spi = 2 } }, -- Egg Nog
    { 249865, 1, { heal = 2 } }, -- Peace Tea
    { 249871, 1, { spi = 1 } }, -- Venomous Smoothie
    { 250079, 1, { int = 1 } }, -- Tasty Raptor Bites
}

-- The stats a buff food should give, best first, by class and the talent tab with the most
-- points (a class with one list has it for every tab).
ns.BUFF_STATS = {
    WARRIOR = { { "str", "ap", "crit", "agi", "sta" }, { "str", "ap", "crit", "agi", "sta" }, { "sta", "str", "agi" } },
    ROGUE = { { "agi", "ap", "crit", "str", "sta" } },
    HUNTER = { { "agi", "ap", "crit", "sta" } },
    PALADIN = { { "heal", "int", "spi", "sta" }, { "sta", "str", "agi" }, { "str", "ap", "crit", "agi", "sta" } },
    DRUID = { { "sp", "int", "spi", "sta" }, { "agi", "str", "ap", "crit", "sta" }, { "heal", "int", "spi", "sta" } },
    SHAMAN = { { "sp", "int", "crit", "sta" }, { "str", "ap", "agi", "crit", "sta" }, { "heal", "int", "spi", "sta" } },
    PRIEST = { { "heal", "spi", "int", "sta" }, { "heal", "spi", "int", "sta" }, { "sp", "int", "spi", "sta" } },
    MAGE = { { "sp", "int", "crit", "spi", "sta" } },
    WARLOCK = { { "sp", "sta", "int", "spi" } },
}

local MANA = {
    { 13444, 49 }, { 13443, 41 }, { 6149, 31 }, { 3827, 22 }, { 3385, 14 }, { 2455, 5 },
}

-- The macros in panel order: key (also the switch), its list(s), the body for the picked items.
ns.MACROS = {
    { key = "food", lists = { FOOD } },
    { key = "drink", lists = { DRINK } },
    { key = "rest", lists = { FOOD, DRINK } },
    { key = "buff", lists = { BUFF }, pick = function(level, have) return ns.BestBuffFood(level, have) end },
    { key = "bandage", lists = { BANDAGE }, use = "/use [@mouseover,help,nodead][help,nodead][@player] item:%d" },
    { key = "health", lists = { HEALTH } },
    { key = "mana", lists = { MANA } },
}
ns.MACRO_LISTS = { FOOD = FOOD, DRINK = DRINK, BUFF = BUFF, BANDAGE = BANDAGE, HEALTH = HEALTH, MANA = MANA }

local function count(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    if GetItemCount then return GetItemCount(id) or 0 end
    return 0
end

local get

-- The best item of a list the bags hold for a character of this level, else nil. With
-- `conjured`, mage food and water come first whatever their level.
function ns.BestConsumable(list, level, have, conjured)
    have = have or count
    if conjured == nil then conjured = get ~= nil and get("conjured") == true end
    local best, bestLevel, bestMage
    for _, e in ipairs(list) do
        if e[2] <= level and have(e[1]) > 0 then
            local mage = conjured and CONJURED[e[1]] or false
            if not best or (mage and not bestMage) or (mage == bestMage and e[2] > bestLevel) then
                best, bestLevel, bestMage = e[1], e[2], mage
            end
        end
    end
    return best
end

local function needLevel(e)
    local info = C_Item and C_Item.GetItemInfo and { pcall(C_Item.GetItemInfo, e[1]) }
    local min = info and info[1] and info[6]
    if type(min) == "number" then return min end
    return e[2]
end

-- Retail specialization id -> the talent tab of ns.BUFF_STATS (the guardian druid is feral).
local SPEC_TAB = {
    [71] = 1, [72] = 2, [73] = 3, [65] = 1, [66] = 2, [70] = 3, [102] = 1, [103] = 2, [104] = 2,
    [105] = 3, [262] = 1, [263] = 2, [264] = 3, [256] = 1, [257] = 2, [258] = 3,
}

-- The stat list of this character: class, then its specialization, else the talent tab with
-- the most points.
function ns.BuffStats()
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local lists = ns.BUFF_STATS[class or ""]
    if not lists then return { "sta", "spi" } end
    if #lists > 1 and GetSpecialization and GetSpecializationInfo then
        local ok, i = pcall(GetSpecialization)
        local id = ok and i and select(2, pcall(GetSpecializationInfo, i))
        if SPEC_TAB[id] then return lists[SPEC_TAB[id]] or lists[1] end
    end
    local tab, most = 1, 0
    if #lists > 1 and GetNumTalentTabs and GetTalentTabInfo then
        for i = 1, math.min(GetNumTalentTabs() or 0, #lists) do
            local r = { pcall(GetTalentTabInfo, i) }
            if r[1] then
                local points = type(r[6]) == "number" and r[6] or (type(r[4]) == "number" and r[4]) or 0
                if points > most then tab, most = i, points end
            end
        end
    end
    return lists[tab] or lists[1]
end

-- The buff food for this character: the first stat of its list some food in the bags gives,
-- the most of it (then the higher level); else any buff food, the highest level first.
function ns.BestBuffFood(level, have, stats)
    have = have or count
    stats = stats or ns.BuffStats()
    local usable = {}
    for _, e in ipairs(BUFF) do
        if have(e[1]) > 0 and needLevel(e) <= level then usable[#usable + 1] = e end
    end
    for _, stat in ipairs(stats) do
        local best
        for _, e in ipairs(usable) do
            local v = e[3][stat]
            if v and (not best or v > best[3][stat] or (v == best[3][stat] and e[2] > best[2])) then best = e end
        end
        if best then return best[1] end
    end
    local best
    for _, e in ipairs(usable) do
        if not best or e[2] > best[2] then best = e end
    end
    return best and best[1]
end

local function db()
    if type(GulliToolkitDB) ~= "table" then GulliToolkitDB = {} end
    if type(GulliToolkitDB.tweakMacros) ~= "table" then GulliToolkitDB.tweakMacros = {} end
    return GulliToolkitDB.tweakMacros
end

-- The macro text for a macro: its picks now, else the item it used last (the button then shows
-- that item greyed out), else the first of its list.
function ns.MacroBody(m, level, have)
    local last = db()[m.key] or {}
    local ids = {}
    for i, list in ipairs(m.lists) do
        local id
        if m.pick then id = m.pick(level, have) else id = ns.BestConsumable(list, level, have) end
        ids[i] = id or (last.ids and last.ids[i]) or list[1][1]
    end
    local use = m.use or "/use item:%d"
    local lines = { "#showtooltip item:" .. ids[1] }
    for i, id in ipairs(ids) do
        if i == 1 or id ~= ids[1] then lines[#lines + 1] = use:format(id) end
    end
    return table.concat(lines, "\n"), ids
end

local function nameOf(m) return L["TWM_" .. m.key:upper()] end

local frame, pending, waiting

local function accountMax() return MAX_ACCOUNT_MACROS or 120 end
local function charMax() return MAX_CHARACTER_MACROS or 30 end

-- The index of the per-character macro of this name, else 0 (they follow the general ones).
local function charMacro(name)
    if not (GetNumMacros and GetMacroInfo) then return 0 end
    local _, perChar = GetNumMacros()
    for i = accountMax() + 1, accountMax() + (perChar or 0) do
        if GetMacroInfo(i) == name then return i end
    end
    return 0
end

-- The index of the general macro of this name, else 0.
local function generalMacro(name)
    if not (GetNumMacros and GetMacroInfo) then return 0 end
    local general = GetNumMacros()
    for i = 1, general or 0 do
        if GetMacroInfo(i) == name then return i end
    end
    return 0
end

-- Puts the general macro on every bar button that held the old per-character one.
local function moveButtons(from, to)
    if not (GetActionInfo and PickupMacro and PlaceAction) then return end
    for slot = 1, 180 do
        local kind, id = GetActionInfo(slot)
        if kind == "macro" and id == from then
            pcall(PickupMacro, to)
            pcall(PlaceAction, slot)
            if ClearCursor then ClearCursor() end
        end
    end
end

-- Makes, changes or deletes the macros to match the ticks; out of combat only.
function ns.UpdateMacros()
    waiting = false
    if not get then return end
    if InCombatLockdown and InCombatLockdown() then pending = true; return end
    pending = false
    if not (CreateMacro and EditMacro and GetMacroInfo and GetNumMacros) then return end
    local level = UnitLevel and UnitLevel("player") or 60
    for _, m in ipairs(ns.MACROS) do
        local saved = db()[m.key]
        local name = nameOf(m)
        local old = saved and saved.name or name
        local index = generalMacro(old)
        local mine = charMacro(old)
        if get(m.key) then
            local body, ids = ns.MacroBody(m, level)
            local general, perChar = GetNumMacros()
            if index == 0 and (general or 0) < accountMax() then
                local ok, made = pcall(CreateMacro, name, QUESTION, body)
                index = ok and type(made) == "number" and made or generalMacro(name)
            end
            if index > 0 then
                local oldName, _, oldBody = GetMacroInfo(index)
                if oldBody ~= body or oldName ~= name then pcall(EditMacro, index, name, QUESTION, body) end
                if mine > 0 and DeleteMacro then
                    moveButtons(mine, index)
                    pcall(DeleteMacro, mine)
                end
            elseif mine > 0 then
                local oldName, _, oldBody = GetMacroInfo(mine)
                if oldBody ~= body or oldName ~= name then pcall(EditMacro, mine, name, QUESTION, body) end
            elseif (perChar or 0) < charMax() then
                pcall(CreateMacro, name, QUESTION, body, true)
            elseif not ns.macrosFull then
                ns.macrosFull = true
                ns.Print(L.TWP_MAC_FULL)
            end
            db()[m.key] = { name = name, ids = ids }
        elseif saved then
            if DeleteMacro then
                if mine > 0 then pcall(DeleteMacro, mine) end
                if index > 0 then pcall(DeleteMacro, index) end
            end
            db()[m.key] = nil
        end
    end
end

local function soon()
    if waiting then return end
    waiting = true
    if C_Timer and C_Timer.After then C_Timer.After(WAIT, ns.UpdateMacros) else ns.UpdateMacros() end
end

local function onEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then ns.UpdateMacros() end
    else
        soon()
    end
end
ns.MacrosEvent = onEvent

local panel = { { kind = "head", label = L.TWP_MAC_HEAD } }
for _, m in ipairs(ns.MACROS) do
    panel[#panel + 1] = { kind = "check", key = m.key, label = L["TWP_MAC_" .. m.key:upper()] }
end
panel[#panel + 1] = { kind = "switch", key = "conjured", label = L.TWP_MAC_CONJURED }

ns.AddTweak({
    key = KEY, group = "combat", icon = "Interface\\Icons\\INV_Potion_54", star = true,
    defaults = { food = true, drink = true, rest = false, buff = false, bandage = false, health = true, mana = false,
        conjured = true },
    panel = panel,
    enable = function(g)
        get = g
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", onEvent)
        frame:RegisterEvent("BAG_UPDATE_DELAYED")
        frame:RegisterEvent("PLAYER_LEVEL_UP")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
        ns.TweakListen(frame, "UPDATE_MACROS")
        ns.TweakListen(frame, "PLAYER_TALENT_UPDATE")
        ns.TweakListen(frame, "CHARACTER_POINTS_CHANGED")
        ns.TweakListen(frame, "PLAYER_SPECIALIZATION_CHANGED")
        ns.UpdateMacros()
    end,
    disable = function()
        if frame then frame:UnregisterAllEvents() end
        get, pending = nil, false
    end,
    changed = function(_, _, g) get = g; ns.UpdateMacros() end,
})
