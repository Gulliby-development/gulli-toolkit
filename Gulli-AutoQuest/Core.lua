-- Takes and hands in quests without the extra taps. It never picks a reward when there is a
-- choice (unless the player asks for the best vendor price), never pays gold to finish a
-- quest, and pauses with a key, a switch or for five minutes.

local ADDON, ns = ...
local L = ns.L

ns.DEFAULTS = {
    accept = true, turnIn = true, skipTrivial = true,
    shared = false,       -- accept quests a group member shares
    itemQuests = false,   -- hand in quests that take items other than quest items
    skipElite = false, skipDungeon = false, skipGroup = false,
    minFree = 0,          -- keep this many quest log places free (0: off)
    pickBest = false,     -- take the reward with the best vendor price
    targetKey = nil,      -- the key that targets a mob the quest log needs (none: off)
    mobRows = 3,          -- rows of the mob list under the quest mob button (0: none)
    useItem = true,       -- the quest mob key uses the quest's item on the mob
    gossip = true,        -- pick the only talk line of an NPC (a quest talk step)
    starter = true,       -- a card when an item that starts a quest comes into the bags
    chat = false,         -- a chat line for each quest taken or handed in
    paused = false, pauseUntil = 0, pauseKey = "SHIFT",
}
ns.KEYS = { "SHIFT", "CTRL", "ALT", "NONE" }
ns.PAUSE_MINUTES = 5
local TAG_GROUP, TAG_RAID, TAG_DUNGEON, TAG_RAID10, TAG_RAID25 = 1, 62, 81, 88, 89
local QUEST_CLASS = 12

local function say(msg) print("|cff9ad0ffGulli AutoQuest|r: " .. msg) end
-- What a vendor pays for one, nil while the client does not have the item.
local function sellPrice(link)
    if not link then return nil end
    local name, _, _, _, _, _, _, _, _, _, price = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link)
    return name and (price or 0) or nil
end
local function itemClass(link)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f or not link then return nil end
    return select(6, f(link))
end
-- The name of the player who shares the open quest, nil when an NPC offers it.
function ns.Sharer()
    if not UnitIsPlayer then return nil end
    local ok, isPlayer = pcall(UnitIsPlayer, "questnpc")
    if not ok or (issecretvalue and issecretvalue(isPlayer)) or not isPlayer then return nil end
    -- A player whose name the game hides is still a player, never an NPC.
    return ns.Game.FullName("questnpc") or "?"
end

-- Gulli Social may turn away quests strangers share; Auto Quest then never takes them.
function ns.SocialDeclines(name)
    return GulliSocial and GulliSocial.DeclinesShare and name and GulliSocial.DeclinesShare(name) or false
end

local function npcID()
    local guid = UnitGUID and UnitGUID("npc")
    if issecretvalue and issecretvalue(guid) then return nil end
    return guid and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end
-- The NPC the player talks to; a quest an item or a player offers has none, and the one talked to
-- before stays in ns.last for the Ignore button.
local function noteNpc()
    local id = npcID()
    if id then
        local name = UnitName and UnitName("npc")
        if issecretvalue and issecretvalue(name) then name = nil end
        ns.last.npc, ns.last.npcName = id, name
    end
    return id
end
local function questTag(id)
    if id and C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local info = C_QuestLog.GetQuestTagInfo(id)
        if info then return info.tagID, info.isElite end
    end
end
local function logFree()
    local Q = C_QuestLog or {}
    local _, n = (Q.GetNumQuestLogEntries or GetNumQuestLogEntries)()
    local max = (Q.GetMaxNumQuestsCanAccept and Q.GetMaxNumQuestsCanAccept()) or MAX_QUESTS or 20
    return max - (n or 0)
end
local function keyDown(key)
    if key == "SHIFT" then return IsShiftKeyDown and IsShiftKeyDown() end
    if key == "CTRL" then return IsControlKeyDown and IsControlKeyDown() end
    if key == "ALT" then return IsAltKeyDown and IsAltKeyDown() end
    return false
end

-- Why it waits now: "key", "switch", "timer" or nil.
function ns.Paused()
    local db = ns.db
    if keyDown(db.pauseKey) then return "key" end
    if db.paused then return "switch" end
    if (db.pauseUntil or 0) > time() then return "timer" end
end

function ns.SetPaused(on)
    ns.db.paused = on and true or false
    if not on then ns.db.pauseUntil = 0 end
    if ns.Refresh then ns.Refresh() end
end

function ns.PauseFor(minutes)
    ns.db.pauseUntil = time() + minutes * 60
    if ns.Refresh then ns.Refresh() end
end

-- Counters of this session, kept in the saved variables so a /reload does not lose them.
local function count(key, n)
    local s = ns.db.session
    s[key] = (s[key] or 0) + (n or 1)
    if ns.Refresh then ns.Refresh() end
end

-- One feed line after a quiet moment: "Taken 3, handed in 2".
local batch = { taken = 0, done = 0, waiting = false }
local function feed(kind, title)
    batch[kind] = batch[kind] + 1
    if ns.db.chat and title then say((kind == "taken" and L.TOOK or L.HANDED):format(title)) end
    if batch.waiting then return end
    batch.waiting = true
    C_Timer.After(10, function()
        batch.waiting = false
        if batch.taken + batch.done == 0 then return end
        local text = L.FEED:format(batch.taken, batch.done)
        batch.taken, batch.done = 0, 0
        if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("AutoQuest", text) end
    end)
end

-- Ignore list -------------------------------------------------------------------------------

ns.last = {} -- { npc = id, npcName, quest = id, questTitle, accepted = id, acceptedTitle }

function ns.IgnoreNpc(id, name)
    if not id then return false end
    ns.db.ignoreNpc[id] = name or tostring(id)
    if ns.Refresh then ns.Refresh() end
    return true
end
function ns.IgnoreQuest(id, title)
    if not id then return false end
    ns.db.ignoreQuest[id] = title or tostring(id)
    if ns.Refresh then ns.Refresh() end
    return true
end
function ns.Unignore(kind, id)
    ns.db[kind == "npc" and "ignoreNpc" or "ignoreQuest"][id] = nil
    if ns.Refresh then ns.Refresh() end
end

-- The ignore list for the window: { kind, id, name }, NPCs first.
function ns.Ignored()
    local out = {}
    for id, name in pairs(ns.db.ignoreNpc) do out[#out + 1] = { kind = "npc", id = id, name = name } end
    for id, name in pairs(ns.db.ignoreQuest) do out[#out + 1] = { kind = "quest", id = id, name = name } end
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return a.kind == "npc" end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- Rules -------------------------------------------------------------------------------------

-- Quests at an NPC, the retail way (C_GossipInfo) with the old greeting as fallback:
-- { { kind = "active"|"available", ref, id, complete, trivial } }.
function ns.Offered(event)
    local out = {}
    if event == "GOSSIP_SHOW" and C_GossipInfo then
        for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            out[#out + 1] = { kind = "active", ref = q.questID, id = q.questID, complete = q.isComplete }
        end
        for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            out[#out + 1] = { kind = "available", ref = q.questID, id = q.questID,
                trivial = ns.Game.OfferIsGray(q.questID, q.isTrivial, q.questLevel) }
        end
    elseif event == "QUEST_GREETING" then
        for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
            local _, complete = GetActiveTitle(i)
            out[#out + 1] = { kind = "active", ref = i, id = GetActiveQuestID and GetActiveQuestID(i), complete = complete }
        end
        for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
            local trivial, id, _
            if GetAvailableQuestInfo then trivial, _, _, _, id = GetAvailableQuestInfo(i) end
            out[#out + 1] = { kind = "available", ref = i, id = id,
                trivial = ns.Game.OfferIsGray(id, trivial) }
        end
    end
    return out
end

-- In a group with someone else: an escort or event quest (Events.lua) waits for the player,
-- since its NPC is busy for the others once one starts it.
local function withOthers()
    if IsInGroup and not IsInGroup() then return false end
    return ((GetNumGroupMembers and GetNumGroupMembers()) or (GetNumSubgroupMembers and GetNumSubgroupMembers() + 1) or 0) > 1
end

-- Why a new quest is not taken: a text key, or nil to take it. id may be nil (old greeting).
function ns.SkipNew(id, trivial, group)
    local db = ns.db
    if not db.accept then return "OFF" end
    if id and db.ignoreQuest[id] then return "WHY_IGNORED" end
    if id and ns.EVENT_QUESTS and ns.EVENT_QUESTS[id] and withOthers() then return "WHY_EVENT" end
    if db.skipTrivial and trivial then return "WHY_TRIVIAL" end
    if db.minFree > 0 and logFree() <= db.minFree then return "WHY_FULL" end
    local tag, elite = questTag(id)
    if db.skipDungeon and (tag == TAG_DUNGEON or tag == TAG_RAID or tag == TAG_RAID10 or tag == TAG_RAID25) then
        return "WHY_DUNGEON"
    end
    if db.skipElite and elite then return "WHY_ELITE" end
    if db.skipGroup and (tag == TAG_GROUP or (group or 0) > 1) then return "WHY_GROUP" end
end

-- A quest that was opened and left to the player (it takes cloth or gold, a choice of rewards,
-- a group quest) is not opened again for a while: the NPC's other quests and lines stay in reach.
ns.WAIT_SECONDS = 60
ns.waits = {}
local function leave(id) if id then ns.waits[id] = GetTime() end end
local function waits(q)
    local at = q.id and ns.waits[q.id]
    return at ~= nil and GetTime() - at < ns.WAIT_SECONDS
end

-- What to open at an NPC: a finished quest first, then a new one. nil leaves the NPC alone.
function ns.Choose(offered)
    if ns.db.turnIn then
        for _, q in ipairs(offered) do
            if q.kind == "active" and q.complete and not waits(q)
                and not (q.id and ns.db.ignoreQuest[q.id]) then return q end
        end
    end
    for _, q in ipairs(offered) do
        if q.kind == "available" and not waits(q) and not ns.SkipNew(q.id, q.trivial) then return q end
    end
end

local function open(event, q)
    local G = event == "GOSSIP_SHOW" and C_GossipInfo
    if q.kind == "active" then
        if G then G.SelectActiveQuest(q.ref) else SelectActiveQuest(q.ref) end
    else
        if G then G.SelectAvailableQuest(q.ref) else SelectAvailableQuest(q.ref) end
    end
    count("clicks")
end

-- The reward a vendor pays most for (the whole stack), to point at it when the player must
-- choose. The fourth value is true while the client still loads one of them.
function ns.BestChoice(n)
    local best, bestPrice, bestLink, late = nil, -1, nil, false
    for i = 1, n do
        local link = GetQuestItemLink("choice", i)
        local price = sellPrice(link)
        if not price then price, late = 0, true end
        local num = GetQuestItemInfo and select(3, GetQuestItemInfo("choice", i))
        price = price * math.max(1, tonumber(num) or 1)
        if price > bestPrice then best, bestPrice, bestLink = i, price, link end
    end
    return best, bestPrice, bestLink, late
end

-- What the quest takes that is no quest item (cloth, ore, a currency...), as links or names. An
-- item the client cannot tell counts too, so the player decides.
function ns.TakesItems()
    local out = {}
    for i = 1, (GetNumQuestItems and GetNumQuestItems() or 0) do
        local link = GetQuestItemLink("required", i)
        local name, id, _
        if GetQuestItemInfo then name, _, _, _, _, id = GetQuestItemInfo("required", i) end
        if itemClass(link or id) ~= QUEST_CLASS then
            out[#out + 1] = link or (name and name ~= "" and name) or "?"
        end
    end
    for i = 1, (GetNumQuestCurrencies and GetNumQuestCurrencies() or 0) do
        local info = C_QuestOffer and C_QuestOffer.GetQuestRequiredCurrencyInfo
            and C_QuestOffer.GetQuestRequiredCurrencyInfo(i)
        out[#out + 1] = info and info.name or "?"
    end
    return out
end

-- A glow around the reward button with the best vendor price.
local glow
local function rewardButton(i)
    local f = QuestInfoRewardsFrame
    return (f and f.RewardButtons and f.RewardButtons[i]) or _G["QuestInfoRewardsFrameQuestInfoItem" .. i]
        or _G["QuestInfoItem" .. i]
end
function ns.MarkBest(i)
    local b = rewardButton(i)
    if not b then return end
    if not glow then
        glow = CreateFrame("Frame", nil, UIParent)
        glow.tex = glow:CreateTexture(nil, "OVERLAY")
        glow.tex:SetAllPoints()
        glow.tex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow.tex:SetBlendMode("ADD")
        glow.tex:SetVertexColor(1, 0.82, 0.2, 1)
    end
    glow:SetParent(b)
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", b, "TOPLEFT", -14, 14)
    glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", 54, -14)
    glow:Show()
    return glow
end

local function detailID() return GetQuestID and GetQuestID() or nil end
local function detailTitle() return GetTitleText and GetTitleText() or nil end

-- The game's chat bubble (Interface\\GossipFrame\\GossipGossipIcon) and the newer chat bubble.
-- A vendor, flight master, trainer, bank, inn or battlemaster line has its own icon.
ns.TALK_ICONS = { [132053] = true, [1019848] = true }
ns.TALK_MAX = 12 -- talk lines picked at one NPC before the player clicks again
local QUEST_LABEL = 1 -- Enum.GossipOptionRecFlags.QuestLabelPrepend

-- Whether a gossip line is only talk: the chat bubble or a quest line, open, and no spell.
function ns.TalkLine(o)
    if type(o) ~= "table" then return false end
    if o.status and o.status ~= 0 then return false end
    if o.spellID then return false end
    if type(o.flags) == "number" and o.flags % 2 == QUEST_LABEL then return true end
    local icon = o.icon
    if type(icon) == "number" then return ns.TALK_ICONS[icon] == true end
    if type(icon) == "string" then
        icon = icon:lower()
        return icon:find("gossipgossipicon", 1, true) ~= nil or icon:find("chatbubble", 1, true) ~= nil
    end
    return false
end

ns.talk = { picks = 0 }
local function gossipOnly()
    if not ns.db.gossip or not C_GossipInfo or not C_GossipInfo.GetOptions then return end
    local opts = C_GossipInfo.GetOptions() or {}
    if #opts ~= 1 then return end
    local o = opts[1]
    if not ns.TalkLine(o) then return end
    local id = o.gossipOptionID or o.optionID
    local t = ns.talk
    -- A line that brings back the same line, or a talk that never ends, waits for the player.
    if t.picks >= ns.TALK_MAX or (id and id == t.last) then return end
    t.picks, t.last = t.picks + 1, id
    if C_GossipInfo.SelectOption then C_GossipInfo.SelectOption(id or 1) end
    count("clicks")
    return true
end

-- A choice of rewards: pointed at, or taken with pickBest. An item the client still loads is
-- looked at again a few times while the same quest is open, then the player chooses alone.
ns.CHOICE_TRIES, ns.CHOICE_WAIT = 6, 0.5
local rewardOf -- the quest whose rewards are on the screen
local function chooseReward(id, n, try)
    local best, price, link, late = ns.BestChoice(n)
    if late and try < ns.CHOICE_TRIES then
        C_Timer.After(ns.CHOICE_WAIT, function()
            if rewardOf ~= id or detailID() ~= id or ns.paused or ns.Paused() then return end
            chooseReward(id, n, try + 1)
        end)
        return
    end
    if ns.db.pickBest and best and price > 0 and not late then
        GetQuestReward(best)
        say(L.PICKED:format(link))
        count("done"); count("clicks")
        feed("done", detailTitle())
        return
    end
    leave(id)
    if best and price > 0 and not late then
        ns.MarkBest(best)
        say(L.CHOOSE:format(link))
    else
        say(L.CHOOSE_ANY)
    end
end

function ns.OnEvent(event, ...)
    local db = ns.db
    if event == "QUEST_FINISHED" then rewardOf = nil; return end
    local npc
    if event == "GOSSIP_CLOSED" then ns.talk = { picks = 0 }; return end
    if event == "GOSSIP_SHOW" or event == "QUEST_GREETING" then
        npc = noteNpc()
        if ns.Refresh then ns.Refresh() end
    elseif event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" then
        npc = noteNpc()
        ns.last.quest, ns.last.questTitle = detailID(), detailTitle()
        if ns.Refresh then ns.Refresh() end
    end
    if event == "QUEST_ACCEPTED" then
        local a, b = ...
        local id = b or a -- classic sends (index, questID), retail (questID)
        ns.StarterTaken(id)
        if ns.pendingAccept and (id == ns.pendingAccept.id or not ns.pendingAccept.id) then
            ns.last.accepted, ns.last.acceptedTitle = id, ns.pendingAccept.title
            ns.pendingAccept = nil
            if ns.Refresh then ns.Refresh() end
        end
        return
    end
    if ns.Paused() then return end
    if npc and db.ignoreNpc[npc] then return end
    if event == "GOSSIP_SHOW" or event == "QUEST_GREETING" then
        local offered = ns.Offered(event)
        ns.listed = { npc = npc }
        for _, q in ipairs(offered) do if q.id then ns.listed[q.id] = true end end
        local q = ns.Choose(offered)
        if q then open(event, q)
        elseif event == "GOSSIP_SHOW" and #offered == 0 then gossipOnly() end
    elseif event == "QUEST_DETAIL" then
        -- A quest a player shares: only with the switch, and never one Gulli Social turns away.
        local from = ns.Sharer()
        if from and (not db.shared or ns.SocialDeclines(from)) then return end
        local id = detailID()
        -- An NPC with one quest shows it at once, with no list: a gray one is told apart here. One
        -- from this NPC's list was picked by the player.
        local picked = npc and id and ns.listed and ns.listed.npc == npc and ns.listed[id]
        local trivial = id and not picked and C_QuestLog and C_QuestLog.IsQuestTrivial
            and ns.Game.OfferIsGray(id, C_QuestLog.IsQuestTrivial(id))
        local why = ns.SkipNew(id, trivial, GetSuggestedGroupNum and GetSuggestedGroupNum())
        if why then
            leave(id)
            if why ~= "OFF" then say(L.SKIPPED:format(detailTitle() or "?", L[why])) end
            return
        end
        ns.pendingAccept = { id = id, title = detailTitle() }
        if QuestGetAutoAccept and QuestGetAutoAccept() then
            if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end
        else
            AcceptQuest()
        end
        count("taken"); count("clicks")
        feed("taken", detailTitle())
    elseif event == "QUEST_ACCEPT_CONFIRM" then
        local starter = ...
        if ns.Game.Secret(starter) then return end
        if db.accept and db.shared and ConfirmAcceptQuest and not ns.SocialDeclines(starter) then
            ConfirmAcceptQuest(); count("clicks")
        end
    elseif event == "QUEST_PROGRESS" then
        local id = detailID()
        if not db.turnIn or (id and db.ignoreQuest[id]) then return end
        if not IsQuestCompletable() or (GetQuestMoneyToGet and GetQuestMoneyToGet() or 0) > 0 then leave(id); return end
        if not db.itemQuests then
            local items = ns.TakesItems()
            if #items > 0 then leave(id); say(L.TAKES_ITEMS:format(items[1])); return end
        end
        CompleteQuest()
        count("clicks")
    elseif event == "QUEST_COMPLETE" then
        local id = detailID()
        if not db.turnIn or (id and db.ignoreQuest[id]) then return end
        local n = GetNumQuestChoices() or 0
        rewardOf = id
        if n > 1 then return chooseReward(id, n, 1) end
        GetQuestReward(n)
        count("done"); count("clicks")
        feed("done", detailTitle())
    end
end

-- Items that start a quest -------------------------------------------------------------------

-- With fast loot such an item goes into the bags unseen, so a card names it once a session. Only
-- an item that was not in the bags at the look before counts, never one the character came with.
ns.STARTER_SECONDS = 20
ns.STARTER_FIRST = 3 -- seconds after entering the game until the bags are looked at first
local STARTER_TRIES = 5
local held, told, cards = nil, {}, {} -- held: item ids at the last look, nil before the first
local due, again, tries = {}, false, 0

-- The quest an item in this slot starts, nil when it starts none the character can still take.
function ns.StarterQuest(bag, slot)
    local id, active
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local q = C_Container.GetContainerItemQuestInfo(bag, slot)
        if q then id, active = q.questID, q.isActive end
    elseif GetContainerItemQuestInfo then
        local _
        _, id, active = GetContainerItemQuestInfo(bag, slot)
    end
    if ns.Game.Secret(id) or ns.Game.Secret(active) then return nil end
    if not id or id == 0 or active or ns.db.ignoreQuest[id] then return nil end
    local Q = C_QuestLog or {}
    if Q.IsOnQuest and Q.IsOnQuest(id) then return nil end
    local done = Q.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if done and done(id) then return nil end
    return id
end

local function showStarters()
    local S, list = ns.Skin, due
    due = {}
    if ns.paused or not ns.db.starter then return end
    local bags = S.Bags()
    for _, item in ipairs(list) do
        -- After a fight the item may be used or gone.
        for _, it in ipairs(bags.slots) do
            local quest = it.id == item.id and ns.StarterQuest(it.bag, it.slot)
            if quest then
                local icon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
                cards[quest] = S.Toast({ key = "starter" .. item.id, icon = icon and icon(item.id) or ns.OPT_ICON.starter,
                    title = S.QualityHex(it.quality or 1) .. item.name .. "|r", text = L.STARTER, kind = "good",
                    seconds = ns.STARTER_SECONDS })
                if GulliToolkit and GulliToolkit.Notify then
                    GulliToolkit.Notify("AutoQuest", L.STARTER_FEED:format(item.name))
                end
                break
            end
        end
    end
end

-- Looks at the bags for new items; the first look only notes what is there.
function ns.LookForStarters()
    if not ns.db or ns.paused then return end
    local was, now, late = held, {}, false
    for _, it in ipairs(ns.Skin.Bags().slots) do
        local id = it.id
        if not was or was[id] or told[id] then
            now[id] = true
        elseif not now[id] then
            local name = type(it.link) == "string" and it.link:match("%[(.-)%]")
            if name and name ~= "" then
                now[id] = true
                if ns.db.starter and ns.StarterQuest(it.bag, it.slot) then
                    told[id] = true
                    due[#due + 1] = { id = id, name = name }
                end
            else
                late = true -- the client still loads the item: look again
            end
        end
    end
    held = now
    if not late then tries = 0
    elseif not again and tries < STARTER_TRIES then
        again, tries = true, tries + 1
        C_Timer.After(1, function() again = false; ns.LookForStarters() end)
    end
    if #due > 0 then ns.Skin.AfterCombat("starters", showStarters) end
end

-- Forgets the last look, so what comes in while the module is paused is never told later.
function ns.ForgetBags() held, due = nil, {} end

function ns.WatchStarters()
    if ns.watching then return end
    ns.watching = true
    C_Timer.After(ns.STARTER_FIRST, function()
        ns.Skin.OnBags("starters", ns.LookForStarters)
        ns.LookForStarters()
    end)
end

-- The quest was taken: its card has nothing more to say.
function ns.StarterTaken(quest)
    local card = quest and cards[quest]
    if not card then return end
    cards[quest] = nil
    if card:IsShown() then card:Dismiss() end
end

-- Quest mob key ------------------------------------------------------------------------------

-- A key the player sets (targetKey) and the quest mob button click one secure button whose macro
-- targets a mob that a quest in the log still needs to kill; each row of the mob list under the
-- button clicks one of its own for one name (UI.lua sets them out of combat). Only names: the
-- game's /targetexact finds the mob, so it works at any range the game targets at.
ns.TARGET_MAX = 255 -- characters of the macro: a macro text longer than that may be cut by the game

local function escape(w) return (w:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")) end
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- "Kobold Vermin slain: 3/10" or "3/10 Kobold Vermin slain" -> "Kobold Vermin". The words
-- around the name come from the client's own QUEST_MONSTERS_KILLED, so it works in every language.
function ns.MobName(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return nil end
    local name = text:gsub("%d+%s*/%s*%d+", " "):gsub("[:：]", " ")
    local tpl = type(QUEST_MONSTERS_KILLED) == "string" and QUEST_MONSTERS_KILLED or "%s slain: %d/%d"
    tpl = tpl:gsub("%%%d*%$?[sd]", " "):gsub("[:：/]", " ")
    name = " " .. trim(name) .. " "
    for w in tpl:gmatch("%S+") do
        name = name:gsub("^%s*" .. escape(w) .. "%s", " "):gsub("%s" .. escape(w) .. "%s*$", " ")
    end
    name = trim(name)
    if name == "" or name:find("[\r\n]") then return nil end
    return name
end

local function count(o)
    local have, need = tonumber(o.numFulfilled), tonumber(o.numRequired)
    if not (have and need) and type(o.text) == "string" then
        local h, n = o.text:match("(%d+)%s*/%s*(%d+)")
        have, need = tonumber(h), tonumber(n)
    end
    return have or 0, need or 0
end

-- The row of ns.DROPS for an item objective: the one whose item the text names, else the k-th.
local function dropRow(rows, o, k)
    local name = C_Item and C_Item.GetItemNameByID
    for _, r in ipairs(name and rows or {}) do
        local ok, item = pcall(name, r[1])
        if ok and type(item) == "string" and item ~= "" and not (issecretvalue and issecretvalue(item))
            and type(o.text) == "string" and o.text:find(item, 1, true) then return r end
    end
    return rows[k]
end

-- Where the player is, by the data: true when the npc spawns in the zone named here (its area
-- ids of ns.NPC_AREAS, named by the client), false when it spawns only elsewhere, nil when nobody
-- can tell (no spawns in the data, or a client without C_Map.GetAreaInfo).
local areaNames = {}
local function areaName(a)
    if areaNames[a] == nil then
        local ok, name = pcall(C_Map.GetAreaInfo, a)
        areaNames[a] = ok and type(name) == "string" and name or false
    end
    return areaNames[a]
end

function ns.SpawnsHere(npc, here)
    local list = ns.NPC_AREAS and ns.NPC_AREAS[npc]
    if not list or not here or not (C_Map and C_Map.GetAreaInfo) then return nil end
    for _, a in ipairs(list) do
        if areaName(a) == here then return true end
    end
    return false
end

-- The droppers of an item to look for here: the ones that spawn here; for a quest of this zone's
-- header with none of them here, the ones nobody can place, else the first few (the quest zone's
-- come first in the data).
local function droppersHere(row, here, home)
    local out, unknown = {}, {}
    for j = 2, #row do
        local at = ns.SpawnsHere(row[j], here)
        if at then out[#out + 1] = row[j] elseif at == nil then unknown[#unknown + 1] = row[j] end
    end
    if #out > 0 or not home then return out end
    if #unknown > 0 then return unknown end
    for j = 2, math.min(#row, 6) do out[#out + 1] = row[j] end
    return out
end

-- The ns.KILLS row of a kill objective: the one with a mob of the text's name, else the k-th.
local function killRow(rows, name, k)
    for _, r in ipairs(rows or {}) do
        for _, id in ipairs(r) do
            if ns.CreatureName(id) == name then return r, true end
        end
    end
    return rows and rows[k], false
end

-- The item of a quest (by its quest log index) that the quest mob key may use on the quest's mobs:
-- the item the game shows beside the quest, while it is in the bags and only when it has a range.
-- A book or a summon has none and is never used. A quest that asks for more than one thing says
-- nowhere which of them its item is for, so its item is left to the player. nil else.
-- The second value is true when the quest has such an item at all, so a bag change can matter;
-- the third when uses are few (charges, a stack, used up): ns.FightMacro would waste them.
function ns.UseItemOf(index)
    if not ns.db or not ns.db.useItem or not GetQuestLogSpecialItemInfo then return nil end
    local I = C_Item or {}
    if not I.GetItemCount or not I.ItemHasRange then return nil end
    local ok, link, _, charges = pcall(GetQuestLogSpecialItemInfo, index)
    if not ok or not ns.Game.Readable(link) or type(link) ~= "string" then return nil end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return nil end
    local cok, have = pcall(I.GetItemCount, id)
    if not cok or not ns.Game.Readable(have) or (tonumber(have) or 0) < 1 then return nil, true end
    local rok, range = pcall(I.ItemHasRange, id)
    if not rok or not ns.Game.Readable(range) or range ~= true then return nil, true end
    local eok, eats = pcall(I.IsConsumableItem or function() end, id)
    local few = have > 1 or not ns.Game.Readable(charges) or (tonumber(charges) or 0) ~= 0
        or not eok or not ns.Game.Readable(eats) or eats == true
    return id, true, few
end

-- The mobs the quests still need where the player is: { { name, have, need, id, item, use }, ... },
-- the mobs to kill, then the mobs that drop an item to collect (ns.DROPS, with the item's count).
-- A quest counts under the quest log header of the player's zone (GetRealZoneText), and a quest of
-- another header too for the mobs of it that spawn here (Tanaris' Super Sticky in Un'Goro): the
-- key never reaches for a mob of a zone far away. A kill objective named by a group text ("Servants
-- of Grol Freed") looks for the mob the data names. A mob that two quests ask for is one entry;
-- its use is the item of the first of them that has one (ns.UseItemOf).
-- The second value is true while a name is still asked from the client.
function ns.QuestMobList()
    local Q = C_QuestLog or {}
    if not Q.GetInfo or not Q.GetQuestObjectives then return {} end
    local here = GetRealZoneText and GetRealZoneText() or nil
    local near, seen, drops, pending = {}, {}, {}, false
    local ids = ns.db and ns.db.mobIds
    local use
    ns.hasUseItem, ns.fewUses = false, {}
    local function add(into, name, have, need, id, item)
        if seen[name] then seen[name].use = seen[name].use or use; return end
        seen[name] = { name = name, have = have, need = need, id = id or (ids and ids[name]), item = item, use = use }
        into[#into + 1] = seen[name]
        if id and ids and not ids[name] then ids[name] = id end
    end
    local zone
    local n = (Q.GetNumQuestLogEntries or GetNumQuestLogEntries)()
    for i = 1, n or 0 do
        local info = Q.GetInfo(i)
        if info and info.isHeader then
            zone = info.title
        elseif info and info.questID and not info.isHidden and here then
            local q, home = info.questID, zone == here
            local ki, k = 0, 0
            local goals = Q.GetQuestObjectives(q) or {}
            local special, few
            use, special, few = ns.UseItemOf(info.questLogIndex or i)
            if #goals ~= 1 then use = nil end
            if special then ns.hasUseItem = true end
            if use and few then ns.fewUses[use] = true end
            for _, o in ipairs(goals) do
                if o.type == "item" then k = k + 1 end
                if o.type == "monster" then ki = ki + 1 end
                if o.type == "monster" and not o.finished then
                    local name = ns.MobName(o.text)
                    local row, named = killRow(ns.KILLS and ns.KILLS[q], name, ki)
                    local have, need = count(o)
                    for _, id in ipairs(row or {}) do
                        local at = ns.SpawnsHere(id, here)
                        if at or home then
                            local real = named and name or ns.CreatureName(id)
                            if not real then pending = true; real = name end
                            if real then add(near, real, have, need, id) end
                        end
                    end
                    if not row and home and name then add(near, name, have, need) end
                elseif o.type == "item" and not o.finished and ns.DROPS and ns.DROPS[q] then
                    local row = dropRow(ns.DROPS[q], o, k)
                    local have, need = count(o)
                    for _, id in ipairs(row and droppersHere(row, here, home) or {}) do
                        local name = ns.CreatureName(id)
                        if not name then pending = true
                        else add(drops, name, have, need, id, row[1]) end
                    end
                end
            end
        end
    end
    for _, m in ipairs(drops) do near[#near + 1] = m end
    return near, pending
end

-- Only the names of ns.QuestMobList.
function ns.QuestMobs()
    local names = {}
    for i, m in ipairs(ns.QuestMobList()) do names[i] = m.name end
    return names
end

-- For other modules (Mob Finder): the quest mobs nearby as copies { name, have, need, item },
-- never the tables the button keeps.
GulliAutoQuest = GulliAutoQuest or {}
function GulliAutoQuest.QuestMobs()
    if not ns.db then return {} end
    local out = {}
    for i, m in ipairs(ns.QuestMobList()) do
        out[i] = { name = m.name, have = m.have, need = m.need, item = m.item }
    end
    return out
end

-- The macro for names, tried from names[first] on, round the list. Out of a fight it starts with
-- no target, so a target that is none of the names never stops it; in a fight the target stays
-- (clearing it would stop the attack). /targetexact takes the nearest of a name, a corpse too, so
-- a corpse is dropped at once, and each later name runs only while nothing is targeted: the first
-- living find wins. keep: no clear at the start, for a press while a living mob of names[first]
-- is the target: /targetexact then goes on to the next mob of that name. Names that do not fit
-- go from the end; the first one stays.
-- uses: name -> the quest's item for it. The item follows its name at once, and once a mob is
-- found the macro stops there, so an item never goes on a mob of another name. In a fight the
-- target stays and may be another mob, so the item waits then (ns.FightMacro is for the fight).
function ns.TargetMacro(names, first, keep, uses)
    local n = #(names or {})
    if n == 0 then return nil end
    first = first or 1
    local lines, len = {}, -1
    local function put(line) lines[#lines + 1] = line; len = len + 1 + #line end
    if not keep then put("/cleartarget [nocombat]") end
    local bare = false -- a name before without an item: found, it must not get a later one's
    for k = 0, n - 1 do
        local name = names[(first - 1 + k) % n + 1]
        local block = { (k == 0 and "/targetexact " or "/targetexact [noexists] ") .. name, "/cleartarget [dead]" }
        local item = uses and uses[name]
        local function size()
            local add = 0
            for _, line in ipairs(block) do add = add + 1 + #line end
            return add
        end
        local plain = block
        if item then
            block = { block[1], block[2], "/use [exists,nocombat] item:" .. item }
            if bare then table.insert(block, 1, "/stopmacro [exists]") end
            if k < n - 1 then block[#block + 1] = "/stopmacro [exists]" end
            -- No room for the item: the name stays, the next press uses the item.
            if k > 0 and len + size() > ns.TARGET_MAX then block, item = plain, nil end
        end
        bare = not item
        local add = size()
        if k > 0 and len + add > ns.TARGET_MAX then break end
        for _, line in ipairs(block) do put(line) end
    end
    return table.concat(lines, "\n")
end

-- The macro for a press while the target is a mob the item still has to go on.
function ns.UseMacro(item)
    return "/use [exists,nodead] item:" .. item
end

local readable = ns.Game.Readable

-- The place in names of the target's name while the target is a living mob, else nil: then a
-- press goes on from it to the next mob of that name (ns.TargetMacro's keep).
function ns.CycleIndex(names)
    if not names or not (UnitExists and UnitExists("target")) then return nil end
    if UnitIsDead and UnitIsDead("target") then return nil end
    local ok, name = pcall(UnitName, "target")
    if not ok or not readable(name) then return nil end
    for i, n in ipairs(names) do
        if n == name then return i end
    end
    return nil
end

-- The macro of a whole fight that began with a mob its item still has to go on: every press uses
-- the item on the target, and once it is dead finds the next living one of that name. No other
-- names: one of them would be the target of the next press.
function ns.FightMacro(name, item)
    return "/cleartarget [dead]\n/targetexact [noexists] " .. name .. "\n/cleartarget [dead]\n/use [exists] item:" .. item
end

-- The mobs an item was used on: GUID -> { at, item }. The key passes such a mob over for a while,
-- so an item with few charges is not spent on one mob.
ns.USED_FOR = 30
ns.USE_WAIT = 10 -- how long after a press the item's cast still counts as that press's
ns.used = {}
-- item -> true once the game said it reaches a living mob: only then a macro uses it on a mob it
-- finds itself. The client does not say which items are for the ground or for a corpse.
ns.aims = {}
local pressed, tried

local function targetGuid()
    local ok, guid = pcall(UnitGUID, "target")
    return ok and readable(guid) and guid or nil
end

-- Whether the item was just used on the target; false when the game does not tell which mob it is.
function ns.UsedOnTarget()
    local guid = targetGuid()
    local u = guid and ns.used[guid]
    return u ~= nil and GetTime() - u.at < ns.USED_FOR
end

-- uses for a macro that finds the mob itself (name -> item): a macro cannot tell the mob that just
-- had the item from a fresh one, so an item used a moment ago is left out, and so is one not in
-- ns.aims yet. The press then only
-- targets, and the next one uses the item when the mob found is a fresh one (ns.UseHere).
function ns.BlindUses(uses)
    local out, now = {}, GetTime()
    for name, item in pairs(uses or {}) do
        out[name] = ns.aims[item] and item or nil
        for _, u in pairs(ns.used) do
            if u.item == item and now - u.at < ns.USED_FOR then out[name] = nil end
        end
    end
    return out
end

local function reaches(item)
    if not (C_Item and C_Item.IsItemInRange) then return false end
    local ok, near = pcall(C_Item.IsItemInRange, item, "target")
    if not (ok and readable(near) and near == true) then return false end
    ns.aims[item] = true
    return true
end

-- Whether the item's own cooldown runs (the global one does not count).
local function cooling(item)
    local get = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown
    if not get then return false end
    local ok, start, length = pcall(get, item)
    if not ok or not readable(start) or not readable(length) then return false end
    start, length = tonumber(start) or 0, tonumber(length) or 0
    return start > 0 and length > 1.5 and start + length > GetTime()
end

-- Whether a press uses the item on the target now: in range, ready, not used on it yet, and not
-- refused on it by the press before (then the key goes on to the next mob).
function ns.UseHere(item)
    if ns.UsedOnTarget() or cooling(item) then return false end
    if tried and tried.guid == targetGuid() and GetTime() - tried.at < ns.USED_FOR then return false end
    return reaches(item)
end

-- Whether a fight that starts now may use the item with every press: never one with few uses.
function ns.FightUse(item)
    return item ~= nil and not ns.fewUses[item] and not ns.UsedOnTarget() and (reaches(item) or ns.aims[item] == true)
end

-- A press that left a mob waiting for its item as the target; used: its macro had the item. The
-- cast the game reports next (ns.OnItemCast, true when it was that one) tells that it was used.
-- While a cast runs, that cast's mob stays the one noted. Returns true when the item is new in
-- ns.aims, so the macros can use it from now on.
function ns.NotePress(item, used)
    local guid = item and targetGuid()
    local ok, cast = pcall(UnitCastingInfo or function() end, "player")
    if pressed and ok and type(cast) ~= "nil" then return end
    local knew = item and ns.aims[item]
    local near = guid and reaches(item)
    pressed = guid and used and { guid = guid, item = item, at = GetTime() } or nil
    if used and near then tried = { guid = guid, at = GetTime() } end
    return near and not knew
end

function ns.OnItemCast(spell)
    local p = pressed
    if not p or not readable(spell) then return end
    if GetTime() - p.at > ns.USE_WAIT then pressed = nil; return end
    local ok, _, id = pcall(C_Item.GetItemSpell, p.item)
    if not ok or not readable(id) or id ~= spell then return end
    pressed, tried = nil, nil
    local now = GetTime()
    for guid, u in pairs(ns.used) do if now - u.at >= ns.USED_FOR then ns.used[guid] = nil end end
    ns.used[p.guid] = { at = now, item = p.item }
    return true
end

-- The npc id of a creature's GUID ("Creature-0-1-2-3-<id>-..."), else nil.
function ns.NpcId(guid)
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil
end

-- What the player works on now: a kind whose count went up (a kill) or the mob fought when a
-- fight starts. ns.hot[name] = when; the mob list shows those kinds first, newest first.
ns.hot, ns.lastHave = {}, {}

function ns.NoteProgress(list, now)
    for _, m in ipairs(list) do
        local prev = ns.lastHave[m.name]
        if prev and m.have > prev then ns.hot[m.name] = now end
        ns.lastHave[m.name] = m.have
    end
end

-- The list in the order of the rows: the kinds worked on last first, then the log's order.
function ns.RowOrder(list)
    local out = {}
    for i, m in ipairs(list) do out[i] = { m = m, i = i } end
    table.sort(out, function(a, b)
        local ha, hb = ns.hot[a.m.name] or 0, ns.hot[b.m.name] or 0
        if ha ~= hb then return ha > hb end
        return a.i < b.i
    end)
    for i, e in ipairs(out) do out[i] = e.m end
    return out
end

-- The place of the kind the big button's next press tries first, among n kinds in ns.RowOrder:
-- a smooth weighted round robin where the kind at place r weighs 1/sqrt(r), so the top kinds (the
-- ones fought or killed last) come up more often and every kind still comes up in turn. With 19
-- kinds the first comes about every 7th press, the 19th about every 31st. Never the kind just
-- tried (now): the press after it goes to another kind.
ns.picks = {}
function ns.NextPick(n, now)
    if n < 2 then return 1 end
    local p = ns.picks
    if p.n ~= n then ns.picks = { n = n }; p = ns.picks end
    local best, total
    total = 0
    for r = 1, n do
        local w = 1 / math.sqrt(r)
        p[r] = (p[r] or 0) + w
        total = total + w
        if r ~= now and (not best or p[r] > p[best]) then best = r end
    end
    p[best] = p[best] - total
    return best
end

-- names[first] in front, then the others in their order: the macro's order for one press.
function ns.PressOrder(names, first)
    local out = { names[first] }
    for i, n in ipairs(names) do if i ~= first then out[#out + 1] = n end end
    return out
end

-- A creature's name in the client's language, from its link's tooltip; nil while the client
-- does not have it (asking makes it fetch the creature), false when the client cannot tell.
local known = {}
local function clientName(id)
    if known[id] then return known[id] end
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    if not get then return false end
    local ok, data = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
    local line = ok and type(data) == "table" and type(data.lines) == "table" and data.lines[1]
    local text = type(line) == "table" and line.leftText
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or text == ""
        or text == UNKNOWNOBJECT or text == RETRIEVING_DATA then return nil end
    known[id] = text
    return text
end

-- Whether the client has a creature in its cache: a model drawn from an unknown one stays empty.
-- nil when the client cannot tell.
function ns.CreatureKnown(id)
    if not id then return false end
    local name = clientName(id)
    if name == false then return nil end
    return name ~= nil
end

-- The name /targetexact needs for an npc id: the client's own, else on an English client the
-- data's. nil while it is not known yet.
function ns.CreatureName(id)
    local name = clientName(id)
    if name then return name end
    local loc = GetLocale and GetLocale() or "enUS"
    if loc:sub(1, 2) == "en" and ns.NPC_NAME then return ns.NPC_NAME[id] end
    return nil
end

-- One line for the hub's home page, or nil.
function ns.Summary()
    if not ns.db then return nil end
    if ns.Paused() then return L.PAUSED, ns.OPT_ICON.paused end
    local s = ns.db.session
    if (s.taken or 0) + (s.done or 0) == 0 then return nil end
    return L.FEED:format(s.taken or 0, s.done or 0)
end

-- Every setting back to its default; the ignore lists and the counters stay.
function ns.Reset()
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    ns.db.targetKey = nil -- its default is no key, which the table above cannot hold
    if ns.ApplyTargetKey then ns.ApplyTargetKey() end
    if ns.Refresh then ns.Refresh() end
end

-- Abandons the last quest this module took (undo), from a click.
function ns.Undo()
    local id = ns.last.accepted
    if not id or not C_QuestLog then return false end
    local title = ns.last.acceptedTitle or tostring(id)
    ns.last.accepted, ns.last.acceptedTitle = nil, nil
    -- Handed in or abandoned since: nothing to undo, and the game would take another quest.
    if C_QuestLog.IsOnQuest and not C_QuestLog.IsOnQuest(id) then
        if ns.Refresh then ns.Refresh() end
        return false
    end
    if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(id) end
    if C_QuestLog.SetAbandonQuest then C_QuestLog.SetAbandonQuest() end
    local aimed = C_QuestLog.GetAbandonQuest and C_QuestLog.GetAbandonQuest()
    if aimed and aimed ~= id then
        if ns.Refresh then ns.Refresh() end
        return false
    end
    if C_QuestLog.AbandonQuest then C_QuestLog.AbandonQuest() end
    say(L.UNDONE:format(title))
    if ns.Refresh then ns.Refresh() end
    return true
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliAutoQuestDB) ~= "table" then GulliAutoQuestDB = {} end
        ns.db = GulliAutoQuestDB
        for k, v in pairs(ns.DEFAULTS) do if type(ns.db[k]) ~= type(v) then ns.db[k] = nil end end
        if ns.db.targetKey ~= nil and type(ns.db.targetKey) ~= "string" then ns.db.targetKey = nil end
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        if type(ns.db.ignoreNpc) ~= "table" then ns.db.ignoreNpc = {} end
        if type(ns.db.ignoreQuest) ~= "table" then ns.db.ignoreQuest = {} end
        if type(ns.db.session) ~= "table" then ns.db.session = {} end
        if type(ns.db.mobIds) ~= "table" then ns.db.mobIds = {} end
        -- 1.23.0 picks talk lines by default; older saves had the switch off by default.
        if not ns.db.talkOn then ns.db.gossip, ns.db.talkOn = true, true end
        for _, e in ipairs({ "GOSSIP_SHOW", "GOSSIP_CLOSED", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_ACCEPT_CONFIRM",
                             "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_ACCEPTED", "PLAYER_ENTERING_WORLD",
                             "PLAYER_LOGOUT" }) do
            self:RegisterEvent(e)
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        -- Only leaving the game starts a new session; a /reload or a quick relog keeps it.
        if ns.Skin.NewSession(a1, select(1, ...), ns.db.seen) then ns.db.session = {} end
        ns.WatchStarters()
        return
    end
    if event == "PLAYER_LOGOUT" then
        ns.db.seen = time()
        return
    end
    if ns.paused then return end
    ns.OnEvent(event, a1, ...)
end)

SLASH_GULLIAUTOQUEST1 = "/gaq"
SLASH_GULLIAUTOQUEST2 = "/gulliautoquest"
SlashCmdList.GULLIAUTOQUEST = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "ignore" then
        if ns.IgnoreNpc(ns.last.npc, ns.last.npcName) then say(L.IGNORED:format(ns.last.npcName or "?"))
        else say(L.NO_NPC) end
    elseif msg == "pause" then
        ns.SetPaused(not ns.db.paused)
        say(ns.db.paused and L.PAUSED or L.RUNNING)
    else
        ns.Toggle()
    end
end

function GulliAutoQuest_Toggle() ns.Toggle() end

-- The same switches as in the window, so the Gulli Toolkit hub can show them.
-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    accept = "Interface\\Icons\\INV_Scroll_03",
    turnIn = "Interface\\Icons\\INV_Misc_Bag_10",
    skipTrivial = "Interface\\Icons\\Spell_ChargeNegative",
    paused = "Interface\\Icons\\Spell_Nature_TimeStop",
    shared = "Interface\\Icons\\INV_Letter_15",
    itemQuests = "Interface\\Icons\\INV_Fabric_Wool_01",
    skipElite = "Interface\\Icons\\Ability_Warrior_BattleShout",
    skipDungeon = "Interface\\Icons\\INV_Misc_Key_03",
    skipGroup = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
    minFree = "Interface\\Icons\\INV_Misc_Book_09",
    pickBest = "Interface\\Icons\\INV_Misc_Coin_02",
    gossip = "Interface\\Icons\\INV_Misc_Note_01",
    useItem = "Interface\\Icons\\INV_Misc_Bag_08",
    starter = "Interface\\Icons\\INV_Misc_Note_02",
    chat = "Interface\\Icons\\INV_Letter_02",
    targetKey = "Interface\\Icons\\Ability_Hunter_SniperShot",
}

local function option(key, label, tip)
    return { label = label, tip = tip, icon = ns.OPT_ICON[key], get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on)
                 if not ns.db then return end
                 if key == "paused" then ns.SetPaused(on) else ns.db[key] = on and true or false end
             end }
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliAutoQuestDB", keys = ns.DEFAULTS, also = { "ignoreNpc", "ignoreQuest", "targetKey" } } } end,
        pause = function(on)
            ns.paused = on
            ns.ForgetBags()
            if not on and ns.watching then ns.LookForStarters() end
            if ns.ApplyTargetKey then ns.ApplyTargetKey() end
        end,
        move = function(on) if ns.MoveTarget then ns.MoveTarget(on) end end,
        frames = { { key = "target", label = ns.L.TARGET_BTN, icon = ns.OPT_ICON.targetKey,
                     get = function() return ns.db and ns.db.targetButton and true or false end,
                     set = function(on) if ns.SetTargetButton then ns.SetTargetButton(on) end end,
                     frame = function() return ns.TargetFrame and ns.TargetFrame() end } },
        key = "AutoQuest",
        icon = "Interface\\AddOns\\Gulli-AutoQuest\\icon",
        slash = "/gaq",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = {
            option("paused", ns.L.OPT_PAUSED, ns.L.OPT_PAUSED_D),
            option("accept", ns.L.OPT_ACCEPT, ns.L.NOTE),
            option("turnIn", ns.L.OPT_TURNIN, ns.L.NOTE),
            option("skipTrivial", ns.L.OPT_TRIVIAL),
        },
        -- Rows on the hub's Tweaks page.
        tweaks = {
            { key = "gossip", group = "quests", label = ns.L.TWK_GOSSIP, desc = ns.L.TWK_GOSSIP_D,
              icon = "Interface\\Icons\\INV_Letter_02",
              get = function() return ns.db ~= nil and ns.db.gossip == true end,
              set = function(on) if ns.db then ns.db.gossip = on and true or false end end },
            { key = "quests", group = "quests", label = ns.L.TWK_QUESTS, desc = ns.L.TWK_QUESTS_D, tip = ns.L.NOTE,
              icon = "Interface\\Icons\\INV_Misc_Book_07", shift = true,
              get = function() return ns.db ~= nil and ns.db.accept == true and ns.db.turnIn == true end,
              set = function(on)
                  if not ns.db then return end
                  ns.db.accept, ns.db.turnIn = on and true or false, on and true or false
              end },
        },
        summary = function() return ns.Summary() end,
        reset = function() ns.Reset() end,
    })
end
