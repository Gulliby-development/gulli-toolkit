-- The Gulli look (Gulli Hearth), shared by every Gulli addon: dense dark-brown windows in the
-- classic WoW palette (gold for names and titles, blue for what can be clicked, red for what
-- removes), soft 3 to 6 pixel corners, the game's Friz Quadrata for titles and Fira Sans for
-- text, and a scale that grows with the screen. Built from plain textures, so it needs no
-- template and no library. This file is the same in every addon folder: edit
-- Gulli-Toolkit/Skin.lua and run tools/skin/sync.sh (CI checks that the copies match).

local addon, ns = ...

local S = {}
ns.Skin = S
-- The game layer (Game.lua, loaded first) is offered here too: S.Secret, S.ChatMoney, ...
for k, v in pairs(ns.Game or {}) do S[k] = v end
S.UnitFullName = S.FullName -- S.FullName below is the player's, nil without a surname

-- The skin's version, stamped by tools/skin/sync.sh whenever this file or Media changes (CI
-- checks the stamp). Modules released apart run copies of different ages side by side: copies
-- of one version share their Media and font files and one font watcher, and each shared table
-- of GulliHUD is laid out by the newest version.
local SKIN_V = 202701012355 -- stamp f970ae35078c
S.VERSION = SKIN_V
local function hudState()
    GulliHUD = GulliHUD or {}
    return GulliHUD
end
-- The first loaded copy of this version lends its folder to the others: the same files then
-- load once, not once per module.
local function skinHome()
    local H = hudState()
    if type(H.skinHome) ~= "table" then H.skinHome = {} end
    local home = H.skinHome[SKIN_V]
    if type(home) ~= "string" or home == "" then
        home = tostring(addon)
        H.skinHome[SKIN_V] = home
    end
    return "Interface\\AddOns\\" .. home .. "\\"
end
local HOME = skinHome()

local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Fonts by face: "body" (Fira Sans Medium), "bold" (Fira Sans Bold) and "title" (the game's
-- Friz Quadrata). Paths are explicit: STANDARD_TEXT_FONT is replaced by other UI addons. Fira
-- Sans (OFL 1.1, Media/Fonts) has Latin, Polish and Cyrillic; Korean and Chinese keep the
-- game's fonts. A font file the client cannot load falls back to the game's font.
local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local GAME_CYR = "Fonts\\FRIZQT___CYR.TTF"
local FONT_DIR = HOME .. "Media\\Fonts\\"
local FACES = {
    body = { roman = FONT_DIR .. "FiraSans-Medium.ttf", russian = FONT_DIR .. "FiraSans-Medium.ttf" },
    bold = { roman = FONT_DIR .. "FiraSans-Bold.ttf", russian = FONT_DIR .. "FiraSans-Bold.ttf" },
    title = { roman = GAME_FONT, russian = GAME_CYR },
}
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local OTHER = { korean = "Fonts\\2002.TTF", simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\blei00d.TTF" }
local FALLBACK = { roman = GAME_FONT, russian = GAME_CYR }
-- The smallest text size of the look.
S.MIN_TEXT = 12

-- Whether the client loads a font file (SetFont answers false when it cannot). The client can
-- refuse a file it has not read yet and take it later in the same session, so a refusal is
-- never final: the file is asked again at login and then at longer and longer waits, and the
-- families that were built without it get it once it loads.
-- Every copy of this version shares that state (GulliHUD.fontWatch), so one watcher asks for
-- the files and tells every copy's families when one loads.
local fontWatch
do
    local H = hudState()
    if type(H.fontWatch) ~= "table" then H.fontWatch = {} end
    fontWatch = H.fontWatch[SKIN_V]
    if type(fontWatch) ~= "table" or type(fontWatch.loads) ~= "table" then
        fontWatch = { loads = {}, waiting = {}, warm = {}, tries = 0, redress = {} }
        H.fontWatch[SKIN_V] = fontWatch
    end
end
local loads, waiting, warm = fontWatch.loads, fontWatch.waiting, fontWatch.warm
local scratch
local WAITS = { 1, 2, 5, 10, 20, 30, 60, 60, 120, 120, 300 }
local function probe(file)
    if not scratch then
        local ok, made = pcall(function() return CreateFrame("Frame"):CreateFontString(nil, "OVERLAY") end)
        scratch = ok and made or false
    end
    if not scratch or not scratch.SetFont then return true end
    local fine, answer = pcall(scratch.SetFont, scratch, file, 12, "")
    return fine and answer ~= false
end
-- The client reads an addon's font file only once a shown text uses it, and refuses it until
-- then (seen on WoW Forever 1.60.1: refused at first, taken three seconds after a shown text
-- asked for it). So a refused file gets a nearly clear text on the screen until it loads.
local function warmUp(file)
    if warm[file] ~= nil then return end
    warm[file] = false
    pcall(function()
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(8, 8)
        holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        holder:SetAlpha(0.02)
        local t = holder:CreateFontString(nil, "OVERLAY")
        t:SetPoint("TOPLEFT")
        t:SetFont(file, 12, "")
        t:SetText("Ag")
        if t.GetStringWidth then local _ = t:GetStringWidth() end
        warm[file] = holder
    end)
end
local function retry()
    local got
    for file in pairs(waiting) do
        if probe(file) then
            loads[file], waiting[file], got = true, nil, true
            if warm[file] and warm[file].Hide then warm[file]:Hide() end
        else
            local holder = warm[file]
            if holder and holder.Show then holder:Show() end
        end
    end
    if got then
        for _, fn in ipairs(fontWatch.redress) do pcall(fn) end
    end
    return next(waiting) ~= nil
end
local again
again = function()
    fontWatch.tries = fontWatch.tries + 1
    local wait = WAITS[fontWatch.tries]
    if not wait or not (C_Timer and C_Timer.After) then return end
    pcall(C_Timer.After, wait, function() if retry() then again() end end)
end
local function arm()
    if fontWatch.watcher ~= nil then return end
    fontWatch.watcher = false
    local ok, w = pcall(CreateFrame, "Frame")
    if not ok or not w or not w.RegisterEvent then again() return end
    fontWatch.watcher = w
    for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_DISABLED" }) do
        pcall(w.RegisterEvent, w, e)
    end
    w:SetScript("OnEvent", function(_, event)
        retry()
        if event == "LOADING_SCREEN_DISABLED" and w.UnregisterAllEvents then w:UnregisterAllEvents() end
    end)
    again()
end
local function canLoad(file)
    if loads[file] == nil then
        if not CreateFrame or probe(file) then
            loads[file], waiting[file] = true, nil
        else
            if not waiting[file] then waiting[file] = true; warmUp(file); arm() end
            return false
        end
    end
    return loads[file]
end
S.CanLoadFont = canLoad
S.FontState = function() return loads, waiting, fontWatch.tries end
local function fileFor(face, alphabet)
    local f = (FACES[face] or FACES.body)[alphabet] or OTHER[alphabet]
    if f and not canLoad(f) then f = FALLBACK[alphabet] or GAME_FONT end
    return f or GAME_FONT
end
S.FontFile = fileFor

-- A family is shared by every Gulli addon under its name, so one built while a file was
-- refused (or by an older copy of the skin) is given the right files member by member.
local families, built = {}, {}
local function dress(key)
    local f, info = families[key], built[key]
    if not f or not info then return end
    pcall(function()
        if not f.GetFontObjectForAlphabet then return end
        for _, a in ipairs(ALPHABETS) do
            local m = f:GetFontObjectForAlphabet(a)
            local want = fileFor(info.face, a)
            local have = m and m.GetFont and m:GetFont()
            if m and m.SetFont and (type(have) ~= "string" or have:lower() ~= want:lower()) then
                m:SetFont(want, info.size, info.flags)
            end
        end
    end)
end
table.insert(fontWatch.redress, function() for key in pairs(built) do dress(key) end end)
local function family(size, flags, face)
    if not CreateFontFamily then return nil end
    flags = flags or ""
    local key = "GulliHearth" .. face .. size .. flags:gsub("%W", "")
    if families[key] == nil then
        local f = _G[key]
        local adopted = f and true
        if not f then
            local members = {}
            for _, a in ipairs(ALPHABETS) do
                members[#members + 1] = { alphabet = a, file = fileFor(face, a), height = size, flags = flags }
            end
            local ok, made = pcall(CreateFontFamily, key, members)
            f = ok and made or false
        end
        families[key] = f
        if f then
            built[key] = { size = size, flags = flags, face = face }
            if adopted then dress(key) end
        end
    end
    return families[key] or nil
end
-- S.SetFont(region, size, flags, face): face is "body" (the default), "bold" or "title". Text is
-- never smaller than S.MIN_TEXT, in whole units.
function S.SetFont(region, size, flags, face)
    size = math.max(S.MIN_TEXT, math.floor(size or 13))
    face = FACES[face] and face or "body"
    local f = family(size, flags, face)
    if f then region:SetFontObject(f) else region:SetFont(fileFor(face, "roman"), size, flags or "") end
end

-- Colours (Gulli Hearth). The window is the darkest warm brown, the module list and headers
-- darker still, cards and tiles a step lighter (no edge), buttons and chips lighter again.
-- Roles never mix: S.GOLD for names and titles only, the accent (S.Accent, S.FILL) for what can
-- be clicked or is chosen, S.BAD/S.Danger red for what removes or hurts, S.GOOD/S.WARN for state.
S.BG = { 0.090, 0.071, 0.055, 0.98 }
S.SIDE = { 0.063, 0.047, 0.035, 1 }
S.HEAD = S.SIDE
S.SURFACE = { 0.137, 0.106, 0.082, 1 }
S.SCRIM = { 0, 0, 0, 0 }
S.RAISED = { 0.180, 0.141, 0.106, 1 }
S.RAISED_HOVER = { 0.227, 0.180, 0.133, 1 }
-- Depth: cards, tiles and chips let the window's paper show through. "bevel" lights their top
-- like a WoW panel and fades them out downwards; "flat" is a faint light veil with a thin edge.
S.DEPTH = rawget(_G, "GULLI_DEPTH") or "flat"
if S.DEPTH == "flat" then
    S.SURFACE = { 1, 0.90, 0.75, 0.045 }
    S.RAISED = { 1, 0.90, 0.75, 0.075 }
    S.RAISED_HOVER = { 1, 0.90, 0.75, 0.12 }
elseif S.DEPTH == "bevel" then
    S.SURFACE = { 0.200, 0.153, 0.110, 0.50 }
    S.RAISED = { 0.247, 0.192, 0.141, 0.55 }
    S.RAISED_HOVER = { 0.310, 0.243, 0.176, 0.62 }
end
S.PRESSED = { 0.110, 0.086, 0.063, 1 }
S.INPUT = { 0.055, 0.043, 0.031, 1 }
S.EDGE = { 1, 0.925, 0.784, 0.16 }
S.LINE = { 1, 0.925, 0.784, 0.09 }
S.HOVER = { 1, 0.925, 0.784, 0.06 }
S.BORDER = { 0, 0, 0, 1 }
S.TEXT = { 0.957, 0.929, 0.886, 1 }
S.MUTED = { 0.769, 0.722, 0.651, 1 }
S.FAINT = { 0.612, 0.561, 0.486, 1 }
S.GOOD = { 0.404, 0.831, 0.486, 1 }
S.WARN = { 1, 0.624, 0.251, 1 }
S.BAD = { 1, 0.416, 0.361, 1 }
S.CLEAR = { 0, 0, 0, 0 }
-- The game's own gold (NORMAL_FONT_COLOR): names and titles. GOLD_DIM: section labels.
S.GOLD = { 1, 0.82, 0, 1 }
S.GOLD_DIM = { 0.788, 0.651, 0.275, 1 }
-- The accent fill: the main button, a switch that is on, the chosen row (at 0.34). A muted
-- bronze in tone with the brown, so what can be clicked stands out without shouting.
S.FILL = { 0.416, 0.318, 0.180, 1 }
S.FILL_EDGE = { 0.643, 0.514, 0.310, 1 }
S.BACK_FILL = { 0.784, 0.604, 0.204, 1 }
S.BACK_EDGE = { 1, 0.82, 0.30, 1 }
S.BACK_TEXT = { 0.130, 0.085, 0.035, 1 }
S.DANGER_FILL = { 0.557, 0.133, 0.094, 1 }
S.DANGER_EDGE = { 0.851, 0.345, 0.298, 1 }
-- The thin dark gold ring around round icons, and the off state of a switch.
S.RING = { 0.561, 0.455, 0.125, 1 }
S.OFF = { 0.290, 0.239, 0.188, 1 }
S.OFF_KNOB = { 0.725, 0.671, 0.588, 1 }
-- Coin colours: money as coloured text, "28g 42s 5c", empty parts left out.
-- Silver is a cool blue-grey, so it does not read as plain text (S.TEXT).
S.SILVER = { 0.72, 0.82, 0.97, 1 }
S.COPPER = { 0.93, 0.65, 0.37, 1 }
-- The parts of a stat line ("12:30 · 3400 XP · 1g 20s · 25 kills"), each in its own colour:
-- time, experience (the XP bar's purple) and kills. Join the parts with S.DOT.
S.TIME = { 0.45, 0.85, 0.80, 1 }
S.XP = { 0.79, 0.63, 1.00, 1 }
S.KILLS = { 0.95, 0.55, 0.50, 1 }
-- The dot is a texture, not the "·" sign: the game's fonts (Friz Quadrata Cyrillic, the fallback
-- when a font file cannot load) draw that sign as an empty box. S.DOT_MARK is the dot alone.
S.DOT_MARK = "|T" .. HOME .. "Media\\Round:5:5:0:0:64:64:0:64:0:64:156:143:124|t"
S.DOT = "  " .. S.DOT_MARK .. "  "
-- A window, a HUD panel or a notice: the dense brown of S.BG (the names stay from Gulli Glass,
-- so older calls keep working). A frame that must hide what is behind it uses S.SOLID.
S.GLASS = S.BG
S.HUD_GLASS = { 0.090, 0.071, 0.055, 0.96 }
S.GLASS_EDGE = S.EDGE
S.GLASS_HI = S.CLEAR
S.CARD_EDGE = S.DEPTH == "flat" and { 1, 0.90, 0.75, 0.10 } or S.CLEAR
S.SOLID = { 0.090, 0.071, 0.055, 1 }
-- The one gold line under a window's header.
S.HEAD_LINE = { 1, 0.82, 0, 0.28 }
-- Older names, still used by some windows.
S.PANEL = S.RAISED
S.ROW = { 1, 0.925, 0.784, 0.03 }

-- Spacing: 4, 8, 12, 16, 24. Window padding, gap between cards, padding inside a card.
S.PAD, S.GAP, S.INSET = 16, 12, 12
S.HEADER_H, S.FOOTER_H, S.ROW_H, S.ROW_DESC_H = 44, 56, 40, 56
-- Window sizes that fit the hub (/gulli): a narrow window takes the place of the module list and
-- leaves the module card beside it, a wide one takes both. No window is taller than DOCK_H.
S.NARROW_W, S.WIDE_W, S.DOCK_H = 540, 832, 624
-- Corner radii: small controls (check boxes), buttons and inputs, cards and tiles, windows.
S.R_SM, S.R_MD, S.R_LG, S.R_XL = 3, 4, 4, 6
-- The ring around round icons (the name stays from the blue glow of Gulli Glass).
S.GLOW = S.RING

-- The accent text: a light warm parchment for links and the chosen thing.
function S.Accent()
    return { 0.937, 0.808, 0.588, 1 }
end

-- Scale. At a small UI scale one unit is one pixel and text came out tiny, so windows and
-- notices grow with the screen: 1 on a 768 unit high screen, at most 1.6 times. A window also
-- takes the player's hub scale (-/+, GulliToolkitDB.scale) and always fits the screen.
local function screen()
    local w = UIParent and tonumber((UIParent:GetWidth())) or 1366
    local h = UIParent and tonumber((UIParent:GetHeight())) or 768
    if not w or w <= 0 then w = 1366 end
    if not h or h <= 0 then h = 768 end
    return w, h
end
function S.BaseScale()
    local _, h = screen()
    return math.max(1, math.min(1.6, h / 768))
end
-- A module alone, without the hub, keeps what it shares with the skin (its minimap button's
-- place `gulliMap`, its window size `gulliScale`) in its own first saved variable.
local function aloneDB()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or rawget(_G, "GetAddOnMetadata")
    for _, field in ipairs({ "SavedVariables", "SavedVariablesPerCharacter" }) do
        local list = get and get(addon, field)
        local name = type(list) == "string" and list:match("^%s*([%w_]+)")
        if name then
            if type(_G[name]) ~= "table" then _G[name] = {} end
            return _G[name]
        end
    end
end

-- The window size the player picked, 0.7 to 1.3: the hub's -/+ while the hub is there, else
-- the size the module alone keeps (`gulliScale`, the size button in its window's header).
S.SCALE_MIN, S.SCALE_MAX, S.SCALE_STEP = 0.7, 1.3, 0.1
function S.UserScale()
    local v
    if rawget(_G, "GulliToolkit") then
        v = type(GulliToolkitDB) == "table" and tonumber(GulliToolkitDB.scale)
    else
        local db = aloneDB()
        v = db and tonumber(db.gulliScale)
    end
    if not v or v ~= v then return 1 end
    return math.max(S.SCALE_MIN, math.min(S.SCALE_MAX, v))
end
function S.SetAloneScale(v)
    local db = aloneDB()
    v = tonumber(v)
    if not db or not v or v ~= v then return end
    db.gulliScale = math.max(S.SCALE_MIN, math.min(S.SCALE_MAX, math.floor(v * 10 + 0.5) / 10))
end
function S.UIScale()
    return S.BaseScale() * S.UserScale()
end
-- The scale for a window w by h units: S.UIScale(), made smaller when it would not fit.
function S.FitScale(w, h)
    local sw, sh = screen()
    w, h = tonumber(w) or 0, tonumber(h) or 0
    local k = S.UIScale()
    if w > 0 then k = math.min(k, sw * 0.96 / w) end
    if h > 0 then k = math.min(k, sh * 0.9 / h) end
    return k
end
-- Sets a frame's scale, never on a protected frame in combat (the game refuses it).
local scaled = setmetatable({}, { __mode = "k" })
local function canScale(f)
    if not (InCombatLockdown and InCombatLockdown()) then return true end
    return not (f.IsProtected and f:IsProtected())
end
-- The lines of every box are snapped again when the scale really changed.
function S.ApplyScale(f, k)
    if not canScale(f) then return end
    local was = f.GetScale and tonumber((f:GetScale()))
    f:SetScale(k)
    if was ~= k and S.SnapLines then S.SnapLines() end
end
-- A frame's box in UIParent's units (left, right, top, bottom), or nil when the client
-- cannot tell (the fake clients, a frame with no points yet).
local function boxOf(f)
    if not (f and f.GetRight and f.GetLeft and f.GetTop and f.GetBottom) then return nil end
    local ok, l, r, t, b = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom() end)
    l, r, t, b = tonumber(l), tonumber(r), tonumber(t), tonumber(b)
    if not (ok and l and r and t and b) then return nil end
    local k = 1
    if f.GetEffectiveScale and UIParent and UIParent.GetEffectiveScale then
        local fe, ue = tonumber((f:GetEffectiveScale())), tonumber((UIParent:GetEffectiveScale()))
        if fe and ue and fe > 0 and ue > 0 then k = fe / ue end
    end
    return l * k, r * k, t * k, b * k
end

-- A window that opens beside a game window (the auction house, a vendor, the bank) on a small
-- screen (1024 by 768, a 4:3 screen, a big UI scale) has no room there at its own size and
-- covered the game's window. S.PlaceBeside(w, anchor, gap, width, height) keeps its usual scale
-- (S.FitScale) where that fits, so nothing changes on a screen with room; else it shrinks to the
-- room right of the anchor down to S.BESIDE_MIN, then tries the left side, and only when neither
-- has room it stands at the screen's right edge at S.BESIDE_MIN, over the game window's right
-- part. It returns the scale and the side: "right", "left" or "edge".
S.BESIDE_MIN = 0.8
S.BESIDE_EDGE = 8
function S.PlaceBeside(w, anchor, gap, width, height)
    gap = gap or 8
    width = tonumber(width) or tonumber((w:GetWidth())) or S.NARROW_W
    height = tonumber(height) or tonumber((w:GetHeight())) or S.DOCK_H
    local k0 = S.FitScale(width, height)
    rawset(w, "beside", { anchor = anchor, gap = gap, w = width, h = height })
    local l, r, t = boxOf(anchor)
    if not l then
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", anchor, "TOPRIGHT", gap, 0)
        S.ApplyScale(w, k0)
        return k0, "right"
    end
    local sw, sh = screen()
    local edge = S.BESIDE_EDGE
    -- the height under the anchor's top, so the window never runs off the bottom
    local kh = height > 0 and (t - edge) / height or k0
    local function fit(room) return math.min(k0, kh, room / width) end
    -- up to the screen's own edge, so a 1920 by 1080 screen at UI scale 1 keeps the usual size
    local kr = fit(sw - r - gap)
    local kl = fit(l - gap)
    local k, side
    if kr >= math.min(k0, S.BESIDE_MIN) then k, side = kr, "right"
    elseif kl >= math.min(k0, S.BESIDE_MIN) then k, side = kl, "left"
    else k, side = math.min(k0, kh, S.BESIDE_MIN), "edge" end
    k = math.max(0.5, k)
    S.ApplyScale(w, k)
    w:ClearAllPoints()
    if side == "right" then
        w:SetPoint("TOPLEFT", anchor, "TOPRIGHT", gap, 0)
    elseif side == "left" then
        w:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -gap, 0)
    else
        local top = math.min(t, sh - edge)
        w:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -edge / k, (top - sh) / k)
    end
    return k, side
end

-- A window that stands alone gets S.FitScale on each show and when the screen changes; one
-- placed beside a game window that still shows is placed there again.
local function scaleWindow(f)
    if f.docked then return end
    local own = rawget(f, "rescale")
    if own then return own(f) end
    local b = rawget(f, "beside")
    if b and b.anchor and b.anchor.IsShown and b.anchor:IsShown() then
        S.PlaceBeside(f, b.anchor, b.gap, b.w, b.h)
        return
    end
    S.ApplyScale(f, S.FitScale(f:GetWidth(), f:GetHeight()))
end
S.ScaleWindow = scaleWindow
do
    local ok, ev = pcall(CreateFrame, "Frame")
    if ok and ev and ev.RegisterEvent then
        pcall(ev.RegisterEvent, ev, "UI_SCALE_CHANGED")
        pcall(ev.RegisterEvent, ev, "DISPLAY_SIZE_CHANGED")
        ev:SetScript("OnEvent", function()
            for f in pairs(scaled) do
                if f.IsShown and f:IsShown() then scaleWindow(f) end
            end
        end)
    end
end
function S.TrackScale(f, fn)
    scaled[f] = true
    if fn then rawset(f, "rescale", fn) end
end

-- Capital letters for a label in every language of the addons: string.upper only knows A-Z,
-- so Cyrillic, the Latin-1 letters (e, a, o with accents) and the Polish ones are mapped here.
local UPPER = { ["\209\145"] = "\208\129", ["\196\133"] = "\196\132", ["\196\135"] = "\196\134",
    ["\196\153"] = "\196\152", ["\197\130"] = "\197\129", ["\197\132"] = "\197\131",
    ["\197\155"] = "\197\154", ["\197\186"] = "\197\185", ["\197\188"] = "\197\187" }
for b = 176, 191 do UPPER["\208" .. string.char(b)] = "\208" .. string.char(b - 32) end -- а..п
for b = 128, 143 do UPPER["\209" .. string.char(b)] = "\208" .. string.char(b + 32) end -- р..я
for b = 160, 190 do if b ~= 183 then UPPER["\195" .. string.char(b)] = "\195" .. string.char(b - 32) end end
local function upperPlain(text)
    text = text:upper()
    return (text:gsub("[\195-\209][\128-\191]", function(c) return UPPER[c] end))
end
-- Colour codes (|cff..., |r), links (|H...|h) and textures (|T...|t) keep their case.
function S.Upper(text)
    if text == nil then return nil end
    text = tostring(text)
    if not text:find("|", 1, true) then return upperPlain(text) end
    local out, i, n = {}, 1, #text
    while i <= n do
        local a = text:find("|", i, true)
        if not a then out[#out + 1] = upperPlain(text:sub(i)); break end
        out[#out + 1] = upperPlain(text:sub(i, a - 1))
        local k = text:sub(a + 1, a + 1)
        local stop = a + 1
        if k == "c" then stop = a + 9
        elseif k == "H" then stop = (text:find("|h", a + 2, true) or n) + 1
        elseif k == "T" or k == "A" then stop = (text:find("|" .. k:lower(), a + 2, true) or n) + 1 end
        out[#out + 1] = text:sub(a, stop)
        i = stop + 1
    end
    return table.concat(out)
end

function S.Hex(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

-- The numbers of a muted line in white, so the key figure reads first: "Level |cffffffff24|r
-- in 1 h". Colour codes (|c..|r), links (|H..|h) and textures (|T..|t) stay as they are, and
-- digits are only coloured in plain text outside a colour code.
function S.Emph(text, color)
    if text == nil then return nil end
    text = tostring(text)
    local open = color and S.Hex(color) or "|cffffffff"
    local out, i, n, depth = {}, 1, #text, 0
    local function plain(s)
        if depth > 0 then return s end
        return (s:gsub("%d[%d.,:]*", function(d) return open .. d .. "|r" end))
    end
    while i <= n do
        local a = text:find("|", i, true)
        if not a then out[#out + 1] = plain(text:sub(i)); break end
        out[#out + 1] = plain(text:sub(i, a - 1))
        local k = text:sub(a + 1, a + 1)
        local stop
        if k == "c" then stop = a + 9; depth = depth + 1
        elseif k == "r" then stop = a + 1; depth = math.max(0, depth - 1)
        elseif k == "H" then stop = (text:find("|h", a + 2, true) or n) + 1
        elseif k == "h" then stop = a + 1
        elseif k == "T" or k == "A" then stop = (text:find("|" .. k:lower(), a + 2, true) or n) + 1
        else stop = a + 1 end
        out[#out + 1] = text:sub(a, stop)
        i = stop + 1
    end
    return table.concat(out)
end

-- The width of a text, or 0 where the game cannot tell yet.
local function strw(fs) return tonumber((fs:GetStringWidth())) or 0 end

local function tex(f, layer, sub, color)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    t:SetVertexColor(color[1], color[2], color[3], color[4])
    return t
end
S.Tex = tex

-- Round shapes are white textures from the addon's Media folder, tinted: Round is a disc, Glow
-- a soft halo, Ring<R> the 1 pixel border of a corner of radius R (tools/skin/media.py draws
-- them; RADII lists the ones there are).
local MEDIA = HOME .. "Media\\"
S.ROUND, S.ROUND_SQ, S.GLOW_TEX = MEDIA .. "Round", MEDIA .. "RoundSq", MEDIA .. "Glow"
S.SHEEN, S.RADIAL = MEDIA .. "Sheen", MEDIA .. "Radial"
local RADII = { 2, 3, 4, 6, 8, 9, 10, 11, 14 }
local QUAD = { TOPLEFT = { 0, 0.5, 0, 0.5 }, TOPRIGHT = { 0.5, 1, 0, 0.5 },
               BOTTOMLEFT = { 0, 0.5, 0.5, 1 }, BOTTOMRIGHT = { 0.5, 1, 0.5, 1 } }
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local WHICH = { top = { TOPLEFT = true, TOPRIGHT = true }, bottom = { BOTTOMLEFT = true, BOTTOMRIGHT = true },
    bottomleft = { BOTTOMLEFT = true } }

-- The largest radius there is a ring for, at most r.
local function ringRadius(r)
    local best = 0
    for _, x in ipairs(RADII) do if x <= r then best = x end end
    return best
end

-- One corner piece of size r, i pixels in from the corner (out when i < 0): a quarter of
-- `file`, or a plain square for a corner that stays sharp.
local function corner(f, layer, sub, color, point, r, i, file)
    local t = f:CreateTexture(nil, layer, nil, sub)
    if file then
        t:SetTexture(file)
        local q = QUAD[point]
        t:SetTexCoord(q[1], q[2], q[3], q[4])
    else
        t:SetTexture(WHITE)
    end
    t:SetVertexColor(color[1], color[2], color[3], color[4])
    t:SetSize(r, r)
    t:SetPoint(point, point:find("LEFT") and i or -i, point:find("TOP") and -i or i)
    return t
end

-- A filled shape with corners of radius r, i pixels in from the frame's edges: three bands and
-- four corners that never overlap, so a see-through colour stays even. Returns the textures.
local function roundRect(f, layer, sub, color, r, i, round)
    local list = {}
    local function band(a, ax, ay, b, rel, bx, by)
        local t = tex(f, layer, sub, color)
        t:SetPoint(a, ax, ay)
        t:SetPoint(b, f, rel, bx, by)
        list[#list + 1] = t
    end
    local k = i + r
    band("TOPLEFT", i, -k, "BOTTOMRIGHT", "BOTTOMRIGHT", -i, k)
    band("TOPLEFT", k, -i, "BOTTOMRIGHT", "TOPRIGHT", -k, -k)
    band("BOTTOMLEFT", k, i, "TOPRIGHT", "BOTTOMRIGHT", -k, k)
    for _, p in ipairs(CORNERS) do
        list[#list + 1] = corner(f, layer, sub, color, p, r, i, round[p] and S.ROUND or nil)
    end
    return list
end

-- Hairlines: the 1 unit edges of a box. The game snaps every texture to the pixel grid, so where
-- a unit is less than a screen pixel a 1 unit line can round to no pixel at all and leave a gap
-- in a border. Each box keeps its lines at exactly one pixel for the scale it shows at
-- (PixelUtil), checked when it is made, when a scale changes (S.ApplyScale, the UI scale, the
-- screen size) and when a window docks or leaves the hub. Never on a timer: a frame's scale
-- changes only through S.ApplyScale. The boxes of every copy of this file are one list
-- (GulliHUD.hairBoxes), so the copy that changes a scale snaps them all, hidden ones too.
local function hairBoxes()
    local H = hudState()
    local b = H.hairBoxes
    if type(b) ~= "table" then
        b = setmetatable({}, { __mode = "k" })
        H.hairBoxes = b
    end
    return b
end
local function snapBox(f, force)
    local list = rawget(f, "hair")
    if type(list) ~= "table" or not f.GetEffectiveScale then return end
    local k = tonumber((f:GetEffectiveScale()))
    if not k or k <= 0 or (not force and rawget(f, "hairScale") == k) then return end
    rawset(f, "hairScale", k)
    local px = 1
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local ok, v = pcall(PixelUtil.GetNearestPixelSize, 1, k, 1)
        if ok and tonumber(v) and v > 0 then px = v end
    end
    for _, h in ipairs(list) do
        if type(h) == "table" and h[1] then
            if h[2] == "v" then h[1]:SetWidth(px) else h[1]:SetHeight(px) end
        end
    end
end
function S.SnapLines()
    for f in pairs(hairBoxes()) do
        if type(f) == "table" then snapBox(f) end
    end
end
local function hairline(f, t, dir)
    local list = rawget(f, "hair")
    if not list then
        list = {}
        rawset(f, "hair", list)
        hairBoxes()[f] = true
    end
    list[#list + 1] = { t, dir }
    if dir == "v" then t:SetWidth(1) else t:SetHeight(1) end
end
-- One copy listens for every copy (the list is shared).
if not hudState().hairEvent then
    local ok, ev = pcall(CreateFrame, "Frame")
    if ok and ev and ev.RegisterEvent then
        GulliHUD.hairEvent = true
        pcall(ev.RegisterEvent, ev, "UI_SCALE_CHANGED")
        pcall(ev.RegisterEvent, ev, "DISPLAY_SIZE_CHANGED")
        ev:SetScript("OnEvent", function() S.SnapLines() end)
    end
end

-- A filled rectangle with a 1 pixel border around it. radius (optional) rounds its corners;
-- corners = "top" or "bottom" rounds only those two, "bottomleft" only that one. f.fills and f.edges are its textures.
function S.Box(f, bg, border, radius, corners)
    local b = border or S.BORDER
    radius = ringRadius(math.floor(radius or 0))
    f.edges, f.radius = {}, radius
    if radius < 2 then
        f.bg = tex(f, "BACKGROUND", -7, bg or S.BG)
        f.bg:SetAllPoints()
        f.fills = { f.bg }
        for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
                             { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
            local e = tex(f, "BORDER", 7, b)
            e:SetPoint(p[1])
            e:SetPoint(p[2])
            hairline(f, e, p[3] == 1 and "v" or "h")
            f.edges[i] = e
        end
        snapBox(f, true)
        return f
    end
    local round = WHICH[corners or ""] or { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
    -- The fill sits inside the border; its corners are discs of radius - 1, the ring takes the rest.
    f.fills = roundRect(f, "BACKGROUND", -7, bg or S.BG, radius - 1, 1, round)
    f.bg = f.fills[1]
    local r = radius
    for i, p in ipairs({ { "TOPLEFT", r, 0, "TOPRIGHT", -r, 0, "h" }, { "BOTTOMLEFT", r, 0, "BOTTOMRIGHT", -r, 0, "h" },
                         { "TOPLEFT", 0, -r, "BOTTOMLEFT", 0, r, "v" }, { "TOPRIGHT", 0, -r, "BOTTOMRIGHT", 0, r, "v" } }) do
        local e = tex(f, "BORDER", 7, b)
        e:SetPoint(p[1], p[2], p[3])
        e:SetPoint(p[4], p[5], p[6])
        hairline(f, e, p[7])
        f.edges[i] = e
    end
    for _, p in ipairs(CORNERS) do
        if round[p] then
            f.edges[#f.edges + 1] = corner(f, "BORDER", 7, b, p, r, 0, MEDIA .. "Ring" .. r)
        else
            -- A sharp corner: the two edges run on to the corner.
            local e1 = tex(f, "BORDER", 7, b)
            e1:SetWidth(r)
            hairline(f, e1, "h")
            e1:SetPoint(p, 0, 0)
            local e2 = tex(f, "BORDER", 7, b)
            e2:SetHeight(r)
            hairline(f, e2, "v")
            e2:SetPoint(p, 0, 0)
            f.edges[#f.edges + 1] = e1
            f.edges[#f.edges + 1] = e2
        end
    end
    snapBox(f, true)
    return f
end

function S.SetBorder(f, c)
    for _, e in ipairs(f.edges) do e:SetVertexColor(c[1], c[2], c[3], c[4]) end
end

function S.Fill(f, c)
    for _, t in ipairs(f.fills or { f.bg }) do t:SetVertexColor(c[1], c[2], c[3], c[4]) end
end

-- A soft shadow around a box with corners of radius r (0 = square): n rings that fade out.
function S.Shadow(f, r, n, strength)
    local list = {}
    local all = { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
    for i = 1, n or 4 do
        local a = (strength or 0.16) - i * ((strength or 0.16) / ((n or 4) + 1))
        for _, t in ipairs(roundRect(f, "BACKGROUND", -8, { 0, 0, 0, a }, (r or 0) + i, -i, r and r > 0 and all or {})) do
            list[#list + 1] = t
        end
    end
    return list
end

-- Glass ---------------------------------------------------------------------------------------

-- The paper of Gulli Hearth: a faint warm grain over a window, card, tile or HUD panel
-- (Media/Grain, drawn by tools/skin/hearth_art.py), kept clear of the rounded corners. The name
-- stays from Gulli Glass, so every older call draws it.
S.GRAIN = MEDIA .. "Grain"
S.GRAIN_ALPHA = 0.07
function S.Glass(f, r)
    local g = {}
    local t = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    t:SetTexture(S.GRAIN, "REPEAT", "REPEAT")
    if t.SetHorizTile then t:SetHorizTile(true); t:SetVertTile(true) end
    local i = math.max(1, tonumber(r) or 0)
    t:SetPoint("TOPLEFT", i, -i)
    t:SetPoint("BOTTOMRIGHT", -i, i)
    t:SetVertexColor(1, 0.86, 0.66, S.GRAIN_ALPHA)
    g[1] = t
    rawset(f, "glass", g)
    return g
end

-- The relief of a card, tile or chip with corners of radius r (S.DEPTH): with "bevel" a sheen
-- from the top, a light line along the top and a dark one along the bottom, kept clear of the
-- corners; with "flat" only the thin edge (S.CARD_EDGE). f.depth holds the textures.
function S.Depth(f, r)
    r = math.max(1, tonumber(r) or 0)
    local d = {}
    if S.DEPTH == "flat" then
        if f.edges then S.SetBorder(f, S.CARD_EDGE) end
    elseif S.DEPTH == "bevel" then
        local sh = f:CreateTexture(nil, "BACKGROUND", nil, -5)
        sh:SetTexture(S.SHEEN)
        sh:SetPoint("TOPLEFT", 1, -1)
        sh:SetPoint("BOTTOMRIGHT", -1, 1)
        sh:SetVertexColor(1, 0.86, 0.62, 0.10)
        d[1] = sh
        local hi = tex(f, "BORDER", 6, { 1, 0.90, 0.72, 0.16 })
        hi:SetPoint("TOPLEFT", r, -1)
        hi:SetPoint("TOPRIGHT", -r, -1)
        hi:SetHeight(1)
        d[2] = hi
        local lo = tex(f, "BORDER", 6, { 0, 0, 0, 0.40 })
        lo:SetPoint("BOTTOMLEFT", r, 1)
        lo:SetPoint("BOTTOMRIGHT", -r, 1)
        lo:SetHeight(1)
        d[3] = lo
    end
    rawset(f, "depth", d)
    return d
end

-- A window header of its own: darker than the body, a warm bronze light from the left and a
-- sheen from the top, so it reads as a band of leather and not as a black bar.
function S.HeadArt(bar, r)
    local g = {}
    local glow = bar:CreateTexture(nil, "BACKGROUND", nil, -5)
    glow:SetTexture(S.RADIAL)
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", bar, "BOTTOM", 0, 1)
    glow:SetVertexColor(0.78, 0.55, 0.26, 0.20)
    g[1] = glow
    local grain = bar:CreateTexture(nil, "BACKGROUND", nil, -6)
    grain:SetTexture(S.GRAIN, "REPEAT", "REPEAT")
    if grain.SetHorizTile then grain:SetHorizTile(true); grain:SetVertTile(true) end
    grain:SetPoint("TOPLEFT", r or 1, -1)
    grain:SetPoint("BOTTOMRIGHT", -(r or 1), 1)
    grain:SetVertexColor(1, 0.86, 0.66, 0.12)
    g[2] = grain
    local sh = bar:CreateTexture(nil, "BACKGROUND", nil, -4)
    sh:SetTexture(S.SHEEN)
    sh:SetPoint("TOPLEFT", r or 1, -1)
    sh:SetPoint("BOTTOMRIGHT", -(r or 1), 1)
    sh:SetVertexColor(1, 0.86, 0.62, 0.06)
    g[3] = sh
    rawset(bar, "glass", g)
    return g
end

function S.ShowGlass(f, on)
    for _, t in ipairs(rawget(f, "glass") or {}) do t:SetShown(on and true or false) end
end

-- Motion ------------------------------------------------------------------------------------

-- Every move is short (S.FAST 120 ms, S.BASE 180, S.SLOW 240) and slows down at its end.
-- "Reduce motion" in the hub (GulliToolkitDB.calm) stops them all: things then only appear.
-- Nothing animates in combat, so a protected frame never moves or hides there.
S.FAST, S.BASE, S.SLOW = 0.12, 0.18, 0.24
function S.Calm()
    if GulliToolkitDB and GulliToolkitDB.calm then return true end
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- An animation group on a frame or texture, or nil where the client (or a test) has none.
local function group(r)
    if not r or type(r.CreateAnimationGroup) ~= "function" then return nil end
    local ok, g = pcall(r.CreateAnimationGroup, r)
    if ok and type(g) == "table" and type(g.CreateAnimation) == "function" then return g end
end

local function step(g, kind, order, dur, smooth)
    local a = g:CreateAnimation(kind)
    if not a then return nil end
    if a.SetOrder then a:SetOrder(order) end
    if a.SetDuration then a:SetDuration(dur) end
    if smooth and a.SetSmoothing then a:SetSmoothing(smooth) end
    return a
end

-- No motion scales a frame: a box drawn from many textures, scaled by a fraction, shows seams
-- (dark lines at its corners and edges). Frames only fade and slide.

-- Plays one cached group of r, made by build(g) the first time; stops it first.
local function play(r, key, build, onDone)
    local cache = rawget(r, "gulliMotion")
    if type(cache) ~= "table" then cache = {}; rawset(r, "gulliMotion", cache) end
    local g = cache[key]
    if g == nil then
        g = group(r) or false
        if g then
            build(g)
            g:SetScript("OnFinished", function(self) if self.done then local d = self.done; self.done = nil; d() end end)
        end
        cache[key] = g
    end
    if not g then if onDone then onDone() end return false end
    if g.IsPlaying and g:IsPlaying() then g:Stop() end
    g.done = onDone
    g:Play()
    return true
end

-- r appears: it fades in while it moves dy pixels up into place (dy < 0: down into place); scale
-- is kept for older calls and does nothing. Calm: shows at once.
function S.MotionIn(r, dy, dur, scale, delay)
    if S.Calm() then return end
    local key = "in" .. tostring(dy or 0) .. tostring(scale or 1) .. tostring(delay or 0)
    play(r, key, function(g)
        local wait = (delay or 0) > 0 and step(g, "Alpha", 1, delay) or nil
        if wait and wait.SetFromAlpha then wait:SetFromAlpha(0); wait:SetToAlpha(0) end
        if dy and dy ~= 0 then
            local back = step(g, "Translation", 1, 0.001)
            if back then back:SetOffset(0, -dy) end
            local go = step(g, "Translation", 2, dur or S.BASE, "OUT")
            if go then go:SetOffset(0, dy) end
        end
        local fade = step(g, "Alpha", 2, dur or S.BASE, "OUT")
        if fade and fade.SetFromAlpha then fade:SetFromAlpha(0); fade:SetToAlpha(1) end
    end)
end

-- r fades out, then done() runs; calm: done() at once.
function S.MotionOut(r, done, dur)
    if S.Calm() then if done then done() end return end
    play(r, "out", function(g)
        local fade = step(g, "Alpha", 1, dur or 0.14, "IN")
        if fade and fade.SetFromAlpha then fade:SetFromAlpha(1); fade:SetToAlpha(0) end
        if g.SetToFinalAlpha then g:SetToFinalAlpha(false) end
    end, done)
end

-- r was moved dx, dy pixels (its new place is already set): it slides there from the old one.
function S.MotionSlide(r, dx, dy, dur)
    if S.Calm() or ((dx or 0) == 0 and (dy or 0) == 0) then return end
    local key = "slide" .. tostring(dx) .. "," .. tostring(dy)
    play(r, key, function(g)
        local back = step(g, "Translation", 1, 0.001)
        if back then back:SetOffset(-(dx or 0), -(dy or 0)) end
        local go = step(g, "Translation", 2, dur or S.BASE, "OUT")
        if go then go:SetOffset(dx or 0, dy or 0) end
    end)
end

-- r grows from `from` to its size (a tick, a new icon).
function S.MotionPop(r, from, dur)
    if S.Calm() then return end
    play(r, "pop" .. tostring(from), function(g)
        -- Only a fade: a scaled box of several textures shows seams between them.
        local fade = step(g, "Alpha", 1, dur or S.BASE, "OUT")
        if fade and fade.SetFromAlpha then fade:SetFromAlpha(0.2); fade:SetToAlpha(1) end
    end)
end

-- Gulli Glass ran one pass of light over a window as it opened; Gulli Hearth does not.
local function sweep() end
S.Sweep = sweep

-- A value that moves to its target over dur seconds: S.Tween(owner, key, from, to, dur, apply).
-- apply(v) runs each frame; calm or without OnUpdate it runs once with the target.
function S.Tween(owner, key, from, to, dur, apply)
    local list = rawget(owner, "gulliTweens")
    if S.Calm() or not from or from == to or not CreateFrame then
        -- A tween of the same key still running would carry the value on to its old end
        -- afterwards (the hub's selection plate stood on an empty row after a search).
        local d = type(list) == "table" and list[key]
        if d then d:SetScript("OnUpdate", nil) end
        apply(to)
        return
    end
    if type(list) ~= "table" then list = {}; rawset(owner, "gulliTweens", list) end
    local d = list[key]
    if not d then
        d = CreateFrame("Frame", nil, owner)
        rawset(d, "gulliTween", true)
        list[key] = d
    end
    local t = 0
    d:SetScript("OnUpdate", function(self, dt)
        t = t + (dt or 1)
        local x = math.min(1, t / (dur or 0.4))
        local e = 1 - (1 - x) * (1 - x) * (1 - x)
        apply(from + (to - from) * e)
        if x >= 1 then self:SetScript("OnUpdate", nil) end
    end)
end

-- S.Text(parent, size, color, flags, face): face as in S.SetFont ("body", "bold", "title").
function S.Text(parent, size, color, flags, face)
    local t = parent:CreateFontString(nil, "OVERLAY")
    S.SetFont(t, size or 13, flags, face)
    t:SetShadowOffset(1, -1)
    t:SetShadowColor(0, 0, 0, 1)
    local c = color or S.TEXT
    t:SetTextColor(c[1], c[2], c[3], c[4])
    t:SetJustifyH("LEFT")
    return t
end

-- A muted line of text; anchor it on both sides and it wraps.
function S.Note(parent, size)
    local t = S.Text(parent, size or 12, S.MUTED)
    t:SetJustifyV("TOP")
    return t
end

-- A grey paragraph of a known width; returns it and its height, for S.Stack.
function S.Paragraph(parent, text, width, size)
    local t = S.Note(parent, size or 12)
    t:SetWidth(width)
    t:SetText(text or "")
    return t, math.ceil(tonumber(t:GetStringHeight()) or 14)
end

-- A thin line across its parent, for separating rows.
function S.Divider(parent, color)
    return tex(parent, "BORDER", 0, color or S.LINE)
end

-- A short "Gulli Merchant" becomes "Merchant": the icon already says it is ours.
local function shortTitle(title)
    title = tostring(title or "")
    return (title:gsub("^Gulli[%s%-]+", ""))
end

-- Buttons ------------------------------------------------------------------------------------

-- Keeps a widget's look in step with whether it is enabled. The game does not always send
-- OnEnable/OnDisable (not for a frame that is hidden when its state changes), so the look is
-- also set from SetEnabled, Enable, Disable and OnShow, always from IsEnabled.
function S.FollowEnabled(b, look)
    local function sync(self) look(self, self:IsEnabled() and true or false) end
    local set, en, dis = b.SetEnabled, b.Enable, b.Disable
    if set then b.SetEnabled = function(self, v) set(self, v); sync(self) end end
    if en then b.Enable = function(self) en(self); sync(self) end end
    if dis then b.Disable = function(self) dis(self); sync(self) end end
    b:SetScript("OnDisable", sync)
    b:SetScript("OnEnable", sync)
    b:HookScript("OnShow", sync)
end

local function paint(b)
    local hover = b.hover and b:IsEnabled()
    local down = b.down and b:IsEnabled()
    -- A press moves the text one pixel down, from where the button keeps it (after an icon).
    local pad = rawget(b, "textPad")
    if b.text and pad then
        local y = down and -1 or 0
        b.text:SetPoint("LEFT", pad, y)
        b.text:SetPoint("RIGHT", -6, y)
    end
    if down then hover = false end
    if (b.kind == "primary" or b.kind == "danger") and not b:IsEnabled() then
        -- a main action that cannot run now looks like a plain dim button, not a lit one
        S.Fill(b, S.RAISED)
        S.SetBorder(b, S.LINE)
        b.text:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
    elseif b.kind == "primary" or b.kind == "danger" then
        local c = b.kind == "danger" and S.DANGER_FILL or S.FILL
        local e = b.kind == "danger" and S.DANGER_EDGE or S.FILL_EDGE
        local k = down and 0.82 or hover and 1.18 or 1
        S.Fill(b, { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1 })
        S.SetBorder(b, e)
        b.text:SetTextColor(1, 1, 1, 1)
        b.text:SetShadowColor(0, 0, 0, 1)
    elseif b.kind == "back" then
        -- a way back: gold, so it is found at once (owner's decision of 2026-11-21)
        local c, k = S.BACK_FILL, down and 0.82 or hover and 1.12 or 1
        S.Fill(b, { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1 })
        S.SetBorder(b, S.BACK_EDGE)
        b.text:SetTextColor(S.BACK_TEXT[1], S.BACK_TEXT[2], S.BACK_TEXT[3], 1)
        b.text:SetShadowColor(0, 0, 0, 0)
    elseif b.kind == "ghost" then
        S.Fill(b, (hover or down) and S.HOVER or S.CLEAR)
        S.SetBorder(b, S.CLEAR)
    else
        S.Fill(b, down and S.PRESSED or hover and S.RAISED_HOVER or S.RAISED)
        S.SetBorder(b, hover and S.EDGE or S.LINE)
    end
end

-- A flat button: the edge lights up in the accent colour under the cursor.
function S.Button(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 110, height or 30)
    S.Box(b, S.RAISED, S.LINE, S.R_MD)
    -- Gulli Glass had a light along the top of a button; b.hi stays for older code, hidden.
    b.hi = tex(b, "BORDER", 6, S.CLEAR)
    b.hi:SetPoint("TOPLEFT", S.R_MD, -1)
    b.hi:SetPoint("TOPRIGHT", -S.R_MD, -1)
    b.hi:SetHeight(1)
    b.hi:Hide()
    b.text = S.Text(b, 13)
    b.text:SetPoint("LEFT", 6, 0)
    b.text:SetPoint("RIGHT", -6, 0)
    b.text:SetJustifyH("CENTER")
    b.text:SetWordWrap(false)
    b.textPad = 6
    b.kind = "normal"
    b.SetText = function(self, s) self.text:SetText(s) end
    b.GetText = function(self) return self.text:GetText() end
    b:SetScript("OnEnter", function(self) self.hover = true; paint(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; paint(self) end)
    S.FollowEnabled(b, function(self, on) self.text:SetAlpha(on and 1 or 0.4); paint(self) end)
    -- A press darkens it and moves the text one pixel down. No scaling: a box made of many
    -- textures scaled by a fraction shows seams between them.
    b:HookScript("OnMouseDown", function(self)
        if self:IsEnabled() then self.down = true; paint(self) end
    end)
    b:HookScript("OnMouseUp", function(self) self.down = false; paint(self) end)
    b:HookScript("OnHide", function(self) self.down = false end)
    return b
end

-- Tab icons with one meaning in every module (pass them as the icons of S.Tabs).
local TI = "Interface\\Icons\\"
S.TAB = {
    settings = TI .. "Trade_Engineering", rules = TI .. "INV_Scroll_05", recent = TI .. "INV_Misc_PocketWatch_01",
    list = TI .. "INV_Scroll_02", group = TI .. "INV_Misc_GroupNeedMore", char = TI .. "INV_Misc_Head_Human_01",
    overview = TI .. "INV_Misc_Spyglass_02", quests = TI .. "INV_Scroll_03", items = TI .. "INV_Misc_Bag_10",
    search = TI .. "INV_Misc_Spyglass_03", mail = TI .. "INV_Letter_15", write = TI .. "INV_Letter_01",
    vendor = TI .. "INV_Misc_Coin_01", chat = TI .. "INV_Letter_02", more = TI .. "INV_Misc_Note_05",
}

-- Group roles, in every module that names one.
S.ROLE_ICON = { TANK = TI .. "Ability_Warrior_DefensiveStance", HEALER = TI .. "Spell_Holy_FlashHeal",
                DPS = TI .. "INV_Sword_04" }

-- A game icon inside a line of text (|T...|t), cropped like the icon boxes.
function S.IconTag(path, size)
    size = size or 14
    return "|T" .. path .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t"
end

-- A small game icon on the left of a button or tab, before its text (nil removes it). Only for
-- tabs, filters and pick-one choices (a kind, a role, a roll); main actions stay text.
function S.SetButtonIcon(b, path, size)
    size = size or 16
    if not rawget(b, "btnIcon") then
        b.btnIcon = b:CreateTexture(nil, "ARTWORK")
        b.btnIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        S.RoundMask(b, b.btnIcon)
    end
    b.btnIcon:SetSize(size, size)
    b.btnIcon:ClearAllPoints()
    b.btnIcon:SetPoint("LEFT", 7, 0)
    b.btnIcon:SetTexture(path)
    b.btnIcon:SetShown(path ~= nil)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", path and size + 11 or 6, 0)
    b.text:SetPoint("RIGHT", -6, 0)
    if rawget(b, "textPad") then b.textPad = path and size + 11 or 6 end
    return b
end

-- A choice with a game icon: the icon (with a count in its corner) on the left, a title and a
-- muted line under it; `vertical` puts the icon on top and the title under it (no line).
-- tile:Set{ icon, title, sub, count, quality }; SetEnabled greys it out.
function S.IconTile(parent, width, height, vertical)
    height = height or (vertical and 54 or 36)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 110, height)
    S.Box(b, S.RAISED, S.EDGE, S.R_MD)
    b.kind = "normal"
    b.title = S.Text(b, 12)
    b.title:SetWordWrap(false)
    b.sub = S.Text(b, 12, S.MUTED)
    b.sub:SetWordWrap(false)
    if vertical then
        b.item = S.ItemIcon(b, height - 24)
        b.item:SetPoint("TOP", 0, -4)
        b.title:SetPoint("BOTTOMLEFT", 3, 4)
        b.title:SetPoint("BOTTOMRIGHT", -3, 4)
        b.title:SetJustifyH("CENTER")
        b.sub:Hide()
    else
        b.item = S.ItemIcon(b, height - 8)
        b.item:SetPoint("LEFT", 4, 0)
        b.title:SetPoint("TOPLEFT", b.item, "TOPRIGHT", 5, -1)
        b.title:SetPoint("RIGHT", -4, 0)
        b.title:SetJustifyH("LEFT")
        b.sub:SetPoint("BOTTOMLEFT", b.item, "BOTTOMRIGHT", 5, 1)
        b.sub:SetPoint("RIGHT", -4, 0)
        b.sub:SetJustifyH("LEFT")
    end
    b.text = b.title
    function b:Set(o)
        self.item:Set(o.icon, o.count, o.quality)
        self.item.count:SetText(o.count and o.count > 0 and tostring(o.count) or "")
        self.title:SetText(o.title or "")
        self.sub:SetText(o.sub or "")
    end
    b.SetText = function(self, s) self.title:SetText(s) end
    b.GetText = function(self) return self.title:GetText() end
    local function dim(self, a) self.item:SetAlpha(a); self.title:SetAlpha(a); self.sub:SetAlpha(a) end
    b:SetScript("OnEnter", function(self) self.hover = true; paint(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; paint(self) end)
    S.FollowEnabled(b, function(self, on) dim(self, on and 1 or 0.4); paint(self) end)
    return b
end

-- The one main action of a view: filled with the accent colour.
function S.Primary(b)
    b.kind = "primary"
    paint(b)
    return b
end

-- An action that removes something for good: filled red.
function S.Danger(b)
    b.kind = "danger"
    paint(b)
    return b
end

-- A way back to the page before (a list, a grid): gold with dark text, before the page's tabs.
function S.Return(b)
    b.kind = "back"
    paint(b)
    return b
end

-- A button without a box, for small actions inside a row.
function S.Ghost(b)
    b.kind = "ghost"
    if b.hi then b.hi:Hide() end
    b.text:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
    paint(b)
    return b
end

-- A button that fits its text: S.Button with the width of the label plus padding.
function S.FitButton(parent, text, height, minWidth)
    local b = S.Button(parent, 10, height or 30)
    b:SetText(text)
    b:SetWidth(math.max(minWidth or 72, math.floor(strw(b.text) + 28)))
    return b
end

-- A round close button with an X drawn from two lines.
local function closeButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 28)
    S.Box(b, S.CLEAR, S.CLEAR, 14)
    local lines = {}
    for i, d in ipairs({ { "TOPLEFT", 9, -9, "BOTTOMRIGHT", -9, 9 }, { "BOTTOMLEFT", 9, 9, "TOPRIGHT", -9, -9 } }) do
        local l = b:CreateLine(nil, "ARTWORK")
        l:SetThickness(1.5)
        l:SetColorTexture(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
        l:SetStartPoint(d[1], b, d[2], d[3])
        l:SetEndPoint(d[4], b, d[5], d[6])
        lines[i] = l
    end
    local function color(c) for _, l in ipairs(lines) do l:SetColorTexture(c[1], c[2], c[3], 1) end end
    b:SetScript("OnEnter", function(self) S.Fill(self, { S.BAD[1], S.BAD[2], S.BAD[3], 0.25 }); color(S.TEXT) end)
    b:SetScript("OnLeave", function(self) S.Fill(self, S.CLEAR); color(S.MUTED) end)
    b:SetScript("OnClick", onClick)
    return b
end
S.Close = closeButton

-- Inputs -------------------------------------------------------------------------------------

-- A flat check box: a dark rounded square that fills with the accent colour and shows a tick
-- when ticked. It is 26 pixels so it is easy to hit by touch. state: true, false or "some"
-- (part of a group: a dash instead of the tick).
function S.Check(parent, size)
    local c = CreateFrame("Button", nil, parent)
    size = size or 26
    c:SetSize(size, size)
    local box = CreateFrame("Frame", nil, c)
    box:SetSize(16, 16)
    box:SetPoint("CENTER")
    S.Box(box, S.INPUT, S.EDGE, S.R_SM)
    c.box = box
    local ink = { 1, 1, 1, 1 }
    local function line(x1, y1, x2, y2)
        local l = box:CreateLine(nil, "OVERLAY")
        l:SetThickness(2)
        l:SetColorTexture(ink[1], ink[2], ink[3], 1)
        l:SetStartPoint("TOPLEFT", box, x1, y1)
        l:SetEndPoint("TOPLEFT", box, x2, y2)
        return l
    end
    c.tick = { line(3.5, -8, 6.5, -11), line(6.5, -11, 12.5, -4.5) }
    c.dash = line(4, -8, 12, -8)
    c.state = false
    function c:SetChecked(state)
        -- A tick the player sets (the cursor is on it) springs in.
        if state == true and self.state ~= true and self.IsMouseOver and self:IsMouseOver() then
            S.MotionPop(self.box, 0.7)
        end
        self.state = state
        local on = state and true or false
        S.Fill(self.box, on and S.FILL or S.INPUT)
        S.SetBorder(self.box, on and S.FILL_EDGE or S.EDGE)
        for _, l in ipairs(self.tick) do l:SetShown(state == true) end
        self.dash:SetShown(state == "some")
    end
    function c:GetChecked() return self.state == true end
    c:SetScript("OnEnter", function(self) S.SetBorder(self.box, S.Accent()) end)
    c:SetScript("OnLeave", function(self) S.SetBorder(self.box, self.state and S.FILL_EDGE or S.EDGE) end)
    c:SetChecked(false)
    return c
end

-- An on/off switch like a phone's: a pill that fills with the accent colour and a round knob
-- with a soft shadow that slides over. The button is 44 by 28 so it is easy to hit by touch.
function S.Switch(parent)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(44, 28)
    local track = CreateFrame("Frame", nil, s)
    track:SetSize(38, 22)
    track:SetPoint("CENTER")
    S.Box(track, S.OFF, S.CLEAR, 11)
    s.track = track
    s.shade = track:CreateTexture(nil, "ARTWORK", nil, 0)
    s.shade:SetTexture(S.GLOW_TEX)
    s.shade:SetVertexColor(0, 0, 0, 0.55)
    s.shade:SetSize(26, 26)
    s.knob = track:CreateTexture(nil, "ARTWORK", nil, 1)
    s.knob:SetTexture(S.ROUND)
    s.knob:SetSize(18, 18)
    s.shade:SetPoint("CENTER", s.knob, "CENTER", 0, -1)
    local function edge(self)
        if self.on then S.SetBorder(self.track, S.FILL_EDGE)
        else S.SetBorder(self.track, self.hover and S.Accent() or S.CLEAR) end
    end
    function s:SetChecked(on)
        local was = rawget(self, "on")
        self.on = on and true or false
        self.knob:ClearAllPoints()
        if self.on then
            self.knob:SetPoint("RIGHT", -2, 0)
            self.knob:SetVertexColor(1, 1, 1, 1)
            S.Fill(self.track, S.FILL)
        else
            self.knob:SetPoint("LEFT", 2, 0)
            self.knob:SetVertexColor(S.OFF_KNOB[1], S.OFF_KNOB[2], S.OFF_KNOB[3], 1)
            S.Fill(self.track, S.OFF)
        end
        edge(self)
        -- A change the player can see slides the knob over (16 pixels).
        if was ~= nil and was ~= self.on and self:IsVisible() then
            local dx = self.on and 16 or -16
            S.MotionSlide(self.knob, dx, 0)
            S.MotionSlide(self.shade, dx, 0)
        end
    end
    function s:GetChecked() return self.on end
    s:SetScript("OnEnter", function(self) self.hover = true; edge(self) end)
    s:SetScript("OnLeave", function(self) self.hover = false; edge(self) end)
    S.FollowEnabled(s, function(self, on) self:SetAlpha(on and 1 or 0.4) end)
    s:SetChecked(false)
    return s
end

function S.Edit(parent, width, height)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width or 44, height or 28)
    S.Box(e, S.INPUT, S.EDGE, S.R_MD)
    S.SetFont(e, 13)
    e:SetTextInsets(8, 8, 0, 0)
    e:SetJustifyH("CENTER")
    e:SetAutoFocus(false)
    e:SetScript("OnEditFocusGained", function(self) S.SetBorder(self, S.Accent()) end)
    e:SetScript("OnEditFocusLost", function(self) S.SetBorder(self, S.EDGE) end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

-- A grey hint inside an empty edit box, like "Search".
function S.Placeholder(edit, text)
    local p = S.Text(edit, 12, S.FAINT)
    p:SetPoint("LEFT", 8, 0)
    p:SetPoint("RIGHT", -8, 0)
    p:SetWordWrap(false)
    p:SetText(text)
    local function update(self) p:SetShown((self:GetText() or "") == "") end
    edit:HookScript("OnTextChanged", update)
    -- A later SetScript("OnTextChanged") would drop the hook and leave the hint over the text.
    local set = edit.SetScript
    edit.SetScript = function(self, name, fn, ...)
        if name == "OnTextChanged" then
            return set(self, name, function(e, ...) update(e); if fn then return fn(e, ...) end end)
        end
        return set(self, name, fn, ...)
    end
    edit.placeholder = p
    return p
end

-- A scroll area with a thin scroll bar that can be dragged by mouse or touch.
function S.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(1, 1)
    sf:SetScrollChild(child)
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetWidth(6)
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 0)
    bar:SetOrientation("VERTICAL")
    S.Box(bar, { 1, 1, 1, 0.03 }, S.CLEAR, 3)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 1, 1, 0.22)
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        bar:SetValue(bar:GetValue() - delta * (self.step or 40))
    end)
    -- The bar shows only when the content is taller than the view; the thumb is as long as the
    -- share in view. The view's own size can change later (docked in the hub), so it counts again.
    function sf:Update(contentHeight)
        self.content = contentHeight or self.content or 0
        local view = self:GetHeight()
        local range = self.content - view
        if range < 2 then range = 0 end
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0)
        if range > 0 and view > 0 then
            thumb:SetHeight(math.max(24, math.floor(view * view / self.content)))
        end
        if bar:GetValue() > range then bar:SetValue(range) end
        if range == 0 then self:SetVerticalScroll(0) end
    end
    sf:SetScript("OnSizeChanged", function(self, w)
        if self.onResize then self.onResize(self, w) end
        if self.content then self:Update() end
    end)
    function sf:Top() bar:SetValue(0); self:SetVerticalScroll(0) end
    sf.child, sf.bar = child, bar
    return sf
end

-- A page that scrolls when what it holds is taller than the window (settings in a language
-- with long texts, a short hub). Build into page.inner, as wide as `width` until the page has
-- its own width, then call page:SetContent(height).
function S.ScrollPage(parent, width)
    local page = CreateFrame("Frame", nil, parent)
    local sf = S.Scroll(page)
    sf:SetPoint("TOPLEFT")
    sf:SetPoint("BOTTOMRIGHT", -10, 0)
    page.inner, page.scroll = sf.child, sf
    sf.child:SetWidth(math.max(1, (width or 400) - 10))
    sf.onResize = function(_, w) if w and w > 0 then sf.child:SetWidth(w) end end
    function page:SetContent(h)
        self.inner:SetHeight(math.max(1, h))
        self.scroll:Update(h)
    end
    return page
end

-- A multi-line text box that scrolls, for lists typed one entry per line.
function S.Memo(parent, width, height)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(width, height)
    S.Box(box, S.INPUT, S.EDGE, S.R_MD)
    local sf = S.Scroll(box)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -16, 8)
    local e = CreateFrame("EditBox", nil, sf)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    S.SetFont(e, 13)
    e:SetWidth(width - 28)
    e:SetHeight(height - 16)
    sf:SetScrollChild(e)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function() S.SetBorder(box, S.Accent()) end)
    e:SetScript("OnEditFocusLost", function() S.SetBorder(box, S.EDGE) end)
    -- Keep the line with the cursor in view.
    e:SetScript("OnCursorChanged", function(self, _, y, _, h)
        sf:Update(self:GetHeight())
        local top, view = sf:GetVerticalScroll(), sf:GetHeight()
        y = -y
        if y < top then sf.bar:SetValue(y)
        elseif y + h > top + view then sf.bar:SetValue(y + h - view) end
    end)
    -- A click anywhere in the box starts typing, also below the last line.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() e:SetFocus() end)
    box.edit, box.scroll = e, sf
    return box
end

-- Choosers -----------------------------------------------------------------------------------

-- A flat pill that can be selected, for filters such as All / On / Off.
function S.Pill(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 110, height or 28)
    S.Box(b, S.RAISED, S.EDGE, math.floor((height or 28) / 2))
    b.text = S.Text(b, 12)
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("CENTER")
    b.text:SetWordWrap(false)
    b.kind = "normal"
    b.SetText = function(self, s) self.text:SetText(s) end
    b.GetText = function(self) return self.text:GetText() end
    S.FollowEnabled(b, function(self, on) self.text:SetAlpha(on and 1 or 0.4) end)
    function b:SetSelected(on)
        self.selected = on
        local a = S.Accent()
        if on then
            S.Fill(self, { a[1], a[2], a[3], 0.20 })
            S.SetBorder(self, a)
            self.text:SetTextColor(a[1], a[2], a[3], 1)
        else
            S.Fill(self, S.RAISED)
            S.SetBorder(self, S.EDGE)
            self.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
        end
    end
    b:SetScript("OnEnter", function(self) if not self.selected then S.SetBorder(self, S.Accent()) end end)
    b:SetScript("OnLeave", function(self) self:SetSelected(self.selected) end)
    return b
end

-- A segmented control: one track with a part per label, the chosen one lit by a plate that
-- slides to it. width is the width of each part (nil fits each label). onSelect(i) runs on a
-- click and on Select(i). t.frame is the track (anchored to the top left of parent; move it
-- freely), t.buttons the parts.
-- icons (optional) is a list of game icon paths, one per label, shown left of the text; with
-- an empty label the icon alone fills the part (set button.tip so the cursor names it).
-- style "line" makes page tabs instead (S.PageTabs): no track, a hairline under them and a
-- glowing accent line under the chosen one.
function S.Tabs(parent, labels, width, onSelect, height, icons, style)
    local line = style == "line"
    height = height or (line and 34 or 30)
    local t = { buttons = {}, selected = 1 }
    local track = CreateFrame("Frame", nil, parent)
    track:SetPoint("TOPLEFT")
    if line then
        S.Box(track, S.CLEAR, S.CLEAR)
        local rule = tex(track, "BORDER", 0, S.LINE)
        rule:SetPoint("BOTTOMLEFT")
        rule:SetHeight(1)
        track.rule = rule
    else
        S.Box(track, S.INPUT, S.LINE, S.R_LG)
    end
    t.frame = track
    -- The plate (or line) under the chosen part, one for the whole control so it can slide.
    local ind = CreateFrame("Frame", nil, track)
    if ind.SetFrameLevel then ind:SetFrameLevel((tonumber(track:GetFrameLevel()) or 0) + 1) end
    local a = S.Accent()
    if line then
        ind.bar = tex(ind, "ARTWORK", 1, a)
        ind.bar:SetPoint("BOTTOMLEFT", 0, 0)
        ind.bar:SetPoint("BOTTOMRIGHT", 0, 0)
        ind.bar:SetHeight(2)
        ind.glow = ind:CreateTexture(nil, "ARTWORK", nil, 0)
        ind.glow:SetTexture(S.GLOW_TEX)
        if ind.glow.SetBlendMode then ind.glow:SetBlendMode("ADD") end
        ind.glow:SetVertexColor(a[1], a[2], a[3], 0.3)
        ind.glow:SetPoint("BOTTOMLEFT", -4, -3)
        ind.glow:SetPoint("BOTTOMRIGHT", 4, -3)
        ind.glow:SetHeight(8)
    else
        S.Box(ind, { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 }, { S.FILL_EDGE[1], S.FILL_EDGE[2], S.FILL_EDGE[3], 0.6 }, S.R_MD)
        ind.hi = tex(ind, "BORDER", 6, S.CLEAR)
        ind.hi:SetPoint("TOPLEFT", S.R_MD, -1)
        ind.hi:SetPoint("TOPRIGHT", -S.R_MD, -1)
        ind.hi:SetHeight(1)
    end
    t.indicator = ind
    local x = line and 0 or 2
    for i, label in ipairs(labels) do
        local b = CreateFrame("Button", nil, track)
        if b.SetFrameLevel then b:SetFrameLevel((tonumber(track:GetFrameLevel()) or 0) + 2) end
        S.Box(b, S.CLEAR, S.CLEAR, S.R_MD)
        b.text = S.Text(b, line and 13 or 12, S.MUTED)
        b.text:SetPoint("LEFT", 6, 0)
        b.text:SetPoint("RIGHT", -6, 0)
        b.text:SetJustifyH("CENTER")
        b.text:SetWordWrap(false)
        b.text:SetText(label)
        b.SetText = function(self, s) self.text:SetText(s) end
        b.GetText = function(self) return self.text:GetText() end
        if icons and icons[i] and label == "" then
            S.SetButtonIcon(b, icons[i], 18)
            b.btnIcon:ClearAllPoints()
            b.btnIcon:SetPoint("CENTER")
        elseif icons and icons[i] then
            S.SetButtonIcon(b, icons[i], 14)
        end
        local w = width or math.floor(strw(b.text) + 28 + (icons and icons[i] and 18 or 0))
        b:SetSize(w, line and height - 1 or height - 4)
        b:SetPoint("TOPLEFT", x, line and 0 or -2)
        b.x = x
        b.w0 = w
        x = x + w + (line and 2 or 0)
        -- Kept for older code that reads it; the indicator shows the choice now.
        b.bar = tex(b, "ARTWORK", 0, a)
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 6, 0)
        b.bar:SetPoint("BOTTOMRIGHT", -6, 0)
        b.bar:Hide()
        b:SetScript("OnClick", function() t:Select(i) end)
        b:SetScript("OnEnter", function(self)
            if t.selected ~= i then
                if line then self.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
                else S.Fill(self, S.HOVER) end
            end
            if self.tip and GameTooltip and GameTooltip.SetOwner then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(self.tip)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self)
            if t.selected ~= i then
                S.Fill(self, S.CLEAR)
                self.text:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
            end
            if self.tip and GameTooltip then GameTooltip:Hide() end
        end)
        t.buttons[i] = b
    end
    track:SetSize(x + (line and 0 or 2), height)
    -- The hairline under page tabs runs on to the right edge of their parent.
    local function fitRule()
        if not line then return end
        local w = x
        local pr, tl = tonumber((parent:GetRight())), tonumber((track:GetLeft()))
        if pr and tl and pr - tl > w then w = pr - tl end
        track.rule:SetWidth(w)
    end
    -- A track stretched wider than its parts (anchored on both sides) shares the room out
    -- among them, so no empty part stays at its right end.
    local natural = x
    local function spread()
        if line then return end
        local tw = tonumber((track:GetWidth())) or 0
        local room = tw - 4
        local sum = natural - 2
        local extra = room > sum and room - sum or 0
        local bx, n = 2, #t.buttons
        for i, b in ipairs(t.buttons) do
            local w = b.w0
            if extra > 0 then
                w = i == n and (room - (bx - 2)) or math.floor(b.w0 + extra * b.w0 / sum)
            end
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", bx, -2)
            b.x = bx
            bx = bx + w
        end
    end
    if line then
        track:HookScript("OnShow", fitRule)
        track:HookScript("OnSizeChanged", fitRule)
    else
        track:HookScript("OnShow", spread)
        track:HookScript("OnSizeChanged", spread)
    end
    local function place(b, slide)
        local old = rawget(ind, "x")
        ind:ClearAllPoints()
        ind:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
        ind:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, line and -1 or 0)
        ind.x = b.x
        if slide and old and old ~= b.x and ind:IsVisible() then S.MotionSlide(ind, b.x - old, 0) end
    end
    function t:Select(i, quiet)
        self.selected = i
        spread()
        for j, b in ipairs(self.buttons) do
            local on = j == i
            S.Fill(b, S.CLEAR)
            S.SetBorder(b, S.CLEAR)
            local c = on and S.TEXT or S.MUTED
            b.text:SetTextColor(c[1], c[2], c[3], 1)
            if rawget(b, "btnIcon") then b.btnIcon:SetAlpha(on and 1 or 0.55) end
            if on then place(b, not quiet) end
        end
        fitRule()
        if onSelect and not quiet then onSelect(i) end
    end
    t:Select(1, true)
    return t
end

-- Page tabs over a window's body: S.Tabs with the "line" look.
function S.PageTabs(parent, labels, width, onSelect, height, icons)
    return S.Tabs(parent, labels, width, onSelect, height or 30, icons, "line")
end

-- A row wider than its room scrolls sideways (owner's request of 2026-12-11: the Tweaks filter
-- track ran out of the hub). S.HScroll(parent, row, width) lays row (a frame with its width set)
-- into a clipping strip of that width. While row is wider, a round arrow at each end (dim at its
-- end) and the mouse wheel move it by S.HSCROLL_STEP, and h:Reveal(x, w) brings a part into
-- view. h.frame is the strip: anchor it where row stood. h:Layout() after row or width changed.
S.HSCROLL_STEP = 120
S.HSCROLL_ARROW = 24

-- The offset kept inside 0..total-room, and that maximum.
function S.HScrollOffset(total, room, off)
    local max = math.max(0, math.floor((tonumber(total) or 0) - (tonumber(room) or 0) + 0.5))
    off = math.floor((tonumber(off) or 0) + 0.5)
    if off < 0 then off = 0 elseif off > max then off = max end
    return off, max
end

function S.HScroll(parent, row, width)
    local h = { off = 0, max = 0, width = width, room = width }
    local height = tonumber((row:GetHeight())) or 30
    local strip = CreateFrame("Frame", nil, parent)
    strip:SetSize(width, height)
    local clip = CreateFrame("Frame", nil, strip)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    row:SetParent(clip)
    h.frame, h.clip, h.row = strip, clip, row
    local A = S.HSCROLL_ARROW
    local function arrow(text, dir)
        local a = S.Button(strip, A, height)
        a:SetText(text)
        if a.SetFrameLevel then a:SetFrameLevel((tonumber(strip:GetFrameLevel()) or 0) + 5) end
        a:SetScript("OnClick", function() h:Scroll(dir * S.HSCROLL_STEP) end)
        a:Hide()
        return a
    end
    h.left = arrow("\194\171", -1)
    h.left:SetPoint("LEFT", strip, "LEFT", 0, 0)
    h.right = arrow("\194\187", 1)
    h.right:SetPoint("RIGHT", strip, "RIGHT", 0, 0)
    function h:Layout()
        local total = tonumber((row:GetWidth())) or 0
        local over = total > self.width + 0.5
        local pad = over and (A + 4) or 0
        self.room = math.max(1, self.width - 2 * pad)
        clip:ClearAllPoints()
        clip:SetPoint("TOPLEFT", strip, "TOPLEFT", pad, 0)
        clip:SetSize(self.room, height)
        self.off, self.max = S.HScrollOffset(total, self.room, self.off)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", clip, "TOPLEFT", -self.off, 0)
        self.left:SetShown(over)
        self.right:SetShown(over)
        self.left:SetAlpha(self.off > 0 and 1 or 0.35)
        self.right:SetAlpha(self.off < self.max and 1 or 0.35)
    end
    function h:Scroll(by)
        self.off = (self.off or 0) + (tonumber(by) or 0)
        self:Layout()
    end
    function h:Reveal(x, w)
        x, w = tonumber(x) or 0, tonumber(w) or 0
        if x < self.off then self.off = x
        elseif x + w > self.off + self.room then self.off = x + w - self.room end
        self:Layout()
    end
    function h:SetWidth(w)
        self.width = w
        strip:SetWidth(w)
        self:Layout()
    end
    if strip.EnableMouseWheel then strip:EnableMouseWheel(true) end
    strip:SetScript("OnMouseWheel", function(_, delta)
        if h.max > 0 then h:Scroll((tonumber(delta) or 0) > 0 and -S.HSCROLL_STEP or S.HSCROLL_STEP) end
    end)
    strip:HookScript("OnShow", function() h:Layout() end)
    row:HookScript("OnSizeChanged", function() h:Layout() end)
    h:Layout()
    return h
end

-- Layout -------------------------------------------------------------------------------------

-- Places frames under each other with a fixed gap, so no window counts pixels by hand.
-- st:Add(frame, height[, gap]) puts frame across the parent; st.y is the height used so far.
function S.Stack(parent, gap, startY)
    local st = { y = startY or 0, gap = gap or S.GAP, items = {} }
    function st:Add(frame, height, gapAfter)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -self.y)
        frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -self.y)
        if height then frame:SetHeight(height) end
        self.items[#self.items + 1] = frame
        self.y = self.y + (height or frame:GetHeight()) + (gapAfter or self.gap)
        return frame
    end
    function st:Space(n) self.y = self.y + n end
    function st:Height() return math.max(0, self.y - self.gap) end
    return st
end

-- A card: a lighter panel with an optional title (a game icon before it, a grey hint on the
-- right) for one group of things. card.body is the area inside the padding, under the title.
function S.Card(parent, title, hint, icon)
    local c = CreateFrame("Frame", nil, parent)
    S.Box(c, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(c, S.R_LG)
    c.body = CreateFrame("Frame", nil, c)
    c.body:SetPoint("BOTTOMRIGHT", -S.INSET, S.INSET)
    if title then
        c.title = S.Text(c, 12, S.GOLD_DIM, nil, "bold")
        if icon then
            c.icon = S.IconBox(c, 18, icon)
            c.icon:SetPoint("TOPLEFT", S.INSET, -10)
            c.title:SetPoint("TOPLEFT", S.INSET + 26, -12)
        else
            c.title:SetPoint("TOPLEFT", S.INSET, -12)
        end
        c.title:SetWordWrap(false)
        c.title:SetText(title)
        c.hint = S.Text(c, 12, S.FAINT)
        c.hint:SetPoint("TOPRIGHT", -S.INSET, -13)
        c.hint:SetJustifyH("RIGHT")
        c.hint:SetWordWrap(false)
        c.hint:SetText(hint or "")
        c.title:SetPoint("RIGHT", c.hint, "LEFT", -8, 0)
        c.body:SetPoint("TOPLEFT", S.INSET, -36)
    else
        c.body:SetPoint("TOPLEFT", S.INSET, -S.INSET)
    end
    -- Card titles are dim gold bold capitals: section labels.
    if title then
        local set = c.title.SetText
        c.title.SetText = function(self, t) set(self, S.Upper(t)) end
        c.title:SetText(title)
    end
    function c:SetTitle(t, h)
        if self.title then self.title:SetText(t) end
        if h and self.hint then self.hint:SetText(h) end
    end
    -- The card height that fits a body of h pixels.
    function c:Fit(h)
        local total = h + (title and 36 or S.INSET) + S.INSET
        self:SetHeight(total)
        return total
    end
    return c
end

-- The width a frame will likely get: its own, else the nearest parent's that has one, less a
-- window's and a card's padding for each step that had none.
function S.GuessWidth(f)
    local steps = 0
    while f and steps < 12 do
        local w = tonumber((f.GetWidth and f:GetWidth())) or 0
        if w > 100 then return math.max(200, w - 2 * (S.PAD + S.INSET) * math.min(steps, 1)) end
        steps = steps + 1
        f = f.GetParent and f:GetParent() or nil
    end
    return 400
end

-- A settings row: the label and an optional grey line under it on the left, a control on the
-- right (a switch, an edit box, a button...). row.control is that control.
function S.SettingRow(parent, label, desc, control, controlWidth, icon)
    local row = CreateFrame("Frame", nil, parent)
    local left = 0
    if icon then
        row.icon = S.IconBox(row, 26, icon)
        row.icon:SetPoint("LEFT", 0, 0)
        left = 26 + 12
    end
    row.label = S.Text(row, 12)
    row.label:SetWordWrap(false)
    row.label:SetText(label)
    local right = -((controlWidth or (control and control:GetWidth()) or 0) + 12)
    if desc and desc ~= "" then
        row.label:SetPoint("TOPLEFT", left, -9)
        row.label:SetPoint("TOPRIGHT", right, -9)
        row.desc = S.Note(row, 12)
        row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
        row.desc:SetPoint("TOPRIGHT", row.label, "BOTTOMRIGHT", 0, -3)
        row.desc:SetMaxLines(2)
        row.desc:SetText(desc)
        -- The card is placed after its rows, so its width may be a guess: the nearest frame up
        -- the chain that has a width, less the paddings. A second line that the guess misses
        -- still fits the row, only tightly.
        local pw = tonumber((parent:GetWidth())) or 0
        if pw <= 100 then pw = S.rowWidth or S.GuessWidth(parent) end
        local avail = pw - left + right
        local two = (tonumber((row.desc:GetStringWidth())) or 0) > avail
        row.height = S.ROW_DESC_H + (two and 14 or 0)
    else
        row.label:SetPoint("LEFT", left, 0)
        row.label:SetPoint("RIGHT", right, 0)
        row.height = S.ROW_H
    end
    if control then
        control:SetParent(row)
        control:ClearAllPoints()
        control:SetPoint("RIGHT", 0, 0)
        row.control = control
    end
    row.line = S.Divider(row)
    row.line:SetPoint("BOTTOMLEFT")
    row.line:SetPoint("BOTTOMRIGHT")
    row.line:SetHeight(1)
    return row
end

-- A settings row with an on/off switch. get() and set(value) read and write the setting.
-- extra (an edit box for a number...) sits left of the switch.
function S.SwitchRow(parent, label, desc, get, set, extra, icon)
    local sw = S.Switch(parent)
    local row = S.SettingRow(parent, label, desc, sw, 44 + (extra and (extra:GetWidth() + 8) or 0), icon)
    row.switch = sw
    if extra then
        extra:SetParent(row)
        extra:ClearAllPoints()
        extra:SetPoint("RIGHT", sw, "LEFT", -8, 0)
        row.extra = extra
    end
    sw:SetScript("OnClick", function(self)
        set(not get())
        self:SetChecked(get())
    end)
    row:SetScript("OnShow", function() sw:SetChecked(get()) end)
    sw:SetChecked(get())
    function row:SetChecked(v) sw:SetChecked(v) end
    function row:GetChecked() return sw:GetChecked() end
    return row
end

-- A card full of settings rows, stacked with their dividers. rows: { label, desc, get, set }
-- for a switch, or { label, desc, control = frame } for any other control; icon = a game icon
-- path shows it at the start of the row. Returns the card
-- and its height; card.rows has the rows in order.
function S.SettingsCard(parent, title, rows, hint, icon)
    local card = S.Card(parent, title, hint, icon)
    card.rows = {}
    local st = S.Stack(card.body, 0)
    S.rowWidth = S.GuessWidth(parent) - 2 * S.INSET
    for i, r in ipairs(rows) do
        local row = r.control and S.SettingRow(card.body, r[1], r[2], r.control, nil, r.icon)
            or S.SwitchRow(card.body, r[1], r[2], r[3], r[4], r.extra, r.icon)
        st:Add(row, row.height)
        row.line:SetShown(i < #rows)
        card.rows[i] = row
    end
    S.rowWidth = nil
    return card, card:Fit(st:Height() - (title and 6 or 0))
end

-- An on/off switch with its label to the right, for a setting outside a settings card (a list
-- filter). get() and set(value) read and write the setting. The label is anchored to the switch,
-- so put the switch where the row goes. Check boxes are for picking entries of a list, never for
-- a setting.
function S.SwitchLabel(parent, label, get, set, width)
    local s = S.Switch(parent)
    s.label = S.Text(s, 12)
    s.label:SetPoint("LEFT", s, "RIGHT", 4, 0)
    s.label:SetWidth(width or 300)
    s.label:SetWordWrap(false)
    s.label:SetText(label)
    s:SetScript("OnClick", function(self)
        set(not get())
        self:SetChecked(get())
    end)
    s:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    s:SetChecked(get())
    return s
end

-- Compact settings --------------------------------------------------------------------------
-- Settings are small so that many fit on one screen (owner's request of 2026-12-02); what the
-- player works with stays large. A setting is a cell 28 high: a small icon, its name on one
-- line and its control at the right (a small switch, a drop-down value, or any control given).
-- What the setting does is the cell's tooltip, never a line under it. S.SettingGrid lays cells
-- out in columns; a cell too long for a column in some language takes the whole row (and the
-- next short cell fills the row before it, so no hole is left).
S.CELL_H, S.HEAD_H = 28, 24

-- The same pill as S.Switch, lower. Its button is higher and wider than the pill, for a finger.
function S.MiniSwitch(parent)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(40, 28)
    local track = CreateFrame("Frame", nil, s)
    track:SetSize(30, 16)
    track:SetPoint("CENTER")
    S.Box(track, S.OFF, S.CLEAR, 8)
    s.track = track
    s.knob = track:CreateTexture(nil, "ARTWORK", nil, 1)
    s.knob:SetTexture(S.ROUND)
    s.knob:SetSize(12, 12)
    function s:SetChecked(on)
        self.on = on and true or false
        self.knob:ClearAllPoints()
        if self.on then
            self.knob:SetPoint("RIGHT", -2, 0)
            self.knob:SetVertexColor(1, 1, 1, 1)
            S.Fill(self.track, S.FILL)
            S.SetBorder(self.track, S.FILL_EDGE)
        else
            self.knob:SetPoint("LEFT", 2, 0)
            self.knob:SetVertexColor(S.OFF_KNOB[1], S.OFF_KNOB[2], S.OFF_KNOB[3], 1)
            S.Fill(self.track, S.OFF)
            S.SetBorder(self.track, S.CLEAR)
        end
    end
    function s:GetChecked() return self.on end
    S.FollowEnabled(s, function(self, on) self:SetAlpha(on and 1 or 0.4) end)
    s:SetChecked(false)
    return s
end

-- A list of values to pick one from, under (or over) the control that opened it. items:
-- { text, icon, on, pick }; a second click on the same owner closes it. One menu for every cell.
function S.PickMenu(owner, items, width)
    local m = S.pickMenu
    if m and m:IsShown() and m.owner == owner then m:Hide(); return end
    if not m then
        m = CreateFrame("Frame", nil, UIParent)
        m:SetFrameStrata("TOOLTIP")
        S.Box(m, S.SOLID, S.EDGE, S.R_MD)
        m.catch = CreateFrame("Button", nil, UIParent)
        m.catch:SetFrameStrata("TOOLTIP")
        m.catch:SetAllPoints(UIParent)
        m.catch:SetScript("OnClick", function() m:Hide() end)
        m.catch:Hide()
        m:SetScript("OnHide", function(self) self.catch:Hide() end)
        m.rows = {}
        S.pickMenu = m
    end
    m.owner = owner
    if not rawget(owner, "gulliMenuHook") then
        rawset(owner, "gulliMenuHook", true)
        owner:HookScript("OnHide", function(self) if m.owner == self then m:Hide() end end)
    end
    local a, b = owner:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(a) == "number" and type(b) == "number" and b > 0 then S.ApplyScale(m, a / b) end
    m.catch:SetFrameLevel(1)
    m:SetFrameLevel(10)
    local w, withIcon = width or 120, false
    for _, it in ipairs(items) do if it.icon then withIcon = true end end
    for i, it in ipairs(items) do
        local r = m.rows[i]
        if not r then
            r = S.Button(m, w, 26)
            r.kind = "ghost"
            r.dot = r:CreateTexture(nil, "OVERLAY")
            r.dot:SetTexture(S.ROUND)
            r.dot:SetSize(7, 7)
            r.dot:SetPoint("LEFT", 9, 0)
            r.pic = S.IconBox(r, 18)
            r.pic:SetPoint("LEFT", 22, 0)
            r.text:SetJustifyH("LEFT")
            m.rows[i] = r
        end
        r.textPad = withIcon and 46 or 22
        r:SetText(it.text)
        r.pic:SetShown(it.icon ~= nil)
        if it.icon then r.pic:SetIcon(it.icon) end
        w = math.max(w, r.textPad + (tonumber((r.text:GetStringWidth())) or 0) + 14)
        local c = it.on and S.Accent() or S.TEXT
        r.text:SetTextColor(c[1], c[2], c[3], 1)
        local d = it.on and S.Accent() or S.MUTED
        r.dot:SetVertexColor(d[1], d[2], d[3], it.on and 1 or 0.35)
        r:SetScript("OnClick", function()
            m:Hide()
            it.pick()
        end)
        r:Show()
    end
    for i = 1, #items do
        local r = m.rows[i]
        r:SetWidth(w - 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 26)
        paint(r)
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    local h = #items * 26 + 6
    m:SetSize(w, h)
    m:ClearAllPoints()
    -- under the owner, or over it when the screen ends there
    local bottom = owner.GetBottom and tonumber((owner:GetBottom()))
    if bottom and bottom < h + 8 then m:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 3)
    else m:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -3) end
    m.catch:Show()
    m:Show()
    return m
end

-- One setting as a cell. o: label, tip (what it does, for the tooltip), icon (a path, or a
-- function of the value that gives one or nil), when() (false dims it: it depends on another
-- setting), onChange(), and one kind of control:
--   get(), set(v)                      a small switch (extra: a small control at its left);
--   values, text(v), get(), set(v)     a drop-down value (valueIcon(v) gives its menu icons);
--   control (a frame)                  any other control (a key button, a stepper).
-- cell.need is the width its texts need; cell:Refresh() shows the value again.
function S.SettingCell(parent, o)
    local c = CreateFrame("Button", nil, parent)
    c:SetHeight(S.CELL_H)
    S.Box(c, S.CLEAR, S.CLEAR, S.R_MD)
    c.opt = o
    local left = 4
    if o.icon then
        c.icon = S.IconBox(c, 18)
        c.icon:SetPoint("LEFT", 4, 0)
        left = 28
    end
    c.text = S.Text(c, 12)
    c.text:SetJustifyH("LEFT")
    c.text:SetWordWrap(false)
    c.text:SetPoint("LEFT", left, 0)
    c.text:SetText(o.label)
    local controlW
    if o.control then
        c.control = o.control
        o.control:SetParent(c)
        o.control:ClearAllPoints()
        o.control:SetPoint("RIGHT", -2, 0)
        controlW = (tonumber((o.control:GetWidth())) or 0) + 2
        c.text:SetPoint("RIGHT", o.control, "LEFT", -6, 0)
    elseif o.values then
        c.arrow = CreateFrame("Frame", nil, c)
        c.arrow:SetSize(9, 5)
        c.arrow:SetPoint("RIGHT", -7, -1)
        local m = S.MUTED
        for i, w in ipairs({ 9, 7, 5, 3, 1 }) do
            local t = c.arrow:CreateTexture(nil, "OVERLAY")
            t:SetTexture("Interface\\Buttons\\WHITE8x8")
            t:SetVertexColor(m[1], m[2], m[3], 1)
            t:SetSize(w, 1)
            t:SetPoint("TOP", 0, 1 - i)
        end
        c.value = S.Text(c, 12, S.Accent())
        c.value:SetJustifyH("RIGHT")
        c.value:SetWordWrap(false)
        c.value:SetPoint("RIGHT", c.arrow, "LEFT", -5, 0)
        local widest = 0
        for _, v in ipairs(o.values) do
            c.value:SetText(o.text(v))
            widest = math.max(widest, tonumber((c.value:GetStringWidth())) or 0)
        end
        controlW = widest + 5 + 9 + 7
        c.text:SetPoint("RIGHT", c.value, "LEFT", -6, 0)
    else
        c.switch = S.MiniSwitch(c)
        c.switch:SetPoint("RIGHT", 3, 0)
        controlW = 37
        if o.extra then
            -- a small control that belongs to the switch (a limit), at its left
            o.extra:SetParent(c)
            o.extra:ClearAllPoints()
            o.extra:SetPoint("RIGHT", c.switch, "LEFT", -2, 0)
            controlW = controlW + (tonumber((o.extra:GetWidth())) or 0) + 4
            c.text:SetPoint("RIGHT", o.extra, "LEFT", -4, 0)
        else
            c.text:SetPoint("RIGHT", c.switch, "LEFT", -2, 0)
        end
    end
    c.need = left + (tonumber((c.text:GetStringWidth())) or 0) + 8 + controlW

    -- the parts this kind of cell has (plain locals: a fake frame answers any field)
    local sw, val, ctl, pic = rawget(c, "switch"), rawget(c, "value"), rawget(c, "control"), rawget(c, "icon")
    function c:Refresh()
        local on = not o.when or o.when() and true or false
        self.off = not on
        self:SetEnabled(on)
        if sw then sw:SetEnabled(on) end
        if ctl and ctl.SetEnabled then ctl:SetEnabled(on) end
        self:SetAlpha(on and 1 or 0.4)
        local v = o.get and o.get()
        if sw then sw:SetChecked(v == true) end
        if val then val:SetText(o.text(v)) end
        if ctl and ctl.Refresh then ctl:Refresh() end
        if pic then
            local path = o.icon
            if type(path) == "function" then path = path(v) end
            pic:SetShown(path ~= nil)
            if path then pic:SetIcon(path) end
        end
    end
    local function changed()
        c:Refresh()
        if o.onChange then o.onChange() end
    end
    local function click()
        if rawget(c, "off") then return end
        if sw then
            o.set(not (o.get() == true))
            changed()
        elseif val then
            if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
            local cur, items = o.get(), {}
            for i, v in ipairs(o.values) do
                items[i] = { text = o.text(v), icon = o.valueIcon and o.valueIcon(v) or nil, on = v == cur,
                             pick = function() o.set(v); changed() end }
            end
            S.PickMenu(c, items, math.min(c:GetWidth(), 220))
        end
    end
    local function enter()
        S.Fill(c, S.HOVER)
        if not (GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(c, "ANCHOR_TOP")
        GameTooltip:AddLine(o.label, 1, 1, 1, true)
        if val then
            local a = S.Accent()
            GameTooltip:AddLine(o.text(o.get()), a[1], a[2], a[3], true)
        end
        if o.tip and o.tip ~= "" then GameTooltip:AddLine(o.tip, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end
    local function leave()
        S.Fill(c, S.CLEAR)
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    end
    c:SetScript("OnClick", click)
    c:SetScript("OnEnter", enter)
    c:SetScript("OnLeave", leave)
    if sw then
        sw:SetScript("OnClick", click)
        sw:SetScript("OnEnter", enter)
        sw:SetScript("OnLeave", leave)
    end
    c:SetScript("OnShow", function(self) self:Refresh() end)
    c:Refresh()
    return c
end

-- Settings cells in columns (2 by default) across `width`. A cell whose texts do not fit a
-- column takes a whole row, so no language cuts a name. An entry { head = text } starts a
-- section with that label. Returns the grid and its height;
-- grid.cells has the cells in order and grid:Refresh() shows every value again.
function S.SettingGrid(parent, width, opts, cols)
    cols = cols or 2
    local g = CreateFrame("Frame", nil, parent)
    g.cells = {}
    local gap = S.GAP
    local cw = math.floor((width - (cols - 1) * gap) / cols)
    local row, col = 0, 0
    local held = {} -- whole-row cells that wait for the row before them to fill up
    local place
    local function flush()
        for _, c in ipairs(held) do place(c, true) end
        held = {}
    end
    local y, heads = 0, 0 -- the room the section heads took
    place = function(c, wide)
        c:SetPoint("TOPLEFT", col * (cw + gap), -(y + row * S.CELL_H))
        c:SetWidth(wide and width or cw)
        if wide then row = row + 1
        else
            col = col + 1
            if col == cols then row, col = row + 1, 0 end
        end
    end
    local function endRow()
        if col > 0 then row, col = row + 1, 0 end
        flush()
    end
    for _, o in ipairs(opts) do
        if o.head then
            -- a section: a dim gold label, a hairline over every one but the first
            endRow()
            local top = y + row * S.CELL_H
            if heads > 0 then
                local line = S.Divider(g, S.LINE)
                line:SetPoint("TOPLEFT", 0, -(top + 6))
                line:SetPoint("TOPRIGHT", g, "TOPLEFT", width, -(top + 6))
                y = y + 12
            end
            local t = S.Text(g, 12, S.GOLD_DIM, nil, "bold")
            t:SetPoint("TOPLEFT", 4, -(y + row * S.CELL_H + 4))
            t:SetWordWrap(false)
            t:SetText(S.Upper(o.head))
            y, heads = y + S.HEAD_H, heads + 1
        else
            local c = S.SettingCell(g, o)
            c.wide = (o.wide or c.need > cw) and true or false
            g.cells[#g.cells + 1] = c
            -- a whole-row cell never leaves a hole: the next short cell fills the row first
            if c.wide and col > 0 then held[#held + 1] = c
            else
                place(c, c.wide)
                if col == 0 then flush() end
            end
        end
    end
    endRow()
    g.height = y + row * S.CELL_H
    g:SetSize(width, math.max(1, g.height))
    function g:Refresh() for _, c in ipairs(self.cells) do c:Refresh() end end
    return g, g.height
end

-- A card of compact settings from the rows an S.SettingsCard took, section by section.
-- sections: { { title, rows, hint }, ... }; a row is { label, desc, get, set, icon =, control =,
-- extra =, values =, text =, short =, when =, wide = }: `short` is the name the cell shows (the label then leads its
-- tooltip), `desc` the tooltip's text. Returns the card, its height and the grid.
function S.CompactCard(parent, width, sections, cols)
    local opts = {}
    for _, sec in ipairs(sections) do
        if sec[1] then opts[#opts + 1] = { head = sec[1] } end
        for _, r in ipairs(sec[2]) do
            local short = r.short
            if short == "" or short == r[1] then short = nil end
            local tip = r[2]
            if short then tip = tip and tip ~= "" and (r[1] .. "\n" .. tip) or r[1] end
            local hint = sec[3]
            if hint and hint ~= "" then tip = tip and (tip .. "\n" .. hint) or hint end
            opts[#opts + 1] = { label = short or r[1], tip = tip, icon = r.icon, when = r.when, wide = r.wide,
                                extra = r.extra,
                                control = r.control, get = not r.control and r[3] or nil,
                                set = not r.control and r[4] or nil, values = r.values, text = r.text,
                                valueIcon = r.valueIcon, onChange = r.onChange }
            if r.values then opts[#opts].get, opts[#opts].set, opts[#opts].control = r[3], r[4], nil end
        end
    end
    local card = S.Card(parent)
    local grid, h = S.SettingGrid(card.body, width - 2 * S.INSET, opts, cols)
    grid:SetPoint("TOPLEFT")
    card.grid = grid
    return card, card:Fit(h), grid
end

-- Showing state ------------------------------------------------------------------------------

-- A message in the middle of an empty area: a title and a grey line under it.
-- A one-line notice across the top of a body: a tinted rounded bar in a state colour (S.WARN
-- by default) with an icon, the text and a small close button. b:Set(text); b.onClose runs
-- after the bar hides itself.
S.BANNER_H = 40
function S.Banner(parent, icon, color)
    color = color or S.WARN
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(S.BANNER_H)
    S.Box(b, { color[1] * 0.22, color[2] * 0.22, color[3] * 0.22, 1 }, { color[1] * 0.6, color[2] * 0.6, color[3] * 0.6, 1 }, S.R_LG)
    b.icon = S.IconBox(b, 24, icon)
    b.icon:SetPoint("LEFT", S.INSET, 0)
    b.close = S.Close(b, function() b:Hide(); if b.onClose then b.onClose() end end)
    b.close:SetPoint("RIGHT", -6, 0)
    b.text = S.Text(b, 12, color)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", b.close, "LEFT", -6, 0)
    b.text:SetJustifyH("LEFT")
    function b:Set(text) self.text:SetText(text or "") end
    b:Hide()
    return b
end

function S.Empty(parent)
    local e = CreateFrame("Frame", nil, parent)
    e:SetAllPoints()
    e.title = S.Text(e, 13, S.MUTED)
    e.title:SetPoint("BOTTOMLEFT", e, "LEFT", 24, 4)
    e.title:SetPoint("BOTTOMRIGHT", e, "RIGHT", -24, 4)
    e.title:SetJustifyH("CENTER")
    e.sub = S.Note(e, 12)
    e.sub:SetTextColor(S.FAINT[1], S.FAINT[2], S.FAINT[3], 1)
    e.sub:SetPoint("TOPLEFT", e, "LEFT", 24, -4)
    e.sub:SetPoint("TOPRIGHT", e, "RIGHT", -24, -4)
    e.sub:SetJustifyH("CENTER")
    function e:Set(title, sub)
        self.title:SetText(title or "")
        self.sub:SetText(sub or "")
    end
    return e
end

-- Money in the coin colours, so gold, silver and copper read at a glance. From 1 gold up the
-- copper is left out (owner's decision of 2026-11-21); `short` is kept for the callers.
function S.MoneyText(copper, short)
    copper = tonumber(copper) or 0
    if copper ~= copper or copper == math.huge or copper == -math.huge then return "?" end
    copper = math.floor(copper + 0.5)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = S.Hex(S.GOLD) .. g .. "g|r" end
    if s > 0 then parts[#parts + 1] = S.Hex(S.SILVER) .. s .. "s|r" end
    if (c > 0 and g == 0) or #parts == 0 then parts[#parts + 1] = S.Hex(S.COPPER) .. c .. "c|r" end
    return sign .. table.concat(parts, " ")
end

-- Money with the game's coin pictures after plain numbers, for text on a coloured fill (a Primary
-- button): the coin colours of S.MoneyText would melt into it, the numbers keep the text's colour.
local COIN = "Interface\\MoneyFrame\\UI-%sIcon"
function S.MoneyIcons(copper, short)
    copper = tonumber(copper) or 0
    if copper ~= copper or copper == math.huge or copper == -math.huge then return "?" end
    copper = math.floor(copper + 0.5)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local function coin(n, kind) return n .. "|T" .. COIN:format(kind) .. ":0:0:2:0|t" end
    local parts = {}
    if g > 0 then parts[#parts + 1] = coin(g, "Gold") end
    if s > 0 then parts[#parts + 1] = coin(s, "Silver") end
    if (c > 0 and g == 0) or #parts == 0 then parts[#parts + 1] = coin(c, "Copper") end
    return sign .. table.concat(parts, " ")
end

-- A tile with a game icon, a small label, one value and a line under it, and an optional bar:
-- tile:Set(value, color, sub[, fraction, barColor]). For a card's key facts side by side.
function S.InfoTile(parent, label, icon)
    local t = CreateFrame("Frame", nil, parent)
    S.Box(t, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(t, S.R_LG)
    -- The icon and the label share the top line, so the value and the sub line get the
    -- tile's whole width: a narrow tile still fits "33g 49s" and a long place name.
    t.icon = S.IconBox(t, 22, icon)
    t.icon:SetPoint("TOPLEFT", 8, -8)
    t.label = S.Text(t, 12, S.MUTED)
    t.label:SetPoint("LEFT", t.icon, "RIGHT", 7, 0)
    t.label:SetPoint("RIGHT", -8, 0)
    t.label:SetWordWrap(false)
    t.label:SetText(S.Upper(label) or "")
    t.value = S.Text(t, 15)
    t.value:SetPoint("TOPLEFT", t.icon, "BOTTOMLEFT", 0, -5)
    t.value:SetPoint("RIGHT", -8, 0)
    t.value:SetWordWrap(false)
    t.bar = S.Progress(t, 5)
    t.bar:SetPoint("TOPLEFT", t.value, "BOTTOMLEFT", 0, -4)
    t.bar:SetPoint("RIGHT", -8, 0)
    t.sub = S.Text(t, 12, S.MUTED)
    t.sub:SetPoint("TOPLEFT", t.value, "BOTTOMLEFT", 0, -4)
    t.sub:SetPoint("RIGHT", -8, 0)
    t.sub:SetWordWrap(false)
    function t:Set(value, color, sub, fraction, barColor)
        self.value:SetText(value or "")
        local c = color or S.TEXT
        self.value:SetTextColor(c[1], c[2], c[3], 1)
        self.sub:SetText(sub or "")
        self.sub:ClearAllPoints()
        if fraction then
            self.bar:Show()
            self.bar:Set(fraction, barColor)
            self.sub:SetPoint("TOPLEFT", self.bar, "BOTTOMLEFT", 0, -3)
        else
            self.bar:Hide()
            self.sub:SetPoint("TOPLEFT", self.value, "BOTTOMLEFT", 0, -4)
        end
        self.sub:SetPoint("RIGHT", -8, 0)
    end
    return t
end

-- A tile with one big number and its name under it, for counters.
S.STAT_SIZE, S.STAT_MIN = 20, 11
function S.Stat(parent, label, icon)
    local t = CreateFrame("Frame", nil, parent)
    S.Box(t, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(t, S.R_LG)
    local right = -S.INSET
    if icon then
        t.icon = S.IconBox(t, 30, icon)
        t.icon:SetPoint("RIGHT", -S.INSET, 0)
        right = -S.INSET - 38
    end
    t.value = S.Text(t, S.STAT_SIZE)
    t.value:SetPoint("TOPLEFT", S.INSET, -12)
    t.value:SetPoint("TOPRIGHT", right, -12)
    t.value:SetWordWrap(false)
    t.label = S.Text(t, 12, S.MUTED)
    t.label:SetPoint("TOPLEFT", t.value, "BOTTOMLEFT", 0, -6)
    t.label:SetPoint("TOPRIGHT", t.value, "BOTTOMRIGHT", 0, -6)
    t.label:SetWordWrap(false)
    t.label:SetText(label or "")
    -- A long value (money such as "2g 56s 76c") shrinks to fit the tile instead of ending in "...".
    function t:Fit()
        local v = self.value
        S.SetFont(v, S.STAT_SIZE)
        local avail = (tonumber(self:GetWidth()) or 0) - S.INSET + right
        if avail <= 0 then return end
        local w = tonumber((v.GetUnboundedStringWidth and v:GetUnboundedStringWidth()) or v:GetStringWidth()) or 0
        if w > avail then S.SetFont(v, math.max(S.STAT_MIN, math.floor(S.STAT_SIZE * avail / w))) end
    end
    function t:Set(value, color, label2)
        self.value:SetText(value)
        self:Fit()
        local c = color or S.TEXT
        self.value:SetTextColor(c[1], c[2], c[3], 1)
        if label2 then self.label:SetText(label2) end
    end
    return t
end

-- Tiles side by side, all the same width: holder:Layout(width) places them. holder.tiles.
-- icons (optional) gives each tile a game icon.
function S.StatRow(parent, labels, height, icons)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(height or 62)
    holder.tiles = {}
    for i, label in ipairs(labels) do holder.tiles[i] = S.Stat(holder, label, icons and icons[i]) end
    function holder:Layout(width)
        local n = #self.tiles
        local w = math.floor((width - (n - 1) * 8) / n)
        for i, t in ipairs(self.tiles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * (w + 8), 0)
            t:SetSize(w, self:GetHeight())
            t:Fit()
        end
    end
    return holder
end

-- A place to drop an item from the bags (or click with one on the cursor). onDrop() reads the
-- cursor itself.
function S.DropZone(parent, text, onDrop, height)
    local d = CreateFrame("Button", nil, parent)
    d:SetHeight(height or 40)
    S.Box(d, S.INPUT, S.EDGE, S.R_LG)
    d.text = S.Text(d, 12, S.MUTED)
    d.text:SetPoint("LEFT", 10, 0)
    d.text:SetPoint("RIGHT", -10, 0)
    d.text:SetJustifyH("CENTER")
    d.text:SetText("+  " .. (text or ""))
    d:SetScript("OnReceiveDrag", onDrop)
    d:SetScript("OnClick", onDrop)
    d:SetScript("OnEnter", function(self)
        S.SetBorder(self, S.Accent())
        self.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
    end)
    d:SetScript("OnLeave", function(self)
        S.SetBorder(self, S.EDGE)
        self.text:SetTextColor(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
    end)
    return d
end

-- A thin rounded bar that fills from the left: bar:Set(fraction[, color]).
function S.Progress(parent, height)
    height = height or 6
    local p = CreateFrame("Frame", nil, parent)
    p:SetHeight(height)
    S.Box(p, S.INPUT, S.EDGE, math.floor(height / 2))
    local r = math.floor((height - 2) / 2)
    p.fill = CreateFrame("Frame", nil, p)
    p.fill:SetPoint("TOPLEFT", 1, -1)
    p.fill:SetPoint("BOTTOMLEFT", 1, 1)
    local a = S.Accent()
    S.Box(p.fill, a, a, r)
    function p.fill:SetVertexColor(cr, cg, cb, ca)
        local c = { cr, cg, cb, ca or 1 }
        S.Fill(self, c)
        S.SetBorder(self, c)
    end
    function p:Set(f, c)
        f = math.max(0, math.min(1, f or 0))
        local w = (tonumber(self:GetWidth()) or 0) - 2
        local to = math.max(2 * math.max(r, 1), w * f)
        local from = rawget(self, "shownWidth")
        self.shownWidth = to
        self.fill:SetShown(f > 0)
        -- The bar grows to its new length (400 ms) when it is in view; else it is set at once.
        if from and self:IsVisible() then
            S.Tween(self, "fill", from, to, 0.4, function(v) self.fill:SetWidth(v) end)
        else
            self.fill:SetWidth(to)
        end
        if c then self.fill:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
    end
    return p
end

-- A small coloured label, like "On" or "3 new".
function S.Badge(parent, text, color)
    local b = CreateFrame("Frame", nil, parent)
    S.Box(b, S.CLEAR, S.CLEAR, 9)
    b.text = S.Text(b, 12)
    b.text:SetPoint("CENTER")
    function b:Set(s, c)
        c = c or S.MUTED
        self.text:SetText(s or "")
        self.text:SetTextColor(c[1], c[2], c[3], 1)
        S.Fill(self, { c[1], c[2], c[3], 0.14 })
        S.SetBorder(self, { c[1], c[2], c[3], 0.35 })
        self:SetSize(math.floor(strw(self.text) + 12), 18)
        self:SetShown(s ~= nil and s ~= "")
    end
    b:Set(text, color)
    return b
end

-- Clips texture t to a circle (or to the shape of `file`), where the client has masks.
function S.RoundMask(owner, t, file)
    if not owner.CreateMaskTexture then return end
    local m = owner:CreateMaskTexture()
    if not m then return end
    m:SetTexture(file or S.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(t)
    t:AddMaskTexture(m)
    return m
end

-- A disc of one colour; size is the diameter.
function S.Circle(parent, size, color, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(S.ROUND)
    t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    t:SetSize(size, size)
    return t
end

-- A round game icon with a ring around it (r.ring, r.fill, r.tex); r:SetIcon(path).
function S.RoundIcon(parent, size, path)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)
    b.ring = S.Circle(b, size, S.EDGE, "BACKGROUND", 1)
    b.ring:SetPoint("CENTER")
    b.fill = S.Circle(b, size - 4, S.SURFACE, "BACKGROUND", 2)
    b.fill:SetPoint("CENTER")
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetSize(size - 12, size - 12)
    b.tex:SetPoint("CENTER")
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(b, b.tex)
    function b:SetIcon(p) self.tex:SetTexture(p or "Interface\\Icons\\INV_Misc_QuestionMark") end
    function b:SetRing(c) self.ring:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
    b:SetIcon(path)
    return b
end

-- A game icon (an item or a spell, "Interface\\Icons\\...") cut round, in a thin blue ring
-- with a soft blue glow. box.tex is the texture; S.SetBorder(box, c) colours the ring and
-- box:SetGlow(c) the glow.
function S.IconBox(parent, size, path)
    size = size or 26
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)
    local g = S.GLOW
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.glow:SetTexture(S.GLOW_TEX)
    b.glow:SetSize(size + math.max(8, math.floor(size * 0.4)), size + math.max(8, math.floor(size * 0.4)))
    b.glow:SetPoint("CENTER")
    b.glow:SetVertexColor(g[1], g[2], g[3], 0)
    b.ring = S.Circle(b, size, { g[1], g[2], g[3], 1 }, "BACKGROUND", -7)
    b.ring:SetPoint("CENTER")
    b.bg = S.Circle(b, size - 2, S.INPUT, "BACKGROUND", -6)
    b.bg:SetPoint("CENTER")
    b.edges, b.fills = { b.ring }, { b.bg }
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetSize(size - 2, size - 2)
    b.tex:SetPoint("CENTER")
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(b, b.tex)
    -- Gulli Hearth has no glow; a state colour (c) shows on the ring instead.
    function b:SetGlow(c)
        if not c and self.rim then return S.PaintRim(self.ring) end
        c = c or S.GLOW
        self.ring:SetVertexColor(c[1], c[2], c[3], 1)
    end
    -- A Gulli module's own icon sits in the gold rim, like the minimap buttons.
    function b:SetRim(on)
        on = on and true or false
        if self.rim == on then return end
        self.rim = on
        local inset = on and 4 or 2
        self.bg:SetSize(size - (on and 3 or 2), size - (on and 3 or 2))
        self.tex:SetSize(size - inset, size - inset)
        if on then S.PaintRim(self.ring) else self.ring:SetVertexColor(g[1], g[2], g[3], 1) end
    end
    function b:SetIcon(p)
        self.tex:SetTexture(p or "Interface\\Icons\\INV_Misc_QuestionMark")
        self:SetRim(S.IsModuleIcon(p))
    end
    b:SetIcon(path)
    return b
end

-- The gold rim of a module icon: light on top, dark below, like the game's minimap buttons.
S.RIM_HI = { 1, 0.886, 0.541, 1 }
S.RIM_LO = { 0.478, 0.373, 0.102, 1 }
function S.IsModuleIcon(p)
    return type(p) == "string" and p:find("Gulli%-[%w]+\\icon$") ~= nil
end
function S.PaintRim(t)
    local hi, lo = S.RIM_HI, S.RIM_LO
    t:SetVertexColor(1, 1, 1, 1)
    if t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL",
            CreateColor(lo[1], lo[2], lo[3], 1), CreateColor(hi[1], hi[2], hi[3], 1)) then
        return
    end
    t:SetVertexColor(S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3], 1)
end

-- An item in a game icon frame, with a stack count in the corner and the border in the
-- item's quality colour: icon:Set(texture, count, quality).
S.QUALITY = { [2] = { 0.12, 1, 0, 1 }, [3] = { 0, 0.44, 0.87, 1 }, [4] = { 0.64, 0.21, 0.93, 1 } }
-- The game's item quality colour (0 grey .. 5 orange) as a "|cff..." prefix.
local QUALITY_HEX = { [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd",
                      [4] = "|cffa335ee", [5] = "|cffff8000" }
function S.QualityHex(q)
    local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
    if c and c.hex then return c.hex end
    return QUALITY_HEX[q or 1] or QUALITY_HEX[1]
end

-- The quest log colour of a level against the player's: grey, green, yellow, orange, red.
-- The game's own rule when it has it, else the same steps by hand.
function S.LevelColor(level, mine)
    if not level then return S.MUTED end
    local me = ns.Game.Plain(UnitLevel and UnitLevel("player")) or 60
    local d = level - (mine or me)
    -- The client's own colour turns gray too early on WoW Forever, so green and gray are ours.
    if GetQuestDifficultyColor and not mine and d >= -2 then
        local c = GetQuestDifficultyColor(level)
        if c and c.r then return { c.r, c.g, c.b, 1 } end
    end
    mine = mine or me
    if d >= 5 then return { 1, 0.1, 0.1, 1 } end
    if d >= 3 then return { 1, 0.5, 0.25, 1 } end
    if d >= -2 then return { 1, 1, 0, 1 } end
    if level > ns.Game.GrayLevel(mine) then return { 0.25, 0.75, 0.25, 1 } end
    return { 0.5, 0.5, 0.5, 1 }
end

function S.ItemIcon(parent, size)
    local b = S.IconBox(parent, size)
    b.count = S.Text(b, math.max(8, math.floor((size or 26) * 0.45)), S.TEXT, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", 0, 1)
    function b:Set(texture, n, quality)
        self:SetIcon(texture)
        self.count:SetText((n and n > 1) and (n > 999 and (math.floor(n / 100) / 10 .. "k") or tostring(n)) or "")
        local q = S.QUALITY[quality or 1]
        S.SetBorder(self, q or { S.GLOW[1], S.GLOW[2], S.GLOW[3], 0.9 })
        self:SetGlow(q)
        self:Show()
    end
    return b
end

-- A number with - and + buttons: get() reads it, set(value) writes it; fmt(value) shows it.
-- stepper.minus, stepper.plus and stepper.value; stepper:Refresh() redraws the number, and
-- stepper:SetLocked(true) greys it out. - and + grey out at the ends of min..max.
-- `limit` adds the round "no limit" button left of - (owner's decision of 2026-11-25: no limit is
-- never a step past the top): { off = fn, setOff = fn, word, tip, back, default, menu }. off()
-- says whether the setting has no limit now, setOff() makes it so; word shows instead of the
-- number, tip and back are the button's tooltips. A click on the button, or - while there is no
-- limit, brings back the number shown before (else `default`). menu() instead makes the button
-- open a short list of { text, on, pick } (a setting with more special values, such as auto).
S.LIMIT_W = 32
function S.Stepper(parent, get, set, step, min, max, fmt, width, limit)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 110, 28)
    local left = f
    if limit then
        f.inf = S.Button(f, 28, 28)
        f.inf:SetPoint("LEFT")
        f.inf.mark = f.inf:CreateTexture(nil, "OVERLAY")
        f.inf.mark:SetTexture(MEDIA .. "Infinity")
        f.inf.mark:SetSize(18, 9)
        f.inf.mark:SetPoint("CENTER")
        left = f.inf
    end
    f.minus = S.Button(f, 28, 28)
    if limit then f.minus:SetPoint("LEFT", left, "RIGHT", S.LIMIT_W - 28, 0) else f.minus:SetPoint("LEFT") end
    f.minus:SetText("-")
    f.plus = S.Button(f, 28, 28)
    f.plus:SetPoint("RIGHT")
    f.plus:SetText("+")
    f.value = S.Text(f, 12)
    f.value:SetPoint("LEFT", f.minus, "RIGHT", 2, 0)
    f.value:SetPoint("RIGHT", f.plus, "LEFT", -2, 0)
    f.value:SetJustifyH("CENTER")
    f.value:SetWordWrap(false)
    local function off() return limit and limit.off() and true or false end
    function f:Refresh()
        local none = off()
        self.value:SetText(none and limit.word or (fmt or tostring)(get()))
        local c = none and S.Accent() or S.TEXT
        self.value:SetTextColor(c[1], c[2], c[3], 1)
        if limit then
            -- filled while there is no limit, as a chosen row; the word says it too
            self.inf.kind = none and "primary" or "normal"
            paint(self.inf)
            local m = none and S.TEXT or S.MUTED
            self.inf.mark:SetVertexColor(m[1], m[2], m[3], 1)
            self.inf:SetEnabled(not rawget(self, "locked"))
        end
        if rawget(self, "locked") then
            self.minus:SetEnabled(false); self.plus:SetEnabled(false)
        else
            local v = not none and get()
            self.minus:SetEnabled(none or not v or v > min)
            self.plus:SetEnabled(not none and (not v or v < max))
        end
    end
    function f:SetLocked(on)
        self.locked = on and true or false
        self:Refresh()
    end
    -- back from no limit: the number shown before, else the default
    local function back()
        set(math.max(min, math.min(max, rawget(f, "last") or limit.default or min)))
    end
    local function moved()
        f:Refresh()
        S.MotionIn(f.value, -5, S.BASE)
        if limit and rawget(f.inf, "hover") and f.inf:GetScript("OnEnter") then f.inf:GetScript("OnEnter")(f.inf) end
    end
    -- Shift on - or + takes ten steps at once.
    local function stride()
        return step * ((IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1)
    end
    -- The new number drops in from a few pixels above.
    f.minus:SetScript("OnClick", function()
        if off() then back() else set(math.max(min, get() - stride())) end
        moved()
    end)
    f.plus:SetScript("OnClick", function()
        if off() then return end
        set(math.min(max, get() + stride()))
        moved()
    end)
    -- The number can be typed: a click on it opens a box with the number, Enter or a click
    -- elsewhere keeps what was typed (within min and max), Escape keeps the old one. tip names it.
    function f:AllowTyping(tip)
        if rawget(self, "edit") then return end
        local e = S.Edit(self, 40, 24)
        e:SetPoint("LEFT", self.minus, "RIGHT", 2, 0)
        e:SetPoint("RIGHT", self.plus, "LEFT", -2, 0)
        if e.SetNumeric then e:SetNumeric(true) end
        if e.SetMaxLetters then e:SetMaxLetters(#tostring(math.floor(max))) end
        e:Hide()
        self.edit = e
        local hit = CreateFrame("Button", nil, self)
        hit:SetPoint("LEFT", self.minus, "RIGHT", 2, 0)
        hit:SetPoint("RIGHT", self.plus, "LEFT", -2, 0)
        hit:SetHeight(28)
        self.typeHit = hit
        local function keep(text)
            local n = tonumber(text)
            if n then set(math.max(min, math.min(max, math.floor(n)))) end
        end
        hit:SetScript("OnClick", function()
            if off() or rawget(f, "locked") then return end
            rawset(e, "cancel", nil)
            e:SetText(tostring(get()))
            f.value:Hide()
            e:Show()
            e:SetFocus()
            if e.HighlightText then e:HighlightText() end
        end)
        hit:SetScript("OnEnter", function(b)
            if off() or rawget(f, "locked") then return end
            local a = S.Accent()
            f.value:SetTextColor(a[1], a[2], a[3], 1)
            if tip and GameTooltip and GameTooltip.SetOwner then
                GameTooltip:SetOwner(b, "ANCHOR_TOP")
                GameTooltip:SetText(tip)
                GameTooltip:Show()
            end
        end)
        hit:SetScript("OnLeave", function()
            f:Refresh()
            if GameTooltip then GameTooltip:Hide() end
        end)
        e:SetScript("OnEnterPressed", function(b) b:ClearFocus() end)
        e:SetScript("OnEscapePressed", function(b) rawset(b, "cancel", true); b:ClearFocus() end)
        e:SetScript("OnEditFocusLost", function(b)
            S.SetBorder(b, S.EDGE)
            if not rawget(b, "cancel") then keep(b:GetText()) end
            rawset(b, "cancel", nil)
            b:Hide()
            f.value:Show()
            f:Refresh()
        end)
    end
    if limit then
        f.inf:SetScript("OnClick", function(self)
            if limit.menu then
                S.LimitMenu(f, limit.menu())
                return
            end
            if off() then back() else f.last = get(); limit.setOff() end
            moved()
        end)
        f.inf:HookScript("OnEnter", function(self)
            if GameTooltip and GameTooltip.SetOwner then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(off() and limit.back or limit.tip)
                GameTooltip:Show()
            end
        end)
        f.inf:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f:HookScript("OnHide", function() if S.limitMenu and S.limitMenu.owner == f then S.limitMenu:Hide() end end)
        -- the number is remembered when a menu entry takes the limit away too
        f.remember = function() if not off() then f.last = get() end end
    end
    f:Refresh()
    return f
end

-- The short list a "no limit" button opens: rows of { text, on, pick }, the chosen one marked
-- with a dot and a word in the accent colour. It lies over the window (a frame of UIParent in
-- the TOOLTIP strata, with the stepper's scale), and a click anywhere else closes it.
function S.LimitMenu(stepper, items)
    local m = S.limitMenu
    if m and m:IsShown() and m.owner == stepper then m:Hide(); return end
    if not m then
        m = CreateFrame("Frame", nil, UIParent)
        m:SetFrameStrata("TOOLTIP")
        S.Box(m, S.SOLID, S.EDGE, S.R_MD)
        m.catch = CreateFrame("Button", nil, UIParent)
        m.catch:SetFrameStrata("TOOLTIP")
        m.catch:SetAllPoints(UIParent)
        m.catch:SetScript("OnClick", function() m:Hide() end)
        m.catch:Hide()
        m:SetScript("OnHide", function(self) self.catch:Hide() end)
        m.rows = {}
        S.limitMenu = m
    end
    m.owner = stepper
    local a, b = stepper:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(a) == "number" and type(b) == "number" and b > 0 then S.ApplyScale(m, a / b) end
    m.catch:SetFrameLevel(1)
    m:SetFrameLevel(10)
    local w = stepper:GetWidth()
    for i, it in ipairs(items) do
        local r = m.rows[i]
        if not r then
            r = S.Button(m, w, 28)
            r.kind = "ghost"
            r.dot = r:CreateTexture(nil, "OVERLAY")
            r.dot:SetTexture(S.ROUND)
            r.dot:SetSize(7, 7)
            r.dot:SetPoint("LEFT", 9, 0)
            r.textPad = 22
            r.text:SetJustifyH("LEFT")
            m.rows[i] = r
        end
        r:SetWidth(w - 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 28)
        r:SetText(it.text)
        local c = it.on and S.Accent() or S.TEXT
        r.text:SetTextColor(c[1], c[2], c[3], 1)
        local d = it.on and S.Accent() or S.MUTED
        r.dot:SetVertexColor(d[1], d[2], d[3], it.on and 1 or 0.35)
        r:SetScript("OnClick", function()
            m:Hide()
            if rawget(stepper, "remember") then stepper.remember() end
            it.pick()
            stepper:Refresh()
        end)
        paint(r)
        r:Show()
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(w, #items * 28 + 6)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", stepper, "BOTTOMLEFT", 0, -3)
    m.catch:Show()
    m:Show()
    return m
end

-- Money split into gold, silver and copper, and back; silver and copper are kept to 0..99.
function S.MoneyParts(copper)
    copper = math.max(0, math.floor((tonumber(copper) or 0) + 0.5))
    return math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
end
function S.MoneyJoin(g, s, c)
    local function n(v, cap)
        v = math.max(0, math.floor(tonumber(v) or 0))
        return cap and math.min(v, cap) or v
    end
    return n(g) * 10000 + n(s, 99) * 100 + n(c, 99)
end

-- An amount of money as three fields, gold, silver and copper, each with - and + and a box to type
-- the number in. get() reads copper, set(copper) writes it, kept within min..max. A - or + moves
-- by one coin of its field (a copper below 0 borrows from the silver). m:Refresh() redraws.
S.MONEY_FIELD_W = 254
function S.MoneyStepper(parent, get, set, min, max)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S.MONEY_FIELD_W, 28)
    min, max = min or 0, max or 99999999
    local function put(v)
        set(math.max(min, math.min(max, math.floor(v))))
        f:Refresh()
    end
    f.fields = {}
    local x = S.MONEY_FIELD_W
    for i, def in ipairs({ { "Copper", 1, 34 }, { "Silver", 100, 34 }, { "Gold", 10000, 52 } }) do
        local kind, unit, w = def[1], def[2], def[3]
        local plus = S.Button(f, 20, 28)
        plus:SetPoint("RIGHT", f, "RIGHT", x - S.MONEY_FIELD_W, 0)
        plus:SetText("+")
        local box = S.Edit(f, w, 28)
        box:SetPoint("RIGHT", plus, "LEFT", -1, 0)
        S.SetFont(box, 12)
        box:SetTextInsets(3, 14, 0, 0)
        box:SetJustifyH("RIGHT")
        if box.SetNumeric then box:SetNumeric(true) end
        if box.SetMaxLetters then box:SetMaxLetters(unit == 10000 and 5 or 2) end
        local coin = box:CreateTexture(nil, "OVERLAY")
        coin:SetSize(11, 11)
        coin:SetPoint("RIGHT", -3, 0)
        coin:SetTexture(COIN:format(kind))
        local minus = S.Button(f, 20, 28)
        minus:SetPoint("RIGHT", box, "LEFT", -1, 0)
        minus:SetText("-")
        local function typed(self)
            local g, s, c = S.MoneyParts(get())
            local v = tonumber(self:GetText()) or 0
            if unit == 10000 then g = v elseif unit == 100 then s = v else c = v end
            put(S.MoneyJoin(g, s, c))
        end
        box:SetScript("OnEnterPressed", function(self) typed(self); self:ClearFocus() end)
        -- Escape keeps the amount as it was, like the box of S.Stepper.
        box:SetScript("OnEditFocusLost", function(self)
            S.SetBorder(self, S.EDGE)
            local cancel = rawget(self, "cancel")
            rawset(self, "cancel", nil)
            if cancel then f:Refresh() else typed(self) end
        end)
        box:SetScript("OnEscapePressed", function(self) rawset(self, "cancel", true); self:ClearFocus() end)
        minus:SetScript("OnClick", function() put(get() - unit) end)
        plus:SetScript("OnClick", function() put(get() + unit) end)
        f.fields[4 - i] = { box = box, minus = minus, plus = plus, unit = unit }
        x = x - (w + 42 + 4)
    end
    function f:Refresh()
        local g, s, c = S.MoneyParts(get())
        for i, v in ipairs({ g, s, c }) do
            local box = self.fields[i].box
            if not (box.HasFocus and box:HasFocus() == true) then box:SetText(tostring(v)) end
        end
    end
    f:Refresh()
    return f
end

-- The module icon, from the addon folder.
function S.Icon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size or 20, size or 20)
    t:SetTexture("Interface\\AddOns\\" .. tostring(addon) .. "\\icon")
    t:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    S.RoundMask(parent, t)
    return t
end

-- Windows ------------------------------------------------------------------------------------

-- A round back button with a < drawn from two lines.
local function backButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 28)
    S.Box(b, S.CLEAR, S.EDGE, 14)
    local lines = {}
    for i, d in ipairs({ { "LEFT", 10, 0, "TOPRIGHT", -11, -8 }, { "LEFT", 10, 0, "BOTTOMRIGHT", -11, 8 } }) do
        local l = b:CreateLine(nil, "ARTWORK")
        l:SetThickness(1.5)
        l:SetColorTexture(S.MUTED[1], S.MUTED[2], S.MUTED[3], 1)
        l:SetStartPoint(d[1], b, d[2], d[3])
        l:SetEndPoint(d[4], b, d[5], d[6])
        lines[i] = l
    end
    local function color(c) for _, l in ipairs(lines) do l:SetColorTexture(c[1], c[2], c[3], 1) end end
    b:SetScript("OnEnter", function(self) S.SetBorder(self, S.Accent()); color(S.TEXT) end)
    b:SetScript("OnLeave", function(self) S.SetBorder(self, S.EDGE); color(S.MUTED) end)
    b:SetScript("OnClick", onClick)
    return b
end
S.Back = backButton

-- Puts a window inside another frame (the hub): no shadow, no dragging, a back button instead
-- of the close button, and opts.right (the hub's own controls) on the right of the header.
-- opts: { back = fn, popOut = fn, onHide = fn, onResize = fn, right = { frames }, width, height }
-- The title and the grey slash command stay clear of the header's controls on the right (a
-- chip, the hub's switches): the command hides when it would run under them, and a title too
-- long for the room is cut. Runs on show, on dock and undock, and when a header control shows,
-- hides or changes its size.
local function fitHeader(f)
    if not (f and f.title and f.bar) then return end
    local edge
    local function take(b)
        if b and b.IsShown and b:IsShown() then
            local l = tonumber((b:GetLeft()))
            if l and (not edge or l < edge) then edge = l end
        end
    end
    take(f.close)
    for _, b in ipairs(rawget(f, "headerItems") or {}) do take(b) end
    if f.docked and f.dockOpts then for _, b in ipairs(f.dockOpts.right or {}) do take(b) end end
    local left = tonumber((f.title:GetLeft()))
    if not (edge and left) then return end
    local room = edge - left - 8
    local tw = f.title:GetStringWidth() or 0
    if rawget(f, "titleCut") then f.title:SetWidth(0); rawset(f, "titleCut", nil) end
    if tw > room and room > 20 then
        f.title:SetWidth(room)
        rawset(f, "titleCut", true)
        tw = room
    end
    local sub = rawget(f, "subPill") or f.sub
    local sw = (sub == f.sub) and (f.sub:GetStringWidth() or 0) or (sub:GetWidth() or 0)
    local fits = (f.sub:GetText() or "") ~= "" and tw + 8 + sw <= room
    f.sub:SetShown(fits)
    if rawget(f, "subPill") then f.subPill:SetShown(fits) end
end
S.FitHeader = fitHeader

-- fitHeader once now and once the next frame, when the game has placed what just moved
local function refitHeader(f)
    fitHeader(f)
    if C_Timer and C_Timer.After then C_Timer.After(0, function() fitHeader(f) end) end
end

-- A header control that shows, hides or grows lets the title and command fit again.
local function watchHeader(f, b)
    if not b or rawget(b, "gulliHeadWatch") or not b.HookScript then return end
    rawset(b, "gulliHeadWatch", true)
    local function again() refitHeader(f) end
    b:HookScript("OnShow", again)
    b:HookScript("OnHide", again)
    b:HookScript("OnSizeChanged", again)
end

local function dock(f, host, opts)
    opts = opts or {}
    f.size = f.size or { f:GetWidth(), f:GetHeight() }
    f.dockOpts = opts
    f.docked = true
    f:StopMovingOrSizing()
    f:SetParent(host)
    -- The hub is scaled already: a page inside it at its own scale would be scaled twice.
    S.ApplyScale(f, 1)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    f:SetWidth(opts.width or f.size[1])
    f:SetHeight(opts.height or f.size[2])
    -- inside the hub a click must not lift the page over the hub's own controls
    if f.SetToplevel then f:SetToplevel(false) end
    f:SetFrameStrata(host:GetFrameStrata())
    f:SetFrameLevel((tonumber(host:GetFrameLevel()) or 0) + 5)
    for _, sh in ipairs(f.shadow or {}) do sh:Hide() end
    -- Inside the hub the page sits on the hub's own glass: no second fill, edge or light.
    S.Fill(f, S.CLEAR)
    S.SetBorder(f, S.CLEAR)
    S.ShowGlass(f, false)
    S.Fill(f.bar, S.CLEAR)
    S.ShowGlass(f.bar, false)
    -- The hub's header has the gold line; a page inside it gets a plain one.
    if rawget(f, "headLine") then f.headLine:SetVertexColor(S.LINE[1], S.LINE[2], S.LINE[3], S.LINE[4]) end
    f.close:Hide()
    if not f.back then
        f.back = backButton(f.bar, function() if f.dockOpts and f.dockOpts.back then f.dockOpts.back(f) end end)
        f.back:SetPoint("LEFT", 10, 0)
    end
    f.back:Show()
    f.iconBox:ClearAllPoints()
    f.iconBox:SetPoint("LEFT", f.back, "RIGHT", 10, 0)
    local last
    for _, b in ipairs(opts.right or {}) do
        b:SetParent(f.bar)
        b:ClearAllPoints()
        if last then b:SetPoint("RIGHT", last, "LEFT", -8, 0) else b:SetPoint("RIGHT", -12, 0) end
        b:Show()
        watchHeader(f, b)
        last = b
    end
    -- Header buttons of the window (help, size...) move left of the hub's controls.
    local first = rawget(f.close, "dockNext")
    if first and last then
        first:ClearAllPoints()
        first:SetPoint("RIGHT", last, "LEFT", -8, 0)
    end
    if not f.dockHooked then
        f.dockHooked = true
        f:HookScript("OnHide", function(self)
            if self.docked and self.dockOpts and self.dockOpts.onHide then self.dockOpts.onHide(self) end
        end)
    end
    f:Show()
    refitHeader(f)
    S.SnapLines()
end

-- Takes a window out of the hub again: back to its own size in the middle of the screen. It
-- stays hidden; the caller shows it when it should stand alone.
local function undock(f)
    if not f.docked then return end
    local opts = f.dockOpts or {}
    f.docked = false
    f.dockOpts = false
    f:Hide()
    for _, b in ipairs(opts.right or {}) do b:Hide() end
    f:SetParent(UIParent)
    f:ClearAllPoints()
    f:SetPoint("CENTER")
    f:SetWidth(f.size[1])
    f:SetHeight(f.size[2])
    f:SetFrameStrata(f.strata or "DIALOG")
    if f.SetToplevel then f:SetToplevel(true) end
    for _, sh in ipairs(f.shadow or {}) do sh:Show() end
    S.Fill(f, S.GLASS)
    S.SetBorder(f, S.GLASS_EDGE)
    S.ShowGlass(f, true)
    S.Fill(f.bar, S.HEAD)
    S.ShowGlass(f.bar, true)
    if rawget(f, "headLine") then
        local c = S.HEAD_LINE
        f.headLine:SetVertexColor(c[1], c[2], c[3], c[4])
    end
    if f.back then f.back:Hide() end
    f.close:Show()
    S.SnapLines()
    f.iconBox:ClearAllPoints()
    f.iconBox:SetPoint("LEFT", 14, 0)
    local first = rawget(f.close, "dockNext")
    if first then
        first:ClearAllPoints()
        first:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
    end
end

-- The size button of a window that stands alone with no hub loaded (a player asked for it;
-- with the hub the size is its -/+ on the Setup page): the size as a number in the header, a
-- click picks 70% to 130% from S.PickMenu, kept as `gulliScale` (S.SetAloneScale).
local SIZE_WORD = {
    deDE = "Fenstergröße", esES = "Tamaño de la ventana", esMX = "Tamaño de la ventana",
    frFR = "Taille de la fenêtre", ptBR = "Tamanho da janela", ptPT = "Tamanho da janela",
    plPL = "Rozmiar okna", ruRU = "Размер окна", zhCN = "窗口大小", zhTW = "視窗大小",
}
function S.SizeWord()
    local loc = GetLocale and GetLocale()
    return SIZE_WORD[ns.lang or ""] or SIZE_WORD[loc or ""] or "Window size"
end
local function percent(v) return math.floor(v * 100 + 0.5) .. "%" end
local function sizeButton(f)
    local b = S.Ghost(S.Button(f.bar, 52, 28))
    b:SetText(percent(S.UserScale()))
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(S.SizeWord())
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self)
        local items, now = {}, S.UserScale()
        local steps = math.floor((S.SCALE_MAX - S.SCALE_MIN) / S.SCALE_STEP + 0.5)
        for i = 0, steps do
            local v = S.SCALE_MIN + i * S.SCALE_STEP
            items[#items + 1] = { text = percent(v), on = math.abs(v - now) < 0.01, pick = function()
                S.SetAloneScale(v)
                self:SetText(percent(S.UserScale()))
                S.ScaleWindow(f)
            end }
        end
        S.PickMenu(self, items, 90)
    end)
    f:AddHeaderButton(b)
    return b
end
S.SizeButton = sizeButton

-- A movable window: a header with the addon icon, the title, a grey subtitle (the slash
-- command) and a close button. frame.body is the padded area under the header; S.Footer adds
-- a bar for the buttons at the bottom. opts: { sub = "/gmc", icon = path, strata, fullTitle }.
function S.Window(name, title, width, height, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f.strata = opts.strata or "DIALOG"
    f:SetFrameStrata(f.strata)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    -- A deep soft shadow, then the glass: see-through dark, a light edge, the sheen and light.
    f.shadow = S.Shadow(f, S.R_XL, 6, 0.24)
    S.Box(f, S.GLASS, S.GLASS_EDGE, S.R_XL)
    S.Glass(f, S.R_XL)
    if name then tinsert(UISpecialFrames, name) end

    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(S.HEADER_H)
    S.Box(bar, S.HEAD, S.CLEAR, S.R_XL - 1, "top")
    S.HeadArt(bar, S.R_XL)
    -- The one gold line of the look, under the header.
    local line = S.Divider(bar, S.HEAD_LINE)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    f.headLine = line
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() if not f.docked then f:StartMoving() end end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f.bar = bar

    -- The module's icon, round in a ring like every icon in a window; f.icon is its texture.
    f.iconBox = S.IconBox(bar, 26)
    f.iconBox:SetPoint("LEFT", 14, 0)
    f.icon = f.iconBox.tex
    f.icon:SetTexture(opts.icon or ("Interface\\AddOns\\" .. tostring(addon) .. "\\icon"))
    f.title = S.Text(bar, 16, S.GOLD, nil, "title")
    f.title:SetPoint("LEFT", f.iconBox, "RIGHT", 10, 0)
    f.title:SetWordWrap(false)
    f.title:SetText(opts.fullTitle and title or shortTitle(title))
    f.sub = S.Text(bar, 12, S.FAINT)
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, -1)
    f.sub:SetWordWrap(false)
    local slash = _G["SLASH_" .. tostring(addon):gsub("%-", ""):upper() .. "1"]
    f.sub:SetText(opts.sub or slash or "")
    -- opts.pill: the sub text (a version) sits in a small rounded pill.
    if opts.pill and opts.sub then
        local p = CreateFrame("Frame", nil, bar)
        S.Box(p, S.RAISED, S.LINE, S.R_SM)
        p:SetHeight(18)
        p:SetWidth(math.floor(strw(f.sub) + 14))
        p:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
        f.sub:ClearAllPoints()
        f.sub:SetPoint("CENTER", p, "CENTER", 0, 0)
        f.subPill = p
    end

    f.close = closeButton(bar, function() S.MotionOut(f, function() f:Hide() end) end)
    -- Opening: it grows in from 96.5% and fades in, and one pass of light runs over the glass.
    S.TrackScale(f)
    -- A window that stands alone comes up over every other window (the one opened or clicked
    -- last is whole on top), at the screen's scale. A module's own OnShow script must not wipe
    -- this (SetScript drops hooks), so SetScript keeps it in front of the module's script.
    if f.SetToplevel then f:SetToplevel(true) end
    local function opened(self)
        self = self or f
        refitHeader(self)
        if self.docked then return end
        -- no hub: the window carries its own size button (opts.noSize leaves it out)
        if not opts.noSize and not rawget(_G, "GulliToolkit") and not rawget(self, "sizeButton") then
            rawset(self, "sizeButton", sizeButton(self))
        end
        scaleWindow(self)
        if self.Raise then self:Raise() end
        -- beside the auction house a window changes with its tab: it stands there at once
        if not rawget(self, "quietShow") then S.MotionIn(self, 0, S.BASE) end
        sweep(self)
    end
    local setScript = f.SetScript
    f:SetScript("OnShow", opened)
    rawset(f, "SetScript", function(self, what, fn)
        if what == "OnShow" then
            return setScript(self, what, function(frame, ...)
                opened(frame)
                if fn then return fn(frame, ...) end
            end)
        end
        return setScript(self, what, fn)
    end)
    f.close:SetPoint("RIGHT", -8, 0)
    -- Small header buttons (help, scale...) go left of the close button: f:AddHeaderButton(b).
    f.headerRight = f.close
    function f:AddHeaderButton(b)
        b:SetParent(bar)
        b:ClearAllPoints()
        b:SetPoint("RIGHT", self.headerRight, "LEFT", -6, 0)
        if self.headerRight == self.close then self.close.dockNext = b end
        self.headerRight = b
        local items = rawget(self, "headerItems") or {}
        items[#items + 1] = b
        rawset(self, "headerItems", items)
        watchHeader(self, b)
        refitHeader(self)
        return b
    end

    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", S.PAD, -(S.HEADER_H + S.PAD))
    f.body:SetPoint("BOTTOMRIGHT", -S.PAD, S.PAD)
    f.inner = { width - 2 * S.PAD, height - S.HEADER_H - 2 * S.PAD }
    f.size = { width, height }
    f.docked, f.dockOpts, f.dockHooked, f.back, f.footer = false, false, false, false, false
    f.Dock, f.Undock = dock, undock
    f:Hide()
    return f
end

-- Sets the height of a window. A window that sits in the hub keeps the hub's height and only
-- remembers its own for when it stands alone again.
function S.SetWindowHeight(f, h)
    f.size = f.size or { f:GetWidth(), h }
    f.size[2] = h
    if f.docked then
        if f.dockOpts and f.dockOpts.onResize then f.dockOpts.onResize(f) end
        return
    end
    f:SetHeight(h)
end

-- Sets the window height so the body is exactly h pixels high.
function S.FitWindow(f, h)
    S.SetWindowHeight(f, S.HEADER_H + 2 * S.PAD + h + (f.footer and S.FOOTER_H or 0))
end

-- A slash command opens the window alone. When the window sits in the hub, the command takes
-- it out of the hub instead of closing it.
function S.ToggleWindow(f)
    if f.docked and f.dockOpts and f.dockOpts.popOut then
        f.dockOpts.popOut(f)
    else
        f:SetShown(not f:IsShown())
    end
    return f:IsShown()
end

-- A bar at the bottom of a window for its buttons: the main one on the right, a grey status
-- line on the left. footer:Add(button) puts buttons from the right to the left.
function S.Footer(f)
    local ft = CreateFrame("Frame", nil, f)
    ft:SetPoint("BOTTOMLEFT", 1, 1)
    ft:SetPoint("BOTTOMRIGHT", -1, 1)
    ft:SetHeight(S.FOOTER_H)
    S.Box(ft, S.CLEAR, S.CLEAR, S.R_XL - 1, "bottom")
    local line = S.Divider(ft, S.LINE)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)
    ft.status = S.Note(ft, 12)
    ft.status:SetJustifyV("MIDDLE")
    ft.status:SetPoint("TOPLEFT", S.PAD, -8)
    ft.status:SetPoint("BOTTOMLEFT", S.PAD, 8)
    ft.status:SetMaxLines(2)
    ft.last = nil
    function ft:Add(b)
        b:SetParent(self)
        b:ClearAllPoints()
        if self.last then b:SetPoint("RIGHT", self.last, "LEFT", -8, 0)
        else b:SetPoint("RIGHT", -S.PAD, 0) end
        self.last = b
        self.status:SetPoint("RIGHT", b, "LEFT", -12, 0)
        return b
    end
    function ft:SetStatus(s, c)
        c = c or S.MUTED
        self.status:SetText(s or "")
        self.status:SetTextColor(c[1], c[2], c[3], 1)
    end
    f.body:SetPoint("BOTTOMRIGHT", -S.PAD, S.FOOTER_H + S.PAD)
    f.inner[2] = f.inner[2] - S.FOOTER_H
    f.footer = ft
    -- A page that hides the footer gets its height back (IsShown, not visibility: the window may be hidden).
    local function fit(self)
        f.body:SetPoint("BOTTOMRIGHT", -S.PAD, (self:IsShown() and S.FOOTER_H or 0) + S.PAD)
    end
    ft:HookScript("OnShow", fit)
    ft:HookScript("OnHide", fit)
    return ft
end

-- A column of choices on the left of a window (characters, dungeons...). Like S.List, with
-- the chosen row marked by the accent bar.
function S.NavRow(r)
    S.Fill(r, S.CLEAR)
    r.mark = tex(r, "ARTWORK", 0, S.Accent())
    r.mark:SetPoint("TOPLEFT", 1, -8)
    r.mark:SetPoint("BOTTOMLEFT", 1, 8)
    r.mark:SetWidth(2)
    r.mark:Hide()
    function r:SetSelected(on)
        self.selected = on
        S.Fill(self, on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        self.mark:SetShown(on)
    end
    return r
end

-- A scrolling list of rows that are made once and reused. make(row) builds a row frame,
-- fill(row, item, i) shows one item in it. list:SetData(items) redraws. Rows are separated by
-- a hairline and light up under the cursor when they are buttons. list.heightOf(item), when
-- set, gives a row its own height (cards between short headers).
function S.List(parent, rowHeight, make, fill, gap)
    gap = gap or 0
    local sf = S.Scroll(parent)
    local rows = {}
    sf.step = rowHeight + gap
    sf.onResize = function(self, w) if w and w > 1 then self.child:SetWidth(w) end end
    function sf:SetData(items)
        local width = self:GetWidth()
        self.child:SetWidth(width > 1 and width or 400)
        local y = 0
        for i, item in ipairs(items) do
            local r = rows[i]
            if not r then
                r = CreateFrame("Frame", nil, self.child)
                S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
                r.line = S.Divider(r)
                r.line:SetPoint("BOTTOMLEFT")
                r.line:SetPoint("BOTTOMRIGHT")
                r.line:SetHeight(1)
                make(r)
                rows[i] = r
            end
            local heightOf = rawget(self, "heightOf")
            local rh = heightOf and heightOf(item) or rowHeight
            r:SetHeight(rh)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("TOPRIGHT", 0, -y)
            y = y + rh + gap
            fill(r, item, i)
            r:Show()
        end
        for i = #items + 1, #rows do rows[i]:Hide() end
        local h = y
        self.child:SetHeight(math.max(h, 1))
        self:Update(h)
    end
    sf.rows = rows
    return sf
end

-- A long list that draws only the rows in sight (hundreds of auction lines): as many rows as
-- fit, an offset that the mouse wheel moves (over a row and its buttons too) or the bar at the
-- right edge, which the rows keep clear of (10 px). Filling it again keeps the place, so a list
-- redrawn every second still scrolls. list:SetData(items), list:Scroll(delta), list:Top(),
-- list.offset, list.rows.
function S.VList(parent, rowHeight, make, fill, perNotch)
    local f = CreateFrame("Frame", nil, parent)
    local rows, items = {}, {}
    local busy
    f.offset = 0
    local bar = CreateFrame("Slider", nil, f)
    bar:SetWidth(6)
    bar:SetPoint("TOPRIGHT")
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetOrientation("VERTICAL")
    S.Box(bar, { 1, 1, 1, 0.06 }, S.CLEAR, 3)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 1, 1, 0.32)
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:Hide()
    local function fits()
        return math.max(1, math.floor((tonumber((f:GetHeight())) or 0) / rowHeight))
    end
    local function wheel(_, delta) f:Scroll(delta) end
    -- the wheel over a row or one of its buttons moves the list, whatever the client does with
    -- a wheel over a frame that takes the mouse
    local function catch(w)
        if w.EnableMouseWheel then w:EnableMouseWheel(true) end
        w:SetScript("OnMouseWheel", wheel)
    end
    function f:Draw()
        local n = fits()
        local max = math.max(0, #items - n)
        local off = math.max(0, math.min(math.floor(tonumber(self.offset) or 0), max))
        self.offset = off
        for i = 1, n do
            local r = rows[i]
            if not r then
                r = CreateFrame("Frame", nil, self)
                S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
                r.line = S.Divider(r)
                r.line:SetPoint("BOTTOMLEFT")
                r.line:SetPoint("BOTTOMRIGHT")
                r.line:SetHeight(1)
                r:SetHeight(rowHeight)
                r:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                r:SetPoint("TOPRIGHT", -10, -(i - 1) * rowHeight)
                make(r)
                catch(r)
                if r.GetChildren then
                    for _, c in ipairs({ r:GetChildren() }) do
                        if type(c) == "table" and c.SetScript and not (c.GetScript and c:GetScript("OnMouseWheel")) then catch(c) end
                    end
                end
                rows[i] = r
            end
            local item = items[off + i]
            if item then
                fill(r, item, off + i)
                r:Show()
            else
                r:Hide()
            end
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        busy = true
        bar:SetMinMaxValues(0, max)
        bar:SetValue(off)
        busy = false
        bar:SetShown(max > 0)
        if max > 0 then
            local h = tonumber((self:GetHeight())) or 0
            thumb:SetHeight(math.max(24, math.floor(h * n / #items)))
        end
    end
    bar:SetScript("OnValueChanged", function(_, v)
        if busy then return end
        v = math.floor((tonumber(v) or 0) + 0.5)
        if v ~= f.offset then
            f.offset = v
            f:Draw()
        end
    end)
    function f:SetData(list)
        items = list or {}
        self:Draw()
    end
    function f:Scroll(delta)
        self.offset = (self.offset or 0) - (delta or 0) * (perNotch or 3)
        self:Draw()
    end
    function f:Top()
        self.offset = 0
        self:Draw()
    end
    catch(f)
    f:SetScript("OnSizeChanged", function(self) self:Draw() end)
    f:SetScript("OnShow", function(self) self:Draw() end)
    f.rows, f.bar = rows, bar
    return f
end

-- HUD: what sits on the game screen outside a window ----------------------------------------
-- One look for every popup and overlay (Gulli HUD): game icons framed like the action bars,
-- a coloured ring for their state, translucent panels, one card for notices (S.Toast) and one
-- way to move things (S.Mover, shown by /gulli move).

S.HUD_BG = { 0.055, 0.059, 0.071, 0.88 }
S.TOAST_W, S.TOAST_H = 360, 64

-- Edges of one width and colour around f, inside (inset >= 0) or outside (inset < 0) it.
local function frameLines(f, layer, sub, color, width, inset)
    local t = {}
    local o = inset or 0
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", o, -o, -o, -o, "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", o, o, -o, o, "h" },
                         { "TOPLEFT", "BOTTOMLEFT", o, -o, o, o, "v" }, { "TOPRIGHT", "BOTTOMRIGHT", -o, -o, -o, o, "v" } }) do
        local e = tex(f, layer, sub, color)
        e:SetPoint(p[1], p[3], p[4])
        e:SetPoint(p[2], p[5], p[6])
        if p[7] == "h" then e:SetHeight(width) else e:SetWidth(width) end
        t[i] = e
    end
    return t
end

local function colorLines(lines, c, a)
    for _, e in ipairs(lines) do e:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1) end
end

local function showLines(lines, on)
    for _, e in ipairs(lines) do e:SetShown(on and true or false) end
end

-- A translucent HUD panel with rounded corners: a faint edge and a soft shadow.
function S.HudPanel(f)
    S.Box(f, S.HUD_GLASS, S.GLASS_EDGE, S.R_LG)
    S.Glass(f, S.R_LG, 0.8)
    f.inner = {}
    f.shadow = S.Shadow(f, S.R_LG, 5, 0.28)
    return f
end

-- "SHIFT-F" -> "sF", "BUTTON4" -> "M4": the short key text in the corner of an icon.
function S.ShortKey(key)
    if not key or key == "" then return "" end
    key = tostring(key):upper()
    key = key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"):gsub("META%-", "m")
    key = key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M")
    key = key:gsub("NUMPAD", "N"):gsub("SPACE", "Sp")
    return key
end

local STATE = { need = "BAD", soon = "WARN", ok = "GOOD" }

-- A game icon on the screen: cropped like the action bars, a black 1 pixel frame, a coloured
-- ring for its state (need = red and pulsing, soon = yellow, ok = green), the key in the top
-- left corner, a count in the bottom right and a big text in the middle (time left).
-- b is any frame, secure buttons too; the look is only textures and texts on it.
-- b:SetIcon(path), b:SetState(state), b:SetDone(on), b:SetKey(key), b:SetCount(s), b:SetMid(s, color).
function S.HudIcon(b, size)
    size = size or 40
    b:SetSize(size, size)
    local r = size >= 32 and S.R_LG or S.R_MD
    S.Box(b, { 0, 0, 0, 1 }, { 1, 1, 1, 0.14 }, r)
    b.outline = {}
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(b, b.icon, S.ROUND_SQ)
    -- The state ring: one or two rounded 1 pixel rings on a frame above the icon.
    b.ring = {}
    for k = 1, size >= 32 and 2 or 1 do
        local rf = CreateFrame("Frame", nil, b)
        rf:SetPoint("TOPLEFT", k - 1, -(k - 1))
        rf:SetPoint("BOTTOMRIGHT", -(k - 1), k - 1)
        S.Box(rf, S.CLEAR, S.BAD, r - (k - 1))
        for _, e in ipairs(rf.edges) do b.ring[#b.ring + 1] = e end
    end
    showLines(b.ring, false)
    b.glow = roundRect(b, "BACKGROUND", -7, S.BAD, r + 3, -3,
        { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true })
    showLines(b.glow, false)
    b.key = S.Text(b, math.max(12, math.floor(size * 0.22)), S.TEXT, "OUTLINE")
    b.key:SetPoint("TOPLEFT", 3, -3)
    b.count = S.Text(b, math.max(12, math.floor(size * 0.27)), S.TEXT, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -2, 3)
    b.mid = S.Text(b, math.max(12, math.floor(size * 0.32)), S.WARN, "OUTLINE")
    b.mid:SetPoint("CENTER", 0, 0)
    b.mid:SetJustifyH("CENTER")
    -- The pulse runs on a child frame, so a secure button keeps its own scripts.
    local pulser = CreateFrame("Frame", nil, b)
    pulser:Hide()
    local t = 0
    -- The light breathes from full to 35% and back every 2.4 s; with "Reduce motion" it stays lit.
    pulser:SetScript("OnUpdate", function(_, dt)
        t = t + (dt or 0)
        local a = 1
        if not (GulliToolkitDB and GulliToolkitDB.calm) then
            a = 0.35 + 0.65 * (0.5 + 0.5 * math.cos(t * math.pi / 1.2))
        end
        for _, e in ipairs(b.glow) do e:SetAlpha(a) end
        for _, e in ipairs(b.ring) do e:SetAlpha(0.35 + 0.65 * a) end
    end)
    b.pulser = pulser
    function b:SetIcon(p) self.icon:SetTexture(p or "Interface\\Icons\\INV_Misc_QuestionMark") end
    function b:SetState(st)
        self.state = st
        local c = st and S[STATE[st] or ""]
        showLines(self.ring, c ~= nil)
        if c then colorLines(self.ring, c) end
        local pulse = st == "need"
        showLines(self.glow, pulse)
        if pulse then colorLines(self.glow, S.BAD, 0.5) end
        if not pulse then for _, e in ipairs(self.ring) do e:SetAlpha(1) end end
        self.pulser:SetShown(pulse)
    end
    function b:SetDone(on)
        self.icon:SetDesaturated(on and true or false)
        self.icon:SetVertexColor(on and 0.6 or 1, on and 0.6 or 1, on and 0.6 or 1, 1)
    end
    function b:SetKey(k) self.key:SetText(S.ShortKey(k)) end
    function b:SetCount(s) self.count:SetText(s or "") end
    function b:SetMid(s, c)
        c = c or S.WARN
        self.mid:SetText(s or "")
        self.mid:SetTextColor(c[1], c[2], c[3], 1)
    end
    return b
end

-- What an icon is about, in a panel next to it: a white line and a grey one.
-- cap:Set(title, sub) sizes it to the longer line.
function S.HudCaption(parent, height)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(150, height or 40)
    S.HudPanel(f)
    f.title = S.Text(f, 13)
    f.title:SetPoint("TOPLEFT", 10, -((height or 40) / 2 - 13))
    f.title:SetWordWrap(false)
    f.sub = S.Text(f, 12, S.MUTED)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.sub:SetWordWrap(false)
    function f:Set(title, sub)
        self.title:SetText(title or "")
        self.sub:SetText(sub or "")
        self.sub:SetShown(sub ~= nil and sub ~= "")
        if sub == nil or sub == "" then
            self.title:SetPoint("TOPLEFT", 10, -((self:GetHeight() or 40) / 2 - 7))
        else
            self.title:SetPoint("TOPLEFT", 10, -((self:GetHeight() or 40) / 2 - 13))
        end
        self:SetWidth(math.max(120, math.floor(math.max(strw(self.title), strw(self.sub)) + 22)))
    end
    return f
end

-- A small counter on the screen: an icon, a value, up to 10 marks and a grey note, such as
-- "3/5 [marks] 18 m". chip:Set(icon, value, color, filled, total, note).
function S.Chip(parent, name)
    local f = CreateFrame("Button", name, parent or UIParent)
    f:SetSize(120, 30)
    S.HudPanel(f)
    f.ico = S.IconBox(f, 24)
    f.ico:SetPoint("LEFT", 3, 0)
    f.value = S.Text(f, 14, S.TEXT, "OUTLINE")
    f.value:SetPoint("LEFT", f.ico, "RIGHT", 8, 0)
    f.marks = {}
    f.note = S.Text(f, 12, S.MUTED)
    f.note:SetWordWrap(false)
    function f:Set(icon, value, color, filled, total, note)
        self.ico:SetIcon(icon)
        local c = color or S.TEXT
        self.value:SetText(value or "")
        self.value:SetTextColor(c[1], c[2], c[3], 1)
        total = math.min(total or 0, 10)
        local x = 3 + 24 + 8 + strw(self.value) + 8
        for i = 1, math.max(total, #self.marks) do
            local m = self.marks[i]
            if not m and i <= total then
                m = tex(self, "ARTWORK", 0, S.LINE)
                m:SetSize(8, 10)
                self.marks[i] = m
            end
            if m then
                m:SetShown(i <= total)
                m:ClearAllPoints()
                m:SetPoint("LEFT", x + (i - 1) * 10, 0)
                local on = i <= (filled or 0)
                local mc = on and (color or S.Accent()) or { 1, 1, 1, 0.12 }
                m:SetVertexColor(mc[1], mc[2], mc[3], mc[4] or 1)
            end
        end
        if total > 0 then x = x + total * 10 + 6 end
        self.note:ClearAllPoints()
        self.note:SetPoint("LEFT", x, 0)
        self.note:SetText(note or "")
        self:SetWidth(math.floor(x + ((note and note ~= "") and (strw(self.note) + 10) or 4)))
    end
    return f
end

-- A small list on the screen: a header (icon, title, a grey note on the right) and rows of a
-- coloured tag, a text and a grey note. list:SetRows({ { tag, tagColor, text, right } }, empty).
function S.HudList(name, width, rows, parent)
    local f = CreateFrame("Button", name, parent or UIParent)
    f:SetSize(width or 330, 26 + (rows or 3) * 22)
    S.HudPanel(f)
    f.ico = f:CreateTexture(nil, "ARTWORK")
    f.ico:SetSize(16, 16)
    f.ico:SetPoint("TOPLEFT", 8, -5)
    f.ico:SetTexture("Interface\\AddOns\\" .. tostring(addon) .. "\\icon")
    f.title = S.Text(f, 12)
    f.title:SetPoint("LEFT", f.ico, "RIGHT", 6, 0)
    f.right = S.Text(f, 12, S.FAINT)
    f.right:SetPoint("TOPRIGHT", -8, -7)
    f.right:SetJustifyH("RIGHT")
    local line = S.Divider(f)
    line:SetPoint("TOPLEFT", 1, -26)
    line:SetPoint("TOPRIGHT", -1, -26)
    line:SetHeight(1)
    f.rows = {}
    for i = 1, rows or 3 do
        local r = CreateFrame("Frame", nil, f)
        r:SetHeight(22)
        r:SetPoint("TOPLEFT", 1, -26 - (i - 1) * 22)
        r:SetPoint("TOPRIGHT", -1, -26 - (i - 1) * 22)
        r.tag = S.Badge(r)
        r.tag:SetPoint("LEFT", 7, 0)
        r.text = S.Text(r, 12)
        r.text:SetWordWrap(false)
        r.right = S.Text(r, 12, S.FAINT)
        r.right:SetPoint("RIGHT", -7, 0)
        r.right:SetJustifyH("RIGHT")
        f.rows[i] = r
    end
    function f:SetRows(list, empty)
        for i, r in ipairs(self.rows) do
            local it = list[i]
            r.text:ClearAllPoints()
            if it then
                r.tag:Set(it.tag, it.tagColor)
                r.right:SetText(it.right or "")
                if it.tag and it.tag ~= "" then r.text:SetPoint("LEFT", r.tag, "RIGHT", 6, 0)
                else r.text:SetPoint("LEFT", 8, 0) end
                r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
                r.text:SetText(it.text or "")
                r.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1)
                r:Show()
            elseif i == 1 and empty then
                r.tag:Set(nil)
                r.right:SetText("")
                r.text:SetPoint("LEFT", 8, 0)
                r.text:SetPoint("RIGHT", -8, 0)
                r.text:SetText(empty)
                r.text:SetTextColor(S.FAINT[1], S.FAINT[2], S.FAINT[3], 1)
                r:Show()
            else
                r:Hide()
            end
        end
    end
    return f
end

-- Notices -----------------------------------------------------------------------------------

local KIND = { bad = "BAD", warn = "WARN", good = "GOOD" }

-- A notice card: a coloured stripe on the left (o.kind: bad, warn, good, or the accent), an
-- icon, a title, a grey line, buttons on the right, a close button, and a thin line at the
-- bottom that runs out when the card hides by itself.
-- card:Set{ icon, portrait (a unit), title, text, kind, buttons = { { text, onClick, primary } },
--          seconds, reserve (pixels kept free on the right for a frame of the caller's own) }
function S.ToastFrame(name, parent)
    local t = CreateFrame("Frame", name, parent or UIParent)
    t:SetSize(S.TOAST_W, S.TOAST_H)
    t:SetFrameStrata("DIALOG")
    t:SetClampedToScreen(true)
    t:EnableMouse(true)
    S.HudPanel(t)
    -- The kind shows in the time line and the icon's ring (Gulli Glass has no side stripe).
    t.stripe = tex(t, "ARTWORK", 1, S.Accent())
    t.stripe:SetSize(1, 1)
    t.stripe:SetPoint("TOPLEFT")
    t.stripe:Hide()
    t.ico = S.IconBox(t, 40)
    t.ico:SetPoint("LEFT", 13, 0)
    t.title = S.Text(t, 13)
    t.title:SetWordWrap(false)
    t.text = S.Note(t, 12)
    t.text:SetMaxLines(2)
    t.close = closeButton(t, function() t:Dismiss() end)
    t.close:SetPoint("TOPRIGHT", 0, 0)
    t.track = tex(t, "ARTWORK", 0, { 1, 1, 1, 0.06 })
    t.track:SetPoint("BOTTOMLEFT", S.R_LG, 2)
    t.track:SetPoint("BOTTOMRIGHT", -S.R_LG, 2)
    t.track:SetHeight(2)
    t.timer = tex(t, "ARTWORK", 1, S.Accent())
    t.timer:SetPoint("BOTTOMLEFT", S.R_LG, 2)
    t.timer:SetHeight(2)
    t.buttons = {}
    t:SetScript("OnUpdate", function(self, dt)
        if not self.left then return end
        self.left = self.left - (dt or 0)
        local w = (self:GetWidth() or S.TOAST_W) - 2 * S.R_LG
        self.timer:SetWidth(math.max(1, w * math.max(0, self.left) / self.seconds))
        if self.left <= 0 then self:Dismiss() end
    end)
    function t:Dismiss()
        self.left = nil
        self:Hide()
        if self.restack then self.restack() end
        if self.onClose then self.onClose(self) end
    end
    function t:Set(o)
        local c = o.kind and S[KIND[o.kind] or ""] or S.Accent()
        self.stripe:SetVertexColor(c[1], c[2], c[3], 1)
        self.timer:SetVertexColor(c[1], c[2], c[3], 0.8)
        if o.kind then S.SetBorder(self.ico, c) else S.SetBorder(self.ico, S.RING) end
        if o.portrait and SetPortraitTexture and UnitExists and UnitExists(o.portrait) then
            SetPortraitTexture(self.ico.tex, o.portrait)
            self.ico.tex:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        else
            self.ico.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            self.ico:SetIcon(o.icon)
        end
        self.title:SetText(o.title or "")
        self.text:SetText(o.text or "")
        self.onClose = o.onClose
        local right = -32 - (o.reserve or 0)
        local last
        for i = 1, math.max(#(o.buttons or {}), #self.buttons) do
            local spec = (o.buttons or {})[i]
            local b = self.buttons[i]
            if spec then
                if not b then
                    b = S.Button(self, 60, 28)
                    self.buttons[i] = b
                end
                b.kind = spec.primary and "primary" or "normal"
                paint(b)
                if not spec.primary then b.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1) end
                b:SetText(spec.text)
                b:SetWidth(math.max(56, math.floor(strw(b.text) + 22)))
                b:ClearAllPoints()
                if last then b:SetPoint("RIGHT", last, "LEFT", -5, 0) else b:SetPoint("RIGHT", right, 0) end
                b:SetScript("OnClick", function()
                    if spec.onClick then spec.onClick(self) end
                    if not spec.keep then self:Dismiss() end
                end)
                b:Show()
                last = b
            elseif b then
                b:Hide()
            end
        end
        self.title:ClearAllPoints()
        -- Without a second line the title sits in the middle of the icon.
        self.title:SetPoint("TOPLEFT", self.ico, "TOPRIGHT", 10, (o.text and o.text ~= "") and -3 or -13)
        self.title:SetPoint("RIGHT", last or self.close, "LEFT", last and -8 or (-4 - (o.reserve or 0)), 0)
        self.text:ClearAllPoints()
        self.text:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -3)
        self.text:SetPoint("RIGHT", self.title, "RIGHT", 0, 0)
        self.seconds = o.seconds
        self.left = (o.seconds or 0) > 0 and o.seconds or nil
        self.track:SetShown(self.left ~= nil)
        self.timer:SetShown(self.left ~= nil)
        if self.left then self.timer:SetWidth((self:GetWidth() or S.TOAST_W) - 2 * S.R_LG) end
        self:Show()
    end
    t:Hide()
    return t
end

-- Notices of every Gulli addon share one stack at the top of the screen, so they never cover
-- each other. Each copy of this file uses the same global list; the newest skin version lays
-- it out (GulliHUD.restack), older copies only add their cards.
local function stack()
    local H = hudState()
    if type(H.toasts) ~= "table" then H.toasts = {} end
    return H
end

local function restack()
    local H = stack()
    -- The hub's Unlock mode can move the stack (GulliHUD.toastAt, from S.ToastPlace).
    local at = type(H.toastAt) == "table" and H.toastAt or nil
    local x0, y = tonumber(at and at[1]) or 0, tonumber(at and at[2]) or -150
    local keep = {}
    for _, t in ipairs(H.toasts) do
        if type(t) == "table" and t.IsShown and t:IsShown() then
            keep[#keep + 1] = t
            -- y counts in screen units; each card has its own scale.
            local k = tonumber((t:GetScale())) or 1
            if k <= 0 then k = 1 end
            local ty = y / k
            local was = rawget(t, "stackY")
            t:ClearAllPoints()
            t:SetPoint("TOP", UIParent, "TOP", x0 / k, ty)
            t.stackY = ty
            -- A card that moves in the stack slides there.
            if was and was ~= ty then S.MotionSlide(t, 0, ty - was, S.SLOW) end
            y = y - ((t:GetHeight() or S.TOAST_H) + 8) * k
        end
    end
    H.toasts = keep
end
do
    local H = stack()
    if type(H.restack) ~= "function" or (tonumber(H.restackV) or -1) <= SKIN_V then
        H.restack, H.restackV = restack, SKIN_V
    end
end
local function relayToasts()
    local H = stack()
    if type(H.restack) == "function" then H.restack() else restack() end
end
S.RestackToasts = relayToasts

-- Shows a notice in the shared stack; the same key replaces its card. Returns the card.
-- o as in ToastFrame:Set, plus key.
function S.Toast(o)
    local H = stack()
    H.byKey = H.byKey or {}
    local key = tostring(addon) .. ":" .. tostring(o.key or "")
    local t = H.byKey[key]
    if not t then
        t = S.ToastFrame(nil, UIParent)
        H.byKey[key] = t
        t.restack = relayToasts
        t:HookScript("OnHide", function() relayToasts() end)
    end
    local onClose = o.onClose
    local fresh = not t:IsShown()
    if fresh then rawset(t, "stackY", nil) end
    S.ApplyScale(t, S.BaseScale())
    t:Set(o)
    t.onClose = onClose
    local found = false
    for _, x in ipairs(H.toasts) do if x == t then found = true end end
    if not found then table.insert(H.toasts, 1, t) end
    relayToasts()
    -- A new card comes down into its place.
    if fresh then S.MotionIn(t, -14, S.SLOW) end
    return t
end

-- Moving ------------------------------------------------------------------------------------

-- Every placeable frame of every Gulli addon goes into one list that all copies of this file
-- share, so the hub's Unlock mode can select, nudge, snap and put back any of them.
-- Movers made by an older copy have the same fields; each one is read with a check.
local function hud()
    local H = hudState()
    if type(H.movers) ~= "table" then H.movers = {} end
    if type(H.touched) ~= "table" then H.touched = {} end
    return H
end
local function isMover(m) return type(m) == "table" and type(m.frame) == "table" and m.SetSelected ~= nil end

-- f's scale against UIParent's: the offsets of f's points count in f's own units.
local function ratio(f)
    local k = tonumber((f.GetEffectiveScale and f:GetEffectiveScale()))
    local u = tonumber((UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()))
    if not (k and u) or k <= 0 or u <= 0 then return 1 end
    return k / u
end

local function pointOf(f)
    local p, rel, rp, x, y = f:GetPoint()
    return { p or "CENTER", rel or UIParent, rp or p or "CENTER", tonumber(x) or 0, tonumber(y) or 0 }
end

local function setPoint(f, at)
    f:ClearAllPoints()
    f:SetPoint(at[1], at[2], at[3], at[4], at[5])
end

-- Keeps where the frame stood before its first change in this Unlock session, for Cancel.
local function touch(m)
    local H = hud()
    if not H.touched[m] then H.touched[m] = pointOf(m.frame) end
end

local function saveMover(m)
    local at = pointOf(m.frame)
    if m.opts.save then m.opts.save(at[1], at[3], at[4], at[5]) end
    m:ShowCoords()
end

-- Moves f by dx, dy screen units.
local function shift(f, dx, dy)
    local at = pointOf(f)
    local k = ratio(f)
    at[4], at[5] = at[4] + dx / k, at[5] + dy / k
    setPoint(f, at)
end

-- Puts f's middle on the nearest crossing of a grid whose lines run every step units out from
-- the middle of the screen, like the one the hub draws. The middle, not a corner: a frame whose
-- size is no whole number of steps could never stand centred by its corner (a player's report).
local function snap(f, step)
    local x, y = f:GetCenter()
    local w, h = tonumber((UIParent:GetWidth())), tonumber((UIParent:GetHeight()))
    x, y = tonumber(x), tonumber(y)
    if not (x and y and w and h and step and step > 0) then return end
    local k = ratio(f)
    x, y = x * k, y * k
    local nx = w / 2 + math.floor((x - w / 2) / step + 0.5) * step
    local ny = h / 2 + math.floor((y - h / 2) / step + 0.5) * step
    shift(f, nx - x, ny - y)
end
S.SnapMover = snap

-- Where f's middle is, in screen units from the middle of the screen (x right, y up).
function S.MoverOffset(f)
    local x, y = f:GetCenter()
    local w, h = tonumber((UIParent:GetWidth())), tonumber((UIParent:GetHeight()))
    x, y = tonumber(x), tonumber(y)
    if not (x and y and w and h) then return 0, 0 end
    local k = ratio(f)
    return math.floor(x * k - w / 2 + 0.5), math.floor(y * k - h / 2 + 0.5)
end

-- Without the hub there is no Unlock mode, so a frame of S.Mover moves by Shift and a drag on
-- its head (S.SHIFT_HEAD units at its top, the whole frame when it is low). The grip over the
-- head takes the mouse only while Shift is held, out of combat and with no hub loaded, so every
-- other click reaches the frame; the place is saved through the mover's own save.
S.SHIFT_HEAD = 24
local grips = {}
local function hubLoaded() return GulliToolkit ~= nil and GulliToolkit.Register ~= nil end
S.HubLoaded = hubLoaded

local function gripWanted(g)
    if rawget(g, "dragging") then return true end
    if not (IsShiftKeyDown and IsShiftKeyDown()) then return false end
    if hubLoaded() or (InCombatLockdown and InCombatLockdown()) then return false end
    local f = g.frame
    if not (f:IsShown() and f:IsVisible()) then return false end
    if f.mover and f.mover:IsShown() then return false end
    return true
end

local function placeGrip(g)
    local h = tonumber((g.frame:GetHeight())) or 0
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", g.frame, "TOPLEFT", 0, 0)
    g:SetPoint("TOPRIGHT", g.frame, "TOPRIGHT", 0, 0)
    g:SetHeight((h > 0 and h < 2 * S.SHIFT_HEAD) and h or S.SHIFT_HEAD)
end

-- Shows or hides every grip of this copy as Shift and the fight say; S.ShiftGrips(true) on a
-- fight hides them all.
function S.ShiftGrips(fight)
    for _, g in ipairs(grips) do
        local want = not fight and gripWanted(g)
        if want and not g:IsShown() then placeGrip(g) end
        if fight and rawget(g, "dragging") then
            rawset(g, "dragging", nil)
            g.frame:StopMovingOrSizing()
            saveMover(g.mover)     -- it stands where the fight stopped the drag
        end
        g:SetShown(want and true or false)
    end
end

local gripWatch
local function watchGrips()
    if gripWatch then return end
    gripWatch = CreateFrame("Frame")
    gripWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
    gripWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
    gripWatch:SetScript("OnEvent", function(_, event) S.ShiftGrips(event == "PLAYER_REGEN_DISABLED") end)
end

local function addGrip(f, m)
    local g = CreateFrame("Button", nil, f)
    g.frame, g.mover = f, m
    g:SetFrameLevel((tonumber((f:GetFrameLevel())) or 0) + 25)
    g:EnableMouse(true)
    g:RegisterForDrag("LeftButton")
    -- Shift and a right click stay the frame's own (Reminders' Shift right click on an icon).
    if g.SetPassThroughButtons then pcall(g.SetPassThroughButtons, g, "RightButton", "MiddleButton") end
    g:SetScript("OnDragStart", function(self)
        if hubLoaded() or (InCombatLockdown and InCombatLockdown()) then return end
        rawset(self, "dragging", true)
        f:StartMoving()
    end)
    g:SetScript("OnDragStop", function(self)
        if not rawget(self, "dragging") then return end
        rawset(self, "dragging", nil)
        f:StopMovingOrSizing()
        saveMover(self.mover)
        S.ShiftGrips(false)
    end)
    g:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(type(m.opts) == "table" and m.opts.label or "")
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    g:Hide()
    grips[#grips + 1] = g
    f.shiftGrip = g
    watchGrips()
    return g
end

-- Makes a frame placeable in the hub's Unlock mode: f:SetMoving(true) lays an accent frame with
-- the name over it. Dragging it moves f (onto the grid while GulliHUD.snap is on), a left click
-- selects it (the arrow keys then move it), a right click puts it back (opts.reset). Each change
-- is saved at once, and the place before the first one is kept, so Cancel can put it back
-- (S.MoversRestore). opts: { label, hint, save = function(point, relPoint, x, y),
-- reset = function() }. Nothing moves in combat. Without the hub, Shift and a drag on the head
-- move it (addGrip).
function S.Mover(f, opts)
    opts = opts or {}
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    local m = CreateFrame("Button", nil, f)
    m:SetPoint("TOPLEFT", -4, 4)
    m:SetPoint("BOTTOMRIGHT", 4, -4)
    m:SetFrameLevel((tonumber((f:GetFrameLevel())) or 0) + 20)
    local a = S.Accent()
    S.Box(m, { a[1], a[2], a[3], 0.12 }, a, S.R_MD)
    m.name = CreateFrame("Frame", nil, m)
    m.name:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 0, 2)
    m.name:SetHeight(18)
    S.Box(m.name, a, a, S.R_SM)
    m.name.text = S.Text(m.name, 12, { 0.05, 0.05, 0.06, 1 })
    m.name.text:SetShadowColor(0, 0, 0, 0)
    m.name.text:SetPoint("LEFT", 5, 0)
    m.name.text:SetText(shortTitle(opts.label))
    m.name:SetWidth(math.floor(strw(m.name.text) + 10))
    -- The selected frame shows where it stands, under its bottom right corner.
    m.coords = CreateFrame("Frame", nil, m)
    m.coords:SetPoint("TOPRIGHT", m, "BOTTOMRIGHT", 0, -2)
    m.coords:SetHeight(18)
    S.Box(m.coords, S.SOLID, S.EDGE, S.R_SM)
    m.coords.text = S.Text(m.coords, 12, S.TEXT)
    m.coords.text:SetPoint("CENTER")
    m.coords:Hide()
    m.frame, m.opts = f, opts
    function m:ShowCoords()
        if not self.selected then self.coords:Hide() return end
        local x, y = S.MoverOffset(self.frame)
        self.coords.text:SetText("X " .. x .. "  Y " .. y)
        self.coords:SetWidth(math.floor(strw(self.coords.text) + 12))
        self.coords:Show()
    end
    local function paint(self)
        if self.off then S.Fill(self, { 0, 0, 0, self.selected and 0.5 or 0.62 })
        else S.Fill(self, { a[1], a[2], a[3], self.selected and 0.3 or 0.12 }) end
    end
    function m:SetSelected(on)
        self.selected = on and true or false
        paint(self)
        self:ShowCoords()
    end
    -- A frame switched off in the Unlock panel stays placeable, but darkened and with `word`
    -- ("hidden") after its name, so the switch shows at once.
    function m:SetOff(off, word)
        off = off and true or false
        if self.off == off and self.offWord == word then return end
        self.off, self.offWord = off, word
        paint(self)
        local name = shortTitle(opts.label)
        self.name.text:SetText(off and word and (name .. "  |cff8a8a8a" .. word .. "|r") or name)
        self.name:SetWidth(math.floor(strw(self.name.text) + 10))
    end
    m:RegisterForDrag("LeftButton")
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    m:SetScript("OnDragStart", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        S.SelectMover(self)
        touch(self)
        f:StartMoving()
    end)
    m:SetScript("OnDragStop", function(self)
        f:StopMovingOrSizing()
        local H = hud()
        if H.snap then snap(f, H.step or 32) end
        saveMover(self)
    end)
    m:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            S.ResetMover(self)
        else
            S.SelectMover(self)
        end
    end)
    m:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(opts.label or "")
        if opts.hint then GameTooltip:AddLine(opts.hint, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    m:Hide()
    f.mover = m
    if type(opts.height) == "table" then S.HeightGrip(m, opts.height) end
    function f:SetMoving(on)
        self.mover:SetShown(on and true or false)
        if on and self.mover.ShowHeight then self.mover:ShowHeight() end
        if not on and self.mover.selected then S.SelectMover(nil) end
    end
    local H = hud()
    H.movers[#H.movers + 1] = m
    addGrip(f, m)
    return m
end

-- The mover the arrow keys move (nil for none); GulliHUD.onSelect hears about it.
function S.SelectMover(m)
    local H = hud()
    for _, x in ipairs(H.movers) do
        if x ~= m and isMover(x) and x.selected then x:SetSelected(false) end
    end
    if m then m:SetSelected(true) end
    H.selected = m
    if H.onSelect then H.onSelect(m) end
end

-- Moves a mover's frame by dx, dy screen units and saves the place.
function S.NudgeMover(m, dx, dy)
    if not m or (InCombatLockdown and InCombatLockdown()) then return end
    touch(m)
    shift(m.frame, dx, dy)
    saveMover(m)
end

-- Puts a mover's frame back to its module's default place (opts.reset).
function S.ResetMover(m)
    if not (m and m.opts.reset) or (InCombatLockdown and InCombatLockdown()) then return end
    touch(m)
    m.opts.reset()
    m:ShowCoords()
end

-- Cancel: every frame moved in this Unlock session goes back where it stood, and that place is
-- saved again. Commit forgets those places. Both clear the selection.
function S.MoversRestore()
    local H = hud()
    if type(H.heights) == "table" then
        for m, was in pairs(H.heights) do
            if isMover(m) and type(m.height) == "table" and type(was) == "table" then
                pcall(m.height.set, was[1])
                if m.ShowHeight then m:ShowHeight() end
            end
        end
    end
    H.heights = {}
    for m, at in pairs(H.touched) do
        if isMover(m) and type(at) == "table" then
            setPoint(m.frame, at)
            local save = type(m.opts) == "table" and m.opts.save
            if type(save) == "function" then
                local ok, err = pcall(save, at[1], at[3], at[4], at[5])
                if not ok and geterrorhandler then geterrorhandler()(err) end
            end
        end
    end
    H.touched = {}
    S.SelectMover(nil)
end

function S.MoversCommit()
    local H = hud()
    H.touched, H.heights = {}, {}
    S.SelectMover(nil)
end

-- The most a frame on the screen may be high (owner's request of 2026-12-13) ----------------------
-- A frame whose content can grow (a tracker of many rows) stops at a limit and its content scrolls
-- inside (S.HudScroll). The limit is the module's own saved setting: S.Mover's opts.height =
-- { get = function() return the limit end, set = function(h) (nil: back to its default) end,
-- min, max, step }. In the hub's Unlock mode the mover shows the limit as its outline, and a grip
-- under it sets it: drag it up or down, the mouse wheel steps it, a right click gives the default
-- back. Cancel puts the limit back with the place. Without the hub there is no Unlock mode, so the
-- module offers the same number in its own settings (a stepper shown while it stands alone).
S.HEIGHT_STEP = 10

local function heightOf(o)
    local ok, h = pcall(o.get)
    h = ok and tonumber(h)
    return h and math.floor(h + 0.5) or nil
end

-- The limit as the module would keep it: inside min..max and on a step.
function S.ClampHeight(o, h)
    h = tonumber(h)
    if not h or h ~= h then return nil end
    local step = tonumber(o.step) or S.HEIGHT_STEP
    h = math.floor(h / step + 0.5) * step
    local lo, hi = tonumber(o.min) or 120, tonumber(o.max) or 900
    return math.max(lo, math.min(hi, h))
end

local function touchHeight(m)
    local H = hud()
    if type(H.heights) ~= "table" then H.heights = {} end
    if H.heights[m] == nil then
        local o = m.height
        if type(o.saved) == "function" then
            local ok, h = pcall(o.saved)
            H.heights[m] = { ok and h or nil }
        else
            H.heights[m] = { heightOf(o) }
        end
    end
end

-- Sets the limit of a mover's frame (nil: the default) and shows it; nothing in combat.
function S.SetMoverHeight(m, h)
    if not (isMover(m) and type(m.height) == "table") or (InCombatLockdown and InCombatLockdown()) then return end
    touchHeight(m)
    if h ~= nil then h = S.ClampHeight(m.height, h) end
    pcall(m.height.set, h)
    m:ShowHeight()
end

function S.HeightGrip(m, o)
    m.height = o
    local f = m.frame
    local a = S.Accent()
    local g = CreateFrame("Button", nil, m)
    g:SetSize(84, 20)
    g:SetPoint("TOP", m, "BOTTOM", 0, -2)
    S.Box(g, a, a, S.R_SM)
    g.up = g:CreateTexture(nil, "OVERLAY")
    g.up:SetSize(12, 12)
    g.up:SetPoint("LEFT", 5, 1)
    g.up:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
    g.down = g:CreateTexture(nil, "OVERLAY")
    g.down:SetSize(12, 12)
    g.down:SetPoint("RIGHT", -5, -1)
    g.down:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    g.text = S.Text(g, 12, { 0.05, 0.05, 0.06, 1 })
    g.text:SetShadowColor(0, 0, 0, 0)
    g.text:SetPoint("CENTER")
    m.grip = g
    -- The outline runs from the frame's top down to the limit (or to its bottom when it is
    -- higher, which only a frame that does not keep its limit yet is).
    function m:ShowHeight()
        local h = heightOf(o)
        local fh = tonumber((f:GetHeight())) or 0
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", f, "TOPLEFT", -4, 4)
        self:SetPoint("TOPRIGHT", f, "TOPRIGHT", 4, 4)
        self:SetHeight(math.max(fh, h or fh) + 8)
        g.text:SetText(h and tostring(h) or "")
    end
    g:RegisterForClicks("RightButtonUp")
    g:SetScript("OnClick", function() S.SetMoverHeight(m, nil) end)
    if g.EnableMouseWheel then g:EnableMouseWheel(true) end
    g:SetScript("OnMouseWheel", function(_, delta)
        local h = heightOf(o)
        if h then S.SetMoverHeight(m, h + (delta > 0 and 1 or -1) * (tonumber(o.step) or S.HEIGHT_STEP)) end
    end)
    g:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not GetCursorPosition or (InCombatLockdown and InCombatLockdown()) then return end
        S.SelectMover(m)
        local _, y = GetCursorPosition()
        self.y0, self.h0 = tonumber(y), heightOf(o)
        if not (self.y0 and self.h0) then return end
        self:SetScript("OnUpdate", function(s)
            local _, cy = GetCursorPosition()
            local k = tonumber((f.GetEffectiveScale and f:GetEffectiveScale())) or 1
            cy = tonumber(cy)
            if cy and k > 0 then S.SetMoverHeight(m, s.h0 + (s.y0 - cy) / k) end
        end)
    end)
    g:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    g:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    g:SetScript("OnEnter", function(self)
        local tip = hud().heightTip
        if not (GameTooltip and type(tip) == "string") then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return g
end

-- A height limit kept in a module's own saved variables, for S.Mover's `height` and
-- S.HeightStepper: `db()` gives the saved table, `key` the field in it (nil: the default),
-- `changed()` lays the frame out again. o.get() is the limit, o.set(h) keeps it (nil: default).
function S.HeightLimit(db, key, default, min, max, changed)
    local o = { min = min or 120, max = max or 900 }
    function o.get()
        local t = db()
        local h = type(t) == "table" and tonumber(t[key])
        return h and S.ClampHeight(o, h) or default
    end
    -- what the save holds, nil for the default: what Cancel of the Unlock mode puts back
    function o.saved()
        local t = db()
        return type(t) == "table" and tonumber(t[key]) or nil
    end
    function o.set(h)
        local t = db()
        if type(t) == "table" then t[key] = h ~= nil and S.ClampHeight(o, h) or nil end
        if changed then changed() end
    end
    return o
end

-- The same limit as a setting of the module's own window, for a module that stands alone (no hub,
-- so no Unlock mode): a stepper over the limit's get and set.
function S.HeightStepper(parent, o)
    return S.Stepper(parent, function() return heightOf(o) end, function(v)
        local h = S.ClampHeight(o, v)
        if h then pcall(o.set, h) end
    end, 2 * (o.step or S.HEIGHT_STEP), o.min or 120, o.max or 900, nil, 120)
end

-- A list that scrolls inside a frame of the screen: a window that clips (sc.clip, placed by the
-- caller), a sheet the rows lie on (sc.sheet, its rows placed from its top down), a thin bar at
-- the right edge, and the mouse wheel on the window and on what sc:Wheel(frame) adds.
-- sc:Layout(all, room) shows `room` of a sheet `all` high and returns the height it shows;
-- sc:Scroll(px) moves it, sc:Reveal(top, bottom) brings that part of the sheet into view,
-- sc:Top() back to the top. opts.secure: the sheet holds secure buttons, so it never moves in
-- a fight. opts.step: one notch of the wheel in pixels; opts.changed: called after a move.
function S.HudScroll(parent, opts)
    opts = opts or {}
    local sc = { offset = 0, all = 0, room = 0, max = 0 }
    local clip = CreateFrame("Frame", nil, parent)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local sheet = CreateFrame("Frame", nil, clip)
    sheet:SetPoint("TOPLEFT")
    sheet:SetPoint("TOPRIGHT")
    sheet:SetHeight(1)
    local bar = S.Divider(parent, S.Accent())
    bar:SetWidth(2)
    bar:Hide()
    sc.clip, sc.sheet, sc.bar = clip, sheet, bar
    local function still() return opts.secure and InCombatLockdown and InCombatLockdown() end
    local function place()
        sheet:ClearAllPoints()
        sheet:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, sc.offset)
        sheet:SetPoint("TOPRIGHT", clip, "TOPRIGHT", 0, sc.offset)
        local paged = sc.max > 0
        bar:SetShown(paged)
        if paged then
            local h = math.max(16, sc.room * sc.room / sc.all)
            bar:ClearAllPoints()
            bar:SetPoint("TOPRIGHT", clip, "TOPRIGHT", -1, -((sc.room - h) * sc.offset / sc.max))
            bar:SetHeight(h)
        end
    end
    function sc:Layout(all, room)
        all, room = math.max(0, tonumber(all) or 0), tonumber(room)
        if not room or room <= 0 or room > all then room = all end
        if still() then return self.room end
        self.all, self.room = all, room
        self.max = math.max(0, all - room)
        self.offset = math.max(0, math.min(self.offset, self.max))
        clip:SetHeight(math.max(1, room))
        sheet:SetHeight(math.max(1, all))
        place()
        return room
    end
    function sc:Scroll(px)
        if still() then return end
        local was = self.offset
        self.offset = math.max(0, math.min(self.offset + (tonumber(px) or 0), self.max))
        if self.offset ~= was then
            place()
            if opts.changed then opts.changed(self) end
        end
    end
    function sc:Reveal(top, bottom)
        top, bottom = tonumber(top), tonumber(bottom) or tonumber(top)
        if not top or still() then return end
        if top < self.offset then self:Scroll(top - self.offset)
        elseif bottom > self.offset + self.room then self:Scroll(math.min(top, bottom - self.room) - self.offset) end
    end
    function sc:Top() self:Scroll(-self.offset) end
    -- Whether a part of the sheet (top, bottom) shows at all.
    function sc:Seen(top, bottom) return bottom > self.offset and top < self.offset + self.room end
    function sc:Wheel(f)
        if f.EnableMouseWheel then f:EnableMouseWheel(true) end
        f:SetScript("OnMouseWheel", function(_, delta)
            sc:Scroll((delta > 0 and -1 or 1) * (tonumber(opts.step) or 40))
        end)
    end
    sc:Wheel(clip)
    return sc
end

-- The notices' place for the stack: { x, y } of the first card's top middle, in screen units from
-- the top middle of the screen, read from a frame placed there (the hub's sample notice).
function S.ToastPlace(f)
    local l, r, t = tonumber((f:GetLeft())), tonumber((f:GetRight())), tonumber((f:GetTop()))
    local w, h = tonumber((UIParent:GetWidth())), tonumber((UIParent:GetHeight()))
    if not (l and r and t and w and h) then return nil end
    local k = ratio(f)
    return { math.floor((l + r) / 2 * k - w / 2 + 0.5), math.floor(t * k - h + 0.5) }
end

---- The Gulli block in game tooltips ---------------------------------------------

-- Every Gulli module writes its tooltip lines through here, so a game tooltip gets one block
-- in one look: a gold line above it, a faint line between its groups, a game icon on the first
-- line of a group. A module gives a provider; one shared hook asks them all and draws once.
-- The groups in the order they show; a new kind of line joins one of them or gets a key here.
-- "enchant" stands last and apart (a gold line, a big icon), so a player finds it at a glance.
S.TIP_GROUPS = { "state", "quest", "stock", "price", "craft", "source", "note", "id", "enchant" }
-- The groups that start under a gold line of their own instead of a faint one.
S.TIP_STRONG = { enchant = true }
-- The modules in the order their lines stand inside a group; any other comes after, by name.
S.TIP_ORDER = { "Tooltip", "QuestCleaner", "Junk", "PartyQuests", "CraftProfit", "CraftsmansWrit", "Attune", "BuffAdvisor", "Gathering",
                "MyBisList", "Appearances", "Chores", "BagSpace" }
local TIP_V = 4
local TIP_RULE, TIP_RULE_FAINT = { 1, 0.82, 0, 0.34 }, { 1, 0.925, 0.784, 0.13 }
-- An empty picture as wide as an icon (a clear corner of a game texture), for lines under one.
local TIP_BLANK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0:0:0:0:64:64:0:2:0:2|t "
-- A big icon (`big` on a line) is this high, and the lines under it keep clear of it.
S.TIP_BIG = 20
local TIP_BLANK_BIG = "|TInterface\\RaidFrame\\ReadyCheck-Ready:" .. S.TIP_BIG .. ":" .. S.TIP_BIG .. ":0:0:64:64:0:2:0:2|t "

local function tipState()
    GulliHUD = GulliHUD or {}
    local T = GulliHUD.tip
    if not T then
        T = { fns = { item = {}, unit = {}, spell = {} }, rules = setmetatable({}, { __mode = "k" }) }
        GulliHUD.tip = T
    end
    return T
end

-- A small game icon in a tooltip line, as high as the text. Item and spell icons lose their
-- frame; other pictures (the quest mark, the map's auctioneer) are shown whole.
function S.TipIcon(path, size)
    if not path then return "" end
    size = size or 0
    if tostring(path):lower():find("interface\\icons\\", 1, true) or type(path) == "number" then
        return "|T" .. path .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t "
    end
    return "|T" .. path .. ":" .. size .. "|t "
end

-- The first letter as a capital, so a module's short phrase can start a line.
function S.Cap(text)
    if type(text) ~= "string" or text == "" then return text end
    local n = 1
    local b = text:byte(1)
    if b >= 240 then n = 4 elseif b >= 224 then n = 3 elseif b >= 192 then n = 2 end
    return S.Upper(text:sub(1, n)) .. text:sub(n + 1)
end

-- The lines of every provider as one list in drawing order. A line is { group, left, right,
-- color, rcolor, icon, sub, tag, unless, wrap }: `sub` stands under the line with the icon (and
-- shows its own icon only when it leads its group), and a line with `unless` is left out when
-- another line carries that `tag` (it would repeat it).
-- The providers of a kind in their order, sorted when one is added (S.TipProvider, or an older
-- copy of the skin writing T.fns itself: the table tells), never on a show. Kept per copy, since
-- each copy has its own S.TIP_ORDER.
local tipSorted = setmetatable({}, { __mode = "k" })
local function tipWatch(T, kind)
    local fns = T.fns[kind]
    if type(fns) ~= "table" then return nil end
    if not getmetatable(fns) then
        setmetatable(fns, { __newindex = function(t, k, v)
            rawset(t, k, v)
            T.gen = (tonumber(T.gen) or 0) + 1
        end })
    end
    return fns
end
local function tipOrder(T, kind)
    local fns = tipWatch(T, kind)
    if not fns then return nil end
    local mine = tipSorted[T]
    if not mine then mine = {}; tipSorted[T] = mine end
    local gen = tonumber(T.gen) or 0
    local c = mine[kind]
    if c and c.gen == gen and c.fns == fns then return c.keys end
    local keys = {}
    for k in pairs(fns) do keys[#keys + 1] = k end
    local rank = {}
    for i, k in ipairs(S.TIP_ORDER) do rank[k] = i end
    table.sort(keys, function(x, y)
        local i, j = rank[x] or 99, rank[y] or 99
        if i ~= j then return i < j end
        return tostring(x) < tostring(y)
    end)
    mine[kind] = { gen = gen, fns = fns, keys = keys }
    return keys
end
-- Buffers for one show, emptied each time: a tooltip comes up many times a second over bags.
local tipAll, tipTags = {}, {}
function S.TipCollect(kind, ...)
    local T = tipState()
    local keys = tipOrder(T, kind)
    local out = {}
    if not keys then return out end
    local fns = T.fns[kind]
    local all, tags = tipAll, tipTags
    for i = #all, 1, -1 do all[i] = nil end
    for k in pairs(tags) do tags[k] = nil end
    for _, k in ipairs(keys) do
        local fn = fns[k]
        if fn then
            local ok, lines = pcall(fn, ...)
            if ok then
                if type(lines) == "table" then
                    for _, l in ipairs(lines) do
                        if type(l) == "table" then
                            all[#all + 1] = l
                            if l.tag then tags[l.tag] = true end
                        end
                    end
                end
            elseif geterrorhandler then
                geterrorhandler()(lines)
            end
        end
    end
    for _, g in ipairs(S.TIP_GROUPS) do
        for _, l in ipairs(all) do
            if (l.group or "note") == g and not (l.unless and tags[l.unless]) then out[#out + 1] = l end
        end
    end
    for i = #all, 1, -1 do all[i] = nil end
    return out
end

local function tipRule(T, tt, line, faint)
    local name = tt.GetName and tt:GetName()
    local fs = name and _G[name .. "TextLeft" .. line]
    if not fs or line < 2 or not tt.CreateTexture then return end
    local pool = T.rules[tt]
    if not pool then
        pool = { n = 0 }
        T.rules[tt] = pool
        if tt.HookScript then
            tt:HookScript("OnTooltipCleared", function(self)
                local p = GulliHUD.tip.rules[self]
                if not p then return end
                for i = 1, #p do p[i]:Hide() end
                p.n = 0
            end)
        end
    end
    pool.n = pool.n + 1
    local t = pool[pool.n]
    if not t then
        t = tt:CreateTexture(nil, "ARTWORK")
        t:SetHeight(1)
        pool[pool.n] = t
    end
    local c = faint and TIP_RULE_FAINT or TIP_RULE
    t:SetColorTexture(c[1], c[2], c[3], c[4])
    t:ClearAllPoints()
    -- A faint line starts after the icon, so the block does not read as a table.
    t:SetPoint("BOTTOMLEFT", fs, "TOPLEFT", faint and 18 or 0, faint and 1 or 2)
    t:SetPoint("RIGHT", tt, "RIGHT", -10, 0)
    t:Show()
end

-- Draws the block on a tooltip. Returns the number of lines added.
function S.TipDraw(tt, lines)
    if not tt or #lines == 0 then return 0 end
    local T = tipState()
    local at = (tt.NumLines and tt:NumLines() or 0) + 1
    local first, group = at, nil
    for _, l in ipairs(lines) do
        local g = l.group or "note"
        local c, r = l.color or S.TEXT, l.rcolor or S.TEXT
        -- A line under another keeps its icon only when it turns out to lead its group.
        local icon = l.icon and (not l.sub or g ~= group) and S.TipIcon(l.icon, l.big and S.TIP_BIG or nil)
        local blank = l.big and TIP_BLANK_BIG or TIP_BLANK
        local left = (icon or (l.sub and blank or "")) .. tostring(l.left or "")
        if l.right ~= nil and l.right ~= "" and tt.AddDoubleLine then
            tt:AddDoubleLine(left, tostring(l.right), c[1], c[2], c[3], r[1], r[2], r[3])
        elseif tt.AddLine then
            tt:AddLine(left, c[1], c[2], c[3], l.wrap and true or false)
        end
        if g ~= group then
            -- The ids are a footnote of the group above, not a group of their own.
            if at == first or S.TIP_STRONG[g] then tipRule(T, tt, at, false)
            elseif g ~= "id" then tipRule(T, tt, at, true) end
            group = g
        end
        at = at + 1
    end
    if tt.Show then tt:Show() end
    return #lines
end

local function tipRun(kind, tt, ...)
    if not tt or (tt.IsForbidden and tt:IsForbidden()) then return end
    local n = select("#", ...)
    local args = { ... }
    args[n + 1] = tt
    return S.TipDraw(tt, S.TipCollect(kind, unpack(args, 1, n + 1)))
end

-- World objects (a herb, a vein, a chest): a hook of its own, since an older copy of the skin set
-- T.hooked without it.
local function tipHookObject(T)
    local K = Enum and Enum.TooltipDataType
    if T.hookedObject or not (K and K.Object and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then return end
    T.hookedObject = true
    TooltipDataProcessor.AddTooltipPostCall(K.Object, function(tt, data)
        if not data then return end
        local first = data.lines and data.lines[1]
        GulliHUD.tip.run("object", tt, data.guid, first and first.leftText)
    end)
end

local function tipHook(T)
    if T.hooked then return end
    T.hooked = true
    local function run(kind, ...) return GulliHUD.tip.run(kind, ...) end
    local function unitOf(tt)
        if not tt.GetUnit then return nil end
        local ok, _, unit = pcall(tt.GetUnit, tt)
        return ok and unit or nil
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        local K = Enum.TooltipDataType
        TooltipDataProcessor.AddTooltipPostCall(K.Item, function(tt, data)
            if data then run("item", tt, data.id) end
        end)
        TooltipDataProcessor.AddTooltipPostCall(K.Unit, function(tt, data)
            if not data then return end
            local first = data.lines and data.lines[1]
            run("unit", tt, data.guid, first and first.leftText, unitOf(tt))
        end)
        for _, kind in ipairs({ "Spell", "UnitAura" }) do
            if K[kind] then
                TooltipDataProcessor.AddTooltipPostCall(K[kind], function(tt, data)
                    if data then run("spell", tt, data.id) end
                end)
            end
        end
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            local _, link = tt:GetItem()
            local id = link and tonumber(link:match("item:(%d+)"))
            if id then run("item", tt, id) end
        end)
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
            local name, unit = tt:GetUnit()
            -- The unit comes from the tooltip; a provider checks it for secrets before use.
            local ok, guid = pcall(UnitGUID, unit)
            run("unit", tt, ok and guid or nil, name, unit)
        end)
        GameTooltip:HookScript("OnTooltipSetSpell", function(tt)
            local _, id = tt:GetSpell()
            if id then run("spell", tt, id) end
        end)
    end
end

-- A module's lines for a kind of tooltip ("item", "unit", "spell" or "object"). fn gets (itemID,
-- tooltip), (guid, name, unit, tooltip), (spellID, tooltip) or (guid, name, tooltip) and returns its
-- lines or nil; the name, the guid and the unit of another unit, and an object's, can be secret
-- values, which fn must check before use.
function S.TipProvider(kind, key, fn)
    local T = tipState()
    T.fns[kind] = T.fns[kind] or {}
    tipWatch(T, kind)
    T.fns[kind][key] = fn
    T.gen = (tonumber(T.gen) or 0) + 1
    -- The newest copy of the skin draws for every module.
    if (T.v or 0) < TIP_V then T.v, T.run = TIP_V, tipRun end
    tipHook(T)
    if kind == "object" then tipHookObject(T) end
end

-- Side tabs ------------------------------------------------------------------------------------
--
-- One place beside the auction house (or a vendor's window) for every module that has work there. A module gives its
-- window with S.SideAdd and asks for it with S.SideOpen(key) when it has something to do at the
-- auction house; S.SideClose(key) takes it away. One window: it stands there as it is. Two or
-- more: only one shows, and a strip of tabs like a browser's lies over its header (icon, name,
-- a badge with what is left to do). The tab chosen last is remembered. The state is shared by
-- every copy of the skin (GulliHUD.side); the newest copy lays it out.
local SIDE_V = 4
local SIDE_GAP = 8
local SIDE_TAB_H = S.HEADER_H - 8

local function sideState()
    GulliHUD = GulliHUD or {}
    local T = GulliHUD.side
    if not T then
        T = { tabs = {}, open = {}, shown = {}, hooked = setmetatable({}, { __mode = "k" }) }
        GulliHUD.side = T
    end
    return T
end

-- The open tabs in their order; a window that sits in the hub has no tab.
local function sideList(T)
    local list = {}
    for key in pairs(T.open) do
        local t = T.tabs[key]
        local w = t and t.window and t.window()
        if w and not w.docked then list[#list + 1] = t end
    end
    table.sort(list, function(a, b)
        if (a.order or 50) ~= (b.order or 50) then return (a.order or 50) < (b.order or 50) end
        return a.key < b.key
    end)
    return list
end

local function sideSaved() return GulliToolkitDB and GulliToolkitDB.sideTab or nil end
local function sidePick(T, key)
    T.current, T.last, T.auto = key, key, false
    if GulliToolkitDB then GulliToolkitDB.sideTab = key end
end

local function sideText(v) if type(v) == "function" then return v() end return v end

local function sideTab(strip)
    local b = CreateFrame("Button", nil, strip)
    b:SetHeight(SIDE_TAB_H)
    S.Box(b, S.CLEAR, S.CLEAR, S.R_MD, "top")
    b.icon = S.IconBox(b, 24)
    b.icon:SetPoint("LEFT", 10, 0)
    b.name = S.Text(b, 16, S.MUTED, nil, "title")
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.name:SetWordWrap(false)
    b.name:SetJustifyH("LEFT")
    -- what is left to do there: a gold pill with a dark number
    b.badge = CreateFrame("Frame", nil, b)
    b.badge:SetHeight(18)
    S.Box(b.badge, S.GOLD, S.GOLD, 9)
    b.badge.text = S.Text(b.badge, 12, S.SIDE, nil, "bold")
    b.badge.text:SetPoint("CENTER")
    b.badge:SetPoint("LEFT", b.name, "RIGHT", 8, 0)
    b:SetScript("OnEnter", function(self)
        if not self.on then S.Fill(self, S.SURFACE) end
        if self.cut and GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.full or "", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.on then S.Fill(self, S.CLEAR) end
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end

local function sideStrip(T)
    if T.strip and T.stripV == SIDE_V then return T.strip end
    if T.strip then T.strip:Hide() end
    local strip = CreateFrame("Frame", nil, UIParent)
    S.Box(strip, S.HEAD, S.CLEAR, S.R_XL - 1, "top")
    strip:EnableMouse(true)
    local line = S.Divider(strip, S.HEAD_LINE)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    strip.tabs = {}
    strip.close = closeButton(strip, function() T.closeAll(T) end)
    strip.close:SetPoint("RIGHT", -8, 0)
    strip:Hide()
    T.strip, T.stripV = strip, SIDE_V
    return strip
end

-- The tabs' texts, badges and widths; names give way together when the strip is too narrow.
local function sideDraw(T, list, w)
    local strip = sideStrip(T)
    local bar = w.bar or w
    strip:SetParent(bar)
    strip:ClearAllPoints()
    strip:SetAllPoints(bar)
    strip:SetFrameLevel((tonumber((bar:GetFrameLevel())) or 1) + 20)
    -- dragging the strip moves the window under it, like its header does
    strip:RegisterForDrag("LeftButton")
    strip:SetScript("OnDragStart", function() if w.StartMoving and not w.docked then w:StartMoving() end end)
    strip:SetScript("OnDragStop", function() if w.StopMovingOrSizing then w:StopMovingOrSizing() end end)
    local room = (tonumber((w:GetWidth())) or S.NARROW_W) - 10 - 44
    local fixed, names = 0, 0
    for i, t in ipairs(list) do
        local b = strip.tabs[i] or sideTab(strip)
        strip.tabs[i] = b
        b.key, b.on = t.key, t.key == T.current
        b.full = shortTitle(tostring(sideText(t.title) or t.key))
        b.icon:SetIcon(sideText(t.icon))
        b.name:SetWidth(0)
        b.name:SetText(b.full)
        local c = b.on and S.GOLD or S.MUTED
        b.name:SetTextColor(c[1], c[2], c[3], 1)
        local n = t.badge and t.badge()
        local count = (type(n) == "number" and n > 0) and n or false
        b.count = count
        b.badge:SetShown(count ~= false)
        b.badge.text:SetText(count and tostring(count) or "")
        b.badgeW = count and math.max(18, math.floor(strw(b.badge.text) + 14)) or 0
        b.badge:SetWidth(math.max(18, b.badgeW))
        b.nameW = math.ceil(strw(b.name))
        b.fixedW = 10 + 24 + 8 + (count and (8 + b.badgeW) or 0) + 12
        fixed, names = fixed + b.fixedW + 4, names + b.nameW
        S.Fill(b, b.on and S.BG or S.CLEAR)
        S.SetBorder(b, b.on and S.HEAD_LINE or S.CLEAR)
        b:SetScript("OnClick", function(self) T.pick(T, self.key) end)
    end
    local cut = names > 0 and math.min(1, math.max(0.2, (room - fixed) / names)) or 1
    local x = 10
    for i = 1, #list do
        local b = strip.tabs[i]
        local nw = math.floor(b.nameW * cut)
        b.cut = cut < 1
        b.name:SetWidth(b.cut and nw or 0)
        b:SetWidth(b.fixedW + (b.cut and nw or b.nameW))
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", x, 0)
        b:Show()
        x = x + b.fixedW + (b.cut and nw or b.nameW) + 4
    end
    for i = #list + 1, #strip.tabs do strip.tabs[i]:Hide() end
    strip:Show()
end

-- Shows the chosen tab's window beside the auction house and hides the others.
local function sideLayout(T)
    local list = sideList(T)
    local keys = {}
    for _, t in ipairs(list) do keys[t.key] = t end
    -- the tab chosen last comes up as soon as it is there, until the player picks one this visit
    local saved = sideSaved() or T.last
    if not keys[T.current] or (T.auto and saved and keys[saved]) then
        T.current = (saved and keys[saved] and saved) or (list[1] and list[1].key) or nil
        T.auto = true
    end
    T.switching = true
    for key, t in pairs(T.tabs) do
        local w = T.shown[key] and t.window and t.window()
        if w and key ~= T.current then
            T.shown[key] = nil
            if not w.docked then w:Hide() end
        end
    end
    local cur = T.current and keys[T.current]
    local w = cur and cur.window()
    if w then
        if not T.hooked[w] then
            T.hooked[w] = true
            -- closed by the player (its cross, its slash command, Escape): its tab goes
            w:HookScript("OnHide", function()
                local S2 = GulliHUD and GulliHUD.side
                if not S2 or S2.switching or not S2.open[cur.key] or S2.current ~= cur.key then return end
                S2.open[cur.key], S2.shown[cur.key] = nil, nil
                if cur.closed then cur.closed() end
                S2.layout(S2)
            end)
        end
        -- beside the auction house, or beside a vendor's window when only that is open
        local ah = AuctionHouseFrame or AuctionFrame
        local shownAH = ah and ah.IsShown and ah:IsShown()
        local vendor = MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() and MerchantFrame
        if not shownAH and vendor then ah = vendor end
        -- Every window of this place has one size, so the tabs stand still when it changes: no
        -- opening motion (it would carry the strip along) and the same scale for each; on a
        -- small screen that scale fits the room beside the game's window (S.PlaceBeside).
        local was = T.shown[cur.key]
        T.shown[cur.key] = true
        rawset(w, "quietShow", true)
        w:Show()
        rawset(w, "quietShow", false)
        if ah then
            S.PlaceBeside(w, ah, SIDE_GAP, S.NARROW_W, S.DOCK_H)
        elseif not was then
            S.ApplyScale(w, S.FitScale(S.NARROW_W, S.DOCK_H))
        end
        if not was and w.Raise then w:Raise() end
    end
    T.switching = false
    if w and #list > 1 then sideDraw(T, list, w)
    elseif T.strip then T.strip:Hide() end
end

local function sideImpl(T)
    if (T.v or 0) >= SIDE_V then return end
    T.v, T.layout = SIDE_V, sideLayout
    T.pick = function(t, key)
        if not t.open[key] then return end
        sidePick(t, key)
        t.layout(t)
        local tab = t.tabs[key]
        if tab and tab.picked then tab.picked() end
    end
    T.closeAll = function(t)
        for key, tab in pairs(t.tabs) do
            if t.open[key] then
                t.open[key] = nil
                if tab.closed then tab.closed() end
            end
        end
        t.layout(t)
    end
end

-- A module's place beside the auction house: o = { key, order, title, icon (texts or functions),
-- window = function() return its S.Window end, badge = function() return what is left to do
-- (a number, nil or 0 for none) end, picked = function() end (its tab was chosen), closed =
-- function() end (the player closed it) }.
function S.SideAdd(o)
    local T = sideState()
    sideImpl(T)
    T.tabs[o.key] = o
end

-- Asks for the module's tab (it has work at the auction house). pick: choose it too.
function S.SideOpen(key, pick)
    local T = sideState()
    sideImpl(T)
    if not T.tabs[key] then return false end
    T.open[key] = true
    if pick then sidePick(T, key) end
    T.layout(T)
    return T.current == key
end

-- Takes the module's tab away (nothing left to do, the auction house closed); nil: every tab.
function S.SideClose(key)
    local T = sideState()
    sideImpl(T)
    if key then T.open[key] = nil else T.open = {} end
    T.layout(T)
end

-- Is the module's tab open, and is it the one that shows.
function S.SideIs(key)
    local T = sideState()
    return T.open[key] == true, T.current == key and T.open[key] == true
end

-- The badges and names changed: draws the strip again, when there is one.
function S.SideRefresh()
    local T = sideState()
    if not T.strip or not T.strip:IsShown() or not T.current then return end
    sideImpl(T)
    local list = sideList(T)
    local cur = T.tabs[T.current]
    local w = cur and cur.window and cur.window()
    if w and #list > 1 then sideDraw(T, list, w) end
end

---- Closing with a place ------------------------------------------------------------------

-- A window that opens at a place (the mailbox, the auction house, a vendor, the bank, a
-- trainer) closes with it. Walking away closes the game's window through the interaction
-- manager, and the client does not always send the place's own _CLOSED event then, so each of
-- three signals counts: that event, PLAYER_INTERACTION_MANAGER_FRAME_HIDE of the place's kind,
-- and the OnHide of the game's own frame. fn runs once per visit, whichever comes first.
S.PLACES = {
    mail = { open = "MAIL_SHOW", close = "MAIL_CLOSED", kind = "MailInfo", id = 17, frames = { "MailFrame" } },
    auction = { open = "AUCTION_HOUSE_SHOW", close = "AUCTION_HOUSE_CLOSED", kind = "Auctioneer", id = 21,
                frames = { "AuctionHouseFrame", "AuctionFrame" } },
    merchant = { open = "MERCHANT_SHOW", close = "MERCHANT_CLOSED", kind = "Merchant", id = 5, frames = { "MerchantFrame" } },
    bank = { open = "BANKFRAME_OPENED", close = "BANKFRAME_CLOSED", kind = "Banker", id = 8, frames = { "BankFrame" } },
    trainer = { open = "TRAINER_SHOW", close = "TRAINER_CLOSED", kind = "Trainer", id = 7, frames = { "ClassTrainerFrame" } },
}

local function safeEvent(f, e)
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(e) then return end
    pcall(f.RegisterEvent, f, e)
end

-- The interaction type of a place, as the client numbers it.
function S.PlaceKind(place)
    local p = S.PLACES[place]
    if not p then return nil end
    local E = Enum and Enum.PlayerInteractionType
    return (E and E[p.kind]) or p.id
end

-- Runs fn(place) when the place closes, once per visit. Returns false for an unknown place.
function S.ClosesWith(place, fn)
    local p = S.PLACES[place]
    if not p or type(fn) ~= "function" then return false end
    local f = CreateFrame("Frame")
    local open = false -- a visit starts with the place's open event or the interaction's show
    local hooked = {}
    local function close()
        if not open then return end
        open = false
        fn(place)
    end
    local function hook()
        for _, name in ipairs(p.frames) do
            local g = _G[name]
            if g and not hooked[g] and g.HookScript then
                hooked[g] = true
                g:HookScript("OnHide", close)
            end
        end
    end
    safeEvent(f, p.open)
    safeEvent(f, p.close)
    safeEvent(f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    safeEvent(f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    f:SetScript("OnEvent", function(_, event, kind)
        if event == p.open or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and kind == S.PlaceKind(place)) then
            open = true
            hook()
            -- a window the game loads on demand (the auction house) exists a moment later
            if C_Timer and C_Timer.After then C_Timer.After(0, hook) end
        elseif event == p.close or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and kind == S.PlaceKind(place)) then
            close()
        end
    end)
    hook()
    return true
end

---- The auction house's query gate ------------------------------------------------------

-- The auction house answers one query at a time and drops a query sent while it still works on
-- another one. When the window opens, the game asks for the player's favorites (the list shows a
-- spinner until they come), and on the first visit also for the player's bids. A search of ours
-- sent in that moment takes the place of the game's own, and its list keeps spinning until the
-- player walks away and comes back. So every search an addon starts by itself waits for
-- S.AuctionReady(): the game's favorites came (or S.AH_FAV_WAIT passed), no query of the player,
-- the game or another addon was sent in the last S.AH_QUIET seconds, and the client's throttle
-- is ready. Our own queries go through S.AuctionSend, so they never make the others wait. The
-- state is shared by every copy of the skin (GulliHUD.ahGate<V>); the first copy that watches
-- builds its one frame and hooks the game's query calls once.
S.AH_QUIET = 3     -- seconds after a query somebody else sent
S.AH_FAV_WAIT = 8  -- seconds the favorites may take before ours go on anyway
S.AH_RETRY = 0.5   -- seconds between two looks of a search that waits
S.AH_LATER_MAX = 30 -- seconds a waiting task waits before it is dropped
local AHGATE_V = 1
local AH_QUERIES = { "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "SearchForFavorites",
                     "RequestMoreBrowseResults", "RequestMoreCommoditySearchResults",
                     "RequestMoreItemSearchResults", "QueryOwnedAuctions", "QueryBids" }

local function ahNow() return GetTime and GetTime() or 0 end

local function ahGate(make)
    local H = hudState()
    local key = "ahGate" .. AHGATE_V
    local T = H[key]
    if type(T) ~= "table" and make then
        T = { open = false, openAt = 0, fav = false, answered = false, quietUntil = 0, ours = false, later = {} }
        H[key] = T
    end
    return type(T) == "table" and T or nil
end

local function ahStart(T)
    T.open, T.openAt, T.answered = true, ahNow(), false
    local A = C_AuctionHouse
    local ok, fav = false, false
    if A and A.HasFavorites then ok, fav = pcall(A.HasFavorites) end
    T.fav = ok and fav == true
end

-- Builds the gate once (a frame and the hooks); a module that searches by itself calls it when
-- it loads.
function S.AuctionWatch()
    local T = ahGate(true)
    if T.frame or not CreateFrame then return end
    local f = CreateFrame("Frame")
    T.frame = f
    safeEvent(f, "AUCTION_HOUSE_SHOW")
    safeEvent(f, "AUCTION_HOUSE_CLOSED")
    safeEvent(f, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    safeEvent(f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    f:SetScript("OnEvent", function(_, event, kind)
        if event == "AUCTION_HOUSE_SHOW" then
            -- a look after the last visit may have opened the gate: only one of this very moment counts
            if not T.open or ahNow() - (T.openAt or 0) > 1 then ahStart(T) end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            T.answered = true
        elseif event == "AUCTION_HOUSE_CLOSED"
            or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and kind == S.PlaceKind("auction")) then
            T.open, T.later = false, {}
        end
    end)
    local A = C_AuctionHouse
    if A and hooksecurefunc then
        for _, name in ipairs(AH_QUERIES) do
            if type(A[name]) == "function" then
                pcall(hooksecurefunc, A, name, function()
                    if not T.ours then T.quietUntil = ahNow() + S.AH_QUIET end
                end)
            end
        end
    end
end

-- True when an addon may send a query of its own now (see above). A module asks only while the
-- auction house is open; the first look of a visit starts it, when the open event has not yet
-- come to the gate's frame.
function S.AuctionReady()
    local T = ahGate(false)
    if not T then return true end
    if not T.open then ahStart(T) end
    local now = ahNow()
    if now < (T.quietUntil or 0) then return false end
    if T.fav and not T.answered and now < T.openAt + S.AH_FAV_WAIT then return false end
    local A = C_AuctionHouse
    if A and A.IsThrottledMessageSystemReady then
        local ok, ready = pcall(A.IsThrottledMessageSystemReady)
        if ok and ready == false then return false end
    end
    return true
end

-- Sends one of our own queries: fn(...) in a pcall, which the hooks do not count as somebody
-- else's. Returns what pcall returns.
local function ahSent(T, ...)
    T.ours = false
    return ...
end
function S.AuctionSend(fn, ...)
    local T = ahGate(true)
    T.ours = true
    return ahSent(T, pcall(fn, ...))
end

-- Runs fn once the gate is open, looking again every S.AH_RETRY seconds while the auction house
-- stays open; the last fn of a key wins, and a task that waited S.AH_LATER_MAX is dropped.
function S.AuctionLater(key, fn)
    local T = ahGate(true)
    if S.AuctionReady() then T.later[key] = nil; return fn() end
    local first = T.later[key] == nil
    T.later[key] = { fn = fn, at = ahNow() }
    if not first or not (C_Timer and C_Timer.After) then return end
    local function look()
        local job = T.later[key]
        if not job or not T.open then T.later[key] = nil; return end
        if ahNow() - job.at > S.AH_LATER_MAX then T.later[key] = nil; return end
        if S.AuctionReady() then
            T.later[key] = nil
            return job.fn()
        end
        C_Timer.After(S.AH_RETRY, look)
    end
    C_Timer.After(S.AH_RETRY, look)
end

---- Keys on every keyboard layout ------------------------------------------------

-- The game names a key by the letter the layout gives it: the "]" key is "Ъ" on a Russian
-- layout, so a binding made on one layout does nothing on the other. Each Cyrillic letter
-- names its key on a US keyboard; Latin letters that other layouts move (Y and Z on German)
-- cannot be told apart, so only letters outside ASCII get a second name.
local LAYOUT_KEYS = {
    ["Q"] = "Йй", ["W"] = "Цц", ["E"] = "Уу", ["R"] = "Кк", ["T"] = "Ее", ["Y"] = "Нн",
    ["U"] = "Гг", ["I"] = "Шш", ["O"] = "ЩщЎў", ["P"] = "Зз", ["["] = "Хх", ["]"] = "ЪъЇї",
    ["A"] = "Фф", ["S"] = "ЫыІі", ["D"] = "Вв", ["F"] = "Аа", ["G"] = "Пп", ["H"] = "Рр",
    ["J"] = "Оо", ["K"] = "Лл", ["L"] = "Дд", [";"] = "Жж", ["'"] = "ЭэЄє", ["Z"] = "Яя",
    ["X"] = "Чч", ["C"] = "Сс", ["V"] = "Мм", ["B"] = "Ии", ["N"] = "Тт", ["M"] = "Ьь",
    [","] = "Бб", ["."] = "Юю", ["`"] = "Ёё",
}
local KEY_ALIASES, KEY_BASE = {}, {}
for us, letters in pairs(LAYOUT_KEYS) do
    local list = {}
    for ch in letters:gmatch("[\192-\255][\128-\191]*") do
        if not KEY_BASE[ch] then
            KEY_BASE[ch] = us
            list[#list + 1] = ch
        end
    end
    KEY_ALIASES[us] = list
end
S.KEY_ALIASES = KEY_ALIASES

-- "CTRL-SHIFT-Ъ" -> "CTRL-SHIFT-", "Ъ"
local function splitKey(key)
    local mods, rest = "", key
    while true do
        local m, word, r = rest:match("^((%u+)%-)(.+)$")
        if not m then break end
        if word ~= "ALT" and word ~= "CTRL" and word ~= "SHIFT" and word ~= "META" then break end
        mods, rest = mods .. m, r
    end
    return mods, rest
end

-- The key as a US keyboard names it: "CTRL-Ъ" -> "CTRL-]". Other keys stay as they are.
function S.KeyBase(key)
    if type(key) ~= "string" or key == "" then return key end
    local mods, k = splitKey(key)
    return mods .. (KEY_BASE[k] or k)
end

-- Every name of the same physical key: the US one first, then its letters on other layouts.
function S.KeyVariants(key)
    if type(key) ~= "string" or key == "" then return {} end
    local mods, k = splitKey(S.KeyBase(key))
    local out = { mods .. k }
    for _, ch in ipairs(KEY_ALIASES[k] or {}) do out[#out + 1] = mods .. ch end
    return out
end

-- SetOverrideBindingClick for a key on every layout. The extra names never stop the first one.
function S.BindKey(owner, priority, key, button, mouse)
    if not SetOverrideBindingClick then return end
    for i, k in ipairs(S.KeyVariants(key)) do
        if i == 1 then SetOverrideBindingClick(owner, priority, k, button, mouse)
        else pcall(SetOverrideBindingClick, owner, priority, k, button, mouse) end
    end
end

---- Minimap buttons ---------------------------------------------------------------
-- A round button on the minimap's edge, the same for the hub and for a module alone.
-- o: name, icon, click(self, mouseButton), drag(angle) while the player drags it around the
-- minimap, tip() -> { { title = text } or { text = text } } and dense(on) around the tooltip.

-- How far from the minimap's centre a button of ring 1, 2, ... sits.
S.MAP_RING = 30

function S.MapRadius(ring)
    local w = Minimap and Minimap.GetWidth and Minimap:GetWidth() or 140
    return (w or 140) / 2 + 5 + ((ring or 1) - 1) * S.MAP_RING
end

function S.MapSquare()
    return GetMinimapShape ~= nil and GetMinimapShape() == "SQUARE"
end

-- A point at `angle` degrees (0 is right, counter-clockwise) on a round or square minimap.
function S.MapOffset(angle, radius, square)
    local a = math.rad(angle)
    local x, y = math.cos(a), math.sin(a)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
    end
    return x * radius, y * radius
end

-- Two buttons side by side on this ring are this many degrees apart.
function S.MapStep(ring)
    return math.ceil(math.deg((S.MAP_BUTTON + 2) / S.MapRadius(ring)))
end

local function mapCursorAngle()
    local cx, cy = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not cx or not px then return nil end
    return math.floor(math.deg(math.atan2(py / scale - cy, px / scale - cx)) % 360 + 0.5)
end

-- About the size of the usual minimap buttons of other addons (a 31 unit frame round an
-- icon of about 20), so ours never stand out bigger beside them.
S.MAP_BUTTON = 26

function S.MapButton(o)
    local z = S.MAP_BUTTON
    local b = CreateFrame("Button", o.name, Minimap)
    b:SetSize(z, z)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    -- The gold rim, then a dark edge, then the icon cut round.
    b.rim = S.Circle(b, z, S.GOLD_DIM, "BACKGROUND", 1)
    b.rim:SetPoint("CENTER")
    S.PaintRim(b.rim)
    b.edge = S.Circle(b, z - 3, S.INPUT, "BACKGROUND", 2)
    b.edge:SetPoint("CENTER")
    local icon = b:CreateTexture(nil, "ARTWORK")
    local function rest() icon:ClearAllPoints(); icon:SetPoint("CENTER"); icon:SetSize(z - 5, z - 5) end
    rest()
    icon:SetTexture(o.icon)
    -- The icon is square with dark corners: a round mask fits it to the minimap.
    if not S.RoundMask(b, icon) and icon.SetMask then icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    b.icon = icon
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    glow:SetBlendMode("ADD")
    b:SetScript("OnMouseDown", function() icon:SetSize(z - 7, z - 7) end)
    b:SetScript("OnMouseUp", rest)
    b:SetScript("OnClick", o.click)
    local function follow()
        local a = mapCursorAngle()
        if a then o.drag(a) end
    end
    b:SetScript("OnDragStart", function(self)
        self.dragging = true
        self:SetScript("OnUpdate", follow)
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", function(self)
        self.dragging = nil
        self:SetScript("OnUpdate", nil)
        rest()
    end)
    b:SetScript("OnEnter", function(self)
        if self.dragging or not o.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        for _, l in ipairs(o.tip()) do
            if l.title then GameTooltip:SetText(l.title, S.GOLD[1], S.GOLD[2], S.GOLD[3])
            else GameTooltip:AddLine(l.text, 1, 1, 1) end
        end
        GameTooltip:Show()
        if o.dense then o.dense(true) end
    end)
    b:SetScript("OnLeave", function()
        if o.dense then o.dense(false) end
        GameTooltip:Hide()
    end)
    return b
end

-- A module alone, without the hub, keeps its own button at the minimap: always shown, since
-- only the hub has the switch for it. The module hands its Register table to ns.alone when
-- the hub is not there (see AGENTS.md); its place is kept in the module's own saved variable
-- (`gulliMap`), and the buttons of several modules alone take free places beside each other.
-- The first angle from 200 degrees, down the left side, that no other button of a module
-- alone holds; then the next ring.
function S.AloneAngle(used, ring)
    ring = ring or 1
    local step = S.MapStep(ring)
    for i = 0, math.floor(360 / step) - 1 do
        local a = (200 - i * step) % 360
        local free = true
        for _, u in ipairs(used) do
            if type(u) == "table" and tonumber(u.angle) and (tonumber(u.ring) or 1) == ring then
                local d = math.abs(a - tonumber(u.angle)) % 360
                if math.min(d, 360 - d) < step - 0.5 then free = false end
            end
        end
        if free then return a, ring end
    end
    if ring < 3 then return S.AloneAngle(used, ring + 1) end
    return 200, 1
end

function S.AloneButton(info)
    if not info or type(info.open) ~= "function" or not rawget(_G, "Minimap") then return nil end
    local H = hudState()
    if type(H.alone) ~= "table" then H.alone = {} end
    local db = aloneDB() or {}
    local used = {}
    for _, u in pairs(GulliHUD.alone) do used[#used + 1] = u end
    local place = type(db.gulliMap) == "table" and db.gulliMap or nil
    if not place or not tonumber(place.angle) then
        local a, ring = S.AloneAngle(used, 1)
        place = { angle = a, ring = ring }
        db.gulliMap = place
    end
    GulliHUD.alone[addon] = place
    local L = ns.L or {}
    local title = info.title or (ns.Text and ns.Text("TITLE")) or tostring(addon):gsub("^Gulli%-", "")
    local b
    local function put()
        local x, y = S.MapOffset(place.angle, S.MapRadius(place.ring), S.MapSquare())
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end
    b = S.MapButton({
        name = "Gulli" .. tostring(addon):gsub("^Gulli%-", "") .. "MinimapButton",
        icon = info.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        click = function(_, mouse)
            if mouse == "RightButton" and type(info.alt) == "table" and type(info.alt.run) == "function" then
                pcall(info.alt.run)
            else
                info.open()
            end
        end,
        drag = function(a) place.angle = a; put() end,
        tip = function()
            local lines = { { title = title } }
            local ok, text = pcall(info.summary or function() end)
            if ok and type(text) == "string" and text ~= "" then lines[#lines + 1] = { text = text } end
            if type(info.alt) == "table" and type(info.alt.text) == "string" then
                lines[#lines + 1] = { text = S.Cap(info.alt.text) }
            end
            return lines
        end,
    })
    put()
    b:Show()
    return b
end

-- At login, a module whose hub is not there gets its button. The hub's own folder has no ns.alone.
do
    local ok, ev = pcall(CreateFrame, "Frame")
    if ok and ev and ev.RegisterEvent then
        pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
        ev:SetScript("OnEvent", function(self, event)
            if event ~= "PLAYER_LOGIN" then return end
            self:UnregisterAllEvents()
            if ns.alone and not (GulliToolkit and GulliToolkit.Register) then
                ns.aloneButton = S.AloneButton(ns.alone)
            end
        end)
    end
end

-- ---------- work in steps ----------
-- The game has one thread: work that takes long (a plan, a scan of a big list) runs as a job, a
-- coroutine that gives the frame back once its slice is spent and goes on in the next frame, so
-- the game never stops. The work calls S.JobTick(share) in its loops (share 0..1 for the
-- progress bar, optional); outside a job S.JobTick does nothing. Without the game's clock
-- (debugprofilestop, as in the tests) a job runs to its end at once.
S.JOB_SLICE = 8 -- milliseconds of a frame
local jobs, jobOf, jobFrame = {}, {}, nil
local function jobClock() return debugprofilestop and debugprofilestop() or nil end

local function jobStep(j)
    j.sliceEnd = (jobClock() or 0) + S.JOB_SLICE
    local ok, res = coroutine.resume(j.co)
    if not ok then
        jobs[j.key], jobOf[j.co] = nil, nil
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(res) end
        if j.failed then j.failed(res) end
        return true
    end
    if coroutine.status(j.co) == "dead" then
        jobs[j.key], jobOf[j.co] = nil, nil
        j.progress = 1
        if j.done then j.done(res) end
        return true
    end
    return false
end

local function jobDrive()
    if jobFrame then jobFrame:Show(); return end
    jobFrame = CreateFrame("Frame")
    jobFrame:SetScript("OnUpdate", function(self)
        -- a done() may start a new job: step a copy of the list
        local list = {}
        for _, j in pairs(jobs) do list[#list + 1] = j end
        for _, j in ipairs(list) do
            if jobs[j.key] == j then jobStep(j) end
        end
        if not next(jobs) then self:Hide() end
    end)
end

-- Starts a job: work() returns the result, done(result) takes it on its frame. A job of the same
-- key that still runs is dropped (its done never comes). Returns true when the job is already
-- done (no clock: it ran at once).
function S.Job(key, work, done, failed)
    local old = jobs[key]
    if old then jobOf[old.co] = nil end
    local j = { key = key, co = coroutine.create(work), done = done, failed = failed, progress = 0 }
    jobs[key], jobOf[j.co] = j, j
    if not jobClock() or not CreateFrame then
        while not jobStep(j) do end
        return true
    end
    -- the first slice runs now: a short job is done before the frame ends
    if jobStep(j) then return true end
    jobDrive()
    return false
end

function S.JobTick(share)
    local co = coroutine.running()
    local j = co and jobOf[co]
    if not j then return end
    if share then j.progress = math.max(j.progress, math.min(1, share)) end
    local now = jobClock()
    if now and now >= j.sliceEnd then coroutine.yield() end
end

-- Is the job running, and how far it is (0..1).
function S.JobRunning(key)
    local j = jobs[key]
    return j ~= nil, j and j.progress or 0
end

function S.JobCancel(key)
    local j = jobs[key]
    if j then jobs[key], jobOf[j.co] = nil, nil end
end

-- How long fn took (milliseconds) and its first result; 0 without the game's clock.
function S.Timed(fn, ...)
    local t0 = jobClock()
    local r = fn(...)
    local t1 = jobClock()
    return (t0 and t1) and (t1 - t0) or 0, r
end

-- ---------- auction prices ----------
-- Every module reads auction prices here, from the addons that know them, each only through
-- its public calls: `on()` says it is loaded, `price(id, caller)` gives copper and the age in
-- days. A new price addon is a row here (and its folder in the OptionalDeps of the modules that
-- read prices), with a case in the CraftProfit test.
local function priceNum(v) return type(v) == "number" and v > 0 and v or nil end
local function auctionatorApi() return Auctionator and Auctionator.API and Auctionator.API.v1 end
local function simpleModule()
    if not (type(AucAdvanced) == "table" and AucAdvanced.GetModule) then return nil end
    local ok, m = pcall(AucAdvanced.GetModule, "Simple")
    return ok and type(m) == "table" and m.GetPrice and m or nil
end
S.PRICE_SOURCES = {
    -- Gulli's own scans of this realm's auction house (Vendor Flip keeps them), once it has any
    { name = "Gulli Auction", on = function() return GulliAuction and GulliAuction.Price and GulliAuction.Ready and GulliAuction.Ready() end,
      price = function(id) return GulliAuction.Price(id) end },
    { name = "Auctionator", on = auctionatorApi, price = function(id, caller)
        local api = auctionatorApi()
        if not api.GetAuctionPriceByItemID then return nil end
        local price = api.GetAuctionPriceByItemID(caller, id)
        local age = api.GetAuctionAgeByItemID and api.GetAuctionAgeByItemID(caller, id)
        return price, age
    end },
    { name = "auxForever", on = function() return AuxForeverAPI and AuxForeverAPI.GetLatestPrice end, price = function(id)
        if AuxForeverAPI.IsReady and not AuxForeverAPI.IsReady() then return nil end
        return AuxForeverAPI.GetLatestPrice(id)
    end },
    -- Naowh Forever ships every auction house's prices and adds the player's own scans; its
    -- second value is when the price was seen (time())
    { name = "Naowh Forever", on = function() return NaowhForever and NaowhForever.AuctionPrice end, price = function(id)
        local price, at = NaowhForever.AuctionPrice(id)
        at = priceNum(at)
        return price, at and time and math.max(0, (time() - at) / 86400) or 0
    end },
    { name = "TradeSkillMaster", on = function() return TSM_API and TSM_API.GetCustomPriceValue end, price = function(id)
        return TSM_API.GetCustomPriceValue("DBMinBuyout", "i:" .. id), 0
    end },
    { name = "Hammerprice", on = function() return Hammerprice and Hammerprice.GetPrice end, price = function(id)
        return Hammerprice.GetPrice(id), 0
    end },
    -- today's lowest, else the average of the days before (its Simple module; it tells no
    -- age, so the average counts as past fresh and another addon's newer price wins)
    { name = "Auctioneer", on = function() return simpleModule() ~= nil end, price = function(id)
        local _, _, _, _, today, before = simpleModule().GetPrice("item:" .. id)
        if priceNum(today) then return today, 0 end
        return before, 4
    end },
    { name = "Forever Profiteer", on = function()
        local m = type(ForeverProfiteer) == "table" and ForeverProfiteer.Market
        return type(m) == "table" and m.Current
    end, price = function(id)
        local price, _, seconds = ForeverProfiteer.Market.Current(id)
        return price, priceNum(seconds) and seconds / 86400 or 0
    end },
}
-- The auction price of one item (copper) and its age in days: the first source with a price
-- at most `fresh` days old (3 by default), else the first with any price; nil when no loaded
-- addon knows the item. A source that fails is skipped.
function S.AuctionPrice(id, fresh)
    if not id then return nil end
    local first, firstAge
    for _, src in ipairs(S.PRICE_SOURCES) do
        if src.on() then
            local ok, price, age = pcall(src.price, id, addon)
            price = ok and priceNum(price)
            if price then
                age = type(age) == "number" and age >= 0 and age or 0
                if age <= (fresh or 3) then return price, age end
                if not first then first, firstAge = price, age end
            end
        end
    end
    return first, firstAge
end
-- The names of the loaded price addons, in order.
function S.PriceAddons()
    local out = {}
    for _, src in ipairs(S.PRICE_SOURCES) do if src.on() then out[#out + 1] = src.name end end
    return out
end
function S.HasPrices() return #S.PriceAddons() > 0 end

-- ---------- disenchanting ----------
-- What disenchanting gear gives, the one table every module reads (owner's decisions of
-- 2026-11-25 and 2026-12-16). The table, the two item lists and the rules around them are taken
-- from DustFlip (koenma-studio/DustFlip, MIT, Copyright (c) 2026 DustFlip contributors; its
-- licence is tools/disenchant/DustFlip-LICENSE.txt): the item level bands are the WoW Forever
-- client's (ItemDisenchantLoot), the shares were counted in WoW Forever (3,954 greens), a green
-- weapon of item level 21-30 gives Greater Magic Essence, a blue of 5-20 gives what a green does,
-- a purple from 56 a Nexus Crystal most of the time and Large Brilliant Shards else (inferred
-- from Wowhead's WoW Forever counts), and the epics of Hyjal Summit and Barrow Deeps one
-- Malleable Essence of Nature on top.
-- Green: { from, to item level, dust, min, max, essence, min, max, shard or nil,
--          armour shares { dust, essence, shard }, weapon shares, weapon essence or nil }.
local A75, W75 = { 0.75, 0.20, 0.05 }, { 0.20, 0.75, 0.05 }
local A56, W56 = { 0.775, 0.20, 0.025 }, { 0.225, 0.75, 0.025 }
S.DE_GREEN = {
    { 5, 15, 10940, 1, 2, 10938, 1, 2, nil, { 0.80, 0.20, 0 }, { 0.20, 0.80, 0 } },
    { 16, 20, 10940, 2, 3, 10939, 1, 2, 10978, A75, W75 },
    { 21, 25, 10940, 4, 6, 10998, 1, 2, 10978, { 0.75, 0.15, 0.10 }, { 0.15, 0.75, 0.10 }, 10939 },
    { 26, 30, 11083, 1, 2, 11082, 1, 2, 11084, A75, W75, 10939 },
    { 31, 35, 11083, 2, 5, 11134, 1, 2, 11138, A75, W75 },
    { 36, 40, 11137, 1, 2, 11135, 1, 2, 11139, A75, W75 },
    { 41, 45, 11137, 2, 5, 11174, 1, 2, 11177, A75, W75 },
    { 46, 50, 11176, 1, 2, 11175, 1, 2, 11178, A75, W75 },
    { 51, 55, 11176, 2, 5, 16202, 1, 2, 14343, A75, { 0.22, 0.75, 0.03 } },
    { 56, 60, 16204, 1, 2, 16203, 1, 2, 14344, A56, W56 },
    { 61, 999, 16204, 2, 5, 16203, 2, 3, 14344, A56, W56 },
}
-- Blue: { from, to, shard }; `true` gives what a green of that level does (WoW Forever's own band).
S.DE_BLUE = { { 5, 20, true }, { 21, 25, 10978 }, { 26, 30, 11084 }, { 31, 35, 11138 }, { 36, 40, 11139 },
              { 41, 45, 11177 }, { 46, 50, 11178 }, { 51, 55, 14343 }, { 56, 999, 14344 } }
S.NEXUS = 20725
S.DE_NATURE = 274030 -- Malleable Essence of Nature
S.DE_NATURE_CHANCE = 0.95
-- Purple: { from, to, material, min, max, chance, else this material, min, max }.
S.DE_EPIC = {
    { 40, 45, 11177, 2, 4 }, { 46, 50, 11178, 2, 4 }, { 51, 55, 14343, 2, 4 },
    { 56, 60, S.NEXUS, 1, 1, 0.80, 14344, 2, 4 }, { 61, 999, S.NEXUS, 1, 2, 0.75, 14344, 2, 4 },
}
-- With the Arcane Salvager's buff a green's dust and essence come as one more at most, so half a
-- unit more on average (DustFlip counted 1,772 disenchants); shards stay.
S.DE_SALVAGER_AURA = 1283701
S.DE_SALVAGER_BONUS = 0.5
-- Three lesser essences make a greater one and back: only to fill in a missing price.
S.DE_ESSENCE_PAIR = {}
for _, p in ipairs({ { 10938, 10939 }, { 10998, 11082 }, { 11134, 11135 }, { 11174, 11175 }, { 16202, 16203 } }) do
    S.DE_ESSENCE_PAIR[p[1]] = { p[2], 1 / 3 }
    S.DE_ESSENCE_PAIR[p[2]] = { p[1], 3 }
end
-- Every material of the table, lowest first: what a price scan for disenchanting reads.
S.DE_MATERIALS = { 10940, 10938, 10939, 10978, 10998, 11083, 11082, 11084, 11134, 11138, 11137, 11135, 11139,
                   11174, 11177, 11176, 11175, 11178, 16202, 14343, 16204, 16203, 14344, S.NEXUS, S.DE_NATURE }
S.DE_MIN_LEVEL = 5
local DE_GEAR = { [2] = true, [4] = true }
local DE_NO_LOC = { INVTYPE_BODY = true, INVTYPE_TABARD = true }

-- <disenchant lists> written by tools/disenchant/build_data.py, never by hand
-- 2524 items the client never disenchants, 212 that also give the essence of nature.
local DE_BLOCKED =
    "4614,5387,11287-11290,12185,12584,13209,15200,16315,16335-16337,16341-16342,16345,16367,16369-16370," ..
    "16391-16407,16409-16580,17562-17625,17690-17691,17900-17909,18348,18427-18430,18432,18434-18438," ..
    "18440-18445,18447-18449,18452-18457,18461,18713,18715,18747,18825-18828,18830-18831,18833-18838,18840," ..
    "18843-18860,18862-18869,18871,18873-18874,18876-18877,19083-19104,19308-19312,19315,19321,19323-19325," ..
    "19510-19621,19812,19822-19836,19838-19849,19972,20033-20034,20041-20061,20068-20073,20088-20129,20145," ..
    "20150-20212,20214,20220,20241,20283,20406-20408,20425-20431,20434,20437-20444,20487-20488,21115-21120," ..
    "21189-21190,21196-21210,21326,21392-21418,21563,21565-21568,22651,22672-22673,22676,22740-22745," ..
    "22747-22750,22752-22753,22843,22852,22855-22860,22862-22865,22867-22870,22872-22887,23206-23207," ..
    "23243-23244,23251-23264,23272-23319,23451-23456,23464-23469,23558,23570,44803,49715,205420," ..
    "206381-206382,206386-206388,206954,208196,208414,208484,208689,208849,208851,209420,209611-209626," ..
    "210195,210534,210696,211472,211500,211856-211857,212580-212590,213087-213088,215371,216495-216513," ..
    "216516-216522,216607,216615,216620-216623,216698-216707,216884,216938-216939,216941,217287," ..
    "219022-219024,219135-219137,219223,219326,219343,219345,220173,220536,220621,220649,220794-220801," ..
    "220803-220804,220806-220909,220915,221193,221344,221369,221374,221376-221417,221419-221427," ..
    "221429-221432,221434-221443,221446-221448,221450-221460,221462-221469,223073-223078,223164,223167," ..
    "223169,223172,223186,223192-223197,224004-224006,224281-224282,225838,225893,227042-227207,227444," ..
    "227915,227923,228172,228184,228332,228334,228410,228432,228498,228679,230002,231316-231343," ..
    "231346-231353,231530-231541,231543-231549,231551-231555,231557-231558,231560-231624,231626-231628," ..
    "231630-231635,231639-231641,231643,231645-231706,233417-233443,233627-233628,233724-233728," ..
    "233741-233790,234016-234035,234198-234202,234436-234440,234463,234542-234543,234545-234571,234574," ..
    "234576,234578-234590,234614,234761,234819,234964-234968,235005-235013,235044,235473-235474," ..
    "235476-235481,236351-236352,237278-237283,237285-237289,237814-237815,237817-237826,242314-242317," ..
    "249144,249232,249234,249237,249385,266151-266152,268484,268873,270084,271720,271903-271906," ..
    "271908-271911,271913-271920,271940-271941,271945-271946,271955,272059-272062,272064-272075," ..
    "272095-272098,272105,272451-272459,272461-272465,272467-272481,272483-272490,272492,272494-272545," ..
    "272548-272582,272589,272591-272604,272606,272608-272609,272611,272614,272617,272619,272625-272627," ..
    "272630,272634,272636-272637,272640-272643,272647-272650,272656-272657,272663,272669-272671," ..
    "272677-272678,272680-272686,272693,272698-272713,272715-272797,272800-272825,272828,272830," ..
    "272834-272835,272838-272859,273324-273325,273327-273334,273336-273353,273355-273375,273377-273436," ..
    "273443-273445,273447-273450,274021-274024,274027,274176-274190,274192-274215,274217-274241," ..
    "274244-274259,274417-274420,274444-274445,274740-274761,274968-274969,275229,275238-275244,275437," ..
    "275968-275977,275979-275984,276199-276204,276274,278157-278158,278468-278469,281685-281725," ..
    "281727-281733,285352-285353,287620-287628,287648,289303,"
local DE_NATURE =
    "278202-278222,278226-278227,278229,278236-278240,278247-278248,278250-278251,278253-278260," ..
    "278263-278264,278266-278275,278277-278278,278280,278294-278307,278309-278315,278317-278322," ..
    "278389-278390,278394,278405,278407,278409-278410,278412-278414,278416-278422,278424-278427,278429," ..
    "278443,278445,278447,278449-278450,278453-278454,278456-278457,278464,278473-278475,278480-278481," ..
    "278496-278497,278501,278503,278505,278508-278511,278513-278514,278519-278520,278524,278526," ..
    "278537-278539,278541-278542,278544,278546-278547,278555,278607,278611,278614-278616,278656-278664," ..
    "278666-278669,278914,278918-278921,278927-278936,278938-278939,278942,278947,278958-278963," ..
    "278991-278992,279482,279484-279489,279493-279497,279511-279519,280207,291869,"
-- </disenchant lists>

-- The lists as sets, built at first use and shared by every copy of the skin.
local function deSet(key, text)
    local hud = hudState()
    local set = hud and rawget(hud, key)
    if type(set) == "table" then return set end
    set = {}
    for a, b in text:gmatch("(%d+)%-?(%d*),") do
        a = tonumber(a)
        for id = a, tonumber(b) or a do set[id] = true end
    end
    if hud then rawset(hud, key, set) end
    return set
end
function S.DisenchantBlocked(id) return id ~= nil and deSet("deBlocked1", DE_BLOCKED)[id] == true end
function S.DisenchantNature(id) return id ~= nil and deSet("deNature1", DE_NATURE)[id] == true end

local function deTier(list, ilvl)
    for _, t in ipairs(list) do if ilvl >= t[1] and ilvl <= t[2] then return t end end
end

-- Whether the game disenchants such an item at all: green to purple weapons and armour of an
-- item level the client has a band for, never a fishing pole, a cosmetic, a shirt or a tabard, and
-- never an item the client flags (`id`), or one the game refused before (`learned`, a set of ids
-- a module keeps). `sub` (item subclass) and `loc` (equip location) may be nil.
function S.CanDisenchant(quality, ilvl, class, id, sub, loc, learned)
    if not (DE_GEAR[class] and ilvl and quality) then return false end
    if quality < 2 or quality > 4 then return false end
    if ilvl < (quality == 4 and S.DE_EPIC[1][1] or S.DE_MIN_LEVEL) then return false end
    if class == 2 and sub == 20 then return false end
    if class == 4 and sub == 5 then return false end
    if loc and DE_NO_LOC[loc] then return false end
    if id and (S.DisenchantBlocked(id) or (type(learned) == "table" and learned[id])) then return false end
    return true
end

local function greenMats(t, class, bonus)
    local sh = class == 2 and t[11] or t[10]
    local ess = class == 2 and t[12] or t[6]
    local out = { { t[3], sh[1] * ((t[4] + t[5]) / 2 + bonus), sh[1] },
                  { ess, sh[2] * ((t[7] + t[8]) / 2 + bonus), sh[2] }, need = 2 }
    if t[9] and sh[3] > 0 then out[3] = { t[9], sh[3], sh[3] } end
    return out
end

-- The materials one disenchant gives on average: { { item id, count, chance }, ..., need = n }
-- (the first `need` must have a price to judge it; a green's shard need not), nil for what the
-- game does not disenchant. `class` 2 is a weapon. `opts` (optional): `id` the item (the lists),
-- `sub`, `loc`, `learned` as in S.CanDisenchant, `salvager` true with the Arcane Salvager's buff.
function S.DisenchantMats(quality, ilvl, class, opts)
    opts = type(opts) == "table" and opts or nil
    local id = opts and opts.id
    if not S.CanDisenchant(quality, ilvl, class, id, opts and opts.sub, opts and opts.loc, opts and opts.learned) then
        return nil
    end
    local bonus = opts and opts.salvager and S.DE_SALVAGER_BONUS or 0
    local out
    if quality == 2 then
        out = greenMats(deTier(S.DE_GREEN, ilvl), class, bonus)
    elseif quality == 3 then
        local t = deTier(S.DE_BLUE, ilvl)
        if t[3] == true then
            out = greenMats(deTier(S.DE_GREEN, ilvl), class, bonus)
        else
            out = { { t[3], 1, 1 }, need = 1 }
        end
    else
        local t = deTier(S.DE_EPIC, ilvl)
        local chance = t[6] or 1
        out = { { t[3], chance * (t[4] + t[5]) / 2, chance }, need = 1 }
        if t[7] then out[2] = { t[7], (1 - chance) * (t[8] + t[9]) / 2, 1 - chance } end
    end
    if id and S.DisenchantNature(id) then out[#out + 1] = { S.DE_NATURE, S.DE_NATURE_CHANCE, S.DE_NATURE_CHANCE } end
    return out
end

-- The price of one material: priceOf(id), else its essence pair's price times or by three.
function S.DisenchantPrice(id, priceOf)
    local p = priceOf(id)
    if p and p > 0 then return p end
    local pair = S.DE_ESSENCE_PAIR[id]
    local other = pair and priceOf(pair[1])
    if other and other > 0 then return other * pair[2], true end
    return nil
end

-- What one disenchant brings, in copper: each material at priceOf(id), times `keep` (what is left
-- after the auction's cut, 1 by default). nil when it cannot be disenchanted or a material it
-- needs has no price; a green's shard without a price counts nothing. `opts` as S.DisenchantMats.
-- The second value is the materials it counted.
function S.DisenchantWorth(quality, ilvl, class, priceOf, keep, opts)
    local mats = S.DisenchantMats(quality, ilvl, class, opts)
    if not mats then return nil end
    local sum = 0
    for k, m in ipairs(mats) do
        local p = S.DisenchantPrice(m[1], priceOf)
        if not p and k <= mats.need then return nil end
        sum = sum + m[2] * (p or 0)
    end
    if sum <= 0 then return nil end
    return sum * (keep or 1), mats
end

-- Whether the player stands in the Arcane Salvager's buff (Boosted Disenchanting).
function S.DisenchantBoosted()
    local A = C_UnitAuras
    if not (A and A.GetPlayerAuraBySpellID) then return false end
    local ok, aura = pcall(A.GetPlayerAuraBySpellID, S.DE_SALVAGER_AURA)
    return ok and aura ~= nil and true or false
end

-- ---------- sessions ----------
-- A session lasts until the player leaves the game. A /reload, a loading screen and a dungeon
-- keep it (PLAYER_ENTERING_WORLD without isInitialLogin, or with isReloadingUi). A real login
-- keeps it too when the character was in the game a moment ago (a disconnect, a quick relog,
-- a look at another character): `seen` is when the module last saw it, saved at PLAYER_LOGOUT.
S.RELOG_KEEP = 900

function S.NewSession(isLogin, isReload, seen, now)
    if not isLogin or isReload then return false end
    seen = tonumber(seen)
    return not seen or (now or time()) - seen > S.RELOG_KEEP
end

-- ---------- after the fight ----------
-- The game refuses an addon's change to a secure frame (attributes, show, hide, place, size) while
-- InCombatLockdown() is true. S.AfterCombat(key, fn) runs fn at once out of combat, else once the
-- fight ends; a second call with the same key in the same fight replaces the first, so only the
-- last wish counts. Each runs in a pcall, so one broken action never stops the others.
local combatWait, combatOrder, combatFrame = {}, {}, nil

function S.InCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

local function flushCombat()
    if S.InCombat() then return end
    if combatFrame then combatFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    local order, wait = combatOrder, combatWait
    combatOrder, combatWait = {}, {}
    for _, key in ipairs(order) do
        local fn = wait[key]
        if fn then
            local ok, err = pcall(fn)
            if not ok and geterrorhandler then geterrorhandler()(err) end
        end
    end
end

function S.AfterCombat(key, fn)
    if not S.InCombat() then
        combatWait[key] = nil
        fn()
        return true
    end
    if not combatWait[key] then combatOrder[#combatOrder + 1] = key end
    combatWait[key] = fn
    if not combatFrame then
        combatFrame = CreateFrame("Frame")
        combatFrame:SetScript("OnEvent", flushCombat)
    end
    combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return false
end

-- Whether an action waits for the fight to end, and dropping it.
function S.CombatWaits(key) return combatWait[key] ~= nil end
function S.CombatCancel(key) combatWait[key] = nil end

-- ---------- addon messages ----------
-- Anyone can whisper an addon message, so a module reads one only through S.CommAccept: a plain
-- string of at most S.COMM_MAX bytes, on the group's channels from a member of the group, on
-- GUILD only when the module asks for it, by whisper only from a member of the group (or of the
-- guild, when the module asks for it). Every text of a message the player sees goes through
-- S.Plain. The message formats themselves stay as they are: they are a contract between versions.
S.COMM_MAX = 255

local function hidden(v)
    return issecretvalue and issecretvalue(v) and true or false
end

-- Whether the sender of a message is in the player's party or raid.
function S.InGroup(sender)
    if type(sender) ~= "string" or hidden(sender) or not UnitExists then return false end
    local raid = IsInRaid and IsInRaid()
    local n = raid and 40 or 4
    for i = 1, n do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and S.SameName(sender, S.UnitFullName(unit)) then return true end
    end
    return false
end

-- Whether the sender is in the player's guild (its roster as the game has it now).
function S.InGuild(sender)
    if type(sender) ~= "string" or hidden(sender) then return false end
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return false end
    for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
        local ok, name = pcall(GetGuildRosterInfo, i)
        if ok and S.SameName(sender, name) then return true end
    end
    return false
end

-- opts.guild: the module shares with its guild too (GUILD, and whispers from guild members).
function S.CommAccept(msg, channel, sender, opts)
    if type(msg) ~= "string" or type(sender) ~= "string" or type(channel) ~= "string" then return false end
    if hidden(msg) or hidden(sender) or hidden(channel) or #msg > S.COMM_MAX then return false end
    local guild = opts and opts.guild
    if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then return S.InGroup(sender) end
    if channel == "GUILD" or channel == "OFFICER" then return guild and true or false end
    if channel == "WHISPER" then return S.InGroup(sender) or (guild and S.InGuild(sender)) or false end
    return false
end

-- A text from someone else as plain text: no colour, link or picture codes, no line breaks, and
-- at most `max` bytes (cut on a whole UTF-8 character).
function S.Plain(text, max)
    if type(text) ~= "string" or hidden(text) then return "" end
    text = text:gsub("[%c]", " ")
    if max then text = ns.Game.Cut(text, max) end
    return (text:gsub("|", "||"))
end

-- ---------- game settings (CVars) ----------
-- A module that changes a game setting keeps the player's own value in a table of its saved
-- variables (`store`: name -> { owner, was, set }) and gives it back with S.CVarRestore when it
-- stops, unless the player changed the setting since. A setting the client lacks is never
-- touched, and a change the game refuses in a fight is tried again once the fight ends.
local function cvarApi()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    return get, set
end

function S.HasCVar(name)
    if C_CVar and C_CVar.GetCVarInfo then
        local ok, value = pcall(C_CVar.GetCVarInfo, name)
        return ok and value ~= nil
    end
    local get = cvarApi()
    if not get then return false end
    local ok, value = pcall(get, name)
    return ok and value ~= nil
end

function S.GetCVar(name)
    local get = cvarApi()
    if not get or not S.HasCVar(name) then return nil end
    local ok, value = pcall(get, name)
    if ok then return value end
end

local function cvarSet(name, value)
    local _, set = cvarApi()
    if not set then return false end
    local ok = pcall(set, name, value)
    return ok and S.GetCVar(name) == value
end

-- Sets `name` to `value` for `owner`; returns true when the setting is there, and as a second
-- value whether it changed now.
function S.CVar(owner, name, value, store)
    if not store or not S.HasCVar(name) then return false end
    value = tostring(value)
    local cur = S.GetCVar(name)
    if type(store[name]) ~= "table" then store[name] = { owner = owner, was = cur } end
    store[name].owner, store[name].set, store[name].back = owner, value, nil
    if cur == value then return true, false end
    if S.InCombat() then
        S.AfterCombat("cvar:" .. name, function()
            local s = store[name]
            if s and s.set == value and S.GetCVar(name) ~= value then cvarSet(name, value) end
        end)
        return true, false
    end
    return true, cvarSet(name, value)
end

-- Gives one setting back, unless the player changed it since we set it. The player's value stays
-- in the store until it is back: a logout in a fight comes before the wait ends, and the next
-- login gives it back then. A setting taken again meanwhile (S.CVar) stays taken.
function S.CVarRestoreOne(name, store)
    local s = store and store[name]
    if s == nil then return end
    if type(s) ~= "table" or s.was == nil then store[name] = nil return end   -- a broken save
    if not S.HasCVar(name) then store[name] = nil return end
    s.back = true
    local function back()
        if store[name] ~= s or not s.back then return end
        if s.set == nil or S.GetCVar(name) == s.set then
            if not cvarSet(name, s.was) then return end
        end
        store[name] = nil
    end
    if S.InCombat() then S.AfterCombat("cvar:" .. name, back) else back() end
end

-- Every setting `owner` changed goes back.
function S.CVarRestore(owner, store)
    if not store then return end
    for name, s in pairs(store) do
        if type(s) == "table" and s.owner == owner then S.CVarRestoreOne(name, store) end
    end
end

-- ---------- game strings ----------
-- One reader of the game's format strings ("%s won: %s", "%2$s ... %1$s", "%d |4point:points;"),
-- for every module: a Lua pattern of the whole line and, for each capture, the argument it stands
-- for. Numbered arguments come back in argument order, a plural (|4..;) or choice (|1..;) is any
-- one word. Kept by format, since the game's strings do not change in a session. With `start`
-- only the start of a line must match, without the last full stop (the kill line, whose rested
-- and group bonuses the game adds at its end).
local formatCache = {}

function S.FormatPattern(fmt, start)
    if type(fmt) ~= "string" or fmt == "" or (issecretvalue and issecretvalue(fmt)) then return nil end
    local key = start and fmt .. "\0start" or fmt
    local hit = formatCache[key]
    if hit then return hit[1], hit[2] end
    local pat, order, i, n = "^", {}, 1, 0
    while i <= #fmt do
        local a, b, pos, prec, conv = fmt:find("^%%(%d*)%$?(%.?%d*)([sdf])", i)
        if a then
            n = n + 1
            order[n] = tonumber(pos) or n
            if conv == "s" then pat = pat .. "(.+)"
            elseif conv == "d" then pat = pat .. "(%-?%d+)"
            else pat = pat .. "(%-?[%d%.]+)" end
            i = b + 1
        elseif fmt:sub(i, i + 1) == "%%" then
            pat, i = pat .. "%%", i + 2
        elseif fmt:find("^|[14]", i) then
            local close = fmt:find(";", i + 2, true)
            if close and fmt:sub(i + 1, i + 1) == "1" then
                local second = fmt:find(";", close + 1, true)
                if second then close = second end
            end
            pat = pat .. "%S+"
            i = (close or #fmt) + 1
        else
            local c = fmt:sub(i, i)
            if c:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") then c = "%" .. c end
            pat, i = pat .. c, i + 1
        end
    end
    if start then pat = (pat:gsub("%%%.$", "")) else pat = pat .. "$" end
    formatCache[key] = { pat, order }
    return pat, order
end

-- The arguments of a game line made from fmt, in argument order (nil when it is another line).
-- A number stays text: the caller reads it with tonumber.
function S.FormatMatch(fmt, text, start)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return nil end
    local pat, order = S.FormatPattern(fmt, start)
    if not pat then return nil end
    local caps = { text:match(pat) }
    if caps[1] == nil then return nil end
    local out, n = {}, 0
    for k, v in ipairs(caps) do
        local at = order[k] or k
        out[at] = v
        if at > n then n = at end
    end
    return unpack(out, 1, n)
end
-- ---------- the character ----------
-- The character playing now, one rule for every module (audit A2). WoW Forever names have a
-- surname that UnitName leaves out, two characters of one account may share a first name, and
-- some sessions give an empty realm name. So a character is kept by its GUID, and its names and
-- realm are fields for showing. `saved` (optional) is the module's saved table: the last realm
-- the game gave is noted there as `realm` and stands in while the game gives none. Never "?".
local function plainText(v)
    return type(v) == "string" and v ~= "" and not (issecretvalue and issecretvalue(v))
end

-- The player's whole name, "Bullet Rainy", or nil when the game does not tell a surname (the game
-- layer's G.FullName gives the first name then).
function S.FullName()
    local full = S.UnitFullName("player")
    if full and full ~= (UnitName("player")) then return full end
end

-- { id = GUID, key, name, full, realm, faction, class }. `key` is the GUID; only before the game
-- gives one (very early at a first login) it is the whole name and realm, which S.CharMove
-- moves to the GUID later.
function S.Char(saved)
    local first = UnitName and UnitName("player")
    if not plainText(first) then first = nil end
    local full = S.FullName() or first
    local realm = GetRealmName and GetRealmName()
    if plainText(realm) then
        if type(saved) == "table" then saved.realm = realm end
    else
        realm = type(saved) == "table" and plainText(saved.realm) and saved.realm or nil
    end
    local guid = UnitGUID and UnitGUID("player")
    if not plainText(guid) then guid = nil end
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return {
        id = guid, name = first, full = full, realm = realm,
        key = guid or (full and full .. "-" .. (realm or "")) or nil,
        class = type(class) == "string" and class or nil,
        faction = plainText(faction) and faction or nil,
    }
end

-- The keys an older version saved this character under: the first or whole name with the
-- realm, with an empty realm and with "?". Without a realm, a name with one realm saved only.
function S.OldCharKeys(map, char)
    local out, seen = {}, {}
    local function add(k) if k and not seen[k] and k ~= char.key then seen[k] = true; out[#out + 1] = k end end
    for _, n in ipairs({ char.full, char.name }) do
        if char.realm then add(n .. "-" .. char.realm) end
        add(n .. "-"); add(n .. "-?")
        if not char.realm and type(map) == "table" then
            local one
            for k in pairs(map) do
                if type(k) == "string" and k:sub(1, #n + 1) == n .. "-" and k ~= n .. "-" and k ~= n .. "-?" then
                    if one then one = false; break end
                    one = k
                end
            end
            if one then add(one) end
        end
    end
    return out
end

-- Moves what map holds under this character's older keys to char.key, once. `fits(entry)` may
-- refuse an entry of another character (its class or surname differ); an entry that carries
-- `class` or `full` is checked against them anyway. `merge(old, new)` joins two entries (by
-- default the newer by its `t`, else the one under the new key, wins and keeps the fields only
-- the other one has).
function S.CharMove(map, char, fits, merge)
    if type(map) ~= "table" or not (char and char.id) then return 0 end
    local moved = 0
    for _, k in ipairs(S.OldCharKeys(map, char)) do
        local e = map[k]
        local ok = e ~= nil
        if ok and type(e) == "table" then
            if e.class and char.class and e.class ~= char.class then ok = false end
            if e.full and char.full and e.full ~= char.full then ok = false end
        end
        if ok and fits and not fits(e, k) then ok = false end
        if ok then
            local cur = map[char.key]
            if cur == nil then
                map[char.key] = e
            elseif merge then
                map[char.key] = merge(e, cur)
            elseif type(cur) == "table" and type(e) == "table" then
                local newer, older = cur, e
                if (tonumber(e.t) or 0) > (tonumber(cur.t) or 0) then newer, older = e, cur end
                for f, v in pairs(older) do if newer[f] == nil then newer[f] = v end end
                if newer.realm == "" and plainText(older.realm) then newer.realm = older.realm end
                map[char.key] = newer
            end
            map[k] = nil
            moved = moved + 1
        end
    end
    return moved
end

-- ---------- saved variables ----------
-- Saved variables are read back as the player's file has them, and that file can be broken or
-- old: a number where a table belongs, a word where a switch belongs, a NaN. S.FillDefaults puts each
-- setting of `defaults` in `db`: a missing one, one of another kind (a table for a value, a
-- value for a table, a word for a number, a number for a word) and a number that is no number
-- (NaN, infinity) take the default. A false default takes any value; a number or word default
-- also takes a switch (false is "off" for some of them).
local function copyDeep(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copyDeep(x) end
    return t
end

local function badNumber(v)
    return type(v) == "number" and (v ~= v or v == math.huge or v == -math.huge)
end

function S.FillDefaults(db, defaults)
    if type(db) ~= "table" or type(defaults) ~= "table" then return db end
    for k, v in pairs(defaults) do
        local have = db[k]
        local bad = have == nil or badNumber(have)
        if not bad and v ~= false then
            if type(v) == "table" then bad = type(have) ~= "table"
            elseif type(v) == "boolean" then bad = type(have) == "table" or type(have) == "function"
            else bad = type(have) ~= type(v) and type(have) ~= "boolean" end
        end
        if bad then db[k] = copyDeep(v) end
    end
    return db
end

-- The saved tables of `db` that are no settings (made macros, hidden entries): one that is not a
-- table is dropped, so the module's own `if not db.x` starts it anew. One that is missing stays so.
function S.SavedTables(db, ...)
    if type(db) ~= "table" then return db end
    for i = 1, select("#", ...) do
        local k = select(i, ...)
        if db[k] ~= nil and type(db[k]) ~= "table" then db[k] = nil end
    end
    return db
end

-- The saved variables of an addon (its TOC's SavedVariables and SavedVariablesPerCharacter)
-- that are not tables are dropped before the addon reads them, so `X = X or {}` starts anew.
function S.MendSaved(name)
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not meta then return end
    for _, field in ipairs({ "SavedVariables", "SavedVariablesPerCharacter" }) do
        local ok, list = pcall(meta, name, field)
        if ok and type(list) == "string" then
            for var in list:gmatch("[%w_]+") do
                local v = _G[var]
                if v ~= nil and type(v) ~= "table" then _G[var] = nil end
            end
        end
    end
end

-- One module's broken start never spoils the game: the module's ADDON_LOADED (its frame is
-- `ns.events`) runs in an xpcall after S.MendSaved. When it fails, the module stops: its
-- frame hears no event any more, the error goes once to the game's error handler (the hub's
-- error log keeps it) and `ns.broken` is set.
function S.GuardStart(frame, name)
    if type(frame) ~= "table" or not frame.GetScript or not frame.SetScript then return end
    if ns.gulliGuard then return end
    local run = frame:GetScript("OnEvent")
    if type(run) ~= "function" then return end
    ns.gulliGuard = true
    frame:SetScript("OnEvent", function(self, event, ...)
        if ns.broken then return end
        if event ~= "ADDON_LOADED" or (...) ~= name then return run(self, event, ...) end
        S.MendSaved(name)
        local n, args = select("#", ...), { ... }
        local ok, err = xpcall(function() return run(self, event, unpack(args, 1, n)) end,
            function(e) return e end)
        if ok then return end
        ns.broken = true
        if self.UnregisterAllEvents then self:UnregisterAllEvents() end
        local handler = geterrorhandler and geterrorhandler()
        if handler then pcall(handler, err) end
    end)
end

S.GuardStart(ns.events, addon)

-- The account's characters as Gulli Chores saved them (audit C2): its public GulliChores.Chars()
-- when there is one, else (an older Chores) its saved variables read with care. Each entry:
-- { key, me, name, full, realm, faction, class, level, items, bank, profs = { { line, skill } } }.
-- Empty without Chores. Never writes anything.
function S.AccountChars()
    local api = GulliChores
    if type(api) == "table" and type(api.Chars) == "function" then
        local ok, list = pcall(api.Chars)
        if ok and type(list) == "table" then return list end
    end
    local out, db = {}, GulliChoresDB
    if type(db) ~= "table" or type(db.chars) ~= "table" then return out end
    local me
    if type(api) == "table" and type(api.CharKey) == "function" then
        local ok, k = pcall(api.CharKey)
        if ok and type(k) == "string" then me = k end
    end
    if not me then
        local c = S.Char()
        me = (c.name or "") .. "-" .. (c.realm or (type(db.realm) == "string" and db.realm) or "")
    end
    for key, c in pairs(db.chars) do
        if type(key) == "string" and type(c) == "table" and not key:match("%-$") then
            local profs = {}
            for _, p in ipairs(type(c.profs) == "table" and c.profs or {}) do
                if type(p) == "table" and p.line then profs[#profs + 1] = { line = p.line, skill = tonumber(p.skill) or 0 } end
            end
            out[#out + 1] = { key = key, me = key == me, name = c.name or key:match("^(.-)%-"), full = c.full or c.name,
                              realm = c.realm or key:match("%-(.+)$"), faction = c.faction, class = c.class,
                              level = c.level, items = type(c.items) == "table" and c.items or {},
                              bank = type(c.bank) == "table" and c.bank or {}, profs = profs }
        end
    end
    return out
end

-- ---------- bags ----------
-- What the bags hold is read once per bag change for every Gulli addon: S.Bags() walks the bags
-- from the backpack to the last worn one (NUM_TOTAL_EQUIPPED_BAG_SLOTS, so WoW Forever's reagent
-- bag 5 is in it) and keeps the result in GulliHUD for every copy of the skin, until a bag event
-- says the bags changed. A module hears bag changes through S.OnBags(key, fn), never through its
-- own BAG_UPDATE_DELAYED: the skin marks the reading old before it calls anyone, so nobody reads
-- an old one. The reading is shared: never change its tables.
local BAGS_V = 1
local BAGS_COPY = {}          -- this copy of the skin, to tell one bag event from the next
local bagFns, bagFrame = {}, nil

local function bagState()
    GulliHUD = GulliHUD or {}
    local key = "bags" .. BAGS_V
    local T = GulliHUD[key]
    if not T then T = { dirty = true, seen = {} }; GulliHUD[key] = T end
    return T
end
do -- a copy that loads never trusts a reading or a bag event it did not see
    local T = bagState()
    T.dirty, T.at = true, nil
end

-- a client that does not name the last bag still has the reagent bag after the four bags
function S.LastBag() return NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + 1) end

local function readBags()
    local CC = C_Container or {}
    local numSlots = CC.GetContainerNumSlots or GetContainerNumSlots
    local freeSlots = CC.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    local count, free, slots = {}, {}, {}
    for bag = 0, S.LastBag() do
        for slot = 1, numSlots and numSlots(bag) or 0 do
            local id, n, link, quality
            if CC.GetContainerItemInfo then
                local info = CC.GetContainerItemInfo(bag, slot)
                if info then id, n, link, quality = info.itemID, info.stackCount, info.hyperlink, info.quality end
            elseif GetContainerItemInfo then
                local _, c, _, q, _, _, l, _, _, i = GetContainerItemInfo(bag, slot)
                id, n, link, quality = i, c, l, q
            end
            if id then
                n = n or 1
                count[id] = (count[id] or 0) + n
                slots[#slots + 1] = { bag = bag, slot = slot, id = id, count = n, link = link, quality = quality }
            end
        end
        if freeSlots then
            local f, family = freeSlots(bag)
            if f then family = family or 0; free[family] = (free[family] or 0) + f end
        end
    end
    return { count = count, free = free, slots = slots }
end

local function onBagEvent(_, event)
    local T = bagState()
    if event ~= "BAG_UPDATE_DELAYED" then T.dirty = true return end
    -- Every copy hears the same BAG_UPDATE_DELAYED in the same frame: only the first marks the
    -- reading old, so the bags are walked once. The same copy hearing it again is a new change.
    local now = GetTime and GetTime() or 0
    if T.at ~= now or T.seen[BAGS_COPY] then T.dirty, T.at, T.seen = true, now, {} end
    T.seen[BAGS_COPY] = true
    for _, fn in pairs(bagFns) do
        local ok, err = pcall(fn)
        if not ok then
            local h = geterrorhandler and geterrorhandler()
            if h then h(err) else error(err) end
        end
    end
end

local function bagListen()
    if bagFrame or not CreateFrame then return end
    bagFrame = CreateFrame("Frame")
    for _, e in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        pcall(bagFrame.RegisterEvent, bagFrame, e)
    end
    bagFrame:SetScript("OnEvent", onBagEvent)
end

-- { count = { [item id] = n }, free = { [bag family] = free slots }, slots = { { bag, slot, id,
-- count, link, quality } } }. fresh = true reads the bags again (before a step that acts on them).
function S.Bags(fresh)
    bagListen()
    local T = bagState()
    if fresh or T.dirty or not T.snap then
        T.snap, T.dirty = readBags(), false
    end
    return T.snap
end

-- How many of an item the bags hold (not the bank).
function S.BagCount(id) return S.Bags().count[id] or 0 end

-- Free slots in plain bags (family 0), the ones every item fits in.
function S.BagFree() return S.Bags().free[0] or 0 end

-- fn() runs after every bag change (BAG_UPDATE_DELAYED), once S.Bags() gives the new reading.
-- nil takes it away.
function S.OnBags(key, fn)
    bagListen()
    bagFns[key] = fn and function() if not ns.broken then return fn() end end
end
