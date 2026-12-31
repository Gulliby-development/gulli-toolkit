-- One window for all group loot rolls (switch `rollWindow`, off at first) in place of the game's roll
-- frames and the panel under them: a card per item with the time left, what our rules advise, the
-- three buttons and, right under them, who chose what. What still waits for the player stands on top,
-- the soonest to end first; an item they chose on folds into one line until somebody wins it.
-- The choices are the lists of Rolls.lua; a roll happens only in the player's click.

local _, ns = ...
local L = ns.L
local S = ns.Skin

ns.ROLLWIN_LINGER = 10   -- seconds an item stays after somebody won it
ns.ROLLWIN_LATE = 12     -- seconds to wait for the winner after the time ran out
ns.ROLLWIN_GUARD = 0.4   -- a card that just moved takes no click for so long
ns.ROLLWIN_CELLS = 9     -- players shown on a card; the rest are in its tooltip
ns.ROLLWIN_LOW = 20      -- seconds left that show as a warning

local WIDTH, HEAD_H, CARD_W, GAP, COLS, CELL_W, CELL_H = 420, 34, 404, 6, 3, 128, 20
local ORDER = { "need", "greed", "pass" }

local win, samples, moving
local sampling   -- the window shows the samples of the Unlock mode
local lastPad    -- was the gamepad interface on when we last looked
local guard = 0

ns.ROLLWIN_HEIGHT = S.HeightLimit(function() return ns.db end, "rollWinMax", 560, 200, 900,
    function() if ns.RollWindowPaint then ns.RollWindowPaint() end end)

local function now() return GetTime and GetTime() or 0 end

---- The game's own frames -----------------------------------------------------------------------

-- With the gamepad interface the game rolls in a frame of its own: there we leave everything as is.
local function gamepad()
    local on = InputUtil and InputUtil.IsGamepadUIEnabled
    if not on then return false end
    local ok, yes = pcall(on)
    return ok and yes == true
end

function ns.RollWindowOn() return ns.db ~= nil and ns.db.rollWindow == true and not ns.paused and not gamepad() end

-- The game's roll frames go into a holder nobody can see or hit. They stay shown for the game, so
-- its own code still opens and removes them, and they come back at once, as they are, in a fight too.
local holder
local kept = {}   -- frame -> { parent, strata, level }

local function hideGame()
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.SetParent and not kept[f] then
            if not holder then
                holder = CreateFrame("Frame", nil, UIParent)
                holder:SetSize(1, 1)
                holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
                holder:SetAlpha(0)
                holder:SetScale(0.01)
                if holder.SetClipsChildren then holder:SetClipsChildren(true) end
            end
            kept[f] = { f:GetParent() or UIParent, f:GetFrameStrata(), f:GetFrameLevel() }
            f:SetParent(holder)
        end
    end
end

local function showGame()
    for f, was in pairs(kept) do
        kept[f] = nil
        f:SetParent(was[1])
        if was[2] then f:SetFrameStrata(was[2]) end
        if was[3] then f:SetFrameLevel(was[3]) end
    end
end

---- The rolls ---------------------------------------------------------------------------------

local function readInfo(rollID)
    if not GetLootRollItemInfo then return nil end
    local icon, name, count, quality, bop, canNeed, canGreed, _, whyNeed, whyGreed, _, _, canTransmog =
        GetLootRollItemInfo(rollID)
    if not name then return nil end
    return { icon = icon, name = name, count = count, quality = quality, bop = bop, need = canNeed and true or false,
             greed = (canGreed or canTransmog) and true or false, transmog = canTransmog and true or false,
             whyNeed = whyNeed, whyGreed = whyGreed }
end

local function gameLeft(rollID)
    local ms = GetLootRollTimeLeft and GetLootRollTimeLeft(rollID)
    -- a roll that is over can answer with a huge number
    return type(ms) == "number" and ms > 0 and ms < 600000 and ms / 1000 or nil
end

-- A roll came: what the window needs beside the list of choices.
function ns.RollWindowStart(rollID, r)
    if not r or not ns.RollWindowOn() then return end
    r.rollID = rollID
    r.info = readInfo(rollID)
    local all = C_Loot and C_Loot.GetLootRollDuration and C_Loot.GetLootRollDuration(rollID)
    all = type(all) == "number" and all > 0 and all / 1000 or nil
    local left = gameLeft(rollID) or all or 60
    r.total = math.max(all or left, left, 1)
    r.ends = now() + left
end

-- Something chose for the player: our rule or a click. The game may still ask to confirm it.
function ns.RollAsked(rollID, choice)
    local r = ns.RollerData(rollID)
    if not r or not r.ends or r.closed then return end
    r.asked, r.askedAt, r.confirm = choice, now(), nil
end

-- The game asks first (binds on pickup): nothing is chosen until the player says yes.
function ns.RollConfirm(rollID)
    local r = ns.RollerData(rollID)
    if not r or r.over then return end
    if r.late then
        -- the question came after we took the click for the choice
        r.asked, r.late, r.closed = r.late, nil, nil
        local e = r.by[ns.RollerKey(ns.RollerMe()) or ""]
        if e then e.choice = "wait" end
    end
    if not r.asked then return end
    r.confirm, r.asked = r.asked, nil
    if ns.RollWindowOn() then ns.RollersPaint() end
end

-- The game closed the roll for the player: they chose, or the time ran out.
function ns.RollWindowClosed(rollID)
    local r = ns.RollerData(rollID)
    if not r or r.closed then return end
    r.closed = true
    local mine = r.asked or ((r.ends or 0) - now() > 1 and r.confirm) or nil
    r.asked, r.confirm = nil, nil
    local who = ns.RollerMe()
    if mine and who then ns.RollerNote(r, who, mine, nil, nil, nil, true) end
end

local function finish(r, winner)
    r.before = r.closed
    r.over, r.overAt, r.closed, r.winner = true, now(), true, winner
end

-- Another roll of the same item that fits.
local function twin(r, fits)
    local best
    for _, x in pairs(ns.RollerAll()) do
        if x ~= r and x.ends and x.id == r.id and fits(x) and (not best or x.at < best.at) then best = x end
    end
    return best
end

-- Somebody won it (who), or everybody passed (nil). The loot history (history) knows which roll it is, the
-- chat names only the item; each tells a win once. So with two of one item the chat can have ended the
-- wrong one: then the history puts it right.
function ns.RollWindowWon(r, who, history)
    if not r then return end
    local winner = ns.RollerKey(who)
    if not history then
        if not r.over then finish(r, winner); r.told = true end
        return
    end
    if r.history then return end
    if r.over then
        if r.winner ~= winner then
            local other, was = twin(r, function(x) return not x.over end), r.winner
            r.winner, r.told = winner, nil
            if other then finish(other, was); other.told = true end
        end
    else
        local wrong = twin(r, function(x) return x.over and not x.history and x.winner == winner end)
        if wrong then
            wrong.over, wrong.overAt, wrong.winner, wrong.told, wrong.closed = nil, nil, nil, nil, wrong.before
            r.told = true
        end
        finish(r, winner)
    end
    r.history = true
end

-- The winner from the loot chat, which names only the item: its oldest roll without a winner.
function ns.RollWinner(id, who)
    if not ns.RollWindowOn() then return end
    local best
    local winner = ns.RollerKey(who)
    for _, r in pairs(ns.RollerAll()) do
        if r.id == id and r.ends then
            if r.over then
                -- the loot history told this one a moment ago
                if r.history and not r.told and r.winner == winner and now() - r.overAt < 5 then
                    r.told = true
                    return
                end
            elseif not best or r.at < best.at then best = r end
        end
    end
    if best then
        ns.RollWindowWon(best, who)
        ns.RollersSoon()
    end
    return best
end

-- Forgets what is over; true when something changed.
local function tidy()
    local t, changed = now(), false
    local all = ns.RollerAll()
    for id, r in pairs(all) do
        if r.ends then
            if r.asked and t - r.askedAt > 1.5 and not r.closed then
                local asked = r.asked
                ns.RollWindowClosed(id)
                r.late, changed = asked, true
            end
            if not r.closed and t > r.ends + 1 and not gameLeft(id) then ns.RollWindowClosed(id); changed = true end
            if r.over and t > r.overAt + ns.ROLLWIN_LINGER or t > r.ends + ns.ROLLWIN_LATE and not r.over then
                all[id] = nil
                changed = true
            end
        end
    end
    return changed
end

---- What a card says --------------------------------------------------------------------------

-- What our rules say about a roll they left to the player: the choice and why.
function ns.RollAdvice(r)
    local i = r and r.info
    if not i then return nil end
    local link = r.link
    local rule, reason = ns.Decide(r.id, i.quality, i.bop, i.need, i.greed, link)
    if rule then return rule, reason end
    local gear = r.id and ns.IsGear(r.id)
    if i.need and gear and link and ns.Upgrade(link, r.id) then return "need", "upgrade" end
    if i.need and not gear then return "need", "fits" end
    if i.greed then return "greed", "nofit" end
    return "pass", "unusable"
end

-- Why a button is grey: the game's own sentence, else a plain one.
local function whyNot(i, choice)
    if choice == "pass" or i[choice] then return nil end
    local n = choice == "need" and i.whyNeed or i.whyGreed
    local text = n and _G["LOOT_ROLL_INELIGIBLE_REASON" .. tostring(n)]
    if type(text) ~= "string" or text:find("%%") then text = L.WHY_UNUSABLE end
    return L.RW_CANT:format(L["RULE_" .. choice:upper()], text)
end
ns.RollWhyNot = whyNot

local function word(choice) return ns.Text("RULE_" .. choice:upper()) end

local function mine(r)
    for _, e in pairs(r.by) do
        if e.self and e.choice and e.choice ~= "wait" then return e.choice end
    end
    return nil
end

-- The players of a card: everybody who chose, then the rest of the group as waiting until it is over.
local function players(r)
    local list = ns.RollerRows(r)
    if r.over then
        for i = #list, 1, -1 do if list[i].choice == "wait" then table.remove(list, i) end end
    elseif not r.sample then
        for _, m in ipairs(ns.RollerGroup()) do
            if not m.self and not (r.by[m.name] and r.by[m.name].choice) then
                list[#list + 1] = { name = m.name, class = m.class, choice = "wait" }
            end
        end
    end
    return list
end

-- A cell has room for the first name: the surname shows only where two share it (and in the tooltip).
local function cellName(e, list)
    local first = e.name:match("^(%S+) ")
    if not first then return e.name end
    for _, x in ipairs(list) do
        if x ~= e and (x.name == first or x.name:match("^(%S+) ") == first) then return e.name end
    end
    return first
end

local function left(r) return r.left or math.max(0, (r.ends or 0) - now()) end

local function rightText(r)
    local t = math.ceil(left(r))
    if r.over then
        if not r.winner then return L.RW_NONE end
        local e = r.by[r.winner]
        local text = e and e.self and L.LOG_YOU or L.RW_WON:format(r.winner)
        return e and e.roll and (text .. ", " .. e.roll) or text
    end
    local tail = t > 0 and L.RW_LEFT:format(t) or L.RW_RESULT
    local m = mine(r) or r.asked
    return m and (L.RW_YOU:format(word(m)) .. ", " .. tail) or tail
end

-- The cards in window order: { r, open }.
function ns.RollCards(rolls)
    local list = {}
    for _, r in pairs(rolls or ns.RollerAll()) do
        if r.ends then list[#list + 1] = { r = r, open = not r.closed and not r.asked and r.info ~= nil } end
    end
    table.sort(list, function(a, b)
        if a.open ~= b.open then return a.open end
        if a.open and a.r.ends ~= b.r.ends then return a.r.ends < b.r.ends end
        if a.r.at ~= b.r.at then return a.r.at < b.r.at end
        return (a.r.rollID or 0) < (b.r.rollID or 0)
    end)
    return list
end

-- A click on one of the three buttons.
function ns.RollPress(rollID, choice)
    local r = ns.RollerData(rollID)
    if not r or not r.info or r.closed or r.asked or not ns.RollWindowOn() then return false end
    if choice ~= "pass" and not r.info[choice] then return false end
    local roll, name = ns.ROLL[choice], choice
    if choice == "greed" and r.info.transmog then roll, name = ns.TRANSMOG, "transmog" end
    ns.RollAsked(rollID, name)
    RollOnLoot(rollID, roll)
    ns.RollersPaint()
    return true
end

---- The window --------------------------------------------------------------------------------

local function flat(p, layer, c, a)
    local t = p:CreateTexture(nil, layer)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end

local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local function itemTip(self)
    local r = self.card.r
    if not (r and GameTooltip and (r.link or r.rollID)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if not r.closed and r.rollID and GameTooltip.SetLootRollItem then GameTooltip:SetLootRollItem(r.rollID)
    elseif r.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(r.link) end
    GameTooltip:Show()
end

local function playersTip(self)
    local list = self.card.list
    if not (list and #list > 0 and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L.OPT_ROLLERS)
    for _, e in ipairs(list) do
        local extra = ns.RollerRight(e)
        local what = e.choice == "wait" and L.ROLLERS_WAIT or word(e.choice)
        if e.choice ~= "wait" and extra ~= "" then what = what .. ", " .. extra end
        GameTooltip:AddDoubleLine(ns.RollerHex(e.class) .. (e.self and L.YOU or e.name) .. "|r", what)
    end
    GameTooltip:Show()
end

local function makeBase(size)
    local c = CreateFrame("Frame", nil, win.scroll.sheet)
    c:SetWidth(CARD_W)
    S.Box(c, S.SURFACE, S.CARD_EDGE, S.R_LG)
    c.icon = S.IconBox(c, size)
    c.hit = CreateFrame("Button", nil, c)
    c.hit.card = c
    c.hit:SetAllPoints(c.icon)
    c.hit:SetScript("OnEnter", itemTip)
    c.hit:SetScript("OnLeave", hideTip)
    c.hit:SetScript("OnClick", function(self)
        local link = self.card.r and self.card.r.link
        if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end)
    c.cells = {}
    c.group = CreateFrame("Frame", nil, c)
    c.group.card = c
    c.group:SetWidth(CARD_W - 20)
    c.group:EnableMouse(true)
    c.group:SetScript("OnEnter", playersTip)
    c.group:SetScript("OnLeave", hideTip)
    win.scroll:Wheel(c)
    win.scroll:Wheel(c.hit)
    win.scroll:Wheel(c.group)
    return c
end

local function makeCell(c, i)
    local f = {}
    f.x, f.y = ((i - 1) % COLS) * CELL_W, math.floor((i - 1) / COLS) * CELL_H
    f.icon = c.group:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(16, 16)
    f.icon:SetPoint("TOPLEFT", f.x, -f.y - 2)
    f.name = S.Text(c.group, 12)
    f.name:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.name:SetWordWrap(false)
    f.name:SetJustifyH("LEFT")
    f.right = S.Text(c.group, 12, S.MUTED)
    f.right:SetPoint("LEFT", f.name, "RIGHT", 6, 0)
    return f
end

-- Puts the players at height y of a card; returns the height they take.
local function paintPlayers(c, list, y)
    c.list = list
    local n = math.min(#list, ns.ROLLWIN_CELLS)
    c.group:SetShown(n > 0)
    for i = 1, math.max(n, #c.cells) do
        local e = i <= n and list[i] or nil
        local f = c.cells[i]
        if e and not f then f = makeCell(c, i); c.cells[i] = f end
        f.icon:SetShown(e ~= nil)
        f.name:SetShown(e ~= nil)
        f.right:SetShown(e ~= nil)
        if e then
            local rest = i == ns.ROLLWIN_CELLS and #list - n + 1 or 0
            local right = rest > 1 and "" or e.roll and tostring(e.roll) or e.spec == "main" and L.RW_MAIN
                or e.spec == "off" and L.RW_OFF or ""
            f.right:SetText(right)
            f.icon:SetShown(rest <= 1)
            ns.RollerIcon(f.icon, e.choice)
            f.name:SetText(rest > 1 and L.MORE:format(rest) or ns.RollerHex(e.class) .. (e.self and L.YOU or cellName(e, list)) .. "|r")
            f.name:SetWidth(0)
            local room = CELL_W - 22 - 4 - (right ~= "" and (tonumber(f.right:GetStringWidth()) or 0) + 6 or 0)
            local w = tonumber(f.name:GetStringWidth()) or 0
            if w > room then f.name:SetWidth(room) end
        end
    end
    if n == 0 then return 0 end
    c.group:ClearAllPoints()
    c.group:SetPoint("TOPLEFT", 10, -y)
    local h = math.ceil(n / COLS) * CELL_H
    c.group:SetHeight(h)
    return h
end

local function makeOpen()
    local c = makeBase(38)
    c.icon:SetPoint("TOPLEFT", 10, -9)
    c.time = S.Text(c, 13, S.TEXT, nil, "bold")
    c.time:SetPoint("TOPRIGHT", -10, -10)
    c.name = S.Text(c, 14, S.TEXT, nil, "bold")
    c.name:SetPoint("TOPLEFT", 58, -10)
    c.name:SetPoint("RIGHT", c.time, "LEFT", -8, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.advice = S.Text(c, 12, S.MUTED)
    c.advice:SetPoint("TOPLEFT", 58, -30)
    c.advice:SetPoint("RIGHT", -10, 0)
    c.advice:SetJustifyH("LEFT")
    c.advice:SetWordWrap(false)
    local track = flat(c, "ARTWORK", { 1, 1, 1 }, 0.08)
    track:SetPoint("TOPLEFT", 10, -54)
    track:SetSize(CARD_W - 20, 4)
    c.bar = flat(c, "OVERLAY", S.FILL)
    c.bar:SetPoint("TOPLEFT", 10, -54)
    c.bar:SetHeight(4)
    c.buttons = {}
    local w = (CARD_W - 20 - 12) / 3
    for i, choice in ipairs(ORDER) do
        local b = S.Button(c, w, 32)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * (w + 6), -66)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(18, 18)
        b.icon:SetPoint("LEFT", 8, 0)
        b.textPad = 28
        b.text:SetPoint("LEFT", 28, 0)
        b:SetScript("OnClick", function()
            -- a click meant for the card that stood here a moment ago
            if c.r and now() >= guard then ns.RollPress(c.r.rollID, choice) end
        end)
        win.scroll:Wheel(b)
        c.buttons[choice] = b
    end
    c.why = S.Text(c, 12, S.WARN)
    c.why:SetPoint("TOPLEFT", 10, -104)
    c.why:SetWidth(CARD_W - 20)
    c.why:SetJustifyH("LEFT")
    return c
end

local function makeDone()
    local c = makeBase(24)
    c.icon:SetPoint("TOPLEFT", 10, -7)
    c.right = S.Text(c, 12, S.MUTED)
    c.right:SetPoint("TOPRIGHT", -10, -12)
    c.right:SetJustifyH("RIGHT")
    c.name = S.Text(c, 13)
    c.name:SetPoint("TOPLEFT", 42, -11)
    c.name:SetPoint("RIGHT", c.right, "LEFT", -8, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    return c
end

local function itemName(r)
    local i = r.info
    local text = i and i.name or "..."
    if i and i.count and i.count > 1 then text = text .. " x" .. i.count end
    return S.QualityHex(i and i.quality or 1) .. text .. "|r"
end

local function paintTime(c)
    local t = left(c.r)
    local low = t < ns.ROLLWIN_LOW
    local col = low and S.WARN or S.TEXT
    c.time:SetText(L.RW_SEC:format(math.ceil(t)))
    c.time:SetTextColor(col[1], col[2], col[3], 1)
    local fill = low and S.WARN or S.FILL
    c.bar:SetVertexColor(fill[1], fill[2], fill[3], 1)
    c.bar:SetWidth(math.max(1, (CARD_W - 20) * math.min(1, t / (c.r.total or 60))))
end

local function paintOpen(c, r)
    local i = r.info
    c.icon:SetIcon(i.icon)
    c.name:SetText(itemName(r))
    local best, reason = ns.RollAdvice(r)
    if r.sample then best, reason = r.best, r.reason end
    c.advice:SetText(best and L.RW_ADVICE:format(S.Emph(word(best == "greed" and i.transmog and "transmog" or best)),
        reason == "nofit" and L.RW_NOFIT or ns.Text("WHY_" .. reason:upper())) or "")
    for _, choice in ipairs(ORDER) do
        local b = c.buttons[choice]
        local shown = choice == "greed" and i.transmog and "transmog" or choice
        ns.RollerIcon(b.icon, shown)
        b.text:SetText(word(shown))
        b.kind = choice == best and "primary" or "normal"
        b:SetEnabled(choice == "pass" or i[choice])
        b.icon:SetAlpha(b:IsEnabled() and 1 or 0.4)
    end
    paintTime(c)
    local h = 104
    local why = whyNot(i, "need") or whyNot(i, "greed")
    c.why:SetShown(why ~= nil)
    if why then
        c.why:SetText(why)
        h = h + math.max(14, math.ceil(tonumber(c.why:GetStringHeight()) or 14)) + 6
    end
    return h + paintPlayers(c, players(r), h) + 6
end

local function paintDone(c, r)
    c.icon:SetIcon(r.info and r.info.icon)
    c.name:SetText(itemName(r))
    local col = r.winner and S.GOOD or S.MUTED
    c.right:SetText(rightText(r))
    c.right:SetTextColor(col[1], col[2], col[3], 1)
    if not r.over then paintPlayers(c, {}, 38); return 38 end
    local h = paintPlayers(c, players(r), 38)
    return 38 + (h > 0 and h + 6 or 0)
end

local function place()
    if not win then return end
    win:ClearAllPoints()
    local p = ns.db and ns.db.rollWinPoint
    if p then win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else win:SetPoint("TOP", UIParent, "TOP", 0, -120) end
end
ns.PlaceRollWindow = place

local function build()
    win = CreateFrame("Frame", "GulliLootRolls", UIParent)
    win:SetFrameStrata("HIGH")
    win:SetSize(WIDTH, HEAD_H + 60)
    win:EnableMouse(true)
    S.HudPanel(win)
    win.title = S.Text(win, 14, S.GOLD, nil, "bold")
    win.title:SetPoint("TOPLEFT", 12, -10)
    win.title:SetText(L.RW_TITLE)
    win.counts = S.Text(win, 12, S.MUTED)
    win.counts:SetPoint("LEFT", win.title, "RIGHT", 10, 0)
    win.scroll = S.HudScroll(win, { step = 40 })
    win.scroll.clip:SetPoint("TOPLEFT", 0, -HEAD_H)
    win.scroll.clip:SetPoint("TOPRIGHT", 0, -HEAD_H)
    win.open, win.done = {}, {}
    S.Mover(win, { label = L.OPT_ROLLWINDOW, hint = L.TIP_MOVE, height = ns.ROLLWIN_HEIGHT,
        save = function(p, rp, x, y) ns.db.rollWinPoint = { p, rp, x, y } end,
        reset = function() ns.db.rollWinPoint = nil; place() end })
    local wait, slow = 0, 0
    win:SetScript("OnUpdate", function(_, dt)
        wait, slow = wait + (dt or 0), slow + (dt or 0)
        if wait < 0.1 or sampling then return end
        wait = 0
        if slow >= 0.5 then
            slow = 0
            if ns.RollWindowSync() then return end
            if tidy() then ns.RollersPaint(); return end
            for _, c in ipairs(win.done) do if c:IsShown() then c.right:SetText(rightText(c.r)) end end
        end
        for _, c in ipairs(win.open) do if c:IsShown() then paintTime(c) end end
    end)
    place()
    win:Hide()
end

function ns.RollWindowFrame()
    if not win then build() end
    return win
end

-- Draws the window, or hides it while no roll is on.
function ns.RollWindowPaint()
    local list = ns.RollWindowOn() and ns.RollCards() or {}
    -- a real roll wins over the samples of the Unlock mode: its time runs
    sampling = #list == 0 and samples ~= nil
    if sampling then list = ns.RollCards(samples) end
    if #list == 0 then
        if win then win:Hide() end
        return 0
    end
    if not win then build() end
    local was = win:IsShown()
    local nOpen, nDone, y, moved = 0, 0, 0, not was
    for _, e in ipairs(list) do
        local c, h
        if e.open then
            nOpen = nOpen + 1
            c = win.open[nOpen] or makeOpen()
            win.open[nOpen] = c
            if c.r ~= e.r or c.top ~= y then moved = true end
        else
            nDone = nDone + 1
            c = win.done[nDone] or makeDone()
            win.done[nDone] = c
        end
        c.r, c.top = e.r, y
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 8, -y)
        h = e.open and paintOpen(c, e.r) or paintDone(c, e.r)
        c:SetHeight(h)
        c:Show()
        y = y + h + GAP
    end
    for i = nOpen + 1, #win.open do win.open[i].r = nil; win.open[i]:Hide() end
    for i = nDone + 1, #win.done do win.done[i].r = nil; win.done[i]:Hide() end
    win.counts:SetText(L.RW_HEAD:format(S.Emph(tostring(nOpen)), S.Emph(tostring(#list))))
    local offset = win.scroll.offset
    local shown = win.scroll:Layout(y, math.max(120, ns.ROLLWIN_HEIGHT.get() - HEAD_H - 4))
    -- the window can hang by its middle or its bottom, so another height moves every button
    if moved or shown ~= win.shownH or offset ~= win.scroll.offset then guard = now() + ns.ROLLWIN_GUARD end
    win.shownH = shown
    win:SetHeight(HEAD_H + shown + 4)
    S.ApplyScale(win, (ns.db and ns.db.rollScale or 100) / 100)
    if not was then win:Show() end
    return nOpen, #list
end

-- The switch, a pause, a login: takes the game's frames away with the rolls that are on, or gives
-- them back at once.
function ns.ApplyRollWindow()
    lastPad = gamepad()
    local on = ns.RollWindowOn()
    local all = ns.RollerAll()
    if not on then
        showGame()
        for id, r in pairs(all) do
            if r.closed or not ns.RollersOn() then all[id] = nil end
        end
    else
        hideGame()
        local ids = GetActiveLootRollIDs and GetActiveLootRollIDs()
        for _, id in ipairs(type(ids) == "table" and ids or {}) do
            local r = all[id]
            if not r then
                r = ns.RollerStart(id)
                local who = ns.RollerMe()
                if who then ns.RollerNote(r, who, "wait", nil, nil, nil, true) end
            end
            if not r.ends then ns.RollWindowStart(id, r) end
        end
    end
    ns.RollersPaint()
end

-- The player can go to the gamepad interface and back at any time. We look when a roll starts and while the
-- window shows, and add nothing to the game's own list of listeners. True when it changed.
function ns.RollWindowSync()
    if not (ns.db and ns.db.rollWindow) or gamepad() == (lastPad or false) then return false end
    ns.ApplyRollWindow()
    return true
end

---- Unlock mode -------------------------------------------------------------------------------

local function sampleRolls()
    local t = now()
    local function p(name, class, choice, extra, self)
        return { name = name, class = class, choice = choice, self = self,
                 spec = type(extra) == "string" and extra or nil, roll = type(extra) == "number" and extra or nil }
    end
    local function by(...)
        local out = {}
        for _, e in ipairs({ ... }) do out[e.name] = e end
        return out
    end
    local me = ns.RollerMe() or "?"
    local _, class = ns.RollerAsk("player")
    return {
        { sample = true, at = t, ends = t + 14, left = 14, total = 60, best = "need", reason = "upgrade",
          info = { icon = "Interface\\Icons\\INV_Jewelry_Ring_36", name = L.RW_SAMPLE_RING, quality = 3, need = true, greed = true },
          by = by(p(L.SAMPLE_P2, "PALADIN", "need", "main"), p(L.SAMPLE_P3, "MAGE", "need", "off"),
                  p(L.SAMPLE_P1, "WARRIOR", "pass"), p(me, class, "wait", nil, true)) },
        { sample = true, at = t, ends = t + 22, left = 22, total = 60, closed = true,
          info = { icon = "Interface\\Icons\\INV_Misc_Gem_Ruby_01", name = L.SAMPLE_ITEM, quality = 2 },
          by = by(p(me, class, "greed", nil, true)) },
        { sample = true, at = t + 1, ends = t, left = 0, closed = true, over = true, overAt = t, winner = L.SAMPLE_P1,
          info = { icon = "Interface\\Icons\\INV_Belt_24", name = L.RW_SAMPLE_BELT, quality = 3 },
          by = by(p(L.SAMPLE_P1, "WARRIOR", "need", 91), p(L.SAMPLE_P2, "PALADIN", "need", 47),
                  p(L.SAMPLE_P3, "MAGE", "greed", 88), p(me, class, "pass", nil, true)) },
    }
end

function ns.MoveRollWindow(on)
    if not on and not moving then return end
    moving = on and true or false
    local w = ns.RollWindowFrame()
    samples = on and sampleRolls() or nil
    ns.RollWindowPaint()
    if w.SetMoving then w:SetMoving(on) end
end
