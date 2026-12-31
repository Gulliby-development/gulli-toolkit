-- Who rolled what (switch `rollers`): a panel under the game's Need / Greed / Pass frames lists the
-- group's choices for the roll, Need first, with counts on top. The game tells the choices two
-- ways: the loot history (C_LootHistory, also Main spec or Off spec and the roll numbers) and the
-- loot chat ("Bob has selected Need for: [Item]"). Both feed one list per roll; the panel only reads
-- the game and never rolls.

local _, ns = ...
local L = ns.L
local S = ns.Skin

ns.ROLLERS_ROWS = 8     -- rows shown at once; a longer list scrolls by the mouse wheel
ns.ROLLERS_KEEP = 600   -- a roll the game never closed is forgotten after this many seconds
-- Choices in the order the panel lists them; greed, transmog and disenchant count as greed on top.
ns.CHOICES = { "need", "greed", "transmog", "disenchant", "pass", "wait" }
local RANK = {}
for i, c in ipairs(ns.CHOICES) do RANK[c] = i end
local HEAD = { need = "need", greed = "greed", transmog = "greed", disenchant = "greed", pass = "pass" }

-- The game's own roll pictures (atlas first, the old button textures where a client lacks it).
local ICON = {
    need = { "lootroll-icon-need", "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
    greed = { "lootroll-icon-greed", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    transmog = { "lootroll-icon-transmog", "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
    disenchant = { "lootroll-icon-disenchant", "Interface\\Buttons\\UI-GroupLoot-DE-Up" },
    pass = { "lootroll-icon-pass", "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
    wait = { nil, "Interface\\Icons\\INV_Misc_PocketWatch_01" },
}
ns.ROLLERS_ICON = ICON

local rolls = {}        -- rollID -> { id, link, at, by = { name -> entry }, drop }

local function now() return GetTime and GetTime() or 0 end
local secret = ns.Game.Secret
local function itemId(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local function short(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end

function ns.RollersOn() return ns.db ~= nil and ns.db.rollers == true and not ns.paused end

---- The group, for the class of a name from the chat ------------------------------------------

-- The name and class file of a unit; nil for a secret or missing answer.
local function ask(unit)
    local name = ns.Game.FullName(unit)
    if not name then return nil end
    local ok2, _, class = pcall(UnitClass, unit)
    if not ok2 or secret(class) then class = nil end
    return name, class
end

-- The group as { name (whole, with its surname), class, self }, read at most once a second: after a boss
-- a raid's choices come as hundreds of lines.
local group, groupAt
local function roster()
    if group and now() - groupAt < 1 then return group end
    local units, out = { "player" }, {}
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do units[#units + 1] = (raid and "raid" or "party") .. i end
    local mine
    for i, u in ipairs(units) do
        local name, class = ask(u)
        name = short(name)
        if i == 1 then mine = name end
        if name and (i == 1 or name ~= mine) then out[#out + 1] = { name = name, class = class, self = i == 1 } end
    end
    group, groupAt = out, now()
    return out
end

-- The one name a player is kept by, and their group entry. The chat may leave the surname out: then it
-- is the only member with that first name; two of them stay the first name alone.
local function keyOf(name)
    name = short(name)
    if not name then return nil end
    local found, many
    for _, m in ipairs(roster()) do
        if m.name == name then return name, m end
        if ns.Game.SameName(m.name, name) then found, many = m, found ~= nil end
    end
    if found and not many then return found.name, found end
    return name
end

local function me() return ns.Game.FullName("player") end

---- The list of each roll ------------------------------------------------------------------

-- A roll the game started: its list starts empty.
function ns.RollerStart(rollID)
    if rollID == nil then return nil end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    local r = { id = itemId(link), link = link, at = now(), by = {} }
    group = nil
    rolls[rollID] = r
    for k, x in pairs(rolls) do
        if now() - x.at > ns.ROLLERS_KEEP then rolls[k] = nil end
    end
    return r
end

function ns.RollerEnd(rollID) rolls[rollID] = nil end
function ns.RollerData(rollID) return rolls[rollID] end
function ns.RollerAll() return rolls end

-- Whoever shows the choices: the panel under the game's frames or the window in their place.
local function reading() return ns.RollersOn() or (ns.RollWindowOn ~= nil and ns.RollWindowOn()) end

-- The open roll of an item: the oldest one that has no choice from this name yet (for a number
-- rolled: the oldest without this name's number), else the newest.
local function rollFor(id, name, rolled)
    if not id then return nil end
    local best, bestKey, any, anyKey
    local who = keyOf(name)
    for k, r in pairs(rolls) do
        if r.id == id and not r.over then
            local e = who and r.by[who]
            local free = not e or e.choice == "wait"
            if rolled then free = e and not e.roll end
            if free and (not best or r.at < best.at) then best, bestKey = r, k end
            if not any or r.at > any.at then any, anyKey = r, k end
        end
    end
    if best then return best, bestKey end
    return any, anyKey
end

-- Notes one player's choice (need, greed, transmog, disenchant, pass, wait) on a roll; a known
-- choice is never taken back to "wait", and spec ("main", "off") and roll stay once known.
local function note(r, name, choice, class, spec, roll, self)
    local key, member = keyOf(name)
    if not r or not key then return nil end
    local e = r.by[key]
    if not e then
        e = { name = key }
        r.by[key] = e
    end
    if choice and not (choice == "wait" and e.choice and e.choice ~= "wait") then e.choice = choice end
    e.class = class or e.class or member and member.class
    e.spec = spec or e.spec
    e.roll = roll or e.roll
    if self or member and member.self then e.self = true end
    return e
end

function ns.RollerNote(...) return note(...) end
ns.RollerMe, ns.RollerKey, ns.RollerAsk, ns.RollerGroup = me, keyOf, ask, roster

---- The loot chat ------------------------------------------------------------------------------

-- The arguments of a game line made from fmt, in argument order (the skin's reader).
local function parse(fmt, msg)
    local caps = { ns.Skin.FormatMatch(fmt, msg) }
    if caps[1] == nil then return nil end
    return caps
end

-- The game's lines: the global's name, the choice, and what its arguments are.
local LINES = {
    { "LOOT_ROLL_NEED", "need", "name", "item" },
    { "LOOT_ROLL_GREED", "greed", "name", "item" },
    { "LOOT_ROLL_TRANSMOG", "transmog", "name", "item" },
    { "LOOT_ROLL_DISENCHANT", "disenchant", "name", "item" },
    { "LOOT_ROLL_PASSED", "pass", "name", "item" },
    { "LOOT_ROLL_PASSED_AUTO", "pass", "name", "item" },
    { "LOOT_ROLL_PASSED_AUTO_FEMALE", "pass", "name", "item" },
    { "LOOT_ROLL_NEED_SELF", "need", "item" },
    { "LOOT_ROLL_GREED_SELF", "greed", "item" },
    { "LOOT_ROLL_TRANSMOG_SELF", "transmog", "item" },
    { "LOOT_ROLL_DISENCHANT_SELF", "disenchant", "item" },
    { "LOOT_ROLL_PASSED_SELF", "pass", "item" },
    { "LOOT_ROLL_PASSED_SELF_AUTO", "pass", "item" },
    { "LOOT_ROLL_ROLLED_NEED", nil, "roll", "item", "name" },
    { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", nil, "roll", "item", "name" },
    { "LOOT_ROLL_ROLLED_GREED", nil, "roll", "item", "name" },
    { "LOOT_ROLL_ROLLED_TRANSMOG", nil, "roll", "item", "name" },
    { "LOOT_ROLL_ROLLED_DE", nil, "roll", "item", "name" },
}

-- A loot chat line about a choice or a roll number; returns the entry it changed.
function ns.RollerChat(msg)
    if type(msg) ~= "string" or secret(msg) then return nil end
    for _, l in ipairs(LINES) do
        local fmt = _G[l[1]]
        local a = type(fmt) == "string" and parse(fmt, msg)
        if a then
            local f = {}
            for k = 3, #l do f[l[k]] = a[k - 2] end
            local name = f.name or me()
            local r = rollFor(itemId(f.item), name, f.roll ~= nil)
            if r then
                local e = note(r, name, l[2], nil, nil, tonumber(f.roll), f.name == nil)
                ns.RollersSoon()
                return e
            end
            return nil
        end
    end
    return nil
end

---- The loot history ---------------------------------------------------------------------------

local function stateChoice(state)
    local E = Enum and Enum.EncounterLootDropRollState
    if not E or state == nil then return nil end
    if state == E.NeedMainSpec then return "need", "main" end
    if state == E.NeedOffSpec then return "need", "off" end
    if state == E.Transmog then return "transmog" end
    if state == E.Greed then return "greed" end
    if state == E.Pass then return "pass" end
    if state == E.NoRoll then return "wait" end
    return nil
end

-- The game's loot history of one drop: every member with a choice, waiting, spec and roll.
function ns.RollerHistory(encounterID, key)
    if not (C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then return nil end
    local ok, info = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, key)
    if not ok or type(info) ~= "table" or secret(info.itemHyperlink) then return nil end
    local tag = tostring(encounterID) .. ":" .. tostring(key)
    local r
    for _, x in pairs(rolls) do
        if x.drop == tag then r = x end
    end
    if not r then
        local id = itemId(info.itemHyperlink)
        local best
        for _, x in pairs(rolls) do
            if x.id == id and not x.drop and (not best or x.at < best.at) then best = x end
        end
        r = best
        if not r then return nil end
        r.drop = tag
    end
    for _, ri in ipairs(info.rollInfos or {}) do
        local name = ri.playerName
        if name and not secret(name) then
            local choice, spec = stateChoice(ri.state)
            local class = ri.playerClass
            if secret(class) then class = nil end
            local roll = ri.roll
            if secret(roll) then roll = nil end
            note(r, ri.isSelf and (me() or name) or name, choice, class, spec, roll, ri.isSelf)
        end
    end
    local won = type(info.winner) == "table" and info.winner.playerName
    if won and not secret(won) and ns.RollWindowWon then ns.RollWindowWon(r, info.winner.isSelf and me() or won, true) end
    if not secret(info.allPassed) and info.allPassed and ns.RollWindowWon then ns.RollWindowWon(r, nil, true) end
    ns.RollersSoon()
    return r
end

---- What the panel shows -----------------------------------------------------------------------

-- The rows of a roll in the panel's order and the counts on top: { need, greed, pass, wait }.
function ns.RollerRows(r)
    local list, counts = {}, { need = 0, greed = 0, pass = 0, wait = 0 }
    if not r then return list, counts end
    for _, e in pairs(r.by) do
        if e.choice then
            list[#list + 1] = e
            local h = HEAD[e.choice] or "wait"
            counts[h] = counts[h] + 1
        end
    end
    table.sort(list, function(a, b)
        local ra, rb = RANK[a.choice] or 99, RANK[b.choice] or 99
        if ra ~= rb then return ra < rb end
        if (a.spec == "main") ~= (b.spec == "main") then return a.spec == "main" end
        if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
        return a.name < b.name
    end)
    return list, counts
end

-- What stands at the right of a name: the number rolled, else the spec, else that we wait.
function ns.RollerRight(e)
    if e.roll then return tostring(e.roll) end
    if e.spec == "main" then return L.SPEC_MAIN end
    if e.spec == "off" then return L.SPEC_OFF end
    if e.choice == "wait" then return L.ROLLERS_WAIT end
    return ""
end

---- The panel ----------------------------------------------------------------------------------

local WIDTH, ROW_H, HEAD_H, PAD = 277, 22, 28, 6
local frame, rows, heads, itemBox, more, empty, sample, hooked
local track, thumb
local offset, shownId = 0, nil   -- the first row in view, and the roll it is for

local function setIcon(tex, choice)
    local p = ICON[choice] or ICON.wait
    if p[1] and tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(p[1]) then
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetAtlas(p[1])
    else
        tex:SetTexture(p[2])
    end
end

local function classIcon(tex, class)
    if class and tex.SetAtlas and GetClassAtlas then
        local atlas = GetClassAtlas(class)
        if atlas then tex:SetAtlas(atlas); tex:Show(); return end
    end
    tex:Hide()
end

local function classHex(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if c and c.r then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "|cffe8e0d0"
end

ns.RollerIcon, ns.RollerHex = setIcon, classHex

local function makeRow(i)
    local r = CreateFrame("Frame", nil, frame)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", PAD, -(HEAD_H + 4) - (i - 1) * ROW_H)
    r:SetPoint("RIGHT", -PAD - 10, 0)
    r.choice = r:CreateTexture(nil, "ARTWORK")
    r.choice:SetSize(18, 18)
    r.choice:SetPoint("LEFT", 4, 0)
    r.class = r:CreateTexture(nil, "ARTWORK")
    r.class:SetSize(16, 16)
    r.class:SetPoint("LEFT", r.choice, "RIGHT", 8, 0)
    r.right = S.Text(r, 12, S.MUTED)
    r.right:SetPoint("RIGHT", 0, 0)
    r.right:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", r.class, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    return r
end

local function build()
    frame = CreateFrame("Frame", "GulliLootRollers", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetSize(WIDTH, HEAD_H + 8 + ROW_H)
    S.HudPanel(frame)
    heads = {}
    local x = PAD + 4
    for i, c in ipairs({ "need", "greed", "pass" }) do
        local h = CreateFrame("Frame", nil, frame)
        h:SetSize(52, HEAD_H)
        h:SetPoint("TOPLEFT", x + (i - 1) * 56, 0)
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(16, 16)
        h.icon:SetPoint("LEFT", 0, 0)
        setIcon(h.icon, c)
        h.text = S.Text(h, 13, S.TEXT, nil, "bold")
        h.text:SetPoint("LEFT", h.icon, "RIGHT", 5, 0)
        heads[c] = h
    end
    itemBox = S.IconBox(frame, 20)
    itemBox:SetPoint("TOPRIGHT", -PAD - 2, -4)
    local line = S.Divider(frame)
    line:SetPoint("TOPLEFT", 1, -HEAD_H)
    line:SetPoint("TOPRIGHT", -1, -HEAD_H)
    line:SetHeight(1)
    rows = {}
    for i = 1, ns.ROLLERS_ROWS do rows[i] = makeRow(i) end
    -- A thin bar at the right shows the place in a long list; the wheel moves it a row a step.
    track = frame:CreateTexture(nil, "ARTWORK")
    track:SetTexture("Interface\\Buttons\\WHITE8X8")
    track:SetVertexColor(1, 1, 1, 0.05)
    track:SetWidth(4)
    track:SetPoint("TOPRIGHT", -PAD - 2, -(HEAD_H + 4))
    thumb = frame:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(1, 1, 1, 0.3)
    thumb:SetWidth(4)
    track:Hide(); thumb:Hide()
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta) ns.RollersScroll(delta) end)
    more = S.Text(frame, 12, S.FAINT)
    more:SetPoint("BOTTOMLEFT", PAD + 4, 4)
    empty = S.Text(frame, 12, S.FAINT)
    empty:SetPoint("TOPLEFT", PAD + 4, -(HEAD_H + 8))
    empty:SetPoint("RIGHT", -PAD, 0)
    empty:SetText(L.ROLLERS_NONE)
    local acc = 0
    frame:SetScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc < 0.2 then return end
        acc = 0
        ns.RollersPaint()
    end)
    frame:Hide()
end

function ns.RollersFrame()
    if not frame then build() end
    return frame
end

-- The game's roll frames that show, lowest first (the panel sits under the lowest).
local function shownFrames()
    local out = {}
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.IsShown and f:IsShown() == true and f.rollID then out[#out + 1] = f end
    end
    local c = GroupLootContainer
    local order = {}
    if c and type(c.rollFrames) == "table" then
        for idx, f in pairs(c.rollFrames) do order[f] = idx end
    end
    table.sort(out, function(a, b) return (order[a] or 99) < (order[b] or 99) end)
    return out
end

local function hookFrames()
    if hooked then return end
    hooked = true
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.HookScript then
            f:HookScript("OnShow", function() ns.RollersPaint() end)
            f:HookScript("OnHide", function() ns.RollersPaint() end)
        end
    end
end

local function sampleRoll()
    local you = me() or L.YOU
    return { by = {
        a = { name = L.SAMPLE_P1, class = "WARRIOR", choice = "need", spec = "main" },
        b = { name = L.SAMPLE_P2, class = "PALADIN", choice = "need", spec = "off" },
        c = { name = you, class = select(2, UnitClass("player")) or "PRIEST", choice = "greed", self = true },
        d = { name = L.SAMPLE_P3, class = "MAGE", choice = "pass" },
    } }
end

-- Draws the panel for the roll under the mouse, else the lowest roll; hides it when off or idle.
function ns.RollersPaint()
    local window = ns.RollWindowOn ~= nil and ns.RollWindowOn()
    if ns.RollWindowPaint then ns.RollWindowPaint() end
    if (not ns.RollersOn() or window) and not sample then
        if frame then frame:Hide() end
        return nil
    end
    if not frame then build() end
    hookFrames()
    local r, anchor, many, pickId
    if sample then
        r, anchor = sample, ns.RollAnchor and ns.RollAnchor()
    else
        local list = shownFrames()
        anchor = list[1]
        many = #list > 1
        local pick = list[1]
        for _, f in ipairs(list) do
            if f.IsMouseOver and f:IsMouseOver() == true then pick = f end
        end
        pickId = pick and pick.rollID
        r = pick and rolls[pick.rollID]
        if pick and not r then r = ns.RollerStart(pick.rollID) end
    end
    -- While the mouse is on the panel (scrolling it), the roll it shows stays.
    if not sample and shownId and frame:IsShown() and frame.IsMouseOver and frame:IsMouseOver() == true then
        for _, f in ipairs(shownFrames()) do
            if f.rollID == shownId and rolls[shownId] then r, pickId = rolls[shownId], shownId end
        end
    end
    if not (r and anchor) then frame:Hide(); shownId = nil; return nil end
    local id = sample and "sample" or pickId
    if id ~= shownId then shownId, offset = id, 0 end
    local list, counts = ns.RollerRows(r)
    for c, h in pairs(heads) do h.text:SetText(tostring(counts[c] or 0)) end
    itemBox:SetShown(many and r.id ~= nil)
    if many and r.id then
        itemBox:SetIcon(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.id) or nil)
    end
    local you = me()
    local n = math.min(#list, ns.ROLLERS_ROWS)
    local top = math.max(0, #list - n)
    if offset > top then offset = top end
    if offset < 0 then offset = 0 end
    for i, row in ipairs(rows) do
        local e = list[i + offset]
        row:SetShown(e ~= nil and i <= n)
        if e then
            setIcon(row.choice, e.choice)
            classIcon(row.class, e.class)
            local label = (e.self or (you and e.name == short(you))) and L.YOU or e.name
            row.name:SetText(classHex(e.class) .. label .. "|r")
            row.right:SetText(ns.RollerRight(e))
        end
    end
    local rest = #list - n - offset
    more:SetText(rest > 0 and L.MORE:format(rest) or "")
    local scrolls = #list > n
    track:SetShown(scrolls); thumb:SetShown(scrolls)
    if scrolls then
        local view = n * ROW_H
        local h = math.max(12, math.floor(view * n / #list))
        track:SetHeight(view)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, -math.floor((view - h) * offset / top + 0.5))
    end
    empty:SetShown(#list == 0)
    local h = HEAD_H + 8 + math.max(1, n) * ROW_H + (#list > n and 16 or 0)
    frame:SetHeight(h)
    S.ApplyScale(frame, (ns.db and ns.db.rollScale or 100) / 100)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
    if not frame:IsShown() then frame:Show() end
    return r, list, counts
end

-- Draws once for a burst of choices, a moment after the first.
local soon
function ns.RollersSoon()
    if soon then return end
    if not (C_Timer and C_Timer.After) then ns.RollersPaint(); return end
    soon = true
    C_Timer.After(0.1, function() soon = nil; ns.RollersPaint() end)
end

-- The mouse wheel over the panel: one row a step, within the list.
function ns.RollersScroll(delta)
    offset = offset - (delta or 0)
    if offset < 0 then offset = 0 end
    ns.RollersPaint()
    return offset
end

function ns.RollersOffset() return offset end

-- Unlock mode: a sample under the roll frames' place while the switch is on.
function ns.MoveRollers(on)
    sample = (on and ns.db and ns.db.rollers and not (ns.RollWindowOn and ns.RollWindowOn())) and sampleRoll() or nil
    ns.RollersPaint()
end

function ns.SetRollers(on)
    if not on then sample = nil end
    ns.RollersPaint()
end

---- Events -------------------------------------------------------------------------------------

-- A roll starts: called by Core before our own rule answers it, so the answer finds its roll.
function ns.RollerBegin(rollID)
    if ns.RollWindowSync then ns.RollWindowSync() end
    if not reading() then return end
    local r = ns.RollerStart(rollID)
    local mine = r and me()
    if mine then note(r, mine, "wait", nil, nil, nil, true) end
    if ns.RollWindowStart then ns.RollWindowStart(rollID, r) end
    if C_Timer and C_Timer.After then C_Timer.After(0, function() ns.RollersPaint() end)
    else ns.RollersPaint() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS", "CHAT_MSG_LOOT",
                     "LOOT_HISTORY_UPDATE_DROP" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1, a2)
    if not reading() then return end
    if event == "CANCEL_LOOT_ROLL" then
        -- the window keeps the item to its end: the others still choose, and somebody wins it
        if ns.RollWindowOn() then ns.RollWindowClosed(a1) else ns.RollerEnd(a1) end
        ns.RollersPaint()
    elseif event == "CANCEL_ALL_LOOT_ROLLS" then
        wipe(rolls)
        ns.RollersPaint()
    elseif event == "CHAT_MSG_LOOT" then
        ns.RollerChat(a1)
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        ns.RollerHistory(a1, a2)
    end
end)
