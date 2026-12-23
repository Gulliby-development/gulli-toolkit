-- Five tabs. Characters: the list on the left, the chosen one's card (its crafting cooldowns
-- under each profession) and what waits for it. Cooldowns: every character's crafting cooldowns
-- in groups (ready, within a day, later), each with its alert switch. Overview: every character
-- in one table, sorted by a click on a column head, with the money and this week. Reputation:
-- the factions against the characters. Settings: what counts as a task, and how to tell.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, tabs, filterTabs, pages = nil, nil, nil, {}
local chars, list, hide, forget, quietSw, head, sub, empty, note
local over, overHeads, gold, hiddenSw
local selected
local noteKey     -- the character the note box got its focus for
local sortCol, sortDesc = "name", false

local ICON = {
    CD = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    TRAINER = "Interface\\Icons\\INV_Misc_Book_09",
    PROF = "Interface\\Icons\\Trade_Tailoring",
    MAIL = "Interface\\Icons\\INV_Letter_15",
    EXPIRE = "Interface\\Icons\\INV_Letter_15",
    RESTED = "Interface\\Icons\\Spell_Nature_Sleep",
    REPAIR = "Interface\\Icons\\Trade_BlackSmithing",
    BAGS = "Interface\\Icons\\INV_Misc_Bag_08",
    AUCTION = "Interface\\Minimap\\Tracking\\Auctioneer",
    SKIPPED = "Interface\\Icons\\Ability_Stealth",
}
-- Each cooldown shows the icon of what it makes (ns.CRAFTS); a cooldown Gulli Craft Profit found
-- shows its recipe's icon from the game.
local function itemIcon(id)
    local get = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return get and get(id)
end
local TRANSMUTE_ICON = "Interface\\Icons\\Trade_Alchemy"
-- the head of a cooldown group that is no profession (ns.CRAFTS group)
local GROUP_ICON = { GROUP_LEGACY = "Interface\\Icons\\INV_Misc_Book_09" }
local function cdIcon(key)
    if key == "CD_TRANSMUTE" then return TRANSMUTE_ICON end
    for _, cr in ipairs(ns.CRAFTS) do
        if cr.key == key then
            if cr.icon then
                local spell = next(cr.spells)
                return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell)) or cr.icon
            end
            return itemIcon(cr.made or cr.item) or ICON.CD
        end
    end
    local rid = tonumber(key:match("^R(%d+)$") or "")
    local tex = rid and ((C_Spell and C_Spell.GetSpellTexture) and C_Spell.GetSpellTexture(rid)
        or (GetSpellTexture and GetSpellTexture(rid)))
    return tex or ICON.CD
end
ns.CdIcon = cdIcon

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or ""
end

-- How urgent a task is: what hurts when it waits red, what is ready to use green.
local TONE = { REPAIR = "BAD", BAGS = "BAD", EXPIRE = "BAD", CD = "GOOD", RESTED = "GOOD", SKIPPED = "MUTED" }
function ns.TaskColor(key)
    local t = TONE[key]
    return t and S[t] or S.TEXT
end

local function tip(owner, title, text, anchor)
    if not (GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
    GameTooltip:SetText(title or "", 1, 1, 1, 1, true)
    if text and text ~= "" then GameTooltip:AddLine(text, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
    GameTooltip:Show()
end
local function untip() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

-- A switch at the right edge with its label left of it, in a room of its own (never measured:
-- a font may still load when the window is built); returns the whole width.
local function labelLeft(sw, room)
    sw.label:ClearAllPoints()
    sw.label:SetPoint("RIGHT", sw, "LEFT", -8, 0)
    sw.label:SetWidth(room)
    sw.label:SetJustifyH("RIGHT")
    return room + 8 + 44
end

-- Two characters may share a first name (WoW Forever has surnames): a list shows the first
-- name alone only while it tells them apart.
local function label(entries)
    local names = {}
    for _, e in ipairs(entries) do
        local n = e.char.name or e.key
        names[n] = (names[n] or 0) + 1
    end
    for _, e in ipairs(entries) do
        local n = e.char.name
        e.label = (n and names[n] == 1) and n or (ns.Who(e.char) or e.key)
    end
    return entries
end

-- What a cooldown's row says: the time left in the plain colour (a cooldown that runs is the
-- normal state), "Ready" in green, and one that has waited a day or more says for how long.
local function cdValue(cd, now)
    if not cd.done then return ns.CdSpan(cd.ready - now) end
    if now - cd.ready >= ns.CD_LATE then
        return S.Hex(S.WARN) .. L.READY_FOR:format(ns.Span(now - cd.ready)) .. "|r"
    end
    return S.Hex(S.GOOD) .. L.READY_UP .. "|r"
end
ns.CdValue = cdValue

-- ---------- Characters ----------

-- A note still being typed is saved to the character it was typed for, never to the one
-- clicked next: the box keeps the focus when the player clicks elsewhere in the window.
local function commitNote()
    local key = noteKey
    noteKey = nil
    local c = key and ns.db.chars[key]
    if not (c and note) then return end
    local text = strtrim(note:GetText() or "")
    if text ~= (c.note or "") then ns.SetNote(key, text) end
end

-- Every way to choose a character goes through here.
local function choose(key)
    if note and note:HasFocus() then note:ClearFocus() end
    commitNote()
    selected = key
end

local function makeChar(r)
    S.NavRow(r)
    r.line:Hide()
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 12, 0)
    r.text:SetPoint("RIGHT", -30, 0)
    r.text:SetWordWrap(false)
    r.count = S.Badge(r)
    r.count:SetPoint("RIGHT", -8, 0)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self) choose(self:GetParent().entry.key); ns.Refresh() end)
end

local function fillChar(r, e)
    r.entry = e
    local who = e.label or ns.Who(e.char) or e.key
    local name = e.hidden and (S.Hex(S.FAINT) .. who .. "|r") or (classColor(e.char.class) .. who .. "|r")
    r.text:SetText(name .. " " .. S.Hex(S.MUTED) .. (e.char.level or "") ..
        (e.hidden and (" " .. L.HIDDEN_TAG) or "") .. "|r")
    -- a hidden character is out of sight: its tasks are not counted here
    local n = e.hidden and 0 or #ns.Tasks(e.char, nil, e.key)
    r.count:Set(n > 0 and tostring(n) or nil, S.Accent())
    r:SetSelected(e.key == selected)
end

-- A task row. Its cross (and a right click) takes that kind of task away for this character;
-- the last row counts what was taken away and brings it back.
local function makeRow(r)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 2, 0)
    r.close = S.Close(r, function(self)
        local t = self:GetParent().task
        if t and selected and not t.skipped then ns.SetSkip(selected, t.key, true) end
    end)
    r.close:SetPoint("RIGHT", -2, 0)
    r.close:HookScript("OnEnter", function(self) tip(self, L.TIP_SKIP, nil, "ANCHOR_LEFT") end)
    r.close:HookScript("OnLeave", untip)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.text:SetPoint("RIGHT", r.close, "LEFT", -6, 0)
    r.text:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetPoint("TOPLEFT")
    r.click:SetPoint("BOTTOMRIGHT", r.close, "BOTTOMLEFT", -2, 0)
    r.click:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.click:SetScript("OnClick", function(self, button)
        local t = self:GetParent().task
        if not (t and selected) then return end
        if t.skipped then ns.ClearSkip(selected)
        elseif button == "RightButton" then ns.SetSkip(selected, t.key, true) end
    end)
    r.click:SetScript("OnEnter", function(self)
        local t = self:GetParent().task
        if t and t.skipped then tip(self, t.text, L.TIP_SKIPPED) end
    end)
    r.click:SetScript("OnLeave", untip)
end

local function fillRow(r, task)
    r.task = task
    r.icon:SetIcon(task.icon or (task.cd and cdIcon(task.cd)) or ICON[task.key])
    r.text:SetText(task.text)
    r.text:SetTextColor(unpack(ns.TaskColor(task.key)))
    r.close:SetShown(not task.skipped)
end

-- The task list of a character with the row that counts the kinds taken away for it.
function ns.TaskRows(c, key, now)
    local tasks, skipped = ns.Tasks(c, now, key)
    local rows = {}
    for i, t in ipairs(tasks) do rows[i] = t end
    if (skipped or 0) > 0 then
        rows[#rows + 1] = { skipped = true, key = "SKIPPED", text = L.SKIPPED:format(skipped) }
    end
    return rows, #tasks
end

-- The facts of the character card: four tiles, the professions and the lines that only some
-- characters have. Each tile is { value, color, sub, frac }.
local HEARTH_ID = 6948
local TILE_ICON = {
    rested = "Interface\\Icons\\Spell_Nature_Sleep",
    money = "Interface\\Icons\\INV_Misc_Coin_01",
    played = "Interface\\Icons\\INV_Misc_PocketWatch_01",
}

-- A week's gain with its sign: green "+12g", red "-3g".
function ns.WeekText(copper)
    if copper >= 0 then return S.Hex(S.GOOD) .. "+|r" .. S.MoneyText(copper, true) end
    return S.Hex(S.BAD) .. "-|r" .. S.MoneyText(-copper, true)
end

local function realmMoney(c)
    for _, g in ipairs(ns.RealmGold()) do
        if g.realm == ns.Region(c.realm) then return g.money end
    end
end

-- Well Rested is a buff: its percent in the label shines in the rested bar's blue, so it reads
-- apart from the words beside it (its tooltip names the talent).
ns.BUFF_COLOR = { 0.45, 0.72, 1.00, 1 }
function ns.RestedLabelText(label, pct)
    local text = S.Upper(label) or ""
    if not pct then return text end
    local mark = pct .. "%"
    local a, b = text:find(mark, 1, true)
    if not a then return text end
    return text:sub(1, a - 1) .. S.Hex(ns.BUFF_COLOR) .. mark .. "|r" .. text:sub(b + 1)
end

-- A lockout's picture: the raid's own by its instance id, else by a word of its name in the
-- client's languages, else a key (a lockout is a door that stays shut).
ns.LOCK_ICONS = { [249] = "INV_Misc_Head_Dragon_01" }
ns.LOCK_WORDS = {
    { "INV_Misc_Head_Dragon_01", "onyx", "Оникс", "奥妮克希亚" },
    { "Spell_Nature_Tranquility", "hyjal", "Хиджал", "海加尔" },
    { "Spell_Shadow_Twilight", "barrow", "Курган", "кург", "墓穴" },
}
ns.LOCK_ICON = "INV_Misc_Key_14"
function ns.LockIcon(l)
    local name = type(l.name) == "string" and l.name or ""
    local path = l.id and ns.LOCK_ICONS[l.id]
    if not path then
        local low = ns.Game.Fold(name)
        for _, w in ipairs(ns.LOCK_WORDS) do
            for i = 2, #w do
                if low:find(w[i], 1, true) or name:find(w[i], 1, true) then path = w[1]; break end
            end
            if path then break end
        end
    end
    return "Interface\\Icons\\" .. (path or ns.LOCK_ICON)
end

function ns.CardInfo(c, key, now)
    now = now or time()
    local info = { extra = {}, profs = {} }
    if c.maxLevel then
        info.rested = { L.MAX_LEVEL, S.MUTED, "" }
    else
        local r = ns.RestedNow(c, now)
        local full = ns.RestedFullIn(c, now)
        local sub = (full and full > 0) and L.FULL_IN:format(ns.Span(full)) or L.RESTED_FULL
        local max = ns.RestedMax(c)
        local tone = ns.Tone("rested", r, max)
        -- "93% / 180%": what is there, then what it can hold, both as a share of a level
        local have, cap = math.floor(r * 100), math.floor(max * 100 + 0.5)
        info.rested = { have .. "%" .. S.Hex(S.MUTED) .. " / " .. cap .. "%|r", tone and S[tone] or S.TEXT, sub, r / max }
        info.restedOf = L.TIP_RESTED_NOW:format(have, cap)
    end
    local well
    info.restedLabel, well, info.restedBuff = ns.RestedLabel(c)
    if info.restedOf and well then info.restedTip = info.restedOf .. "\n\n" .. well
    else info.restedTip = info.restedOf or well end
    local total = realmMoney(c)
    -- Without copper, and the realm's total in whole gold, so both fit the tile. The realm's
    -- name is already in the card's head.
    info.money = { S.MoneyText(c.money, true), S.TEXT,
                   (total and total ~= (c.money or 0)) and L.REALM_MONEY:format(S.MoneyText(total >= 10000 and total - total % 10000 or total, true))
                   or "" }
    if c.hearth or c.bind then
        local ready = not c.hearth or c.hearth <= now
        info.hearth = { ready and L.READY_UP or ns.Span(c.hearth - now), ready and S.GOOD or S.TEXT, c.bind or "?" }
    else
        info.hearth = { "-", S.MUTED, "" }
    end
    local seen = key == ns.CharKey() and L.SEEN_NOW or L.SEEN_AGO:format(ns.Span(now - (c.t or now)))
    local played = ns.Played(c, key, now)
    info.played = { played and ns.Span(played) or "-", played and S.TEXT or S.MUTED, seen }
    -- The lines say only what the tiles, the professions and the task list do not: the next
    -- cooldown is under its profession, mail about to run out is a task.
    local expires = false
    for _, t in ipairs(ns.Tasks(c, now, key)) do if t.key == "EXPIRE" then expires = true end end
    if not expires and c.mailUntil and c.mailUntil > now then
        info.extra[#info.extra + 1] = L.MAIL_LINE:format(c.mailItems or 0, ns.Span(c.mailUntil - now))
    end
    if (c.cod or 0) > 0 then info.extra[#info.extra + 1] = L.COD_LINE:format(c.cod) end
    local a = c.auctions
    if a and ((a.active or 0) > 0 or (a.sold or 0) > 0) then
        local parts = {}
        if a.active > 0 then
            parts[#parts + 1] = (a.ends and a.ends > now) and L.AUCTIONS_ON:format(a.active, ns.Span(a.ends - now))
                or L.AUCTIONS_ENDED:format(a.active)
        end
        if a.sold > 0 then parts[#parts + 1] = L.AUCTIONS_SOLD:format(a.sold, S.MoneyText(a.money, true)) end
        info.extra[#info.extra + 1] = L.AUCTIONS:format(table.concat(parts, ", "))
    end
    local wk = ns.WeekGain(c, now)
    if wk and wk ~= 0 then info.extra[#info.extra + 1] = L.WEEK_LINE:format(ns.WeekText(wk)) end
    -- The lockouts as chips of their own under the tiles, the one that resets first first.
    info.locks = {}
    for _, l in ipairs(c.lockouts or {}) do
        if type(l) == "table" and type(l.name) == "string" and type(l.til) == "number" and l.til > now then
            info.locks[#info.locks + 1] = { name = l.name, left = l.til - now, icon = ns.LockIcon(l),
                done = l.done, of = (l.of or 0) > 0 and l.of or nil }
        end
    end
    table.sort(info.locks, function(a, b) return a.left < b.left end)
    -- Each cooldown under its profession; one whose profession is not known comes last.
    local cds, placed = ns.Cooldowns(c, now), {}
    for _, p in ipairs(c.profs or {}) do
        local cap = p.cap or 0
        -- A rank that is full waits for the trainer: yellow, like the task.
        local full = cap > 0 and cap < 300 and (p.skill or 0) >= cap
        local mine = {}
        for _, cd in ipairs(cds) do
            if cd.prof == p.name and not placed[cd.key] then mine[#mine + 1] = cd; placed[cd.key] = true end
        end
        info.profs[#info.profs + 1] = { name = p.name, icon = p.icon, skill = p.skill or 0, cap = cap,
            frac = cap > 0 and (p.skill or 0) / cap or 0, color = full and S.WARN or S.Accent(), full = full,
            cds = mine }
    end
    -- A cooldown of no profession (a Legacy talent) stands under a head of its group.
    local rest, groups = {}, {}
    for _, cd in ipairs(cds) do
        local group = not placed[cd.key] and ns.CD_GROUP[cd.key]
        if group then
            if not groups[group] then
                groups[group] = { name = L[group], icon = GROUP_ICON[group] or ICON.CD, head = true, cds = {} }
                info.profs[#info.profs + 1] = groups[group]
            end
            table.insert(groups[group].cds, cd)
            placed[cd.key] = true
        end
    end
    for _, cd in ipairs(cds) do if not placed[cd.key] then rest[#rest + 1] = cd end end
    if #rest > 0 then info.profs[#info.profs + 1] = { name = L.TAB_CDS, icon = ICON.CD, cds = rest, only = true } end
    return info
end

local tiles, extra, top, profCard, profRows, taskCard, cols, locksBox
-- Lockout chips: three in a row, as many rows as the character has lockouts.
local LOCK_H, LOCK_COLS, LOCK_GAP, LOCK_HEAD = 42, 3, 8, 30
local lockChips, lockCount = {}, 0
local function lockChip(i)
    local t = lockChips[i]
    if t then return t end
    t = CreateFrame("Frame", nil, locksBox)
    S.Box(t, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(t, S.R_LG)
    t.icon = S.IconBox(t, 26)
    t.icon:SetPoint("LEFT", 8, 0)
    t.name = S.Text(t, 12)
    t.name:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 8, 1)
    t.name:SetPoint("RIGHT", -8, 0)
    t.name:SetJustifyH("LEFT")
    t.name:SetWordWrap(false)
    t.sub = S.Text(t, 12, S.MUTED)
    t.sub:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 8, -1)
    t.sub:SetPoint("RIGHT", -8, 0)
    t.sub:SetJustifyH("LEFT")
    t.sub:SetWordWrap(false)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self)
        if not self.lock then return end
        local l = self.lock
        local text = L.LOCK_RESET:format(ns.SpanExact and ns.SpanExact(l.left) or ns.Span(l.left))
        if l.of then text = text .. "\n" .. L.LOCK_BOSSES:format(l.done or 0, l.of) end
        tip(self, l.name, text)
    end)
    t:SetScript("OnLeave", untip)
    lockChips[i] = t
    return t
end
local function placeLocks()
    local w = tonumber(locksBox:GetWidth()) or 0
    if w <= 0 then return end
    local cw = math.floor((w - (LOCK_COLS - 1) * LOCK_GAP) / LOCK_COLS)
    for i = 1, lockCount do
        local t = lockChips[i]
        local col, line = (i - 1) % LOCK_COLS, math.floor((i - 1) / LOCK_COLS)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", col * (cw + LOCK_GAP), -(LOCK_HEAD + line * (LOCK_H + 6)))
        t:SetSize(cw, LOCK_H)
    end
end
-- Shows the lockouts and gives the room they take.
local function fillLocks(locks)
    lockCount = #locks
    for i, l in ipairs(locks) do
        local t = lockChip(i)
        t.lock = l
        t.icon:SetIcon(l.icon)
        t.name:SetText(l.name)
        local sub = S.Hex(S.TEXT) .. ns.Span(l.left) .. "|r"
        if l.of then
            local all = (l.done or 0) >= l.of
            sub = sub .. S.DOT .. S.Hex(all and S.GOOD or S.MUTED) .. (l.done or 0) .. "/" .. l.of .. "|r"
        end
        t.sub:SetText(sub)
        t:Show()
    end
    for i = lockCount + 1, #lockChips do lockChips[i]:Hide(); lockChips[i].lock = nil end
    locksBox.head:SetShown(lockCount > 0)
    local rows = math.ceil(lockCount / LOCK_COLS)
    local h = rows > 0 and (LOCK_HEAD + rows * LOCK_H + (rows - 1) * 6) or 1
    locksBox:SetHeight(h)
    placeLocks()
    return rows > 0 and h or 0
end
-- The task list takes what is left under the professions, or under the card without them.
local function placeTasks(withProfs)
    taskCard:ClearAllPoints()
    taskCard:SetPoint("TOPLEFT", withProfs and profCard or top, "BOTTOMLEFT", 0, -S.GAP)
    taskCard:SetPoint("BOTTOMRIGHT")
end
local PROF_MAX, PROF_H, CD_H = 16, 26, 22
-- The head is two lines: the name with the alert switch, then the facts with the note box.
local TILE_H, HEAD_H = 80, 58

local function fillCard(c)
    local info = ns.CardInfo(c, selected)
    tiles.rested:Set(info.rested[1], info.rested[2], info.rested[3], info.rested[4], { 0.36, 0.55, 0.88, 1 })
    tiles.rested.label:SetText(ns.RestedLabelText(info.restedLabel, info.restedBuff))
    tiles.rested.tipText = info.restedTip
    tiles.money:Set(info.money[1], nil, info.money[3])
    tiles.hearth.icon:SetIcon(itemIcon(HEARTH_ID))
    tiles.hearth:Set(info.hearth[1], info.hearth[2], info.hearth[3])
    tiles.played:Set(info.played[1], info.played[2], info.played[3])
    local locksH = fillLocks(info.locks)
    extra:SetText(table.concat(info.extra, "\n"))
    local lines = #info.extra
    top:Fit(HEAD_H + 10 + TILE_H + locksH + (lines > 0 and (8 + lines * 16) or 0))
    -- Each profession with its cooldowns under it, in two columns so the tasks keep their room.
    local groups, total = {}, 0
    for _, p in ipairs(info.profs) do
        local g = { h = 0 }
        if not p.only then g[#g + 1] = { prof = p }; g.h = PROF_H end
        for _, cd in ipairs(p.cds or {}) do g[#g + 1] = { cd = cd }; g.h = g.h + CD_H end
        if #g > 0 then groups[#groups + 1] = g; total = total + g.h end
    end
    local half, lh, rh = math.ceil(total / 2), 0, 0
    for _, g in ipairs(groups) do
        if rh == 0 and (lh == 0 or lh + g.h <= half) then g.col, g.y = 1, lh; lh = lh + g.h
        else g.col, g.y = 2, rh; rh = rh + g.h end
    end
    local wide = rh == 0
    cols[1]:ClearAllPoints()
    cols[1]:SetPoint("TOPLEFT")
    if wide then cols[1]:SetPoint("TOPRIGHT") else cols[1]:SetPoint("TOPRIGHT", profCard.body, "TOP", -12, 0) end
    local n, now = 0, time()
    for _, g in ipairs(groups) do
        local y = g.y
        for _, line in ipairs(g) do
            n = n + 1
            local r = profRows[n]
            if not r then break end
            r:Show()
            local col = cols[g.col]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", col, "RIGHT")
            local p, cd = line.prof, line.cd
            r.bar:SetShown(p ~= nil and not p.head)
            r.tipName, r.tipValue = nil, nil
            if p then
                r:SetHeight(PROF_H)
                r.icon:SetShown(true); r.small:SetShown(false)
                r.icon:SetIcon(p.icon)
                r.value:SetWidth(70)
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", 32, 0)
                r.name:SetWidth(110)
                r.name:SetText(p.name)
                r.name:SetTextColor(unpack(S.TEXT))
                if p.head then
                    r.value:SetText("")
                else
                    r.bar:Set(p.frac, p.color)
                    r.value:SetText(p.full and (S.Hex(S.WARN) .. p.skill .. "/" .. p.cap .. "|r")
                        or (p.skill .. S.Hex(S.MUTED) .. "/" .. p.cap .. "|r"))
                end
                y = y + PROF_H
            else
                r:SetHeight(CD_H)
                r.icon:SetShown(false); r.small:SetShown(true)
                r.small:SetIcon(cdIcon(cd.key))
                -- only "Ready for 2 d" is long; the name keeps the rest of the row
                r.value:SetWidth(cd.done and now - cd.ready >= ns.CD_LATE and 124 or 80)
                r.tipName, r.tipValue = cd.name, cdValue(cd, now)
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", 54, 0)
                r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
                r.name:SetText(cd.name)
                r.name:SetTextColor(unpack(S.MUTED))
                r.value:SetText(cdValue(cd, now))
                y = y + CD_H
            end
        end
    end
    for i = n + 1, PROF_MAX do profRows[i]:Hide() end
    n = math.min(n, PROF_MAX)
    local y = math.max(lh, rh)
    profCard:SetShown(n > 0)
    if n > 0 then profCard:Fit(y) end
    placeTasks(n > 0)
end

local function refreshChars()
    local all = label(ns.Chars(true))
    -- the chosen one is always a character of the list as it is filtered now
    local found = false
    for _, e in ipairs(all) do if e.key == selected then found = true end end
    if not found then selected = all[1] and all[1].key end
    chars:SetData(all)
    local c = selected and ns.db.chars[selected]
    local rows, tasks = {}, 0
    if c then rows, tasks = ns.TaskRows(c, selected) end
    list:SetData(rows)
    if c then
        head:SetText(classColor(c.class) .. (ns.Who(c) or selected) .. "|r  " .. S.Hex(S.MUTED) .. (c.level or "") .. "|r")
        local fac = c.faction == "Horde" and "|cffe0503c" or c.faction == "Alliance" and "|cff4a8ef0" or nil
        local parts = {}
        if c.ilvl then parts[#parts + 1] = L.ILVL:format(c.ilvl) end
        if ns.Region(c.realm) then parts[#parts + 1] = ns.Region(c.realm) end
        if fac then parts[#parts + 1] = fac .. (ns.Text("FACTION_" .. c.faction) or c.faction) .. "|r" end
        sub:SetText(table.concat(parts, S.DOT))
        if not note:HasFocus() then note:SetText(c.note or "") end
        fillCard(c)
    else
        head:SetText("")
        sub:SetText("")
        note:SetText("")
        extra:SetText("")
        fillLocks({})
        profCard:Hide()
        placeTasks(false)
    end
    for _, t in pairs(tiles) do t:SetShown(c ~= nil) end
    note:SetShown(c ~= nil)
    empty:SetShown(c ~= nil and #rows == 0)
    empty:Set(L.NOTHING)
    local me = selected == ns.CharKey()
    local isHidden = selected ~= nil and ns.db.hidden[selected] == true
    hide:SetEnabled(c ~= nil and not me)
    hide:SetText(isHidden and L.SHOW_CHAR or L.HIDE_CHAR)
    forget:SetEnabled(c ~= nil and not me)
    quietSw:SetShown(c ~= nil)
    if c then quietSw:SetChecked(ns.AlertsOn(selected)) end
    return tasks
end

local function makeProf(parent, i)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(PROF_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * PROF_H)
    r:SetPoint("RIGHT")
    r.icon = S.IconBox(r, 22)
    r.icon:SetPoint("LEFT")
    r.small = S.IconBox(r, 18) -- a cooldown under its profession
    r.small:SetPoint("LEFT", 30, 0)
    r.name = S.Text(r, 12)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.value = S.Text(r, 12)
    r.value:SetPoint("RIGHT")
    r.value:SetWidth(70)
    r.value:SetJustifyH("RIGHT")
    r.value:SetWordWrap(false)
    r.bar = S.Progress(r, 6)
    r.bar:SetPoint("LEFT", r, "LEFT", 150, 0)
    r.bar:SetPoint("RIGHT", r.value, "LEFT", -10, 0)
    -- a cooldown's name may be cut in a narrow column: its tooltip has it whole
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self) if self.tipName then tip(self, self.tipName, self.tipValue) end end)
    r:SetScript("OnLeave", untip)
    return r
end

local function buildChars(page)
    local left = S.Card(page)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(200)
    hide = S.Ghost(S.Button(left.body, 1, 30))
    hide:SetPoint("BOTTOMLEFT")
    hide:SetPoint("BOTTOMRIGHT")
    hide:SetScript("OnClick", function()
        if selected then ns.SetHidden(selected, not ns.db.hidden[selected]) end
    end)
    -- the character played cannot be hidden: the button says why
    if hide.SetMotionScriptsWhileDisabled then hide:SetMotionScriptsWhileDisabled(true) end
    hide:HookScript("OnEnter", function(self)
        if selected ~= nil and selected == ns.CharKey() then tip(self, L.HIDE_CHAR, L.TIP_HIDE_ME) end
    end)
    hide:HookScript("OnLeave", untip)
    -- Forget asks first (ns.AskForget): it removes everything Chores saved of the character.
    forget = S.Ghost(S.Button(left.body, 1, 30))
    forget:SetPoint("BOTTOMLEFT", hide, "TOPLEFT", 0, 4)
    forget:SetPoint("BOTTOMRIGHT", hide, "TOPRIGHT", 0, 4)
    forget:SetText(L.FORGET_CHAR)
    forget.text:SetTextColor(S.BAD[1], S.BAD[2], S.BAD[3], 1)
    forget:SetScript("OnClick", function() if selected then ns.AskForget(selected) end end)
    if forget.SetMotionScriptsWhileDisabled then forget:SetMotionScriptsWhileDisabled(true) end
    forget:HookScript("OnEnter", function(self)
        tip(self, L.FORGET_CHAR, selected == ns.CharKey() and L.TIP_FORGET_ME or L.TIP_FORGET)
    end)
    forget:HookScript("OnLeave", untip)
    chars = S.List(left.body, 32, makeChar, fillChar)
    chars:SetPoint("TOPLEFT")
    chars:SetPoint("BOTTOMRIGHT", -10, 74)

    top = S.Card(page)
    top:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    top:SetPoint("TOPRIGHT")
    top:Fit(HEAD_H + 10 + TILE_H)
    -- the chosen character's alerts, on or off: beside its name, so it reads as its own
    quietSw = S.SwitchLabel(top.body, L.CHAR_ALERTS, function() return selected ~= nil and ns.AlertsOn(selected) end,
        function(v) if selected then ns.SetQuiet(selected, not v) end end, 200)
    local sw = labelLeft(quietSw, 250)
    quietSw:SetPoint("TOPRIGHT")
    quietSw:HookScript("OnEnter", function(self) tip(self, L.CHAR_ALERTS, L.TIP_CHAR_ALERTS, "ANCHOR_LEFT") end)
    quietSw:HookScript("OnLeave", untip)
    head = S.Text(top.body, 16)
    head:SetPoint("TOPLEFT", 0, -4)
    head:SetPoint("TOPRIGHT", -(sw + 12), -4)
    head:SetJustifyH("LEFT")
    head:SetWordWrap(false)
    sub = S.Text(top.body, 12, S.MUTED)
    sub:SetPoint("TOPLEFT", 0, -36)
    sub:SetPoint("TOPRIGHT", -232, -36)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    note = S.Edit(top.body, 220, 28)
    note:SetPoint("TOPRIGHT", 0, -30)
    note:SetJustifyH("LEFT")
    S.Placeholder(note, L.NOTE_HINT)
    note:SetScript("OnEditFocusGained", function(self) S.SetBorder(self, S.Accent()); noteKey = selected end)
    note:SetScript("OnEditFocusLost", function(self) S.SetBorder(self, S.EDGE); commitNote() end)
    note:SetScript("OnEnterPressed", function(self) self:ClearFocus(); commitNote() end)
    local row = CreateFrame("Frame", nil, top.body)
    row:SetPoint("TOPLEFT", 0, -(HEAD_H + 10))
    row:SetPoint("TOPRIGHT", 0, -(HEAD_H + 10))
    row:SetHeight(TILE_H)
    tiles = {
        rested = S.InfoTile(row, L.TILE_RESTED, TILE_ICON.rested),
        money = S.InfoTile(row, L.TILE_MONEY, TILE_ICON.money),
        hearth = S.InfoTile(row, L.TILE_HEARTH, itemIcon(HEARTH_ID)),
        played = S.InfoTile(row, L.TILE_PLAYED, TILE_ICON.played),
    }
    -- Well Rested: its rank's speed and cap
    tiles.rested:EnableMouse(true)
    tiles.rested:SetScript("OnEnter", function(self)
        if self.tipText then tip(self, L.TILE_RESTED, self.tipText) end
    end)
    tiles.rested:SetScript("OnLeave", untip)
    local order = { tiles.rested, tiles.money, tiles.hearth, tiles.played }
    local function layout()
        local w = tonumber(row:GetWidth()) or 0
        if w <= 0 then return end
        local tw = math.floor((w - 3 * 8) / 4)
        for i, t in ipairs(order) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * (tw + 8), 0)
            t:SetSize(tw, TILE_H)
        end
    end
    row:SetScript("OnSizeChanged", layout)
    for i, t in ipairs(order) do t:SetPoint("TOPLEFT", (i - 1) * 145, 0); t:SetSize(137, TILE_H) end
    layout()
    locksBox = CreateFrame("Frame", nil, top.body)
    locksBox:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
    locksBox:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", 0, 0)
    locksBox:SetHeight(1)
    locksBox.head = S.Text(locksBox, 12, S.GOLD_DIM, nil, "bold")
    locksBox.head:SetPoint("TOPLEFT", 0, -10)
    locksBox.head:SetPoint("RIGHT")
    locksBox.head:SetJustifyH("LEFT")
    locksBox.head:SetWordWrap(false)
    locksBox.head:SetText(S.Upper(L.LOCKS_HEAD) or "")
    locksBox:SetScript("OnSizeChanged", function() placeLocks() end)
    extra = S.Text(top.body, 12, S.MUTED)
    extra:SetPoint("TOPLEFT", locksBox, "BOTTOMLEFT", 0, -8)
    extra:SetPoint("RIGHT")
    extra:SetJustifyH("LEFT")
    extra:SetJustifyV("TOP")
    extra:SetSpacing(3)

    profCard = S.Card(page, L.SEC_PROFS)
    profCard:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -S.GAP)
    profCard:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -S.GAP)
    cols = {}
    for i = 1, 2 do cols[i] = CreateFrame("Frame", nil, profCard.body); cols[i]:SetHeight(1) end
    cols[2]:SetPoint("TOPLEFT", profCard.body, "TOP", 12, 0)
    cols[2]:SetPoint("TOPRIGHT")
    profRows = {}
    for i = 1, PROF_MAX do profRows[i] = makeProf(profCard.body, i) end
    profCard:Fit(PROF_H)

    taskCard = S.Card(page)
    placeTasks(true)
    local right = taskCard
    list = S.List(right.body, 34, makeRow, fillRow)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT", -10, 0)
    empty = S.Empty(right.body)
end

-- The question before Forget: a card over the window with Yes and No, built at its first use.
local ask
function ns.AskForget(key)
    local c = key and ns.db.chars[key]
    if not c or key == ns.CharKey() or not frame then return false end
    if not ask then
        ask = CreateFrame("Frame", nil, frame)
        ask:SetAllPoints(frame)
        ask:SetFrameLevel((tonumber(frame:GetFrameLevel()) or 1) + 50)
        ask:EnableMouse(true) -- the window under it takes no click meanwhile
        local veil = ask:CreateTexture(nil, "BACKGROUND")
        veil:SetAllPoints()
        veil:SetColorTexture(0, 0, 0, 0.55)
        local card = CreateFrame("Frame", nil, ask)
        card:SetSize(400, 180)
        card:SetPoint("CENTER")
        S.Box(card, S.SOLID, S.EDGE, S.R_XL)
        ask.title = S.Text(card, 16, S.GOLD, nil, "bold")
        ask.title:SetPoint("TOPLEFT", 18, -18)
        ask.title:SetPoint("TOPRIGHT", -18, -18)
        ask.title:SetJustifyH("LEFT")
        ask.title:SetWordWrap(false)
        ask.text = S.Text(card, 12, S.MUTED)
        ask.text:SetPoint("TOPLEFT", ask.title, "BOTTOMLEFT", 0, -10)
        ask.text:SetPoint("RIGHT", -18, 0)
        ask.text:SetJustifyH("LEFT")
        ask.text:SetJustifyV("TOP")
        ask.text:SetSpacing(2)
        ask.yes = S.Danger(S.Button(card, 150, 30))
        ask.yes:SetPoint("BOTTOMRIGHT", -18, 16)
        ask.yes:SetText(L.FORGET_YES)
        ask.no = S.Button(card, 120, 30)
        ask.no:SetPoint("RIGHT", ask.yes, "LEFT", -8, 0)
        ask.no:SetText(L.FORGET_NO)
        ask.no:SetScript("OnClick", function() ask:Hide() end)
        ask.yes:SetScript("OnClick", function()
            local k = ask.key
            ask:Hide()
            if k then ns.Forget(k) end
        end)
        ask:SetScript("OnHide", function(self) self.key = nil end)
        ask:Hide()
    end
    ask.key = key
    ask.title:SetText(L.FORGET_ASK:format(classColor(c.class) .. (ns.Who(c) or key) .. "|r"))
    ask.text:SetText(L.FORGET_TEXT)
    ask:Show()
    return true
end
function ns.ForgetAsk() return ask end

-- ---------- Cooldowns ----------

-- Every character's crafting cooldowns in one list, in groups: ready now, within a day, later.
local cdList, cdHead, cdTell, cdEmpty
local CD_HEAD_H, CD_ROW_H = 28, 34
local GROUP = { NOW = "CDS_NOW", TODAY = "CDS_TODAY", LATER = "CDS_LATER" }

local function makeCd(r)
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 6, 6)
    r.head:SetPoint("RIGHT", -6, 0)
    r.head:SetJustifyH("LEFT")
    r.head:SetWordWrap(false)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 2, 0)
    -- its alert, on or off (over the row's click)
    r.sw = S.Switch(r)
    r.sw:SetPoint("RIGHT", -2, 0)
    r.sw:SetScript("OnClick", function(self)
        local e = self:GetParent().entry
        ns.SetMute(e.charKey, e.key, ns.AlertsOn(e.charKey, e.key))
    end)
    r.sw:SetScript("OnEnter", function(self) tip(self, L.TIP_MUTE, nil, "ANCHOR_LEFT") end)
    r.sw:SetScript("OnLeave", untip)
    r.value = S.Text(r, 12)
    r.value:SetPoint("RIGHT", r.sw, "LEFT", -6, 0)
    r.value:SetWidth(140)
    r.value:SetJustifyH("RIGHT")
    r.value:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.text:SetPoint("RIGHT", r.value, "LEFT", -10, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self)
        choose(self:GetParent().entry.charKey)
        tabs:Select(1)
    end)
    r.sw:SetFrameLevel((tonumber((r.click:GetFrameLevel())) or 0) + 2)
end

local function fillCd(r, e)
    r.entry = e
    local isHead = e.head ~= nil
    r.head:SetShown(isHead)
    r.icon:SetShown(not isHead)
    r.sw:SetShown(not isHead)
    r.value:SetShown(not isHead)
    r.text:SetShown(not isHead)
    r.click:SetShown(not isHead)
    if isHead then
        r.head:SetText(S.Upper(L[GROUP[e.head]]) .. "  " .. S.Hex(S.MUTED) .. e.n .. "|r")
        return
    end
    r.sw:SetChecked(ns.AlertsOn(e.charKey, e.key))
    r.icon:SetIcon(cdIcon(e.key))
    local who = classColor(e.char.class) .. (ns.Who(e.char) or e.charKey) .. "|r"
    r.text:SetText(who .. "   " .. e.name .. (e.prof and (S.DOT .. S.Hex(S.MUTED) .. e.prof .. "|r") or ""))
    r.value:SetText(cdValue(e, time()))
end

local function refreshCds()
    local rows, _, visit, crafters = ns.CdGroups()
    cdList:SetData(rows)
    cdHead:SetText(L.CDS_CHARS:format(visit) .. S.DOT .. L.CDS_CRAFTERS:format(crafters))
    cdHead:SetShown(#rows > 0)
    cdTell:SetShown(#rows > 0)
    cdEmpty:SetShown(#rows == 0)
    cdEmpty:Set(L.CDS_EMPTY, L.CDS_HOW)
end

local function buildCds(page)
    local card = S.Card(page)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMRIGHT")
    -- over the switches: what they are for
    cdTell = S.Text(card.body, 12, S.MUTED)
    cdTell:SetPoint("TOPRIGHT", -12, 0)
    cdTell:SetJustifyH("RIGHT")
    cdTell:SetWordWrap(false)
    cdTell:SetText(L.CDS_TELL)
    cdHead = S.Text(card.body, 12, S.MUTED)
    cdHead:SetPoint("TOPLEFT", 6, 0)
    cdHead:SetPoint("TOPRIGHT", -120, 0)
    cdHead:SetJustifyH("LEFT")
    cdHead:SetWordWrap(false)
    cdList = S.List(card.body, CD_ROW_H, makeCd, fillCd)
    cdList.heightOf = function(item) return item.head and CD_HEAD_H or CD_ROW_H end
    cdList:SetPoint("TOPLEFT", 0, -20)
    cdList:SetPoint("BOTTOMRIGHT", -10, 0)
    cdEmpty = S.Empty(card.body)
end

-- ---------- Overview ----------

-- Columns: key in ns.COLUMNS, header text key, width (the name takes the room left).
local COLS = {
    { "name", "COL_NAME" }, { "level", "COL_LEVEL", 48 }, { "ilvl", "COL_ILVL", 46 }, { "rested", "COL_RESTED", 72 },
    { "money", "COL_MONEY", 120 }, { "durability", "COL_DURABILITY", 74 }, { "free", "COL_FREE", 54 },
    { "cd", "COL_CD", 80 }, { "tasks", "COL_TASKS", 60 },
}
local COL_GAP = 8
local HEAD_ROW = 24
local COL_TIP = { rested = "TIP_COL_RESTED" }
local function colRight(k)
    local x = 6
    for j = #COLS, k + 1, -1 do x = x + COLS[j][3] + COL_GAP end
    return x
end
local function place(fs, parent, k)
    fs:ClearAllPoints()
    if k == 1 then
        fs:SetPoint("LEFT", parent, "LEFT", 6, 0)
        fs:SetPoint("RIGHT", parent, "RIGHT", -(colRight(1) + COL_GAP), 0)
        fs:SetJustifyH("LEFT")
    else
        fs:SetPoint("RIGHT", parent, "RIGHT", -colRight(k), 0)
        fs:SetWidth(COLS[k][3])
        fs:SetJustifyH("RIGHT")
    end
end

-- A small arrow of one-pixel lines (the game's fonts have no arrow): up for rising, down for
-- falling. It shows which column sorts the table and which way.
local function arrow(parent)
    local a = CreateFrame("Frame", nil, parent)
    a:SetSize(7, 4)
    a.up, a.down = {}, {}
    for i, w in ipairs({ 1, 3, 5, 7 }) do
        for _, set in ipairs({ "up", "down" }) do
            local t = a:CreateTexture(nil, "OVERLAY")
            t:SetTexture("Interface\\Buttons\\WHITE8x8")
            t:SetVertexColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
            t:SetSize(w, 1)
            if set == "up" then t:SetPoint("TOP", 0, 1 - i) else t:SetPoint("BOTTOM", 0, i - 1) end
            a[set][i] = t
        end
    end
    function a:Set(desc)
        for i = 1, 4 do
            self.up[i]:SetShown(not desc)
            self.down[i]:SetShown(desc and true or false)
        end
    end
    return a
end

local function makeOver(r)
    r.cells = {}
    for k = 1, #COLS do
        local fs = S.Text(r, 12)
        fs:SetWordWrap(false)
        place(fs, r, k)
        r.cells[k] = fs
    end
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self)
        choose(self:GetParent().entry.key)
        tabs:Select(1)
    end)
    -- the whole name and the note, which the name cell may cut
    r.click:SetScript("OnEnter", function(self)
        local e = self:GetParent().entry
        if not e then return end
        local _, well = ns.RestedLabel(e.char)
        local text = e.char.note
        if well then text = text and (text .. "\n" .. well) or well end
        tip(self, classColor(e.char.class) .. e.name .. "|r", text, "ANCHOR_CURSOR")
    end)
    r.click:SetScript("OnLeave", untip)
end

local function tint(fs, tone)
    local c = tone and S[tone] or S.TEXT
    fs:SetTextColor(c[1], c[2], c[3], 1)
end

local function fillOver(r, e)
    r.entry = e
    local c, cell = e.char, r.cells
    local now = time()
    cell[1]:SetText(classColor(c.class) .. e.name .. "|r" ..
        (e.hidden and (" " .. S.Hex(S.FAINT) .. L.HIDDEN_TAG .. "|r") or "") ..
        (c.note and (" " .. S.Hex(S.MUTED) .. c.note .. "|r") or ""))
    -- a level is a plain number here: the quest colours would compare it with the one played
    cell[2]:SetText(tostring(e.level))
    tint(cell[2])
    cell[3]:SetText(e.ilvl > 0 and tostring(e.ilvl) or "-")
    tint(cell[3], e.ilvl <= 0 and "MUTED" or nil)
    cell[4]:SetText(e.rested < 0 and "-" or (math.floor(e.rested * 100) .. "%"))
    tint(cell[4], e.rested < 0 and "MUTED" or ns.Tone("rested", e.rested, e.restedMax))
    cell[5]:SetText(S.MoneyText(e.money))
    cell[6]:SetText(e.durability .. "%")
    tint(cell[6], ns.Tone("durability", e.durability))
    cell[7]:SetText(tostring(e.free))
    tint(cell[7], ns.Tone("free", e.free))
    cell[8]:SetText(e.cd == 0 and L.READY_UP or e.cd == math.huge and "-" or ns.CdSpan(e.cd - now))
    tint(cell[8], e.cd == math.huge and "MUTED" or ns.Tone("cd", e.cd))
    cell[9]:SetText(tostring(e.tasks))
    tint(cell[9], e.tasks == 0 and "MUTED" or ns.Tone("tasks", e.tasks))
end

local function paintHead(h, k, hover)
    local sorted = COLS[k][1] == sortCol
    local c = (sorted or hover) and S.TEXT or S.MUTED
    h.text:SetTextColor(c[1], c[2], c[3], 1)
    h.arrow:SetShown(sorted)
    if sorted then h.arrow:Set(sortDesc) end
end

local function refreshOver()
    for k, h in ipairs(overHeads) do
        h.text:SetText(L[COLS[k][2]])
        paintHead(h, k, false)
    end
    over:SetData(ns.Overview(sortCol, sortDesc))
    -- one region: its sum is the total; several: each with its name
    local regions = ns.RealmGold()
    local text
    if #regions == 1 then
        text = L.GOLD_ALL:format(S.MoneyText(regions[1].money))
    else
        local parts = {}
        for _, g in ipairs(regions) do parts[#parts + 1] = g.realm .. ": " .. S.MoneyText(g.money) end
        text = L.GOLD:format(table.concat(parts, "   "))
    end
    local week = ns.WeekTotal()
    gold:SetText(text .. (week and ("   " .. L.WEEK_LINE:format(ns.WeekText(week))) or ""))
    hiddenSw:SetShown(next(ns.db.hidden or {}) ~= nil)
    hiddenSw:SetChecked(ns.Pref("showHidden") == true)
end

local function buildOver(page)
    local card = S.Card(page)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMRIGHT")
    overHeads = {}
    for k, col in ipairs(COLS) do
        local h = CreateFrame("Button", nil, card.body)
        h:SetHeight(HEAD_ROW)
        h.text = S.Text(h, 12, S.MUTED)
        h.text:SetWordWrap(false)
        h.arrow = arrow(h)
        if k == 1 then
            h:SetPoint("TOPLEFT", 6, 0)
            h:SetPoint("TOPRIGHT", -(colRight(1) + COL_GAP + 10), 0)
            h.text:SetPoint("TOPLEFT"); h.text:SetPoint("TOPRIGHT"); h.text:SetJustifyH("LEFT")
            h.arrow:SetPoint("BOTTOMLEFT", 1, 2)
        else
            h:SetPoint("TOPRIGHT", -(colRight(k) + 10), 0)
            h:SetWidth(col[3])
            h.text:SetPoint("TOPLEFT"); h.text:SetPoint("TOPRIGHT"); h.text:SetJustifyH("RIGHT")
            h.arrow:SetPoint("BOTTOMRIGHT", -1, 2)
        end
        h:SetScript("OnClick", function()
            -- A second click on the same column turns the order.
            if sortCol == col[1] then sortDesc = not sortDesc
            else sortCol, sortDesc = col[1], col[1] ~= "name" end
            ns.Refresh()
        end)
        h:SetScript("OnEnter", function(self)
            paintHead(self, k, true)
            local why = COL_TIP[col[1]]
            tip(self, L[col[2]], (why and (L[why] .. "\n") or "") .. L.TIP_SORT)
        end)
        h:SetScript("OnLeave", function(self) paintHead(self, k, false); untip() end)
        overHeads[k] = h
    end
    -- the hidden characters (bank alts) are in the money; this shows them in the table too
    hiddenSw = S.SwitchLabel(card.body, L.OPT_SHOWHIDDEN, function() return ns.Pref("showHidden") == true end,
        function(v) ns.SetPref("showHidden", v and true or false) end, 200)
    local sw = labelLeft(hiddenSw, 170)
    hiddenSw:SetPoint("BOTTOMRIGHT")
    gold = S.Text(card.body, 12, S.MUTED)
    gold:SetPoint("BOTTOMLEFT", 0, 7)
    gold:SetPoint("BOTTOMRIGHT", -(sw + 12), 7)
    gold:SetJustifyH("LEFT")
    gold:SetWordWrap(false)
    over = S.List(card.body, 32, makeOver, fillOver)
    over:SetPoint("TOPLEFT", 0, -(HEAD_ROW + 2))
    over:SetPoint("BOTTOMRIGHT", -10, 32)
end

-- ---------- Reputation ----------

-- A table: the factions down, the characters across (the first ns.REP_COLS of them; a row's
-- tooltip lists every character). A cell is the standing in a word with a thin bar of the
-- way to the next one. The box on top finds a faction by a part of its name.
local repList, repHead, repEmpty, repFind
local repNames, repCols, repQuery = {}, {}, ""
local REP_ICON = "Interface\\Icons\\INV_Scroll_05"
local REP_W, REP_GAP, REP_H = 104, 8, 38

local function standingColor(r)
    local col = FACTION_BAR_COLORS and FACTION_BAR_COLORS[r]
    return col and { col.r, col.g, col.b, 1 } or nil
end
local function standing(r)
    local word = _G["FACTION_STANDING_LABEL" .. tostring(r)] or rawget(ns.T.en, "REP_" .. tostring(r)) and L["REP_" .. tostring(r)]
        or tostring(r)
    local c = standingColor(r)
    if c then return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) .. word .. "|r" end
    return word
end
ns.Standing = standing

-- How far a column is from the row's right edge.
local function repX(i, n) return 6 + (n - i) * (REP_W + REP_GAP) end

local function makeRep(r)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", 6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.cells = {}
    for i = 1, ns.REP_COLS do
        local c = CreateFrame("Frame", nil, r)
        c:SetSize(REP_W, REP_H - 10)
        c.word = S.Text(c, 12)
        c.word:SetPoint("TOPLEFT")
        c.word:SetPoint("TOPRIGHT")
        c.word:SetJustifyH("LEFT")
        c.word:SetWordWrap(false)
        c.bar = S.Progress(c, 4)
        c.bar:SetPoint("BOTTOMLEFT", 0, 2)
        c.bar:SetWidth(REP_W)
        r.cells[i] = c
    end
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        local f = self.entry
        if not f then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(f.name or "", 1, 0.82, 0)
        for _, x in ipairs(f.all) do
            local rep = x.rep
            GameTooltip:AddDoubleLine(classColor(x.char.class) .. (ns.Who(x.char) or x.charKey) .. "|r",
                standing(rep.r) .. ((rep.m or 0) > 0 and (" " .. S.Hex(S.MUTED) .. rep.v .. "/" .. rep.m .. "|r") or ""))
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", untip)
end

local function fillRep(r, f)
    r.entry = f
    local n = #repCols
    r.text:SetText(f.name or "?")
    r.text:SetPoint("RIGHT", n > 0 and -(repX(1, n) + REP_W + 8) or -6, 0)
    for i, c in ipairs(r.cells) do
        c:SetShown(i <= n)
        if i <= n then
            c:ClearAllPoints()
            c:SetPoint("RIGHT", -repX(i, n), 0)
            local rep = f.cells and f.cells[i]
            if rep then
                c.word:SetText(standing(rep.r))
                c.bar:Show()
                c.bar:Set((rep.m or 0) > 0 and (rep.v or 0) / rep.m or (rep.r >= 8 and 1 or 0), standingColor(rep.r))
            else
                c.word:SetText(S.Hex(S.FAINT) .. "-|r")
                c.bar:Hide()
            end
        end
    end
end

local function refreshReps()
    local rows, cols, more = ns.RepTable(repQuery)
    repCols = label(cols)
    local n = #cols
    for i, t in ipairs(repNames) do
        local e = cols[i]
        t:SetShown(e ~= nil and #rows > 0)
        if e then
            t:ClearAllPoints()
            t:SetPoint("TOPRIGHT", -(10 + repX(i, n)), -36)
            t:SetText(classColor(e.char.class) .. e.label .. "|r")
        end
    end
    repList:SetData(rows)
    repHead:SetText(L.REPS_HEAD:format(#rows) ..
        (more > 0 and (S.DOT .. L.TAB_CHARS .. ": " .. n .. ", " .. L.TOAST_MORE:format(more)) or ""))
    repHead:SetShown(n > 0)
    repFind:SetShown(n > 0)
    repEmpty:SetShown(#rows == 0)
    if n > 0 then repEmpty:Set(L.REPS_NONE) else repEmpty:Set(L.REPS_EMPTY, L.REPS_HOW) end
end

local function buildReps(page)
    local card = S.Card(page)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMRIGHT")
    repFind = S.Edit(card.body, 220, 28)
    repFind:SetPoint("TOPRIGHT", -10, 0)
    repFind:SetJustifyH("LEFT")
    S.Placeholder(repFind, L.REPS_FIND)
    repFind:SetScript("OnTextChanged", function(self)
        local q = self:GetText() or ""
        if q == repQuery then return end
        repQuery = q
        if frame and frame:IsShown() and tabs.selected == 4 then refreshReps() end
    end)
    repHead = S.Text(card.body, 12, S.MUTED)
    repHead:SetPoint("TOPLEFT", 6, -7)
    repHead:SetPoint("TOPRIGHT", -240, -7)
    repHead:SetJustifyH("LEFT")
    repHead:SetWordWrap(false)
    for i = 1, ns.REP_COLS do
        local t = S.Text(card.body, 12)
        t:SetWidth(REP_W)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        repNames[i] = t
    end
    repList = S.List(card.body, REP_H, makeRep, fillRep)
    repList:SetPoint("TOPLEFT", 0, -56)
    repList:SetPoint("BOTTOMRIGHT", -10, 0)
    repEmpty = S.Empty(card.body)
end

-- ---------- Alerts ----------

-- A notice card for what just became ready. Show opens the window on the character it is
-- about: its card for what waits on the character itself, else the Cooldowns tab.
local OWN = { RESTED = true, EXPIRE = true, AUCTION = true }
function ns.ShowAlert(list)
    if not (S.Toast and list and #list > 0) then return end
    local first = list[1]
    local icon = ICON[first.key] or cdIcon(first.key)
    -- Who on top, what and when under it: the title is one line, the line under it wraps, so
    -- the time is never cut off (ns.AlertCard).
    local title, text, more = ns.AlertCard(list)
    local c = first.charKey and ns.db.chars[first.charKey]
    if text and c and c.class then title = classColor(c.class) .. title .. "|r" end
    if more and text then
        title = title .. S.DOT .. S.Hex(S.MUTED) .. more .. "|r"
    elseif more then
        text = more
    end
    local card = S.Toast({ key = "ready", icon = icon, kind = first.soon and "warn" or "good",
        title = title, text = text and S.Emph(text), seconds = 20,
        buttons = { { text = L.SHOW, primary = true, onClick = function()
            local w = ns.Window()
            if not w:IsShown() then ns.Toggle() end
            if first.charKey and ns.db.chars[first.charKey] then choose(first.charKey) end
            tabs:Select(OWN[first.key] and 1 or 2)
        end } } })
    -- Wider and a little higher than other notices, so the longest sentence of any language
    -- fits its two lines clear of the time line at the bottom.
    if card and card.SetSize then
        card:SetSize(ns.ALERT_W, ns.ALERT_H)
        if card.timer then card.timer:SetWidth(ns.ALERT_W - 2 * S.R_LG) end
        if S.RestackToasts then S.RestackToasts() end
    end
    return card
end

-- ---------- Settings ----------

local steppers = {}
local function buildSettings(page)
    local function stepper(key, step, min, max, fmt)
        local st = S.Stepper(page, function() return ns.Pref(key) end, function(v) ns.SetPref(key, v) end,
                             step, min, max, fmt, 100)
        steppers[#steppers + 1] = st
        return st
    end
    -- a task's limit stands beside its switch
    local LIMIT = {
        REPAIR = stepper("repairAt", 10, 10, 90, function(v) return v .. "%" end),
        BAGS = stepper("bagsAt", 1, 0, 10),
        EXPIRE = stepper("mailDays", 1, 1, 30, function(v) return L.DAYS:format(v) end),
    }
    local taskRows = {}
    for _, k in ipairs(ns.TASKS) do
        local o = ns.Option(k, true)
        taskRows[#taskRows + 1] = { o.label, o.tip, o.get, o.set, icon = o.icon, extra = LIMIT[k] }
    end
    local login, notify, alerts, toast, sound, hid = ns.Option("login"), ns.Option("notify"), ns.Option("alerts"),
        ns.Option("toast"), ns.Option("sound"), ns.Option("hiddenAlerts")
    local soon = S.Stepper(page, function() local v = ns.Pref("soonMin"); return v > 0 and v or ns.DEFAULTS.soonMin end,
        function(v) ns.SetPref("soonMin", v) end, 5, 5, ns.SOON_MAX, function(v) return L.MINUTES:format(v) end,
        104 + S.LIMIT_W, { off = function() return (ns.Pref("soonMin") or 0) <= 0 end,
                           setOff = function() ns.SetPref("soonMin", 0) end, word = L.SOON_OFF,
                           tip = L.TIP_SOON_OFF, back = L.TIP_SOON_BACK, default = ns.DEFAULTS.soonMin })
    steppers[#steppers + 1] = soon
    local try = S.Button(page, 104, 28)
    try:SetText(L.TEST)
    try:SetScript("OnClick", function() ns.TestAlert() end)
    -- every way to tell follows the one switch over them
    local function telling() return ns.Pref("notify") == true end
    local rows = {
        { login.label, L.TIP_LOGIN, login.get, login.set, icon = login.icon },
        { notify.label, L.TIP_NOTIFY, notify.get, notify.set, icon = notify.icon },
        { alerts.label, L.TIP_ALERTS, alerts.get, alerts.set, icon = alerts.icon, when = telling },
        { toast.label, L.TIP_TOAST, toast.get, toast.set, icon = toast.icon, when = telling },
        { sound.label, L.TIP_SOUND, sound.get, sound.set, icon = sound.icon, when = telling },
        { hid.label, L.TIP_HIDDENALERTS, hid.get, hid.set, icon = hid.icon, when = telling },
        { L.OPT_SOONMIN, L.TIP_SOONMIN, control = soon, icon = ns.OPT_ICON.soonMin, when = telling },
        { L.OPT_CARDGAP, L.TIP_CARDGAP, function() return ns.Pref("cardGap") end,
          function(v) ns.SetPref("cardGap", v) end, values = ns.GAPS, text = ns.GapText,
          icon = ns.OPT_ICON.cardGap, when = telling },
        { L.OPT_NAGMIN, L.TIP_NAGMIN, function() return ns.Pref("nagMin") end,
          function(v) ns.SetPref("nagMin", v) end, values = ns.NAGS, text = ns.NagText,
          icon = ns.OPT_ICON.nagMin, when = telling },
        { L.OPT_TEST, L.TIP_TEST, control = try, icon = ns.OPT_ICON.notify, when = telling },
    }
    local card, h, grid = S.CompactCard(page, S.WIDE_W - 2 * S.PAD, {
        { L.SEC_TASKS, taskRows }, { L.SEC_REMIND, rows } }, 2)
    card:SetPoint("TOPLEFT")
    card:SetPoint("RIGHT")
    card:SetHeight(h)
    pages.settingsGrid = grid
end

local function refreshSettings()
    pages.settingsGrid:Refresh()
    for _, st in ipairs(steppers) do
        local refresh = rawget(st, "Refresh")
        if refresh then refresh(st) end
    end
end

-- ---------- Window ----------

function ns.Refresh()
    if not frame or not frame:IsShown() then return end
    local t = tabs.selected
    for i, p in ipairs(pages) do p:SetShown(i == t) end
    filterTabs.frame:SetShown(t ~= 5)
    if t == 1 then refreshChars() elseif t == 2 then refreshCds() elseif t == 3 then refreshOver()
    elseif t == 4 then refreshReps() else refreshSettings() end
end

local function build()
    frame = S.Window("GulliChoresFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body = frame.body
    -- Settings is the gear alone, so five tabs and the filter fit beside each other in every language.
    tabs = S.PageTabs(body, { L.TAB_CHARS, L.TAB_CDS, L.TAB_OVERVIEW, L.TAB_REPS, "" }, nil,
                       function() ns.Refresh() end, nil,
                       { S.TAB.char, S.TAB.recent, S.TAB.overview, REP_ICON, S.TAB.settings })
    tabs.buttons[5].tip = L.TAB_SETTINGS
    local labels = {}
    for i, k in ipairs(ns.FILTERS) do labels[i] = L["FILTER_" .. k:upper()] end
    -- beside the page tabs: lower than them and lifted, clear of the hairline under the tabs
    filterTabs = S.Tabs(body, labels, nil, function(i) ns.SetPref("filter", ns.FILTERS[i]) end, 28)
    filterTabs.frame:ClearAllPoints()
    filterTabs.frame:SetPoint("TOPRIGHT", 0, 3)
    for i = 1, 5 do
        local p = CreateFrame("Frame", nil, body)
        p:SetPoint("TOPLEFT", 0, -(30 + S.GAP))
        p:SetPoint("BOTTOMRIGHT")
        pages[i] = p
    end
    buildChars(pages[1])
    buildCds(pages[2])
    buildOver(pages[3])
    buildReps(pages[4])
    buildSettings(pages[5])
    frame:SetScript("OnShow", function()
        for i, k in ipairs(ns.FILTERS) do if k == ns.Pref("filter") then filterTabs:Select(i, true) end end
        ns.Snapshot(); ns.Refresh()
    end)
end

-- For the tests and the preview.
function ns.Tabs() return tabs end
function ns.Select(key) choose(key); ns.Refresh() end
function ns.Selected() return selected end
function ns.NoteBox() return note end
function ns.SortBy(col) overHeads[(function() for k, c in ipairs(COLS) do if c[1] == col then return k end end end)()]:GetScript("OnClick")() end

function ns.Toggle()
    S.ToggleWindow(ns.Window())
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end
