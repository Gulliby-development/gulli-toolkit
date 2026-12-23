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
