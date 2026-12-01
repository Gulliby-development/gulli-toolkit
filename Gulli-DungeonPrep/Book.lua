local ADDON, ns = ...
local L = ns.L
local S = ns.Skin

-- The journal as a book. Standing alone, the window lies in a leather cover (Art/CoverH and
-- CoverV, drawn by tools/dungeonprep/book_art.py): the close button is a brass stud on its
-- corner, and inside a dungeon the page tabs and the way back are cloth bookmarks that stick
-- out of its top edge. In the hub the same pages show without the cover. Names are set in the display
-- font (Alegreya SC, Art/Fonts), pressed into the page.

local ART = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\Art\\"
ns.BOOK_ART = ART
-- The cover around the window, in window units; the same numbers as GEOMETRY of book_art.py.
ns.BOOK = { left = 44, right = 44, top = 40, bottom = 36, shadow = 14, k = 2 }

-- The display font --------------------------------------------------------------------------

local FONTS = { bold = ART .. "Fonts\\AlegreyaSC-Bold.ttf", heavy = ART .. "Fonts\\AlegreyaSC-ExtraBold.ttf" }
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local loads, families = {}, {}

-- Whether the client loads the font file. A font added by an update loads only after the game
-- was started again, so until then the names keep the look's title font.
local function canLoad(file)
    if loads[file] == nil then
        loads[file] = false
        local ok, probe = pcall(function() return CreateFrame("Frame"):CreateFontString(nil, "OVERLAY") end)
        if ok and probe and probe.SetFont then
            local fine, answer = pcall(probe.SetFont, probe, file, 14, "")
            loads[file] = fine and answer ~= false
        end
    end
    return loads[file]
end

-- Sets a name's font: Alegreya SC for Latin and Cyrillic, the game's fonts for the rest.
function ns.DisplayFont(region, size, heavy)
    size = math.max(S.MIN_TEXT or 12, math.floor(size or 16))
    local file = heavy and FONTS.heavy or FONTS.bold
    if not canLoad(file) then return S.SetFont(region, size, nil, "title") end
    local key = "GulliJournalDisplay" .. (heavy and "H" or "B") .. size
    if families[key] == nil then
        local made = _G[key]
        if not made and CreateFontFamily then
            local members = {}
            for _, a in ipairs(ALPHABETS) do
                local own = a == "roman" or a == "russian"
                members[#members + 1] = { alphabet = a, file = own and file or S.FontFile("title", a), height = size, flags = "" }
            end
            local ok, f = pcall(CreateFontFamily, key, members)
            made = ok and f or false
        end
        families[key] = made or false
    end
    if families[key] then region:SetFontObject(families[key]) else region:SetFont(file, size, "") end
end

-- A name pressed into the page: gold in the display font, the game's dark shadow under it and
-- a faint light line over it. Returns the text; SetText fills both.
function ns.Title(parent, size, heavy, color)
    local hi = parent:CreateFontString(nil, "ARTWORK")
    ns.DisplayFont(hi, size, heavy)
    hi:SetTextColor(1, 0.96, 0.78, 0.28)
    hi:SetJustifyH("LEFT")
    hi:SetWordWrap(false)
    local t = parent:CreateFontString(nil, "OVERLAY")
    ns.DisplayFont(t, size, heavy)
    t:SetShadowOffset(1, -2)
    t:SetShadowColor(0, 0, 0, 0.9)
    local c = color or S.GOLD
    t:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    hi:SetPoint("TOPLEFT", t, "TOPLEFT", 0, 1)
    hi:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 0, 1)
    rawset(t, "gulliHi", hi)
    rawset(hi, "gulliTwin", true) -- the same words twice: the previews do not call it an overlap
    local set, justify = t.SetText, t.SetJustifyH
    rawset(t, "SetText", function(self, text) set(self, text); hi:SetText(text) end)
    rawset(t, "SetJustifyH", function(self, how) justify(self, how); hi:SetJustifyH(how) end)
    return t
end

-- A picture in a double gold edge, like a plate glued on the page: frame.art is its texture.
function ns.Plate(parent, radius)
    local f = CreateFrame("Frame", nil, parent)
    S.Box(f, { 0, 0, 0, 1 }, { 0.49, 0.38, 0.20, 1 }, radius or S.R_MD)
    f.inner = CreateFrame("Frame", nil, f)
    f.inner:SetPoint("TOPLEFT", 2, -2)
    f.inner:SetPoint("BOTTOMRIGHT", -2, 2)
    S.Box(f.inner, S.INPUT, { 0, 0, 0, 1 }, radius or S.R_MD)
    f.art = f.inner:CreateTexture(nil, "ARTWORK")
    f.art:SetPoint("TOPLEFT", 1, -1)
    f.art:SetPoint("BOTTOMRIGHT", -1, 1)
    return f
end

-- The painted ornaments -------------------------------------------------------------------
-- Only the book wears them (Art/FrameBoss, FramePlate, Flourish, drawn by book_art.py from the
-- paintings in tools/dungeonprep/book/ornaments): in the hub the pages keep the shared look.
-- Each registers a function that shows or hides it; ns.BookDress calls them.

local ornaments = {}
local function ornament(fn)
    ornaments[#ornaments + 1] = fn
    fn(ns.IsBook and ns.IsBook() or false)
end

local function above(parent, by)
    local f = CreateFrame("Frame", nil, parent)
    local level = parent.GetFrameLevel and tonumber(parent:GetFrameLevel())
    if f.SetFrameLevel and level then f:SetFrameLevel(level + by) end
    if f.EnableMouse then f:EnableMouse(false) end
    return f
end

-- The carved frame around a boss's model: it lies over the holder's edge, the model inside it.
function ns.BossFrame(holder, model)
    local f = above(holder, 6)
    f:SetPoint("TOPLEFT", -7, 7)
    f:SetPoint("BOTTOMRIGHT", 7, -7)
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetTexture(ART .. "FrameBoss")
    t:SetAllPoints()
    ornament(function(on)
        f:SetShown(on)
        local d = on and 9 or 2
        model:ClearAllPoints()
        model:SetPoint("TOPLEFT", d, -d)
        model:SetPoint("BOTTOMRIGHT", -d, d)
    end)
    return f
end

-- The gilded frame of a plate (ns.Plate), in nine parts so it fits any size.
function ns.PlateFrame(plate)
    local f = above(plate, 8)
    f:SetPoint("TOPLEFT", -5, 5)
    f:SetPoint("BOTTOMRIGHT", 5, -5)
    local C, q = 26, 0.25
    local function part(l, r, t, b)
        local x = f:CreateTexture(nil, "OVERLAY")
        x:SetTexture(ART .. "FramePlate")
        x:SetTexCoord(l, r, t, b)
        return x
    end
    local tl, tr = part(0, q, 0, q), part(1 - q, 1, 0, q)
    local bl, br = part(0, q, 1 - q, 1), part(1 - q, 1, 1 - q, 1)
    for x, at in pairs({ [tl] = "TOPLEFT", [tr] = "TOPRIGHT", [bl] = "BOTTOMLEFT", [br] = "BOTTOMRIGHT" }) do
        x:SetSize(C, C)
        x:SetPoint(at)
    end
    local top, bottom = part(q, 1 - q, 0, q), part(q, 1 - q, 1 - q, 1)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left, right = part(0, q, q, 1 - q), part(1 - q, 1, q, 1 - q)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    ornament(function(on) f:SetShown(on) end)
    return f
end

-- A gold line with a knot of branches in its middle, for a heading: the knot keeps its shape,
-- the lines beside it take the rest. The caller places it and shows it only in the book.
function ns.Flourish(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(16)
    local k0, k1 = 0.41, 0.59
    local knot = f:CreateTexture(nil, "ARTWORK")
    knot:SetTexture(ART .. "Flourish")
    knot:SetTexCoord(k0, k1, 0, 1)
    knot:SetSize(math.floor((k1 - k0) * 128 + 0.5), 16)
    knot:SetPoint("CENTER")
    local l = f:CreateTexture(nil, "ARTWORK")
    l:SetTexture(ART .. "Flourish")
    l:SetTexCoord(0, k0, 0, 1)
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMRIGHT", knot, "BOTTOMLEFT")
    local r = f:CreateTexture(nil, "ARTWORK")
    r:SetTexture(ART .. "Flourish")
    r:SetTexCoord(k1, 1, 0, 1)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMLEFT", knot, "BOTTOMRIGHT")
    for _, x in ipairs({ knot, l, r }) do x:SetVertexColor(1, 1, 1, 0.85) end
    return f
end

-- The cover -------------------------------------------------------------------------------

local book

local function band(frame, file, l, r, t, b)
    local x = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    x:SetTexture(ART .. file)
    x:SetTexCoord(l, r, t, b)
    return x
end

-- The bookmarks ------------------------------------------------------------------------------
-- The page tabs and the way back are cloth bookmarks that stick out of the book's top edge
-- (Art/Ribbon, a pale cloth tinted here, and Art/RibbonTrim, its gold thread). The open page's
-- bookmark is pulled further out and has the full colour; the others sit lower and darker.

-- One colour per page tab, in the tabs' order; a new tab gets its colour here.
ns.BOOK_RIBBONS = {
    { 0.70, 0.17, 0.15 }, -- Bosses: crimson
    { 0.78, 0.55, 0.14 }, -- Loot: amber
    { 0.25, 0.50, 0.24 }, -- Quests: green
    { 0.20, 0.42, 0.68 }, -- Chains: blue
    { 0.50, 0.28, 0.64 }, -- Map: violet
    { 0.50, 0.44, 0.38 }, -- Settings: undyed linen
}
ns.BOOK_RIBBON_BACK = { 0.93, 0.84, 0.62 } -- the way back: parchment, with dark words
ns.RIBBON_H, ns.RIBBON_OPEN_H = 27, 34
local CAP, CAP_U = 12, 24 / 128

local function bookmark(frame, text, onClick, color, back)
    local b = CreateFrame("Button", nil, frame)
    b:SetHeight(ns.RIBBON_H)
    b.cloth, b.trim = {}, {}
    for _, set in ipairs({ { b.cloth, "Ribbon", "BACKGROUND" }, { b.trim, "RibbonTrim", "BORDER" } }) do
        local l = b:CreateTexture(nil, set[3])
        l:SetTexture(ART .. set[2])
        l:SetTexCoord(0, CAP_U, 0, 1)
        l:SetPoint("TOPLEFT")
        l:SetPoint("BOTTOMLEFT")
        l:SetWidth(CAP)
        local r = b:CreateTexture(nil, set[3])
        r:SetTexture(ART .. set[2])
        r:SetTexCoord(1 - CAP_U, 1, 0, 1)
        r:SetPoint("TOPRIGHT")
        r:SetPoint("BOTTOMRIGHT")
        r:SetWidth(CAP)
        local m = b:CreateTexture(nil, set[3])
        m:SetTexture(ART .. set[2])
        m:SetTexCoord(CAP_U, 1 - CAP_U, 0, 1)
        m:SetPoint("TOPLEFT", l, "TOPRIGHT")
        m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
        set[1][1], set[1][2], set[1][3] = l, m, r
    end
    b.text = b:CreateFontString(nil, "OVERLAY")
    ns.DisplayFont(b.text, 13)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetWordWrap(false)
    b.text:SetText(text)
    b:SetWidth(math.floor((tonumber(b.text:GetStringWidth()) or 40) + 30))
    b.color, b.back, b.over, b.on = color, back or false, false, false
    rawset(b, "gulliOutside", true) -- it stands on the cover, outside the window, on purpose
    function b:Paint(on)
        self.on = on
        local open = on or self.back
        self:SetHeight(on and ns.RIBBON_OPEN_H or ns.RIBBON_H)
        local k = open and (self.over and 1.08 or 1) or (self.over and 0.84 or 0.66)
        local c = self.color
        for _, t in ipairs(self.cloth) do
            t:SetVertexColor(math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1)
        end
        for _, t in ipairs(self.trim) do t:SetVertexColor(1, 1, 1, open and 1 or 0.45) end
        if self.back then
            self.text:SetTextColor(0.16, 0.09, 0.03, 1)
            self.text:SetShadowColor(1, 0.95, 0.80, 0.35)
            self.text:SetShadowOffset(0, -1)
        else
            if on then self.text:SetTextColor(1, 0.95, 0.80, 1)
            elseif self.over then self.text:SetTextColor(0.95, 0.90, 0.78, 1)
            else self.text:SetTextColor(0.82, 0.76, 0.64, 1) end
            self.text:SetShadowColor(0, 0, 0, 0.9)
            self.text:SetShadowOffset(1, -1)
        end
    end
    b:SetScript("OnEnter", function(self) self.over = true; self:Paint(self.on) end)
    b:SetScript("OnLeave", function(self) self.over = false; self:Paint(self.on) end)
    b:SetScript("OnClick", function() if PlaySound then pcall(PlaySound, 836) end onClick() end)
    b:Paint(false)
    return b
end

local function build(frame)
    local B, k = ns.BOOK, ns.BOOK.k
    book = { frame = frame, tabs = {} }
    local outL, outT = B.left + B.shadow, B.top + B.shadow
    local fullW = frame.size[1] + B.left + B.right + 2 * B.shadow
    local topH, bottomH = B.top + B.shadow, B.bottom + B.shadow
    local sideH = frame.size[2]
    -- the four bands of the cover, under the window's own fill
    local top = band(frame, "CoverH", 0, fullW * k / 2048, 0, topH * k / 256)
    top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -outL, 0)
    top:SetSize(fullW, topH)
    local bottom = band(frame, "CoverH", 0, fullW * k / 2048, topH * k / 256, (topH + bottomH) * k / 256)
    bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -outL, 0)
    bottom:SetSize(fullW, bottomH)
    local left = band(frame, "CoverV", 0, outL * k / 256, 0, sideH * k / 2048)
    left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
    left:SetSize(outL, sideH)
    local right = band(frame, "CoverV", outL * k / 256, (outL + B.right + B.shadow) * k / 256, 0, sideH * k / 2048)
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
    right:SetSize(B.right + B.shadow, sideH)
    book.bands = { top, bottom, left, right }
    -- the leather can be held and dragged like the header
    book.grips = {}
    for i, p in ipairs({ { "BOTTOMLEFT", "TOPLEFT", -B.left, 0, frame.size[1] + B.left + B.right, B.top },
                         { "TOPLEFT", "BOTTOMLEFT", -B.left, 0, frame.size[1] + B.left + B.right, B.bottom },
                         { "TOPRIGHT", "TOPLEFT", 0, 0, B.left, sideH }, { "TOPLEFT", "TOPRIGHT", 0, 0, B.right, sideH } }) do
        local g = CreateFrame("Frame", nil, frame)
        g:SetPoint(p[1], frame, p[2], p[3], p[4])
        g:SetSize(p[5], p[6])
        g:EnableMouse(true)
        g:RegisterForDrag("LeftButton")
        g:SetScript("OnDragStart", function() if not frame.docked then frame:StartMoving() end end)
        g:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
        book.grips[i] = g
    end
    -- the close button: a brass stud on the cover's corner
    local stud = CreateFrame("Button", nil, book.grips[1])
    stud:SetSize(30, 30)
    stud:SetPoint("CENTER", frame, "TOPRIGHT", B.right - 20, B.top - 19)
    stud.face = stud:CreateTexture(nil, "ARTWORK")
    stud.face:SetTexture(ART .. "Stud")
    stud.face:SetAllPoints()
    stud.face:SetVertexColor(0.86, 0.86, 0.86, 1)
    stud:SetScript("OnEnter", function(self) self.face:SetVertexColor(1, 1, 1, 1) end)
    stud:SetScript("OnLeave", function(self) self.face:SetVertexColor(0.86, 0.86, 0.86, 1) end)
    stud:SetScript("OnClick", function() frame.close:GetScript("OnClick")(frame.close) end)
    book.stud = stud
    -- the clasp on the fore edge, its hook over the pages; and a parchment grain on the pages
    local clasp = above(book.grips[4], 30)
    clasp:SetSize(68, 34)
    clasp:SetPoint("RIGHT", frame, "RIGHT", B.right + 8, 0)
    clasp.art = clasp:CreateTexture(nil, "OVERLAY")
    clasp.art:SetTexture(ART .. "Clasp")
    clasp.art:SetAllPoints()
    rawset(clasp, "gulliOutside", true)
    book.clasp = clasp
    book.paper = frame:CreateTexture(nil, "BORDER")
    book.paper:SetTexture(ART .. "Paper")
    book.paper:SetPoint("TOPLEFT", 1, -1)
    book.paper:SetPoint("BOTTOMRIGHT", -1, 1)
    book.paper:SetVertexColor(1, 0.92, 0.74, 0.10)
    -- the dividers: the way back on the left, the dungeon's pages on the right
    book.back = bookmark(book.grips[1], "« " .. L.ALL_DUNGEONS, function()
        ns.home, ns.openQuest = true, nil
        ns.Refresh()
    end, ns.BOOK_RIBBON_BACK, true)
    book.back:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 14, -1)
    return book
end

-- The page tabs as bookmarks: Book.lua draws them, UI.lua names them and says which is open.
function ns.BookTabs(labels, selected, onClick)
    if not book then return end
    local last
    for i = #labels, 1, -1 do
        local b = book.tabs[i]
        if not b then
            b = bookmark(book.grips[1], labels[i], function() onClick(i) end,
                ns.BOOK_RIBBONS[i] or ns.BOOK_RIBBONS[#ns.BOOK_RIBBONS])
            book.tabs[i] = b
        end
        b:ClearAllPoints()
        if last then b:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT", -1, 0)
        else b:SetPoint("BOTTOMRIGHT", book.frame, "TOPRIGHT", -18, -1) end
        b:Paint(i == selected)
        last = b
    end
end

-- A page tab's bookmark, for the tests.
function ns.BookTab(i) return book and book.tabs[i] end

-- Whether the window is a book now: it stands alone (never inside the hub).
function ns.IsBook()
    return book ~= nil and not book.frame.docked
end

-- Puts the cover on or takes it off, by where the window stands; `home` hides the dividers.
function ns.BookDress(frame, home)
    if not book then
        if frame.docked then return false end
        build(frame)
    end
    local on = not frame.docked
    for _, t in ipairs(book.bands) do t:SetShown(on) end
    for _, g in ipairs(book.grips) do g:SetShown(on) end
    book.stud:SetShown(on)
    book.clasp:SetShown(on)
    book.paper:SetShown(on)
    for _, fn in ipairs(ornaments) do fn(on) end
    ns.bookOrnate = on
    book.back:SetShown(on and not home)
    for _, b in ipairs(book.tabs) do b:SetShown(on and not home) end
    if on then
        -- the pages: one sheet under the header too, no bar of its own and no second shadow
        for _, sh in ipairs(frame.shadow or {}) do sh:Hide() end
        S.Fill(frame.bar, S.CLEAR)
        S.ShowGlass(frame.bar, false)
        if rawget(frame, "headLine") then frame.headLine:SetVertexColor(1, 0.82, 0, 0) end
        S.SetBorder(frame, { 0, 0, 0, 0.85 })
        frame.close:Hide()
        local B = ns.BOOK
        if frame.SetClampRectInsets then frame:SetClampRectInsets(-B.left, B.right, B.top, -B.bottom) end
    elseif frame.SetClampRectInsets then
        -- in the hub the cover's room must not count: at the screen's edge it pushed the pages aside
        frame:SetClampRectInsets(0, 0, 0, 0)
    end
    return on
end

-- The book keeps the screen's scale with its cover on: the window's own fit counts the leather.
function ns.BookScale(frame)
    rawset(frame, "rescale", function(f)
        local B = ns.BOOK
        S.ApplyScale(f, S.FitScale(f.size[1] + B.left + B.right, f.size[2] + B.top + B.bottom))
    end)
end
