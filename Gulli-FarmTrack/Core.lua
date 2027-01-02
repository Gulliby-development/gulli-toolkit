-- What the player farms this session: up to three targets (an item or gold), each with an
-- optional goal, and everything that came into the bags. A gain is a bag count that went up
-- (or money that came in) away from a vendor, the mailbox, the bank, the auction house and a
-- trade. The session lives in GulliFarmTrackCharDB, so a /reload keeps it; a new login starts
-- a new one. The targets stay until the player changes them.

local ADDON, ns = ...
local L = ns.L

ns.MAX_TARGETS = 3
ns.IDLE = 600 -- a gap without gains longer than this counts only this much as play
local MIN_SPAN = 60 -- the rate looks at a minute at least
local QUIET = 1 -- seconds after a vendor or the mailbox closes in which bag changes do not count
ns.GOLD_ICON = "Interface\\Icons\\INV_Misc_Coin_01"

-- The kinds of target. A new kind gets a key here (its name, icon and what the session holds
-- of it), texts in every language and a test.
ns.KINDS = {
    item = {
        key = function(t) return "item:" .. t.id end,
        gained = function(s, t) return s.items[t.id] or 0 end,
        name = function(t) return ns.ItemName(t.id) end,
        icon = function(t) return ns.ItemIcon(t.id) end,
    },
    gold = {
        key = function() return "gold" end,
        gained = function(s) return s.money end,
        name = function() return L.GOLD end,
        icon = function() return ns.GOLD_ICON end,
    },
}

-- Game API wrappers -----------------------------------------------------------------------------

local CI = C_Item or {}

function ns.ItemName(id)
    local n = CI.GetItemNameByID and CI.GetItemNameByID(id)
    if not n and GetItemInfo then n = GetItemInfo(id) end
    if not n and CI.RequestLoadItemDataByID then CI.RequestLoadItemDataByID(id) end
    return n or ("#" .. tostring(id))
end

function ns.ItemIcon(id)
    return (CI.GetItemIconByID and CI.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
        or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local money = ns.Game.PlayerMoney
local function now() return GetTime and GetTime() or time() end

-- Item id -> count over the backpack, the bags and the reagent bag: the skin's one reading of
-- the bags, shared with every Gulli addon. Never change it.
function ns.CountBags()
    return ns.Skin.Bags().count
end

-- An item from what the player typed: a link, an item id, or the name of an item in the bags,
-- in this session's loot or known to the client.
function ns.ParseItem(text)
    text = strtrim(text or "")
    if text == "" then return end
    local id = tonumber(text:match("item:(%d+)") or text:match("^#?(%d+)$"))
    if id then return id end
    local fold = ns.Game.Fold -- Cyrillic too
    local want = fold(text)
    local seen = {}
    for i in pairs(ns.CountBags()) do seen[i] = true end
    for i in pairs(ns.s and ns.s.items or {}) do seen[i] = true end
    for i in pairs(seen) do
        local n = CI.GetItemNameByID and CI.GetItemNameByID(i)
        if n and fold(n) == want then return i end
    end
    local info = CI.GetItemInfo or GetItemInfo
    local link = info and select(2, info(text))
    return link and tonumber(link:match("item:(%d+)"))
end

-- The session -----------------------------------------------------------------------------------

local function newSession(t)
    return { t = t, active = 0, lastActive = t, items = {}, made = {}, used = {}, money = 0, reached = {} }
end

-- byHand: the player asked for it (New on the panel, the window or /gft reset), so the panel
-- stays on the screen with its zeros instead of going until the first loot.
function ns.Start(t, byHand)
    t = t or time()
    -- what the session before farmed joins the numbers by place first
    if ns.s and ns.CommitSession then ns.CommitSession(t) end
    ns.s = newSession(t)
    if byHand then ns.s.byHand = true end
    if ns.cdb then ns.cdb.s = ns.s end
    ns.Mark()
    if ns.Dirty then ns.Dirty() end
    if ns.CheckZone then ns.CheckZone(t); ns.CheckIdle(t) end
end

-- After a /reload the saved session goes on.
function ns.Resume(t)
    local s = ns.cdb and ns.cdb.s
    if type(s) == "table" and s.t then
        s.items, s.reached, s.made, s.used = s.items or {}, s.reached or {}, s.made or {}, s.used or {}
        s.money, s.active, s.lastActive = s.money or 0, s.active or 0, s.lastActive or s.t
        ns.s = s
        ns.Mark()
    else
        ns.Start(t)
    end
end

local function step(t, last) return math.min(math.max(0, t - (last or t)), ns.IDLE) end

-- Seconds of farming in this session, a break counting only ns.IDLE.
function ns.Active(t)
    t = t or time()
    if ns.s.paused then return ns.s.active end -- the clock waits (Farm.lua)
    return ns.s.active + step(t, ns.s.lastActive)
end

local function played(t)
    local s = ns.s
    if not s.paused then
        local d = step(t, s.lastActive)
        s.active = s.active + d
        if d > 0 and ns.OnPlayed then ns.OnPlayed(s, d) end
    end
    s.lastActive = t
end

-- The clock up to now, for the rules that cut it (a pause, another place).
function ns.Touch(t) played(t or time()) end

-- Vendors, the mailbox, the bank, the auction house and a trade move things without farming.
-- A flag is set by the window's show event and cleared by its close event; since a close event can
-- go missing (another addon's frame, a walk away, a loading screen), a flag also ends as soon as the
-- game says that interaction is over, so the counter never stays deaf.
ns.busy = {}
local INTERACTION = { merchant = "Merchant", mail = "MailInfo", bank = "Banker", auction = "Auctioneer",
                      trade = "TradePartner" }
local FRAMES = { merchant = { "MerchantFrame" }, mail = { "MailFrame" }, bank = { "BankFrame" },
                 auction = { "AuctionHouseFrame", "AuctionFrame" }, trade = { "TradeFrame" } }

-- true or false when the game can tell whether the player still uses that window, else nil.
function ns.StillOpen(what)
    local PIM, E = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
    local kind = E and E[INTERACTION[what] or ""]
    if PIM and PIM.IsInteractingWithNpcOfType and kind then
        local ok, on = pcall(PIM.IsInteractingWithNpcOfType, kind)
        if ok and on then return true end
    end
    for _, name in ipairs(FRAMES[what] or {}) do
        local fr = _G[name]
        if type(fr) == "table" and fr.IsShown then return fr:IsShown() and true or false end
    end
    if PIM and PIM.IsInteractingWithNpcOfType and kind then return false end
    return nil
end

-- The mailbox and the auction house count only with the mail switch: what comes from there
-- (auction buys, sold or expired auctions, letters) was not farmed.
local MAIL_KINDS = { mail = true, auction = true }
local MAIL_WAIT = 3 -- seconds after a take from a letter in which bag and money changes are the letter's

function ns.Blocks(what)
    return not (MAIL_KINDS[what] and ns.db and ns.db.mail)
end

-- A take from a letter, through any mail window (the game's, Gulli Mail or another addon's).
function ns.MailTake()
    ns.mailAt = now()
end

local function fromMail()
    return ns.mailAt ~= nil and not (ns.db and ns.db.mail) and now() < ns.mailAt + MAIL_WAIT
end

function ns.Busy()
    local any = false
    for what in pairs(ns.busy) do
        -- ns.last followed the bags all along, so only the flag goes.
        if ns.StillOpen(what) == false then
            if what == "auction" then ns.SettleVisit() end
            ns.busy[what] = nil
        elseif ns.Blocks(what) then any = true end
    end
    return any or fromMail()
end

-- An auction visit's buys become lots: what they cost, shared by the items' worth. Without the
-- mail switch they were not farmed, so a craft that uses them takes off what they cost.
function ns.SettleVisit()
    local v = ns.visit
    ns.visit = nil
    if not v or v.paid <= 0 or not ns.Blocks("auction") then return end
    local weights, sum = {}, 0
    for id, n in pairs(v.got) do
        local w = n * math.max(ns.ItemValue(id) or 0, 1)
        weights[id], sum = w, sum + w
    end
    if sum <= 0 then return end
    ns.s.lots = ns.s.lots or {}
    for id, n in pairs(v.got) do
        local l = ns.s.lots[id] or { n = 0, copper = 0 }
        l.n, l.copper = l.n + n, l.copper + v.paid * weights[id] / sum
        ns.s.lots[id] = l
    end
end

function ns.SetBusy(what, on)
    if what == "auction" then
        if on and not ns.busy.auction then ns.visit = { got = {}, paid = 0 }
        elseif not on then ns.SettleVisit() end
    end
    ns.busy[what] = on and true or nil
    if what == "bank" then ns.AtBank(on) end
    if not on then
        if ns.Blocks(what) then ns.quietUntil, ns.quietWhat = now() + QUIET, what end
        ns.Mark()
    end
end

local secret = ns.Game.Secret

-- The bank's containers: the character's bank tabs (or the old bank and its bag slots), the
-- reagent bank and the account bank tabs, whatever this client has.
local BANK_TABS = 9 -- the most tabs a bank has (WoW Forever); a client with fewer has no more names

local function bankBags()
    local out, B = ns.Game.BankBags(), Enum and Enum.BagIndex
    if B and B.Reagentbank then out[#out + 1] = B.Reagentbank end
    if B and B.AccountBankTab_1 then
        for i = 1, BANK_TABS do out[#out + 1] = B["AccountBankTab_" .. i] end
    end
    return out
end

-- What the bank holds, item id -> count; nil while the game gives no bank slots (it is closed).
function ns.ReadBank()
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return nil end
    local out, slots, seen = {}, 0, {}
    for _, bag in ipairs(bankBags()) do
        if bag and not seen[bag] then
            seen[bag] = true
            local ok, n = pcall(C.GetContainerNumSlots, bag)
            n = ok and tonumber(n) or 0
            slots = slots + n
            for slot = 1, n do
                local ok2, info = pcall(C.GetContainerItemInfo, bag, slot)
                local id = ok2 and type(info) == "table" and info.itemID
                if id and not secret(id) then out[id] = (out[id] or 0) + (info.stackCount or 1) end
            end
        end
    end
    if slots == 0 then return nil end
    return out
end

-- From BANKFRAME_OPENED until the bank closes (or a loot or a loading screen proves it is over),
-- every bag change is set beside the bank: what came into the bags as it left the bank was taken
-- out of the bank, never farmed, whatever the game says about the bank window (a bank addon hides
-- the game's frame, and the interaction manager does not always know).
function ns.AtBank(on)
    ns.bankWas = on and ns.ReadBank() or nil
end

-- How much of a gain of d of an item left the bank in the same change (and is no gain).
local function fromBank(id, d, bank)
    local was = ns.bankWas
    if not (was and bank) then return 0 end
    local gone = (was[id] or 0) - (bank[id] or 0)
    return gone > 0 and math.min(gone, d) or 0
end

-- How much of a loss of d of an item went into the bank in the same change (and is not used up).
local function toBank(id, d, bank)
    local was = ns.bankWas
    if not (was and bank) then return 0 end
    local put = (bank[id] or 0) - (was[id] or 0)
    return put > 0 and math.min(put, d) or 0
end

-- The worn gear: slots 1 to 19 and the bags in their slots (the ammunition stays in the bags).
local WORN_SLOTS, THROWN = 19, 18
local WORN_WAIT = 3 -- seconds after a piece came off in which it may reach the bags

-- What is worn, slot -> { id, n }; nil while the client cannot tell.
function ns.ReadWorn()
    if not GetInventoryItemID then return nil end
    local out = {}
    local function add(slot)
        local id = GetInventoryItemID("player", slot)
        if secret(id) or not id then return end
        local n = 1
        if slot == THROWN and GetInventoryItemCount then -- a stack of throwing weapons
            local k = GetInventoryItemCount("player", slot)
            if not secret(k) and k then n = math.max(1, tonumber(k) or 1) end
        end
        out[slot] = { id = id, n = n }
    end
    for slot = 1, WORN_SLOTS do add(slot) end
    local C = C_Container
    if C and C.ContainerIDToInventoryID then
        for bag = 1, ns.Skin.LastBag() do
            local ok, slot = pcall(C.ContainerIDToInventoryID, bag)
            if ok and type(slot) == "number" then add(slot) end
        end
    end
    return out
end

-- The worn gear set beside the last look: what came off is owed to the bags for a moment (the
-- game may tell of the slot before the bag). Returns what was put on since, item id -> count.
function ns.LookWorn()
    local worn, was = ns.ReadWorn(), ns.wornWas
    ns.wornWas = worn
    local on = {}
    if not (worn and was) then return on end
    local diff = {} -- item id -> how many more are worn now
    for slot, w in pairs(was) do
        local n, new = w.n, worn[slot]
        if new and new.id == w.id then n = math.min(n, new.n) end -- the rest was thrown
        diff[w.id] = (diff[w.id] or 0) - n
    end
    for _, w in pairs(worn) do diff[w.id] = (diff[w.id] or 0) + w.n end
    for id, d in pairs(diff) do
        if d > 0 then
            on[id] = d
        elseif d < 0 then
            local o = ns.off[id]
            ns.off[id] = { n = -d + (o and now() < o.till and o.n or 0), till = now() + WORN_WAIT }
        end
    end
    return on
end
ns.off = {}

-- How much of a gain of d of an item came off the character (and is no gain).
local function fromWorn(id, d)
    local o = ns.off[id]
    if not o then return 0 end
    local k = now() < o.till and math.min(o.n, d) or 0
    o.n = o.n - k
    if o.n <= 0 or now() >= o.till then ns.off[id] = nil end
    return k
end

-- What the bags, the worn gear and the purse hold now: the next look is set beside it. Gear that
-- is in the bags already is owed no more.
function ns.Mark()
    local was = ns.last
    ns.last, ns.lastMoney = ns.CountBags(), money()
    ns.LookWorn()
    for id, n in pairs(was and ns.last or {}) do
        local d = n - (was[id] or 0)
        if d > 0 then fromWorn(id, d) end
    end
end

-- What came into the bags since the last look and what left them, item id -> count, without what
-- only moved between the bags, the bank and the character.
local function changes(cur, bank)
    local last, on = ns.last or cur, ns.LookWorn()
    local came, left = {}, {}
    for id, n in pairs(cur) do
        local d = n - (last[id] or 0)
        if d > 0 then d = d - fromBank(id, d, bank) end
        if d > 0 then d = d - fromWorn(id, d) end
        if d > 0 then came[id] = d end
    end
    for id, n in pairs(last) do
        local d = n - (cur[id] or 0)
        if d > 0 then d = d - toBank(id, d, bank) end
        if d > 0 then d = d - math.min(on[id] or 0, d) end
        if d > 0 then left[id] = d end
    end
    return came, left
end

-- A gain of n of an item (or of copper with id "gold").
-- `sale`: a vendor's money.
function ns.Gain(id, n, t, sale)
    if n <= 0 then return end
    t = t or time()
    if ns.GainAllowed and not ns.GainAllowed(t) then return end -- paused by hand
    played(t)
    if id == "gold" then ns.s.money = ns.s.money + n
    else ns.s.items[id] = (ns.s.items[id] or 0) + n end
    if ns.OnGain then ns.OnGain(id, n, t, sale) end
    ns.CheckGoals(t)
end

-- Crafting turns items into others: what a craft makes was not farmed, and what it uses is gone.
-- A craft is a cast of a recipe (the game crafts only with the profession window open), or a spell
-- that turns an item into loot (disenchanting, prospecting, milling); its bag changes come with the
-- cast or within CRAFT_WAIT seconds after it, and its loot (a disenchant) until the loot closes.
ns.CONVERT = { [13262] = true, [31252] = true, [51005] = true }
local CRAFT_WAIT = 2

-- Gathering is farming: skinning, mining, herb gathering and fishing are recipes to the game
-- (isGatheringRecipe), but what they bring is loot. By the spell's ranks and by the skill line.
ns.GATHER = { [8613] = true, [8617] = true, [8618] = true, [10768] = true, -- Skinning
              [2575] = true, [2576] = true, [3564] = true, [10248] = true, -- Mining
              [2366] = true, [2368] = true, [3570] = true, [11993] = true, -- Herb Gathering
              [7620] = true, [7731] = true, [7732] = true, [18248] = true, [131474] = true } -- Fishing
ns.GATHER_LINES = { [182] = true, [186] = true, [356] = true, [393] = true }

function ns.IsGather(spell, info)
    if ns.GATHER[spell] or (type(info) == "table" and info.isGatheringRecipe) then return true end
    local T = C_TradeSkillUI
    if T and T.GetProfessionInfoByRecipeID then
        local ok, p = pcall(T.GetProfessionInfoByRecipeID, spell)
        if ok and type(p) == "table" and (ns.GATHER_LINES[p.professionID] or ns.GATHER_LINES[p.parentProfessionID]) then
            return true
        end
    end
    return false
end

-- Is the player casting this spell now, and does the game call it a trade skill?
local function tradeCast(spell)
    if not UnitCastingInfo then return false end
    local name, _, _, _, _, trade, _, _, id = UnitCastingInfo("player")
    if not name or secret(name) or secret(trade) or secret(id) then return false end
    return trade == true and id == spell
end

-- The game keeps recipes in one table with every other ability (Skinning, a Frostbolt), and may
-- answer for those too: only a real recipe has a category of the profession window (smelting has
-- one, though its skill line is Mining). A spell the game gives no category for is a craft only
-- while the game itself calls the cast a trade skill.
function ns.IsCraft(spell)
    if not spell or secret(spell) then return false end
    if ns.CONVERT[spell] then return true end
    local T = C_TradeSkillUI
    if T and T.GetRecipeInfo then
        local ok, info = pcall(T.GetRecipeInfo, spell)
        local cat = ok and type(info) == "table" and info.categoryID
        if not secret(cat) and type(cat) == "number" then
            return cat ~= 0 and not ns.GATHER[spell] and not info.isGatheringRecipe
        end
        return not ns.IsGather(spell) and tradeCast(spell)
    end
    if ns.IsGather(spell) then return false end
    for _, name in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
        local fr = _G[name]
        if type(fr) == "table" and fr.IsShown and fr:IsShown() then return true end
    end
    return false
end

-- what: "start" (a cast began), "done" (it succeeded), "end" (it stopped, failed or was cut).
function ns.OnCast(what, spell)
    local t = now()
    if what == "start" then
        if ns.IsCraft(spell) then ns.crafting, ns.craftSpell = true, spell end
        return
    end
    local done = what == "done" and ns.IsCraft(spell)
    if done then ns.craftSpell = spell end
    if ns.crafting or done then
        ns.crafting = nil
        ns.craftUntil = math.max(ns.craftUntil or 0, t + CRAFT_WAIT)
    end
end

-- What the open loot window holds: source -> { item id -> count }, a source the game does not tell
-- as "?", and whether one of the sources stands in the world (a corpse, a chest, a node).
local WORLD = { Creature = true, Vehicle = true, GameObject = true }
local function lootHeld()
    local held, world = {}, false
    local function hold(src, id, n)
        held[src] = held[src] or {}
        held[src][id] = (held[src][id] or 0) + n
    end
    local n = GetNumLootItems and GetNumLootItems()
    for slot = 1, not secret(n) and tonumber(n) or 0 do
        local link = GetLootSlotLink and GetLootSlotLink(slot)
        local id = not secret(link) and type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
        local all = GetLootSlotInfo and select(3, GetLootSlotInfo(slot))
        all = not secret(all) and tonumber(all) or 1
        local got = GetLootSourceInfo and { pcall(GetLootSourceInfo, slot) } or {}
        local told
        for i = 2, got[1] and #got or 0, 2 do
            local guid, count = got[i], got[i + 1]
            if not secret(guid) and type(guid) == "string" then
                told = true
                if WORLD[guid:match("^%a+")] then world = true end
                if id then hold(guid, id, not secret(count) and tonumber(count) or all) end
            end
        end
        if id and not told then hold("?", id, all) end
    end
    return held, world
end

-- A loot window belongs to the craft until it closes only when the craft was a spell that opens one
-- (CONVERT), one window a cast, and nothing in it comes from the world. A corpse, a chest or a node
-- looted right after a craft is farming: what it holds is owed to the bags as loot (ns.owed, by
-- source), and it never makes the crafting last longer.
local OWED_WAIT = 3 -- the bags may tell after the window closed
local windows = 0
function ns.OnLoot(open)
    local t = now()
    ns.owed = ns.owed or {}
    for src, o in pairs(ns.owed) do
        if not o.till then o.till = t + OWED_WAIT elseif t > o.till then ns.owed[src] = nil end
    end
    if open then
        local held, world = lootHeld()
        if not world and ns.Crafting() and ns.craftSpell and ns.CONVERT[ns.craftSpell] then
            ns.craftLoot = true
            return
        end
        ns.craftLoot = nil
        for src, items in pairs(held) do
            if src == "?" then src = "?" .. windows end
            -- the same window told again: a slot already cleared may still be on its way to the bags
            local o = ns.owed[src] or { items = {} }
            for id, n in pairs(items) do o.items[id] = n end
            o.till = nil
            ns.owed[src] = o
        end
        return
    end
    windows = windows + 1
    if ns.craftLoot then
        ns.craftLoot, ns.craftSpell = nil, nil
        ns.craftUntil = math.max(ns.craftUntil or 0, t + CRAFT_WAIT)
    end
end

-- How many of the d that came in are owed by a loot window; they are taken off what it owes.
local function takeOwed(id, d)
    local got = 0
    for _, o in pairs(ns.owed or {}) do
        local n = o.items[id]
        if n and got < d and not (o.till and now() > o.till) then
            local take = math.min(n, d - got)
            o.items[id], got = n - take, got + take
        end
    end
    return got
end

function ns.Crafting()
    return (ns.crafting or ns.craftLoot or now() < (ns.craftUntil or 0)) and true or false
end

-- The bags changed: what went up counts, unless something else moved it. While crafting, what
-- came in is made, but for the loot of a corpse or a chest, and what went out is used, also at a
-- vendor or the auction house.
function ns.OnBags(t)
    if CursorHasItem and CursorHasItem() then return end -- an item in the hand comes back later
    local cur = ns.CountBags()
    local bank = ns.bankWas and ns.ReadBank()
    if ns.bankWas and not bank then ns.bankWas = nil end -- the game no longer gives the bank
    local came, left = changes(cur, bank)
    local loot = {}
    for id, d in pairs(came) do loot[id] = takeOwed(id, d) end
    if ns.Crafting() then
        -- a pause by hand takes nothing: neither what was made nor what it used
        local s = ns.s.paused ~= "manual" and ns.s or { made = {}, used = {} }
        for id, d in pairs(came) do
            if loot[id] > 0 then ns.Gain(id, loot[id], t) end
            if d > loot[id] then s.made[id] = (s.made[id] or 0) + d - loot[id] end
        end
        for id, d in pairs(left) do s.used[id] = (s.used[id] or 0) + d end
    elseif ns.Busy() then
        -- the auction's buys, for what crafting uses: what came in and (OnMoney) what it cost
        local v = ns.visit
        if v and ns.busy.auction then
            for id, d in pairs(came) do v.got[id] = (v.got[id] or 0) + d end
        end
    elseif now() >= (ns.quietUntil or 0) then
        for id, d in pairs(came) do ns.Gain(id, d, t) end
        -- what left the bags away from every window was used (a potion, ammunition)
        if ns.OnUsed then
            for id, d in pairs(left) do ns.OnUsed(id, d) end
        end
    end
    if bank then ns.bankWas = bank end
    ns.last = cur
    if ns.Dirty then ns.Dirty() end
end

-- Money came in: looted gold counts, and a vendor's when the player wants (sales).
function ns.OnMoney(t)
    local m = money()
    local d = m - (ns.lastMoney or m)
    ns.lastMoney = m
    if d < 0 then
        -- with the mail switch the auction's buys count as farmed, so what they cost goes off
        ns.Busy()
        if ns.busy.auction and not ns.Blocks("auction") and ns.s.paused ~= "manual" then
            ns.s.spent = (ns.s.spent or 0) - d
        end
        if ns.busy.auction and ns.visit then ns.visit.paid = ns.visit.paid - d end
        if ns.busy.merchant and ns.OnSpend then ns.OnSpend(-d) end -- a repair, maybe
        if ns.Dirty then ns.Dirty() end
        return
    end
    if d == 0 then return end
    if fromMail() then return end
    ns.Busy()
    -- the server's money may come a moment after its window closed: it is still that window's
    local late = now() < (ns.quietUntil or 0) and ns.quietWhat or nil
    local sale = ns.busy.merchant or late == "merchant"
    local other = late ~= nil and late ~= "merchant"
    for what in pairs(ns.busy) do if what ~= "merchant" and ns.Blocks(what) then other = true end end
    if not other and (not sale or ns.db.sales) then
        -- a sale's money is already in the worth of the loot it sold
        if sale and ns.GainAllowed(t) then ns.s.sold = (ns.s.sold or 0) + d end
        ns.Gain("gold", d, t, sale and true or false)
    end
end

-- Targets ---------------------------------------------------------------------------------------

function ns.Targets()
    return ns.cdb and ns.cdb.targets or {}
end

local function keyOf(t) return ns.KINDS[t.kind].key(t) end

-- Adds a target (kind "item" with id, or "gold"), or sets the goal of one already there.
-- Returns false when the list is full.
function ns.AddTarget(kind, id, goal)
    local list = ns.cdb.targets
    local new = { kind = kind, id = kind == "item" and tonumber(id) or nil, goal = tonumber(goal) }
    if kind == "item" and not new.id then return false end
    for _, t in ipairs(list) do
        if keyOf(t) == keyOf(new) then
            if goal then t.goal = new.goal end
            if ns.Refresh then ns.Refresh() end
            return true
        end
    end
    if #list >= ns.MAX_TARGETS then return false end
    list[#list + 1] = new
    if ns.Refresh then ns.Refresh() end
    return true
end

function ns.RemoveTarget(i)
    local t = table.remove(ns.cdb.targets, i)
    if t and ns.s then ns.s.reached[keyOf(t)] = nil end
    if ns.Refresh then ns.Refresh() end
end

-- A goal of 0 or nil is no goal. Gold goals are in copper.
function ns.SetGoal(i, goal)
    local t = ns.cdb.targets[i]
    if not t then return end
    goal = tonumber(goal)
    t.goal = goal and goal > 0 and math.floor(goal) or nil
    ns.s.reached[keyOf(t)] = nil
    ns.CheckGoals()
    if ns.Refresh then ns.Refresh() end
end

-- Everything the panel and the window show about one target.
function ns.Info(t, at)
    at = at or time()
    local k = ns.KINDS[t.kind]
    local gained = k.gained(ns.s, t)
    local rate = gained * 3600 / math.max(MIN_SPAN, ns.Active(at))
    local goal = t.goal
    local info = { key = k.key(t), kind = t.kind, id = t.id, name = k.name(t), icon = k.icon(t),
                   gained = gained, goal = goal, rate = rate }
    if goal then
        info.pct = math.min(1, gained / goal)
        info.done = gained >= goal
        if not info.done and rate > 0 then info.eta = math.floor((goal - gained) / rate * 3600) end
    end
    return info
end

-- Tells once per target when its goal is reached.
function ns.CheckGoals(at)
    if not ns.s then return end
    for _, t in ipairs(ns.Targets()) do
        local i = ns.Info(t, at)
        if i.done and not ns.s.reached[i.key] then
            ns.s.reached[i.key] = true
            local text = L.GOAL_REACHED:format(i.name, ns.Amount(t.kind, i.goal), ns.Span(ns.Active(at)))
            if ns.db.alert then
                if ns.OnGoal then ns.OnGoal(i, text) end
                if PlaySound and SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 then
                    PlaySound(SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01, "Master")
                end
            end
            if GulliToolkit and GulliToolkit.Notify then GulliToolkit.Notify("FarmTrack", text) end
        end
    end
end

-- Everything looted this session, the most first: { { id, n } }; gold apart.
function ns.Looted()
    local out = {}
    for id, n in pairs(ns.s.items) do out[#out + 1] = { id = id, n = n } end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    return out
end

function ns.Tracked(kind, id)
    for _, t in ipairs(ns.Targets()) do
        if t.kind == kind and (kind ~= "item" or t.id == id) then return true end
    end
    return false
end

-- What the session's loot is worth ------------------------------------------------------------
-- An estimate of what everything looted would bring: grey and plain white things at a vendor,
-- trade goods, reagents and recipes at the auction, bind-on-equip blue and purple gear at the
-- auction, gear of an enchanter disenchanted (green, blue or purple, the skin's table) when that
-- brings more. Without an auction price an item counts at the vendor's price. With
-- `vendorOnly` every item counts at the vendor's price.

local GEAR = { [2] = true, [4] = true }
local AUCTION = { [5] = true, [7] = true, [9] = true }
ns.QUEST_CLASS = 12

-- id -> name, quality, item level, sell price, class, bind type; nil until the client knows it.
function ns.ItemFacts(id)
    local info = CI.GetItemInfo or GetItemInfo
    if not info then return end
    local name, _, quality, ilvl, _, _, _, _, loc, _, sell, class, sub, bind = info(id)
    if not name then return end
    return { id = id, quality = quality or 1, ilvl = ilvl or 0, sell = sell or 0, class = class, sub = sub,
             loc = loc, bind = bind }
end

-- From any price addon (Auctionator, auxForever, Naowh Forever, ...), through the shared reader.
-- The price and its age in days.
function ns.AuctionPrice(id)
    if not (ns.Skin and ns.Skin.AuctionPrice) then return nil end
    local price, age = ns.Skin.AuctionPrice(id)
    return price or nil, age
end

-- The player knows Enchanting (skill line 333).
function ns.CanDisenchant()
    if not (GetProfessions and GetProfessionInfo) then return false end
    -- a slot without a profession is nil, so the answer has gaps: every slot, never ipairs
    local list = { GetProfessions() }
    for k = 1, 6 do
        local i = list[k]
        if i then
            local _, _, _, _, _, _, line = GetProfessionInfo(i)
            if line == 333 then return true end
        end
    end
    return false
end

-- What disenchanting one gives at the auction: the skin's table shared by every module
-- (S.DisenchantWorth: WoW Forever's own bands and shares); nil when the game does not disenchant
-- it or a material has no price.
function ns.DisenchantValue(f)
    local S = ns.Skin
    if not (S and S.DisenchantWorth) then return nil end
    local worth = S.DisenchantWorth(f.quality, f.ilvl, f.class, ns.AuctionPrice, nil, f)
    return worth
end

-- The worth of one item and how it was judged: "vendor", "auction", "disenchant", "quest" (a
-- quest item nobody buys, worth nothing) or "noprice" (an auction item without a price, at the vendor's);
-- nil, nil while the client has no data for it.
function ns.ItemValue(id, enchanter)
    local f = ns.ItemFacts(id)
    if not f then return nil end
    local vendor = f.sell
    if f.class == ns.QUEST_CLASS then
        -- players trade some of them (the organs of the Blasted Lands beasts); a bound one is
        -- only for its quest
        local ah = f.bind ~= 1 and f.bind ~= 4 and ns.AuctionPrice(id)
        if not ah or ah <= 0 then return 0, "quest" end
        if ns.db and ns.db.vendorOnly or vendor >= ah then return vendor, "vendor" end
        if ns.VendorForced and ns.VendorForced(id) then return vendor, "forced" end
        return ah, "auction"
    end
    if f.quality == 0 then return vendor, "vendor" end
    -- The player sells everything to a vendor: no auction and no disenchanting.
    if ns.db and ns.db.vendorOnly then return vendor, "vendor" end
    -- the player's own word for this item (a click in the Session list)
    if ns.VendorForced and ns.VendorForced(id) then return vendor, "forced" end
    -- an enchanter may get more from gear as dust, shards or a Nexus Crystal
    -- (never with the player's switch off)
    local de = GEAR[f.class] and f.quality >= 2 and enchanter and not (ns.db and ns.db.disenchant == false)
        and ns.DisenchantValue(f) or nil
    if AUCTION[f.class] or (GEAR[f.class] and f.quality >= 3 and f.bind == 2) then
        local ah, age = ns.AuctionPrice(id)
        -- gear whose price is old sells slowly: its disenchant when that pays, else the vendor
        if ah and GEAR[f.class] and ns.SlowSeller and ns.SlowSeller(f, age) then
            if ns.MeetsMinProfit(de, vendor) then return de, "disenchant" end
            return vendor, "slow"
        end
        if de and de > (ah or vendor) then return de, "disenchant" end
        if ah then return ah, "auction" end
        return vendor, "noprice"
    end
    if de and de > vendor then return de, "disenchant" end
    -- An item a vendor pays nothing for that can be traded (a Craftsman's Writ) counts at the
    -- auction; a plain white item a vendor buys stays at the vendor's price.
    if vendor <= 1 and not GEAR[f.class] and f.bind ~= 1 and f.bind ~= 4 then
        local ah = ns.AuctionPrice(id)
        if ah and ah > vendor then return ah, "auction" end
    end
    return vendor, "vendor"
end

-- The items the session looted at their worth. Second value: items the client does not know
-- yet (they count as nothing until it does).
function ns.ItemsWorth()
    local total, unknown = 0, 0
    local enchanter = ns.CanDisenchant()
    for id, n in pairs(ns.s.items) do
        local v = ns.ItemValue(id, enchanter)
        if v then total = total + v * n else unknown = unknown + 1 end
    end
    return total, unknown
end

-- What n used of an item cost: the auction lots of this session at what was paid first, the
-- rest (looted, or from before) at what it would bring. nil while the client does not know it.
function ns.UsedCost(id, n, enchanter)
    local l = ns.s.lots and ns.s.lots[id]
    local k = l and math.min(n, l.n) or 0
    local cost = k > 0 and l.copper * k / l.n or 0
    if n - k <= 0 then return cost end
    local v = ns.ItemValue(id, enchanter)
    return v and cost + v * (n - k)
end

-- What crafting added: the worth of what it made less what it used (bought reagents at their
-- price, others at their worth), so only the end product counts and a chain of crafts counts once.
-- Second value: items the client does not know yet.
function ns.CraftWorth()
    local total, unknown = 0, 0
    local enchanter = ns.CanDisenchant()
    for id, n in pairs(ns.s.made or {}) do
        local v = ns.ItemValue(id, enchanter)
        if v then total = total + v * n else unknown = unknown + 1 end
    end
    for id, n in pairs(ns.s.used or {}) do
        local c = ns.UsedCost(id, n, enchanter)
        if c then total = total - c else unknown = unknown + 1 end
    end
    return total, unknown
end

-- What the items add to the session: the loot, what crafting added and, with the mail switch,
-- less what the auction's buys cost. The hub adds it to its own gold.
function ns.GoodsWorth()
    local items, u1 = ns.ItemsWorth()
    local craft, u2 = ns.CraftWorth()
    return items + craft - (ns.s.spent or 0), u1 + u2
end

-- Everything the session looted at its worth, plus the gold looted.
function ns.SessionValue()
    local total, unknown = ns.GoodsWorth()
    return total + ns.s.money - (ns.s.sold or 0), unknown
end

-- How the estimate is made, item by item, for the Session tab: { id, n, unit, total, how }, the
-- most worth first, the items the client does not know yet (how "unknown") last.
function ns.WorthRows()
    local out = {}
    local enchanter = ns.CanDisenchant()
    for id, n in pairs(ns.s.items) do
        local v, how = ns.ItemValue(id, enchanter)
        out[#out + 1] = { id = id, n = n, unit = v, total = v and v * n, how = v and how or "unknown" }
    end
    -- crafting: what it made adds, what it used takes off (how "made" and "used")
    for id, n in pairs(ns.s.made or {}) do
        local v = ns.ItemValue(id, enchanter)
        out[#out + 1] = { id = id, n = n, unit = v, total = v and v * n, how = v and "made" or "unknown" }
    end
    for id, n in pairs(ns.s.used or {}) do
        local c = ns.UsedCost(id, n, enchanter)
        out[#out + 1] = { id = id, n = n, unit = c and c / n, total = c and -c, how = c and "used" or "unknown" }
    end
    table.sort(out, function(a, b)
        if (a.total == nil) ~= (b.total == nil) then return a.total ~= nil end -- no price: last
        local x, y = a.total or 0, b.total or 0
        if x ~= y then return x > y end
        if a.n ~= b.n then return a.n > b.n end
        return a.id < b.id
    end)
    return out
end

-- The parts of the estimate: the gold looted (without vendor sales, since what was sold is in
-- the items already), the items by how they were judged, and the sum, which is SessionValue.
function ns.WorthParts()
    local spent = ns.s.spent or 0
    local p = { gold = ns.s.money - (ns.s.sold or 0) - spent, sold = ns.s.sold or 0, spent = spent, items = 0,
                craft = 0, unknown = 0,
                by = { vendor = 0, auction = 0, disenchant = 0, noprice = 0, slow = 0, forced = 0, quest = 0, made = 0, used = 0 },
                count = { vendor = 0, auction = 0, disenchant = 0, noprice = 0, slow = 0, forced = 0, quest = 0, made = 0, used = 0 } }
    for _, r in ipairs(ns.WorthRows()) do
        if r.total then
            if r.how == "made" or r.how == "used" then p.craft = p.craft + r.total
            else p.items = p.items + r.total end
            p.by[r.how] = p.by[r.how] + r.total
            p.count[r.how] = p.count[r.how] + r.n
        else
            p.unknown = p.unknown + 1
        end
    end
    p.total = p.gold + p.items + p.craft
    return p
end

-- Text ------------------------------------------------------------------------------------------

-- "1.2k" for 1234.
function ns.Short(n)
    n = math.floor(n + 0.5)
    if n >= 10000 then return string.format("%dk", math.floor(n / 1000)) end
    if n >= 1000 then return string.format("%.1fk", n / 1000) end
    return tostring(n)
end

function ns.Span(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 3600 then return L.HM:format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
    return L.M:format(math.max(1, math.floor(sec / 60)))
end

-- Plain money for chat and the hub: "12g 30s".
function ns.Money(c)
    c = math.floor(c or 0)
    local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
    if g > 0 then return s > 0 and string.format("%dg %ds", g, s) or string.format("%dg", g) end
    if s > 0 then return string.format("%ds", s) end
    return string.format("%dc", c % 100)
end

function ns.Amount(kind, n)
    if kind == "gold" then return ns.Money(n) end
    return ns.Short(n)
end

-- One line for the hub's home page: the first target.
function ns.Summary()
    local t = ns.s and ns.Targets()[1]
    if not t then return nil end
    local i = ns.Info(t)
    local rate = ns.Amount(t.kind, i.rate)
    if i.goal then
        return L.SUM_GOAL:format(i.name, ns.Amount(t.kind, i.gained), ns.Amount(t.kind, i.goal), rate), i.icon
    end
    return L.SUM:format(i.name, ns.Amount(t.kind, i.gained), rate), i.icon
end

-- The hub's session card: the first item target that gained is a small tile there, and every
-- target a line of the card's tooltip. Gold is the hub's own number, so a gold target gives none;
-- `worth` is what the looted items would bring, which the hub adds to its gold.
function ns.Session()
    if not ns.s then return nil end
    local tile, rows = nil, {}
    for _, t in ipairs(ns.Targets()) do
        local i = ns.Info(t)
        if i.gained > 0 then
            rows[#rows + 1] = { i.name, ns.Amount(t.kind, i.gained) }
            if not tile and t.kind == "item" then tile = { icon = i.icon, value = ns.Short(i.gained), label = i.name } end
        end
    end
    -- with anything looted or crafted the hub's gold is an estimate, even when the worth is 0 or less
    local worth = ns.GoodsWorth()
    local any = next(ns.s.items) or next(ns.s.made or {}) or next(ns.s.used or {}) or (ns.s.spent or 0) > 0
    if not tile and not any then return nil end
    return { tile = tile, worth = worth, tip = tile and { head = L.TITLE, value = "", rows = rows } or nil }
end

-- Settings -------------------------------------------------------------------------------------

ns.DEFAULTS = { panel = false, sales = true, mail = false, alert = true, vendorOnly = false, alpha = 100, scale = 100,
                autoPause = true, deductRepairs = true, deductConsumables = false, slow = true, disenchant = true,
                drop = true, dropGold = 20, compact = false, runLine = true, limitLine = true,
                runCard = true, ways = true }
ns.DROP_GOLD = { 10, 20, 50, 100 } -- the amounts a valuable drop can tell from
-- Settings of an older version, dropped on load (the panel always shows the worth now).
local GONE = { "value", "locked" }
ns.OPT_ICON = {
    panel = "Interface\\Icons\\INV_Misc_Spyglass_02",
    sales = "Interface\\Icons\\INV_Misc_Coin_02",
    mail = "Interface\\Icons\\INV_Letter_15",
    alert = "Interface\\Icons\\INV_Misc_Bell_01",
    vendorOnly = "Interface\\Icons\\INV_Misc_Coin_01",
    autoPause = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    deductRepairs = "Interface\\Icons\\Trade_BlackSmithing",
    deductConsumables = "Interface\\Icons\\INV_Potion_54",
    slow = "Interface\\Minimap\\Tracking\\Auctioneer",
    disenchant = "Interface\\Icons\\INV_Enchant_Disenchant",
    drop = "Interface\\Icons\\INV_Misc_Gem_Pearl_04",
    compact = "Interface\\Icons\\INV_Misc_Note_01",
    runLine = "Interface\\Icons\\Spell_Nature_TimeStop",
    limitLine = "Interface\\Icons\\INV_Misc_Key_03",
    runCard = "Interface\\Icons\\INV_Misc_Key_03",
    ways = "Interface\\Icons\\INV_Misc_Map_01",
}

function ns.SetPref(key, value)
    ns.db[key] = value
    if ns.Dirty then ns.Dirty() end
    if key == "ways" and not value and ns.s then ns.EndWay() end
    if key == "autoPause" and ns.s and ns.CheckIdle then ns.CheckIdle() end
    if ns.Refresh then ns.Refresh() end
end

-- Back to the defaults: the settings and the panel's place; the targets and the session stay.
-- What a reset keeps: the numbers by place, the ledger, the sales, the mobs, the routes and the
-- realm noted for the character key are data, not settings.
ns.DATA = { "life", "gold", "sold", "saleIds", "mobs", "routes", "realm" }
function ns.Reset()
    local keep = {}
    for _, k in ipairs(ns.DATA) do keep[k] = ns.db[k] end
    for k in pairs(ns.db) do ns.db[k] = nil end
    for k, v in pairs(ns.DEFAULTS) do ns.db[k] = v end
    for k, v in pairs(keep) do ns.db[k] = v end
    ns.db.hudHidden, ns.db.runCardOn = true, true
    if ns.Dirty then ns.Dirty() end
    if ns.s and ns.CheckIdle then ns.CheckIdle() end -- the pause by itself may be back on
    if ns.Place then ns.Place() end
    if ns.PlaceResult then ns.PlaceResult() end
    if ns.Refresh then ns.Refresh() end
end

-- The hub's Unlock mode shows the panel to place it; the panel has no lock of its own.
ns.moving = false
function ns.Move(on)
    ns.moving = on and true or false
    if ns.Refresh then ns.Refresh() end
end

function ns.Unlocked()
    return ns.moving
end

-- Slash command ----------------------------------------------------------------------------------

local function say(text) print("|cff9ad0ffFarm Tracker|r " .. text) end

function ns.Slash(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "add" then
        local goal = tonumber(rest:match("|r%s+(%d+)%s*$") or rest:match("^%d+%s+(%d+)%s*$"))
        local id = tonumber(rest:match("item:(%d+)") or rest:match("^(%d+)")) or ns.ParseItem(rest)
        if not id then say(L.UNKNOWN_ITEM) return end
        if ns.AddTarget("item", id, goal) then say(L.ADDED:format(ns.ItemName(id))) else say(L.FULL:format(ns.MAX_TARGETS)) end
    elseif cmd == "gold" then
        local g = tonumber(rest:match("^(%d+)"))
        if ns.AddTarget("gold", nil, g and g * 10000) then say(L.ADDED:format(L.GOLD)) else say(L.FULL:format(ns.MAX_TARGETS)) end
    elseif cmd == "clear" then
        ns.cdb.targets = {}
        if ns.Refresh then ns.Refresh() end
    elseif cmd == "pause" then
        ns.TogglePause()
        say(ns.Paused() and L.PAUSED_NOW or L.CONTINUED_NOW)
    elseif cmd == "reset" then
        ns.Start(nil, true)
        say(L.NEW_SESSION_DONE)
        if ns.Refresh then ns.Refresh() end
    elseif cmd == "debug" then
        local open = {}
        for what in pairs(ns.busy) do open[#open + 1] = what .. "=" .. tostring(ns.StillOpen(what)) end
        local kinds = 0
        for _ in pairs(ns.CountBags()) do kinds = kinds + 1 end
        say(L.DEBUG:format(#open > 0 and table.concat(open, ", ") or "-", kinds, money()))
    elseif cmd == "help" then
        say(L.HELP)
    else
        ns.Toggle()
    end
end

-- Events ---------------------------------------------------------------------------------------

local BUSY = {
    MERCHANT_SHOW = { "merchant", true }, MERCHANT_CLOSED = { "merchant", false },
    MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
    BANKFRAME_OPENED = { "bank", true }, BANKFRAME_CLOSED = { "bank", false },
    AUCTION_HOUSE_SHOW = { "auction", true }, AUCTION_HOUSE_CLOSED = { "auction", false },
    TRADE_SHOW = { "trade", true }, TRADE_CLOSED = { "trade", false },
}

local CAST = {
    UNIT_SPELLCAST_START = "start", UNIT_SPELLCAST_CHANNEL_START = "start", UNIT_SPELLCAST_SUCCEEDED = "done",
    UNIT_SPELLCAST_STOP = "end", UNIT_SPELLCAST_FAILED = "end", UNIT_SPELLCAST_INTERRUPTED = "end",
    UNIT_SPELLCAST_CHANNEL_STOP = "end",
}

-- Where the player is and whether they rest: looked at a moment after the game says something
-- changed, since the instance and its entry in Instance Limit are known only then.
function ns.LookAround()
    if not ns.s then return end
    ns.CheckZone()
    ns.CheckIdle()
    if ns.lookWait or not (C_Timer and C_Timer.After) then return end
    ns.lookWait = true
    C_Timer.After(1, function()
        ns.lookWait = nil
        if not ns.s then return end
        ns.CheckZone()
        ns.CheckIdle()
        if ns.Refresh then ns.Refresh() end
    end)
end

-- The saved variables as the rules expect them: what a broken or half-written file holds in the
-- wrong shape is dropped, the rest stays.
local function number(v) return type(v) == "number" and v == v and v < math.huge and v > -math.huge end

local function counts(t) -- item id -> count
    if type(t) ~= "table" then return {} end
    for id, n in pairs(t) do if not (number(id) and number(n)) then t[id] = nil end end
    return t
end

-- The runs of a place's log that can be read.
local function runLog(log)
    local list = {}
    for _, e in ipairs(type(log) == "table" and log or {}) do
        if type(e) == "table" and number(e.sec) and number(e.copper) then list[#list + 1] = e end
    end
    return list
end

-- The way being recorded: points are numbers, or a pair of false where it broke.
local function goodWay(w)
    if type(w) ~= "table" or type(w.key) ~= "string" or type(w.pts) ~= "table" or type(w.drops) ~= "table"
        or not number(w.map) or #w.pts % 2 ~= 0 then return nil end
    for i = 1, #w.pts, 2 do
        local x, y = w.pts[i], w.pts[i + 1]
        if not (number(x) and number(y) or x == false and y == false) then return nil end
    end
    for _, d in ipairs(w.drops) do
        if not (type(d) == "table" and number(d[1]) and number(d[2]) and number(d[4]) and (number(d[3]) or d[3] == "gold")) then return nil end
    end
    return w
end

local function mendSaves(db, cdb)
    if type(db.vendorItems) ~= "table" then db.vendorItems = nil end
    ns.Skin.SavedTables(db, "life", "gold", "sold", "saleIds", "mobs", "routes")
    local p = db.point
    if p ~= nil and not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
        and number(p[3]) and number(p[4])) then db.point = nil end
    p = db.resultPoint
    if p ~= nil and not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
        and number(p[3]) and number(p[4])) then db.resultPoint = nil end
    for _, lt in pairs(db.life or {}) do
        for _, z in pairs(type(lt) == "table" and type(lt.zones) == "table" and lt.zones or {}) do
            if type(z) == "table" and z.samples ~= nil then
                local list = {}
                for _, sample in ipairs(type(z.samples) == "table" and z.samples or {}) do
                    if type(sample) == "table" and number(sample.at) then list[#list + 1] = sample end
                end
                z.samples = list
            end
            if type(z) == "table" and z.by ~= nil then
                if type(z.by) ~= "table" then z.by = nil end
                for k, b in pairs(z.by or {}) do
                    if type(b) ~= "table" then z.by[k] = nil else b.log = runLog(b.log) end
                end
            end
        end
    end
    local targets = {}
    for _, t in ipairs(type(cdb.targets) == "table" and cdb.targets or {}) do
        if type(t) == "table" and ns.KINDS[t.kind] and (t.kind ~= "item" or number(t.id)) and #targets < ns.MAX_TARGETS then
            if t.goal ~= nil and not (number(t.goal) and t.goal > 0) then t.goal = nil end
            targets[#targets + 1] = t
        end
    end
    cdb.targets = targets
    local s = cdb.s
    if type(s) ~= "table" or not number(s.t) then cdb.s = nil return end
    s.items, s.made, s.used = counts(s.items), counts(s.made), counts(s.used)
    if type(s.reached) ~= "table" then s.reached = {} end
    if type(s.gold) ~= "table" then s.gold = nil end
    for _, k in ipairs({ "money", "active" }) do if not number(s[k]) then s[k] = 0 end end
    if not number(s.lastActive) then s.lastActive = s.t end
    for _, k in ipairs({ "sold", "spent", "repair", "consumable", "seen" }) do if not number(s[k]) then s[k] = nil end end
    if type(s.zones) ~= "table" then s.zones = nil end
    for _, z in pairs(s.zones or {}) do if type(z) == "table" then z.items = counts(z.items) end end
    if type(s.lots) ~= "table" then s.lots = nil end
    for id, l in pairs(s.lots or {}) do
        if not (type(l) == "table" and number(l.n) and number(l.copper)) then s.lots[id] = nil end
    end
    s.way = goodWay(s.way)
    local r = s.run
    if type(r) ~= "table" or r.key == nil then s.run = nil return end
    r.items = counts(r.items)
    for _, k in ipairs({ "elapsed", "resumedAt", "leftAt", "il" }) do if not number(r[k]) then r[k] = nil end end
end

local GOLD = { QUEST_TURNED_IN = true, CHAT_MSG_MONEY = true, TRAINER_SHOW = true, TRAINER_CLOSED = true }

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
f:SetScript("OnEvent", function(self, event, a1, a2, ...)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliFarmTrackDB) ~= "table" then GulliFarmTrackDB = {} end
        if type(GulliFarmTrackCharDB) ~= "table" then GulliFarmTrackCharDB = {} end
        ns.db, ns.cdb = GulliFarmTrackDB, GulliFarmTrackCharDB
        ns.Skin.FillDefaults(ns.db, ns.DEFAULTS)
        -- Frames on the screen start hidden: older saves hide the panel once.
        if not ns.db.hudHidden then ns.db.panel, ns.db.hudHidden = false, true end
        -- The run's card was off at first until 1.22.0: older saves turn it on once.
        if not ns.db.runCardOn then ns.db.runCard, ns.db.runCardOn = true, true end
        for _, k in ipairs(GONE) do ns.db[k] = nil end
        mendSaves(ns.db, ns.cdb)
        local events = { "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_MONEY", "CURSOR_CHANGED",
                         "LOOT_READY", "LOOT_CLOSED", "ZONE_CHANGED_NEW_AREA", "PLAYER_UPDATE_RESTING",
                         "UPDATE_INVENTORY_DURABILITY", "PLAYER_ALIVE", "PLAYER_UNGHOST" }
        for e in pairs(BUSY) do events[#events + 1] = e end
        for _, e in ipairs(ns.GOLD_EVENTS) do events[#events + 1] = e end
        for _, e in ipairs(events) do self:RegisterEvent(e) end
        -- bag changes come through the skin, after its one reading of the bags
        ns.Skin.OnBags("FarmTrack", function()
            ns.OnBags()
            if ns.Refresh then ns.Refresh() end
        end)
        for e in pairs(CAST) do
            if self.RegisterUnitEvent then self:RegisterUnitEvent(e, "player") else self:RegisterEvent(e) end
        end
        if self.RegisterUnitEvent then self:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", "player")
        else self:RegisterEvent("PLAYER_FLAGS_CHANGED") end
        if hooksecurefunc then
            for _, fn in ipairs({ "TakeInboxItem", "TakeInboxMoney", "AutoLootMailItem" }) do
                if _G[fn] then hooksecurefunc(fn, ns.MailTake) end
            end
        end
        ns.GoldHooks()
        ns.Resume()
        return
    end
    if GOLD[event] then
        ns.GoldEvent(event, a1, a2, ...)
        return
    end
    if CAST[event] then
        if a1 == "player" then ns.OnCast(CAST[event], (...)) end
        return
    end
    if event == "LOOT_READY" or event == "LOOT_CLOSED" then ns.OnLoot(event == "LOOT_READY") end
    if event == "LOOT_READY" then ns.MobLoot() elseif event == "LOOT_CLOSED" then ns.MobLootClosed() end
    if event == "LOOT_READY" or event == "PLAYER_ENTERING_WORLD" then
        ns.AtBank(false)
        -- Looting or a loading screen: no vendor, mailbox, bank or trade window is in use,
        -- unless the game still says it is open.
        for what in pairs(ns.busy) do
            if event == "PLAYER_ENTERING_WORLD" or ns.StillOpen(what) ~= true then
                if what == "auction" then ns.SettleVisit() end
                ns.busy[what] = nil
            end
        end
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.craftLoot, ns.owed = nil, nil -- no loot window lives through a loading screen
        -- a1: a real login; a2: a /reload. Only leaving the game ends the session.
        if ns.Skin.NewSession(a1, a2, ns.s.seen) then ns.Start() else ns.Mark() end
        ns.GoldLook(true)
        ns.LookAround()
    elseif event == "PLAYER_LOGOUT" then
        ns.GoldSettle(true)
        ns.s.seen = time()
        ns.Snapshot()
        ns.RunLogout(time())
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        ns.LookAround()
    elseif event == "PLAYER_UPDATE_RESTING" then
        ns.CheckIdle()
    elseif event == "PLAYER_FLAGS_CHANGED" then
        if a1 ~= "player" then return end
        if not ns.CheckIdle() then return end -- most flag changes are not ours
    elseif event == "UPDATE_INVENTORY_DURABILITY" then
        if not (ns.repairPend or ns.repairQuote) then return end
        ns.OnDurability()
    elseif event == "CURSOR_CHANGED" then
        ns.OnBags()
    elseif event == "PLAYER_MONEY" then
        ns.GoldLook()
        ns.OnMoney()
    elseif BUSY[event] then
        ns.SetBusy(BUSY[event][1], BUSY[event][2])
        if BUSY[event][1] == "merchant" then ns.AtMerchant(BUSY[event][2]) end
    end
    if ns.Refresh then ns.Refresh() end
end)

SLASH_GULLIFARMTRACK1 = "/gft"
SLASH_GULLIFARMTRACK2 = "/gullifarm"
SlashCmdList.GULLIFARMTRACK = function(msg) ns.Slash(msg) end

function GulliFarmTrack_Toggle() ns.Toggle() end

-- For other addons (Dungeon Journal's run tracker): what the session looted and what a list
-- of items is worth by the same rules as the worth line. A new field is optional for readers;
-- a breaking change raises `api`.
GulliFarmTrack = {
    api = 1,
    -- item id -> how many the session looted (a copy), or nil before the session is there
    Items = function()
        if not (ns.s and type(ns.s.items) == "table") then return nil end
        local out = {}
        for id, n in pairs(ns.s.items) do out[id] = n end
        return out
    end,
    -- the item's farm target: what the session looted of it and the goal; nil without one
    Goal = function(id)
        local c = ns.cdb
        if type(c) ~= "table" or type(c.targets) ~= "table" then return nil end
        for _, t in ipairs(c.targets) do
            if type(t) == "table" and t.kind == "item" and t.id == id and (tonumber(t.goal) or 0) > 0 then
                local got = type(c.s) == "table" and type(c.s.items) == "table" and c.s.items[id] or 0
                return got, t.goal
            end
        end
    end,
    -- the worth of { item id -> count } in copper, and how many the client does not know yet
    Worth = function(items)
        if type(items) ~= "table" or not ns.db then return nil end
        local total, unknown = 0, 0
        local enchanter = ns.CanDisenchant()
        for id, n in pairs(items) do
            if type(id) == "number" and type(n) == "number" and n > 0 then
                local v = ns.ItemValue(id, enchanter)
                if v then total = total + v * n else unknown = unknown + 1 end
            end
        end
        return total, unknown
    end,
}

-- With the hub: its row and button there; alone: its own minimap button (Skin.lua).
do
    local register = GulliToolkit and GulliToolkit.Register or function(info) ns.alone = info end
    register({
        -- what Export / import of the hub carries: settings only, never data
        export = function() return { { db = "GulliFarmTrackDB", keys = ns.DEFAULTS } } end,
        key = "FarmTrack",
        icon = "Interface\\AddOns\\Gulli-FarmTrack\\icon",
        slash = "/gft",
        open = function() ns.Toggle() end,
        window = function() return ns.Window and ns.Window() end,
        summary = function() return ns.Summary() end,
        session = function() return ns.Session() end,
        sessionPage = function() return ns.ShowSessionTab and ns.ShowSessionTab() end,
        move = function(on) ns.Move(on) end,
        frames = { { key = "panel", label = L.TITLE, icon = ns.OPT_ICON.panel,
                     get = function() return ns.db ~= nil and ns.db.panel == true end,
                     set = function(v) ns.SetPref("panel", v) end,
                     frame = function() return ns.PanelFrame and ns.PanelFrame() end },
                   { key = "runCard", label = L.OPT_RUNCARD, icon = ns.OPT_ICON.runCard,
                     get = function() return ns.db ~= nil and ns.db.runCard == true end,
                     set = function(v) ns.SetPref("runCard", v) end,
                     frame = function() return ns.ResultFrame and ns.ResultFrame() end } },
        reset = function() ns.Reset() end,
        options = {
            { label = L.OPT_SALES, icon = ns.OPT_ICON.sales, tip = L.OPT_SALES_TIP,
              get = function() return ns.db ~= nil and ns.db.sales == true end, set = function(v) ns.SetPref("sales", v) end },
            { label = L.OPT_MAIL, icon = ns.OPT_ICON.mail, tip = L.OPT_MAIL_TIP,
              get = function() return ns.db ~= nil and ns.db.mail == true end, set = function(v) ns.SetPref("mail", v) end },
            { label = L.OPT_AUTOPAUSE, icon = ns.OPT_ICON.autoPause, tip = L.OPT_AUTOPAUSE_TIP,
              get = function() return ns.db ~= nil and ns.db.autoPause == true end, set = function(v) ns.SetPref("autoPause", v) end },
            { label = L.OPT_VENDOR, icon = ns.OPT_ICON.vendorOnly, tip = L.OPT_VENDOR_TIP,
              get = function() return ns.db ~= nil and ns.db.vendorOnly == true end, set = function(v) ns.SetPref("vendorOnly", v) end },
        },
    })
end
