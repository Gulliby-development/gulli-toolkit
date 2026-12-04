-- Craftsman's Writ and the mailbox. What was bought at the auction house comes by mail, and a
-- plan of many days does not fit in the bags, so the mailbox is the plan's store: this file says
-- what each day of the pinned plan still lacks (ns.MailPlan), which Gulli Mail reads through the
-- global GulliCraftsmansWrit to offer "take for today", a day at a time. It also holds the
-- stages of the guide before the route: take today's things from the mailbox, accept the writs'
-- quests, then walk. Nothing here takes a letter itself: Gulli Mail does, from the player's click.

local _, ns = ...
local L = ns.L
local Q = C_QuestLog or {}

local function pending(c) return not c.done and not c.dropped end

-- What each day of this character's pinned plan lacks in the bags (and the bank, with its
-- setting): { pinned = true, today, days = { { d, t, wd, dn, writs, needs = { { id, n, writ } } } } }
-- from today to the plan's end; the stock goes to the earliest days first, so a day without
-- needs is ready. Without a plan: { pinned = false, needs } of the writs the mailbox holds
-- (`inbox`: item id -> count there) and the items of the writs held. nil when there is nothing.
function ns.MailPlan(inbox)
    if not ns.db or ns.paused then return nil end
    inbox = type(inbox) == "table" and inbox or {}
    local pin = ns.PinFor()
    if not pin then
        local needs, at = {}, {}
        local function add(id, n, writ)
            if n <= 0 then return end
            local e = at[id]
            if not e then e = { id = id, n = 0, writ = writ }; at[id] = e; needs[#needs + 1] = e end
            e.n = e.n + n
        end
        for _, s in ipairs(ns.States()) do
            local w = s.w
            local there = inbox[w.id] or 0
            add(w.id, there, true)
            if not s.done and (there > 0 or s.log or s.bags + s.bank > 0) and (inbox[w.item] or 0) > 0 then
                add(w.item, w.count - (s.have + s.haveBank), false)
            end
        end
        if #needs == 0 then return nil end
        return { pinned = false, needs = needs }
    end
    local today = ns.PinDay(pin)
    local useBank = ns.db.bank
    local open, last = {}, today
    for _, c in ipairs(pin.copies) do
        if pending(c) and c.day then open[#open + 1] = c; last = math.max(last, c.day) end
    end
    table.sort(open, function(a, b) if a.day ~= b.day then return a.day < b.day end return a.k < b.k end)
    local stock, sealed, logged = {}, ns.SealedHeld(useBank), {}
    local function held(id)
        if stock[id] == nil then
            local b, k = ns.Stock(id)
            stock[id] = b + (useBank and k or 0)
        end
        return stock[id]
    end
    local days, by = {}, {}
    for d = today, last do
        local t = ns.PinDate(pin, d)
        local fmt = date or (os and os.date)
        local dn = fmt and fmt("*t", math.floor(t + 60))
        local day = { d = d, t = t, wd = ns.WeekdayText(t), dn = type(dn) == "table" and dn.day or d,
                      writs = 0, needs = {}, at = {} }
        days[#days + 1], by[d] = day, day
    end
    local function need(day, id, n, writ)
        if n <= 0 then return end
        local e = day.at[id]
        if not e then e = { id = id, n = 0, writ = writ }; day.at[id] = e; day.needs[#day.needs + 1] = e end
        e.n = e.n + n
    end
    for _, c in ipairs(open) do
        local day = by[math.max(c.day, today)]
        if day then
            day.writs = day.writs + 1
            if c.kind == "sealed" then
                if (sealed[c.rank] or 0) > 0 then sealed[c.rank] = sealed[c.rank] - 1
                else need(day, ns.SealedOf(c.rank), 1, true) end
            else
                if c.quest and not logged[c.id] and ns.InLog(c.quest) then logged[c.id] = true
                elseif held(c.id) > 0 then stock[c.id] = stock[c.id] - 1
                else need(day, c.id, 1, true) end
                if c.itemId then
                    local n = c.count or 1
                    local have = math.min(n, held(c.itemId))
                    stock[c.itemId] = stock[c.itemId] - have
                    need(day, c.itemId, n - have, false)
                end
            end
        end
    end
    for _, day in ipairs(days) do day.at = nil end
    return { pinned = true, today = today, last = last, days = days }
end

-- ---------- the guide's stages ----------

-- Free places in the quest log.
function ns.LogRoom()
    local max = Q.GetMaxNumQuestsCanAccept and Q.GetMaxNumQuestsCanAccept() or 25
    local n = 0
    if Q.GetNumQuestLogEntries then
        local _, quests = Q.GetNumQuestLogEntries()
        n = quests or 0
    end
    return math.max(0, (max or 25) - n)
end

-- Where the guide stands before the route: "mail" (things of its writs still wait in the
-- mailbox: info.writs, info.items), "accept" (writs in the bags whose quest is not taken yet:
-- info.done, info.of, info.next = the writ the button uses, info.full when the quest log has no
-- room for all), else "route". A stage the player skipped (guide.skip) is passed over.
function ns.GuideStage()
    local g = ns.guide
    if not g then return nil end
    local skip = g.skip or {}
    local set = ns.GuideSet()
    local mail = { writs = 0, items = 0 }
    local taken, wait = 0, {}
    for _, s in ipairs(set) do
        if s.fetch == "mail" then
            if not s.log and s.bags + s.bank == 0 then mail.writs = mail.writs + 1 end
            if s.have + s.haveBank < s.w.count then mail.items = mail.items + 1 end
        end
        if s.log then taken = taken + 1
        elseif s.bags > 0 then wait[#wait + 1] = s.w end
    end
    -- the mailbox is a stage only with Gulli Mail there to take from it; without it the route
    -- leads as before and the stop says to fetch its things first
    if not skip.mail and mail.writs + mail.items > 0 and ns.HasMail() then return "mail", mail end
    if not skip.accept and #wait > 0 then
        local room = ns.LogRoom()
        if room > 0 then
            return "accept", { done = taken, of = taken + #wait, next = wait[1], full = room < #wait }
        end
        return "route", { full = true }
    end
    return "route", {}
end

function ns.SkipStage(stage)
    local g = ns.guide
    if not (g and stage) then return end
    g.skip = g.skip or {}
    g.skip[stage] = true
    ns.StepGuide()
end

-- The mailbox step: Gulli Mail takes today's things, from the player's click on the tracker.
-- False when Gulli Mail is not there, is older, or the mailbox is closed.
-- Is Gulli Mail there, new enough to take by a plan, and not switched off in the hub?
function ns.HasMail()
    local M = rawget(_G, "GulliMail")
    if type(M) ~= "table" or type(M.TakeWrits) ~= "function" or type(M.IsOpen) ~= "function" then return false end
    if type(M.Paused) == "function" then
        local ok, paused = pcall(M.Paused)
        if not ok or paused then return false end
    end
    return true
end
function ns.CanTakeMail()
    if not ns.HasMail() then return false end
    local ok, open = pcall(GulliMail.IsOpen)
    return ok and open == true
end
function ns.TakeMail()
    if not ns.CanTakeMail() then return false end
    local ok, did = pcall(GulliMail.TakeWrits, "today")
    return ok and did ~= false
end

-- The accept step: the tracker's secure button used the writ (ns.AcceptArmed from its click),
-- the game shows the writ's quest, and it is taken at once. Only a writ's own quest, only while
-- the guide leads, and only a moment after that click.
ns.ACCEPT_WAIT = 5
function ns.AcceptArmed() ns.acceptAt = GetTime and GetTime() or 0 end
function ns.OnQuestDetail()
    if not (ns.guide and ns.acceptAt) or ns.paused then return false end
    if (GetTime and GetTime() or 0) - ns.acceptAt > ns.ACCEPT_WAIT then ns.acceptAt = nil; return false end
    local quest = GetQuestID and GetQuestID()
    if not (quest and quest ~= 0 and ns.WritOfQuest(quest)) then return false end
    ns.acceptAt = nil
    if AcceptQuest then AcceptQuest() end
    return true
end

-- What tomorrow holds, for the line that ends the day: the plan's day and its writs, or nil.
function ns.TomorrowLine()
    local plan = ns.MailPlan()
    local day = plan and plan.pinned and plan.days[2]
    if not day or day.writs == 0 then return nil end
    return L.GUIDE_TOMORROW:format(day.d, day.writs)
end

-- What other addons read. A new field is optional for readers; a breaking change raises api.
GulliCraftsmansWrit = {
    api = 1,
    MailPlan = function(inbox)
        local ok, plan = pcall(ns.MailPlan, inbox)
        return ok and plan or nil
    end,
    -- true while the guide waits for the mailbox
    WantsMail = function()
        if not ns.guide then return false end
        local ok, stage = pcall(ns.GuideStage)
        return ok and stage == "mail"
    end,
}
