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
local families = {}
ns.fontT0 = GetTime and GetTime() or 0

-- Whether the client loads the font file. A font added by an update loads only after the game
-- was started again, so until then the names keep the look's title font.
local function canLoad(file)
    if ns.forceFonts then return true end -- /gdj fonts force: skip the check, to see what the client does
    local ask = rawget(S, "CanLoadFont")
    if ask then return ask(file) end
    return true
end

-- Asked at load, so the client has read both files by the time the window opens.
canLoad(FONTS.bold); canLoad(FONTS.heavy)

-- /gdj fonts: what the client says about our font files, for a bug report.
-- It asks each file three times (now, 3 and 10 seconds later), each time two ways: h = a new
-- hidden text, s = one shown text with letters, so it tells a file that loads late from one
-- that never loads. Letters: t taken, f refused, E error; then g when GetFont gives the file
-- back (n when not) and the width of the sample text, which differs from font to font.
local shown = {}
local function askFile(file)
    local function mark(fine, answer) return (not fine) and "E" or (answer == false and "f" or "t") end
    local h = CreateFrame("Frame"):CreateFontString(nil, "OVERLAY")
    local a = mark(pcall(h.SetFont, h, file, 14, ""))
    local t = shown[file]
    if not t then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(200, 20)
        holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        holder:SetAlpha(0.02)
        t = holder:CreateFontString(nil, "OVERLAY")
        t:SetPoint("LEFT")
        shown[file] = t
    end
    local b = mark(pcall(t.SetFont, t, file, 14, ""))
    local c, d = "-", "-"
    pcall(function()
        t:SetText("Ag Жя 123")
        local have = t:GetFont()
        c = (type(have) == "string" and have:lower():gsub("/", "\\") == file:lower()) and "g" or "n"
        d = tostring(math.floor(t:GetStringWidth() or 0))
    end)
    return a .. b .. c .. d
end
function ns.FontDiag(say)
    local out = {}
    say = say or function(line) out[#out + 1] = line end
    local addons = "Interface\\AddOns\\"
    local own = addons .. tostring(ADDON) .. "\\"
    local files = {
        { "euiFira", addons .. "EllesmereUI\\media\\fonts\\FiraSans Medium.ttf" },
        { "euiHigh", addons .. "EllesmereUI\\media\\fonts\\EUI Highway.ttf" },
        { "W400", own .. "Art\\Fonts\\Test\\W400.ttf" },
        { "W700b", own .. "Art\\Fonts\\Test\\W700b.ttf" },
        { "FiraM", own .. "Media\\Fonts\\FiraSans-Medium.ttf" },
        { "FiraB", own .. "Media\\Fonts\\FiraSans-Bold.ttf" },
        { "AlegB", own .. "Art\\Fonts\\AlegreyaSC-Bold.ttf" },
        { "AlegX", own .. "Art\\Fonts\\AlegreyaSC-ExtraBold.ttf" },
        { "Friz", "Fonts\\FRIZQT__.TTF" },
    }
    local function round(label)
        local parts = {}
        for _, f in ipairs(files) do parts[#parts + 1] = f[1] .. "=" .. askFile(f[2]) end
        say(label .. ": " .. table.concat(parts, " "))
    end
    local state = rawget(S, "FontState")
    if state then
        local loads, waiting, tries = state()
        local l, w = {}, {}
        for file in pairs(loads) do l[#l + 1] = file:match("[^\\/]+$") end
        for file in pairs(waiting) do w[#w + 1] = file:match("[^\\/]+$") end
        say("skin tries=" .. tostring(tries) .. " loaded: " .. table.concat(l, ",") .. " waiting: " .. table.concat(w, ","))
    end
    local t = CreateFrame("Frame"):CreateFontString(nil, "OVERLAY")
    S.SetFont(t, 13)
    local a = t:GetFont()
    say("body: " .. tostring(a and (a:match("[^\\/]+$") or a)) .. " up " .. tostring(GetTime and math.floor(GetTime() - (ns.fontT0 or GetTime()))) .. "s")
    round("0s")
    if C_Timer and C_Timer.After then
        C_Timer.After(3, function() round("3s") end)
        C_Timer.After(10, function() round("10s") end)
    end
    return out
end

-- Sets a name's font: Alegreya SC for Latin and Cyrillic, the game's fonts for the rest.
function ns.DisplayFont(region, size, heavy)
    size = math.max(S.MIN_TEXT or 12, math.floor(size or 16))
    local file = heavy and FONTS.heavy or FONTS.bold
    if not canLoad(file) then return S.SetFont(region, size, nil, "title") end
    local key = "GulliJournalDisplay" .. (ns.forceFonts and "F" or "") .. (heavy and "H" or "B") .. size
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

-- A picture in nine parts (corners of `c` units, a quarter of the picture each) over a frame.
local function nine(f, file, c, layer, sub)
    local q = 0.25
    local function part(l, r, t, b)
        local x = f:CreateTexture(nil, layer or "OVERLAY", nil, sub)
        x:SetTexture(ART .. file)
        x:SetTexCoord(l, r, t, b)
        return x
    end
    local tl, tr = part(0, q, 0, q), part(1 - q, 1, 0, q)
    local bl, br = part(0, q, 1 - q, 1), part(1 - q, 1, 1 - q, 1)
    for x, at in pairs({ [tl] = "TOPLEFT", [tr] = "TOPRIGHT", [bl] = "BOTTOMLEFT", [br] = "BOTTOMRIGHT" }) do
        x:SetSize(c, c)
        x:SetPoint(at)
    end
    local top, bottom = part(q, 1 - q, 0, q), part(q, 1 - q, 1 - q, 1)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left, right = part(0, q, q, 1 - q), part(1 - q, 1, q, 1 - q)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local mid = part(q, 1 - q, q, 1 - q)
    mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    return { tl, tr, bl, br, top, bottom, left, right, mid }
end

-- The leather frame around a boss's model: it lies over the holder's edge, the model inside it,
-- and its shadow falls on the model's ground.
function ns.BossFrame(holder, model)
    local f = above(holder, 6)
    f:SetPoint("TOPLEFT", -6, 6)
    f:SetPoint("BOTTOMRIGHT", 6, -6)
    nine(f, "FramePlate", 26)
    ornament(function(on)
        f:SetShown(on)
        local d = on and 8 or 2
        model:ClearAllPoints()
        model:SetPoint("TOPLEFT", d, -d)
        model:SetPoint("BOTTOMRIGHT", -d, d)
    end)
    return f
end

-- The same leather around a plate (ns.Plate), in nine parts so it fits any size.
function ns.PlateFrame(plate)
    local f = above(plate, 8)
    f:SetPoint("TOPLEFT", -6, 6)
    f:SetPoint("BOTTOMRIGHT", 6, -6)
    nine(f, "FramePlate", 26)
    ornament(function(on) f:SetShown(on) end)
    return f
end

-- Depth: a card of the book is pressed into the page (Art/Inset: darker inside, a shadow under
-- its top edge, a light lip at the bottom). Every card of this window gets it, through S.Card.
function ns.Inset(card)
    local parts = nine(card, "Inset", 8, "BORDER", 5)
    ornament(function(on) for _, t in ipairs(parts) do t:SetShown(on) end end)
    return card
end

local plainCard = S.Card
function S.Card(...)
    return ns.Inset(plainCard(...))
end

-- The book's buttons are cloth like its bookmarks (Art/Button and its gold cord, tinted by the
-- button's kind); the skin's box hides meanwhile. Small icon buttons and ghosts stay as they are.
ns.BOOK_BUTTONS = {
    normal = { 0.44, 0.35, 0.26 },  -- undyed linen
    primary = { 0.74, 0.52, 0.16 }, -- amber
    danger = { 0.66, 0.17, 0.15 },  -- crimson
    back = { 0.93, 0.84, 0.62 },    -- parchment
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

-- A counter of the book (the header's Bosses and Quests, the title page's chips) is a tag of
-- the same cloth, dark and with a faint cord; in the hub it keeps the skin's box.
local TAG_CLOTH = { 0.30, 0.235, 0.17 }
function ns.ClothTag(f, color)
    local art = cloth(f)
    local c = color or TAG_CLOTH
    for _, t in ipairs(art.cloth) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    for _, t in ipairs(art.trim) do t:SetVertexColor(1, 1, 1, 0.55) end
    ornament(function(on)
        for _, list in pairs(art) do for _, t in ipairs(list) do t:SetShown(on) end end
        S.Fill(f, on and S.CLEAR or S.RAISED)
        S.SetBorder(f, on and S.CLEAR or S.CARD_EDGE)
    end)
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

-- A strip of parchment under a list's header (the book only): a warm light that fades out
-- toward both ends, behind the header's text and flourish.
function ns.HeadBand(row)
    local f = CreateFrame("Frame", nil, row)
    f:SetPoint("BOTTOMLEFT", 0, 1)
    f:SetPoint("BOTTOMRIGHT", 0, 1)
    f:SetHeight(20)
    local level = row.GetFrameLevel and tonumber(row:GetFrameLevel())
    if f.SetFrameLevel and level then f:SetFrameLevel(math.max(0, level - 1)) end
    local function half(from, to, a0, a1)
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetPoint("TOP" .. from); t:SetPoint("BOTTOM" .. from)
        t:SetPoint("RIGHT", f, to == "CENTER" and "CENTER" or "RIGHT")
        if to == "CENTER" then t:SetPoint("LEFT", f, "LEFT") else t:SetPoint("LEFT", f, "CENTER") end
        t:SetColorTexture(1, 1, 1, 1)
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(0.93, 0.80, 0.56, a0), CreateColor(0.93, 0.80, 0.56, a1))
        else
            t:SetColorTexture(0.93, 0.80, 0.56, 0.07)
        end
    end
    half("LEFT", "CENTER", 0.16, 0.07)
    half("RIGHT", "RIGHT", 0.07, 0)
    local line = f:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(0.79, 0.62, 0.30, 0.28)
    f:Hide()
    return f
end

-- Our own quest marks, painted (tools/dungeonprep/book/ornaments/quest-*.png).
ns.QUEST_ART = { take = ART .. "QuestTake", ready = ART .. "QuestReady", log = ART .. "QuestLog" }

-- The cover -------------------------------------------------------------------------------

local book

local function band(frame, file, l, r, t, b)
    local x = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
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
    { 0.16, 0.48, 0.48 }, -- Tactics: teal
}
local LINEN = ns.BOOK_RIBBONS[6]
ns.BOOK_RIBBON_BACK = { 0.93, 0.84, 0.62 } -- the way back: parchment, with dark words
ns.RIBBON_H, ns.RIBBON_OPEN_H = 27, 34
ns.SHELF_OUT = 5 -- how much further the picked shelf's bookmark sticks out to the left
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
        local side = rawget(self, "gulliSide")
        if side then self:SetWidth(side + (on and ns.SHELF_OUT or 0))
        else self:SetHeight(on and ns.RIBBON_OPEN_H or ns.RIBBON_H) end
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
    -- dark leather under the seam between the pages and the cover, and under the window's round
    -- corners: without it the world showed through there as clear squares and hairlines
    local under = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    under:SetColorTexture(0.085, 0.06, 0.04, 1)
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
    -- the pages: a dim parchment
    book.paper = frame:CreateTexture(nil, "BORDER")
    book.paper:SetTexture(ART .. "Paper")
    book.paper:SetPoint("TOPLEFT", 1, -1)
    book.paper:SetPoint("BOTTOMRIGHT", -1, 1)
    book.paper:SetVertexColor(1, 1, 1, 1)
    -- the pages curve: darker toward their edges
    book.shade = frame:CreateTexture(nil, "BORDER", nil, 1)
    book.shade:SetTexture(ART .. "PageShade")
    book.shade:SetPoint("TOPLEFT", 1, -1)
    book.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    -- a groove under the header: a dark line and its light lip
    book.rule, book.lip = frame:CreateTexture(nil, "BORDER", nil, 2), frame:CreateTexture(nil, "BORDER", nil, 2)
    book.rule:SetColorTexture(0, 0, 0, 0.55)
    book.lip:SetColorTexture(1, 0.86, 0.62, 0.09)
    for i, t in ipairs({ book.rule, book.lip }) do
        t:SetHeight(1)
        t:SetPoint("TOPLEFT", frame.bar, "BOTTOMLEFT", 12, 2 - i)
        t:SetPoint("TOPRIGHT", frame.bar, "BOTTOMRIGHT", -12, 2 - i)
    end
    -- the dividers: the way back on the left, the dungeon's pages on the right
    book.back = bookmark(book.grips[1], "« " .. L.ALL_DUNGEONS, function()
        ns.home, ns.openQuest = true, nil
        ns.Refresh()
    end, ns.BOOK_RIBBON_BACK, true)
    book.back:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 14, -1)
    return book
end

-- The wallet ---------------------------------------------------------------------------------
-- The leather under a panel that stands beside the book (who stands where; owner's request of
-- 2026-12-12): Art/WalletH and WalletV, cut by book_art.py from the cover's own leather for a
-- panel ns.WALLET.w wide and as high as the book, a parchment sheet in it and the close button
-- as a brass stud on its corner. Only beside the book: in the hub the panel keeps the skin's box.
ns.WALLET = { w = 300, h = 624, left = 30, right = 30, top = 40, bottom = 36, shadow = 14, k = 2 }
local wallets = setmetatable({}, { __mode = "k" })

function ns.Wallet(frame, on, close)
    local w = wallets[frame]
    if not w then
        if not on then return false end
        local B, k = ns.WALLET, ns.WALLET.k
        local outL, outR = B.left + B.shadow, B.right + B.shadow
        local fullW = B.w + outL + outR
        local topH, bottomH = B.top + B.shadow, B.bottom + B.shadow
        w = { parts = {} }
        wallets[frame] = w
        local top = band(frame, "WalletH", 0, fullW * k / 1024, 0, topH * k / 256)
        top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -outL, 0)
        top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", outR, 0)
        top:SetHeight(topH)
        local bottom = band(frame, "WalletH", 0, fullW * k / 1024, topH * k / 256, (topH + bottomH) * k / 256)
        bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -outL, 0)
        bottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", outR, 0)
        bottom:SetHeight(bottomH)
        local left = band(frame, "WalletV", 0, outL * k / 256, 0, B.h * k / 2048)
        left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
        left:SetWidth(outL)
        local right = band(frame, "WalletV", outL * k / 256, (outL + outR) * k / 256, 0, B.h * k / 2048)
        right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
        right:SetWidth(outR)
        local under = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        under:SetColorTexture(0.085, 0.06, 0.04, 1)
        under:SetPoint("TOPLEFT", -4, 4)
        under:SetPoint("BOTTOMRIGHT", 4, -4)
        local paper = frame:CreateTexture(nil, "BORDER")
        paper:SetTexture(ART .. "Paper")
        paper:SetPoint("TOPLEFT", 1, -1)
        paper:SetPoint("BOTTOMRIGHT", -1, 1)
        local shade = frame:CreateTexture(nil, "BORDER", nil, 1)
        shade:SetTexture(ART .. "PageShade")
        shade:SetPoint("TOPLEFT", 1, -1)
        shade:SetPoint("BOTTOMRIGHT", -1, 1)
        w.parts = { top, bottom, left, right, under, paper, shade }
        if close then
            local stud = CreateFrame("Button", nil, frame)
            stud:SetSize(28, 28)
            stud:SetPoint("CENTER", frame, "TOPRIGHT", B.right - 17, B.top - 19)
            rawset(stud, "gulliOutside", true)
            stud.face = stud:CreateTexture(nil, "ARTWORK")
            stud.face:SetTexture(ART .. "Stud")
            stud.face:SetAllPoints()
            stud.face:SetVertexColor(0.86, 0.86, 0.86, 1)
            stud:SetScript("OnEnter", function(self) self.face:SetVertexColor(1, 1, 1, 1) end)
            stud:SetScript("OnLeave", function(self) self.face:SetVertexColor(0.86, 0.86, 0.86, 1) end)
            stud:SetScript("OnClick", function() close:GetScript("OnClick")(close) end)
            w.stud = stud
        end
    end
    for _, t in ipairs(w.parts) do t:SetShown(on) end
    if w.stud then w.stud:SetShown(on) end
    S.SetBorder(frame, on and { 0, 0, 0, 0.85 } or S.EDGE)
    return on
end

-- The page tabs as bookmarks: Book.lua draws them, UI.lua names them and says which is open.
-- `hide` names tabs a dungeon does not have (a raid: no quests, no chains; a dungeon: no
-- tactics), `order` the tabs from left to right when that is not their numbers' order.
function ns.BookTabs(labels, selected, onClick, hide, order)
    if not book then return end
    local last
    for n = #labels, 1, -1 do
        local i = order and order[n] or n
        local b = book.tabs[i]
        if not b then
            b = bookmark(book.grips[1], labels[i], function() onClick(i) end,
                ns.BOOK_RIBBONS[i] or LINEN)
            book.tabs[i] = b
        end
        local gone = hide and hide[i] or false
        rawset(b, "gulliGone", gone)
        b:ClearAllPoints()
        if gone then
            b:Hide()
        else
            if ns.IsBook() and not ns.home then b:Show() end
            if last then b:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT", -1, 0)
            else b:SetPoint("BOTTOMRIGHT", book.frame, "TOPRIGHT", -18, -1) end
            b:Paint(i == selected)
            last = b
        end
    end
end

-- The way back names the shelf it goes back to.
function ns.BookBack(text)
    if not (book and book.back) then return end
    book.back.text:SetText(text)
    book.back:SetWidth(math.floor((tonumber(book.back.text:GetStringWidth()) or 40) + 30))
end

-- The contents' orders as bookmarks over the left page: the picked one is pulled out.
function ns.BookSorts(labels, selected, onClick, colors)
    if not book then return end
    book.sorts = book.sorts or {}
    local last
    for i, label in ipairs(labels) do
        local b = book.sorts[i]
        if not b then
            b = bookmark(book.grips[1], label, function() onClick(i) end, LINEN)
            book.sorts[i] = b
        end
        b.color = colors and colors[i] or b.color
        b.text:SetText(label)
        b:SetWidth(math.floor((tonumber(b.text:GetStringWidth()) or 40) + 30))
        b:ClearAllPoints()
        if last then b:SetPoint("BOTTOMLEFT", last, "BOTTOMRIGHT", 1, 0)
        else b:SetPoint("BOTTOMLEFT", book.frame, "TOPLEFT", 14, -1) end
        b:Paint(i == selected)
        b:Show()
        last = b
    end
    for i = #labels + 1, #book.sorts do book.sorts[i]:Hide() end
end
function ns.BookSort(i) return book and book.sorts and book.sorts[i] end

-- The shelves as bookmarks on the cover's left edge (owner's requests of 2026-12-11): standing
-- upright along the edge, their words turned to read from the bottom up, the picked one pulled
-- further out. Hidden while only one shelf is there.
ns.SHELF_W = 30 -- an upright bookmark's width on the leather, before the picked one's SHELF_OUT
-- A bookmark turned upright: its caps at the top and the bottom, its words turned with it (a
-- client that cannot turn text gets the letters under each other).
local function upright(b, label)
    for _, set in ipairs({ b.cloth, b.trim }) do
        local l, m, r = set[1], set[2], set[3]
        for _, t in ipairs(set) do t:ClearAllPoints() end
        -- the picture's left end goes to the top: (u, v) at the frame's corners UL, LL, UR, LR
        l:SetTexCoord(0, 1, CAP_U, 1, 0, 0, CAP_U, 0)
        l:SetPoint("TOPLEFT"); l:SetPoint("TOPRIGHT"); l:SetHeight(CAP)
        r:SetTexCoord(1 - CAP_U, 1, 1, 1, 1 - CAP_U, 0, 1, 0)
        r:SetPoint("BOTTOMLEFT"); r:SetPoint("BOTTOMRIGHT"); r:SetHeight(CAP)
        m:SetTexCoord(CAP_U, 1, 1 - CAP_U, 1, CAP_U, 0, 1 - CAP_U, 0)
        m:SetPoint("TOPLEFT", l, "BOTTOMLEFT"); m:SetPoint("BOTTOMRIGHT", r, "TOPRIGHT")
    end
    b.text:ClearAllPoints()
    -- a turned line keeps its glyphs on the baseline side and a little up: nudge it back
    b.text:SetPoint("CENTER", b, "CENTER", -2, -3)
    local long = math.floor((tonumber(b.text:GetStringWidth()) or 40) + 18)
    if b.text.SetRotation then
        b.text:SetText(label)
        b.text:SetRotation(math.pi / 2)
    else
        local chars = {}
        for ch in tostring(label):gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
        b.text:SetWordWrap(true)
        b.text:SetText(table.concat(chars, "\n"))
        long = math.floor(#chars * 14 + 16)
    end
    return long
end

function ns.BookShelves(labels, selected, onClick, colors)
    if not book then return end
    book.shelves = book.shelves or {}
    local y = -24
    for i, label in ipairs(labels) do
        local b = book.shelves[i]
        if not b then
            b = bookmark(book.grips[3], label, function() onClick(i) end, LINEN)
            book.shelves[i] = b
        end
        b.text:SetText(label)
        local long = upright(b, label)
        b.color = colors and colors[i] or b.color
        -- on the leather by the pages' edge; the picked one sticks out further
        rawset(b, "gulliSide", ns.SHELF_W)
        b:SetHeight(long)
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", book.frame, "TOPLEFT", -2, y)
        b:Paint(i == selected)
        b:SetShown(#labels > 1)
        y = y - long - 6
    end
    for i = #labels + 1, #book.shelves do book.shelves[i]:Hide() end
end
function ns.BookShelf(i) return book and book.shelves and book.shelves[i] end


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
    book.paper:SetShown(on)
    book.shade:SetShown(on)
    book.rule:SetShown(on and not home)
    book.lip:SetShown(on and not home)
    ns.bookOrnate = on
    for _, fn in ipairs(ornaments) do fn(on) end
    book.back:SetShown(on and not home)
    for _, b in ipairs(book.tabs) do b:SetShown(on and not home and not rawget(b, "gulliGone")) end
    if not (on and home) then
        for _, b in ipairs(book.sorts or {}) do b:Hide() end
        for _, b in ipairs(book.shelves or {}) do b:Hide() end
    end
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
