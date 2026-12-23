-- Groups and strangers: invites a player who whispers the key word, accepts invites from
-- friends and the guild, and can turn away invites, duels, guild invites, trades and charters
-- from strangers, accept summons and resurrections, and hide spam whispers. Every rule has its
-- own switch. What it did goes into a Recent log.

local ADDON, ns = ...
local L = ns.L

local secret = ns.Game.Secret
local function say(msg) print("|cff9ad0ffGulli Social|r: " .. msg) end
-- Names come whole ("Bullet Rainy"), so they are compared through the game layer: a list entry with
-- the first name alone means anybody with that name, two surnames must be the same.
local sameName, fullName, lower = ns.Game.SameName, ns.Game.FullName, ns.Game.Lower
local plain = ns.Game.Plain
local function noRealm(name) return (name:gsub("%-.*$", "")) end
local function hide(which) if StaticPopup_Hide then StaticPopup_Hide(which) end end

-- Takes the game's invite window away after AcceptGroup: hidden without this mark it declines the
-- invite it just took.
local function hideAccepted()
    local _, popup
    if StaticPopup_FindVisible then popup = StaticPopup_FindVisible("PARTY_INVITE")
    elseif StaticPopup_Visible then _, popup = StaticPopup_Visible("PARTY_INVITE") end
    if popup then popup.inviteAccepted = 1 end
    hide("PARTY_INVITE")
end
local inCombat = ns.Game.InCombat
local function notify(msg)
    if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("Social", msg) end
end

-- Whether a name is on a comma list (always allow, always turn away).
function ns.Listed(key, name)
    for w in (ns.db[key] or ""):gmatch("[^,]+") do
        if sameName(strtrim(w), name) then return true end
    end
    return false
end

-- Adds a name to the allow or deny list (and takes it off the other one).
function ns.AddTo(key, name)
    local other = key == "allow" and "deny" or "allow"
    local function without(text, n, any)
        local keep = {}
        for w in (text or ""):gmatch("[^,]+") do
            w = strtrim(w)
            local same = lower(noRealm(w)) == lower(noRealm(n)) or any and sameName(w, n)
            if w ~= "" and not same then keep[#keep + 1] = w end
        end
        return keep
    end
    local list = without(ns.db[key], name)
    list[#list + 1] = noRealm(name)
    ns.db[key] = table.concat(list, ", ")
    ns.db[other] = table.concat(without(ns.db[other], name, true), ", ")
    if ns.Refresh then ns.Refresh() end
end

local function bnetFriend(name)
    local B = C_BattleNet
    if not (B and B.GetFriendNumGameAccounts and B.GetFriendGameAccountInfo) then return false end
    local n = (BNGetNumFriends and BNGetNumFriends()) or 0
    for i = 1, n do
        for j = 1, (B.GetFriendNumGameAccounts(i) or 0) do
            local g = B.GetFriendGameAccountInfo(i, j)
            if g and sameName(g.characterName, name) then return true end
        end
    end
    return false
end

-- Friends, Battle.net friends (a switch), guild members and the allow list, by name without
-- the realm. A name on the deny list is never known.
function ns.Known(name)
    if not name or secret(name) then return false end
    if ns.Listed("deny", name) then return false end
    if ns.Listed("allow", name) then return true end
    local F = C_FriendList
    for i = 1, (F and F.GetNumFriends and F.GetNumFriends() or 0) do
        local info = F.GetFriendInfoByIndex(i)
        if info and sameName(info.name, name) then return true end
    end
    if ns.db.bnet and bnetFriend(name) then return true end
    if IsInGuild and IsInGuild() and GetGuildRosterInfo then
        for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
            if sameName((GetGuildRosterInfo(i)), name) then return true end
        end
    end
    return false
end

---- The Recent log and today's count -------------------------------------------------------

ns.LOG_MAX = 20

function ns.Log(what, who)
    table.insert(ns.db.log, 1, { t = time(), what = what, who = who })
    while #ns.db.log > ns.LOG_MAX do table.remove(ns.db.log) end
    if ns.Refresh then ns.Refresh() end
end

local function today() return date and date("%Y%m%d") or "0" end

-- Counts what was turned away today: duels, invites, guild, trade, charters, spam.
function ns.Count(kind)
    local s = ns.db.stats
    if s.day ~= today() then wipe(s); s.day = today() end
    s[kind] = (s[kind] or 0) + 1
end

function ns.Today()
    local s = ns.db.stats
    if s.day ~= today() then return 0, {} end
    local n = 0
    for k, v in pairs(s) do if k ~= "day" then n = n + v end end
    return n, s
end

-- Turned something away: chat, the log, today's count and the hub's Recent feed.
local function away(kind, text, who)
    say(text)
    ns.Log(kind, who)
    ns.Count(kind)
    notify(text)
end

---- Invites ------------------------------------------------------------------------------------

-- Whether a whisper asks for an invite: the whole message is a key word, or (START) it begins
-- with one.
function ns.IsAsk(msg)
    if not msg or secret(msg) then return false end
    msg = lower(strtrim(msg))
    for word in (ns.db.words or ""):gmatch("[^,]+") do
        word = lower(strtrim(word))
        if word ~= "" then
            if msg == word then return true end
            if ns.db.match == "START" and msg:sub(1, #word + 1) == word .. " " then return true end
        end
    end
    return false
end

-- Whether the player can invite now: "ok", "full" (a full party and no raid switch),
-- "lead" (someone else leads) or "raid" (a full party that turns into a raid first).
function ns.InviteState()
    if IsInRaid and IsInRaid() then
        if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then
            return (GetNumGroupMembers() or 0) < 40 and "ok" or "full"
        end
        return "lead"
    end
    if IsInGroup and IsInGroup() then
        if not UnitIsGroupLeader("player") then return "lead" end
        if (GetNumGroupMembers() or 0) < 5 then return "ok" end
        return ns.db.toRaid and "raid" or "full"
    end
    return "ok"
end

local function reply(who, text)
    if ns.db.reply then ns.Game.Chat(text, "WHISPER", who) end
end

function ns.OnWhisper(msg, sender)
    if not ns.db.invite or secret(sender) or not ns.IsAsk(msg) then return nil end
    if ns.Listed("deny", sender) then return nil end
    if ns.db.inviteKnown and not ns.Known(sender) then
        reply(sender, L.REPLY_KNOWN)
        return nil
    end
    local state = ns.InviteState()
    if state == "full" or state == "lead" then
        say(L.CANT_INVITE:format(sender))
        reply(sender, state == "full" and L.REPLY_FULL or L.REPLY_LEAD)
        return nil
    end
    if state == "raid" then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then convert() end
        say(L.TO_RAID)
    end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    invite(sender)
    say(L.INVITED:format(sender))
    ns.Log("invited", sender)
    return true
end

function ns.OnInvite(name)
    if not plain(name) then return nil end -- nobody to judge: the player answers
    if ns.Listed("deny", name) then
        DeclineGroup()
        hide("PARTY_INVITE")
        away("invite", L.BLOCKED:format(name), name)
        return "decline"
    end
    if ns.Known(name) then
        if ns.db.acceptKnown then
            AcceptGroup()
            hideAccepted()
            say(L.ACCEPTED:format(name))
            ns.Log("joined", name)
            return "accept"
        end
        return nil
    end
    if ns.db.blockStrangers then
        DeclineGroup()
        hide("PARTY_INVITE")
        away("invite", L.BLOCKED:format(name), name)
        return "decline"
    end
end

---- Busy auto-reply -------------------------------------------------------------------------------

-- In a fight or away (or always, with busyAlways), a whisper gets the busy text once per player
-- every busyMinutes. The player's own text wins over the default one.
ns.busySent = {}
function ns.BusyText()
    local t = strtrim(ns.db.busyText or "")
    return t ~= "" and t or L.BUSY_TEXT
end

function ns.AutoBusy(sender, now)
    if not ns.db.busy or not sender or secret(sender) then return false end
    local busy = inCombat() or (UnitIsAFK and UnitIsAFK("player")) or ns.db.busyAlways
    if not busy then return false end
    now = now or time()
    local last = ns.busySent[sender]
    if last and now - last < (ns.db.busyMinutes or 5) * 60 then return false end
    -- In the game's chat lockdown (a fight in a dungeon) no reply can go out.
    if not ns.Game.Chat(ns.BusyText(), "WHISPER", sender) then return false end
    ns.busySent[sender] = now
    ns.Log("busy", sender)
    return true
end

---- Duels, guilds, trades, charters ---------------------------------------------------------

function ns.OnDuel(name)
    if not ns.db.noDuels then return nil end
    name = plain(name)
    if ns.db.duelKnown and (not name or ns.Known(name)) then return nil end
    CancelDuel()
    hide("DUEL_REQUESTED")
    away("duel", L.NO_DUEL:format(name or "?"), name)
    return true
end

function ns.OnGuild(name)
    if not ns.db.noGuildInvites then return nil end
    name = plain(name)
    DeclineGuild()
    hide("GUILD_INVITE")
    -- WoW Forever shows a frame of its own in place of that window
    if GuildInviteFrame and GuildInviteFrame.IsShown and GuildInviteFrame:IsShown() then GuildInviteFrame:Hide() end
    away("guild", L.NO_GUILD:format(name or "?"), name)
    return true
end

-- A trade window opened by a stranger closes at once.
function ns.OnTrade()
    if not ns.db.noTrade then return nil end
    local name = fullName("NPC")
    if not name or ns.Known(name) then return nil end
    CancelTrade()
    away("trade", L.NO_TRADE:format(name), name)
    return true
end

-- A guild charter or arena petition from a stranger closes at once.
function ns.OnPetition()
    if not ns.db.noPetition or not GetPetitionInfo then return nil end
    local _, _, _, _, originator, mine = GetPetitionInfo()
    if not plain(originator) or plain(mine) == true or sameName(originator, fullName("player"))
        or ns.Known(originator) then
        return nil
    end
    ClosePetition()
    away("petition", L.NO_PETITION:format(originator), originator)
    return true
end

---- Summons and resurrections ----------------------------------------------------------------

function ns.OnSummon()
    if not ns.db.summon or inCombat() then return nil end
    local S = C_SummonInfo
    local who = plain(S and S.GetSummonConfirmSummoner and S.GetSummonConfirmSummoner())
    if S and S.ConfirmSummon then S.ConfirmSummon() elseif ConfirmSummon then ConfirmSummon() end
    hide("CONFIRM_SUMMON")
    say(L.SUMMONED:format(who or "?"))
    ns.Log("summon", who)
    return true
end

function ns.OnResurrect(name)
    if not ns.db.res or inCombat() then return nil end
    name = plain(name)
    AcceptResurrect()
    hide("RESURRECT"); hide("RESURRECT_NO_SICKNESS"); hide("RESURRECT_NO_TIMER")
    say(L.RESSED:format(name or "?"))
    ns.Log("res", name)
    return true
end

---- Battle.net requests, join requests, shared quests --------------------------------------

-- On WoW Forever the game's Add Friend sends a character's friend request as a Battle.net
-- invite at the "title" level: that one is a friend request in the game and stays.
function ns.DeclineBnet()
    if not ns.db.noBnet or not BNDeclineFriendInvite or not (C_BattleNet and C_BattleNet.GetFriendInviteInfo) then
        return 0
    end
    local title = Enum and Enum.BattleNetFriendLevel and Enum.BattleNetFriendLevel.Title
    local n = 0
    for i = (BNGetNumFriendInvites and BNGetNumFriendInvites() or 0), 1, -1 do
        local inv = C_BattleNet.GetFriendInviteInfo(i)
        if inv and inv.inviteID and not (title and inv.friendLevel == title) then
            local who = inv.accountName
            if secret(who) then who = nil end
            BNDeclineFriendInvite(inv.inviteID)
            away("bnet", L.NO_BNET:format(who or "?"), who)
            n = n + 1
        end
    end
    return n
end

-- A request to join the group (or a member's suggestion to invite someone) from a stranger.
-- A request stays first until the game took the answer, so each one is answered once.
function ns.CheckJoin()
    if not ns.db.noJoin or not GetNextPendingInviteConfirmation or not RespondToInviteConfirmation then return nil end
    local invite = GetNextPendingInviteConfirmation()
    if not invite or secret(invite) or invite == ns.answered then return nil end
    local name
    if GetInviteConfirmationInfo then name = select(2, GetInviteConfirmationInfo(invite)) end
    if not plain(name) or ns.Known(name) then return nil end -- no name to judge: the player answers
    ns.answered = invite
    RespondToInviteConfirmation(invite, false)
    hide("GROUP_INVITE_CONFIRMATION")
    away("join", L.NO_JOIN:format(name), name)
    -- The next request shows once this popup is gone.
    if C_Timer then C_Timer.After(0, function() if not ns.paused then ns.CheckJoin() end end) end
    return true
end

-- Whether a quest this player shares is turned away: Auto Quest asks it too, so it never takes
-- one that this module declines.
function ns.DeclinesShare(name)
    if not ns.db or ns.paused or not ns.db.noShared then return false end
    if not name or secret(name) then return false end
    return not ns.Known(name)
end

-- The quest window opened by a player (a share) rather than by an NPC.
local function sharer()
    local ok, isPlayer = pcall(UnitIsPlayer, "questnpc")
    if not ok or secret(isPlayer) or not isPlayer then return nil end
    return fullName("questnpc")
end
ns.Sharer = sharer

function ns.OnQuestDetail()
    local name = sharer()
    if not name or not ns.DeclinesShare(name) then return nil end
    DeclineQuest()
    away("shared", L.NO_SHARED:format(name), name)
    return true
end

-- An escort or event quest a member started asks to join it.
function ns.OnQuestConfirm(name)
    if not ns.DeclinesShare(name) then return nil end
    hide("QUEST_ACCEPT")
    away("shared", L.NO_SHARED:format(name), name)
    return true
end

---- Battlegrounds ------------------------------------------------------------------------------

local function inBattleground()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    return kind == "pvp"
end

local function canSelfRes()
    local D = C_DeathInfo
    local opts = D and D.GetSelfResurrectOptions and D.GetSelfResurrectOptions()
    return type(opts) == "table" and #opts > 0
end

-- Right after a death in a battleground the spirit goes, unless Shift is held, a soulstone or the
-- like can bring the player back, or someone offers a resurrection.
ns.RELEASE_DELAY = 0.5
function ns.OnDead()
    if not ns.db.bgRelease or not inBattleground() then return nil end
    if IsShiftKeyDown and IsShiftKeyDown() then return nil end
    local death = (ns.death or 0) + 1
    ns.death = death
    local function release()
        if ns.paused or death ~= ns.death or not ns.db.bgRelease or not inBattleground() then return end
        if not UnitIsDead("player") or UnitIsGhost("player") or canSelfRes() then return end
        if HasResurrectRequest and HasResurrectRequest() then return end
        if IsShiftKeyDown and IsShiftKeyDown() then return end
        RepopMe()
        ns.Log("release")
    end
    if C_Timer then C_Timer.After(ns.RELEASE_DELAY, release) else release() end
    return true
end

-- The spirit healer's wave in a battleground, taken once per death.
function ns.OnSpiritHealer()
    if not ns.db.bgSpirit or not inBattleground() or not AcceptAreaSpiritHeal then return nil end
    local death = ns.death or 0
    if ns.healed == death then return nil end
    ns.healed = death
    AcceptAreaSpiritHeal()
    ns.Log("spirit")
    return true
end

---- Spam whispers ------------------------------------------------------------------------------

-- Words of gold sellers and scams; a whisper from a stranger with one of them is hidden.
ns.SPAM = { "www", "http", ".com", ".net", "%d+%s*g%s*=", "gold", "cheap", "discount", "boost", "powerlevel",
            "золото", "дешево", "дёшево", "金币" }

function ns.IsSpam(msg, sender)
    if not ns.db.spam or secret(msg) or secret(sender) or type(msg) ~= "string" then return false end
    if ns.Known(sender) then return false end
    local low = lower(msg)
    for _, p in ipairs(ns.SPAM) do
        if low:find(p, 1, not p:find("%%")) then return true end
    end
    return false
end

local function spamFilter(_, _, msg, sender)
    if ns.db and not ns.paused and ns.IsSpam(msg, sender) then
        if ns.lastSpam ~= sender then
            ns.lastSpam = sender
            ns.Log("spam", sender)
            ns.Count("spam")
        end
        return true
    end
    return false
end

---- Setup ------------------------------------------------------------------------------------

ns.DEFAULTS = { invite = true, words = "inv, invite, 123", match = "WHOLE", inviteKnown = false, acceptKnown = true,
                bnet = true, reply = true, toRaid = false, blockStrangers = false, noDuels = false,
                duelKnown = true, noGuildInvites = false, noTrade = false, noPetition = false, summon = false,
                res = false, spam = false, noBnet = false, noJoin = false, noShared = false,
                bgRelease = false, bgSpirit = false, allow = "", deny = "", busy = false, busyAlways = false,
                busyMinutes = 5, busyText = "" }

function ns.Defaults()
    ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
    if type(ns.db.log) ~= "table" then ns.db.log = {} end
    if type(ns.db.stats) ~= "table" then ns.db.stats = {} end
    for i = #ns.db.log, 1, -1 do
        local e = ns.db.log[i]
        if type(e) ~= "table" or type(e.t) ~= "number" or type(e.what) ~= "string"
            or (e.who ~= nil and type(e.who) ~= "string") then
            table.remove(ns.db.log, i)
        end
    end
    for k, v in pairs(ns.db.stats) do
        if k ~= "day" and type(v) ~= "number" then ns.db.stats[k] = nil end
    end
end

function ns.ResetSettings()
    for k in pairs(ns.DEFAULTS) do ns.db[k] = nil end
    ns.Defaults()
    if ns.Refresh then ns.Refresh() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliSocialDB) ~= "table" then GulliSocialDB = {} end
        ns.db = GulliSocialDB
        ns.Defaults()
        for _, e in ipairs({ "CHAT_MSG_WHISPER", "PARTY_INVITE_REQUEST", "DUEL_REQUESTED", "GUILD_INVITE_REQUEST",
                             "TRADE_SHOW", "PETITION_SHOW", "CONFIRM_SUMMON", "RESURRECT_REQUEST",
                             "BN_FRIEND_INVITE_ADDED", "BN_FRIEND_INVITE_LIST_INITIALIZED", "GROUP_INVITE_CONFIRMATION",
                             "QUEST_DETAIL", "QUEST_ACCEPT_CONFIRM", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
                             "AREA_SPIRIT_HEALER_IN_RANGE", "PLAYER_ENTERING_WORLD" }) do
            self:RegisterEvent(e)
        end
        -- the old global is only a fallback a client may leave out (WoW Forever does)
        local filter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
        if filter then filter("CHAT_MSG_WHISPER", spamFilter) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        -- without the roster a guild member counts as a stranger until the guild window was open
        local ask = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
        if ask and IsInGuild and IsInGuild() then ask() end
        return
    end
    if ns.paused then return end
    if event == "CHAT_MSG_WHISPER" then
        if not ns.OnWhisper(a1, a2) and not ns.IsSpam(a1, a2) then ns.AutoBusy(a2) end
    elseif event == "PARTY_INVITE_REQUEST" then
        ns.OnInvite(a1)
    elseif event == "DUEL_REQUESTED" then
        ns.OnDuel(a1)
    elseif event == "GUILD_INVITE_REQUEST" then
        ns.OnGuild(a1)
    elseif event == "TRADE_SHOW" then
        ns.OnTrade()
    elseif event == "PETITION_SHOW" then
        ns.OnPetition()
    elseif event == "CONFIRM_SUMMON" then
        ns.OnSummon()
    elseif event == "RESURRECT_REQUEST" then
        ns.OnResurrect(a1)
    elseif event == "BN_FRIEND_INVITE_ADDED" or event == "BN_FRIEND_INVITE_LIST_INITIALIZED" then
        ns.DeclineBnet()
    elseif event == "GROUP_INVITE_CONFIRMATION" then
        ns.CheckJoin()
    elseif event == "QUEST_DETAIL" then
        ns.OnQuestDetail()
    elseif event == "QUEST_ACCEPT_CONFIRM" then
        ns.OnQuestConfirm(a1)
    elseif event == "PLAYER_DEAD" then
        ns.OnDead()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        ns.death = (ns.death or 0) + 1
    elseif event == "AREA_SPIRIT_HEALER_IN_RANGE" then
        ns.OnSpiritHealer()
    end
end)

SLASH_GULLISOCIAL1 = "/gso"
SLASH_GULLISOCIAL2 = "/gullisocial"
SlashCmdList.GULLISOCIAL = function() ns.Toggle() end

function GulliSocial_Toggle() ns.Toggle() end

-- For other Gulli addons (Auto Quest asks before it takes a shared quest).
GulliSocial = { DeclinesShare = function(name) return ns.DeclinesShare(name) end }

-- The same switches as in the window, so the Gulli Toolkit hub can show them.
-- The game icon of each switch, in the window and in the hub.
ns.OPT_ICON = {
    invite = "Interface\\Icons\\INV_Letter_02",
    inviteKnown = "Interface\\Icons\\Spell_Holy_SealOfSalvation",
    acceptKnown = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
    blockStrangers = "Interface\\Icons\\Ability_Warrior_ShieldWall",
    noDuels = "Interface\\Icons\\Ability_DualWield",
    noGuildInvites = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    bnet = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    reply = "Interface\\Icons\\INV_Letter_15",
    toRaid = "Interface\\Icons\\INV_Misc_GroupLooking",
    noTrade = "Interface\\Icons\\INV_Misc_Coin_01",
    noPetition = "Interface\\Icons\\INV_Misc_Note_06",
    summon = "Interface\\Icons\\Spell_Shadow_Twilight",
    res = "Interface\\Icons\\Spell_Holy_Resurrection",
    spam = "Interface\\Icons\\Spell_Holy_Silence",
    duelKnown = "Interface\\Icons\\Ability_Warrior_Challange",
    busy = "Interface\\Icons\\INV_Letter_15",
    busyAlways = "Interface\\Icons\\INV_Letter_02",
    noBnet = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    noJoin = "Interface\\Icons\\Spell_Holy_SealOfProtection",
    noShared = "Interface\\Icons\\INV_Scroll_03",
    bgRelease = "Interface\\Icons\\Spell_Holy_SenseUndead",
    bgSpirit = "Interface\\Icons\\Spell_Holy_Resurrection",
}

local function option(key, label, tip)
    return { label = label, icon = ns.OPT_ICON[key], tip = tip,
             get = function() return ns.db ~= nil and ns.db[key] == true end,
             set = function(on) if ns.db then ns.db[key] = on and true or false end end }
end

-- A row the hub's Tweaks page shows: the same saved key as the window.
local function tweak(key, group, label, desc, shift)
    local o = option(key, label, desc)
    o.key, o.group, o.desc, o.tip, o.shift = key, group, desc, nil, shift
    return o
end

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliSocialDB", keys = ns.DEFAULTS } } end,
        pause = function(on) ns.paused = on end,
        key = "Social",
        icon = "Interface\\AddOns\\Gulli-Social\\icon",
        slash = "/gso",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        options = {
            option("invite", L.OPT_INVITE, L.TIP_INVITE),
            option("acceptKnown", L.OPT_ACCEPT_KNOWN, L.TIP_ACCEPT),
            option("blockStrangers", L.OPT_BLOCK, L.TIP_BLOCK),
            option("noDuels", L.OPT_DUELS),
            option("busy", L.OPT_BUSY, L.OPT_BUSY_D),
            option("spam", L.OPT_SPAM, L.TIP_SPAM),
        },
        tweaks = {
            tweak("blockStrangers", "requests", L.OPT_BLOCK, L.TIP_BLOCK),
            tweak("noTrade", "requests", L.OPT_TRADE),
            tweak("noDuels", "requests", L.OPT_DUELS),
            tweak("noGuildInvites", "requests", L.OPT_GUILD),
            tweak("noPetition", "requests", L.OPT_PETITION),
            tweak("noBnet", "requests", L.OPT_NO_BNET),
            tweak("noJoin", "requests", L.OPT_NO_JOIN, L.OPT_NO_JOIN_D),
            tweak("noShared", "requests", L.OPT_NO_SHARED),
            tweak("acceptKnown", "requests", L.OPT_ACCEPT_KNOWN, L.TIP_ACCEPT),
            tweak("summon", "requests", L.OPT_SUMMON),
            tweak("res", "requests", L.OPT_RES),
            tweak("spam", "people", L.OPT_SPAM, L.TIP_SPAM),
            tweak("bgRelease", "combat", L.OPT_BG_RELEASE, L.OPT_BG_RELEASE_D, true),
            tweak("bgSpirit", "combat", L.OPT_BG_SPIRIT),
        },
        -- The hub's home page: what was turned away today.
        summary = function()
            if not ns.db then return nil end
            local n = ns.Today()
            if n == 0 then return nil end
            return L.SUM_TODAY:format(n), "Interface\\Icons\\Ability_Warrior_ShieldWall"
        end,
        reset = function() ns.ResetSettings() end,
    })
end
