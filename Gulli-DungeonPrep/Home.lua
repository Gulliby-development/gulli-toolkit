local _, ns = ...
local L = ns.L
local S = ns.Skin

-- The journal's first spread: on the left page the contents (the dungeons in the order the
-- player picked, ns.Contents), on the right page the title page of the chosen dungeon
-- (ns.TitlePage). A click on a dungeon chooses it, a click on the chosen one (or Open journal)
-- opens its pages. In the book the orders are bookmarks on the cover's top edge (ns.BookSorts),
-- in the hub a track of tabs. It only draws what Contents.lua gives.

local TI = "Interface\\Icons\\"
local PAGE_W = 384                       -- one page of the 800 wide body; the fold lies between
local ROW_H, HEAD_H, FOLD_H, ROW_GAP = 56, 26, 38, 4
local HERO_H, HERO_BOOK = 140, 184       -- the title picture, in the hub and in the book
local LINE_H = 44                        -- a row of the title page's block
local HEAD_H = 30                        -- a head inside the block
local QUEST_MARK = { log = ns.QUEST_ART.log, take = ns.QUEST_ART.take }
local SORT_ICON = { level = TI .. "Achievement_Level_10", reals = ns.REAL_ICON, bis = TI .. "INV_Chest_Plate03",
                    quests = S.TAB.quests, raids = TI .. "INV_Misc_Head_Dragon_01" }
local SELECTED, SELECTED_EDGE = { 0.42, 0.32, 0.18, 0.92 }, { 0.64, 0.51, 0.31, 1 }
local CARD = { 1, 0.925, 0.784, 0.045 }

local home, counts, level, mode, contents, shelf
local sortTabs, sortKey, sortModes, filling
local shelfTabs, shelfKey, shelfList
local SHELF_ICON = { dungeons = TI .. "INV_Misc_Book_09", raids = TI .. "INV_Misc_Head_Dragon_01" }
local SHELF_RIBBON = { dungeons = { 0.55, 0.38, 0.20 }, raids = { 0.62, 0.18, 0.16 } }
local SHELF_W = 72 -- the shelves' track in the hub, left of the orders

local function setFile(t, path)
    if not path then return false end
    return t:SetTexture(path) ~= false
end

-- The dungeon's picture into a texture `aspect` times wider than high; false when it has none.
-- The second value is true when the picture is one of our own drawings (Banners/).
local function setBanner(tex, key, aspect)
    for _, b in ipairs(ns.Banners(key, aspect)) do
        if setFile(tex, b[1]) then
            tex:SetTexCoord(unpack(b[2]))
            return true, type(b[1]) == "string" and b[1]:find("\\Banners\\", 1, true) ~= nil
        end
    end
    return false, false
end

local function itemInfo(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, _, quality, _, _, _, _, _, _, icon = get(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name, quality, icon
end

local function open(key, tab, boss, quest)
    ns.selected, ns.openQuest, ns.home = key, nil, false
    if ns.NoteWing then ns.NoteWing(key) end
    if boss then ns.boss, ns.modelBoss = boss, boss end
    if tab then ns.ShowTab(tab) else ns.Refresh() end
    if quest and ns.OpenQuest then ns.OpenQuest(quest) end
end

-- The left page ----------------------------------------------------------------------------

local fillPage

local function makeRow(r)
    r.line:Hide()
    -- a group's head
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 2, 5)
    r.head:SetWordWrap(false)
    r.note = S.Text(r, 12, S.FAINT)
    r.note:SetPoint("BOTTOMRIGHT", -2, 5)
    r.note:SetJustifyH("RIGHT")
    r.note:SetWordWrap(false)
    r.head:SetPoint("RIGHT", r.note, "LEFT", -8, 0)
    -- a dungeon
    r.plate = ns.Plate(r, S.R_MD)
    r.veil = r.plate.inner:CreateTexture(nil, "OVERLAY")
    r.veil:SetAllPoints(r.plate.art)
    r.veil:SetTexture(ns.VIGNETTE)
    r.veil:Hide()
    r.plate:SetSize(92, 46)
    r.plate:SetPoint("LEFT", 5, 0)
    r.icon = S.IconBox(r.plate, 34)
    r.icon:SetPoint("CENTER")
    r.metric = S.Text(r, 20, S.TEXT, nil, "bold")
    r.metric:SetPoint("TOPRIGHT", -12, -8)
    r.metric:SetJustifyH("RIGHT")
    r.metricSub = S.Text(r, 12, S.MUTED)
    r.metricSub:SetPoint("BOTTOMRIGHT", -12, 9)
    r.metricSub:SetJustifyH("RIGHT")
    r.metricSub:SetWordWrap(false)
    r.name = ns.Title(r, 16)
    r.name:SetPoint("TOPLEFT", r.plate, "TOPRIGHT", 11, -3)
    r.name:SetPoint("RIGHT", r, "RIGHT", -60, 0)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("BOTTOMLEFT", r.plate, "BOTTOMRIGHT", 11, 4)
    r.sub:SetPoint("RIGHT", r.metricSub, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    -- the folded rest
    r.fold = S.Text(r, 13, S.MUTED)
    r.fold:SetPoint("LEFT", 14, 0)
    r.fold:SetWordWrap(false)
    r.foldN = S.Text(r, 13, S.TEXT, nil, "bold")
    r.foldN:SetPoint("RIGHT", -14, 0)
    r.foldN:SetJustifyH("RIGHT")
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function()
        local item = r.item
        if not item then return end
        if item.fold then
            ns.foldOpen = not ns.foldOpen
            return ns.Refresh()
        end
        if item.d then
            if PlaySound then pcall(PlaySound, 836) end
            -- the first click chooses the dungeon, a click on the chosen one opens it
            if ns.peek == item.d.key then return open(item.d.key) end
            ns.peek = item.d.key
            for _, other in ipairs(home.list.rows) do home.PaintRow(other) end
            fillPage()
        end
    end)
    r.click:SetScript("OnEnter", function()
        local row = r
        local item = row.item
        if not item then return end
        if item.fold then S.SetBorder(row, S.Accent()) return end
        if item.d and ns.peek ~= item.d.key then S.SetBorder(row, SELECTED_EDGE) end
    end)
    r.click:SetScript("OnLeave", function()
        local row = r
        if not row.item then return end
        if row.item.fold then S.SetBorder(row, S.LINE) else home.PaintRow(row) end
    end)
end

local function paintRow(r)
    local item = r.item
    if not (item and item.d) then return end
    local on = ns.peek == item.d.key
    S.Fill(r, on and SELECTED or CARD)
    S.SetBorder(r, on and SELECTED_EDGE or S.CARD_EDGE)
end

local function fillRow(r, item)
    r.item = item
    local isHead, isFold, isDungeon = item.head ~= nil, item.fold ~= nil, item.d ~= nil
    r.head:SetShown(isHead); r.note:SetShown(isHead)
    r.fold:SetShown(isFold); r.foldN:SetShown(isFold)
    r.plate:SetShown(isDungeon); r.name:SetShown(isDungeon); r.sub:SetShown(isDungeon)
    rawget(r.name, "gulliHi"):SetShown(isDungeon)
    r.metric:SetShown(isDungeon); r.metricSub:SetShown(isDungeon)
    r.click:SetShown(not isHead)
    if isHead then
        S.Fill(r, S.CLEAR); S.SetBorder(r, S.CLEAR)
        r.note:SetText(item.note or "")
        r.head:SetText(S.Upper(item.head))
        return
    end
    if isFold then
        S.Fill(r, S.CLEAR); S.SetBorder(r, S.LINE)
        r.fold:SetText(item.fold)
        r.foldN:SetText(item.n .. "  " .. (item.open and "«" or "»"))
        return
    end
    local d = item.d
    local art, own = setBanner(r.plate.art, d.key, 2)
    r.plate.art:SetShown(art)
    -- the game's loading screens are darker at their edges: our drawings get the same in a tile
    r.veil:SetShown(art and own)
    r.icon:SetShown(not art)
    if not art then r.icon:SetIcon(ns.Icon(d.key)) end
    r.name:SetText(ns.DungeonName(d))
    local c = counts[d.key]
    local n = c and (c.log + c.take) or 0
    local range = S.Hex(ns.DiffColor(ns.DungeonDifficulty(d, level))) .. ns.LevelRange(d.min, d.max) .. "|r"
    -- the quests waiting stand beside the level unless they are this order's own number
    if n > 0 and mode ~= "quests" and mode ~= "level" then
        range = range .. S.DOT .. S.IconTag(S.TAB.quests, 13) .. " " .. n
    end
    r.sub:SetText(range)
    r.metric:SetText(item.metric or "")
    r.metricSub:SetText(item.sub or "")
    local mc = item.zero and S.FAINT or S.TEXT
    r.metric:SetTextColor(mc[1], mc[2], mc[3], 1)
    paintRow(r)
end

local function heightOf(item)
    if item.head then return HEAD_H end
    if item.fold then return FOLD_H end
    return ROW_H
end

-- The order's control: one part per order this character can pick. In the book they are
-- bookmarks on the cover (the list then starts at the page's top), in the hub a track of tabs.
local SORT_RIBBON = { level = { 0.20, 0.42, 0.68 }, reals = { 0.78, 0.55, 0.14 }, bis = { 0.50, 0.28, 0.64 },
                      quests = { 0.25, 0.50, 0.24 }, raids = { 0.45, 0.36, 0.52 } }
local function pickSort(i)
    if filling or not sortModes[i] or sortModes[i] == mode then return end
    ns.peek = nil
    ns.SetSort(sortModes[i])
end
-- The shelves (dungeons, raids): bookmarks on the book's left edge, in the hub a small track
-- of two icons left of the orders.
local function pickShelf(i)
    if filling or not shelfList[i] or shelfList[i] == shelf then return end
    ns.SetShelf(shelfList[i])
end
local function fillShelf(book)
    shelfList = ns.Shelves()
    local labels, colors, at = {}, {}, 1
    for i, k in ipairs(shelfList) do
        labels[i] = L["SHELF_" .. k:upper()]
        colors[i] = SHELF_RIBBON[k]
        if k == shelf then at = i end
    end
    local many = #shelfList > 1
    if book then
        if shelfTabs then shelfTabs.frame:Hide() end
        return ns.BookShelves(labels, at, pickShelf, colors)
    end
    if not many then
        if shelfTabs then shelfTabs.frame:Hide() end
        return
    end
    local key = table.concat(shelfList, ",")
    if shelfKey ~= key then
        shelfKey = key
        if shelfTabs then shelfTabs.frame:Hide() end
        local empty, icons = {}, {}
        for i, k in ipairs(shelfList) do empty[i], icons[i] = "", SHELF_ICON[k] end
        shelfTabs = S.Tabs(home.shelfBox, empty, math.floor(SHELF_W / #shelfList), pickShelf, 30, icons)
        for i, b in ipairs(shelfTabs.buttons) do b.tip = labels[i] end
    end
    shelfTabs.frame:Show()
    filling = true
    shelfTabs:Select(at, true)
    filling = false
end

local function fillSort(book)
    local modes = ns.SortModes(level, shelf)
    sortModes = modes
    local labels, icons, colors, at = {}, {}, {}, 1
    for i, m in ipairs(modes) do
        labels[i] = L["SORT_" .. m:upper()]
        icons[i] = SORT_ICON[m]
        colors[i] = SORT_RIBBON[m]
        if m == mode then at = i end
    end
    home.sortBox:SetShown(not book)
    -- in the hub the shelves take the track's left end while there are two
    local hubShelf = not book and #(shelfList or {}) > 1
    home.sortBox:ClearAllPoints()
    home.sortBox:SetPoint("TOPLEFT", hubShelf and (SHELF_W + 6) or 0, 0)
    local w = hubShelf and (PAGE_W - SHELF_W - 6) or PAGE_W
    if w ~= home.sortW then home.sortW, sortKey = w, nil end
    home.sortBox:SetWidth(w)
    home.list:ClearAllPoints()
    home.list:SetPoint("TOPLEFT", 0, book and 0 or -38)
    home.list:SetPoint("BOTTOMRIGHT", 0, 0)
    if book then return ns.BookSorts(labels, at, pickSort, colors) end
    local key = table.concat(modes, ",")
    if sortKey ~= key then
        sortKey = key
        if sortTabs then sortTabs.frame:Hide() end
        sortTabs = S.Tabs(home.sortBox, labels, math.floor(home.sortW / #modes), pickSort, 30, icons)
    end
    filling = true
    sortTabs:Select(at, true)
    filling = false
end

-- The right page ---------------------------------------------------------------------------

local function makeChip(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(24)
    S.Box(c, S.RAISED, S.CARD_EDGE, S.R_MD)
    c.text = S.Text(c, 12, S.MUTED)
    c.text:SetPoint("LEFT", 9, 0)
    c.text:SetWordWrap(false)
    ns.ClothTag(c)
    return c
end

local TONE = { good = S.GOOD, warn = S.WARN }
local function fillChips(page, chips)
    local x, y, room = 0, 0, page:GetWidth()
    if not room or room <= 1 then room = PAGE_W end
    for i, chip in ipairs(chips) do
        local c = page.chips[i]
        if not c then c = makeChip(page.chipBox); page.chips[i] = c end
        local value = S.Hex(TONE[chip.tone] or S.TEXT) .. chip.value .. "|r"
        c.text:SetText((chip.icon and (S.IconTag(chip.icon, 13) .. " ") or "") .. chip.label .. "  " .. value)
        local w = math.floor((tonumber(c.text:GetStringWidth()) or 60) + 19)
        if x > 0 and x + w > room then x, y = 0, y + 28 end
        c:SetWidth(w)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", x, -y)
        c:Show()
        x = x + w + 6
    end
    for i = #chips + 1, #page.chips do page.chips[i]:Hide() end
    page.chipBox:SetHeight(y + 24)
    return y + 24
end

local function makeLine(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(LINE_H)
    r.icon = S.IconBox(r, 32)
    r.icon:SetPoint("LEFT", 2, 0)
    r.value = S.Text(r, 13, S.TEXT, nil, "bold")
    r.value:SetPoint("TOPRIGHT", -2, -7)
    r.value:SetJustifyH("RIGHT")
    r.value:SetWordWrap(false)
    r.bar = S.Progress(r, 3)
    r.bar:SetWidth(44)
    r.bar:SetPoint("BOTTOMRIGHT", -2, 11)
    r.name = S.Text(r, 14)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
    r.name:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 0)
    r.sub:SetPoint("RIGHT", r.bar, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    r.rule = S.Divider(r)
    r.rule:SetPoint("BOTTOMLEFT")
    r.rule:SetPoint("BOTTOMRIGHT")
    r.rule:SetHeight(1)
    r.hover = r:CreateTexture(nil, "BACKGROUND")
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(1, 0.925, 0.784, 0.05)
    r.hover:Hide()
    r:SetScript("OnEnter", function(self)
        self.hover:Show()
        if self.item and ns.ItemTip then ns.ItemTip(self, self.item) end
    end)
    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    r:SetScript("OnClick", function(self) if self.go then self.go() end end)
    return r
end

-- A boss's face: the journal's picture, else the creature's portrait, else the dungeon's icon.
local function setBoss(icon, key, row)
    local pic = ns.BossIcon and ns.BossIcon(key, { display = row.display, name = row.name })
    if pic then return icon:SetIcon(pic) end
    local display = row.display
    if not display or display == 0 then display = ns.SeenModel and ns.SeenModel(row.npc) end
    if display and display ~= 0 and SetPortraitTextureFromCreatureDisplayID then
        local ok = pcall(SetPortraitTextureFromCreatureDisplayID, icon.tex, display)
        if ok then return end
    end
    icon:SetIcon(ns.Icon(key))
end

local LINES = {}
function LINES.bis(r, e, key)
    local name, quality, icon = itemInfo(e.item)
    r.item = e.item
    r.icon:SetIcon(icon)
    r.name:SetText(S.QualityHex(quality or e.quality or 3) .. (name or "...") .. "|r")
    local place = L.B_PLACE:format(e.rank, e.slotName or "")
    -- an item the character has better than stays readable but steps back
    r:SetAlpha(e.worse and 0.6 or 1)
    -- a tier 1 piece the boss gives as a token
    local from = e.token and (e.boss .. S.DOT .. L.B_TOKEN) or e.boss
    r.sub:SetText(((e.rank == 1 and not e.worse) and S.Hex(S.GOLD) or S.Hex(S.TEXT)) .. place .. "|r" .. S.DOT .. from)
    local pct = e.pct or 0
    r.value:SetText(pct > 0 and (math.floor(pct + 0.5) .. "%") or "")
    r.value:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
    r.bar:SetShown(pct > 0)
    if pct > 0 then r.bar:Set(math.min(1, pct / 40), S.Accent()) end
    r.go = function() open(key, 1, e.npc) end
end
function LINES.reals(r, e, key)
    r.item = false
    r:SetAlpha(1)
    setBoss(r.icon, key, e)
    r.name:SetText(e.name)
    r.sub:SetText(e.level > 0 and L.LEVEL:format(e.level) or "")
    r.bar:Hide()
    if e.got then
        r.value:SetText(L.R_TAKEN)
        r.value:SetTextColor(S.GOOD[1], S.GOOD[2], S.GOOD[3], 1)
    else
        r.value:SetText(S.IconTag(ns.REAL_ICON, 14) .. " " .. L.R_WAIT)
        r.value:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    end
    r.go = function() open(key, 1, e.npc) end
end
function LINES.quests(r, e, key)
    r.item = false
    r:SetAlpha(1)
    r.icon:SetIcon(QUEST_MARK[e.state])
    r.name:SetText(e.name)
    r.sub:SetText(S.Hex(S.LevelColor(e.level, level)) .. L.LEVEL:format(e.level) .. "|r")
    r.bar:Hide()
    r.value:SetText(e.state == "log" and L.B_Q_LOG or L.B_Q_TAKE)
    local c = e.state == "log" and S.Accent() or S.GOOD
    r.value:SetTextColor(c[1], c[2], c[3], 1)
    r.go = function() open(key, 3, nil, e.id) end
end
function LINES.bosses(r, e, key)
    r.item = false
    r:SetAlpha(1)
    setBoss(r.icon, key, e)
    r.name:SetText(e.name)
    r.sub:SetText(e.level > 0 and L.LEVEL:format(e.level) or "")
    r.bar:Hide()
    r.value:SetText(e.kills > 0 and ("x" .. e.kills) or "")
    r.value:SetTextColor(S.GOOD[1], S.GOOD[2], S.GOOD[3], 1)
    r.go = function() open(key, 1, e.npc) end
end

fillPage = function()
    local page = home.page
    local d
    for _, r in ipairs(contents or {}) do if r.d and r.d.key == ns.peek then d = r.d end end
    d = d or ns.FirstOf(contents or {})
    page:SetShown(d ~= nil)
    if not d then return end
    ns.peek = d.key
    local t = ns.TitlePage(d, level, mode, counts)
    page.key = d.key
    -- in the book the picture reaches up beside the header
    local book = ns.IsBook and ns.IsBook()
    local heroH = book and HERO_BOOK or HERO_H
    page.hero:ClearAllPoints()
    page.hero:SetPoint("TOPLEFT", page, "TOPLEFT", 0, book and (HERO_BOOK - HERO_H + 2) or 0)
    page.hero:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, book and (HERO_BOOK - HERO_H + 2) or 0)
    page.hero:SetHeight(heroH)
    local art = setBanner(page.hero.art, d.key, PAGE_W / heroH)
    page.hero.art:SetShown(art)
    page.hero.icon:SetShown(not art)
    if not art then page.hero.icon:SetIcon(ns.Icon(d.key)) end
    page.name:SetText(t.name)
    page.range:SetText(L.LEVEL:format(ns.LevelRange(d.min, d.max)))
    page.range:SetTextColor(unpack(ns.DiffColor(ns.DungeonDifficulty(d, level))))
    local y = HERO_H + 12
    page.chipBox:ClearAllPoints()
    page.chipBox:SetPoint("TOPLEFT", 0, -y)
    page.chipBox:SetPoint("TOPRIGHT", 0, -y)
    y = y + fillChips(page, t.chips) + 14
    local b = t.block
    page.label:SetShown(b ~= nil); page.note:SetShown(b ~= nil)
    local shown = 0
    if b then
        page.label:ClearAllPoints()
        page.label:SetPoint("TOPLEFT", 2, -y)
        page.note:ClearAllPoints()
        page.note:SetPoint("TOPRIGHT", -2, -y)
        page.label:SetText(S.Upper(b.label))
        page.note:SetText(b.note or "")
        y = y + 20
        local total = page:GetHeight()
        if not total or total <= 1 then total = 548 end
        local bottom = total - 44
        local heads = 0
        for _, e in ipairs(b.rows) do
            if e.head then
                -- a head inside the block (My BiS: the items the character has better than)
                if y + HEAD_H + LINE_H > bottom then break end
                heads = heads + 1
                local h = page.heads[heads]
                if not h then
                    h = { label = S.Text(page, 12, S.GOLD_DIM, nil, "bold"), note = S.Text(page, 12, S.FAINT) }
                    h.label:SetWordWrap(false)
                    h.note:SetJustifyH("RIGHT")
                    h.note:SetWordWrap(false)
                    page.heads[heads] = h
                end
                h.label:ClearAllPoints()
                h.label:SetPoint("TOPLEFT", 2, -(y + 8))
                h.note:ClearAllPoints()
                h.note:SetPoint("TOPRIGHT", -2, -(y + 8))
                h.label:SetPoint("RIGHT", h.note, "LEFT", -8, 0)
                h.label:SetText(S.Upper(e.head))
                h.note:SetText(e.note or "")
                h.label:Show(); h.note:Show()
                y = y + HEAD_H
            else
                if y + LINE_H > bottom then break end
                shown = shown + 1
                local r = page.lines[shown]
                if not r then r = makeLine(page); page.lines[shown] = r end
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -y)
                r:SetPoint("TOPRIGHT", 0, -y)
                LINES[b.kind](r, e, d.key)
                r:Show()
                y = y + LINE_H
            end
        end
        for i = heads + 1, #page.heads do page.heads[i].label:Hide(); page.heads[i].note:Hide() end
    else
        for _, h in ipairs(page.heads) do h.label:Hide(); h.note:Hide() end
    end
    for i = shown + 1, #page.lines do page.lines[i]:Hide() end
    page.entrance:SetEnabled(d.entrance ~= nil)
end

-- Building and filling -----------------------------------------------------------------------

function ns.BuildHome(body, frame)
    home = CreateFrame("Frame", nil, body)
    home:SetAllPoints()
    home:Hide()
    home.PaintRow = paintRow
    -- the fold between the pages
    home.spine = home:CreateTexture(nil, "BACKGROUND", nil, 2)
    home.spine:SetTexture(ns.BOOK_ART .. "Spine")
    home.spine:SetVertexColor(0, 0, 0, 0.95)
    home.spine:SetWidth(84)
    home.frame = frame

    local left = CreateFrame("Frame", nil, home)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(PAGE_W)
    home.left = left
    home.shelfBox = CreateFrame("Frame", nil, left)
    home.shelfBox:SetPoint("TOPLEFT", 0, 0)
    home.shelfBox:SetSize(SHELF_W, 30)
    home.sortBox = CreateFrame("Frame", nil, left)
    home.sortBox:SetPoint("TOPLEFT", 0, 0)
    home.sortBox:SetSize(PAGE_W, 30)
    home.sortW = PAGE_W
    home.list = S.List(left, ROW_H, makeRow, fillRow, ROW_GAP)
    home.list:SetPoint("TOPLEFT", 0, -38)
    home.list:SetPoint("BOTTOMRIGHT", 0, 0)
    home.list.heightOf = heightOf

    local page = CreateFrame("Frame", nil, home)
    page:SetPoint("TOPRIGHT")
    page:SetPoint("BOTTOMRIGHT")
    page:SetWidth(PAGE_W)
    home.page = page
    page.hero = ns.Plate(page, S.R_LG)
    ns.PlateFrame(page.hero)
    page.hero.icon = S.IconBox(page.hero.inner, 64)
    page.hero.icon:SetPoint("CENTER", 0, 14)
    page.hero.shade = page.hero.inner:CreateTexture(nil, "ARTWORK", nil, 2)
    page.hero.shade:SetTexture(ns.BOOK_ART .. "Shade")
    page.hero.shade:SetVertexColor(0, 0, 0, 0.9)
    page.hero.shade:SetPoint("BOTTOMLEFT", 1, 1)
    page.hero.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    page.hero.shade:SetHeight(84)
    local over = CreateFrame("Frame", nil, page.hero.inner)
    over:SetAllPoints()
    page.range = S.Text(over, 13, S.GOOD, nil, "bold")
    page.range:SetPoint("BOTTOMLEFT", 14, 11)
    page.name = ns.Title(over, 26, true)
    page.name:SetPoint("BOTTOMLEFT", page.range, "TOPLEFT", 0, 3)
    page.name:SetPoint("RIGHT", over, "RIGHT", -12, 0)
    page.chipBox = CreateFrame("Frame", nil, page)
    page.chips, page.lines, page.heads = {}, {}, {}
    page.label = S.Text(page, 12, S.GOLD_DIM, nil, "bold")
    page.label:SetWordWrap(false)
    page.note = S.Text(page, 12, S.FAINT)
    page.note:SetJustifyH("RIGHT")
    page.note:SetWordWrap(false)
    page.open = S.Primary(S.FitButton(page, L.OPEN_JOURNAL .. " »", 30, 120))
    page.open:SetPoint("BOTTOMRIGHT")
    page.open:SetScript("OnClick", function() if page.key then open(page.key) end end)
    page.entrance = S.FitButton(page, L.PIN_ENTRANCE, 30, 84)
    page.entrance:SetPoint("RIGHT", page.open, "LEFT", -8, 0)
    page.entrance:SetScript("OnClick", function() if page.key then ns.PinEntrance(page.key) end end)

    function home:Fill(all, lvl, cnt)
        counts, level = cnt, lvl
        shelf = ns.Shelf()
        mode = ns.SortMode(level, shelf)
        contents = ns.Contents(all, mode, level, counts, ns.foldOpen, shelf)
        -- the fold: down the whole sheet in the book, between the pages in the hub
        local book = ns.IsBook and ns.IsBook()
        self.spine:ClearAllPoints()
        if book then
            self.spine:SetPoint("TOP", self.frame, "TOP", 0, -1)
            self.spine:SetPoint("BOTTOM", self.frame, "BOTTOM", 0, 1)
        else
            self.spine:SetPoint("TOP", self, "TOP", 0, 0)
            self.spine:SetPoint("BOTTOM", self, "BOTTOM", 0, 0)
        end
        fillShelf(book)
        fillSort(book)
        -- the title page keeps its dungeon while it is still listed
        local kept
        for _, r in ipairs(contents) do if r.d and r.d.key == ns.peek then kept = true end end
        if not kept then
            local first = ns.FirstOf(contents)
            ns.peek = first and first.key or nil
        end
        self.list:SetData(contents)
        fillPage()
    end
    return home
end

-- For the tests and the previews: the rows shown and the title page's dungeon.
function ns.HomeState()
    return contents, ns.peek, mode, shelf
end

-- The list's rows, for the tests: a row's `click` is its button.
function ns.HomeRows() return home and home.list.rows or {} end
