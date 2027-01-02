-- The game layer: small wrappers around the game that every module needs, in one place (audit
-- C1). Like Skin.lua, the original lives in Gulli-Toolkit and tools/skin/sync.sh copies it into
-- every module, so a module still works alone. It loads first (the first file of every TOC), so
-- Core.lua can take its helpers at file load: `local G = ns.Game`. Skin.lua also offers each one
-- as S.<Name>. A game wrapper two modules need goes here, with a case in the toolkit test.
-- Nothing here builds a frame, registers an event or reads the game at load.

local _, ns = ...
local G = ns.Game or {}
ns.Game = G

---- Secret values -------------------------------------------------------------------------
-- In a fight the game can hand back secret values (names, health, auras, chat text). No
-- arithmetic, comparison, string work or table key on them: check first.

-- Is v a secret value? Always a boolean.
function G.Secret(v)
    return v ~= nil and issecretvalue ~= nil and issecretvalue(v) == true
end

-- Is v there and readable (not nil, not secret)?
function G.Readable(v)
    return v ~= nil and not G.Secret(v)
end

-- v when it is readable, else nil: `local name = G.Plain(UnitName(unit))`.
function G.Plain(v)
    if G.Secret(v) then return nil end
    return v
end

---- Texts ---------------------------------------------------------------------------------

-- A text that may be missing (a short name some settings have, a name only some ids have): the
-- client's language, else English, else nil. ns.L gives a missing key back as it is, so
-- `L["S_" .. key] or label` never reaches its fallback and the player sees the key. Ask ns.L for
-- a text that must be there: the tests stop when it is not (tests/texts.lua).
function ns.Text(key)
    if key == nil or not (ns.T and ns.T.en and ns.T.en[key] ~= nil) then return nil end
    return ns.L[key]
end

---- Combat --------------------------------------------------------------------------------

-- Does the game refuse changes to secure frames now (a fight)?
function G.InCombat()
    return InCombatLockdown ~= nil and InCombatLockdown() == true
end

---- Money ---------------------------------------------------------------------------------

-- The player's money in copper; 0 when the game does not tell.
function G.PlayerMoney()
    local m = GetMoney and GetMoney()
    if type(m) ~= "number" or G.Secret(m) then return 0 end
    return m
end

-- Money for a chat line: the game's coin pictures, from 1 gold up without the copper (owner's
-- decision of 2026-11-21); "12g 30s" on a client without them. Windows use S.MoneyText.
function G.ChatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    local neg = copper < 0
    copper = math.abs(copper)
    if copper >= 10000 then copper = copper - copper % 100 end
    local text
    if GetCoinTextureString then
        text = GetCoinTextureString(copper)
    else
        local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
        local parts = {}
        if g > 0 then parts[#parts + 1] = g .. "g" end
        if s > 0 then parts[#parts + 1] = s .. "s" end
        if (c > 0 and g == 0) or #parts == 0 then parts[#parts + 1] = c .. "c" end
        text = table.concat(parts, " ")
    end
    return neg and ("-" .. text) or text
end

---- Pets ----------------------------------------------------------------------------------

-- The food a hunter's pet should eat now (Simple Macros' feed macro, Reminders' hungry pet):
-- of what the bags hold (the reagent bag too), what the game says the pet eats
-- (C_PetInfo.CanPetEatItem, so its diet and any rule of the client count) that still makes it
-- fully happy, the lowest such level first so better food is kept, the bigger stack on a tie;
-- else the highest level it eats. A food G.PET_FULL levels or less under the pet gives the
-- most happiness (classic's bands). Returns the item id or nil, and true as the second value
-- when a food's level is not loaded yet (ask again later).
G.PET_FULL = 10

function G.PetFood(level)
    local P = C_PetInfo
    if not (P and P.CanPetEatItem) then return nil end
    if type(level) ~= "number" or G.Secret(level) or level < 1 then
        local l = UnitLevel and UnitLevel("pet")
        if type(l) ~= "number" or G.Secret(l) or l < 1 then l = UnitLevel and UnitLevel("player") end
        level = type(l) == "number" and not G.Secret(l) and l or 60
    end
    local C = C_Container
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local full, low, wait
    local seen = {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local n = C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag)
            or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
        for slot = 1, n do
            local id
            if C and C.GetContainerItemID then id = C.GetContainerItemID(bag, slot)
            elseif GetContainerItemID then id = GetContainerItemID(bag, slot) end
            if id and not seen[id] then
                seen[id] = true
                local ok, can = pcall(P.CanPetEatItem, id)
                if ok and can == true then
                    local r = C_Item and C_Item.GetItemInfo and { pcall(C_Item.GetItemInfo, id) } or {}
                    local lvl = r[1] and type(r[5]) == "number" and r[5] or nil
                    if not lvl then
                        wait = true
                    else
                        local e = { id = id, level = lvl, n = count and count(id) or 0 }
                        if lvl >= level - G.PET_FULL then
                            if not full or lvl < full.level or (lvl == full.level and (e.n > full.n
                                or (e.n == full.n and id < full.id))) then full = e end
                        elseif not low or lvl > low.level or (lvl == low.level and e.n > low.n) then
                            low = e
                        end
                    end
                end
            end
        end
    end
    local best = full or low
    return best and best.id, wait
end

-- How happy the hunter's pet is: 1 unhappy (red), 2 content (yellow), 3 happy (green), and its
-- damage in percent (125 when happy). nil without a hunter pet or when the game does not tell.
function G.PetHappiness()
    local get = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness
    if not get then return nil end
    local ok, h, dmg = pcall(get)
    if not ok or type(h) ~= "number" or G.Secret(h) then return nil end
    if type(dmg) ~= "number" or G.Secret(dmg) then dmg = nil end
    return h, dmg
end

---- Text ----------------------------------------------------------------------------------
-- At most `max` bytes of a text, cut before a whole UTF-8 character (string.sub cuts inside one).
function G.Cut(text, max)
    if #text <= max then return text end
    while max > 0 do
        local b = text:byte(max + 1)
        if b < 0x80 or b >= 0xC0 then break end
        max = max - 1
    end
    return text:sub(1, max)
end

---- Bank ----------------------------------------------------------------------------------
-- The containers of the character's bank: its tabs where the client has them (container -1 is
-- the keyring there, and BANK_CONTAINER is nil), else the old bank and its bag slots. A tab the
-- character did not buy has no slots. They can be read only while the bank is open.
function G.BankBags()
    local out = {}
    local ids = Enum and Enum.BagIndex
    if ids and ids.CharacterBankTab_1 then
        for i = 1, 9 do out[#out + 1] = ids["CharacterBankTab_" .. i] end
        return out
    end
    out[1] = BANK_CONTAINER or -1
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do out[#out + 1] = b end
    return out
end

---- Names ---------------------------------------------------------------------------------
-- A WoW Forever name can have a surname ("Bullet Rainy"). UnitName gives the first name alone
-- (the surname, or on another client the realm, is its second value), while senders of chat and
-- addon messages, friends and guild lists carry the whole name, often with "-Realm".

local function text(v) return type(v) == "string" and v ~= "" and not G.Secret(v) end

-- The unit's whole name, "Bullet Rainy", or its first name when it has no surname or the client
-- does not tell one. nil when the name is hidden or there is no such unit.
function G.FullName(unit)
    if not UnitName then return nil end
    local ok, first, surname = pcall(UnitName, unit or "player")
    if not ok or not text(first) then return nil end
    if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
        local okFull, full = pcall(NameUtil.GetUnmodifiedUnitFullName, unit or "player")
        if okFull and text(full) then return full end
    end
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    local sep = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR
    if type(sep) == "string" and text(surname) then return first .. sep .. surname end
    return first
end

-- Do two names mean one character? The realm and the case do not matter. A name without a
-- surname is the first name of the other; with both surnames there the whole names must match,
-- so "Bullet Storm" is not "Bullet Rainy".
function G.SameName(a, b)
    if not text(a) or not text(b) then return false end
    a, b = G.Fold(a:match("^[^%-]+") or a), G.Fold(b:match("^[^%-]+") or b)
    return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end

-- Is this name, such as the sender of a message, the player? The game sends our own group and
-- guild messages back to us.
function G.IsMe(name)
    return G.SameName(name, G.FullName("player"))
end

---- Group ---------------------------------------------------------------------------------
-- The channel a message to the group goes to: INSTANCE_CHAT in a group the game made (a
-- battleground, the dungeon finder), where it refuses RAID and PARTY, else RAID or PARTY.
-- nil outside a group.
function G.GroupChannel()
    if not IsInGroup then return nil end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    return IsInGroup() and "PARTY" or nil
end

---- Text ----------------------------------------------------------------------------------
-- Lower case for a search in every language of the addons: string.lower knows only A to Z, so
-- Cyrillic, the accents of Western Europe and the Polish letters are done here.
local FOLD = {}
do
    local from = "\196\132\196\134\196\152\197\129\197\131\197\146\197\154\197\185\197\187" -- ĄĆĘŁŃŒŚŹŻ
    for c in from:gmatch("[\196\197].") do FOLD[c] = c:sub(1, 1) .. string.char(c:byte(2) + 1) end
    for b = 128, 158 do -- À to Þ, without the sign ×
        if b ~= 151 then FOLD["\195" .. string.char(b)] = "\195" .. string.char(b + 32) end
    end
    for b = 144, 159 do FOLD["\208" .. string.char(b)] = "\208" .. string.char(b + 32) end -- А to П
    for b = 160, 175 do FOLD["\208" .. string.char(b)] = "\209" .. string.char(b - 32) end -- Р to Я
    FOLD["\208\129"] = "\209\145" -- Ё
end

function G.Fold(s)
    if type(s) == "number" then s = tostring(s) end
    if type(s) ~= "string" or G.Secret(s) then return "" end
    return (s:lower():gsub("[\195\196\197\208][\128-\191]", FOLD))
end
G.Lower = G.Fold

---- Spells and talents ----------------------------------------------------------------------
-- The old globals (IsPlayerSpell, GetTalentTabInfo, ChatEdit_InsertLink, ...) are
-- gone from WoW Forever unless the player switches them on (Blizzard_Deprecated*), so each is
-- only the fallback behind its C_ call, here and nowhere else.

-- Does the character know this very spell id: true, false, or nil when the client cannot tell.
-- Being in the spellbook is no sign: it also lists the spells still to learn.
function G.KnowsSpell(id)
    if not id then return false end
    local ask = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
    if not ask then return nil end
    local ok, yes = pcall(ask, id)
    return ok and not G.Secret(yes) and yes == true
end

-- The green range the client gives for the player's own level, or nil. On WoW Forever it is too
-- small (5 at level 45, where the quest log still shows quests nine levels below in green), so it
-- never makes a level gray by itself: ask G.GrayLevel.
function G.TrivialRange()
    local f = UnitQuestTrivialLevelRange or GetQuestGreenRange
    if not f then return nil end
    local ok, range = pcall(f, "player")
    range = ok and G.Plain(range) or nil
    return type(range) == "number" and range or nil
end

-- The highest quest level that is gray at a level (the player's own without one): the classic
-- rule, or lower when the client says so for the player's own level.
function G.GrayLevel(level)
    local mine = G.Plain(UnitLevel and UnitLevel("player")) or 1
    level = level or mine
    local gray
    if level <= 5 then gray = 0
    elseif level <= 39 then gray = level - 5 - math.floor(level / 10)
    elseif level <= 59 then gray = level - 1 - math.floor(level / 5)
    else gray = level - 9 end
    local range = level == mine and G.TrivialRange()
    if range then gray = math.min(gray, level - range - 1) end
    return math.max(0, gray)
end

-- Is a quest an NPC offers gray? `told` is what the client says; its level, when known, has the
-- last word, since the client calls green quests trivial too.
function G.OfferIsGray(questID, told, level)
    if not G.Readable(told) or not told then return false end
    if not level and questID and C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
        local ok, l = pcall(C_QuestLog.GetQuestDifficultyLevel, questID)
        level = ok and l or nil
    end
    level = G.Plain(level)
    if type(level) ~= "number" or level <= 0 then return true end
    return level <= G.GrayLevel()
end

-- Does the game's quest log show this quest in gray? nil when the client does not tell.
function G.QuestIsGray(questID)
    local f = C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer
    local trivial = Enum and Enum.RelativeContentDifficulty and Enum.RelativeContentDifficulty.Trivial
    if not f or not trivial or not questID then return nil end
    local ok, v = pcall(f, questID)
    if not ok or not G.Readable(v) then return nil end
    return v == trivial
end

-- A character can keep two sets of talents. A question that names no set is answered for the first
-- one, also while the second is played, so everything here asks for the active set.
local function activeSet()
    local f = C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
    if not f then return nil end
    local ok, set = pcall(f, false, false)
    return ok and type(set) == "number" and not G.Secret(set) and set or nil
end

-- The set of talents that is played (1 or 2); nil when the client does not say.
G.TalentSet = activeSet

-- the skill line of a talent tree -> its tab
local TREE_TAB = {
    [26] = 1, [256] = 2, [257] = 3, [594] = 1, [267] = 2, [184] = 3, [50] = 1, [163] = 2, [51] = 3,
    [253] = 1, [38] = 2, [39] = 3, [613] = 1, [56] = 2, [78] = 3, [375] = 1, [373] = 2, [374] = 3,
    [237] = 1, [8] = 2, [6] = 3, [355] = 1, [354] = 2, [593] = 3, [574] = 1, [134] = 2, [573] = 3,
}

-- The points of the active set in each of the three tabs, read as the game's talent window
-- does it; nil when the client does not tell all of it.
local function activePoints()
    local C, T = C_SpecializationInfo, C_Traits
    if not (C and C.GetCombatConfigIDForSpecGroup and T and T.GetConfigInfo and T.GetGroupDisplayInfoByTreeID
        and T.GetGroupCurrencyInfo) then return nil end
    local set = activeSet()
    if not set then return nil end
    local ok, points = pcall(function()
        local id = C.GetCombatConfigIDForSpecGroup(set)
        local info = id and T.GetConfigInfo(id)
        if not info then return nil end
        local groups, tabOf, sum = {}, {}, {}
        for _, tree in ipairs(info.treeIDs or {}) do
            for i, shown in ipairs(T.GetGroupDisplayInfoByTreeID(tree) or {}) do
                local tab = TREE_TAB[shown.skillLineID] or i
                groups[#groups + 1], tabOf[shown.groupID] = shown.groupID, tab
                sum[tab] = 0
            end
        end
        if #groups ~= 3 or not (sum[1] and sum[2] and sum[3]) then return nil end
        local spent = T.GetGroupCurrencyInfo(id, groups)
        if not spent or #spent == 0 then return nil end
        local all = 0
        for _, g in ipairs(spent) do
            local tab, c = tabOf[g.traitNodeGroupID], (g.currencyInfos or {})[1]
            if tab and (not c or G.Secret(c.spent) or type(c.spent) ~= "number") then return nil end
            if tab then sum[tab], all = c.spent, all + c.spent end
        end
        -- nothing spent at all may be an answer that is not there yet
        return all > 0 and sum or nil
    end)
    return ok and points or nil
end

-- The points of the active set in a talent tab, its name and its role ("TANK", "HEALER",
-- "DAMAGER", when the game says one); nil for a tab the character does not have. `known` is what
-- activePoints gave.
local function talentTab(i, known)
    local C, set = C_SpecializationInfo, activeSet()
    if C and C.GetSpecializationInfo then
        local ok, _, name, _, _, role, _, points = pcall(C.GetSpecializationInfo, i, false, false, nil, nil, set)
        if not ok or not text(name) then return nil end
        if known and known[i] then points = known[i] end
        return type(points) == "number" and not G.Secret(points) and points or 0, name, text(role) and role or nil
    end
    if not GetTalentTabInfo then return nil end
    -- an older client gives the name first, or an id before it
    local r = { pcall(GetTalentTabInfo, i, false, false, set) }
    if not r[1] then return nil end
    local first = type(r[2]) == "string" and 2 or 3
    if type(r[first]) ~= "string" then return nil end
    local points = first == 2 and r[4] or r[6]
    return type(points) == "number" and points or 0, r[first], nil
end

function G.TalentTab(i)
    return talentTab(i, activePoints())
end

-- The talent tab of the active set with the most points (at least `least`, 1 when left out), its
-- points and role.
function G.MainTalentTab(least)
    local tab, most, role = nil, (least or 1) - 1, nil
    local known = activePoints()
    for i = 1, 3 do
        local points, _, r = talentTab(i, known)
        if points and points > most then tab, most, role = i, points, r end
    end
    if tab then return tab, most, role end
end

-- The id of the specialization the game says the character plays; nil when it says none.
function G.SpecId()
    local C = C_SpecializationInfo
    local active, info = C and C.GetSpecialization or GetSpecialization, C and C.GetSpecializationInfo or GetSpecializationInfo
    if not (active and info) then return nil end
    -- a class that picks no specialization still has a default one there, which says nothing
    if C and C.IsSpecSelectionEnabled and UnitClass then
        local fine, on = pcall(C.IsSpecSelectionEnabled, (select(3, UnitClass("player"))))
        if fine and on == false then return nil end
    end
    local set = activeSet()
    local ok, i = pcall(active, false, false, set)
    if not ok or type(i) ~= "number" or G.Secret(i) then return nil end
    local fine, id = pcall(info, i, false, false, nil, nil, set)
    return fine and type(id) == "number" and not G.Secret(id) and id or nil
end

---- Chat windows --------------------------------------------------------------------------
G.CHAT_WINDOWS = Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatWindows or 10

---- Links ---------------------------------------------------------------------------------
-- Puts a link into the open chat box, as a Shift-click does. True when the game took it.
function G.InsertLink(link)
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if not insert or not text(link) then return false end
    return insert(link) ~= false
end

-- Calls fn(link) after each Shift-click on something that has a link. False on a client that
-- offers no such call.
function G.OnLink(fn)
    if not hooksecurefunc then return false end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", fn)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", fn)
    else
        return false
    end
    return true
end

---- The map ------------------------------------------------------------------------------
-- The player has one waypoint on the world map, so a guide that ends takes it away only while
-- it is still the guide's own. map, x and y (0 to 1) are what it was set with. Returns true when
-- it is gone; a client that cannot tell whose it is keeps it.
function G.ClearWaypoint(map, x, y)
    local M = C_Map
    if not (map and x and y and M and M.GetUserWaypoint and M.ClearUserWaypoint) then return false end
    local ok, p = pcall(M.GetUserWaypoint)
    if not ok or G.Secret(p) or type(p) ~= "table" then return false end
    local id, at = p.uiMapID, p.position
    if G.Secret(id) or id ~= map or G.Secret(at) or type(at) ~= "table" then return false end
    local px, py = at.x, at.y
    if G.Secret(px) or G.Secret(py) or type(px) ~= "number" or type(py) ~= "number" then return false end
    if math.abs(px - x) > 0.001 or math.abs(py - y) > 0.001 then return false end
    return (pcall(M.ClearUserWaypoint))
end

---- Chat ----------------------------------------------------------------------------------
-- The game refuses an addon's chat message while its chat lockdown is on (in an instance in a
-- fight; ADDON_ACTION_BLOCKED, nothing a pcall sees), so every message to the chat goes through
-- G.Chat. A message the player asked for by a click then goes into the chat box with its
-- command, and the player's own Enter sends it; anything else is left out.

-- Does the game refuse chat messages from addons now?
function G.ChatLocked()
    local C = C_ChatInfo
    if C and C.InChatMessagingLockdown then
        local ok, locked = pcall(C.InChatMessagingLockdown)
        if ok and not G.Secret(locked) then return locked == true end
        return true
    end
    -- A client without the call: assume the lockdown of a fight in an instance.
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    return G.InCombat() and inside and (kind == "party" or kind == "raid") or false
end

G.CHAT_SLASH = { SAY = "/s ", YELL = "/y ", PARTY = "/p ", RAID = "/ra ", RAID_WARNING = "/rw ",
                 GUILD = "/g ", OFFICER = "/o ", INSTANCE_CHAT = "/i ", EMOTE = "/e " }

-- Opens the chat box with the message behind its channel's command (/p, /w Name, /2).
function G.ChatBox(text, channel, target)
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    if not open or type(text) ~= "string" then return false end
    local slash = G.CHAT_SLASH[channel]
    if channel == "WHISPER" and target then slash = "/w " .. tostring(target) .. " "
    elseif channel == "CHANNEL" and target then slash = "/" .. tostring(target) .. " " end
    open((slash or "") .. text)
    return true
end

-- Sends a chat message. Returns "sent", "box" (it waits in the chat box for the player's Enter;
-- only with `click`, for a message the player asked for) or false (the game refuses it now).
function G.Chat(text, channel, target, click)
    if type(text) ~= "string" or text == "" or not channel then return false end
    if G.ChatLocked() then
        if click and G.ChatBox(text, channel, target) then return "box" end
        return false
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    local ok = pcall(send, text, channel, nil, target)
    if ok then return "sent" end
    if click and G.ChatBox(text, channel, target) then return "box" end
    return false
end
