local ADDON, ns = ...
local S = ns.Skin

-- The advisor as a book, like Dungeon Journal's and My BiS List's (owner's word of 2026-12-12),
-- in a moss-green leather. Standing alone, the window lies in a leather cover (Art/CoverH and
-- CoverV, dyed by tools/buffadvisor/book_art.py from the journal's): the page tabs are cloth bookmarks on its top
-- edge, the close button a stud on its corner, names are set in Alegreya SC (Art/Fonts) and the
-- buttons are cloth. In the hub the same pages keep the shared look. Nothing here is built
-- before the window first shows alone.

local ART = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\Art\\"
ns.BOOK_ART = ART
-- The cover around the window, in window units; the same numbers as the journal's.
ns.BOOK = { left = 44, right = 44, top = 40, bottom = 36, shadow = 14, k = 2 }

-- The display font ---------------------------------------------------------------------------

local FONTS = { bold = ART .. "Fonts\\AlegreyaSC-Bold.ttf", heavy = ART .. "Fonts\\AlegreyaSC-ExtraBold.ttf" }
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local families = {}

-- Whether the client loads the font file. A font added by an update loads only after the game
-- was started again, so until then the names keep the look's title font.
local function canLoad(file)
    local ask = rawget(S, "CanLoadFont")
    if ask then return ask(file) end
    return true
end

-- Sets a name's font: Alegreya SC for Latin and Cyrillic, the game's fonts for the rest.
function ns.DisplayFont(region, size, heavy)
    size = math.max(S.MIN_TEXT or 12, math.floor(size or 16))
    local file = heavy and FONTS.heavy or FONTS.bold
    if not canLoad(file) then return S.SetFont(region, size, nil, "title") end
    local key = "GulliBuffDisplay" .. (heavy and "H" or "B") .. size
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

-- The ornaments ------------------------------------------------------------------------------
-- Only the book wears them. Each registers a function that shows or hides it; ns.BookDress
-- calls them all when the window changes between standing alone and the hub.

local ornaments = {}
local book
local function ornament(fn)
    ornaments[#ornaments + 1] = fn
    fn(ns.IsBook and ns.IsBook() or false)
end
ns.BookOrnament = ornament

-- A text that is set in the display font in the book and in the skin's font in the hub.
function ns.BookFont(region, bookSize, heavy, size, face)
    ornament(function(on)
        if on then ns.DisplayFont(region, bookSize, heavy) else S.SetFont(region, size, nil, face) end
    end)
    return region
end

-- A texture or frame only the book shows.
function ns.BookOnly(region)
    ornament(function(on) region:SetShown(on) end)
    return region
end

-- A box of the skin that is a bare page in the book (no fill, no edge) and a card in the hub.
function ns.BookPage(f, bg, border)
    ornament(function(on)
        S.Fill(f, on and S.CLEAR or bg)
        S.SetBorder(f, on and S.CLEAR or border)
    end)
    return f
end

-- The book's buttons are cloth like its bookmarks (Art/Button and its gold cord, tinted by the
-- button's kind); the skin's box hides meanwhile. Small icon buttons and ghosts stay as they are.
ns.BOOK_BUTTONS = {
    normal = { 0.36, 0.40, 0.44 },  -- grey linen
    primary = { 0.74, 0.52, 0.16 }, -- amber
    danger = { 0.66, 0.17, 0.15 },  -- crimson
}
local CLOTH_CAP, CLOTH_U = 12, 24 / 128

local function cloth(b)
    local art = { cloth = {}, trim = {} }
    for _, set in ipairs({ { art.cloth, "Button", -6 }, { art.trim, "ButtonTrim", -5 } }) do
        local l = b:CreateTexture(nil, "BACKGROUND", nil, set[3])
        l:SetTexture(ART .. set[2]); l:SetTexCoord(0, CLOTH_U, 0, 1)
        l:SetPoint("TOPLEFT", -1, 1); l:SetPoint("BOTTOMLEFT", -1, -1); l:SetWidth(CLOTH_CAP)
        local r = b:CreateTexture(nil, "BACKGROUND", nil, set[3])
        r:SetTexture(ART .. set[2]); r:SetTexCoord(1 - CLOTH_U, 1, 0, 1)
        r:SetPoint("TOPRIGHT", 1, 1); r:SetPoint("BOTTOMRIGHT", 1, -1); r:SetWidth(CLOTH_CAP)
        local m = b:CreateTexture(nil, "BACKGROUND", nil, set[3])
        m:SetTexture(ART .. set[2]); m:SetTexCoord(CLOTH_U, 1 - CLOTH_U, 0, 1)
        m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
        set[1][1], set[1][2], set[1][3] = l, m, r
    end
    return art
end

local function dress(b)
    local kind = rawget(b, "kind") or "normal"
    local c = ns.BOOK_BUTTONS[kind]
    local on = ns.bookOrnate and c ~= nil
        and (tonumber(b:GetWidth()) or 0) >= 44 and (tonumber(b:GetHeight()) or 0) >= 24
    local art = rawget(b, "gulliCloth")
    if on and not art then
        art = cloth(b)
        rawset(b, "gulliCloth", art)
    end
    if not art then return end
    local kept = rawget(b, "gulliBox")
    if on and not kept then
        -- the skin's box goes clear and stays so: its paint finds nothing to colour
        S.Fill(b, S.CLEAR); S.SetBorder(b, S.CLEAR)
        rawset(b, "gulliBox", { b.fills, b.edges })
        b.fills, b.edges = {}, {}
    elseif not on and kept then
        b.fills, b.edges = kept[1], kept[2]
        rawset(b, "gulliBox", nil)
        local leave = b:GetScript("OnLeave")
        if leave then leave(b) end
    end
    for _, list in pairs(art) do for _, t in ipairs(list) do t:SetShown(on) end end
    if not on then return end
    local able = not b.IsEnabled or b:IsEnabled()
    local k = (not able and 0.55) or (rawget(b, "down") and 0.82) or (rawget(b, "hover") and 1.2) or 1
    for _, t in ipairs(art.cloth) do
        t:SetVertexColor(math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1)
    end
    for _, t in ipairs(art.trim) do t:SetVertexColor(1, 1, 1, able and 1 or 0.4) end
end
ns.BookButton = dress

local plainButton = S.Button
function S.Button(...)
    local b = plainButton(...)
    for _, ev in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp", "OnShow", "OnSizeChanged" }) do
        b:HookScript(ev, dress)
    end
    ornament(function() dress(b) end)
    return b
end

-- A track of choices (S.Tabs) is a row of cloth buttons in the book: the chosen one amber with
-- its gold cord, the others dark linen; the skin's track and its plate hide meanwhile. In the
-- hub the track looks like every other module's.
local TAB_ON, TAB_OFF = { 0.74, 0.52, 0.16 }, { 0.22, 0.27, 0.20 }
function ns.ClothTabs(t)
    local arts, on = {}, false
    local function paint()
        for i, b in ipairs(t.buttons) do
            local art = arts[i]
            if on and not art then
                art = cloth(b)
                arts[i] = art
            end
            local sel = t.selected == i
            if art then
                local c = sel and TAB_ON or TAB_OFF
                local k = (not sel and rawget(b, "gulliOver")) and 1.4 or 1
                for _, x in ipairs(art.cloth) do
                    x:SetShown(on)
                    x:SetVertexColor(math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1)
                end
                for _, x in ipairs(art.trim) do
                    x:SetShown(on)
                    x:SetVertexColor(1, 1, 1, sel and 1 or 0.4)
                end
            end
            if on then
                S.Fill(b, S.CLEAR)
                if sel then b.text:SetTextColor(1, 0.95, 0.80, 1) else b.text:SetTextColor(0.84, 0.78, 0.66, 1) end
            else
                local c = sel and S.TEXT or S.MUTED
                b.text:SetTextColor(c[1], c[2], c[3], 1)
            end
        end
        t.indicator:SetShown(not on)
        S.Fill(t.frame, on and S.CLEAR or S.INPUT)
        S.SetBorder(t.frame, on and S.CLEAR or S.LINE)
    end
    local select = t.Select
    function t:Select(i, quiet)
        select(self, i, quiet)
        paint()
    end
    for _, b in ipairs(t.buttons) do
        b:HookScript("OnEnter", function(self) rawset(self, "gulliOver", true); paint() end)
        b:HookScript("OnLeave", function(self) rawset(self, "gulliOver", nil); paint() end)
    end
    ornament(function(o) on = o and true or false; paint() end)
    return t
end

-- A counter of the book (a stat in the header) is a tag of the same cloth, dark and with a
-- faint cord. In the hub it shows nothing of its own.
local TAG_CLOTH = { 0.18, 0.24, 0.16 }
function ns.ClothTag(f, color)
    local art
    ornament(function(on)
        if on and not art then
            art = cloth(f)
            local c = color or TAG_CLOTH
            for _, t in ipairs(art.cloth) do t:SetVertexColor(c[1], c[2], c[3], 1) end
            for _, t in ipairs(art.trim) do t:SetVertexColor(1, 1, 1, 0.55) end
        end
        if not art then return end
        for _, list in pairs(art) do for _, t in ipairs(list) do t:SetShown(on) end end
    end)
    return f
end

-- A gold line with a knot of branches in its middle: the knot keeps its shape, the lines
-- beside it take the rest. The caller places it and shows it only in the book.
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
    if f.EnableMouse then f:EnableMouse(false) end
    return f
end

-- A strip of parchment under a table's head: the head's words stand dark on it. Textures of
-- the parent itself, so the head's texts (its own too) stay over them. band:Place(y) sets it
-- y under the parent's top, band:SetShown shows it.
ns.BOOK_INK = { 0.16, 0.10, 0.04, 1 }
function ns.HeadBand(parent)
    local band = {}
    local fill = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetColorTexture(0.80, 0.70, 0.49, 1)
    fill:SetHeight(20)
    local hi = parent:CreateTexture(nil, "BACKGROUND", nil, 3)
    hi:SetPoint("TOPLEFT", fill, "TOPLEFT"); hi:SetPoint("TOPRIGHT", fill, "TOPRIGHT"); hi:SetHeight(1)
    hi:SetColorTexture(1, 0.95, 0.80, 0.55)
    local lo = parent:CreateTexture(nil, "BACKGROUND", nil, 3)
    lo:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT"); lo:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT"); lo:SetHeight(1)
    lo:SetColorTexture(0.30, 0.22, 0.10, 0.9)
    band.fill = fill
    function band:Place(y)
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
        fill:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -y)
    end
    function band:SetShown(on)
        on = on and true or false
        self.on = on
        fill:SetShown(on); hi:SetShown(on); lo:SetShown(on)
    end
    band:Place(0)
    band:SetShown(false)
    return band
end

-- The bookmarks ------------------------------------------------------------------------------
-- The page tabs are cloth bookmarks that stick out of the book's top edge (Art/Ribbon tinted
-- here, Art/RibbonTrim its gold thread). The open page's is pulled further out in full colour.

-- One colour per page tab, in the tabs' order; a new tab gets its colour here.
ns.BOOK_RIBBONS = {
    { 0.78, 0.55, 0.14 }, -- Kit: amber
    { 0.62, 0.20, 0.17 }, -- Raid: crimson
    { 0.30, 0.42, 0.62 }, -- Library: blue
    { 0.46, 0.46, 0.46 }, -- Settings: grey linen
}
ns.RIBBON_H, ns.RIBBON_OPEN_H = 27, 34
local CAP, CAP_U = 12, 24 / 128

local function bookmark(parent, text, onClick, color)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ns.RIBBON_H)
    b.cloth, b.trim = {}, {}
    for _, set in ipairs({ { b.cloth, "Ribbon", "BACKGROUND" }, { b.trim, "RibbonTrim", "BORDER" } }) do
        local l = b:CreateTexture(nil, set[3])
        l:SetTexture(ART .. set[2])
        l:SetTexCoord(0, CAP_U, 0, 1)
        l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(CAP)
        local r = b:CreateTexture(nil, set[3])
        r:SetTexture(ART .. set[2])
        r:SetTexCoord(1 - CAP_U, 1, 0, 1)
        r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(CAP)
        local m = b:CreateTexture(nil, set[3])
        m:SetTexture(ART .. set[2])
        m:SetTexCoord(CAP_U, 1 - CAP_U, 0, 1)
        m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
        set[1][1], set[1][2], set[1][3] = l, m, r
    end
    b.text = b:CreateFontString(nil, "OVERLAY")
    ns.DisplayFont(b.text, 13)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetWordWrap(false)
    b.text:SetText(text)
    b:SetWidth(math.floor((tonumber(b.text:GetStringWidth()) or 40) + 30))
    b.color, b.over, b.on = color, false, false
    rawset(b, "gulliOutside", true) -- it stands on the cover, outside the window, on purpose
    function b:Paint(on)
        self.on = on
        self:SetHeight(on and ns.RIBBON_OPEN_H or ns.RIBBON_H)
        local k = on and (self.over and 1.08 or 1) or (self.over and 0.84 or 0.66)
        local c = self.color
        for _, t in ipairs(self.cloth) do
            t:SetVertexColor(math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1)
        end
        for _, t in ipairs(self.trim) do t:SetVertexColor(1, 1, 1, on and 1 or 0.45) end
        if on then self.text:SetTextColor(1, 0.95, 0.80, 1)
        elseif self.over then self.text:SetTextColor(0.95, 0.90, 0.78, 1)
        else self.text:SetTextColor(0.82, 0.76, 0.64, 1) end
        self.text:SetShadowColor(0, 0, 0, 0.9)
        self.text:SetShadowOffset(1, -1)
    end
    b:SetScript("OnEnter", function(self) self.over = true; self:Paint(self.on) end)
    b:SetScript("OnLeave", function(self) self.over = false; self:Paint(self.on) end)
    b:SetScript("OnClick", function() if PlaySound then pcall(PlaySound, 836) end onClick() end)
    b:Paint(false)
    return b
end

-- The cover ----------------------------------------------------------------------------------

local function band(frame, file, l, r, t, b)
    local x = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    x:SetTexture(ART .. file)
    x:SetTexCoord(l, r, t, b)
    return x
end

local function build(frame)
    local B, k = ns.BOOK, ns.BOOK.k
    book = { frame = frame, tabs = {} }
    local outL = B.left + B.shadow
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
    -- dark leather under the seam between the pages and the cover and under the round corners
    local under = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    under:SetColorTexture(0.05, 0.07, 0.045, 1)
    under:SetPoint("TOPLEFT", -4, 4)
    under:SetPoint("BOTTOMRIGHT", 4, -4)
    book.bands = { top, bottom, left, right, under }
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
        rawset(g, "gulliOutside", true)
        book.grips[i] = g
    end
    -- the close button: a stud on the cover's corner
    local stud = CreateFrame("Button", nil, book.grips[1])
    stud:SetSize(30, 30)
    stud:SetPoint("CENTER", frame, "TOPRIGHT", B.right - 20, B.top - 19)
    rawset(stud, "gulliOutside", true)
    stud.face = stud:CreateTexture(nil, "ARTWORK")
    stud.face:SetTexture(ART .. "Stud")
    stud.face:SetAllPoints()
    stud.face:SetVertexColor(0.86, 0.86, 0.86, 1)
    stud:SetScript("OnEnter", function(self) self.face:SetVertexColor(1, 1, 1, 1) end)
    stud:SetScript("OnLeave", function(self) self.face:SetVertexColor(0.86, 0.86, 0.86, 1) end)
    stud:SetScript("OnClick", function() frame.close:GetScript("OnClick")(frame.close) end)
    book.stud = stud
    -- the pages: a dim parchment, darker toward their edges
    book.paper = frame:CreateTexture(nil, "BORDER")
    book.paper:SetTexture(ART .. "Paper")
    book.paper:SetPoint("TOPLEFT", 1, -1)
    book.paper:SetPoint("BOTTOMRIGHT", -1, 1)
    book.shade = frame:CreateTexture(nil, "BORDER", nil, 1)
    book.shade:SetTexture(ART .. "PageShade")
    book.shade:SetPoint("TOPLEFT", 1, -1)
    book.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    return book
end

-- The page tabs as bookmarks: Book.lua draws them, UI.lua names them and says which is open.
function ns.BookTabs(labels, selected, onClick)
    if not book then return end
    local last
    for i = #labels, 1, -1 do
        local b = book.tabs[i]
        if not b then
            b = bookmark(book.grips[1], labels[i], function() onClick(i) end, ns.BOOK_RIBBONS[i] or ns.BOOK_RIBBONS[#ns.BOOK_RIBBONS])
            book.tabs[i] = b
        end
        b:ClearAllPoints()
        if last then b:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT", -1, 0)
        else b:SetPoint("BOTTOMRIGHT", book.frame, "TOPRIGHT", -18, -1) end
        b:Paint(i == selected)
        b:SetShown(ns.IsBook())
        last = b
    end
end
function ns.BookTab(i) return book and book.tabs[i] end
function ns.BookParts() return book end

-- Whether the window is a book now: it stands alone (never inside the hub).
function ns.IsBook()
    return book ~= nil and not book.frame.docked
end

-- Puts the cover on or takes it off, by where the window stands. Returns whether it is on.
function ns.BookDress(frame)
    if not book then
        if frame.docked then return false end
        build(frame)
    end
    local on = not frame.docked
    for _, t in ipairs(book.bands) do t:SetShown(on) end
    for _, g in ipairs(book.grips) do g:SetShown(on) end
    book.stud:SetShown(on)
    book.paper:SetShown(on)
    book.shade:SetShown(on)
    ns.bookOrnate = on
    for _, fn in ipairs(ornaments) do fn(on) end
    for _, b in ipairs(book.tabs) do b:SetShown(on) end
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
        -- in the hub the cover's room must not count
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
