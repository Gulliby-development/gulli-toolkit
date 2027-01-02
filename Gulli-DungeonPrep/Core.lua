-- Dungeon Journal: each dungeon's quests (in the log, can take now and where, not yet), their
-- rewards and chains, and the way there with the entrance. Journal.lua adds the bosses and their
-- loot. What runs out on the road (repairs, food, the hearthstone) is the hub's Ready card.

local ADDON, ns = ...
local L = ns.L

local function data()
    return ns.Data or { dungeons = {}, byDungeon = {}, quest = {} }
end

-- Settings: the switches. Each change goes through ns.Set.
ns.DEFAULTS = {
    keys = true, remind = true, tomtom = true, hideLater = false,
    warnEnter = true, wishAlert = true, learn = true, mainOnly = true,
    -- the dungeon map inside the game's world map (M), off until proven in the game
    -- (owner's request of 2026-12-02: off by default, marked alpha)
    worldMap = false,
    -- the player's arrow on the dungeon map (owner's request of 2026-12-31: on at first, everywhere)
    arrow = true,
    -- the run tracker shows by itself inside a dungeon (owner's decision of 2026-12-02: on at
    -- first, the one frame of the journal that is; it is on the screen only inside a dungeon)
    runTracker = true,
    -- while the run tracker is on, the rares of the dungeon go into Gulli Mob Finder's list
    -- (owner's request of 2026-12-03: on at first, a switch under the tracker's)
    runRares = true,
    runNote = true,
    runHeight = 400,
    -- a tactic posted to the raid goes out as a raid warning (off at first: a plain raid line)
    tacWarn = false,
}

function ns.Get(key)
    local v = ns.db and ns.db[key]
    if v == nil then return ns.DEFAULTS[key] end
    return v
end

function ns.Set(key, value)
    if ns.db then ns.db[key] = value end
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshTracker then ns.RefreshTracker() end
    if ns.RefreshRun then ns.RefreshRun(true) end
end

-- Puts every setting back to its default and shows hidden quests again.
function ns.Reset()
    if not ns.db then return end
    for k in pairs(ns.DEFAULTS) do ns.db[k] = nil end
    ns.db.hidden = {}
    ns.db.sort, ns.db.raidSort, ns.db.trackerMax = nil, nil, nil
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshTracker then ns.RefreshTracker() end
    if ns.RefreshRun then ns.RefreshRun(true) end
end

-- The arrow found out that the game does not let it see the player's place (Locate.lua): one line in
-- the chat, once for each version of the game; the setting says it all the time.
function ns.OnBlind()
    local version = GetBuildInfo and select(2, GetBuildInfo())
    version = tostring(version)
    if not (ns.db and ns.Get("arrow")) or ns.db.arrowTold == version then return end
    ns.db.arrowTold = version
    print("|cff9ad0ffGulli-DungeonPrep|r: " .. L.LOC_BLIND)
end

function ns.Hidden(id) return ns.db and ns.db.hidden and ns.db.hidden[id] == true end

function ns.SetHidden(id, on)
    if not ns.db then return end
    if type(ns.db.hidden) ~= "table" then ns.db.hidden = {} end
    ns.db.hidden[id] = on and true or nil
    if ns.Refresh then ns.Refresh() end
end

-- Game API wrappers.
local Q = C_QuestLog or {}
local function questDone(id)
    if Q.IsQuestFlaggedCompleted then return Q.IsQuestFlaggedCompleted(id) end
    return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(id) or false
end
local function onQuest(id)
    if Q.IsOnQuest then return Q.IsOnQuest(id) end
    return Q.GetLogIndexForQuestID and Q.GetLogIndexForQuestID(id) ~= nil or false
end
local function areaName(id)
    local name = id and id > 0 and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
    return (type(name) == "string" and name ~= "") and name or nil
end
ns.AreaName = areaName
local function itemCount(id)
    return ((C_Item and C_Item.GetItemCount) or GetItemCount or function() return 0 end)(id) or 0
end
-- Asks the client for an item once per ASK_AGAIN seconds, and never again for one the server
-- refused: each answer redraws the page, and a page that asks again on every draw never rests.
ns.ASK_AGAIN = 30
local askedAt = {}
function ns.AskItem(id)
    if not (id and C_Item and C_Item.RequestLoadItemDataByID) then return end
    if ns.ItemRefused and ns.ItemRefused(id) then return end
    local t = (GetTime and GetTime()) or 0
    if askedAt[id] and t - askedAt[id] < ns.ASK_AGAIN then return end
    askedAt[id] = t
    C_Item.RequestLoadItemDataByID(id)
end
local function itemInfo(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, link, quality, ilvl, _, _, _, _, equipLoc, icon, _, classID, subclassID = get(id)
    if not name then ns.AskItem(id) end
    return name, link, quality, ilvl, equipLoc, icon, classID, subclassID
end

-- Whether bit `id` (1-based) is set in a race or class mask; 0 means everyone. Masks pass
-- 2^32 on Forever, past what bit.band takes, so this uses plain arithmetic.
local function hasBit(mask, id)
    if not mask or mask == 0 or not id then return true end
    return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

-- A race mask with every original race of the player's side is a quest for that whole side:
-- the new races WoW Forever added (none of the data's bits) take it too.
local SIDE_RACES = { Horde = { 2, 5, 6, 8 }, Alliance = { 1, 3, 4, 7 } }
local function raceFits(mask)
    local race = select(3, UnitRace("player"))
    if hasBit(mask, race) then return true end
    local all = SIDE_RACES[UnitFactionGroup and UnitFactionGroup("player") or ""]
    if not all then return false end
    for _, r in ipairs(all) do if not hasBit(mask, r) then return false end end
    return true
end

local FACTION = { Alliance = "A", Horde = "H" }

local function forMe(q)
    local side = q[11] or ""
    if side ~= "" and FACTION[UnitFactionGroup("player") or ""] and side ~= FACTION[UnitFactionGroup("player")] then
        return false
    end
    return raceFits(q[4]) and hasBit(q[5], select(3, UnitClass("player")))
end

-- The rank and the name (in the client's language) of a profession of this character by its
-- skill line; no rank without it, and nil, nil, true on a client that cannot tell.
local function profession(line)
    if not (GetProfessions and GetProfessionInfo) then return nil, nil, true end
    local list = { GetProfessions() } -- may hold gaps
    for i = 1, 6 do
        if list[i] then
            local name, _, rank, _, _, _, has = GetProfessionInfo(list[i])
            if has == line then return rank or 0, name end
        end
    end
end

-- What a quest asks of a profession (D.skill): nil when it asks nothing or the character has the
-- rank, else { line, rank, name, lacks = true without the profession }.
local function skillMissing(id)
    local D = data()
    local ask = D.skill and D.skill[id]
    if not ask then return nil end
    local rank, name, unsure = profession(ask[1])
    if unsure or (rank and rank >= ask[2]) then return nil end
    return { line = ask[1], rank = ask[2], name = name, lacks = rank == nil or nil }
end

-- A profession's quest is not for a character without it, like another class's quest, unless it
-- is in the log or done.
local function forMyTrade(id)
    local miss = skillMissing(id)
    return not (miss and miss.lacks) or onQuest(id) or questDone(id)
end

-- The highest quest level that is gray for this player level.
function ns.GrayLevel(level) return ns.Game.GrayLevel(level) end

-- The game's quest colours: red, orange, yellow, green, gray.
ns.DIFF_COLOR = {
    IMPOSSIBLE = { 1.00, 0.10, 0.10, 1 }, VERYDIFFICULT = { 1.00, 0.50, 0.25, 1 },
    DIFFICULT = { 1.00, 0.82, 0.00, 1 }, STANDARD = { 0.25, 0.75, 0.25, 1 }, TRIVIAL = { 0.50, 0.50, 0.50, 1 },
}

-- How hard a quest of this level is for the player, as the game colours it.
function ns.Difficulty(questLevel, level)
    local diff = questLevel - level
    if diff >= 5 then return "IMPOSSIBLE" end
    if diff >= 3 then return "VERYDIFFICULT" end
    if diff >= -2 then return "DIFFICULT" end
    if questLevel > ns.GrayLevel(level) then return "STANDARD" end
    return "TRIVIAL"
end

-- The same colours for a dungeon: red below its range, orange just below, yellow in its
-- lower half, green in the upper half, gray above it.
-- A level range as players read it: one number when both ends are the same (owner, 2026-12-11)
function ns.LevelRange(lo, hi)
    if not lo then return "" end
    if not hi or lo == hi then return tostring(lo) end
    return lo .. "-" .. hi
end

function ns.DungeonDifficulty(d, level)
    if level < d.min - 2 then return "IMPOSSIBLE" end
    if level < d.min then return "VERYDIFFICULT" end
    if level <= (d.min + d.max) / 2 then return "DIFFICULT" end
    if level <= d.max then return "STANDARD" end
    return "TRIVIAL"
end

-- The wings the journal shows as dungeons of their own (owner's decision of 2026-12-01): each
-- shares its instance's area ids, so its name is its DG_ text and the game's zone names the
-- instance (WINGS in tools/dungeonprep/build_data.py).
-- Wing -> the instance's English name, as an English client's GetInstanceInfo gives it.
ns.WINGS = { LBRS = "Blackrock Spire", UBRS = "Blackrock Spire", DME = "Dire Maul", DMW = "Dire Maul",
             DMN = "Dire Maul", STRATL = "Stratholme", STRATU = "Stratholme" }

-- A game icon for each dungeon, by key.
ns.ICONS = {
    RFC = "Spell_Fire_Fire", WC = "Spell_Nature_Sleep", DM = "INV_Pick_02", SFK = "Ability_Hunter_Pet_Wolf",
    BFD = "Spell_Frost_SummonWaterElemental", STOCKS = "INV_BannerPVP_02", GNOMER = "INV_Gizmo_02",
    RFK = "Ability_Hunter_Pet_Boar", SM = "Spell_Holy_HolyBolt", RFD = "Spell_Shadow_AnimateDead",
    ULDA = "INV_Misc_StoneTablet_05", ZF = "INV_Misc_Head_Troll_01", MARA = "Spell_Nature_ResistNature",
    ST = "INV_Misc_Head_Dragon_Green", BRD = "Spell_Fire_Volcano", LBRS = "Ability_Warrior_BattleShout",
    UBRS = "INV_Misc_Head_Dragon_Black", DME = "Spell_Nature_Thorns", DMW = "INV_Misc_Book_07",
    DMN = "INV_Crown_01", SCHOLO = "INV_Misc_Bone_HumanSkull_01", STRATL = "INV_Misc_Bandage_15",
    STRATU = "Spell_Shadow_RaiseDead",
    THANES = "INV_Misc_Head_Dwarf_01", LORDAERON = "Ability_Creature_Disease_02", EXCAVATION = "INV_Misc_Shovel_01",
    DALARAN = "Spell_Holy_MagicalSentry", DROWNED = "INV_Misc_Idol_03", KROLDOK = "INV_Misc_Head_Orc_01",
    ALCAZ = "INV_Misc_Bandana_03", BLACKMAW = "Ability_Druid_Maul", SHAPERS = "INV_Misc_Gem_Crystal_02",
    -- the raids
    HYJAL = "Spell_Nature_Tranquility", BARROW = "Spell_Shadow_Twilight", ONYXIA = "INV_Misc_Head_Dragon_01",
}

function ns.Icon(key)
    return "Interface\\Icons\\" .. (ns.ICONS[key] or "INV_Misc_QuestionMark")
end

-- The game's own dungeon pictures: the Encounter Journal instance (its banner) and the file
-- name both the journal banner and the dungeon finder portrait use. WoW Forever's own dungeons
-- have none and keep their icon.
ns.ART = {
    RFC = { 226, "RagefireChasm" }, WC = { 240, "WailingCaverns" }, DM = { 63, "TheDeadmines", "Deadmines" },
    SFK = { 64, "ShadowfangKeep" }, BFD = { 227, "BlackfathomDeeps" },
    STOCKS = { 238, "TheStockade", "StormwindStockades" }, GNOMER = { 231, "Gnomeregan" },
    RFK = { 234, "RazorfenKraul" }, SM = { 316, "ScarletMonastery" }, RFD = { 233, "RazorfenDowns" },
    ULDA = { 239, "Uldaman" }, ZF = { 241, "ZulFarrak", "ZulFarak" }, MARA = { 232, "Maraudon" },
    ST = { 237, "SunkenTemple" }, BRD = { 228, "BlackrockDepths" },
    LBRS = { 229, "BlackrockSpire" }, UBRS = { 229, "BlackrockSpire" }, DME = { 230, "DireMaul" },
    DMW = { 230, "DireMaul" }, DMN = { 230, "DireMaul" }, SCHOLO = { 246, "Scholomance" },
    STRATL = { 236, "Stratholme" }, STRATU = { 236, "Stratholme" },
    ONYXIA = { 760, "OnyxiasLair" },
}

-- WoW Forever's own dungeons have no journal picture: ours, drawn for the addon
-- (tools/dungeonprep/banners/, made into Banners/<KEY>.tga by tools/dungeonprep/banners.py).
ns.OWN_BANNERS = { THANES = true, LORDAERON = true, EXCAVATION = true, DALARAN = true, DROWNED = true,
                   KROLDOK = true, ALCAZ = true, BLACKMAW = true, SHAPERS = true,
                   -- the wings of one instance share the game's pictures: each has its own first
                   LBRS = true, UBRS = true, DME = true, DMW = true, DMN = true, STRATL = true, STRATU = true,
                   HYJAL = true, BARROW = true, ONYXIA = true }

-- The loading screen the game shows on the way into each dungeon: its file id in the client
-- (Map.LoadingScreenID, then LoadingScreens: the classic 4:3 screen, or for Forever's own
-- dungeons the 2992x1684 main image) and the height, 0 to 1, the band is centred on.
ns.LOADING = {
    RFC = { 131862, 0.53 }, WC = { 131882, 0.5 }, DM = { 131833, 0.49 }, SFK = { 131869, 0.55 },
    BFD = { 131823, 0.45 }, STOCKS = { 131870, 0.49 }, GNOMER = { 131841, 0.49 }, RFK = { 131865, 0.49 },
    SM = { 131852, 0.49 }, RFD = { 131864, 0.48 }, ULDA = { 131876, 0.47 }, ZF = { 131885, 0.57 },
    MARA = { 131850, 0.49 }, ST = { 131872, 0.49 }, BRD = { 131824, 0.49 }, LBRS = { 131825, 0.46 },
    UBRS = { 131825, 0.46 }, DME = { 131835, 0.5 }, DMW = { 131835, 0.5 }, DMN = { 131835, 0.5 },
    SCHOLO = { 131868, 0.51 }, STRATL = { 131871, 0.49 }, STRATU = { 131871, 0.49 },
    ALCAZ = { 7963734, 0.5, true }, BLACKMAW = { 7963784, 0.5, true }, DALARAN = { 7963775, 0.5, true },
    EXCAVATION = { 7963777, 0.5, true }, KROLDOK = { 7963780, 0.5, true }, LORDAERON = { 7963782, 0.5, true },
    DROWNED = { 7963741, 0.5, true }, THANES = { 7963781, 0.5, true }, SHAPERS = { 7963783, 0.5, true },
}

-- A classic screen is a 4:3 picture in a square texture, painted between the logo band
-- (0.17) and the parchment (0.80); a Forever one shows its picture in rows 266-1418 of 1684.
local SCREEN = { classic = { 4 / 3, 0.17, 0.80 }, forever = { 2992 / 1684, 266 / 1684, 1418 / 1684 } }

-- Texture coordinates of a band `aspect` times wider than high across the whole screen.
function ns.LoadingCoords(key, aspect)
    local l = ns.LOADING[key]
    if not l then return nil end
    local s = SCREEN[l[3] and "forever" or "classic"]
    local h = math.min(s[1] / aspect, s[3] - s[2])
    local c = math.max(s[2] + h / 2, math.min(s[3] - h / 2, l[2]))
    return { 0, 1, c - h / 2, c + h / 2 }
end

local JOURNAL_TC = { 0, 0.68359375, 0.08, 0.62 }
local OWN_TC = { 0, 1, 0.1, 0.9 }
ns.VIGNETTE = "Interface\\AddOns\\Gulli-DungeonPrep\\Art\\Vignette" -- our banners' darker edges in a tile

-- The dungeon's banner pictures for a band `aspect` times wider than high, best first, each
-- { file, texcoords }: a Forever dungeon's own loading screen first, else ours (owner's pick of
-- 2026-12-11: the drawn ink sketches), then the loading screen and the journal banner (a file id when the client has the journal, else its
-- path). The caller takes the first file that loads.
function ns.Banners(key, aspect)
    local list = {}
    local own = ns.OWN_BANNERS[key] and { "Interface\\AddOns\\Gulli-DungeonPrep\\Banners\\" .. key, OWN_TC }
    local l = ns.LOADING[key]
    -- a Forever dungeon's own loading screen comes before ours (owner, 2026-12-11)
    local gameFirst = l and l[3]
    if own and not gameFirst then list[1] = own end
    if l then list[#list + 1] = { l[1], ns.LoadingCoords(key, aspect or 2.6) } end
    if own and gameFirst then list[#list + 1] = own end
    local a = ns.ART[key]
    if a then
        local file = "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-" .. a[2]
        if EJ_GetInstanceInfo then
            local ok, _, _, _, button = pcall(EJ_GetInstanceInfo, a[1])
            if ok and button and button ~= 0 and button ~= "" then file = button end
        end
        list[#list + 1] = { file, JOURNAL_TC }
    end
    return list
end

-- The dungeon finder's round portrait files of a dungeon, best first (none for Forever's own).
function ns.Portraits(key)
    local a = ns.ART[key]
    if not a then return {} end
    local list = { "Interface\\LFGFrame\\LFGIcon-" .. a[2] }
    if a[3] then list[2] = "Interface\\LFGFrame\\LFGIcon-" .. a[3] end
    return list
end

-- Dungeons in level order: { key, areas, name, min, max, fits, raid }. A raid (D.raids) has
-- `raid`, how many players it takes: the contents list it apart (ns.IsRaid).
function ns.IsRaid(key)
    local r = data().raids
    return type(r) == "table" and r[key] ~= nil
end
function ns.Dungeons(level)
    local out = {}
    local raids = data().raids or {}
    for _, d in ipairs(data().dungeons) do
        out[#out + 1] = { key = d[1], areas = d[2], en = d[3], min = d[4], max = d[5], raid = raids[d[1]],
                          fits = level >= d[4] - 2 and level <= d[5],
                          entrance = d[6] and { area = d[6], x = d[7] or 0, y = d[8] or 0 } }
    end
    return out
end

-- The game's name of the dungeon; a Forever dungeon the client has no area for has a DG_ text.
-- Takes a row of ns.Dungeons or a dungeon's key.
function ns.DungeonName(d)
    if type(d) == "string" then
        local key = d
        d = nil
        for _, x in ipairs(ns.Dungeons(1)) do if x.key == key then d = x break end end
    end
    if not (d and d.key) then return "" end
    -- a wing of an instance (ns.WINGS) by its own name: the game's area names the whole instance
    local own = ns.Text("DG_" .. d.key)
    if ns.WINGS[d.key] and own then return own end
    return areaName(d.areas and d.areas[1]) or own or d.en
end

-- The dungeon for this level: of those whose range holds it, the one that starts highest.
function ns.Suggest(level)
    local best
    for _, d in ipairs(ns.Dungeons(level)) do
        if not d.raid and level >= d.min and level <= d.max and (not best or d.min >= best.min) then best = d end
    end
    return best or ns.Dungeons(level)[1]
end

-- The first earlier quest still missing: { id, name, who, area, x, y }, from the dungeon quests or D.pre.
local function missing(q)
    local D = data()
    local ids = {}
    for _, p in ipairs(q[8] or {}) do if not questDone(p) then ids[#ids + 1] = p end end
    if #(q[9] or {}) > 0 then
        local one = false
        for _, p in ipairs(q[9]) do if questDone(p) then one = true end end
        if not one then ids[#ids + 1] = q[9][1] end
    end
    for _, p in ipairs(ids) do
        local d = D.quest[p]
        if d then return { id = p, name = d[1], who = d[6], area = d[7], x = d[12] or 0, y = d[13] or 0 } end
        d = D.pre and D.pre[p]
        if d then return { id = p, name = d[1], who = d[3], area = d[4], x = d[5] or 0, y = d[6] or 0 } end
    end
    if ids[1] then return { id = ids[1] } end
end

local function matches(entry, text)
    if not text or text == "" then return true end
    text = ns.Game.Fold(text)
    local function has(s) return s and s ~= "" and ns.Game.Fold(s):find(text, 1, true) ~= nil end
    if has(entry.name) or has(entry.who) or has(entry.turnin and entry.turnin.who) then return true end
    for _, t in ipairs(entry.targets or {}) do if has(t) then return true end end
    return false
end

-- One dungeon quest as the window shows it.
local function entryOf(id, q)
    local D = data()
    local entry = { id = id, name = (Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)) or q[1],
                    level = q[2], minLevel = q[3], who = q[6], area = q[7], side = q[11] or "",
                    x = q[12] or 0, y = q[13] or 0, step = q[18] or 0, steps = q[19] or 0,
                    reward = D.reward and D.reward[id], targets = D.target and D.target[id],
                    text = (D.L and D.L.text[id]) or (D.text and D.text[id]), tips = D.tips and D.tips[id],
                    class = (q[5] or 0) ~= 0 }
    -- The client's language where Data_<lang>.lua has it (D.L), else English.
    local own = D.L and D.L.tips[id]
    if own and entry.tips then
        entry.tips = { t = own.t or entry.tips.t, d = own.d or entry.tips.d, h = own.h or entry.tips.h }
    end
    if q[14] and q[14] ~= "" then
        entry.turnin = { who = q[14], area = q[15] or 0, zone = areaName(q[15]), x = q[16] or 0, y = q[17] or 0 }
    end
    return entry
end

-- The weekly quest In Demand (Pix Xizzix, Booty Bay, level 60) asks for one set of three
-- dungeon items a week; the data lists all four sets as copies of one quest (q[10]). The set
-- of the week is learned when the player sees it (the quest page, Pix's list, the accept),
-- kept account-wide until the weekly reset, and the other sets wait as "not this week".
-- A new set is a row here, with a case in the In Demand test.
ns.IN_DEMAND = {
    [96075] = { "LBRS", "UBRS", "BRD" },        -- Blackrock Legal Records
    [96076] = { "DME", "DMW", "DMN" },          -- Ancient Elven Curiosities
    [96087] = { "SCHOLO", "STRATU", "STRATL" }, -- Plague Records
    [96088] = { "ST", "BLACKMAW", "SHAPERS" },  -- Titan Relics
}

local function clock() return (time and time()) or 0 end

-- Notes the set the game offers this week. Only a quest of ns.IN_DEMAND counts.
function ns.NoteInDemand(id)
    if type(id) ~= "number" or not ns.IN_DEMAND[id] or not ns.db then return false end
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
        and C_DateAndTime.GetSecondsUntilWeeklyReset()
    if type(left) ~= "number" or left <= 0 then return false end
    local was = ns.InDemand()
    ns.db.inDemand = { q = id, till = clock() + left }
    return was ~= id
end

-- This week's set: its quest id and whether this character handed it in, or nil while the
-- week's set is not known. A quest of the sets in the log or handed in is this week's (the
-- game takes it away at the weekly reset), else what was noted this week.
function ns.InDemand()
    for id in pairs(ns.IN_DEMAND) do
        if questDone(id) then return id, true end
    end
    for id in pairs(ns.IN_DEMAND) do
        if onQuest(id) then return id, false end
    end
    local w = ns.db and ns.db.inDemand
    if type(w) == "table" and type(w.q) == "number" and ns.IN_DEMAND[w.q]
        and type(w.till) == "number" and w.till > clock() then
        return w.q, false
    end
    return nil
end

-- The dungeons of the week's set while it waits for this character (known, not handed in,
-- level 60): a list of keys, empty otherwise.
function ns.InDemandKeys(level)
    level = level or (UnitLevel and UnitLevel("player")) or 1
    local id, done = ns.InDemand()
    if not id or done then return {} end
    local q = data().quest[id]
    if level < ((q and q[3]) or 60) then return {} end
    return ns.IN_DEMAND[id]
end

function ns.InDemandOf(key, level)
    for _, k in ipairs(ns.InDemandKeys(level)) do if k == key then return true end end
    return false
end

-- Pix Xizzix's list: the quest he offers is the week's.
function ns.NoteInDemandGossip()
    local G = C_GossipInfo
    if not (G and G.GetAvailableQuests) then return false end
    local ok, list = pcall(G.GetAvailableQuests)
    if not ok or type(list) ~= "table" then return false end
    local changed = false
    for _, q in ipairs(list) do
        if type(q) == "table" and ns.NoteInDemand(q.questID) then changed = true end
    end
    return changed
end

-- Where a quest stands for this character: "done", "hidden", "log", "closed" (another quest
-- of its group was taken), "later" (with entry.why and entry.need) or "take".
local function stateOf(entry, q, level)
    local id = entry.id
    if questDone(id) then return "done" end
    if ns.Hidden(id) then return "hidden" end
    if onQuest(id) then return "log" end
    for _, other in ipairs(q[10] or {}) do if questDone(other) then return "closed" end end
    if ns.IN_DEMAND[id] then
        local week = ns.InDemand()
        if week and week ~= id then
            entry.why = "WHY_NOT_WEEK"
            return "later"
        end
    end
    local pre = true
    for _, p in ipairs(q[8] or {}) do if not questDone(p) then pre = false end end
    if #(q[9] or {}) > 0 then
        local one = false
        for _, p in ipairs(q[9]) do if questDone(p) then one = true end end
        pre = pre and one
    end
    if not pre then
        entry.why = "WHY_EARLIER"
        entry.need = missing(q)
        return "later"
    elseif level < entry.minLevel then
        entry.why = "WHY_LEVEL"
        return "later"
    end
    local skill = skillMissing(id)
    if skill then
        entry.why, entry.need = "WHY_SKILL", skill
        return "later"
    end
    return "take"
end

-- The levelling chains of a dungeon (D.main): quest id -> true, or nil when the data has none.
local mainSets = {}
function ns.MainSet(key)
    local D = data()
    local ids = D.main and D.main[key]
    if not ids or #ids == 0 then return nil end
    if not mainSets[key] then
        local set = {}
        for _, id in ipairs(ids) do set[id] = true end
        mainSets[key] = set
    end
    return mainSets[key]
end

-- The quests the window shows for a dungeon: only its levelling chains while mainOnly is on
-- and the data has them, else every quest that touches it. A raid always shows every quest: its
-- pages have no Quests tab, so nobody could turn the switch off there.
function ns.ShownSet(key)
    if ns.Get("mainOnly") and not ns.IsRaid(key) then return ns.MainSet(key) end
end

-- The quests of a dungeon for this character, one entry per chain: the quests of a chain show
-- as one card, named by its last step in the dungeon (`head`), whose state is the state of the
-- step to do now (the first of its dungeon steps that is not done). Lists: log (in the quest
-- log), take (can take now), later (level too low or an earlier quest missing), and a done
-- count of whole chains. A chain with a step the player hid goes to `hidden` instead;
-- `filter` is a text to find in the name, the quest givers or the mobs of any of its steps.
-- Only the levelling chains count while ns.ShownSet gives them; `more` is how many other
-- quests of the dungeon are for this character then.
local NOW = { log = 1, take = 2, later = 3 }
-- The tier 0.5 set chain (D.set) shows only at this level, in its own list (`set`), never in
-- the others or the counts, so a levelling character never sees quests it cannot take.
ns.SET_LEVEL = 60
function ns.SetSet(key)
    local D = data()
    local ids = D.set and D.set[key]
    if not ids then return nil end
    local set = {}
    for _, id in ipairs(ids) do set[id] = true end
    return set
end

function ns.Quests(key, level, filter)
    local D = data()
    local function lists() return { log = {}, take = {}, later = {}, hidden = {}, finished = {}, done = 0 } end
    local out = lists()
    out.more = 0
    local main, shown = ns.MainSet(key), ns.ShownSet(key)
    local setOf = ns.SetSet(key) or {}
    local top = (level or 0) >= ns.SET_LEVEL
    local mine, order, setOrder = {}, {}, {}
    for _, id in ipairs(D.byDungeon[key] or {}) do
        local q = D.quest[id]
        if not q or mine[id] or not forMe(q) or not forMyTrade(id) then
            -- not for this character
        elseif setOf[id] then
            if top then
                local entry = entryOf(id, q)
                entry.set = true
                entry.state = stateOf(entry, q, level)
                mine[id] = entry
                setOrder[#setOrder + 1] = id
            end
        elseif shown and not shown[id] then
            out.more = out.more + 1
        else
            local entry = entryOf(id, q)
            entry.main = main ~= nil and main[id] == true
            entry.state = stateOf(entry, q, level)
            mine[id] = entry
            order[#order + 1] = id
        end
    end
    -- The head of a quest: the last step of its chain that is a quest of this list (two
    -- quests that both lead to it, such as Testing the Wells and Murloc Gills, share it).
    local chainOf = function(id) return (D.chain and D.chain[id]) or { id } end
    local byLevel = function(a, b) if a.level ~= b.level then return a.level < b.level end return a.name < b.name end
    local function group(ids, into, isSet)
        -- A chain step that is not on the list may have a copy that is (q[10]: State Secrets ends
        -- at Nazgrel for the Horde, Renzik for the Alliance or Rix Xizzix for both).
        local onList = function(id)
            if mine[id] and (mine[id].set == true) == isSet then return id end
            local q = D.quest[id]
            for _, other in ipairs(q and q[10] or {}) do
                if mine[other] and (mine[other].set == true) == isSet then return other end
            end
        end
        local groups, heads = {}, {}
        for _, id in ipairs(ids) do
            local chain, head = chainOf(id), id
            for i = #chain, 1, -1 do
                local step = onList(chain[i])
                if step then head = step break end
            end
            if not groups[head] then groups[head] = {}; heads[#heads + 1] = head end
            local g = groups[head]
            g[#g + 1] = id
        end
        for _, head in ipairs(heads) do
            local members, chain = groups[head], chainOf(head)
            local pos = function(id) for i, c in ipairs(chain) do if c == id then return i end end return 0 end
            table.sort(members, function(a, b) return pos(a) < pos(b) end)
            -- A step before a done one counts as done too (the game may not flag every old step).
            local last = 0
            for i, id in ipairs(members) do if mine[id].state == "done" then last = i end end
            -- The step to do now: one in the log first, then one to take, then one for later.
            local cur, hidden, found = nil, nil, false
            for i, id in ipairs(members) do
                local e = mine[id]
                if e.state == "hidden" then hidden = hidden or e end
                if i > last and NOW[e.state] and (not cur or NOW[e.state] < NOW[cur.state]) then cur = e end
                if filter and filter ~= "" and matches(e, filter) then found = true end
            end
            local h = mine[head]
            local entry = hidden or cur or h
            if #members > 1 then
                entry.head = { id = head, name = h.name, level = h.level }
                entry.members = members
            end
            if not filter or filter == "" then found = true end
            local state = hidden and "hidden" or (cur and cur.state) or h.state
            if state == "done" then
                into.done = into.done + 1
                if found then into.finished[#into.finished + 1] = entry end
            elseif state ~= "closed" and found then
                local list = into[state]
                list[#list + 1] = entry
            end
        end
        table.sort(into.log, byLevel); table.sort(into.take, byLevel); table.sort(into.later, byLevel)
        table.sort(into.hidden, byLevel); table.sort(into.finished, byLevel)
    end
    group(order, out, false)
    out.set = lists()
    group(setOrder, out.set, true)
    return out
end

-- The quests Lead me and the tracker follow: ns.Quests, and at the top level the tier 0.5 set
-- quests in the log; the set's quests to take and waiting join once the player began the set
-- (one in the log or done) or opened its list, so a 60 who never wanted it is not led to it.
function ns.GuideQuests(key, level)
    local q = ns.Quests(key, level)
    local set = q.set
    if not set or #set.log + #set.take + #set.later == 0 then return q end
    local out = { log = {}, take = {}, later = {}, hidden = q.hidden, finished = q.finished, done = q.done, set = set }
    local begun = #set.log > 0 or set.done > 0 or ns.showSet
    for _, g in ipairs({ "log", "take", "later" }) do
        for _, x in ipairs(q[g]) do out[g][#out[g] + 1] = x end
        if g == "log" or begun then
            for _, x in ipairs(set[g]) do out[g][#out[g] + 1] = x end
        end
    end
    return out
end

-- How many quests of a dungeon are in the log, to take, for later and done (for the list
-- of dungeons and the dungeon's header).
function ns.Counts(key, level)
    local q = ns.Quests(key, level)
    return { log = #q.log, take = #q.take, later = #q.later, done = q.done }
end

-- One dungeon quest with everything its page shows, or nil: the list entry plus `state`
-- (see stateOf), `chain` (ns.Chain) and `objectives` (ns.Objectives).
-- A chain step outside the dungeon (D.pre) has a page too, opened from the chain of the dungeon
-- quest `from`: the data has only its name, level and giver, so the page shows those, its place
-- in that chain and whether the step before it is done.
local function outsideQuest(id, from)
    local D = data()
    local p = D.pre and D.pre[id]
    if not p then return nil end
    local entry = { id = id, name = (Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)) or p[1], level = p[2],
                    minLevel = 0, who = p[3], area = p[4], side = "", x = p[5] or 0, y = p[6] or 0,
                    step = 0, steps = 0, outside = true, from = from }
    entry.chain = (from and D.quest[from]) and ns.Chain(from, id) or {}
    local before
    for _, s in ipairs(entry.chain) do
        if s.this then entry.step, entry.steps = s.n, #entry.chain break end
        before = s
    end
    if questDone(id) then entry.state = "done"
    elseif onQuest(id) then entry.state = "log"
    elseif before and not before.done then
        entry.state, entry.why = "later", "WHY_EARLIER"
        entry.need = { id = before.id, name = before.name, who = before.who, area = before.area, x = before.x, y = before.y }
    else entry.state = "take" end
    entry.objectives = ns.Objectives(entry)
    return entry
end

function ns.Quest(id, level, from)
    local q = data().quest[id]
    if not q then return outsideQuest(id, from) end
    local entry = entryOf(id, q)
    entry.state = stateOf(entry, q, level or UnitLevel("player") or 1)
    entry.chain = ns.Chain(id)
    entry.objectives = ns.Objectives(entry)
    return entry
end

-- What of a dungeon quest happens inside the dungeon (D.inside): { take, work, turnin }.
-- Only a hint: where the data cannot tell, nothing is set.
function ns.Inside(key, id)
    local D = data()
    local f = (key and D.inside and D.inside[key] and D.inside[key][id]) or ""
    return { take = f:find("t", 1, true) ~= nil, work = f:find("d", 1, true) ~= nil,
             turnin = f:find("h", 1, true) ~= nil }
end

-- The way of a quest (ns.Quest) as its page shows it: taking it, its work, handing it in.
-- { kind = take|work|turnin, state = done|now|wait, inside (in the dungeon `key`), and for
-- the two ends who, area, x, y }.
function ns.Stages(q, key)
    local inside = ns.Inside(key, q.id)
    local done, log = q.state == "done", q.state == "log"
    local ready = log and Q.IsComplete ~= nil and Q.IsComplete(q.id) == true
    local function st(isDone, now) return (isDone and "done") or (now and "now") or "wait" end
    local t, tips = q.turnin or {}, q.tips or {}
    return {
        { kind = "take", state = st(done or log, q.state == "take"), inside = inside.take, tip = tips.t,
          who = q.who or "", area = q.area or 0, x = q.x or 0, y = q.y or 0 },
        { kind = "work", state = st(done or ready, log), inside = inside.work, tip = tips.d },
        { kind = "turnin", state = st(done, ready), inside = inside.turnin, tip = tips.h,
          who = t.who or "", area = t.area or 0, x = t.x or 0, y = t.y or 0 },
    }
end

-- The whole chain a quest is in, first step first: { id, n, name, level, who, area, x, y,
-- done, active, this, missing, dungeon }. `missing` marks the first step before this quest
-- that is neither done nor in the log.
-- `this` marks another step of id's chain as the one shown (a step outside the dungeon).
function ns.Chain(id, this)
    local D = data()
    local out = {}
    this = this or id
    -- A step only another profession can take (the leatherworker's end of Onyxia's chain) is no
    -- step of this character.
    local ids = {}
    for _, c in ipairs((D.chain and D.chain[id]) or {}) do
        if c == this or forMyTrade(c) then ids[#ids + 1] = c end
    end
    for i, c in ipairs(ids) do
        local s = { id = c, n = i, this = c == this, x = 0, y = 0, area = 0, who = "" }
        local q, p = D.quest[c], D.pre and D.pre[c]
        if q then
            s.name, s.level, s.who, s.area, s.x, s.y, s.dungeon = q[1], q[2], q[6], q[7], q[12] or 0, q[13] or 0, true
        elseif p then
            s.name, s.level, s.who, s.area, s.x, s.y = p[1], p[2], p[3], p[4], p[5] or 0, p[6] or 0
        end
        s.name = (Q.GetTitleForQuestID and Q.GetTitleForQuestID(c)) or s.name or ("#" .. c)
        s.done, s.active = questDone(c), onQuest(c)
        out[#out + 1] = s
    end
    for _, s in ipairs(out) do
        if s.this then break end
        if not s.done and not s.active then s.missing = true break end
    end
    return out
end

-- The objective lines: the game's own (with progress) while the quest is in the log, else
-- the English text of the data. { text, done }.
function ns.Objectives(entry)
    local out = {}
    if onQuest(entry.id) and Q.GetQuestObjectives then
        for _, o in ipairs(Q.GetQuestObjectives(entry.id) or {}) do
            if type(o.text) == "string" and o.text ~= "" then out[#out + 1] = { text = o.text, done = o.finished == true } end
        end
    end
    if #out == 0 and entry.text and entry.text ~= "" then out[1] = { text = entry.text } end
    return out
end

-- The objective rows of a quest's page: { text, have, need, done, item }. While the quest is in
-- the log, the game's lines with their counts; else one row per quest item of the data
-- (D.goal), without a count. `item` is the quest item a row names, `icon` its icon.
function ns.Goals(entry)
    local goal = (data().goal or {})[entry.id] or {}
    local function itemOf(text)
        for _, g in ipairs(goal) do
            local name = itemInfo(g[1]) or g[2]
            if name and text:find(name, 1, true) then return g[1] end
        end
    end
    local out = {}
    for _, o in ipairs(entry.objectives or {}) do
        local have, need, what = o.text:match("^(%d+)%s*/%s*(%d+)%s+(.+)$")
        if not have then what, have, need = o.text:match("^(.-):%s*(%d+)%s*/%s*(%d+)$") end
        if have then
            have, need = tonumber(have), tonumber(need)
            local item = itemOf(what)
            out[#out + 1] = { text = what, have = have, need = need, done = o.done or have >= need,
                              item = item, icon = item and select(6, itemInfo(item)) }
        end
    end
    if #out > 0 then return out end
    for _, g in ipairs(goal) do
        local name = itemInfo(g[1]) or g[2]
        out[#out + 1] = { text = name, item = g[1], icon = select(6, itemInfo(g[1])), done = entry.state == "done" }
    end
    return out
end

-- The bosses of the dungeon `key` that a quest needs (its targets): { npc, name, min, max,
-- display, n, of }, `n` the boss's place in the order a group meets them, of `of` bosses.
function ns.QuestBosses(q, key)
    local list = ((data().boss or {})[key]) or {}
    local of = 0
    for _, b in ipairs(list) do if (b[7] or 0) == 0 then of = of + 1 end end
    local out = {}
    for _, name in ipairs(q.targets or {}) do
        local n = 0
        for _, b in ipairs(list) do
            if (b[7] or 0) == 0 then n = n + 1 end
            if b[2] == name then
                out[#out + 1] = { npc = b[1], name = b[2], min = b[4] or 0, max = b[5] or 0, display = ns.DisplayOf and ns.DisplayOf(b) or b[6] or 0,
                                  rare = (b[7] or 0) ~= 0, n = n, of = of }
                break
            end
        end
    end
    return out
end

-- Whether a quest of the log is on the objective tracker, and a switch for it.
function ns.Tracked(id)
    if Q.GetQuestWatchType then return Q.GetQuestWatchType(id) ~= nil end
    return false
end

function ns.Track(id)
    if not onQuest(id) then return false end
    if ns.Tracked(id) then
        if Q.RemoveQuestWatch then Q.RemoveQuestWatch(id) end
    elseif Q.AddQuestWatch then
        Q.AddQuestWatch(id)
    end
    if ns.Refresh then ns.Refresh() end
    return ns.Tracked(id)
end

-- The quests a quest opens for this character, from the data's "needs" lists: more than one
-- is a fork (Disharmony of Flame opens Commander Gor'shak and Disharmony of Fire). Copies that
-- close each other (one per faction, or a choice) count once.
local opens
function ns.Nexts(id)
    local D = data()
    if not opens then
        opens = {}
        for qid, q in pairs(D.quest) do
            for _, list in ipairs({ q[8] or {}, q[9] or {} }) do
                for _, p in ipairs(list) do
                    opens[p] = opens[p] or {}
                    table.insert(opens[p], qid)
                end
            end
        end
        for _, list in pairs(opens) do table.sort(list) end
    end
    local out, seen = {}, {}
    for _, qid in ipairs(opens[id] or {}) do
        local q = D.quest[qid]
        if forMe(q) and forMyTrade(qid) and not seen[qid] then
            out[#out + 1] = qid
            for _, other in ipairs(q[10] or {}) do seen[other] = true end
        end
    end
    return out
end

-- The steps of the chain a quest is in (ns.Chain), as the tracker's card and the Chains tab
-- show them: { id, n, name, state = done|now|take|later, who, area, x, y, where (ns.Where),
-- inside (its work is in the dungeon `key`), this, goal (the last step), and `opens` when the
-- step opens more than one quest: { { id, name, main (the next step of this chain), more (the
-- steps after it in its own chain) } } }. The first step that is neither done nor in the log
-- can be taken (`take`) unless a step before it is still in the log.
function ns.ChainSteps(key, id)
    local D = data()
    local chain = ns.Chain(id)
    local free = true
    -- A step before one that is done or in the log was done, whatever the game's flag says.
    local last = 0
    for i, s in ipairs(chain) do if s.done or s.active then last = i end end
    for i, s in ipairs(chain) do
        if s.done or (i < last and not s.active) then s.state = "done"
        elseif s.active then s.state, free = "now", false
        elseif free then s.state, free = "take", false
        else s.state = "later" end
        s.where = ns.Where({ who = s.who or "", area = s.area or 0 })
        s.inside = s.dungeon and ns.Inside(key, s.id).work or nil
        s.goal = i == #chain and #chain > 1 or nil
        local nexts = ns.Nexts(s.id)
        if #nexts > 1 then
            s.opens = {}
            local after = chain[i + 1] and chain[i + 1].id
            for _, n in ipairs(nexts) do
                local q = D.quest[n]
                local own = (D.chain and D.chain[n]) or { n }
                local more = 0
                for j, c in ipairs(own) do if c == n then more = #own - j end end
                s.opens[#s.opens + 1] = { id = n, main = n == after or nil, more = more,
                    name = (Q.GetTitleForQuestID and Q.GetTitleForQuestID(n)) or q[1] }
            end
            table.sort(s.opens, function(x, y)
                if (x.main == true) ~= (y.main == true) then return x.main == true end
                return x.id < y.id
            end)
        end
    end
    return chain
end

-- The tracker's rows for a dungeon, one per chain (ns.GuideQuests), every one of them (the
-- panel scrolls): { id (the step to do now), key (the chain's head), name (the step's own, so
-- the row says what to do), goal (the name of the chain's last quest, when that is another
-- one), at, of (the step's place in its chain), level, state = ready|log|take|chain, group (a
-- key of ns.TRACK_GROUPS), lines = { { text, done } }, steps (ns.ChainSteps, for the dots and
-- the card) or nil, fork (how many quests the step opens, when more than one), pin = { who,
-- area, x, y } or nil, inside = true when what the row asks for now (taking it, its work,
-- handing it in) happens in the dungeon }, then how many are ready, how many there are and the
-- count of each group (they add up to the total).
ns.TRACK_GROUPS = { "hand", "doing", "take", "later" }
local TRACK_GROUP = { ready = "hand", log = "doing", take = "take", chain = "later" }
local TRACK_ORDER = { ready = 1, log = 2, take = 3, chain = 4 }
function ns.TrackerItems(key, level)
    local q = ns.GuideQuests(key, level)
    local all, ready = {}, 0
    local function pinOf(who, area, x, y)
        if who and who ~= "" and area and area > 0 and x and (x > 0 or y > 0) then
            return { who = who, area = area, x = x, y = y }
        end
    end
    for _, e in ipairs(q.log) do
        local it = { id = e.id, name = e.name, level = e.level, state = "log", lines = {}, entry = e }
        local t = e.turnin
        local ins = ns.Inside(key, e.id)
        it.inside = ins.work or nil
        if Q.IsComplete and Q.IsComplete(e.id) then
            it.state, ready = "ready", ready + 1
            it.inside = ins.turnin or nil
            it.lines[1] = { text = (t and t.who ~= "") and ns.WhereTag(t) or L.TR_READY, done = true }
            if t then it.pin = pinOf(t.who, t.area, t.x, t.y) end
        else
            for i, o in ipairs(ns.Objectives(e)) do
                if i > 3 then break end
                it.lines[#it.lines + 1] = { text = o.text, done = o.done }
            end
        end
        all[#all + 1] = it
    end
    for _, e in ipairs(q.take) do
        -- Taken inside: the dungeon's icon says where, not the zone the data files the giver under.
        local inside = ns.Inside(key, e.id).take or nil
        local where = ns.WhereTag(inside and { who = e.who, area = 0 } or e)
        all[#all + 1] = { id = e.id, name = e.name, level = e.level, state = "take",
                          lines = { { text = where ~= "" and where or L.Q_TAKE } },
                          pin = pinOf(e.who, e.area, e.x, e.y), entry = e,
                          inside = inside }
    end
    for _, e in ipairs(q.later) do
        if e.why == "WHY_EARLIER" and e.need and e.need.name then
            local n = e.need
            all[#all + 1] = { id = e.id, name = e.name, level = e.level, state = "chain",
                              lines = { { text = "» " .. ns.NeedText(n) } }, pin = pinOf(n.who, n.area, n.x, n.y),
                              entry = e }
        end
    end
    local counts = {}
    for _, g in ipairs(ns.TRACK_GROUPS) do counts[g] = 0 end
    for _, it in ipairs(all) do
        local e = it.entry
        it.entry = nil
        it.key = e.head and e.head.id or e.id
        it.group = TRACK_GROUP[it.state]
        counts[it.group] = counts[it.group] + 1
        local chain = ns.ChainSteps(key, e.id)
        if #chain > 1 then
            it.steps, it.of = chain, #chain
            for _, st in ipairs(chain) do if st.this then it.at = st.n end end
            local last = chain[#chain]
            if last.id ~= e.id and last.name ~= e.name then it.goal = last.name end
        end
        local nexts = ns.Nexts(e.id)
        if #nexts > 1 then it.fork = #nexts end
    end
    table.sort(all, function(a, b)
        if a.state ~= b.state then return TRACK_ORDER[a.state] < TRACK_ORDER[b.state] end
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
    return all, ready, #all, counts
end

-- The Chains tab: every chain of a dungeon as a lane of its steps. { lanes = { { key (the
-- chain's head), steps (ns.ChainSteps; a branch has only the steps after the one it leaves
-- from), from = { id, name } (the step of the lane above that opens it) or nil, done (the
-- whole chain is) } }, singles (the quests that are no chain, as steps), counts (the groups of
-- ns.TrackerItems), chains, quests, done (quests done) }. A step in the log that is ready to
-- hand in has the state `ready`; one that waits for a level stays `later` with `minLevel`.
local LANE_ORDER = { log = 1, take = 2, later = 3, done = 4 }
function ns.ChainMap(key, level)
    local q = ns.GuideQuests(key, level)
    local lanes = {}
    local function add(list, state)
        for _, e in ipairs(list) do
            local steps = ns.ChainSteps(key, e.id)
            if #steps == 0 then
                steps = { { id = e.id, n = 1, name = e.name, this = true, where = ns.Where(e),
                            state = (state == "done" and "done") or (state == "log" and "now") or state,
                            inside = ns.Inside(key, e.id).work or nil } }
            end
            for _, s in ipairs(steps) do
                if s.state == "now" and Q.IsComplete and Q.IsComplete(s.id) then s.state = "ready" end
                if s.this and e.state == "later" and e.why == "WHY_LEVEL" and s.state == "take" then
                    s.state, s.minLevel = "later", e.minLevel
                elseif s.this and e.state == "later" and e.why == "WHY_SKILL" and s.state == "take" then
                    s.state = "later"
                end
                if state == "done" then s.state = "done" end
            end
            lanes[#lanes + 1] = { key = e.head and e.head.id or e.id, steps = steps, all = steps,
                                  order = LANE_ORDER[state], level = e.level, done = state == "done" or nil }
        end
    end
    add(q.log, "log"); add(q.take, "take"); add(q.later, "later"); add(q.finished, "done")
    -- A lane that starts like a longer one branches from it, after the last step they share.
    local byLength = {}
    for i, l in ipairs(lanes) do byLength[i] = l end
    table.sort(byLength, function(a, b)
        if #a.all ~= #b.all then return #a.all > #b.all end
        return a.key < b.key
    end)
    for i, l in ipairs(byLength) do
        for j = 1, i - 1 do
            local p, k = byLength[j], 0
            while not p.parent and l.all[k + 1] and p.all[k + 1] and l.all[k + 1].id == p.all[k + 1].id
                and k + 1 < #l.all do k = k + 1 end
            if k > 0 then
                l.parent, l.from = p, { id = l.all[k].id, name = l.all[k].name }
                l.steps = {}
                for n = k + 1, #l.all do l.steps[#l.steps + 1] = l.all[n] end
                break
            end
        end
    end
    local function before(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if #a.all ~= #b.all then return #a.all > #b.all end
        if a.level ~= b.level then return a.level < b.level end
        return a.key < b.key
    end
    table.sort(lanes, before)
    local out = { lanes = {}, singles = {}, chains = 0, quests = 0, done = 0 }
    local seen = {}
    local function count(steps)
        for _, s in ipairs(steps) do
            if not seen[s.id] then
                seen[s.id] = true
                out.quests = out.quests + 1
                if s.state == "done" then out.done = out.done + 1 end
            end
        end
    end
    for _, l in ipairs(lanes) do
        if not l.parent then
            count(l.all)
            out.chains = out.chains + 1
            if #l.all == 1 then
                out.singles[#out.singles + 1] = l.all[1]
            else
                out.lanes[#out.lanes + 1] = l
                for _, b in ipairs(lanes) do
                    if b.parent == l then
                        count(b.steps)
                        out.chains = out.chains + 1
                        out.lanes[#out.lanes + 1] = b
                    end
                end
            end
        end
    end
    for _, l in ipairs(out.lanes) do l.parent, l.all, l.order = nil, nil, nil end
    out.counts = select(4, ns.TrackerItems(key, level))
    return out
end

-- The name of the profession a quest asks for (skillMissing), also without that profession.
function ns.TradeName(need)
    if need.name then return need.name end
    local T = C_TradeSkillUI
    if T and T.GetTradeSkillDisplayName then
        local ok, name = pcall(T.GetTradeSkillDisplayName, need.line)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return L.PROFESSION
end

-- Where an earlier quest starts, as one line ("Name (who, zone)"), or just its name;
-- "After: Name" while that quest is in the log.
function ns.NeedText(need, why)
    if why == "WHY_NOT_WEEK" then return L.WHY_NOT_WEEK end
    if why == "WHY_SKILL" then return L.WHY_SKILL:format(ns.TradeName(need), need.rank) end
    if not need then return L.WHY_EARLIER end
    if not need.name then return L.WHY_EARLIER end
    -- The earlier quest is in the log: nothing to go and take, it opens when that one is handed in.
    if need.id and onQuest(need.id) then return L.AFTER:format(need.name) end
    local where = ns.Where({ who = need.who or "", area = need.area or 0 })
    return where ~= "" and L.NEEDS_AT:format(need.name, where) or L.NEEDS:format(need.name)
end

-- Armour each class wears best (plate and mail from level 40) and the weapon subclasses it
-- can learn. Item class 4 is armour, 2 weapons; armour subclass 0 is rings, necks, trinkets.
-- The weapons are WoW Forever's, from the class mask of each weapon skill in the client's
-- SkillLineAbility table (1.60.1): rogues learn one-handed axes and druids polearms there,
-- unlike Classic. The same lists are J.CAN_USE (Junk.lua) and My BiS List's ns.WEAPON.
local ARMOR, WEAPON = 4, 2
local BEST_ARMOR = {
    WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, ROGUE = { 2, 2 },
    DRUID = { 2, 2 }, PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 },
}
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
-- Relics: armour subclass 7 librams, 8 idols, 9 totems, each for one class.
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }, ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 }, SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 }, DRUID = { 4, 5, 6, 10, 13, 15 },
}

-- Whether an item is meant for this class: its best armour, any cloak or jewellery, a
-- shield it can carry, or a weapon it can learn. Anything else (a potion, a bag) fits too.
function ns.Fits(classID, subclassID, equipLoc, class, level)
    if classID == ARMOR then
        if subclassID == 0 or equipLoc == "INVTYPE_CLOAK" then return true end
        if subclassID == 6 then return SHIELD[class] == true end
        if RELIC[subclassID] then return RELIC[subclassID] == class end
        local best = BEST_ARMOR[class]
        if not best then return true end
        return subclassID == best[(level or 1) >= 40 and 2 or 1]
    elseif classID == WEAPON then
        for _, s in ipairs(WEAPONS[class] or {}) do if s == subclassID then return true end end
        return WEAPONS[class] == nil
    end
    return true
end

-- Whether an item is for this class, and whether it is an upgrade of the player's My BiS List
-- (ns.BisUpgrade; never by item level alone, owner's request of 2026-12-04). Both nil until the
-- game has the item.
function ns.ItemFor(id)
    local name, _, _, _, equipLoc, _, classID, subclassID = itemInfo(id)
    if not name then return nil, nil end
    local _, class = UnitClass("player")
    local fits = ns.Fits(classID, subclassID, equipLoc, class, UnitLevel("player") or 1)
    return fits, fits ~= false and ns.BisUpgrade ~= nil and ns.BisUpgrade(id) or false
end

-- A quest's reward items: { id, name, link, icon, quality, fits, better }. `better` is an
-- upgrade of the player's My BiS List (ns.ItemFor). Names come once the game
-- has the item; until then only the id.
function ns.Rewards(entry)
    local out = {}
    for _, id in ipairs(entry.reward or {}) do
        local name, link, quality, _, _, icon = itemInfo(id)
        local r = { id = id, name = name, link = link, icon = icon, quality = quality }
        if name then r.fits, r.better = ns.ItemFor(id) end
        out[#out + 1] = r
    end
    return out
end

-- Experience and money of a quest in the log, when the game tells them.
function ns.LogReward(id)
    local xp = GetQuestLogRewardXP and GetQuestLogRewardXP(id)
    local money = GetQuestLogRewardMoney and GetQuestLogRewardMoney(id)
    return type(xp) == "number" and xp or 0, type(money) == "number" and money or 0
end

-- The experience a quest gives this character, and whether the game itself said so (a quest
-- in the log). Else it comes from the data (D.xp, at the quest's own level), cut like the
-- game cuts it for a character above the quest; 0 when nothing is known or at the top level.
ns.MAX_LEVEL = 60
function ns.QuestXP(id, level)
    local xp = ns.LogReward(id)
    if onQuest(id) and xp > 0 then return xp, true end
    local D = data()
    -- A dungeon quest, or a step of its chain outside the dungeon (D.pre); both keep the level second.
    local base, q = D.xp and D.xp[id], D.quest[id] or (D.pre and D.pre[id])
    level = level or UnitLevel("player") or 1
    if not base or not q or level >= ns.MAX_LEVEL then return 0, false end
    local factor = math.max(1, math.min(10, 2 * (q[2] - level) + 20))
    xp = base * factor / 10
    local step, half = 50, 25
    if xp <= 100 then step, half = 5, 2 elseif xp <= 500 then step, half = 10, 5 elseif xp <= 1000 then step, half = 25, 12 end
    return step * math.floor((xp + half) / step), false
end

-- The same as a text in the experience colour: "5250 experience", with "~" when it is the data's.
function ns.XPText(id, level)
    local xp, exact = ns.QuestXP(id, level)
    if xp <= 0 then return nil end
    return ns.Skin.Hex(ns.Skin.XP) .. (exact and "" or "~") .. L.TT_XP:format(xp) .. "|r"
end

-- Group members (names) who have this quest too.
function ns.GroupOn(id)
    local out = {}
    if not (Q.IsUnitOnQuest and IsInGroup and IsInGroup()) then return out end
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit) and Q.IsUnitOnQuest(unit, id) then
            local name = UnitName(unit)
            if not (issecretvalue and issecretvalue(name)) then out[#out + 1] = name end
        end
    end
    return out
end

-- Shares a quest of the log with the group. Returns true when it was offered.
function ns.Share(id)
    if not (IsInGroup and IsInGroup() and QuestLogPushQuest) then return false end
    if Q.SetSelectedQuest then
        Q.SetSelectedQuest(id)
    elseif SelectQuestLogEntry and Q.GetLogIndexForQuestID then
        SelectQuestLogEntry(Q.GetLogIndexForQuestID(id))
    end
    QuestLogPushQuest()
    print("|cff9ad0ffGulli-DungeonPrep|r: " .. L.SHARED)
    return true
end

function ns.Where(q)
    local zone = areaName(q.area)
    if q.who == "" then return zone or "" end
    return zone and L.WHERE:format(q.who, zone) or q.who
end

-- The same for a narrow row (the tracker): a small icon stands for "who" and one for
-- "where", so the row needs no words such as "Take from".
ns.WHO_ICON = "Interface\\Icons\\INV_Misc_Head_Human_01"
ns.ZONE_ICON = "Interface\\Icons\\Ability_Hunter_SniperShot"
local function iconTag(path) return "|T" .. path .. ":13:13:0:0:64:64:5:59:5:59|t " end
function ns.WhereTag(q)
    local zone = areaName(q.area)
    zone = zone and (iconTag(ns.ZONE_ICON) .. zone)
    if not q.who or q.who == "" then return zone or "" end
    local who = iconTag(ns.WHO_ICON) .. q.who
    return zone and L.WHERE:format(who, zone) or who
end

-- Where the player is: { zone (the zone map's name), x, y (map percent), kalimdor }, from
-- the world map; fields are nil where the game does not tell (inside an instance).
local MAP = C_Map or {}
local CONTINENT, ZONE, KALIMDOR, EASTERN = 2, 3, 1414, 1415
function ns.Here()
    local here = {}
    local id = MAP.GetBestMapForUnit and MAP.GetBestMapForUnit("player")
    local zoneMap
    while id do
        local info = MAP.GetMapInfo and MAP.GetMapInfo(id)
        if not info then break end
        if info.mapType == ZONE and not zoneMap then zoneMap, here.zone = id, info.name end
        if info.mapType == CONTINENT or id == KALIMDOR or id == EASTERN then
            here.kalimdor = id == KALIMDOR
            break
        end
        id = info.parentMapID ~= 0 and info.parentMapID or nil
    end
    local pos = zoneMap and MAP.GetPlayerMapPosition and MAP.GetPlayerMapPosition(zoneMap, "player")
    if pos then
        local x, y = pos:GetXY()
        if x and x > 0 then here.x, here.y = x * 100, y * 100 end
    end
    return here
end

local function onKalimdor(area)
    for _, a in ipairs(data().kalimdor or {}) do if a == area then return true end end
    return false
end

local function dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- The quests to take as stops on one way to the dungeon: { who, area, zone, x, y, quests,
-- here, inside }. Stops in the player's zone come first, nearest first from where the
-- player stands; then other zones on the same continent, then the other continent, each
-- zone with the most quests first. Quests started by an item or inside the dungeon go last.
function ns.Route(take, here, dungeon)
    here = here or {}
    local stops, byKey, inside = {}, {}, nil
    for _, q in ipairs(take) do
        if q.area == 0 or (q.x == 0 and q.y == 0) then
            inside = inside or { inside = true, quests = {} }
            inside.quests[#inside.quests + 1] = q
        else
            local key = q.who .. "@" .. q.area
            local s = byKey[key]
            if not s then
                s = { who = q.who, area = q.area, zone = areaName(q.area), x = q.x, y = q.y, quests = {},
                      kalimdor = onKalimdor(q.area) }
                s.here = here.zone ~= nil and s.zone == here.zone
                byKey[key] = s
                stops[#stops + 1] = s
            end
            s.quests[#s.quests + 1] = q
        end
    end
    local zones, byArea = {}, {}
    for _, s in ipairs(stops) do
        local z = byArea[s.area]
        if not z then
            z = { stops = {}, count = 0, here = s.here, area = s.area,
                  tier = s.here and 0 or ((here.kalimdor == nil or s.kalimdor == here.kalimdor) and 1 or 2) }
            byArea[s.area] = z
            zones[#zones + 1] = z
        end
        z.stops[#z.stops + 1] = s
        z.count = z.count + #s.quests
    end
    table.sort(zones, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.count ~= b.count then return a.count > b.count end
        return a.area < b.area
    end)
    local out = {}
    for _, z in ipairs(zones) do
        local left = z.stops
        table.sort(left, function(a, b)
            if #a.quests ~= #b.quests then return #a.quests > #b.quests end
            return a.who < b.who
        end)
        local px, py
        if z.here and here.x then px, py = here.x, here.y end
        while #left > 0 do
            local best = 1
            if px then
                for i = 2, #left do
                    if dist(px, py, left[i].x, left[i].y) < dist(px, py, left[best].x, left[best].y) then best = i end
                end
            end
            local s = table.remove(left, best)
            out[#out + 1] = s
            px, py = s.x, s.y
        end
    end
    local e = dungeon and dungeon.entrance
    if e and e.area > 0 then
        out[#out + 1] = { entrance = true, who = ns.DungeonName(dungeon), area = e.area, zone = areaName(e.area),
                          x = e.x, y = e.y, quests = {} }
    end
    if inside then out[#out + 1] = inside end
    return out
end

-- A map pin on a stop, through the world map's own waypoint. Returns true when it is set.
-- With `open`, the world map opens on the pin's zone too (out of combat only).
-- ns.ClearTomTom takes the TomTom waypoint we set last away.
function ns.ClearTomTom()
    if ns.tomtom and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtom) end
    ns.tomtom = nil
end

local mapOfZone
function ns.SetPin(stop, open)
    if not (stop.zone and MAP.SetUserWaypoint and UiMapPoint and MAP.GetMapChildrenInfo) then return false end
    if not mapOfZone then
        mapOfZone = {}
        for _, c in ipairs({ KALIMDOR, EASTERN }) do
            for _, m in ipairs(MAP.GetMapChildrenInfo(c, nil, true) or {}) do
                if m.name and not mapOfZone[m.name] then mapOfZone[m.name] = m.mapID end
            end
        end
    end
    local id = mapOfZone[stop.zone]
    if not next(mapOfZone) then mapOfZone = nil end -- the game told no maps yet: ask again
    if not id then return false end
    MAP.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, stop.x / 100, stop.y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    -- TomTom's arrow too, when it is installed (never needed).
    -- one TomTom waypoint of ours at a time: the stop before goes, so the map never fills up
    ns.ClearTomTom()
    if ns.Get("tomtom") and TomTom and TomTom.AddWaypoint then
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, id, stop.x / 100, stop.y / 100,
            { title = stop.who, from = "Gulli-DungeonPrep" })
        if ok then ns.tomtom = uid end
    end
    -- the guide's own pin, which goes with it (ns.StopGuide); one the player clicked for stays
    ns.pinned = not open and { id, stop.x / 100, stop.y / 100 } or nil
    if open then ns.OpenMap(id) end
    return true
end

-- Opens the world map on a map id, out of combat only. C_Map.OpenWorldMap lets the game open it
-- from its own event, so the map's pins are made in secure code: an addon's call of
-- OpenWorldMap or SetMapID taints them and the game blocks SetPassThroughButtons.
function ns.OpenMap(id)
    if not id or (InCombatLockdown and InCombatLockdown()) then return false end
    if C_Map and C_Map.OpenWorldMap then
        C_Map.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    elseif WorldMapFrame and WorldMapFrame.SetMapID and ShowUIPanel then
        ShowUIPanel(WorldMapFrame)
        WorldMapFrame:SetMapID(id)
    else
        return false
    end
    if ns.BehindMap then ns.BehindMap() end
    return true
end

-- Keys and items that open a dungeon or a part of it.
ns.KEYS = {
    SM = { 7146 },       -- The Scarlet Key
    GNOMER = { 6893 },   -- Workshop Key
    ZF = { 9240 },       -- Mallet of Zul'Farrak
    BRD = { 11000 },     -- Shadowforge Key
    UBRS = { 12344 },    -- Seal of Ascension
    DMW = { 18249 },     -- Crescent Key (West and North)
    DMN = { 18249 },
    SCHOLO = { 13704 },  -- Skeleton Key
    STRATU = { 12382 },  -- Key to the City (the Service Entrance)
}

local function nameOf(id)
    return itemInfo(id) or ("item:" .. id)
end

-- The keys of a dungeon and whether they are in the bags: { id, name, have }.
function ns.KeyState(dungeonKey)
    local out = {}
    for _, id in ipairs(ns.KEYS[dungeonKey] or {}) do
        out[#out + 1] = { id = id, name = nameOf(id), have = itemCount(id) > 0 }
    end
    return out
end

-- Finished dungeon quests in the log: { entry with turnin }, for the reminder after a run.
function ns.HandIns()
    local D = data()
    local out, seen = {}, {}
    for _, ids in pairs(D.byDungeon) do
        for _, id in ipairs(ids) do
            local q = D.quest[id]
            if q and not seen[id] and onQuest(id) and Q.IsComplete and Q.IsComplete(id) then
                seen[id] = true
                out[#out + 1] = { id = id, name = (Q.GetTitleForQuestID and Q.GetTitleForQuestID(id)) or q[1],
                                  turnin = { who = q[14] or "", area = q[15] or 0, zone = areaName(q[15]),
                                             x = q[16] or 0, y = q[17] or 0 } }
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Leaving a dungeon: one line per finished quest with where to hand it in, a pin on the first.
function ns.Remind()
    if not ns.Get("remind") then return end
    local list = ns.HandIns()
    if #list == 0 then return end
    for _, q in ipairs(list) do
        local where = q.turnin.who ~= "" and ns.Where({ who = q.turnin.who, area = q.turnin.area }) or ""
        print("|cff9ad0ffGulli-DungeonPrep|r: " .. L.HAND_IN:format(q.name, where))
    end
    if GulliToolkit and GulliToolkit.Notify then
        GulliToolkit.Notify("DungeonPrep", L.HAND_IN_N:format(#list))
    end
    local first = list[1].turnin
    if first.who ~= "" and first.x > 0 then ns.SetPin(first) end
end

local wasInside = false
local function checkLeave()
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    inside = inside and (kind == "party" or kind == "raid")
    if wasInside and not inside then ns.Remind() end
    wasInside = inside and true or false
end
ns.CheckLeave = checkLeave

-- One line for the hub's home page: the dungeon for this level and its quests.
function ns.Summary()
    local level = UnitLevel("player") or 1
    local d = ns.Suggest(level)
    if not d then return nil end
    local q = ns.Quests(d.key, level)
    if #q.log + #q.take == 0 then return nil end
    -- the third value is for the hub's tile: the quests to take as its number, else those in the log
    local stat = #q.take > 0 and { value = #q.take, tone = "warn" } or { value = #q.log }
    return L.SUMMARY:format(ns.DungeonName(d), #q.log, #q.take), ns.Icon(d.key), stat
end

-- What entering the world or a zone asks for: the visit's numbers, the raid's lockout, the
-- world map's page and the notices. ns.Pause runs it too when the module starts again.
local function arrive(world)
    if ns.RunEnter then ns.RunEnter(world == "loading") end
    -- a raid's run follows its lockout (Map.lua): ask the game for the lockouts
    if world and ns.AskRaidInfo then
        if ns.RaidSync then ns.RaidSync() end
        ns.AskRaidInfo()
    end
    if ns.Get("worldMap") and ns.HookWorldMap then ns.HookWorldMap() end
    checkLeave()
    if ns.CheckEnter then ns.CheckEnter() end
end

-- The hub's switch: a paused module notes nothing, tells nothing, leads nowhere, and its
-- frames on the screen hide; the dungeon tracked and every number stay for when it goes on.
function ns.Pause(on)
    ns.paused = on and true or nil
    if not ns.db then return end -- paused while loading: nothing runs yet
    if on then
        if ns.LocateStop then ns.LocateStop() end
        if ns.guide and ns.StopGuide then ns.StopGuide() end
        if ns.WorldMapOff then ns.WorldMapOff() end
        if ns.FillAssign then ns.FillAssign(nil) end
        if ns.RunLeave then ns.RunLeave() end
    else
        wasInside = false -- a dungeon left meanwhile is no news
        if ns.BisStale then ns.BisStale() end -- bags or talents changed meanwhile
        arrive("again")
        if ns.Refresh then ns.Refresh() end
    end
    if ns.RefreshTracker then ns.RefreshTracker() end
    if ns.RefreshRun then ns.RefreshRun(true) end
end

-- What a broken or an older save may hold in a place we read as something else: only that entry
-- is dropped, everything else stays.
local SAVED = {
    -- every value of these tables is of one kind
    values = { wish = "boolean", hidden = "boolean", notes = "string", kills = "number", slain = "number",
               models = "number", health = "number", ctype = "number", names = "string", raidMaps = "number",
               wing = "string", tacOpen = "boolean", drops = "table", reals = "table", rooms = "table",
               gates = "table", tacAssign = "table", slainSeen = "string", floorZ = "table" },
    -- and what the inner tables hold
    inner = { drops = "number", reals = "number", rooms = "table", gates = "table", tacAssign = "string" },
    plain = { tracker = "string", sort = "string", raidSort = "string", shelf = "string",
              trackerMax = "number", inDemand = "table", sightClosed = "string", arrowTold = "string" },
    points = { "trackerPoint", "runPoint" },
}
local function only(t, kind)
    for k, v in pairs(t) do if type(v) ~= kind then t[k] = nil end end
end
function ns.Mend()
    local d = ns.db
    for k, v in pairs(ns.DEFAULTS) do
        if d[k] ~= nil and type(d[k]) ~= type(v) then d[k] = nil end
    end
    for k, kind in pairs(SAVED.plain) do if type(d[k]) ~= kind then d[k] = nil end end
    for k, kind in pairs(SAVED.values) do
        if type(d[k]) ~= "table" then d[k] = nil
        else
            only(d[k], kind)
            if SAVED.inner[k] then for _, t in pairs(d[k]) do only(t, SAVED.inner[k]) end end
        end
    end
    for _, k in ipairs(SAVED.points) do
        local p = d[k]
        if not (type(p) == "table" and type(p[1]) == "string" and type(p[2] or "") == "string"
            and type(p[3] or 0) == "number" and type(p[4] or 0) == "number") then d[k] = nil end
    end
    -- the run and its numbers: one without its dungeon, its time or its kills tells nothing
    local r = d.run
    if not (type(r) == "table" and type(r.key) == "string" and type(r.at) == "number"
        and type(r.killed) == "table") then d.run = nil
    else
        if type(r.each) ~= "table" then r.each = nil end
        if type(r.partner) ~= "table" then r.partner = nil end
        if type(r.till) ~= "number" then r.till = nil end
        if type(r.wingAt) ~= "number" then r.wing, r.wingAt = nil, nil end
    end
    local s = d.runStat
    if not (type(s) == "table" and type(s.money) == "number" and type(s.xp) == "number"
        and type(s.at) == "number") then d.runStat = nil
    else
        if type(s.last) ~= "number" then s.last = nil end
        if type(s.items) ~= "table" then s.items = nil else only(s.items, "number") end
    end
    local c = d.copies
    if not (type(c) == "table" and type(c.set) == "table") then d.copies = nil end
end

ns.ITEM_REFRESH, ns.REDRAW_WAIT = 0.5, 0.2
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
local function onEvent(self, event, a1, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliDungeonPrepDB) ~= "table" then GulliDungeonPrepDB = {} end
        ns.db = GulliDungeonPrepDB
        ns.Mend()
        if type(ns.db.hidden) ~= "table" then ns.db.hidden = {} end
        -- Frames on the screen start hidden: older saves hide the tracker once. The hub's
        -- Unlock mode places it, so it has no lock of its own.
        if not ns.db.hudHidden then ns.db.tracker, ns.db.hudHidden = nil, true end
        -- the lifetime kill count starts from the loot counts of older versions (Journal.lua)
        if ns.MigrateSlain then ns.MigrateSlain() end
        ns.db.trackerLocked = nil
        -- what the arrow of 3.0 to 3.5 left behind is dropped once: the new one starts switched on
        if not ns.db.arrowV2 then ns.db.arrow, ns.db.floorZ, ns.db.arrowV2 = nil, nil, true end
        self:RegisterEvent("QUEST_LOG_UPDATE")
        self:RegisterEvent("SKILL_LINES_CHANGED")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("ZONE_CHANGED")
        self:RegisterEvent("ZONE_CHANGED_INDOORS")
        self:RegisterEvent("PLAYER_LEAVING_WORLD")
        self:RegisterEvent("LOOT_READY")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        self:RegisterEvent("ENCOUNTER_START")
        self:RegisterEvent("ENCOUNTER_END")
        self:RegisterEvent("UPDATE_INSTANCE_INFO")
        self:RegisterEvent("PARTY_KILL")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("CHAT_MSG_SYSTEM")
        self:RegisterEvent("CHAT_MSG_ADDON")
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            C_ChatInfo.RegisterAddonMessagePrefix(ns.GROUP_PREFIX)
            C_ChatInfo.RegisterAddonMessagePrefix(ns.KILL_PREFIX)
        end
        self:RegisterEvent("QUEST_ACCEPTED")
        self:RegisterEvent("QUEST_TURNED_IN")
        self:RegisterEvent("QUEST_DETAIL")
        self:RegisterEvent("GOSSIP_SHOW")
        self:RegisterEvent("PLAYER_MONEY")
        self:RegisterEvent("CHAT_MSG_MONEY")
        self:RegisterEvent("PLAYER_XP_UPDATE")
        -- other talents, or the other set of them: the role may be another one now (Tactics.lua)
        for _, e in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do pcall(self.RegisterEvent, self, e) end
        return
    end
    -- The In Demand set of the week: noted only when it is one of the sets.
    if event == "QUEST_DETAIL" or event == "GOSSIP_SHOW" then
        local changed
        if event == "GOSSIP_SHOW" then changed = ns.NoteInDemandGossip()
        else changed = ns.NoteInDemand(GetQuestID and GetQuestID()) end
        if changed and ns.Refresh then ns.Refresh() end
        return
    end
    -- (QUEST_ACCEPTED gives the quest id first; an older client the log index, then the id)
    if event == "QUEST_ACCEPTED" and not ns.NoteInDemand(a1) then ns.NoteInDemand((...)) end
    -- The run tracker's numbers (Run.lua): coins picked up and experience.
    if event == "PLAYER_MONEY" then if ns.RunMoney then ns.RunMoney() end return end
    if event == "CHAT_MSG_MONEY" then if ns.RunLootMoney then ns.RunLootMoney() end return end
    if event == "PLAYER_XP_UPDATE" then
        if (a1 == nil or a1 == "player") and ns.RunXP then ns.RunXP() end
        return
    end
    if event == "QUEST_TURNED_IN" and ns.RunQuestMoney then ns.RunQuestMoney((select(2, ...))) end
    -- Another room: inside an instance of wings it may tell the wing; outside it is nothing.
    -- Outside, the spot before a loading screen: the door of a wing (Run.lua, ns.RunGate).
    if event == "PLAYER_LEAVING_WORLD" then
        if ns.NoteOutside then ns.NoteOutside() end
        return
    end
    if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        if ns.NoteOutside then ns.NoteOutside() end
    end
    if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        if ns.inRun and ns.NoteRoom and ns.NoteRoom() and ns.Refresh then ns.Refresh() end
        return
    end
    if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" then ns.here, ns.reloading = nil, (...) == true end
        arrive(event == "PLAYER_ENTERING_WORLD" and "loading" or nil)
    end
    if event == "UPDATE_INSTANCE_INFO" then
        -- the lockouts were read again (ns.RaidSync forgets the old reading): the raid's
        -- Defeated marks follow this character's own lockout, also outside the raid
        if ns.RaidSync then ns.RaidSync() end
        if ns.Refresh then ns.Refresh() end
        if ns.RefreshRun then ns.RefreshRun() end
        return
    end
    if event == "LOOT_READY" then
        -- a boss corpse that joined the run redraws the page shown, any other loot only the map
        if ns.OnLoot and ns.OnLoot() and ns.Refresh then ns.Refresh() elseif ns.RefreshMap then ns.RefreshMap() end
        return
    end
    -- The copy of the dungeon, from every creature seen inside it (Map.lua, ns.SawCopy): the
    -- numbers of its rooms join what is known of the copy. Only inside.
    if ns.SawCopy and (event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT"
        or event == "NAME_PLATE_UNIT_ADDED" or event == "ENCOUNTER_START" or event == "ENCOUNTER_END") then
        local kind = IsInInstance and select(2, IsInInstance())
        if kind == "party" or kind == "raid" then
            local unit = (event == "PLAYER_TARGET_CHANGED" and "target") or (event == "UPDATE_MOUSEOVER_UNIT" and "mouseover")
                or (event == "NAME_PLATE_UNIT_ADDED" and a1) or "boss1"
            local ok, guid = pcall(UnitGUID, unit)
            if ok then ns.SawCopy(guid) end
        end
    end
    -- A boss of the journal killed by the player or the group (Journal.lua, ns.OnPartyKill).
    if event == "PARTY_KILL" then
        if ns.OnPartyKill and ns.OnPartyKill((...)) and ns.Refresh then ns.Refresh() end
        return
    end
    -- After a fight the boss may lie dead in the target, which then never changed: look at it.
    if event == "PLAYER_REGEN_ENABLED" then
        if ns.NoteSeen and ns.inRun and ns.NoteSeen("target") and ns.Refresh then ns.Refresh() end
        return
    end
    -- A won encounter marks its boss on the map's run.
    if event == "ENCOUNTER_END" then
        if ns.RunFightEnd and ns.RunFightEnd() and ns.RefreshRun then ns.RefreshRun() end
        if ns.OnEncounterEnd and ns.OnEncounterEnd(a1, select(4, ...)) and ns.Refresh then ns.Refresh() end
        return
    end
    -- "<Instance> has been reset.": the run's marks go with the instance's bosses.
    if event == "CHAT_MSG_SYSTEM" then
        if ns.IsResetText and ns.IsResetText(a1) and ns.DungeonReset() and ns.Refresh then ns.Refresh() end
        return
    end
    -- The leader reset the instances: the game tells only the leader, Instance Limit tells us.
    if event == "CHAT_MSG_ADDON" then
        if ns.IsGroupReset and ns.IsGroupReset(a1, ...) and ns.DungeonReset() and ns.Refresh then ns.Refresh() end
        -- a member killed a boss of this instance: it is dead in our run too
        if ns.OnGroupKill and ns.OnGroupKill(a1, ...) and ns.Refresh then ns.Refresh() end
        return
    end
    -- The boss the raid pulled: the run tracker's note is about it for the fight.
    if event == "ENCOUNTER_START" and ns.RunFightStart then
        local name = ...
        if ns.RunFightStart(a1, name) and ns.RefreshRun then ns.RefreshRun() end
    end
    -- A boss of the run that fights again lives again: a new run.
    if event == "ENCOUNTER_START" and ns.OnEncounterStart and ns.OnEncounterStart(a1) and ns.Refresh then
        ns.Refresh()
    end
    -- A boss or rare seen inside: its name for the run tracker's target macro, and its wing.
    if ns.NoteSeen and ns.inRun and (event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT"
        or event == "NAME_PLATE_UNIT_ADDED") then
        if ns.NoteSeen((event == "PLAYER_TARGET_CHANGED" and "target") or (event == "UPDATE_MOUSEOVER_UNIT" and "mouseover") or a1)
            and ns.Refresh then ns.Refresh() end
    end
    -- A boss's health, as the game shows it (ns.NoteHealth).
    if ns.NoteHealth then
        local unit = (event == "PLAYER_TARGET_CHANGED" and "target") or (event == "UPDATE_MOUSEOVER_UNIT" and "mouseover")
            or (event == "NAME_PLATE_UNIT_ADDED" and a1)
        local typed = unit and ns.NoteCreatureType and ns.NoteCreatureType(unit)
        if unit and (ns.NoteHealth(unit) or typed) and ns.Refresh then ns.Refresh() end
    end
    -- A boss the data has no model for: its model is noted the first time it is seen.
    if ns.NoteModel then
        if event == "PLAYER_TARGET_CHANGED" then ns.NoteModel("target") return end
        if event == "UPDATE_MOUSEOVER_UNIT" then ns.NoteModel("mouseover") return end
        if event == "NAME_PLATE_UNIT_ADDED" then ns.NoteModel(a1) return end
        if event == "ENCOUNTER_START" then
            for i = 1, 5 do ns.NoteModel("boss" .. i) end
            return
        end
    end
    if (event == "BAG_UPDATE_DELAYED" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE")
        and ns.BisStale then ns.BisStale() end
    if (event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN") and ns.guide and ns.StepGuide then ns.StepGuide() end
    -- A big dungeon asks for hundreds of loot items at once and each answer is an event:
    -- one refresh for the whole burst, not one per item.
    if event == "GET_ITEM_INFO_RECEIVED" and ns.ItemRefused and type(a1) == "number" then
        ns.ItemRefused(a1, (...) == false)
    end
    if event == "GET_ITEM_INFO_RECEIVED" and C_Timer and C_Timer.After then
        if not ns.refreshWaiting then
            ns.refreshWaiting = true
            C_Timer.After(ns.ITEM_REFRESH, function()
                ns.refreshWaiting = false
                if ns.Refresh then ns.Refresh() end
            end)
        end
        return
    end
    -- These come in bursts (a login, a loot, a hand-in): one redraw for all of them.
    if (event == "QUEST_LOG_UPDATE" or event == "BAG_UPDATE_DELAYED" or event == "SKILL_LINES_CHANGED"
        or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE") and C_Timer and C_Timer.After then
        if ns.redrawWaiting then return end
        ns.redrawWaiting = true
        C_Timer.After(ns.REDRAW_WAIT, function()
            ns.redrawWaiting = nil
            if ns.paused then return end
            if ns.Refresh then ns.Refresh() end
            if ns.RefreshTracker then ns.RefreshTracker() end
        end)
        return
    end
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshTracker then ns.RefreshTracker() end
end
-- Whatever the event changed, the run tracker draws once, a moment later (RunTracker.lua).
f:SetScript("OnEvent", function(self, event, ...)
    if ns.paused and event ~= "ADDON_LOADED" then return end
    onEvent(self, event, ...)
    if event ~= "ADDON_LOADED" and ns.RefreshRun then ns.RefreshRun() end
end)

SLASH_GULLIDUNGEONPREP1 = "/gdj"
SLASH_GULLIDUNGEONPREP2 = "/gdp"
SLASH_GULLIDUNGEONPREP3 = "/gullidungeonjournal"
SlashCmdList.GULLIDUNGEONPREP = function(msg)
    msg = strtrim(msg or ""):upper()
    if msg == "FONTS FORCE" then
        ns.forceFonts = true
        print("|cffffd100gdj fonts|r forced: open a dungeon's page again")
        if ns.Refresh then ns.Refresh() end
        return
    end
    if msg == "TRACKER" and ns.ToggleRun then
        ns.ToggleRun()
        return
    end
    if msg == "RUN" and ns.RunStatus then
        for _, line in ipairs(ns.RunStatus()) do print("|cffffd100gdj run|r " .. line) end
        return
    end
    if msg == "WHERE" and ns.LocateStatus then
        for _, line in ipairs(ns.LocateStatus()) do print("|cffffd100gdj where|r " .. line) end
        return
    end
    if msg == "FONTS" and ns.FontDiag then
        ns.FontDiag(function(line) print("|cffffd100gdj fonts|r " .. line) end)
        return
    end
    for _, d in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do
        if d.key == msg then ns.selected, ns.openQuest, ns.home, ns.aimed = d.key, nil, false, true
            if ns.NoteWing then ns.NoteWing(d.key) end
        end
    end
    ns.Toggle()
end

function GulliDungeonPrep_Toggle() ns.Toggle() end

-- For other addons (Gulli Tooltip): where an item drops, { key, boss, pct }, the game's name of
-- a dungeon by its key, and whether an item is on the wish list.
GulliDungeonJournal = {
    DropsOf = function(item) return ns.DropsOf and ns.DropsOf(item) or {} end,
    Name = function(key)
        for _, d in ipairs(ns.Dungeons(1)) do
            if d.key == key then return ns.DungeonName(d) end
        end
    end,
    Wished = function(item) return ns.Wished ~= nil and ns.Wished(item) end,
    -- Opens the journal on a dungeon's bosses (My BiS List's "Open in Journal"); false when the
    -- key is no dungeon of ours or the module is paused.
    Open = function(key)
        if ns.paused or not (ns.Window and ns.Toggle) then return false end
        for _, d in ipairs(ns.Dungeons(1)) do
            if d.key == key then
                ns.selected, ns.openQuest, ns.home = d.key, nil, false
                if ns.NoteWing then ns.NoteWing(d.key) end
                local f = ns.Window()
                if f:IsShown() then
                    ns.ShowTab(1)
                    ns.Refresh()
                else
                    ns.aimed = true
                    ns.Toggle()
                    ns.ShowTab(1)
                end
                return true
            end
        end
        return false
    end,
}

-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    remind = "Interface\\Icons\\INV_Letter_15", keys = "Interface\\Icons\\INV_Misc_Key_04",
    tomtom = "Interface\\Icons\\INV_Misc_Map_01", hideLater = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    warnEnter = "Interface\\Icons\\Ability_Warrior_BattleShout", wishAlert = "Interface\\Icons\\INV_Misc_Gem_Pearl_04",
    learn = "Interface\\Icons\\INV_Misc_Book_09",
    worldMap = "Interface\\Icons\\INV_Misc_Map08",
    arrow = "Interface\\Icons\\INV_Misc_Spyglass_02",
    runTracker = "Interface\\Icons\\Ability_Hunter_SniperShot",
    runRares = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    runHeight = "Interface\\Icons\\INV_Misc_Note_06",
}

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliDungeonPrepDB", keys = ns.DEFAULTS, also = { "sort", "wish", "hidden", "notes", "trackerMax" } } } end,
        key = "DungeonPrep",
        icon = "Interface\\AddOns\\Gulli-DungeonPrep\\icon",
        slash = "/gdj",
        open = function() ns.Toggle() end,
        alt = { text = L.RUN_ALT, run = function() if ns.ToggleRun then ns.ToggleRun() end end },
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        move = function(on)
            if ns.MoveTracker then ns.MoveTracker(on) end
            if ns.MoveRun then ns.MoveRun(on) end
        end,
        frames = { { key = "tracker", label = L.TR_TITLE, icon = "Interface\\Icons\\INV_Misc_Map08",
                     get = function() return ns.db ~= nil and ns.db.tracker ~= nil end,
                     set = function(on) if ns.SetTrackerShown then ns.SetTrackerShown(on) end end,
                     frame = function() return ns.TrackerFrame and ns.TrackerFrame() end },
                   { key = "run", label = L.RUN_TITLE, icon = ns.OPT_ICON.runTracker,
                     get = function() return ns.db ~= nil and ns.Get("runTracker") == true end,
                     set = function(on) ns.Set("runTracker", on and true or false) end,
                     frame = function() return ns.RunFrame and ns.RunFrame() end } },
        reset = function() ns.Reset() end,
        pause = function(on) ns.Pause(on) end,
        options = {
            { label = L.OPT_REMIND, tip = L.OPT_REMIND_D, icon = ns.OPT_ICON.remind,
              get = function() return ns.Get("remind") end, set = function(v) ns.Set("remind", v) end },
            { label = L.OPT_KEYS, tip = L.OPT_KEYS_D, icon = ns.OPT_ICON.keys,
              get = function() return ns.Get("keys") end, set = function(v) ns.Set("keys", v) end },
            { label = L.OPT_ENTER, tip = L.OPT_ENTER_D, icon = ns.OPT_ICON.warnEnter,
              get = function() return ns.Get("warnEnter") end, set = function(v) ns.Set("warnEnter", v) end },
            { label = L.OPT_WISH, tip = L.OPT_WISH_D, icon = ns.OPT_ICON.wishAlert,
              get = function() return ns.Get("wishAlert") end, set = function(v) ns.Set("wishAlert", v) end },
            { label = L.OPT_TOMTOM, tip = L.OPT_TOMTOM_D, icon = ns.OPT_ICON.tomtom,
              get = function() return ns.Get("tomtom") end, set = function(v) ns.Set("tomtom", v) end },
        },
    })
end

-- A map pin on someone the data places on a zone map (a quest giver, a turn-in, a chain step).
-- Returns false when the spot is not on an outdoor map (inside a dungeon, an item).
-- A pin on a dungeon's way in, with the map open on it; with `probe` it only says whether
-- the dungeon has one.
function ns.PinEntrance(key, probe)
    for _, d in ipairs(ns.Dungeons(UnitLevel("player") or 1)) do
        local e = d.key == key and d.entrance
        if e and e.area > 0 then
            if probe then return true end
            return ns.SetPin({ who = ns.DungeonName(d), zone = areaName(e.area), x = e.x, y = e.y }, true)
        end
    end
    return false
end

function ns.PinAt(who, area, x, y, open)
    if not area or area == 0 or not x or (x == 0 and y == 0) then return false end
    return ns.SetPin({ who = who ~= "" and who or "?", zone = areaName(area), x = x, y = y }, open)
end

-- The Wowhead page of a quest, an NPC or an item. The game cannot open a link, so the window
-- shows it in a box to copy.
function ns.WowheadURL(kind, id)
    if not kind or not tonumber(id) then return nil end
    return "https://www.wowhead.com/forever/" .. kind .. "=" .. tonumber(id)
end
