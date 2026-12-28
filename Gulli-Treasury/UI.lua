-- The window: a database to look things up in, so as much as fits shows on one screen (owner's
-- request of 2026-11-29). The list is cut into blocks (a slot, a skill tier, a profession, a
-- standing) of one-line rows in three columns: a block's head says what its rows share, so a
-- row keeps only its own words. A slot is a row of chips, the other filters are drop-down
-- lists, the marks are named in the line under the list, and a click opens the chosen row in a
-- panel of three zones there. Its pages: the professions, the reputations, what is sold for
-- Reals, the world drops and the PvP gear; the wish list stands at the right of every page. It
-- only shows what Core.lua worked out.

local _, ns = ...
local L = ns.L
local S = ns.Skin
local TI = "Interface\\Icons\\"

local frame, tabs, search, countText, insp
local drops = {}
local pages = {}
local page, shownPage
local current = 1
local find = ""

-- Sizes, in units of the window (S.WIDE_W by S.DOCK_H).
local D = { LINE = 20, HEAD = 22, GAP = 5, BAR = 10, CHIP = 24, CHIP_GAP = 4, CHIPS = 32, LEGEND = 20, INSPECT = 112,
            STRIP = 44,
            LINE_MIN = 17, ROW_GAP = 8, ZONE_A = 276, ZONE_C = 214, ZONE_C2 = 250, PAD = 6, TOP = 74, WHEEL = 60, FADE = 14 }
-- The wish list stands at the right of every page (owner's request of 2026-12-09), open or folded
-- to a narrow strip; the pages take the rest of the width.
local SIDE_W, SIDE_MINI, SIDE_GAP = 236, 36, 8
local function sideW() return (ns.db and ns.db.wishOpen == false) and SIDE_MINI or SIDE_W end
local function pageW() return S.WIDE_W - 2 * S.PAD - sideW() - SIDE_GAP end                -- a page beside it
local function listW() return pageW() - 2 * D.PAD end                                      -- the inside of the list's card
local function boxW() return listW() - D.BAR - 2 end                                       -- a block
local PAGE_H = S.DOCK_H - S.HEADER_H - 2 * S.PAD - D.TOP            -- a page under the filters
local MENU_ROW, MENU_ROWS = 24, 16        -- a drop-down list: a row's height, rows in a column
local MARK = { good = S.GOOD, wait = S.WARN, bad = S.BAD }
local WISH_ICON = TI .. "INV_Misc_Note_01"
local ACT_ICON = { map = TI .. "INV_Misc_Map_01", wish = WISH_ICON, other = TI .. "INV_Misc_Bag_10",
                   price = TI .. "INV_Misc_Coin_02" }
-- The pages in tab order, and the names ns.ShowPage and /gtr take for them.
-- BG is no tab: the PvP tab shows it while a battleground faction is chosen.
local PROF, REP, REAL, WORLD, PVP, FAIR, BG = 1, 2, 3, 4, 5, 6, 7
ns.PAGES = { prof = PROF, rep = REP, real = REAL, reals = REAL, world = WORLD, pvp = PVP, fair = FAIR, faire = FAIR }
local PAGE_ICON = { TI .. "INV_Scroll_03", TI .. "INV_Shirt_GuildTabard_01", ns.REAL_ICON, TI .. "INV_Misc_Bag_10",
                    TI .. "INV_BannerPVP_02", ns.FAIR_ICON }
local RELIC_ICON = TI .. "INV_Relics_IdolofFerocity"
local GONE_ICON = TI .. "INV_Misc_Spyglass_02"   -- what the game does not have yet
local VENDOR_ICON = TI .. "INV_Scroll_03"         -- recipes at a vendor
local HIGH_ICON = TI .. "INV_Misc_Gem_Diamond_01"     -- the high-end recipes
local FOREVER_ICON = TI .. "Spell_Arcane_StarFire"   -- what WoW Forever added
local CLEAR_ICON = TI .. "Spell_ChargeNegative"
local FILTER_ICON = { all = S.TAB.list, miss = TI .. "INV_Misc_QuestionMark", can = TI .. "INV_Misc_Coin_02" }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local AH_ICON = "Interface\\Minimap\\Tracking\\Auctioneer"   -- the game's own picture of the auction house
local RING, BOW = (S.ROUND:gsub("Round$", "Ring4")), (S.ROUND:gsub("Round$", "Ring2"))
local WISH_STAR = "Interface\\AddOns\\Gulli-Treasury\\Art\\Star"    -- our own star, tinted gold: a wish
local SELECTED = { S.FILL[1], S.FILL[2], S.FILL[3], 0.36 }
-- A standing's own colour, for the disc at its block.
local STANDING_COLOR = { [4] = { 0.85, 0.75, 0.25, 1 }, [5] = { 0.50, 0.79, 0.29, 1 }, [6] = { 0.25, 0.72, 0.54, 1 },
                         [7] = { 0.25, 0.62, 0.85, 1 }, [8] = { 0.69, 0.44, 0.91, 1 } }
-- The colours a recipe has in the profession window, for its four skill levels.
local SKILL_COLOR = { { 1, 0.5, 0.25, 1 }, { 1, 1, 0, 1 }, { 0.25, 0.75, 0.25, 1 }, { 0.56, 0.56, 0.56, 1 } }

local profP = { cols = 3 }      -- line, slot, selected (a wish key)
local repP = { cols = 3 }       -- faction, line, selected
local realP = { cols = 3 }      -- slot, class ("mine", 0 for every class, or a class id), selected
local worldP = { cols = 3 }     -- slot, type, quality, t0, selected
local fairP = { cols = 3 }      -- part (a key of ns.FAIR_PARTS), selected
-- Tier 0: the mark after a piece's name, and the picture of its filter chip.
local T0_MARK = "T0"
local T0_ICON = "Interface\\Icons\\INV_Chest_Plate03"
local pvpP = { cols = 2 }       -- class, chip ("set<n>", "weapon", "reward" or nil), rank, selected
local bgP = { cols = 3 }        -- faction (a battleground's), line, selected

local function colour(text, c) return S.Hex(c) .. text .. "|r" end
local function number(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    return (out:gsub("^ ", ""))
end
ns.PageW = pageW
ns.Number = number
-- A count of marks of honor with the mark's picture.
local function marksTag(mark, n, size) return S.IconTag(ns.ItemIcon(mark), size or 12) .. " " .. number(n) end
local wishView, placeSide   -- the wish list at the right (below)

-- "Learned", "Needs skill 250", "Needs Honored"... with its colour and mark. A state always has
-- its word, never the colour alone.
function ns.StateText(state, arg)
    if state == "known" then return L.S_KNOWN, S.GOOD, MARK.good end
    if state == "have" then return L.S_HAVE, S.GOOD, MARK.good end
    if state == "learn" then return L.S_LEARN, S.GOOD, MARK.good end
    if state == "alt" then return L.S_ALT:format(tostring(arg)), S.GOOD, MARK.good end
    local real = type(arg) == "table" and arg.real
    local fair = type(arg) == "table" and arg.fair and arg or nil
    if fair then
        local _, n = ns.FairState(fair)
        if state == "can" then
            return (fair.part == "turnin" and L.S_FAIR_HAND) or (fair.part == "deck" and L.S_FAIR_DECK)
                or (fair.cost > 0 and L.S_FAIR_ENOUGH) or L.S_FAIR_SOLD, S.WARN, MARK.wait
        end
        if state == "cost" then return L.S_FAIR_SHORT:format(number(n or 0)), S.BAD, MARK.bad end
        if state == "hunt" and fair.part == "deck" then return L.S_FAIR_CARDS:format(n or 0, #fair.cards), S.MUTED end
        if state == "hunt" then return L.S_FAIR_NEED:format(n or 0, fair.n or 1), S.MUTED end
        if state == "closed" then return L.S_FAIR_CLOSED, S.FAINT end
        if state == "low" then return L.S_FAIR_LOW:format(fair.ql or 0), S.FAINT end
    end
    local pvp = type(arg) == "table" and (arg.pvp or arg.honor ~= nil)
    if state == "can" and type(arg) == "table" and arg.quest then return L.S_QUEST, S.WARN, MARK.wait end
    if state == "questdone" then return L.S_QUESTDONE, S.FAINT end
    if state == "can" then return (pvp and L.S_PVP_BUY) or (real and L.S_BUY) or L.S_CAN, S.WARN, MARK.wait end
    if state == "cost" and pvp then return L.S_PVP_SHORT, S.BAD, MARK.bad end
    if state == "rank" then return L.S_RANK:format(type(arg) == "table" and arg.rank or tonumber(arg) or 0), S.BAD, MARK.bad end
    if state == "side" then return L.S_SIDE, S.FAINT end
    if state == "skill" then
        local r = type(arg) == "table" and ns.bySpell[arg.spell]
        return L.S_SKILL:format(r and r.learn or tonumber(arg) or 0), S.BAD, MARK.bad
    end
    if state == "rep" then
        return L.S_REP:format(ns.StandingName(type(arg) == "table" and (ns.AskStanding(arg) or arg.standing) or 5)), S.BAD, MARK.bad
    end
    if state == "cost" and real then
        local _, short = ns.RealState(arg)
        return L.S_REALS:format(number(short or 0)), S.BAD, MARK.bad
    end
    if state == "cost" then return L.S_COST, S.BAD, MARK.bad end
    if state == "class" then return L.S_CLASS, S.FAINT end
    if state == "sold" then return L.S_SOLD, S.MUTED end
    if state == "noprof" then return L.S_NOPROF, S.FAINT end
    return L.S_HUNT, S.MUTED
end

-- The colour of a standing an item asks for: reached, not reached, or not named by the data (0).
local function standingColour(st, standing)
    if standing == 0 then return S.MUTED end
    return st.reaction >= standing and S.GOOD or S.BAD
end

-- "Trainer", a vendor's name, "Cenarion Circle, Honored"... for a recipe's source.
function ns.SourceText(src)
    if src.kind == "vendor" and src.who then return src.who end
    if src.kind == "rep" and src.faction then
        return ns.Standing(src.faction).name .. ", " .. ns.StandingName(src.standing)
    end
    return L["SRC_" .. src.kind:upper()]
end

-- A price: money, or an amount of a currency with its picture.
function ns.CostText(cost, cur)
    if not cost or cost <= 0 then return nil end
    if cur and cur > 0 then
        local c = ns.Currency(cur)
        if c.icon then return number(cost) .. " |T" .. c.icon .. ":14|t" end
        return number(cost) .. " " .. (c.name or L.CURRENCY)
    end
    return S.MoneyText(cost, true)
end

-- "12g 40s", or "from 12g 40s" when a reagent has no price and is left out of the sum.
function ns.CraftCostText(cost)
    if not cost or cost.priced == 0 then return nil end
    local money = S.MoneyText(cost.total, true)
    return cost.missing > 0 and L.COST_FROM:format(money) or money, money
end
-- "12g", "12g, recipe 3g" or "recipe 3g": what the auction asks.
function ns.AuctionText(ah)
    if not ah then return nil end
    local parts = {}
    if ah.item then parts[#parts + 1] = S.MoneyText(ah.item, true) end
    if ah.recipe then parts[#parts + 1] = L.AH_RECIPE:format(S.MoneyText(ah.recipe, true)) end
    return table.concat(parts, ", ")
end
-- A reagent's price for its tooltip: "12s each, Vendor".
function ns.ReagentPriceText(id)
    if not ns.HasPrices() then return nil end
    local unit, how = ns.ReagentPrice(id)
    if not unit then return L.NO_PRICE end
    return L.PRICE_EACH:format(S.MoneyText(unit, true)) .. ", " .. (how == "vendor" and L.SRC_VENDOR or L.F_AUCTION)
end

-- A small box over the window with a link to copy (Ctrl+C); the game cannot open a link.
local linkBox
function ns.ShowLink(url, title)
    if not url or not frame then return end
    local f = linkBox
    if not f then
        f = CreateFrame("Frame", nil, frame)
        linkBox = f
        f:SetSize(440, 104)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        if f.SetToplevel then f:SetToplevel(true) end
        f:EnableMouse(true)
        S.Box(f, S.SOLID, S.EDGE, S.R_LG)
        f.title = S.Text(f, 12, S.GOLD)
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetPoint("RIGHT", -44, 0)
        f.title:SetWordWrap(false)
        f.edit = S.Edit(f, 412, 28)
        f.edit:SetPoint("TOPLEFT", 14, -34)
        f.edit:SetPoint("RIGHT", -14, 0)
        f.edit:SetJustifyH("LEFT")
        f.hint = S.Text(f, 12, S.MUTED)
        f.hint:SetPoint("BOTTOMLEFT", 14, 12)
        f.hint:SetPoint("RIGHT", -14, 0)
        f.hint:SetWordWrap(false)
        f.hint:SetText(L.LINK_HINT)
        local function close() f:Hide() end
        local function whole(self) if self.HighlightText then self:HighlightText() end end
        f.close = S.Close(f, close)
        f.close:SetPoint("TOPRIGHT", -4, -2)
        f.edit:SetScript("OnEscapePressed", close)
        f.edit:SetScript("OnEnterPressed", close)
        f.edit:HookScript("OnTextChanged", function(self, user)
            if user and f.url then self:SetText(f.url); whole(self) end
        end)
        f.edit:HookScript("OnMouseUp", whole)
    end
    f.url = url
    f.title:SetText(title and (L.WOWHEAD .. " " .. S.DOT .. " " .. title) or L.WOWHEAD)
    f.edit:SetText(url)
    f:Show()
    if f.Raise then f:Raise() end
    if f.edit.SetFocus then f.edit:SetFocus() end
    if f.edit.HighlightText then f.edit:HighlightText() end
    return f
end

-- While the world map a click opened shows, the window (and the hub around it) lies under it.
local lowered
function ns.MapClosed()
    if not lowered then return end
    for _, e in ipairs(lowered) do e[1]:SetFrameStrata(e[2]) end
    lowered = nil
end
function ns.BehindMap()
    local map = _G.WorldMapFrame
    if lowered or not frame or not frame:IsShown() or not map then return end
    lowered = {}
    local f = frame
    while f and f ~= UIParent and #lowered < 6 do
        local strata = f:GetFrameStrata()
        lowered[#lowered + 1] = { f, type(strata) == "string" and strata or "DIALOG" }
        f:SetFrameStrata("LOW")
        f = f:GetParent()
    end
    if not rawget(ns, "mapHooked") and map.HookScript then
        ns.mapHooked = true
        map:HookScript("OnHide", ns.MapClosed)
        frame:HookScript("OnHide", ns.MapClosed)
    end
end

-- A text's width; the fake clients of the tests measure nothing, so a guess stands in.
local ruler
local widths, widthsN = {}, 0
local function measure(text, size, face)
    text = tostring(text or "")
    if text == "" then return 0 end
    local key = (size or 12) .. (face or "") .. text
    if widths[key] then return widths[key] end
    if not ruler then
        ruler = S.Text(frame or UIParent, 12)
        ruler:Hide()
    end
    S.SetFont(ruler, size or 12, nil, face or "body")
    ruler:SetText(text)
    local w = tonumber((ruler:GetStringWidth())) or 0
    if w <= 0 then
        local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "xx")
        w = #plain * 6.5
    end
    w = math.ceil(w)
    -- names that are still loading change, so the cache is thrown away when it grows
    if widthsN > 4000 then widths, widthsN = {}, 0 end
    widths[key], widthsN = w, widthsN + 1
    return w
end

-- The count at the right of the page tabs: as wide as its text and never over the last tab; a
-- long one gives way to its short form.
local function showCount(text, short)
    local room = S.WIDE_W - 2 * S.PAD - (tabs and tabs.frame:GetWidth() or 0) - 16
    if short and measure(text) > room then text = short end
    countText:SetText(text)
    countText:SetWidth(math.max(1, math.min(room, measure(text) + 4)))
end

-- The room a row keeps for a skill level: three of the widest digits in the row's font and the
-- gap to what stands left of it.
local skillRoom
local function skillW()
    if not skillRoom then
        skillRoom = math.max(28, math.max(measure("000"), measure("444"), measure("888")) + 8)
    end
    return skillRoom
end
ns.SkillW = skillW

-- Marks ---------------------------------------------------------------------------------------------
-- A state shows by its shape, so it reads without its colour: a tick is "learned" or "you have
-- it", a dot "can get now", a ring "locked" (skill, reputation or currency short), a padlock a
-- standing that is still closed.

local MARK_OF = { known = "check", have = "check", alt = "check", can = "dot", learn = "dot", skill = "ring", rep = "ring",
                  cost = "ring", class = "lock", rank = "lock", side = "lock", closed = "lock", low = "lock",
                  questdone = "lock" }
local MARK_COLOR = { check = S.GOOD, dot = S.WARN, ring = S.BAD, lock = S.FAINT }
function ns.MarkOf(state)
    local kind = MARK_OF[state]
    return kind, kind and MARK_COLOR[kind] or nil
end

local function newMark(parent)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(12, 12)
    local function line(x1, y1, x2, y2)
        local l = m:CreateLine(nil, "OVERLAY")
        l:SetThickness(1.6)
        l:SetStartPoint("TOPLEFT", m, x1, y1)
        l:SetEndPoint("TOPLEFT", m, x2, y2)
        return l
    end
    local function shape(file, w, h)
        local t = m:CreateTexture(nil, "OVERLAY")
        t:SetTexture(file)
        t:SetSize(w, h)
        return t
    end
    m.tick = { line(1.5, -6.5, 4.5, -9.5), line(4.5, -9.5, 10.5, -3) }
    m.dot = shape(S.ROUND, 8, 8)
    m.dot:SetPoint("CENTER")
    m.ring = shape(RING, 10, 10)
    m.ring:SetPoint("CENTER")
    m.body = shape(WHITE, 8, 6)
    m.body:SetPoint("BOTTOM", 0, 1)
    m.bow = shape(BOW, 6, 4)
    m.bow:SetTexCoord(0, 1, 0, 0.5)
    m.bow:SetPoint("BOTTOM", m.body, "TOP", 0, 0)
    function m:Set(kind, c)
        c = c or MARK_COLOR[kind] or S.MUTED
        self.kind = kind
        for _, l in ipairs(self.tick) do
            l:SetShown(kind == "check")
            l:SetColorTexture(c[1], c[2], c[3], 1)
        end
        self.dot:SetShown(kind == "dot")
        self.ring:SetShown(kind == "ring")
        self.body:SetShown(kind == "lock")
        self.bow:SetShown(kind == "lock")
        for _, t in ipairs({ self.dot, self.ring, self.body, self.bow }) do t:SetVertexColor(c[1], c[2], c[3], 1) end
    end
    m:Set(nil)
    return m
end

-- What a row is --------------------------------------------------------------------------------------
-- A view is one cell of the list: { recipe or entry, key (its wish key), state, arg } and, once
-- it is drawn, what the cell shows (label, icon, num, price, mark...). The list holds every
-- recipe of the game, so a view is worked out only when its cell comes into sight.

local function newView(x, state, arg)
    if x.reagents then return { recipe = x, key = ns.WishKey(x), state = state or x.state, arg = arg or x.arg } end
    return { entry = x, key = ns.WishKey(x), state = state or x.state }
end

-- v.main: the beginning the enchants of the view's block share (ns.MainPrefix), false for none.
local function decorate(v)
    if v.ready then return v end
    v.ready = true
    local e = v.entry
    -- a pattern a faction sells shows as what it teaches to make, not as "Schematic: ..."
    local r = v.recipe or (e and e.spell > 0 and ns.bySpell[e.spell]) or nil
    local name, extra, quality
    if r then
        name, extra = ns.ShortName(r, v.main)
        if ns.IsEnchant(r) then name = S.Cap(name) end
        v.icon = ns.RecipeIcon(r)
        v.full = ns.RecipeName(r)
        if r.item > 0 then quality = ns.ItemQuality(r.item) end
        local rank = ns.Rank(r.line)
        v.num = tostring(r.learn)
        v.numBad = rank > 0 and rank < r.learn
        v.lineIcon = ns.LINE_ICON[r.line]
    else
        name = ns.ItemName(e.item)
        -- a world drop's quality (and a Real item's) is the data's: the client may not have the item yet
        v.icon, v.full = ns.ItemIcon(e.item), name
        quality = (e.world or e.real or e.fair or (e.pvp and e.quality > 0)) and e.quality or ns.ItemQuality(e.item)
        -- one of several items of a name (a ring for each level bracket): its level tells them
        -- apart, in the number column, so a long name never cuts it away. A world drop always
        -- shows the level it asks for.
        local level = (v.twin or e.world) and ns.ReqLevel(e) or 0
        if level > 0 then
            v.num = tostring(level)
            v.numBad = (UnitLevel("player") or 0) < level
        end
        if e.world then v.lineIcon = ns.TYPE_ICON[e.type] end
        -- a piece of a PvP set: its block names the set, the row its slot
        if e.pvp and e.set then
            name = L["SLOT_" .. e.slot:upper()]
            extra = e.role == "epic" and L.PVP_EPIC or L.PVP_RARE
        end
        -- an item of one class shows that class's picture while the list mixes classes
        local classes = e.real and ns.RealClasses(e) or nil
        if classes and #classes == 1 then v.lineIcon = ns.ClassIcon(classes[1]) end
    end
    v.made = r
    -- a tier 0 piece says so with a word after its name, not with a colour
    if e and e.world and e.set then extra = colour(T0_MARK, S.GOLD) end
    v.label = (quality and (S.QualityHex(quality) .. name .. "|r") or name)
        .. (extra and ("  " .. (e and e.world and e.set and extra or colour(extra, S.FAINT))) or "")
    v.name = quality and (S.QualityHex(quality) .. v.full .. "|r") or v.full
    if e and e.world and e.set then v.name = v.name .. "  " .. colour(T0_MARK, S.GOLD) end
    if v.recipe then v.kindIcon = ns.KIND_ICON[r.kind] end
    -- a quest's reward among a faction's goods
    if e and e.quest then v.kindIcon = ns.KIND_ICON.quest end
    if e and e.cost > 0 then
        v.price = e.cur > 0 and number(e.cost) or S.MoneyText(e.cost, true)
        v.priceBad = v.state == "cost"
    end
    if e and e.fair then
        -- a deck's trinket: the cards had; a turn-in: how many it takes, and the tickets it gives
        v.price, v.priceBad = ns.FairPrice(e), v.state == "cost"
        if e.part == "turnin" then
            v.label = v.label .. "  " .. colour("x" .. e.n, S.FAINT)
        end
    end
    if e and e.pvp then
        -- honor (or money) in the price column, the marks beside it, the rank in the number column
        v.price = (e.honor > 0 and number(e.honor)) or (e.copper > 0 and S.MoneyText(e.copper, true)) or nil
        v.priceBad = v.state == "cost"
        v.note = e.marks > 0 and marksTag(e.mark, e.marks) or nil
        if e.rank > 0 then
            v.num = tostring(e.rank)
            v.numBad = (ns.PvpRank() or 0) < e.rank
        end
    end
    v.mark, v.markColor = ns.MarkOf(v.state)
    v.dim = ns.GOT[v.state] or v.state == "closed"
    return v
end


-- Everything about a view, as lines { label, value, colour }, its place on the map and its reagents.
local function recipeFacts(r, state, arg)
    local src = ns.Source(r)
    local rank = ns.Rank(r.line)
    local out = {
        { L.F_PROF, ns.LineName(r.line) },
        { L.F_LEARN, rank > 0 and L.F_OF_YOURS:format(r.learn, rank) or tostring(r.learn),
          rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or nil },
        { L.F_SLOT, L["SLOT_" .. r.slot:upper()] },
        { L.F_SOURCE, src.where and table.concat(src.where, "; ")
                      or L["SRC_" .. (src.quest and "QUEST" or r.kind:upper())] },
    }
    local spot
    if src.kind == "rep" and src.faction then
        local st = ns.Standing(src.faction)
        out[#out + 1] = { L.F_FACTION, st.name .. ", " .. ns.StandingName(src.standing),
                          standingColour(st, src.standing) }
    end
    if src.who then
        spot = ns.Spot(src.npc)
        local where = spot and spot.zone and (src.who .. ", " .. spot.zone) or src.who
        if (src.more or 0) > 0 then where = where .. " " .. L.AND_MORE:format(src.more) end
        out[#out + 1] = { L.F_WHO, where }
    end
    local cost = ns.CostText(src.cost, src.cur)
    if cost then
        local c
        if src.cur and src.cur > 0 then
            local have = ns.Currency(src.cur).have
            cost = L.F_OF_YOURS:format(cost, ns.Number(have))
            c = have >= src.cost and S.GOOD or S.BAD
        end
        out[#out + 1] = { L.F_COST, cost, c }
    end
    local text, c = ns.StateText(state, arg)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, r.reagents
end

-- A world drop: its type and slot, the levels, where it comes from.
local function dropFacts(e, state)
    local out = {
        { L.F_TYPE, ns.TypeName(e.type) },
        { L.F_SLOT, L["SLOT_" .. e.slot:upper()] },
    }
    local level, mine = ns.ReqLevel(e), UnitLevel("player") or 0
    if level > 0 then out[#out + 1] = { L.F_LEVEL, tostring(level), mine < level and S.BAD or nil } end
    if e.ilvl > 0 then out[#out + 1] = { L.F_ILVL, tostring(e.ilvl) } end
    local t0 = ns.T0(e)
    if t0 then
        out[#out + 1] = { L.F_SET, L.SET_OF:format(t0.name, ns.PlayerClassName(t0.class)), S.GOLD }
        for i, line in ipairs(ns.T0Where(e) or {}) do out[#out + 1] = { i == 1 and L.F_DROPS or " ", line } end
    else
        out[#out + 1] = { L.F_SOURCE, L.SRC_WORLD }
    end
    local text, c = ns.StateText(state)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, nil, {}
end

-- A slot's name and picture for a Real item: relics are worn in the ranged slot.
local function realSlot(key)
    if key == "ranged" then return L.SLOT_RELIC, RELIC_ICON end
    return L["SLOT_" .. key:upper()], ns.SLOT_ICON[key]
end
-- "Druid", "Druid, Shaman": the classes an item names, and whether this character is one of them.
local function classNames(e)
    local names = {}
    for i, id in ipairs(ns.RealClasses(e)) do names[i] = ns.PlayerClassName(id) end
    return table.concat(names, ", "), ns.RealFits(e, ns.MyClass())
end

-- An item sold for Reals: what it is, who it is for, its price beside the Reals held, the vendor.
local function realFacts(e, state)
    local out = {}
    if e.class == 4 then out[#out + 1] = { L.F_TYPE, ns.TypeName(e.type) } end
    out[#out + 1] = { L.F_SLOT, (realSlot(e.slot)) }
    if e.classes > 0 then
        local names, fits = classNames(e)
        out[#out + 1] = { L.F_CLASS, names, (not fits) and S.BAD or nil }
    end
    local level, mine = ns.ReqLevel(e), UnitLevel("player") or 0
    if level > 0 then out[#out + 1] = { L.F_LEVEL, tostring(level), mine < level and S.BAD or nil } end
    if e.ilvl > 0 and e.class == 4 then out[#out + 1] = { L.F_ILVL, tostring(e.ilvl) } end
    local have = ns.Reals().have
    out[#out + 1] = { L.F_COST, L.F_OF_YOURS:format(ns.CostText(e.cost, e.cur), ns.Number(have)),
                      have >= e.cost and S.GOOD or S.BAD }
    local spot = ns.Spot(e.npc)
    if spot and spot.who ~= "" then
        out[#out + 1] = { L.F_WHO, spot.zone and (spot.who .. ", " .. spot.zone) or spot.who }
    end
    local text, c = ns.StateText(state, e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, {}
end

-- What a row of the faire shows in its price column: a price in tickets, the cards had of a
-- deck; a turn-in what one of its tickets costs at the auction, else the tickets it gives.
function ns.FairPrice(e)
    if e.cost > 0 then return number(e.cost) end
    if e.part == "deck" then
        local have, of = ns.FairCards(e)
        return have .. "/" .. of
    end
    if e.part == "turnin" then
        local per = ns.FairTicketCost(e)
        return per and S.MoneyText(per, true) or ("+" .. e.give)
    end
    return nil
end
-- "500 reputation (yours: 320)": where a tier of turn-ins closes.
local function fairUntil(e)
    return L.FAIR_UNTIL:format(number(e.cap), number(ns.FairRep().earned))
end
-- An entry of the Darkmoon Faire: what it takes, what it gives, who has it.
local function fairFacts(e, state)
    local out = {}
    if e.kind == "gear" then
        out[#out + 1] = { L.F_TYPE, ns.TypeName(e.type) }
        out[#out + 1] = { L.F_SLOT, L["SLOT_" .. e.slot:upper()] }
    end
    local level, mine = e.part == "turnin" and (e.ql or 0) or ns.ReqLevel(e), UnitLevel("player") or 0
    if level > 1 then out[#out + 1] = { L.F_LEVEL, tostring(level), mine < level and S.BAD or nil } end
    if e.part == "deck" then
        local have, of = ns.FairCards(e)
        out[#out + 1] = { L.F_FAIR_DECK, ns.ItemName(e.deck) .. ", " .. L.S_FAIR_CARDS:format(have, of),
                          have >= of and S.GOOD or nil }
    elseif e.part == "turnin" then
        out[#out + 1] = { L.F_FAIR_HAND, ns.ItemName(e.item) .. " x" .. e.n }
        out[#out + 1] = { L.F_FAIR_GIVES, L.FAIR_GIVE:format(e.give), S.GOLD }
        out[#out + 1] = { L.F_FAIR_TIER, fairUntil(e), state == "closed" and S.BAD or nil }
        local per = ns.FairTicketCost(e)
        if per then out[#out + 1] = { L.F_FAIR_PER_TICKET, S.MoneyText(per, true) } end
    elseif e.cost > 0 then
        local have = ns.FairTickets().have
        out[#out + 1] = { L.F_COST, L.F_OF_YOURS:format(ns.CostText(e.cost, e.cur), ns.Number(have)),
                          have >= e.cost and S.GOOD or S.BAD }
    end
    local spot = ns.Spot(e.npc)
    if spot and spot.who ~= "" then
        out[#out + 1] = { L.F_WHO, spot.zone and (spot.who .. ", " .. spot.zone) or spot.who }
    end
    local text, c = ns.StateText(state, e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, {}
end

local pvpFacts
local function entryFacts(e, state, arg)
    if e.pvp then return pvpFacts(e, state, arg) end
    if e.fair then return fairFacts(e, state) end
    if e.world then return dropFacts(e, state) end
    if e.real then return realFacts(e, state) end
    local st, ask = ns.Standing(e.faction), ns.AskStanding(e) or e.standing
    local out = {
        { L.F_FACTION, st.name .. ", " .. ns.StandingName(ask), standingColour(st, ask) },
    }
    if e.quest then table.insert(out, 1, { L.F_SOURCE, L.SRC_QUEST }) end
    local level = ns.ReqLevel(e)
    if level > 0 and e.spell == 0 then out[#out + 1] = { L.F_LEVEL, tostring(level) } end
    local cost = ns.CostText(e.cost, e.cur)
    if cost then
        local have = e.cur > 0 and ns.Currency(e.cur).have or nil
        out[#out + 1] = { L.F_COST, have and L.F_OF_YOURS:format(cost, ns.Number(have)) or cost,
                          have and (have >= e.cost and S.GOOD or S.BAD) or nil }
    end
    local spot = ns.Spot(e.npc)
    if spot and spot.who ~= "" then
        out[#out + 1] = { L.F_WHO, spot.zone and (spot.who .. ", " .. spot.zone) or spot.who }
    end
    local r = e.spell > 0 and ns.bySpell[e.spell] or nil
    if r then
        local rank = ns.Rank(r.line)
        out[#out + 1] = { L.F_TEACHES, ns.RecipeName(r) }
        out[#out + 1] = { ns.LineName(r.line), rank > 0 and L.F_OF_YOURS:format(r.learn, rank) or tostring(r.learn),
                          rank > 0 and (rank >= r.learn and S.GOOD or S.BAD) or nil }
    elseif not e.quest then
        out[#out + 1] = { L.F_SOURCE, L["KIND_" .. e.kind:upper()] }
    end
    local text, c = ns.StateText(state, e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, r and r.reagents or {}
end

-- What WoW Forever does not have yet says so before the state, the last fact.
local function goneFact(out, x)
    local g = ns.Gone(x)
    if g then table.insert(out, math.max(1, #out), { L.F_GONE, L["GONE_" .. g], S.WARN }) end
    return out
end
local function factsOf(v)
    if v.recipe then
        local out, spot, mats = recipeFacts(v.recipe, v.state, v.arg)
        return goneFact(out, v.recipe), spot, mats
    end
    local out, spot, mats = entryFacts(v.entry, v.state, v.arg)
    return goneFact(out, v.entry), spot, mats
end
ns.FactsOf = factsOf

-- Tooltips ----------------------------------------------------------------------------------------
-- A row shows the game's own tooltip of its item (an enchant: of its spell) and under it all we
-- know: the profession and its skill levels, where it comes from, the price and the reagents.

local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function showTip(self)
    local v = rawget(self, "tipOf")
    if not (GameTooltip and v) then return end
    GameTooltip:SetOwner(self, rawget(self, "tipAnchor") or "ANCHOR_RIGHT")
    local r, e = v.recipe, v.entry
    local item = (e and e.item) or (r and r.item > 0 and r.item) or nil
    if item and GameTooltip.SetItemByID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item) then
        GameTooltip:SetItemByID(item)
    elseif r and item == nil and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(r.spell)
    else
        GameTooltip:AddLine(v.name or "...", 1, 1, 1)
    end
    local m = S.MUTED
    GameTooltip:AddLine(" ")
    local facts, _, reagents = factsOf(v)
    for _, f in ipairs(facts) do
        local c = f[3] or S.TEXT
        GameTooltip:AddDoubleLine(f[1], f[2], m[1], m[2], m[3], c[1], c[2], c[3])
    end
    r = r or (e and e.spell > 0 and ns.bySpell[e.spell]) or nil
    if r and r.yellow > 0 and r.grey > 0 then
        local line = ns.SkillLines(r)[2]
        if line then GameTooltip:AddDoubleLine(line[1], line[2], m[1], m[2], m[3], 1, 1, 1) end
    end
    if #reagents > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.REAGENTS, S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3])
        for _, mat in ipairs(reagents) do
            local have = C_Item.GetItemCount and C_Item.GetItemCount(mat[1], true) or 0
            local c = have >= mat[2] and S.GOOD or S.TEXT
            GameTooltip:AddDoubleLine(S.IconTag(ns.ItemIcon(mat[1]), 14) .. " " .. ns.ItemName(mat[1]),
                have .. "/" .. mat[2], 1, 1, 1, c[1], c[2], c[3])
        end
        local sum = ns.CraftCostText(ns.CraftCost(r))
        if sum then GameTooltip:AddDoubleLine(L.COST_SUM, sum, m[1], m[2], m[3], 1, 1, 1) end
    end
    local ah = ns.AuctionText(ns.AuctionOf(v.recipe or v.entry))
    if ah then GameTooltip:AddDoubleLine(L.F_AUCTION, ah, m[1], m[2], m[3], 1, 1, 1) end
    if rawget(self, "tipClicks") then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.TIP_CLICKS, S.FAINT[1], S.FAINT[2], S.FAINT[3], true)
    end
    GameTooltip:Show()
end
local function tipOn(f, v, anchor)
    rawset(f, "tipOf", v)
    rawset(f, "tipAnchor", anchor)
    if not rawget(f, "tipSet") then
        rawset(f, "tipSet", true)
        f:HookScript("OnEnter", showTip)
        f:HookScript("OnLeave", hideTip)
    end
end
local function textTip(f)
    f:HookScript("OnEnter", function(self)
        local t = rawget(self, "tip")
        if not (GameTooltip and t) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t, 1, 1, 1, true)
        if rawget(self, "tip2") then GameTooltip:AddLine(self.tip2, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    f:HookScript("OnLeave", hideTip)
end

local function goneSig() return ns.db and ns.db.showGone and "g" or "" end

-- Drop-down lists -------------------------------------------------------------------------------------
-- One menu for every filter: a frame of UIParent over everything (the hub is a toplevel window
-- whose level climbs, so a child of the window would end up under its cards). A long list
-- (the factions) breaks into columns, so it never scrolls.

local menu, openMenu
local function closeMenu() if menu and menu:IsShown() then menu:Hide() end end

local function menuRow(m)
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(MENU_ROW)
    S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
    r.icon = S.IconBox(r, 16)
    r.icon:SetPoint("LEFT", 6, 0)
    r.right = S.Text(r, 12, S.FAINT)
    r.right:SetPoint("RIGHT", -8, 0)
    -- an on/off row (`switch`) shows a small switch at the right; the row takes the click
    r.sw = S.MiniSwitch(r)
    r.sw:SetPoint("RIGHT", -2, 0)
    r.sw:EnableMouse(false)
    r.sw:Hide()
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if not self.it or self.it.head then return end
        if not self.it.on then S.Fill(self, S.RAISED_HOVER) end
        if self.it.tip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.it.tip, 1, 1, 1, true)
            GameTooltip:Show()
            if GameTooltip.SetFrameStrata then GameTooltip:SetFrameStrata("TOOLTIP") end
            if GameTooltip.Raise then GameTooltip:Raise() end
        end
    end)
    r:SetScript("OnLeave", function(self)
        hideTip()
        if self.it and not self.it.head and not self.it.on then S.Fill(self, S.CLEAR) end
    end)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    -- a right-click does the row's second thing (a faction's star) and keeps the list open
    r:SetScript("OnClick", function(self, button)
        local it = self.it
        if not it or it.head then return end
        if button == "RightButton" then
            if it.alt then
                local owner = m.owner
                it.alt()
                if owner and m:IsShown() then m.owner = nil; openMenu(owner, owner.items()) end
            end
            return
        end
        if it.switch ~= nil then
            -- a switch keeps the list open, drawn again with its new state
            local owner = m.owner
            if it.pick then it.pick() end
            if owner and m:IsShown() then m.owner = nil; openMenu(owner, owner.items()) end
            return
        end
        m:Hide()
        if it.pick then it.pick() end
    end)
    return r
end

-- items: { { text, right, icon, on, tip, pick, switch } or { head = text } }; an item with
-- `switch` (true or false) is an on/off setting: a switch at its right, a click flips it.
function openMenu(owner, items)
    if menu and menu:IsShown() and menu.owner == owner then menu:Hide(); return end
    local m = menu
    if not m then
        m = CreateFrame("Frame", nil, UIParent)
        menu = m
        m:SetFrameStrata("TOOLTIP")
        m:EnableMouse(true)
        S.Box(m, S.SOLID, S.EDGE, S.R_MD)
        m.catch = CreateFrame("Button", nil, UIParent)
        m.catch:SetFrameStrata("TOOLTIP")
        m.catch:SetAllPoints(UIParent)
        m.catch:SetScript("OnClick", function() m:Hide() end)
        -- a veil over the window while the menu is open, so the list beside the menu does not
        -- read as part of it
        m.veil = m.catch:CreateTexture(nil, "BACKGROUND")
        m.veil:SetTexture(WHITE)
        m.veil:SetVertexColor(0, 0, 0, 0.5)
        m.catch:Hide()
        m:SetScript("OnHide", function(self) self.catch:Hide(); self.owner = nil end)
        m.rows = {}
    end
    m.owner = owner
    local a, b = owner:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(a) == "number" and type(b) == "number" and b > 0 then m:SetScale(a / b) end
    m.catch:SetFrameLevel(1)
    m:SetFrameLevel(10)
    m.veil:ClearAllPoints()
    if frame then
        m.veil:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        m.veil:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    end
    m.veil:SetShown(frame ~= nil)
    local cols = math.max(1, math.ceil(#items / MENU_ROWS))
    local per = math.ceil(#items / cols)
    -- a head marked `col` starts a column of its own (armour beside weapons)
    local place, col, row, tall = {}, 0, 0, 0
    for _, it in ipairs(items) do
        if it.col then per = MENU_ROWS end
    end
    for i, it in ipairs(items) do
        if row >= per or (it.col and row > 0) then col, row = col + 1, 0 end
        place[i] = { col, row }
        row = row + 1
        tall = math.max(tall, row)
    end
    cols = col + 1
    local w = math.max(owner:GetWidth(), rawget(owner, "menuW") or 180)
    -- a list in columns (the factions) takes the whole width of the list under it
    local fill = rawget(owner, "menuFill")
    if fill and cols > 1 then w = math.floor(fill / cols) end
    for i, it in ipairs(items) do
        local r = m.rows[i]
        if not r then
            r = menuRow(m)
            m.rows[i] = r
        end
        r.it = it
        r:SetWidth(w - 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3 + place[i][1] * w, -3 - place[i][2] * MENU_ROW)
        local head = it.head ~= nil
        r.icon:SetShown(not head and it.icon ~= nil)
        if it.icon then r.icon:SetIcon(it.icon) end
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", (head or not it.icon) and 8 or 28, 0)
        r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        S.SetFont(r.text, 12, nil, head and "bold" or "body")
        r.text:SetText(head and S.Upper(it.head) or it.text)
        r.text:SetTextColor(unpack((head and S.GOLD_DIM) or (it.on and S.Accent()) or S.TEXT))
        r.right:SetText(it.right or "")
        r.sw:SetShown(it.switch ~= nil)
        if it.switch ~= nil then r.sw:SetChecked(it.switch) end
        r.right:ClearAllPoints()
        r.right:SetPoint("RIGHT", it.switch ~= nil and -44 or -8, 0)
        S.Fill(r, it.on and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        r:Show()
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(cols * w, tall * MENU_ROW + 6)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
    m.catch:Show()
    m:Show()
    return m
end
ns.OpenMenu, ns.CloseMenu = openMenu, closeMenu

-- The button of a drop-down list: an icon, the chosen value and a small arrow drawn from bars
-- (the game's fonts have no arrow sign). items() gives the list when it opens.
local function dropdown(parent, width, tip, items)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 28)
    S.Box(b, S.INPUT, S.LINE, S.R_MD)
    b.icon = S.IconBox(b, 18)
    b.icon:SetPoint("LEFT", 6, 0)
    b.arrow = CreateFrame("Frame", nil, b)
    b.arrow:SetSize(9, 5)
    b.arrow:SetPoint("RIGHT", -8, -1)
    local c = S.MUTED
    for i, width in ipairs({ 9, 7, 5, 3, 1 }) do
        local t = b.arrow:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetVertexColor(c[1], c[2], c[3], 1)
        t:SetSize(width, 1)
        t:SetPoint("TOP", 0, 1 - i)
    end
    -- at the right: the skill of the chosen profession, the standing with the chosen faction
    b.right = S.Text(b, 12, S.GOLD_DIM)
    b.right:SetPoint("RIGHT", b.arrow, "LEFT", -6, 0)
    b.right:SetJustifyH("RIGHT")
    b.right:SetWordWrap(false)
    b.text = S.Text(b, 12)
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.text:SetPoint("RIGHT", b.right, "LEFT", -5, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.items = items
    b.tip = tip
    b:SetScript("OnClick", function(self) hideTip(); openMenu(self, self.items()) end)
    b:SetScript("OnEnter", function(self) S.SetBorder(self, S.Accent()) end)
    b:SetScript("OnLeave", function(self) S.SetBorder(self, S.LINE) end)
    textTip(b)
    function b:Set(text, icon, right, color)
        self.text:SetText(text)
        self.icon:SetIcon(icon)
        self.right:SetText(right or "")
        self.right:SetTextColor(unpack(color or S.GOLD_DIM))
        self.tip2 = (right and right ~= "") and (text .. ", " .. right) or text
    end
    return b
end


-- Chips --------------------------------------------------------------------------------------------
-- The slots of a profession (on Reputations: the professions of a faction's patterns) as round
-- chips with their names and counts, in one row or, when that is too narrow, in two. Only a list
-- too long for two rows goes back to one row where the chosen chip and "All" keep a name, then
-- the chips move closer, then the chosen one loses its name too.

local function buildChips(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(listW(), D.CHIP)
    f.pool = {}
    local function chip(i)
        local b = f.pool[i]
        if b then return b end
        b = CreateFrame("Button", nil, f)
        b:SetHeight(D.CHIP)
        -- the row is higher than the chip, so a finger finds it
        if b.SetHitRectInsets then b:SetHitRectInsets(0, 0, -4, -4) end
        S.Box(b, S.CLEAR, S.CLEAR, 11)
        b.icon = S.IconBox(b, 16)
        b.label = S.Text(b, 12)
        b.label:SetWordWrap(false)
        b.count = S.Text(b, 12, S.FAINT)
        b.count:SetWordWrap(false)
        b:SetScript("OnEnter", function(self)
            if self.it and not self.it.on then S.Fill(self, S.RAISED_HOVER) end
        end)
        b:SetScript("OnLeave", function(self)
            if self.it and not self.it.on then S.Fill(self, { 1, 1, 1, 0.03 }) end
        end)
        b:SetScript("OnClick", function(self)
            hideTip()
            if self.it and self.it.pick then self.it.pick() end
        end)
        textTip(b)
        f.pool[i] = b
        return b
    end
    -- items: { { key, label, icon, count, on, all (the "All" chip), pick } }.
    function f:Set(items)
        self.items = items
        self:SetWidth(listW())
        local function lay(level, rows, apply)
            local pad, gap = level >= 3 and 4 or 6, level >= 3 and 3 or 4
            local function width(it)
                local label = level == 1 or it.all or (it.on and level < 4)
                local count = it.count ~= nil and (level <= 2 or it.all or it.on)
                local lw = label and measure(it.label) or 0
                local cw = count and measure(tostring(it.count)) or 0
                return pad + 16 + (label and 5 + lw or 0) + (count and 6 + cw or 0) + pad + ((label or count) and 2 or 0),
                    label, count, lw
            end
            -- a chip at the right of the first row keeps its room there
            local rightW = 0
            for _, it in ipairs(items) do if it.right then rightW = width(it) + gap end end
            local x, row = 0, 1
            for i, it in ipairs(items) do
                local w, label, count, lw = width(it)
                local limit = listW() - (row == 1 and not it.right and rightW or 0)
                if rows > 1 and x > 0 and not it.right and x + w > limit then x, row = 0, row + 1 end
                if apply then
                    local b = chip(i)
                    b.it, b.tip, b.tip2 = it, it.label, it.tip or (it.count and L.COUNT:format(it.count)) or nil
                    b:SetWidth(w)
                    b:ClearAllPoints()
                    if it.right and row == 1 then
                        b:SetPoint("TOPRIGHT", 0, 0)       -- a filter beside the slots stands apart, at the right
                    else
                        b:SetPoint("TOPLEFT", x, -(row - 1) * (D.CHIP + D.CHIP_GAP))
                    end
                    b.icon:ClearAllPoints()
                    b.icon:SetPoint("LEFT", pad, 0)
                    b.icon:SetIcon(it.icon)
                    b.label:SetShown(label)
                    b.label:ClearAllPoints()
                    b.label:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
                    b.label:SetText(it.label)
                    b.label:SetTextColor(unpack(it.on and S.TEXT or S.MUTED))
                    b.count:SetShown(count)
                    b.count:ClearAllPoints()
                    b.count:SetPoint("LEFT", b.icon, "RIGHT", (label and 5 + lw or 0) + 6, 0)
                    b.count:SetText(it.count and tostring(it.count) or "")
                    S.Fill(b, it.on and SELECTED or { 1, 1, 1, 0.03 })
                    S.SetBorder(b, it.on and S.FILL_EDGE or S.CLEAR)
                    b:Show()
                end
                x = x + w + gap
            end
            return x - gap, row
        end
        -- every chip keeps its name: in one row, else in up to CHIP_ROWS (the wish panel takes
        -- some width); only a list too long for them goes back to one row of icons with counts
        local level, rows = 1, 1
        if lay(1, 1) > listW() then
            local need = select(2, lay(1, ns.CHIP_ROWS))
            if need <= ns.CHIP_ROWS then
                rows = need
            else
                level = 2
                while level < 4 and lay(level, 1) > listW() do level = level + 1 end
                -- even icons alone do not fit one row: they wrap
                if lay(level, 1) > listW() then rows = math.min(ns.CHIP_ROWS, select(2, lay(level, ns.CHIP_ROWS))) end
            end
        end
        self.level, self.rows = level, rows
        self:SetHeight(rows * D.CHIP + (rows - 1) * D.CHIP_GAP)
        lay(level, rows, true)
        for i = #items + 1, #self.pool do self.pool[i]:Hide() end
    end
    -- the room the chips take in the list's card
    function f:Room() return (self.rows or 1) * D.CHIP + ((self.rows or 1) - 1) * D.CHIP_GAP + (D.CHIPS - D.CHIP) end
    return f
end

-- The list ------------------------------------------------------------------------------------------
-- Blocks under each other on one sheet behind a clipping window; the wheel and the bar move the
-- sheet by pixels. A block is a box with a head and its rows in columns. Only the cells in sight
-- have frames: the list holds hundreds of recipes.

ns.CHIP_ROWS = 3
local SEARCH_MIN = 110

local function newCell(g, P)
    local c = CreateFrame("Button", nil, g.sheet)
    c:SetFrameLevel((tonumber(g.sheet:GetFrameLevel()) or 0) + 3)
    c:SetHeight(D.LINE)
    S.Box(c, S.CLEAR, S.CLEAR, S.R_SM)
    c.icon = S.IconBox(c, 16)
    c.icon:SetPoint("LEFT", 3, 0)
    c.star = c.icon:CreateTexture(nil, "OVERLAY")
    c.star:SetTexture(WISH_STAR)
    c.star:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    c.star:SetSize(11, 11)
    c.star:SetPoint("CENTER", c.icon, "TOPLEFT", 2, -2)
    c.mark = newMark(c)
    c.mark:SetPoint("RIGHT", -4, 0)
    local function right(color)
        local t = S.Text(c, 12, color)
        t:SetJustifyH("RIGHT")
        t:SetWordWrap(false)
        return t
    end
    -- the skill has no width of its own: a text with one, a pixel too narrow for the font the
    -- game draws, ends in "..." ("3..." for 300). Its room in the row is skillW().
    c.price, c.num, c.note = right(S.GOLD_DIM), right(S.FAINT), right(S.MUTED)
    local function small()
        local t = c:CreateTexture(nil, "ARTWORK")
        t:SetSize(14, 14)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        S.RoundMask(c, t)
        return t
    end
    c.kind, c.prof = small(), small()
    c.name = S.Text(c, 12)
    c.name:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c:SetScript("OnEnter", function(self)
        if self.view and self.view.key ~= P.selected then S.Fill(self, S.RAISED_HOVER) end
    end)
    c:SetScript("OnLeave", function(self)
        if self.view and self.view.key ~= P.selected then S.Fill(self, S.CLEAR) end
    end)
    if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    c:SetScript("OnClick", function(self, button) ns.ClickRow(P, self.view, button) end)
    rawset(c, "tipClicks", true)
    return c
end

local function fillCell(c, v, P, b)
    decorate(v)
    c.view = v
    local on = v.key == P.selected
    S.Fill(c, on and SELECTED or S.CLEAR)
    S.SetBorder(c, on and S.FILL_EDGE or S.CLEAR)
    tipOn(c, v)
    c.icon:SetIcon(v.icon)
    c.icon:SetAlpha(v.dim and 0.6 or 1)
    c.star:SetShown(ns.Wished(v.recipe or v.entry))
    c.mark:Set(v.mark, v.markColor)
    -- from the right edge: the mark, the price, the skill, the note, the source and the profession
    local x = -20
    c.price:SetShown(P.priceW ~= nil)
    if P.priceW then
        c.price:SetPoint("RIGHT", x, 0)
        c.price:SetWidth(P.priceW)
        c.price:SetText(v.price or "")
        c.price:SetTextColor(unpack(v.priceBad and S.BAD or S.GOLD_DIM))
        x = x - P.priceW - 6
    end
    c.num:SetShown(P.skill == true)
    if P.skill then
        c.num:SetPoint("RIGHT", x, 0)
        c.num:SetText(v.num or "")
        c.num:SetTextColor(unpack(v.numBad and S.BAD or S.FAINT))
        x = x - skillW()
    end
    c.note:SetShown(P.noteW ~= nil)
    if P.noteW then
        c.note:SetPoint("RIGHT", x, 0)
        c.note:SetWidth(P.noteW)
        c.note:SetText(v.note or "")
        x = x - P.noteW - 6
    end
    local kind = (P.showKind or (v.entry and v.entry.quest)) and v.kindIcon or nil
    c.kind:SetShown(kind ~= nil)
    if kind then
        c.kind:SetTexture(kind)
        c.kind:SetPoint("RIGHT", x, 0)
        x = x - 18
    end
    local prof = P.showProf and v.lineIcon or nil
    c.prof:SetShown(prof ~= nil)
    if prof then
        c.prof:SetTexture(prof)
        c.prof:SetPoint("RIGHT", x, 0)
        x = x - 18
    end
    c.name:SetPoint("RIGHT", x - 2, 0)
    c.name:SetText(v.label)
    c.name:SetAlpha(v.dim and 0.6 or 1)
    c:SetAlpha(b.dimmed and 0.5 or 1)
    c:Show()
end

local function newBox(g)
    local f = CreateFrame("Frame", nil, g.sheet)
    f:SetFrameLevel((tonumber(g.sheet:GetFrameLevel()) or 0) + 1)
    S.Box(f, { 1, 1, 1, 0.02 }, S.LINE, S.R_MD)
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("TOPLEFT", 1, -1)
    h:SetPoint("TOPRIGHT", -1, -1)
    h:SetHeight(D.HEAD - 1)
    S.Box(h, { 1, 0.925, 0.784, 0.05 }, S.CLEAR, S.R_SM, "top")
    f.head = h
    f.rule = S.Divider(f)
    f.rule:SetHeight(1)
    f.rule:SetPoint("TOPLEFT", 1, -D.HEAD)
    f.rule:SetPoint("TOPRIGHT", -1, -D.HEAD)
    f.cuts = {}
    for i = 1, 2 do
        f.cuts[i] = S.Divider(f)
        f.cuts[i]:SetWidth(1)
    end
    f.icon = S.IconBox(h, 16)
    f.icon:SetPoint("LEFT", 5, 0)
    f.disc = S.Circle(h, 10, S.MUTED, "ARTWORK")
    f.disc:SetPoint("LEFT", 8, 0)
    f.sign = newMark(h)
    f.sign:SetPoint("LEFT", 7, 0)
    f.title = S.Text(h, 12, S.GOLD_DIM, nil, "bold")
    f.title:SetPoint("LEFT", 27, 0)
    f.title:SetWordWrap(false)
    f.right = S.Text(h, 12, S.MUTED)
    f.right:SetPoint("RIGHT", -8, 0)
    f.right:SetJustifyH("RIGHT")
    f.right:SetWordWrap(false)
    f.rmark = newMark(h)
    f.rmark:SetPoint("RIGHT", f.right, "LEFT", -4, 0)
    f.bar = S.Progress(h, 6)
    f.bar:SetWidth(110)
    f.bar:SetPoint("RIGHT", f.right, "LEFT", -8, 0)
    return f
end

-- b: { title, count, icon | disc (a colour) | sign (a mark), right, rightColor, rmark, share
-- (a bar, 0..1), accent, dimmed, main, views }.
local function fillBox(f, b, g)
    for i, t in ipairs(f.cuts) do
        t:SetShown(i < g.cols)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", math.floor(g.colW * i), -D.HEAD - 1)
        t:SetPoint("BOTTOMLEFT", math.floor(g.colW * i), 1)
    end
    f.icon:SetShown(b.icon ~= nil)
    if b.icon then f.icon:SetIcon(b.icon) end
    f.disc:SetShown(b.disc ~= nil)
    if b.disc then f.disc:SetVertexColor(b.disc[1], b.disc[2], b.disc[3], b.dimmed and 0.6 or 1) end
    f.sign:Set(b.sign, b.signColor)
    -- one text, so the count never sits on the title whatever the font measures
    f.title:SetText(S.Upper(b.title or "") .. (b.count and ("  " .. colour(b.count, S.FAINT)) or ""))
    f.title:SetTextColor(unpack(b.dimmed and S.FAINT or S.GOLD_DIM))
    f.right:SetText(b.right or "")
    f.right:SetTextColor(unpack(b.rightColor or S.MUTED))
    f.rmark:Set(b.rmark, b.rmarkColor)
    f.bar:SetShown(b.share ~= nil)
    if b.share then f.bar:Set(b.share, S.GOOD) end
    S.SetBorder(f, b.accent and S.EDGE or S.LINE)
    f:Show()
end

local function buildList(card, P)
    local g = CreateFrame("Frame", nil, card)
    if g.SetClipsChildren then g:SetClipsChildren(true) end
    g.blocks, g.cells, g.boxes = {}, {}, {}
    g.offset, g.total, g.shown, g.line = 0, 0, 0, D.LINE
    g.cols, g.colW = P.cols, boxW() / P.cols
    g.sheet = CreateFrame("Frame", nil, g)
    g.sheet:SetSize(boxW(), 1)
    g.sheet:SetPoint("TOPLEFT")
    local bar = CreateFrame("Slider", nil, card)
    bar:SetWidth(6)
    bar:SetOrientation("VERTICAL")
    S.Box(bar, { 1, 1, 1, 0.03 }, S.CLEAR, 3)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 1, 1, 0.22)
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    g.bar = bar
    -- A row the window cuts in half looks broken, so the list fades out where it goes on: at
    -- the bottom while there is more below, at the top once it is scrolled.
    local function fade(edge)
        local f = CreateFrame("Frame", nil, g)
        f:SetFrameLevel((tonumber(g.sheet:GetFrameLevel()) or 0) + 8)
        f:SetHeight(D.FADE)
        f:SetPoint(edge .. "LEFT")
        f:SetPoint(edge .. "RIGHT")
        local n = D.FADE / 2
        for i = 1, n do
            local t = f:CreateTexture(nil, "OVERLAY")
            t:SetTexture(WHITE)
            t:SetVertexColor(S.SOLID[1], S.SOLID[2], S.SOLID[3], 0.86 * i / n)
            t:SetHeight(2)
            local y = (edge == "BOTTOM") and (n - i) * 2 or -(n - i) * 2
            t:SetPoint(edge .. "LEFT", 0, y)
            t:SetPoint(edge .. "RIGHT", 0, y)
        end
        f:Hide()
        return f
    end
    g.fadeTop, g.fadeBottom = fade("TOP"), fade("BOTTOM")
    -- The list's place in its card: under the page's strip (P.top) and the chips when they show,
    -- over the strip at its bottom (P.foot).
    function g:Place()
        local top = (P.top or 0) + (P.chipsOn and (P.chips:Room() + 4) or 5)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", card, "TOPLEFT", D.PAD, -top)
        local bottom = 5 + (P.foot or 0)
        self:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -(D.PAD + D.BAR + 2), bottom)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", card, "TOPRIGHT", -D.PAD, -top)
        bar:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -D.PAD, bottom)
    end
    -- How high the window on the sheet is. Counted from the page's fixed sizes, not asked of the
    -- frame, which answers only once the game laid it out.
    function g:ViewH()
        return PAGE_H - (P.bottom or D.LEGEND) - D.ROW_GAP - (P.top or 0) - (P.foot or 0)
            - (P.chipsOn and (P.chips:Room() + 4) or 5) - 5
    end
    function g:Paint()
        -- two lines more than counted, should the game give the list a little more room
        local L = self.line
        local top, bottom = self.offset, self.offset + self:ViewH() + 2 * L
        self.sheet:ClearAllPoints()
        self.sheet:SetPoint("TOPLEFT", self, "TOPLEFT", 0, self.offset)
        self.sheet:SetSize(boxW(), math.max(1, self.total))
        local k = 0
        for i, b in ipairs(self.blocks) do
            local f = self.boxes[i]
            if not f then
                f = newBox(self)
                self.boxes[i] = f
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", 0, -b.y)
            f:SetSize(boxW(), b.h)
            fillBox(f, b, self)
            if b.y + b.h > top and b.y < bottom then
                local first = math.max(1, math.floor((top - b.y - D.HEAD) / L) + 1)
                local last = math.min(b.lines, math.ceil((bottom - b.y - D.HEAD) / L))
                for line = first, last do
                    for col = 1, self.cols do
                        local v = b.views[(line - 1) * self.cols + col]
                        if v then
                            k = k + 1
                            local c = self.cells[k]
                            if not c then
                                c = newCell(self, P)
                                self.cells[k] = c
                            end
                            local x = math.floor(self.colW * (col - 1)) + 1
                            c:ClearAllPoints()
                            c:SetPoint("TOPLEFT", x, -(b.y + D.HEAD + (line - 1) * L))
                            c:SetSize(math.floor(self.colW * col) - x, L)
                            fillCell(c, v, P, b)
                        end
                    end
                end
            end
        end
        self.shown = k
        for i = k + 1, #self.cells do
            self.cells[i]:Hide()
            self.cells[i].view = nil
        end
        for i = #self.blocks + 1, #self.boxes do self.boxes[i]:Hide() end
    end
    function g:Scroll(to)
        local view = self:ViewH()
        local max = math.max(0, self.total - view)
        to = math.max(0, math.min(max, math.floor(to + 0.5)))
        bar:SetMinMaxValues(0, max)
        bar:SetShown(max > 0)
        if max > 0 then thumb:SetHeight(math.max(24, math.floor(view * view / self.total))) end
        if to ~= self.offset or self.dirty then
            self.offset, self.dirty = to, nil
            self:Paint()
        end
        if bar:GetValue() ~= to then bar:SetValue(to) end
        self.fadeTop:SetShown(to > 0)
        self.fadeBottom:SetShown(to < max)
    end
    -- keep: the list stays where it was scrolled to. cols: the columns of this data (a page
    -- whose names are long shows two).
    function g:SetData(blocks, keep, cols)
        self.cols = cols or P.cols
        self.colW = boxW() / self.cols
        -- A list a few pixels taller than its window gets lower rows (down to D.LINE_MIN) rather
        -- than a scroll bar for the last half row; one that does not fit even so keeps D.LINE.
        -- Counted with the legend under the list, so the rows keep their height when a row's
        -- panel opens there (the list then scrolls).
        local view = self:ViewH() + (P.bottom or D.LEGEND) - D.LEGEND
        local L, y
        for line = D.LINE, D.LINE_MIN, -1 do
            L, y = line, 0
            for _, b in ipairs(blocks) do
                b.y, b.lines = y, math.ceil(#b.views / self.cols)
                b.h = D.HEAD + b.lines * L + 2
                y = y + b.h + D.GAP
            end
            if y - D.GAP <= view then break end
            if line == D.LINE_MIN then L = nil end
        end
        if not L then
            L, y = D.LINE, 0
            for _, b in ipairs(blocks) do
                b.y = y
                b.h = D.HEAD + b.lines * L + 2
                y = y + b.h + D.GAP
            end
        end
        self.line = L
        self.blocks, self.total, self.dirty = blocks, math.max(0, y - D.GAP), true
        self:Scroll(keep and self.offset or 0)
    end
    -- Brings the row of a key into sight (the panel under the list just took some of its room).
    function g:Reveal(key)
        for _, b in ipairs(self.blocks) do
            for i = 1, #b.views do
                local v = b.views[i]
                if v and v.key == key then
                    local L = self.line
                    local y = b.y + D.HEAD + (math.ceil(i / self.cols) - 1) * L
                    if y + L + D.FADE > self.offset + self:ViewH() then
                        self:Scroll(y + L + D.FADE + 2 - self:ViewH())
                    elseif y - D.HEAD < self.offset then self:Scroll(y - D.HEAD) end
                    return
                end
            end
        end
    end
    bar:SetScript("OnValueChanged", function(_, v)
        if type(v) == "number" and math.floor(v + 0.5) ~= g.offset then g:Scroll(v) end
    end)
    g:EnableMouseWheel(true)
    g:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * D.WHEEL) end)
    return g
end

-- Three columns, or two when more than an eighth of the names would be cut in three: two rows
-- that end in "..." at the same place cannot be told apart.
local function fitCols(P, views)
    local room = math.floor(boxW() / 3) - 1 - 24 - 22 - (P.priceW and (P.priceW + 6) or 0) - (P.skill and skillW() or 0)
        - (P.showProf and 18 or 0) - (P.showKind and 18 or 0)
    local cut = 0
    for _, v in ipairs(views) do
        decorate(v)
        if measure(v.label) > room - (v.entry and v.entry.quest and 18 or 0) then cut = cut + 1 end
    end
    return (cut * 8 > #views) and 2 or 3
end

-- A click on a row: the left button opens it in the panel under the list (again closes it),
-- with Shift it goes into the chat as a link; the right button puts it on the wish list or
-- takes it off.
function ns.ClickRow(P, v, button)
    if not v then return end
    local x = v.recipe or v.entry
    if button == "RightButton" then
        ns.SetWish(x, not ns.Wished(x))
        return
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        ns.LinkToChat(x)
        return
    end
    P.selected = (P.selected ~= v.key) and v.key or nil
    ns.wishPick = nil
    ns.Refresh()
end

-- The legend ----------------------------------------------------------------------------------------
-- One line under the list that names the marks of its rows. What does not fit goes from the
-- end: first the gaps shrink, then the entries marked `opt` leave.

local function buildLegend(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(D.LEGEND)
    f.pool = {}
    local function item(i)
        local it = f.pool[i]
        if it then return it end
        it = CreateFrame("Frame", nil, f)
        it:SetHeight(D.LEGEND)
        it.icon = it:CreateTexture(nil, "ARTWORK")
        it.icon:SetSize(14, 14)
        it.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        it.icon:SetPoint("LEFT")
        S.RoundMask(it, it.icon)
        it.mark = newMark(it)
        it.mark:SetPoint("LEFT")
        it.sample = S.Text(it, 12, S.FAINT)
        it.sample:SetPoint("LEFT")
        it.text = S.Text(it, 12, S.MUTED)
        it.text:SetWordWrap(false)
        it.sep = S.Divider(it, S.EDGE)
        it.sep:SetSize(1, 12)
        it.sep:SetPoint("LEFT")
        f.pool[i] = it
        return it
    end
    -- entries: { icon = path | mark = kind | sample = text (color) | sep = true, text, opt }.
    function f:Set(entries)
        local list, w = {}, {}
        for i, e in ipairs(entries) do list[i] = e end
        local function width(e)
            if e.sep then return 1 end
            local lead = (e.icon and 18) or (e.mark and 16) or (e.sample and measure(e.sample) + 5) or 0
            return lead + measure(e.text)
        end
        local function total(gap)
            local x = 0
            for i, e in ipairs(list) do
                w[i] = width(e)
                x = x + w[i] + gap
            end
            return x - gap
        end
        local avail, gap = pageW() - 6, 14
        while total(gap) > avail do
            if gap > 9 then
                gap = 9
            else
                local at
                for i = #list, 1, -1 do
                    if list[i].opt then at = i; break end
                end
                if not at then break end
                table.remove(list, at)
                -- a line never starts or ends with a separator
                while list[1] and list[1].sep do table.remove(list, 1) end
                while list[#list] and list[#list].sep do table.remove(list) end
            end
        end
        while list[1] and list[1].sep do table.remove(list, 1) end
        while list[#list] and list[#list].sep do table.remove(list) end
        total(gap)
        self.entries = list
        local x = 3
        for i, e in ipairs(list) do
            local it = item(i)
            it:ClearAllPoints()
            it:SetPoint("LEFT", x, 0)
            it:SetWidth(math.max(1, w[i]))
            it.icon:SetShown(e.icon ~= nil)
            if e.icon then it.icon:SetTexture(e.icon) end
            it.mark:Set(e.mark)
            it.sample:SetShown(e.sample ~= nil)
            it.sample:SetText(e.sample or "")
            it.sample:SetTextColor(unpack(e.color or S.FAINT))
            it.sep:SetShown(e.sep == true)
            it.text:SetShown(not e.sep)
            it.text:ClearAllPoints()
            it.text:SetPoint("LEFT", w[i] - measure(e.text or ""), 0)
            it.text:SetText(e.text or "")
            it:Show()
            x = x + w[i] + gap
        end
        for i = #list + 1, #self.pool do self.pool[i]:Hide() end
    end
    return f
end

-- The chosen row's panel -----------------------------------------------------------------------------
-- Three zones that never share room, so nothing overlaps in any language: what it is with the
-- buttons under it, the facts as rows, the reagents with what the bags hold.

-- The rows of the middle zone: { icon | mark, label, value, short (shown when the value does not
-- fit; the row's tooltip keeps the whole) }, and the place on the map.
-- The rows of a chosen faire entry's panel.
local function fairInspect(v)
    local e = v.entry
    local rows = {}
    local spot = ns.Spot(e.npc)
    if e.part == "deck" then
        local have, of = ns.FairCards(e)
        local cards = colour(L.S_FAIR_CARDS:format(have, of), have >= of and S.GOOD or S.MUTED)
        rows[#rows + 1] = { icon = ns.ItemIcon(e.deck), label = L.F_FAIR_DECK,
                            value = colour(ns.ItemName(e.deck), S.GOLD) .. ", " .. cards,
                            short = colour(ns.ItemName(e.deck), S.GOLD) }
        local deck, left = ns.AuctionPrice(e.deck), ns.FairDeckCost(e)
        if deck or left then
            rows[#rows + 1] = { icon = AH_ICON, label = L.F_AUCTION, value = S.MoneyText(deck or left, true) }
        end
    elseif e.part == "turnin" then
        rows[#rows + 1] = { icon = ns.FairTickets().icon, label = L.F_FAIR_GIVES,
                            value = colour(L.FAIR_GIVE:format(e.give), S.GOLD) }
        rows[#rows + 1] = { icon = PAGE_ICON[2], label = L.F_FAIR_TIER,
                            value = colour(fairUntil(e), v.state == "closed" and S.BAD or S.TEXT),
                            short = number(e.cap) }
        if (e.ql or 0) > 1 then
            local low = (UnitLevel("player") or 0) < e.ql
            rows[#rows + 1] = { icon = TI .. "Achievement_Level_10", label = L.F_LEVEL,
                                value = low and colour(e.ql, S.BAD) or tostring(e.ql) }
        end
        local a = ns.AuctionPrice(e.item)
        if a then
            rows[#rows + 1] = { icon = AH_ICON, label = L.F_AUCTION, value = S.MoneyText(a * e.n, true) }
            rows[#rows + 1] = { icon = ns.FairTickets().icon, label = L.F_FAIR_PER_TICKET,
                                value = S.MoneyText(ns.FairTicketCost(e), true) }
        end
    else
        if e.cost > 0 then
            local c = ns.FairTickets()
            rows[#rows + 1] = { icon = c.icon, label = L.F_COST,
                                value = colour(L.F_OF_YOURS:format(number(e.cost), number(c.have)),
                                               c.have >= e.cost and S.GOOD or S.BAD) }
        end
        local level = ns.ReqLevel(e)
        if level > 1 then
            local low = (UnitLevel("player") or 0) < level
            rows[#rows + 1] = { icon = TI .. "Achievement_Level_10", label = L.F_LEVEL,
                                value = low and colour(level, S.BAD) or tostring(level) }
        end
        if e.kind == "gear" and e.ilvl > 0 then
            rows[#rows + 1] = { icon = ns.TYPE_ICON[e.type] or ns.SLOT_ICON[e.slot], label = L.F_ILVL, value = tostring(e.ilvl) }
        end
    end
    if spot and spot.who ~= "" then
        rows[#rows + 1] = { icon = ns.KIND_ICON.vendor, label = L.F_SOURCE,
                            value = colour(spot.who, S.GOLD) .. (spot.zone and (", " .. spot.zone) or ""),
                            short = colour(spot.who, S.GOLD) }
    end
    local text, c = ns.StateText(v.state, e)
    rows[#rows + 1] = { mark = v.mark or "none", markColor = v.markColor, label = L.F_STATE, value = colour(text, c) }
    return rows, spot
end
ns.FairInspect = fairInspect
-- How many bytes the names of these items share at their end, from a space on ("Ace of Beasts",
-- "Two of Beasts": " of Beasts" is too much, the last word " Beasts" goes); 0 when a name is not
-- loaded or nothing is shared.
function ns.SharedTail(mats)
    local first = mats[1] and ns.ItemName(mats[1][1])
    if not first or first == "..." then return 0 end
    local tail = first:match("( [^ ]+)$")
    if not tail then return 0 end
    for _, m in ipairs(mats) do
        local name = ns.ItemName(m[1])
        if #name <= #tail or name:sub(-#tail) ~= tail then return 0 end
    end
    return #tail
end

local function inspectFacts(v)
    if v.entry and v.entry.pvp then return ns.PvpInspect(v) end
    if v.entry and v.entry.fair then return fairInspect(v) end
    local rows = {}
    local e, r = v.entry, v.made
    local src = v.recipe and ns.Source(v.recipe) or nil
    local spot
    if r then
        local rank = ns.Rank(r.line)
        local parts = { colour(r.learn, SKILL_COLOR[1]) }
        if r.yellow > 0 and r.grey > 0 then
            parts[2] = colour(r.yellow, SKILL_COLOR[2])
            parts[3] = colour(math.floor((r.yellow + r.grey) / 2), SKILL_COLOR[3])
            parts[4] = colour(r.grey, SKILL_COLOR[4])
        end
        local levels = table.concat(parts, " ")
        local text = levels
        if rank > 0 then text = text .. "   " .. colour(L.YOURS:format(rank), rank >= r.learn and S.MUTED or S.BAD) end
        rows[#rows + 1] = { icon = ns.LINE_ICON[r.line], label = L.F_LEARN, value = text, short = levels }
    end
    if src then
        local text, short
        if src.who then
            spot = ns.Spot(src.npc)
            text = colour(src.who, S.GOLD)
            short = text
            if spot and spot.zone then text = text .. ", " .. spot.zone end
            if (src.more or 0) > 0 then text = text .. " " .. L.AND_MORE:format(src.more) end
        elseif src.where then
            -- a raid's drop: "Ordinary enemies, The Barrow Deeps"
            text = src.where[1] .. (#src.where > 1 and (" " .. L.AND_MORE:format(#src.where - 1)) or "")
            short = src.where[1]
        else
            text = L["SRC_" .. src.kind:upper()]
            short = text
            if src.kind == "trainer" and (src.cost or 0) > 0 then text = text .. ", " .. S.MoneyText(src.cost, true) end
        end
        if src.quest then text, short = L.SRC_QUEST .. ": " .. text, L.SRC_QUEST .. ": " .. short end
        rows[#rows + 1] = { icon = ns.KIND_ICON[src.quest and "quest" or src.kind], label = L.F_SOURCE,
                            value = text, short = short }
    elseif e.world and ns.T0(e) then
        local t0, where = ns.T0(e), ns.T0Where(e) or { L.SRC_WORLD }
        local text = where[1] .. (#where > 1 and (" " .. L.AND_MORE:format(#where - 1)) or "")
        rows[#rows + 1] = { icon = ns.KIND_ICON.drop, label = L.F_SOURCE, value = text, short = where[1] }
        local class = ns.PlayerClassName(t0.class)
        rows[#rows + 1] = { icon = ns.ClassIcon(t0.class), label = L.F_SET,
                            value = colour(t0.name, S.GOLD) .. ", " .. L.SET_REST:format(class, t0.size),
                            short = colour(t0.name, S.GOLD) }
    elseif e.world then
        rows[#rows + 1] = { icon = ns.KIND_ICON.drop, label = L.F_SOURCE, value = L.SRC_WORLD }
    else
        spot = ns.Spot(e.npc)
        if spot and spot.who ~= "" then
            local who = (e.quest and (L.SRC_QUEST .. ": ") or "") .. colour(spot.who, S.GOLD)
            rows[#rows + 1] = { icon = ns.KIND_ICON[e.quest and "quest" or "vendor"], label = L.F_SOURCE,
                                value = who .. (spot.zone and (", " .. spot.zone) or ""), short = who }
        end
    end
    local faction, standing = (e and e.faction) or (src and src.faction), (e and (ns.AskStanding(e) or e.standing)) or (src and src.standing)
    if faction then
        local st = ns.Standing(faction)
        local c = standingColour(st, standing)
        local word = standing == 0 and L.S_SOLD or ns.StandingName(standing)
        rows[#rows + 1] = { icon = PAGE_ICON[2], label = L.F_NEEDS,
                            value = colour(word .. ", " .. st.name, c), short = colour(word, c) }
    end
    local cost, cur = (e and e.cost) or (src and src.kind == "rep" and src.cost), (e and e.cur) or (src and src.cur) or 0
    if cost and cost > 0 then
        local text = ns.CostText(cost, cur)
        local icon = ACT_ICON.price
        if cur > 0 then
            local c = ns.Currency(cur)
            icon = c.icon or icon
            text = colour(L.F_OF_YOURS:format(number(cost), number(c.have)), c.have >= cost and S.GOOD or S.BAD)
        end
        rows[#rows + 1] = { icon = icon, label = L.F_COST, value = text }
    end
    local ah = ns.AuctionOf(v.recipe or e)
    if ah then
        rows[#rows + 1] = { icon = AH_ICON, label = L.F_AUCTION, value = ns.AuctionText(ah),
                            short = ah.item and S.MoneyText(ah.item, true) or nil }
    end
    if e and e.real and e.classes > 0 then
        local names, fits = classNames(e)
        local ids = ns.RealClasses(e)
        rows[#rows + 1] = { icon = ns.ClassIcon(ids[1]), label = L.F_CLASS,
                            value = fits and names or colour(names, S.BAD) }
    end
    local level = (e and e.spell == 0) and ns.ReqLevel(e) or 0
    if level > 0 then
        local low = (e.world or e.real) and (UnitLevel("player") or 0) < level
        rows[#rows + 1] = { icon = TI .. "Achievement_Level_10", label = L.F_LEVEL,
                            value = low and colour(level, S.BAD) or tostring(level) }
    end
    if e and (e.world or (e.real and e.class == 4)) and e.ilvl > 0 then
        rows[#rows + 1] = { icon = ns.TYPE_ICON[e.type] or ns.SLOT_ICON[e.slot], label = L.F_ILVL, value = tostring(e.ilvl) }
    end
    local gone = ns.Gone(v.recipe or e)
    if gone then
        rows[#rows + 1] = { icon = GONE_ICON, label = L.F_GONE, value = colour(L["GONE_" .. gone], S.WARN),
                            short = colour(L.GONE_SHORT, S.WARN) }
    end
    -- an item with no standing in the data: the row above says so already
    if v.state ~= "sold" then
        local text, c = ns.StateText(v.state, v.entry or v.arg)
        rows[#rows + 1] = { mark = v.mark or "none", markColor = v.markColor, label = L.F_STATE, value = colour(text, c) }
    end
    return rows, spot
end
ns.InspectFacts = inspectFacts

local function buildInspector(body)
    local d = S.Card(body)
    d:SetHeight(D.INSPECT)
    d:SetPoint("BOTTOMLEFT")
    d:SetPoint("BOTTOMRIGHT")
    d:Hide()
    -- what it is
    d.icon = S.IconBox(d, 40)
    d.icon:SetPoint("TOPLEFT", 10, -10)
    d.tip = CreateFrame("Frame", nil, d)
    d.tip:SetPoint("TOPLEFT", d.icon)
    d.tip:SetPoint("BOTTOMRIGHT", d.icon)
    d.tip:EnableMouse(true)
    d.name = S.Text(d, 14, S.TEXT, nil, "bold")
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 8, -2)
    d.name:SetSize(D.ZONE_A - 74, 36)
    d.name:SetJustifyH("LEFT")
    d.name:SetJustifyV("MIDDLE")
    d.name:SetWordWrap(true)
    if d.name.SetMaxLines then d.name:SetMaxLines(2) end
    d.sub = S.Text(d, 12, S.MUTED)
    d.sub:SetPoint("TOPLEFT", 10, -56)
    d.sub:SetWidth(D.ZONE_A - 18)
    d.sub:SetJustifyH("LEFT")
    d.sub:SetWordWrap(false)
    d.want = S.Button(d, 96, 28)
    d.want:SetPoint("BOTTOMLEFT", 10, 9)
    d.want.star = d.want:CreateTexture(nil, "ARTWORK")
    d.want.star:SetTexture(WISH_STAR)
    d.want.star:SetSize(14, 14)
    d.want.star:SetPoint("LEFT", 8, 0)
    d.want.textPad = 26
    d.want.text:SetPoint("LEFT", 26, 0)
    d.map = S.Button(d, 80, 28)
    d.map:SetPoint("LEFT", d.want, "RIGHT", 4, 0)
    S.SetButtonIcon(d.map, ACT_ICON.map)
    d.link = S.Button(d, 30, 28)
    d.link:SetPoint("LEFT", d.map, "RIGHT", 4, 0)
    d.link.tip = L.WOWHEAD
    d.close = S.Close(d, function()
        if d.page then d.page.selected = nil end
        ns.wishPick = nil
        ns.Refresh()
    end)
    d.close:SetPoint("BOTTOMLEFT", D.ZONE_A - 36, 9)
    textTip(d.map)
    textTip(d.link)
    d.map:SetScript("OnClick", function()
        -- at a vendor who sells the wish the button buys it; elsewhere it pins the place
        if d.offer then
            ns.BuyWish(d.shown.key)
        elseif d.spot then
            ns.SetPin(d.spot, true)
        end
    end)
    d.want:SetScript("OnClick", function()
        local x = d.shown and (d.shown.recipe or d.shown.entry)
        if x then ns.SetWish(x, not ns.Wished(x)) end
    end)
    d.link:SetScript("OnClick", function()
        local v = d.shown
        if not v then return end
        if v.entry then ns.ShowLink(ns.WowheadURL("item", v.entry.item), ns.ItemName(v.entry.item))
        else ns.ShowLink(ns.WowheadURL("spell", v.recipe.spell), ns.RecipeName(v.recipe)) end
    end)
    local function rule()
        local t = S.Divider(d)
        t:SetWidth(1)
        return t
    end
    d.rule1, d.rule2 = rule(), rule()
    d.rule1:SetPoint("TOPLEFT", D.ZONE_A, -10)
    d.rule1:SetPoint("BOTTOMLEFT", D.ZONE_A, 10)
    -- the facts
    d.rows = {}
    for i = 1, 6 do
        local r = CreateFrame("Frame", nil, d)
        r:SetHeight(18)
        r:EnableMouse(true)
        r.icon = S.IconBox(r, 14)
        r.icon:SetPoint("LEFT", 0, 0)
        r.mark = newMark(r)
        r.mark:SetPoint("LEFT", 1, 0)
        r.label = S.Text(r, 12, S.FAINT)
        r.label:SetPoint("LEFT", 22, 0)
        r.label:SetJustifyH("LEFT")
        r.label:SetWordWrap(false)
        r.value = S.Text(r, 12)
        r.value:SetPoint("RIGHT")
        r.value:SetJustifyH("LEFT")
        r.value:SetWordWrap(false)
        textTip(r)
        d.rows[i] = r
    end
    -- the reagents
    d.mats = CreateFrame("Frame", nil, d)
    d.mats:SetPoint("TOPRIGHT")
    d.mats:SetPoint("BOTTOMRIGHT")
    d.mats.title = S.Text(d.mats, 12, S.GOLD_DIM, nil, "bold")
    d.mats.title:SetPoint("TOPLEFT", 12, -10)
    d.mats.title:SetText(S.Upper(L.REAGENTS))
    -- what one craft costs in reagents, at the right of the title
    d.mats.sum = S.Text(d.mats, 12, S.TEXT)
    d.mats.sum:SetPoint("TOPRIGHT", -12, -10)
    d.mats.sum:SetJustifyH("RIGHT")
    d.mats.sum:SetWordWrap(false)
    d.mats.head = CreateFrame("Frame", nil, d.mats)
    d.mats.head:SetPoint("TOPLEFT", 8, -6)
    d.mats.head:SetPoint("TOPRIGHT", -8, -6)
    d.mats.head:SetHeight(20)
    d.mats.head:EnableMouse(true)
    textTip(d.mats.head)
    d.mats.rows = {}
    for i = 1, 10 do
        local r = CreateFrame("Frame", nil, d.mats)
        r:SetHeight(16)
        r:EnableMouse(true)
        r.icon = S.IconBox(r, 14)
        r.icon:SetPoint("LEFT")
        r.have = S.Text(r, 12, S.MUTED)
        r.have:SetPoint("RIGHT")
        r.have:SetJustifyH("RIGHT")
        r.name = S.Text(r, 12)
        r.name:SetPoint("LEFT", 19, 0)
        r.name:SetPoint("RIGHT", r.have, "LEFT", -6, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        textTip(r)
        d.mats.rows[i] = r
    end
    d.rule2:SetPoint("TOPLEFT", d.mats, "TOPLEFT", 0, -10)
    d.rule2:SetPoint("BOTTOMLEFT", d.mats, "BOTTOMLEFT", 0, 10)
    return d
end

local function paintInspector(v, P)
    -- the panel is made when a row is first chosen
    if not insp then
        if not v then return end
        insp = buildInspector(frame.body)
    end
    local d = insp
    d.shown, d.page = v, P
    d:SetShown(v ~= nil)
    if not v then return end
    decorate(v)
    local x = v.recipe or v.entry
    local r = v.made
    d.icon:SetIcon(v.icon)
    tipOn(d.tip, v, "ANCHOR_TOPLEFT")
    d.name:SetText(v.name)
    local sub = {}
    if r then
        sub[1] = S.IconTag(ns.LINE_ICON[r.line], 14) .. " " .. ns.LineName(r.line)
        sub[2] = S.IconTag(ns.SLOT_ICON[r.slot], 14) .. " " .. L["SLOT_" .. r.slot:upper()]
    else
        local typed = x.world or (x.real and x.class == 4)
        sub[1] = typed and (S.IconTag(ns.TYPE_ICON[x.type] or ns.SLOT_ICON[x.slot], 14) .. " " .. ns.TypeName(x.type))
            or L["KIND_" .. x.kind:upper()]
        if x.real and x.kind == "gear" then
            local label, icon = realSlot(x.slot)
            sub[2] = S.IconTag(icon, 14) .. " " .. label
        elseif x.kind == "gear" and x.slot then
            sub[2] = S.IconTag(ns.SLOT_ICON[x.slot], 14) .. " " .. L["SLOT_" .. x.slot:upper()]
        end
    end
    d.sub:SetText(table.concat(sub, "    "))
    -- the buttons: Want with its star, the map (its word goes when the row is too narrow), Wowhead
    local wished = ns.Wished(x)
    local c = wished and S.GOLD or S.MUTED
    d.want:SetText(wished and L.WANTED or L.WANT)
    d.want.star:SetVertexColor(c[1], c[2], c[3], 1)
    d.want.kind = wished and "primary" or "normal"
    d.want:SetEnabled(true)
    local ww = math.max(72, math.min(128, 26 + measure(d.want:GetText(), 13) + 12))
    d.want:SetWidth(ww)
    -- what is left for the map and the Wowhead button beside Want and the cross
    local room = D.ZONE_A - 10 - ww - 4 - 4 - 4 - 28 - 8
    local offer = ns.merchant and ns.OfferOf(v.key) or nil
    d.offer = offer
    local mapWord = offer and L.BUY or L.MAP
    local mw = 27 + measure(mapWord, 13) + 10
    local lw = measure(L.WOWHEAD, 13) + 26
    -- Wowhead keeps its word first (a lone "W" says nothing); the map has its picture
    local both = (30 + lw) <= room
    local word
    if offer then
        -- at the vendor Buy keeps its word first: it is the button to press now
        word = (mw + 30) <= room
        both = word and (mw + lw) <= room
    elseif both then
        word = (mw + lw) <= room
    else
        word = (mw + 30) <= room
    end
    d.map:SetText(word and mapWord or "")
    d.map:SetWidth(word and mw or 30)
    S.SetButtonIcon(d.map, offer and ACT_ICON.price or ACT_ICON.map)
    d.map.kind = offer and "primary" or "normal"
    d.link:SetText(both and L.WOWHEAD or "W")
    d.link:SetWidth(both and lw or 30)
    local rows, spot = inspectFacts(v)
    d.spot = spot
    d.map:SetEnabled(offer ~= nil or spot ~= nil)
    if offer then
        d.map.tip = L.BUY .. "  " .. (offer.price > 0 and S.MoneyText(offer.price, true) or "")
        d.map.tip2 = L.BUY_TIP
    else
        d.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
        d.map.tip2 = not word and L.MAP or nil
    end
    -- the reagents: one column up to five, two above
    -- a deck's cards and what a turn-in takes stand where a recipe's reagents do
    local mats = r and r.reagents or (x.fair and x.mats) or {}
    local priced = r or (x.fair and x.mats and { reagents = x.mats }) or nil
    local title = (x.fair and x.cards and L.FAIR_CARDS) or (x.fair and L.FAIR_TAKES) or L.REAGENTS
    d.mats.title:SetText(S.Upper(title))
    local n = math.min(#mats, 10)
    local zone = n == 0 and 0 or (n > 5 and D.ZONE_C2 or D.ZONE_C)
    d.mats:SetShown(n > 0)
    d.rule2:SetShown(n > 0)
    d.mats:SetWidth(math.max(1, zone))
    local colW = n > 5 and math.floor((zone - 24 - 10) / 2) or (zone - 24)
    local cost = n > 0 and ns.CraftCost(priced) or nil
    local sum, money = ns.CraftCostText(cost)
    -- "from" goes when the title leaves it no room
    if sum and measure(S.Upper(title), 12, "bold") + measure(sum) + 12 > zone - 24 then sum = money end
    d.mats.sum:SetText(sum or "")
    d.mats.head.tip = sum and L.COST_SUM or nil
    d.mats.head.tip2 = sum and (L.COST_TIP .. ((cost.missing > 0) and ("\n" .. L.COST_MISSING:format(cost.missing)) or "")) or nil
    -- a deck's cards share the deck's word ("Ace of Beasts"): the column keeps what differs
    local cut = (x.fair and x.cards) and ns.SharedTail(mats) or 0
    for i, row in ipairs(d.mats.rows) do
        local m = mats[i]
        row:SetShown(i <= n)
        if i <= n then
            local col, line = (i > 5) and 1 or 0, (i - 1) % 5
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 12 + col * (colW + 10), -29 - line * 16)
            row:SetWidth(colW)
            local have = C_Item.GetItemCount and C_Item.GetItemCount(m[1], true) or 0
            row.icon:SetIcon(ns.ItemIcon(m[1]))
            local name = ns.ItemName(m[1])
            row.name:SetText(cut > 0 and #name > cut and name:sub(1, #name - cut) or name)
            row.have:SetText(colour(have .. "/" .. m[2], have >= m[2] and S.GOOD or S.BAD))
            local price = ns.ReagentPriceText(m[1])
            row.tip, row.tip2 = ns.ItemName(m[1]), have .. "/" .. m[2] .. (price and ("\n" .. price) or "")
        end
    end
    -- the facts between the two, as a column in the middle of the panel's height
    local labelW = 0
    for _, f in ipairs(rows) do labelW = math.max(labelW, measure(f.label)) end
    labelW = math.min(labelW + 4, 112)
    local width = S.WIDE_W - 2 * S.PAD - D.ZONE_A - zone - 24
    -- six rows (a pattern with a faction, a price and an auction price) stand a little closer
    local step = math.min(18, math.floor((D.INSPECT - 8) / math.max(1, #rows)))
    local top = math.floor((D.INSPECT - #rows * step) / 2)
    for i, row in ipairs(d.rows) do
        local f = rows[i]
        row:SetShown(f ~= nil)
        if f then
            row:ClearAllPoints()
            row:SetHeight(step)
            row:SetPoint("TOPLEFT", D.ZONE_A + 12, -top - (i - 1) * step)
            row:SetWidth(width)
            row.icon:SetShown(f.icon ~= nil)
            if f.icon then row.icon:SetIcon(f.icon) end
            row.mark:Set(f.mark ~= "none" and f.mark or nil, f.markColor)
            row.label:SetText(f.label)
            row.label:SetWidth(labelW)
            row.value:ClearAllPoints()
            row.value:SetPoint("LEFT", 22 + labelW + 6, 0)
            row.value:SetPoint("RIGHT")
            local room = width - 22 - labelW - 6
            row.value:SetText((f.short and measure(f.value) > room) and f.short or f.value)
            row.tip, row.tip2 = f.label, f.value
        end
    end
end

-- A page: the list in a card, and under it the legend or, for a chosen row, the panel.
local function listPage(body, P)
    local p = CreateFrame("Frame", nil, body)
    p:SetPoint("TOPLEFT", 0, -D.TOP)
    p:SetPoint("BOTTOMRIGHT")
    local c = S.Card(p)
    c:SetPoint("TOPLEFT")
    c:SetPoint("BOTTOMRIGHT", 0, D.LEGEND + D.ROW_GAP)
    P.card = c
    P.chips = buildChips(c)
    P.chips:SetPoint("TOPLEFT", D.PAD, -5 - (P.top or 0))
    P.list = buildList(c, P)
    P.legend = buildLegend(p)
    P.legend:SetPoint("BOTTOMLEFT")
    P.legend:SetPoint("BOTTOMRIGHT")
    P.empty = S.Empty(c)
    P.empty:Set(L.EMPTY, L.EMPTY_SUB)
    if P.buildFoot then P.footer = P.buildFoot(c) end
    return p
end

-- Shows the blocks of a page, its chips and the panel of the chosen row.
local function paintList(P, blocks, chips)
    local byKey, views = {}, {}
    for _, b in ipairs(blocks) do
        for i = 1, #b.views do
            local v = b.views[i]
            -- false: an empty place (a PvP set's pair without its rare piece)
            if v then
                byKey[v.key] = v
                views[#views + 1] = v
                v.main = b.main or false
            end
        end
    end
    if not byKey[P.selected] then P.selected = nil end
    local chosen = byKey[P.selected]
    -- a wish chosen in the wish list shows in the same panel while no row is chosen
    if chosen then ns.wishPick = nil
    elseif ns.wishPick then
        chosen = wishView(ns.wishPick)
        if not chosen then ns.wishPick = nil end
    end
    P.views, P.blocks = views, blocks
    P.bottom = chosen and D.INSPECT or D.LEGEND
    P.card:SetPoint("BOTTOMRIGHT", 0, P.bottom + D.ROW_GAP)
    P.chipsOn = chips ~= nil and #chips > (P.chipsMin or 2)
    P.chips:SetShown(P.chipsOn)
    if P.chipsOn then P.chips:Set(chips) end
    P.list:Place()
    local sig = P.sig()
    P.list:SetData(blocks, sig == P.lastSig, P.colsNow)
    P.lastSig = sig
    if chosen and P.lastSel ~= P.selected then P.list:Reveal(P.selected) end
    P.lastSel = P.selected
    P.empty:SetShown(#views == 0)
    P.legend:SetShown(chosen == nil and #views > 0)
    paintInspector(chosen, P)
    placeSide(chosen ~= nil)
end

-- The professions ---------------------------------------------------------------------------------

local ALL = 0   -- every profession at once

local function lineLabel(line)
    if line == ALL then return L.PROF_ALL, S.TAB.list end
    return ns.LineName(line), ns.LINE_ICON[line]
end

local function professionLegend()
    local out = {}
    for _, kind in ipairs({ "trainer", "vendor", "rep", "drop", "quest", "other" }) do
        out[#out + 1] = { icon = ns.KIND_ICON[kind], text = kind == "other" and L.LEG_OTHER or L["SRC_" .. kind:upper()],
                          opt = true }
    end
    out[#out + 1] = { sep = true }
    out[#out + 1] = { mark = "check", text = L.S_KNOWN }
    out[#out + 1] = { mark = "dot", text = L.S_CAN }
    out[#out + 1] = { mark = "ring", text = L.LEG_LOCKED }
    return out
end

local function paintProfessions()
    local profs = ns.Professions()
    if not profP.line then
        for _, line in ipairs(ns.Data.lines) do
            if profs[line] then profP.line = profP.line or line end
        end
        profP.line = profP.line or ALL
    end
    -- a search looks through every profession: the name is what the player knows
    local line = find ~= "" and ALL or profP.line
    local opts = { slot = profP.slot, filter = ns.db.filter, find = find, high = profP.high,
                   forever = profP.forever, source = profP.source }
    local rows, slots, total, extra = ns.Recipes(line, opts)
    if profP.slot and not slots[profP.slot] then
        -- the chosen slot has nothing under this filter: back to every slot
        profP.slot = nil
        opts.slot = nil
        rows, slots, total, extra = ns.Recipes(line, opts)
    end
    profP.extra = extra
    local mode = ns.BlockMode(line, profP.slot, find)
    -- the blocks stand until something they show changes: a click on a row builds nothing
    local memo = profP.memo
    local stamp = profP.sig() .. "|" .. ns.version
    if not (memo and memo.stamp == stamp) then
        memo = { stamp = stamp, blocks = {}, known = 0 }
        profP.memo = memo
        local whole = mode == "tier" and (ns.MainPrefix(rows) or false) or false
        local blocks, known = memo.blocks, 0
        for _, b in ipairs(ns.RecipeBlocks(rows, mode, profP.line)) do
            local blk = { views = {}, count = #b.rows, main = whole }
            for i, r in ipairs(b.rows) do blk.views[i] = newView(r) end
            known = known + b.known
            if mode == "slot" then
                blk.icon, blk.title = ns.SLOT_ICON[b.key], L["SLOT_" .. b.key:upper()]
                blk.main = ns.MainPrefix(b.rows) or false
                if b.known > 0 then blk.right, blk.rmark = tostring(b.known), "check" end
            elseif mode == "tier" then
                blk.icon, blk.title = ns.LINE_ICON[line], L["TIER_" .. b.key:upper()]
                blk.right = b.to and L.TIER_RANGE:format(b.from, b.to) or L.TIER_FROM:format(b.from)
                blk.rightColor = S.FAINT
            else
                local rank = ns.Rank(b.key)
                blk.icon, blk.title = ns.LINE_ICON[b.key], ns.LineName(b.key)
                blk.right = rank > 0 and L.YOUR_SKILL:format(rank) or L.S_NOPROF
                blk.rightColor = rank > 0 and S.MUTED or S.FAINT
                if profP.slot then blk.main = ns.MainPrefix(b.rows) or false end
            end
            blocks[#blocks + 1] = blk
        end
        memo.known = known
    end
    local blocks, known = memo.blocks, memo.known
    profP.showKind, profP.skill = true, true
    profP.showProf = line == ALL and mode ~= "line"
    local chips = { { label = L.SLOT_ALL, icon = S.TAB.list, count = total, on = profP.slot == nil, all = true,
                      pick = function() ns.PickSlot(nil) end } }
    for _, s in ipairs(ns.SlotList(slots)) do
        chips[#chips + 1] = { key = s.key, label = L["SLOT_" .. s.key:upper()], icon = ns.SLOT_ICON[s.key],
                              count = s.count, on = profP.slot == s.key, pick = function() ns.PickSlot(s.key) end }
    end
    paintList(profP, blocks, chips)
    profP.legend:Set(professionLegend())
    local text, icon = lineLabel(profP.line)
    local own = profs[profP.line]
    drops[1]:Set(text, icon, own and tostring(own[1]) or nil)
    drops[1].menuW, drops[1].menuFill = nil, nil
    showCount(S.Emph(L.COUNT_RECIPES:format(#rows) .. ", " .. L.COUNT_KNOWN:format(known)),
              S.Emph(L.COUNT_RECIPES:format(#rows)))
end
profP.sig = function()
    return table.concat({ profP.line or "", profP.slot or "", ns.db.filter, find, goneSig(), profP.high and "h" or "",
                          profP.forever and "f" or "", profP.source or "" }, "|")
end

local function professionItems()
    local profs = ns.Professions()
    local items = { { text = L.PROF_ALL, icon = S.TAB.list, on = profP.line == ALL,
                      pick = function() ns.PickLine(ALL) end } }
    for _, line in ipairs(ns.Data.lines) do
        local own = profs[line]
        items[#items + 1] = { text = ns.LineName(line), icon = ns.LINE_ICON[line], on = profP.line == line,
                              right = own and colour(tostring(own[1]), S.TEXT) or tostring(#(ns.lineRows[line] or {})),
                              tip = own and L.TIP_SKILL:format(own[1], own[2]) or L.S_NOPROF,
                              pick = function() ns.PickLine(line) end }
    end
    return items
end

-- How many of the Professions page's own filters are on (the number beside the state).
function ns.FiltersOn()
    return (profP.high and 1 or 0) + (profP.forever and 1 or 0) + (profP.source and 1 or 0)
end

local function filterItems()
    local items = {}
    for i, key in ipairs(ns.FILTERS) do
        items[i] = { text = L["FILTER_" .. key:upper()], icon = FILTER_ICON[key], on = ns.db.filter == key,
                     tip = L["FILTER_" .. key:upper() .. "_TIP"], pick = function() ns.SetPref("filter", key) end }
    end
    local prof = current == PROF
    if prof then
        -- the page's own filters: each shows how many recipes it would leave
        local extra = profP.extra or { high = 0, forever = 0, sources = {}, any = 0 }
        items[#items + 1] = { head = L.HIGH_HEAD:format(L.TIER_ARTISAN) }
        items[#items + 1] = { text = L.ONLY_THESE, icon = HIGH_ICON, tip = L.HIGH_TIP:format(ns.HIGH_SKILL),
                              right = tostring(extra.high), switch = profP.high == true,
                              pick = function() ns.PickHigh(not profP.high) end }
        items[#items + 1] = { head = L.FOREVER_HEAD }
        items[#items + 1] = { text = L.ONLY_THESE, icon = FOREVER_ICON, tip = L.FOREVER_TIP,
                              right = tostring(extra.forever), switch = profP.forever == true,
                              pick = function() ns.PickForever(not profP.forever) end }
    end
    items[#items + 1] = { head = L.GONE_HEAD }
    items[#items + 1] = { text = L.SHOW_GONE, icon = GONE_ICON, tip = L.SHOW_GONE_TIP, switch = ns.db.showGone == true,
                          pick = function() ns.SetPref("showGone", not ns.db.showGone) end }
    items[#items + 1] = { head = L.VENDOR_HEAD }
    items[#items + 1] = { text = L.VENDOR_RECIPES, icon = VENDOR_ICON, tip = L.VENDOR_RECIPES_TIP,
                          switch = ns.db.vendorRecipes == true,
                          pick = function() ns.SetPref("vendorRecipes", not ns.db.vendorRecipes) end }
    if prof then
        -- where a recipe comes from, in a column of its own
        local extra = profP.extra or { sources = {}, any = 0 }
        items[#items + 1] = { head = L.F_SOURCE, col = true }
        items[#items + 1] = { text = L.SOURCE_ANY, icon = S.TAB.list, on = profP.source == nil,
                              right = tostring(extra.any), pick = function() ns.PickSource(nil) end }
        for _, key in ipairs(ns.SOURCES) do
            items[#items + 1] = { text = key == "other" and L.LEG_OTHER or L["SRC_" .. key:upper()],
                                  icon = ns.KIND_ICON[key], on = profP.source == key,
                                  right = tostring(extra.sources[key] or 0),
                                  pick = function() ns.PickSource(key) end }
        end
        if ns.FiltersOn() > 0 then
            items[#items + 1] = { text = L.FILTERS_CLEAR, icon = CLEAR_ICON, tip = L.FILTERS_CLEAR_TIP,
                                  pick = function() ns.ClearFilters() end }
        end
    end
    return items
end

-- The reputations -----------------------------------------------------------------------------------

local function repLineLabel(line)
    if line == nil then return L.STRIP_ALL, S.TAB.list end
    if line == 0 then return L.STRIP_OTHER, ACT_ICON.other end
    return ns.LineName(line), ns.LINE_ICON[line]
end

-- The currency a faction's items cost, or nil.
local function factionCurrency(id)
    for _, e in ipairs(ns.repRows[id] or {}) do
        if e.cur > 0 and e.cost > 0 then return e.cur end
    end
end

-- Is the faction one of the player's side (the list of them is read only when it is needed).
local function ownFaction(id)
    local row = id and ns.factionRow[id]
    if not row then return false end
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    mine = (mine == "Horde" and "H") or (mine == "Alliance" and "A") or ""
    return row[3] == "" or mine == "" or row[3] == mine
end

-- The factions a page lists: the battlegrounds' live on the PvP tab (owner's request of
-- 2026-12-09), every other one on Reputations.
local function pageFactions(P)
    if P == bgP then return ns.PvpFactions() end
    local out = {}
    for _, f in ipairs(ns.Factions()) do
        if not ns.PVP_FACTIONS[f.id] then out[#out + 1] = f end
    end
    return out
end

-- What a faction gives, standing by standing (the Reputations page, and a battleground's on the
-- PvP tab).
local function paintLadder(repP)
    if not ownFaction(repP.faction) or (ns.PVP_FACTIONS[repP.faction] and true or false) ~= (repP == bgP) then
        local factions = pageFactions(repP)
        repP.faction, repP.line = factions[1] and factions[1].id or nil, nil
    end
    local st = repP.faction and ns.Standing(repP.faction)
    -- the blocks stand until something they show changes: a click on a row builds nothing
    local memo = repP.memo
    local function make()
        local m = { blocks = {}, shown = 0, profs = {}, skill = false }
        local longest = ""
        if repP.faction then
            local rows
            rows, m.profs, m.shown = ns.Ladder(repP.faction, { filter = ns.db.filter, find = find, line = repP.line })
            if repP.line and m.shown == 0 then
                repP.line = nil
                rows, m.profs, m.shown = ns.Ladder(repP.faction, { filter = ns.db.filter, find = find })
            end
            local cur
            local byName = {}
            for _, it in ipairs(rows) do
                if it.head then
                    cur = { views = {}, count = it.count, disc = STANDING_COLOR[it.head] or S.MUTED,
                            title = it.head == 0 and L.S_SOLD or ns.StandingName(it.head), main = false }
                    if it.band == "unknown" then
                        cur.right, cur.rightColor = L.BAND_SOLD, S.FAINT
                    elseif it.band == "open" then
                        cur.right, cur.rightColor, cur.rmark = L.BAND_OPEN, S.GOOD, "check"
                    elseif it.band == "next" then
                        cur.right, cur.rightColor = L.BAND_NEXT:format(number(it.need)), S.TEXT
                        cur.share, cur.accent = ns.StandingShare(st.reaction, st.earned), true
                    else
                        cur.right, cur.rightColor = L.BAND_NEXT:format(number(it.need)), S.FAINT
                        cur.rmark, cur.dimmed = "lock", true
                    end
                    m.blocks[#m.blocks + 1] = cur
                elseif cur and not it.here then
                    local v = newView(it)
                    cur.views[#cur.views + 1] = v
                    -- the same name again in the faction's list (a ring for each level bracket):
                    -- all of them are twins, told apart by their level in the number column
                    local name = it.spell == 0 and ns.ItemName(it.item)
                    if name and name ~= "..." then
                        local first = byName[name]
                        if first then
                            first.twin, v.twin, m.skill, m.levels = true, true, true, true
                        else
                            byName[name] = v
                        end
                    end
                    if it.spell > 0 then m.skill, m.recipes = true, true end
                    if it.quest then m.quests = true end
                    if it.cost > 0 then
                        local text = it.cur > 0 and number(it.cost) or S.MoneyText(it.cost, true)
                        if #text > #longest then longest = text end
                    end
                end
            end
        end
        repP.skill = m.skill
        repP.priceW = longest ~= "" and math.max(24, measure(longest) + 2) or nil
        repP.showProf = repP.line == nil and #m.profs > 1
        m.priceW, m.showProf = repP.priceW, repP.showProf
        local every = {}
        for _, blk in ipairs(m.blocks) do
            for _, v in ipairs(blk.views) do
                v.main = false
                every[#every + 1] = v
            end
        end
        m.cols = fitCols(repP, every)
        return m
    end
    if not (memo and memo.stamp == repP.sig() .. "|" .. ns.version) then
        memo = make()
        -- the line may have been given up inside: the stamp is of what was built
        memo.stamp = repP.sig() .. "|" .. ns.version
        repP.memo = memo
    end
    local blocks, shown, profs, skill = memo.blocks, memo.shown, memo.profs, memo.skill
    repP.skill, repP.priceW, repP.showProf, repP.colsNow = skill, memo.priceW, memo.showProf, memo.cols
    local chips
    if #profs > 1 then
        chips = { { label = L.STRIP_ALL, icon = S.TAB.list, count = nil, on = repP.line == nil, all = true,
                    pick = function() ns.PickRepLine(nil, repP) end } }
        local all = 0
        for _, pr in ipairs(profs) do
            local text, icon = repLineLabel(pr.line)
            all = all + pr.count
            chips[#chips + 1] = { key = pr.line, label = text, icon = icon, count = pr.count, on = repP.line == pr.line,
                                  pick = function() ns.PickRepLine(pr.line, repP) end }
        end
        chips[1].count = all
    end
    paintList(repP, blocks, chips)
    local cur = repP.faction and factionCurrency(repP.faction)
    local c = cur and ns.Currency(cur)
    local legend = {}
    if memo.recipes then legend[#legend + 1] = { sample = "200", text = L.LEG_SKILL } end
    if memo.levels then legend[#legend + 1] = { sample = "58", text = L.LEG_LEVEL, opt = memo.recipes } end
    if repP.priceW then
        legend[#legend + 1] = { sample = "45", color = S.GOLD_DIM,
                                text = L.LEG_PRICE:format(c and c.name or L.CURRENCY), opt = true }
    end
    if memo.quests then legend[#legend + 1] = { icon = ns.KIND_ICON.quest, text = L.SRC_QUEST, opt = true } end
    legend[#legend + 1] = { sep = true }
    legend[#legend + 1] = { mark = "check", text = L.S_KNOWN }
    legend[#legend + 1] = { mark = "dot", text = L.S_CAN }
    legend[#legend + 1] = { mark = "ring", text = L.LEG_LOCKED }
    repP.legend:Set(legend)
    if repP ~= bgP then
        drops[1]:Set(st and st.name or "", repP.faction and ns.FactionIcon(repP.faction) or PAGE_ICON[2],
                     st and (st.met and ns.StandingName(st.reaction) or L.NOT_MET) or nil,
                     st and st.met and STANDING_COLOR[st.reaction] or S.FAINT)
        drops[1].menuW, drops[1].menuFill = 290, pageW()
    end
    if c then
        showCount((c.icon and (S.IconTag(c.icon, 14) .. " ") or "")
            .. colour(number(c.have), S.TEXT) .. " " .. (c.name or L.CURRENCY))
    else
        showCount(S.Emph(L.COUNT:format(shown)))
    end
end
local function paintReputations() paintLadder(repP) end
repP.sig = function() return table.concat({ repP.faction or "", tostring(repP.line), ns.db.filter, find, goneSig() }, "|") end
bgP.sig = function() return table.concat({ bgP.faction or "", tostring(bgP.line), ns.db.filter, find, goneSig() }, "|") end

local function factionItems()
    local items, group = {}, nil
    for _, f in ipairs(pageFactions(repP)) do
        if f.group ~= group then
            group = f.group
            items[#items + 1] = { head = L["GROUP_" .. group:upper()] }
        end
        local standing = f.met and ns.StandingName(f.reaction) or L.NOT_MET
        local tip = f.can > 0 and L.TIP_CAN:format(f.can) or L.TIP_ITEMS:format(f.count)
        if f.level > 0 then tip = tip .. "\n" .. L.TIP_LEVEL:format(f.level) end
        items[#items + 1] = { text = f.level > 0 and (f.name .. "  " .. colour(f.level, S.FAINT)) or f.name,
                              icon = f.icon, on = f.id == repP.faction,
                              right = f.can > 0 and (standing .. "  " .. colour(f.can, S.WARN)) or standing,
                              tip = tip .. "\n" .. colour(f.fav and L.TIP_UNFAV or L.TIP_FAV, S.MUTED),
                              pick = function() ns.PickFaction(f.id) end,
                              alt = function() ns.SetFav(f.id, not f.fav) end }
    end
    return items
end

-- For Reals -----------------------------------------------------------------------------------------
-- What the Undermine Trader sells for Tarnished Undermine Reals. On top a strip says what the
-- character holds, where the Reals come from and where the trader stands; the class is a
-- drop-down list (this character's class at first), the slot is the chips, a row has its price.

realP.top = D.STRIP + 5

local function classLabel(c)
    if c == 0 then return L.CLASS_ALL, S.TAB.list end
    local id = c == "mine" and ns.MyClass() or c
    local name = ns.PlayerClassName(id)
    return c == "mine" and L.CLASS_MINE:format(name) or name, ns.ClassIcon(id) or S.TAB.list
end

local function buildRealStrip(card)
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", D.PAD, -5)
    f:SetSize(listW(), D.STRIP)
    f:EnableMouse(true)
    S.Box(f, { 1, 0.925, 0.784, 0.05 }, S.LINE, S.R_MD)
    f.icon = S.IconBox(f, 32)
    f.icon:SetPoint("LEFT", 8, 0)
    f.name = S.Text(f, 14, S.GOLD, nil, "bold")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, 0)
    f.name:SetWordWrap(false)
    f.have = S.Text(f, 12, S.MUTED)
    f.have:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 0)
    f.have:SetWordWrap(false)
    f.bar = S.Progress(f, 6)
    f.bar:SetWidth(84)
    f.bar:SetPoint("LEFT", f.have, "RIGHT", 8, 0)
    f.map = S.Button(f, 80, 28)
    f.map:SetPoint("RIGHT", -8, 0)
    S.SetButtonIcon(f.map, ACT_ICON.map)
    f.map:SetText(L.MAP)
    f.map:SetWidth(27 + measure(L.MAP, 13) + 10)
    textTip(f.map)
    f.map:SetScript("OnClick", function()
        if f.spot then ns.SetPin(f.spot, true) end
    end)
    f.who = S.Text(f, 13, S.GOLD)
    f.who:SetPoint("TOPRIGHT", f.map, "LEFT", -10, 15)
    f.who:SetJustifyH("RIGHT")
    f.who:SetWordWrap(false)
    f.zone = S.Text(f, 12, S.MUTED)
    f.zone:SetPoint("BOTTOMRIGHT", f.map, "LEFT", -10, -15)
    f.zone:SetJustifyH("RIGHT")
    f.zone:SetWordWrap(false)
    f.how = S.Text(f, 12, S.MUTED)
    f.how:SetJustifyH("LEFT")
    f.how:SetJustifyV("MIDDLE")
    f.how:SetWordWrap(true)
    if f.how.SetMaxLines then f.how:SetMaxLines(2) end
    f.how:SetText(L.REAL_HOW)
    textTip(f)
    return f
end

-- The strip: the Reals held (with the cap when the game names one), where they come from in
-- the room between, and the trader with the way to the map.
local function paintRealStrip()
    local f = realP.strip
    local r = ns.Reals()
    f.icon:SetIcon(r.icon)
    f.name:SetText(r.name)
    local have = r.cap and L.REAL_HAVE_CAP:format(number(r.have), number(r.cap)) or L.REAL_HAVE:format(number(r.have))
    f.have:SetText(S.Emph(have))
    f.bar:SetShown(r.cap ~= nil)
    if r.cap then f.bar:Set(math.min(1, r.have / r.cap), S.GOOD) end
    local spot = ns.RealVendor()
    f.spot = spot
    f.who:SetText(spot and spot.who or "")
    f.zone:SetText(spot and spot.zone or "")
    f.map:SetEnabled(spot ~= nil)
    f.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
    local left = 48 + math.max(measure(r.name, 14, "bold"), measure(have) + (r.cap and 92 or 0))
    local right = 8 + f.map:GetWidth() + 10
        + (spot and math.max(measure(spot.who, 13), measure(spot.zone or "")) or 0)
    f:SetWidth(listW())
    local room = listW() - left - right - 40
    -- the tooltip always says it; the strip only while two lines of it fit
    local fits = room >= 150 and measure(L.REAL_HOW) <= 2 * room - 24
    f.how:SetShown(fits)
    f.how:ClearAllPoints()
    f.how:SetPoint("LEFT", left + 20, 0)
    f.how:SetSize(math.max(1, room), D.STRIP - 8)
    f.tip, f.tip2 = r.name, have .. "\n" .. L.REAL_HOW
end

local function paintReals()
    if realP.class == nil then realP.class = ns.MyClass() > 0 and "mine" or 0 end
    local opts = { slot = realP.slot, class = realP.class, filter = ns.db.filter, find = find }
    local rows, slots, classes, total = ns.RealList(opts)
    if realP.slot and not slots[realP.slot] then
        -- the chosen slot has nothing for this class or filter: back to every slot
        realP.slot, opts.slot = nil, nil
        rows, slots, classes, total = ns.RealList(opts)
    end
    -- the blocks stand until something they show changes: a click on a row builds nothing
    local memo = realP.memo
    local stamp = realP.sig() .. "|" .. ns.version
    if not (memo and memo.stamp == stamp) then
        memo = { stamp = stamp, blocks = {}, other = false }
        realP.memo = memo
        local longest, every = "", {}
        for _, b in ipairs(ns.RealBlocks(rows)) do
            local title, icon = realSlot(b.key)
            local blk = { views = {}, count = #b.rows, main = false, icon = icon, title = title }
            for i, e in ipairs(b.rows) do
                local v = newView(e)
                blk.views[i], every[#every + 1] = v, v
                local text = number(e.cost)
                if #text > #longest then longest = text end
                if e.state == "class" then memo.other = true end
            end
            if b.have > 0 then blk.right, blk.rmark = tostring(b.have), "check" end
            memo.blocks[#memo.blocks + 1] = blk
        end
        memo.priceW = longest ~= "" and math.max(24, measure(longest) + 2) or nil
        -- a class's picture stands in a row while the list mixes the classes
        memo.showClass = realP.class == 0
        realP.priceW, realP.showProf, realP.skill, realP.showKind = memo.priceW, memo.showClass, false, false
        memo.cols = fitCols(realP, every)
    end
    realP.skill, realP.showKind = false, false
    realP.priceW, realP.showProf, realP.colsNow = memo.priceW, memo.showClass, memo.cols
    local chips = { { label = L.SLOT_ALL, icon = S.TAB.list, count = total, on = realP.slot == nil, all = true,
                      pick = function() ns.PickRealSlot(nil) end } }
    for _, s in ipairs(ns.SlotList(slots)) do
        local label, icon = realSlot(s.key)
        chips[#chips + 1] = { key = s.key, label = label, icon = icon, count = s.count, on = realP.slot == s.key,
                              pick = function() ns.PickRealSlot(s.key) end }
    end
    realP.classes = classes
    paintList(realP, memo.blocks, chips)
    paintRealStrip()
    local legend = { { sample = "100", color = S.GOLD_DIM, text = L.LEG_REALS, opt = true },
                     { sep = true },
                     { mark = "check", text = L.S_HAVE },
                     { mark = "dot", text = L.S_BUY },
                     { mark = "ring", text = L.LEG_SHORT } }
    if memo.other then legend[#legend + 1] = { mark = "lock", text = L.S_CLASS } end
    realP.legend:Set(legend)
    drops[1]:Set(classLabel(realP.class))
    drops[1].menuW, drops[1].menuFill = nil, nil
    showCount(S.Emph(L.COUNT:format(#rows)))
end
realP.sig = function()
    return table.concat({ realP.slot or "", tostring(realP.class), ns.db.filter, find, goneSig() }, "|")
end

-- This character's class, every class, then each class with how many items it can use.
local function classItems()
    local items = {}
    local mine = ns.MyClass()
    if mine > 0 then
        local text, icon = classLabel("mine")
        items[#items + 1] = { text = text, icon = icon, on = realP.class == "mine",
                              pick = function() ns.PickRealClass("mine") end }
    end
    items[#items + 1] = { text = L.CLASS_ALL, icon = S.TAB.list, on = realP.class == 0,
                          pick = function() ns.PickRealClass(0) end }
    local counts = realP.classes or {}
    for _, id in ipairs(ns.CLASS_IDS) do
        local text, icon = classLabel(id)
        items[#items + 1] = { text = text, icon = icon, right = tostring((counts[id] or 0) + (counts[0] or 0)),
                              on = realP.class == id, pick = function() ns.PickRealClass(id) end }
    end
    return items
end

-- The Darkmoon Faire ---------------------------------------------------------------------------------
-- What the Darkmoon Faire gives (owner's request of 2026-12-09). On top a strip says the tickets
-- held, the reputation with the faire and which turn-ins it still has open, and where the ticket
-- vendor stands; the first drop-down list is where the faire stands this month (the game does not
-- tell an addon), the parts are the chips: the decks' trinkets, the tickets' goods, what is sold
-- for gold, and the turn-ins that give tickets, a block per tier.

fairP.top = D.STRIP + 5
local FAIR_PART_ICON = { deck = TI .. "INV_Misc_Ticket_Tarot_BlueDragon_01", ticket = ns.FAIR_ICON,
                         gold = TI .. "INV_Misc_Coin_02", turnin = TI .. "INV_Misc_Bag_10" }
local FAIR_SITE_NAME = { L.FAIR_ELWYNN, L.FAIR_MULGORE }

local function siteLabel(i)
    local s = ns.FairSites()[i]
    return (s and s.zone) or FAIR_SITE_NAME[i] or "", ACT_ICON.map
end

local function buildFairStrip(card)
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", D.PAD, -5)
    f:SetSize(listW(), D.STRIP)
    f:EnableMouse(true)
    S.Box(f, { 1, 0.925, 0.784, 0.05 }, S.LINE, S.R_MD)
    f.icon = S.IconBox(f, 32)
    f.icon:SetPoint("LEFT", 8, 0)
    f.name = S.Text(f, 14, S.GOLD, nil, "bold")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, 0)
    f.name:SetWordWrap(false)
    f.have = S.Text(f, 12, S.MUTED)
    f.have:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 0)
    f.have:SetWordWrap(false)
    f.map = S.Button(f, 80, 28)
    f.map:SetPoint("RIGHT", -8, 0)
    S.SetButtonIcon(f.map, ACT_ICON.map)
    f.map:SetText(L.MAP)
    f.map:SetWidth(27 + measure(L.MAP, 13) + 10)
    textTip(f.map)
    f.map:SetScript("OnClick", function()
        if f.spot then ns.SetPin(f.spot, true) end
    end)
    f.who = S.Text(f, 13, S.GOLD)
    f.who:SetPoint("TOPRIGHT", f.map, "LEFT", -10, 15)
    f.who:SetJustifyH("RIGHT")
    f.who:SetWordWrap(false)
    f.zone = S.Text(f, 12, S.MUTED)
    f.zone:SetPoint("BOTTOMRIGHT", f.map, "LEFT", -10, -15)
    f.zone:SetJustifyH("RIGHT")
    f.zone:SetWordWrap(false)
    -- in the room between: the standing, and which turn-ins it leaves open
    f.rep = S.Text(f, 12, S.TEXT)
    f.rep:SetJustifyH("LEFT")
    f.rep:SetWordWrap(false)
    f.tier = S.Text(f, 12, S.MUTED)
    f.tier:SetJustifyH("LEFT")
    f.tier:SetWordWrap(false)
    textTip(f)
    return f
end

-- Who sells for tickets, at the site chosen.
local function fairVendor()
    for _, raw in ipairs(ns.Data.fair and ns.Data.fair.rows or {}) do
        if raw[3] > 0 then
            local e = ns.Fair(raw[1])
            return e and ns.Spot(e.npc) or nil
        end
    end
    return nil
end

local function paintFairStrip()
    local f = fairP.strip
    local t, r = ns.FairTickets(), ns.FairRep()
    f.icon:SetIcon(t.icon)
    f.name:SetText(t.name)
    local have = L.REAL_HAVE:format(number(t.have))
    f.have:SetText(S.Emph(have))
    local spot = fairVendor()
    f.spot = spot
    f.who:SetText(spot and spot.who or "")
    f.zone:SetText(spot and spot.zone or "")
    f.map:SetEnabled(spot ~= nil)
    f.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
    local standing = L.FAIR_REP:format(ns.StandingName(r.reaction), number(r.earned))
    local tier = r.tier and L.FAIR_TIERS_OPEN:format(r.tier) or L.FAIR_TIERS_NONE
    -- the tickets' own name is long, so the strip names them shortly and the tooltip in full
    f.name:SetText(L.FAIR_TICKETS_SHORT)
    local left = 48 + math.max(measure(L.FAIR_TICKETS_SHORT, 14, "bold"), measure(have))
    local right = 8 + f.map:GetWidth() + 10
        + (spot and math.max(measure(spot.who, 13, "bold"), measure(spot.zone or "")) or 0)
    f:SetWidth(listW())
    local room = listW() - left - right - 48
    -- each line shows while it fits; the tooltip always has both, and a tier's block says its own
    f.rep:SetShown(room >= measure(standing))
    f.tier:SetShown(room >= measure(tier))
    f.rep:ClearAllPoints()
    f.rep:SetPoint("TOPLEFT", left + 20, -8)
    f.rep:SetWidth(math.max(1, room))
    f.rep:SetText(standing)
    f.tier:ClearAllPoints()
    f.tier:SetPoint("BOTTOMLEFT", left + 20, 8)
    f.tier:SetWidth(math.max(1, room))
    f.tier:SetText(colour(tier, r.tier and S.MUTED or S.WARN))
    -- with a price addon, the cheapest tickets the reputation and the level still allow
    local best, per = ns.FairCheapest()
    local cheap = best and ("\n" .. L.FAIR_CHEAPEST:format(ns.ItemName(best.item), S.MoneyText(per, true))) or ""
    f.tip, f.tip2 = t.name, have .. "\n" .. standing .. "\n" .. tier .. cheap .. "\n\n" .. L.FAIR_HOW
end

local function paintFair()
    local opts = { part = fairP.part, filter = ns.db.filter, find = find }
    local rows, parts, total = ns.FairList(opts)
    if fairP.part and not parts[fairP.part] then
        fairP.part, opts.part = nil, nil
        rows, parts, total = ns.FairList(opts)
    end
    local memo = fairP.memo
    local stamp = fairP.sig() .. "|" .. ns.version
    if not (memo and memo.stamp == stamp) then
        memo = { stamp = stamp, blocks = {}, closed = false }
        fairP.memo = memo
        local longest, every = "", {}
        for _, b in ipairs(ns.FairBlocks(rows)) do
            local blk = { views = {}, count = #b.rows, main = false, icon = FAIR_PART_ICON[b.key],
                          title = L["FAIR_PART_" .. b.key:upper()] }
            if b.tier then
                blk.title = L.FAIR_TIER:format(b.tier) .. ", " .. L.FAIR_GIVE:format(b.give)
                if b.open then
                    blk.right, blk.rightColor = L.FAIR_TIER_UNTIL:format(number(b.cap)), S.FAINT
                else
                    blk.right, blk.rightColor, blk.rmark = L.S_FAIR_CLOSED, S.FAINT, "lock"
                    blk.dimmed, memo.closed = true, true
                end
            elseif b.have > 0 then
                blk.right, blk.rmark = tostring(b.have), "check"
            end
            for i, e in ipairs(b.rows) do
                local v = newView(e)
                blk.views[i], every[#every + 1] = v, v
                local text = ns.FairPrice(e) or ""
                if measure(text) > measure(longest) then longest = text end
                if ns.FairTicketCost(e) then memo.priced = true end
            end
            memo.blocks[#memo.blocks + 1] = blk
        end
        memo.priceW = longest ~= "" and math.max(24, measure(longest) + 2) or nil
        fairP.priceW, fairP.showProf, fairP.skill, fairP.showKind = memo.priceW, false, false, false
        memo.cols = fitCols(fairP, every)
    end
    fairP.skill, fairP.showKind = false, false
    fairP.priceW, fairP.showProf, fairP.colsNow = memo.priceW, false, memo.cols
    local chips = { { label = L.FILTER_ALL, icon = S.TAB.list, count = total, on = fairP.part == nil, all = true,
                      pick = function() ns.PickFairPart(nil) end } }
    for _, key in ipairs(ns.FAIR_PARTS) do
        if parts[key] then
            chips[#chips + 1] = { key = key, label = L["FAIR_PART_" .. key:upper()], icon = FAIR_PART_ICON[key],
                                  count = parts[key], on = fairP.part == key,
                                  pick = function() ns.PickFairPart(key) end }
        end
    end
    paintList(fairP, memo.blocks, chips)
    paintFairStrip()
    local legend = {}
    if not fairP.part or fairP.part == "ticket" then
        legend[#legend + 1] = { sample = "50", color = S.GOLD_DIM, text = L.LEG_FAIR_TICKETS, opt = true }
    end
    if not fairP.part or fairP.part == "deck" then
        legend[#legend + 1] = { sample = "3/8", color = S.GOLD_DIM, text = L.LEG_FAIR_CARDS, opt = true }
    end
    if not fairP.part or fairP.part == "turnin" then
        legend[#legend + 1] = { sample = "+8", color = S.GOLD_DIM, text = L.LEG_FAIR_GIVE, opt = true }
        if memo.priced then legend[#legend + 1] = { icon = AH_ICON, text = L.LEG_FAIR_PER_TICKET } end
    end
    legend[#legend + 1] = { sep = true }
    legend[#legend + 1] = { mark = "check", text = L.S_HAVE }
    legend[#legend + 1] = { mark = "dot", text = L.LEG_FAIR_CAN }
    legend[#legend + 1] = { mark = "ring", text = L.LEG_FAIR_SHORT }
    if memo.closed then legend[#legend + 1] = { mark = "lock", text = L.S_FAIR_CLOSED } end
    fairP.legend:Set(legend)
    drops[1]:Set(siteLabel(ns.FairSite()))
    drops[1].menuW, drops[1].menuFill = nil, nil
    showCount(S.Emph(L.COUNT:format(#rows)))
end
fairP.sig = function()
    return table.concat({ fairP.part or "", ns.db.filter, find, goneSig(), tostring(ns.FairSite()) }, "|")
end

-- Where the faire stands this month: its two sites.
local function siteItems()
    local items = {}
    for i in ipairs(ns.FairSites()) do
        local text, icon = siteLabel(i)
        items[#items + 1] = { text = text, icon = icon, on = ns.FairSite() == i,
                              pick = function() ns.SetFairSite(i) end }
    end
    return items
end

-- World drops --------------------------------------------------------------------------------------
-- The rare and epic gear any monster of its level can drop: the type and the quality are
-- drop-down lists, the slot is the chips, a row has the level the item asks for and, with a
-- price addon, what the auction asks.

local function typeLabel(t)
    if not t then return L.TYPE_ALL, S.TAB.list end
    return ns.TypeName(t), ns.TYPE_ICON[t] or ns.KIND_ICON.other
end
local function qualityLabel(q)
    if not q then return L.Q_ALL, PAGE_ICON[WORLD] end
    return S.QualityHex(q) .. ns.QualityName(q) .. "|r", ns.QUALITY_ICON[q]
end

-- Three columns, or two when more than an eighth of the names would be cut in three. The names
-- are measured as the list knows them now: nothing is asked of the game for a row out of sight.
local function dropCols(P, rows)
    local room = math.floor(boxW() / 3) - 1 - 24 - 22 - (P.priceW and (P.priceW + 6) or 0) - skillW()
        - (P.showProf and 18 or 0)
    local cut = 0
    for _, d in ipairs(rows) do
        local name = ns.DropName(d) .. (d.set and ("  " .. T0_MARK) or "")
        if measure(name) > room then cut = cut + 1 end
    end
    return (cut * 8 > #rows) and 2 or 3
end

local function paintWorld()
    local opts = { slot = worldP.slot, type = worldP.type, quality = worldP.quality, t0 = worldP.t0, find = find }
    local rows, slots, types, total, t0 = ns.Drops(opts)
    if worldP.t0 and t0 == 0 then
        -- no tier 0 piece of this type or quality: back to every item
        worldP.t0, opts.t0 = nil, nil
        rows, slots, types, total, t0 = ns.Drops(opts)
    end
    if worldP.slot and not slots[worldP.slot] then
        -- the chosen slot has nothing of this type or quality: back to every slot
        worldP.slot = nil
        opts.slot = nil
        rows, slots, types, total, t0 = ns.Drops(opts)
    end
    local mode = ns.DropMode(worldP.slot, worldP.type, find, rows)
    -- the blocks stand until something they show changes: a click on a row builds nothing
    local memo = worldP.memo
    local stamp = worldP.sig() .. "|" .. ns.version
    if not (memo and memo.stamp == stamp) then
        memo = { stamp = stamp, blocks = {}, have = 0 }
        worldP.memo = memo
        local prices, longest = ns.HasPrices(), ""
        for _, b in ipairs(ns.DropBlocks(rows, mode)) do
            local blk = { views = {}, count = #b.rows, main = false }
            for i, d in ipairs(b.rows) do
                local v = newView(d)
                local price = prices and ns.AuctionPrice(d.item) or nil
                if price then
                    v.price = S.MoneyText(price, true)
                    if measure(v.price) > measure(longest) then longest = v.price end
                end
                blk.views[i] = v
            end
            memo.have = memo.have + b.have
            if mode == "slot" then
                blk.icon, blk.title = ns.SLOT_ICON[b.key], L["SLOT_" .. b.key:upper()]
            elseif mode == "type" then
                blk.icon, blk.title = ns.TYPE_ICON[b.key] or ns.KIND_ICON.other, ns.TypeName(b.key)
            else
                blk.icon, blk.title = TI .. "Achievement_Level_10", L.LEVELS:format(b.from, b.to)
            end
            if b.have > 0 then blk.right, blk.rmark = tostring(b.have), "check" end
            memo.blocks[#memo.blocks + 1] = blk
        end
        memo.priceW = longest ~= "" and math.max(24, measure(longest) + 2) or nil
        -- the type's picture stands in a row while the block's head does not name the type
        memo.showType = mode ~= "type" and worldP.type == nil
        worldP.priceW, worldP.showProf = memo.priceW, memo.showType
        memo.cols = dropCols(worldP, rows)
    end
    worldP.skill, worldP.showKind = true, false
    worldP.priceW, worldP.showProf, worldP.colsNow = memo.priceW, memo.showType, memo.cols
    local chips = { { label = L.SLOT_ALL, icon = S.TAB.list, count = total, on = worldP.slot == nil, all = true,
                      pick = function() ns.PickDropSlot(nil) end } }
    for _, s in ipairs(ns.SlotList(slots)) do
        chips[#chips + 1] = { key = s.key, label = L["SLOT_" .. s.key:upper()], icon = ns.SLOT_ICON[s.key],
                              count = s.count, on = worldP.slot == s.key, pick = function() ns.PickDropSlot(s.key) end }
    end
    -- the tier 0 filter works with the slots: on, the slots count only its pieces
    if t0 > 0 then
        chips[#chips + 1] = { key = "t0", label = L.CHIP_T0, icon = T0_ICON, count = t0, on = worldP.t0 == true,
                              all = true, right = true, pick = function() ns.PickDropT0(not worldP.t0) end }
    end
    worldP.types = types
    paintList(worldP, memo.blocks, chips)
    local legend = { { sample = "55", text = L.LEG_LEVEL } }
    if memo.priceW then legend[#legend + 1] = { icon = AH_ICON, text = L.LEG_AUCTION } end
    legend[#legend + 1] = { sep = true }
    legend[#legend + 1] = { mark = "check", text = L.S_HAVE }
    legend[#legend + 1] = { sep = true, opt = true }
    legend[#legend + 1] = { icon = PAGE_ICON[WORLD], text = L.LEG_BOE, opt = true }
    local anyT0
    for _, d in ipairs(rows) do anyT0 = anyT0 or d.set ~= nil end
    if anyT0 then
        legend[#legend + 1] = { sep = true }
        legend[#legend + 1] = { sample = T0_MARK, color = S.GOLD, text = L.LEG_T0 }
    end
    worldP.legend:Set(legend)
    drops[1]:Set(typeLabel(worldP.type))
    drops[1].menuW, drops[1].menuFill = nil, nil
    drops[2]:Set(qualityLabel(worldP.quality))
    showCount(S.Emph(L.COUNT:format(#rows)))
    ns.AskDrops()
end
worldP.sig = function()
    return table.concat({ worldP.slot or "", worldP.type or "", worldP.quality or "", worldP.t0 and "t0" or "",
                          find, goneSig() }, "|")
end

-- The types of the chosen slot: armour, then weapons, each under the game's own word for it.
local function typeItems()
    local items = { { text = L.TYPE_ALL, icon = S.TAB.list, on = worldP.type == nil,
                      pick = function() ns.PickDropType(nil) end } }
    local class
    for _, t in ipairs(ns.DropTypes(worldP.types or {})) do
        local c = math.floor(t.type / 100)
        if c ~= class then
            -- weapons stand in a column of their own beside armour
            items[#items + 1] = { head = ns.ClassName(c), col = class ~= nil }
            class = c
        end
        local text, icon = typeLabel(t.type)
        items[#items + 1] = { text = text, icon = icon, right = tostring(t.count), on = worldP.type == t.type,
                              pick = function() ns.PickDropType(t.type) end }
    end
    return items
end
local function qualityItems()
    local items = {}
    for _, q in ipairs({ false, 3, 4 }) do
        local text, icon = qualityLabel(q or nil)
        items[#items + 1] = { text = text, icon = icon, on = worldP.quality == (q or nil),
                              pick = function() ns.PickDropQuality(q or nil) end }
    end
    return items
end

-- PvP -----------------------------------------------------------------------------------------------
-- The Premier PvP gear by rank (owner's request of 2026-12-09). On top a strip: the rank with its
-- title, honor against its cap, the marks of honor, the vendors. A set is a block of pairs, the
-- rare piece at the left and at the right the epic one the rank's seal makes of it. Over the
-- strip two chips cut the tab in two (owner's request of 2026-12-09): the rank gear, and the
-- battleground factions, whose ladder of standings then takes the page. The fourteen ranks are
-- a drop-down list on the filter row: a rank there shows only what it opens.

local NAV_H = D.CHIPS
pvpP.top = NAV_H + D.STRIP + 5
bgP.top = NAV_H
pvpP.chipsMin = 1   -- "All" and one set still show: the chips name the parts of the page
local RANK_BADGE = "Interface\\PvPRankBadges\\PvPRank%02d"
local MARK_ITEMS = { 20560, 20559, 20558, 274895 }   -- Alterac Valley, Arathi Basin, Warsong Gulch, Darkspear Islands

local function rankBadge(r) return (r and r > 0) and RANK_BADGE:format(r) or ns.HONOR_ICON end
-- Honor, marks and money as one text: "2 650  [AV] 15".
local function pvpCostText(honor, mark, marks, copper)
    local parts = {}
    if honor > 0 then parts[#parts + 1] = S.IconTag(ns.Honor().icon, 12) .. " " .. number(honor) end
    if marks > 0 then parts[#parts + 1] = marksTag(mark, marks) end
    if copper > 0 then parts[#parts + 1] = S.MoneyText(copper, true) end
    return table.concat(parts, "  ")
end
ns.PvpCostText = pvpCostText
-- "12, General" in the colour of reached (good), not reached (bad) or unknown.
local function rankText(rank)
    local mine = ns.PvpRank()
    local text = L.PVP_RANK_N:format(rank) .. ", " .. ns.PvpTitle(rank)
    if mine == nil then return text end
    return colour(text, mine >= rank and S.GOOD or S.BAD)
end
-- A set's name without what every set of the side shares: "Refuge" of "Field Marshal's Refuge".
local function setShort(set)
    local name = ns.PvpSetName(set, true)
    return name:match("'s%s+(.+)$") or name
end

-- The rows of the chosen PvP item's panel: an epic piece as its three steps (the rare piece, the
-- seal of its rank, the vendor), the others as where, what rank and what it costs.
local function pvpInspect(v)
    local e = v.entry
    local rows = {}
    local spot = ns.Spot(e.npc)
    local where = spot and spot.who ~= "" and (colour(spot.who, S.GOLD) .. (spot.zone and (", " .. spot.zone) or "")) or nil
    if e.role == "epic" then
        local rare = ns.Pvp(e.pair)
        local had = rare and (C_Item.GetItemCount and C_Item.GetItemCount(rare.item, true) or 0) > 0
        if rare then
            rows[#rows + 1] = { icon = ns.ItemIcon(rare.item), label = L.F_STEP_RARE,
                                value = had and colour(L.F_IN_BAGS, S.GOOD)
                                    or pvpCostText(rare.honor, rare.mark, rare.marks, 0),
                                short = had and colour(L.F_IN_BAGS, S.GOOD) or nil }
        end
        if e.seal then
            rows[#rows + 1] = { icon = ns.ItemIcon(e.seal), label = L.F_STEP_SEAL,
                                value = rankText(e.rank) .. "  " .. pvpCostText(e.honor, 0, 0, 0),
                                short = rankText(e.rank) }
        end
    else
        if e.rank > 0 then
            rows[#rows + 1] = { icon = rankBadge(e.rank), label = L.F_RANK, value = rankText(e.rank) }
        end
        local cost = pvpCostText(e.honor, e.mark, e.marks, e.copper)
        if cost ~= "" then rows[#rows + 1] = { icon = ns.Honor().icon, label = L.F_COST, value = cost } end
        if e.role == "rare" then
            local epic = ns.Pvp(e.pair)
            if epic then
                rows[#rows + 1] = { icon = ns.ItemIcon(epic.item), label = L.F_THEN,
                                    value = L.F_THEN_V:format(epic.rank), short = L.PVP_RANK_N:format(epic.rank) }
            end
        end
    end
    if where then
        rows[#rows + 1] = { icon = ns.KIND_ICON.vendor, label = L.F_SOURCE, value = where, short = colour(spot.who, S.GOLD) }
    end
    local text, c = ns.StateText(v.state, v.arg or e)
    rows[#rows + 1] = { mark = v.mark or "none", markColor = v.markColor, label = L.F_STATE, value = colour(text, c) }
    return rows, spot
end
ns.PvpInspect = pvpInspect

-- The facts of a PvP item for its tooltip: { label, value, colour }.
function pvpFacts(e, state, arg)
    local out = {}
    if e.set then
        local set = ns.PvpSets()[e.set]
        out[#out + 1] = { L.F_SET, ns.PvpSetName(set, e.role == "epic") }
    end
    if e.role == "epic" then
        local rare = ns.Pvp(e.pair)
        if rare then out[#out + 1] = { L.F_STEP_RARE, ns.ItemName(rare.item) } end
        if e.seal then out[#out + 1] = { L.F_STEP_SEAL, ns.ItemName(e.seal) } end
    end
    if e.rank > 0 then
        local mine = ns.PvpRank()
        out[#out + 1] = { L.F_RANK, L.PVP_RANK_N:format(e.rank) .. ", " .. ns.PvpTitle(e.rank),
                          mine and (mine >= e.rank and S.GOOD or S.BAD) or nil }
    end
    local need = ns.PvpNeeds(e)
    local cost = pvpCostText(need.honor, need.mark, need.marks, need.copper)
    if cost ~= "" then out[#out + 1] = { L.F_COST, cost } end
    local spot = ns.Spot(e.npc)
    if spot and spot.who ~= "" then
        out[#out + 1] = { L.F_WHO, spot.zone and (spot.who .. ", " .. spot.zone) or spot.who }
    end
    local text, c = ns.StateText(state, arg or e)
    out[#out + 1] = { L.F_STATE, text, c }
    return out, spot, {}
end

-- The two parts of the tab as chips over a page's card: the rank gear and the battlegrounds.
local function buildPvpNav(card)
    local f = buildChips(card)
    f:SetPoint("TOPLEFT", D.PAD, -5)
    return f
end
local function paintPvpNav(P)
    local bg = pvpP.bg ~= nil
    P.nav:Set({ { label = L.PVP_GEAR, icon = ns.PVP_PART_ICON.set, on = not bg, tip = L.PVP_GEAR_TIP,
                  pick = function() ns.PickPvpSection("gear") end },
                { label = L.PVP_BG, icon = PAGE_ICON[2], on = bg, tip = L.PVP_BG_TIP,
                  pick = function() ns.PickPvpSection("bg") end } })
end

-- The strip under the chips.
local function buildPvpStrip(card)
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", D.PAD, -5 - NAV_H)
    f:SetSize(listW(), D.STRIP)
    f:EnableMouse(true)
    S.Box(f, { 1, 0.925, 0.784, 0.05 }, S.LINE, S.R_MD)
    f.badge = f:CreateTexture(nil, "ARTWORK")
    f.badge:SetSize(30, 30)
    f.badge:SetPoint("LEFT", 9, 0)
    f.name = S.Text(f, 14, S.GOLD, nil, "bold")
    f.name:SetPoint("TOPLEFT", 48, -6)
    f.name:SetWordWrap(false)
    f.rank = S.Text(f, 12, S.MUTED)
    f.rank:SetPoint("BOTTOMLEFT", 48, 6)
    f.rank:SetWordWrap(false)
    f.honor = CreateFrame("Frame", nil, f)
    f.honor:SetSize(150, 18)
    f.honor:EnableMouse(true)
    f.honor.icon = S.IconBox(f.honor, 16)
    f.honor.icon:SetPoint("LEFT")
    f.honor.text = S.Text(f.honor, 12, S.TEXT)
    f.honor.text:SetPoint("LEFT", 22, 0)
    f.honor.text:SetWordWrap(false)
    textTip(f.honor)
    f.bar = S.Progress(f, 6)
    f.bar:SetWidth(120)
    f.marks = {}
    for i, item in ipairs(MARK_ITEMS) do
        local m = CreateFrame("Frame", nil, f)
        m:SetSize(44, 16)
        m:EnableMouse(true)
        m.icon = S.IconBox(m, 14)
        m.icon:SetPoint("LEFT")
        m.text = S.Text(m, 12, S.TEXT)
        m.text:SetPoint("LEFT", 18, 0)
        m.text:SetWordWrap(false)
        m.item = item
        textTip(m)
        f.marks[i] = m
    end
    f.map = S.Button(f, 80, 28)
    f.map:SetPoint("RIGHT", -8, 0)
    S.SetButtonIcon(f.map, ACT_ICON.map)
    f.map:SetText(L.MAP)
    f.map:SetWidth(27 + measure(L.MAP, 13) + 10)
    textTip(f.map)
    f.map:SetScript("OnClick", function()
        if f.spot then ns.SetPin(f.spot, true) end
    end)
    textTip(f)
    return f
end

local function paintPvpStrip()
    local f = pvpP.strip
    f:SetWidth(listW())     -- the wish panel folds and opens beside it
    local rank = ns.PvpRank()
    local sd = ns.Side()
    f.badge:SetTexture(rankBadge(rank))
    f.name:SetText(rank and rank > 0 and ns.PvpTitle(rank) or L.PVP_NO_RANK)
    f.rank:SetText(rank == nil and L.PVP_RANK_UNKNOWN or L.PVP_RANK_OF:format(rank, ns.PVP_RANKS))
    local h = ns.Honor()
    local text = h.cap and L.REAL_HAVE_CAP:format(number(h.have), number(h.cap)) or number(h.have)
    local left = 48 + math.max(measure(f.name:GetText() or "", 14, "bold"), measure(f.rank:GetText() or "")) + 18
    f.honor:ClearAllPoints()
    f.honor:SetPoint("TOPLEFT", left, -5)
    f.honor.icon:SetIcon(h.icon)
    f.honor.text:SetText(S.Emph(text))
    f.honor.tip, f.honor.tip2 = h.name, L.PVP_HONOR_TIP
    f.bar:SetShown(h.cap ~= nil)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("LEFT", f.honor, "LEFT", 22 + measure(text) + 8, 0)
    if h.cap then f.bar:Set(math.min(1, h.have / math.max(1, h.cap)), S.GOOD) end
    -- the marks under it, as far as they fit before the map button
    local x = left
    local limit = listW() - 8 - f.map:GetWidth() - 8
    for _, m in ipairs(f.marks) do
        local n = ns.Marks(m.item)
        local w = 18 + measure(tostring(n)) + 10
        m:ClearAllPoints()
        m:SetPoint("BOTTOMLEFT", x, 6)
        m:SetWidth(w)
        m.icon:SetIcon(ns.ItemIcon(m.item))
        m.text:SetText(tostring(n))
        m.tip, m.tip2 = ns.ItemName(m.item), L.PVP_MARK_TIP
        m:SetShown(x + w <= limit)
        x = x + w + 4
    end
    local v = ns.Data.pvp and ns.Data.pvp.vendors[sd ~= "" and sd or "H"] or {}
    local spot = ns.Spot(v.armor)
    f.spot = spot
    f.map:SetEnabled(spot ~= nil)
    local names = {}
    for _, k in ipairs({ "armor", "weapon", "acc", "mount" }) do
        local s = ns.Spot(v[k])
        if s and s.who ~= "" then names[#names + 1] = s.who end
    end
    f.map.tip = spot and L.SHOW_MAP_TIP:format(spot.who) or L.NO_PLACE
    f.map.tip2 = names[1] and (L.PVP_VENDORS .. ": " .. table.concat(names, ", ")) or nil
    f.tip, f.tip2 = L.TAB_PVP, L.PVP_STRIP_TIP
end

-- The rank list's own text: every rank, or the one chosen.
local function paintRankDrop()
    local r = pvpP.rank
    local d = pvpP.rankDrop
    d:Set(r and L.PVP_RANK_N:format(r) or L.PVP_RANK_ALL, rankBadge(r))
    d.tip2 = r and (L.PVP_RANK_N:format(r) .. ", " .. ns.PvpTitle(r)) or L.F_RANK_TIP
end
-- The ranks as a list: every rank, then each with its title and how many items it opens.
local function rankItems()
    local counts = pvpP.ranks or {}
    local mine = ns.PvpRank() or 0
    local items = { { text = L.PVP_RANK_ALL, icon = ns.HONOR_ICON, on = pvpP.rank == nil,
                      pick = function() ns.PickPvpRank(nil) end } }
    for r = 1, ns.PVP_RANKS do
        local n = counts[r] or 0
        items[#items + 1] = { text = L.PVP_RANK_N:format(r) .. ", " .. ns.PvpTitle(r), icon = rankBadge(r),
                              right = n > 0 and tostring(n) or nil, on = pvpP.rank == r,
                              tip = L.PVP_LADDER_TIP:format(n) .. (mine >= r and ("\n" .. L.PVP_REACHED) or ""),
                              pick = function() ns.PickPvpRank(r) end }
    end
    return items
end

local function pvpClassLabel(c)
    local id = (c == nil or c == "mine") and ns.MyClass() or c
    local name = ns.PlayerClassName(id)
    return (c == nil or c == "mine") and L.CLASS_MINE:format(name) or name, ns.ClassIcon(id) or S.TAB.list
end

local function paintPvpGear()
    if pvpP.class == nil then pvpP.class = "mine" end
    local opts = { class = pvpP.class, filter = ns.db.filter, find = find, rank = pvpP.rank }
    local chip = pvpP.chip
    if chip then
        local n = chip:match("^set(%d+)$")
        if n then opts.part, opts.set = "set", tonumber(n) else opts.part = chip end
    end
    local blocks, parts, ranks = ns.PvpList(opts)
    local memo = pvpP.memo
    local stamp = pvpP.sig() .. "|" .. ns.version
    if not (memo and memo.stamp == stamp) then
        memo = { stamp = stamp, blocks = {}, shown = 0 }
        pvpP.memo = memo
        local mine = ns.PvpRank() or 0
        local longest, notes = "", ""
        for _, b in ipairs(blocks) do
            local blk = { views = {}, main = false }
            if b.part == "set" then
                blk.icon = ns.ClassIcon(b.set.class)
                blk.title = ns.PvpSetName(b.set, true)
                blk.right, blk.rightColor = L.PVP_PAIR, S.FAINT
            elseif b.part == "weapon" then
                blk.icon = ns.PVP_PART_ICON.weapon
                blk.title = L.PVP_WEAPONS
            else
                blk.icon = ns.PVP_PART_ICON.reward
                blk.title = L.PVP_RANK_N:format(b.rank) .. ": " .. ns.PvpTitle(b.rank)
            end
            if b.rank then
                if mine >= b.rank then blk.right, blk.rightColor, blk.rmark = L.BAND_OPEN, S.GOOD, "check"
                else
                    blk.right, blk.rightColor, blk.rmark = L.PVP_NEEDS:format(b.rank), S.FAINT, "lock"
                    blk.dimmed = b.part == "reward" and pvpP.rank == nil
                end
            end
            local n = 0
            for i = 1, #b.rows do
                local e = b.rows[i]
                if e then
                    local v = newView(e, e.state, select(2, ns.PvpState(e)))
                    blk.views[i] = v
                    n = n + 1
                    decorate(v)
                    if v.price and measure(v.price) > measure(longest) then longest = v.price end
                    if v.note and #v.note > #notes then notes = v.note end
                else
                    blk.views[i] = false
                end
            end
            blk.count = n
            memo.shown = memo.shown + n
            memo.blocks[#memo.blocks + 1] = blk
        end
        memo.priceW = longest ~= "" and math.max(24, measure(longest) + 2) or nil
        memo.noteW = notes ~= "" and math.min(60, measure(notes) + 8) or nil
    end
    pvpP.skill, pvpP.showKind, pvpP.showProf = true, false, false
    pvpP.priceW, pvpP.noteW, pvpP.colsNow = memo.priceW, memo.noteW, 2
    -- the chips: every set of the class, the weapons, the rank rewards
    local all = (parts.set or 0) + (parts.weapon or 0) + (parts.reward or 0)
    local chips = { { label = L.SLOT_ALL, icon = S.TAB.list, count = all, on = chip == nil, all = true,
                      pick = function() ns.PickPvpChip(nil) end } }
    for _, set in ipairs(ns.PvpClassSets(pvpP.class)) do
        local key = "set" .. set.index
        chips[#chips + 1] = { key = key, label = setShort(set), icon = ns.PVP_PART_ICON.set, on = chip == key,
                              pick = function() ns.PickPvpChip(key) end }
    end
    if (parts.weapon or 0) > 0 then
        chips[#chips + 1] = { key = "weapon", label = L.PVP_WEAPONS, icon = ns.PVP_PART_ICON.weapon,
                              count = parts.weapon, on = chip == "weapon", pick = function() ns.PickPvpChip("weapon") end }
    end
    if (parts.reward or 0) > 0 then
        chips[#chips + 1] = { key = "reward", label = L.PVP_REWARDS, icon = ns.PVP_PART_ICON.reward,
                              count = parts.reward, on = chip == "reward", pick = function() ns.PickPvpChip("reward") end }
    end
    paintList(pvpP, memo.blocks, chips)
    pvpP.ranks = ranks
    paintPvpNav(pvpP)
    paintPvpStrip()
    paintRankDrop()
    pvpP.legend:Set({ { sample = "12", text = L.LEG_RANK },
                      { sample = "2650", color = S.GOLD_DIM, text = L.LEG_HONOR, opt = true },
                      { icon = ns.ItemIcon(MARK_ITEMS[1]), text = L.LEG_MARKS, opt = true },
                      { sep = true },
                      { mark = "check", text = L.S_HAVE },
                      { mark = "dot", text = L.S_PVP_BUY },
                      { mark = "ring", text = L.S_PVP_SHORT },
                      { mark = "lock", text = L.LEG_RANK_LOCK, opt = true } })
    drops[1]:Set(pvpClassLabel(pvpP.class))
    drops[1].menuW, drops[1].menuFill = 260, nil
    showCount(S.Emph(L.COUNT:format(memo.shown)))
end
pvpP.sig = function()
    return table.concat({ tostring(pvpP.class), pvpP.chip or "", tostring(pvpP.rank), ns.db.filter, find, goneSig() }, "|")
end

local function paintPvp()
    if pvpP.bg then
        bgP.faction = pvpP.bg
        paintLadder(bgP)
        pvpP.bg = bgP.faction
        paintPvpNav(bgP)
        local st = bgP.faction and ns.Standing(bgP.faction)
        drops[1]:Set(st and st.name or "", bgP.faction and ns.FactionIcon(bgP.faction) or ns.HONOR_ICON,
                     st and (st.met and ns.StandingName(st.reaction) or L.NOT_MET) or nil,
                     st and st.met and STANDING_COLOR[st.reaction] or S.FAINT)
        drops[1].menuW, drops[1].menuFill = 260, nil
    else
        paintPvpGear()
    end
end

-- The first list of the PvP tab: on the rank gear the classes (this character's first), on the
-- battlegrounds their factions with the standings.
local function pvpItems()
    local items = {}
    if pvpP.bg then
        for _, f in ipairs(ns.PvpFactions()) do
            local standing = f.met and ns.StandingName(f.reaction) or L.NOT_MET
            items[#items + 1] = { text = f.name, icon = f.icon, on = pvpP.bg == f.id,
                                  right = f.can > 0 and (standing .. "  " .. colour(f.can, S.WARN)) or standing,
                                  tip = f.can > 0 and L.TIP_CAN:format(f.can) or L.TIP_ITEMS:format(f.count),
                                  pick = function() ns.PickFaction(f.id) end }
        end
        return items
    end
    local mine = ns.MyClass()
    local seen = {}
    local function add(c)
        local id = c == "mine" and mine or c
        if seen[id] then return end
        seen[id] = true
        local text, icon = pvpClassLabel(c)
        items[#items + 1] = { text = text, icon = icon, on = pvpP.class == c,
                              pick = function() ns.PickPvpClass(c) end }
    end
    if mine > 0 then add("mine") end
    local have = {}
    for _, set in ipairs(ns.PvpSets()) do
        if set.side == ns.Side() or ns.Side() == "" then have[set.class] = true end
    end
    for _, id in ipairs(ns.CLASS_IDS) do
        if have[id] then add(id) end
    end
    return items
end

-- The wish list -------------------------------------------------------------------------------------

-- What a wish waits for, in a few words: who has it and where, the skill or the reputation
-- still to go, or where it comes from.
function ns.WishNote(w)
    local state = w.state
    local r, e = w.recipe, w.entry
    if ns.merchant and ns.OfferOf(w.key) then return L.NOTE_HERE end
    if state == "learn" then return L.S_LEARN end
    if state == "can" or state == "sold" then
        local src = r and ns.Source(r)
        local spot = ns.Spot((src and src.npc) or (e and e.npc))
        local who = (src and src.who) or (spot and spot.who ~= "" and spot.who) or nil
        if who then return (spot and spot.zone) and (who .. ", " .. spot.zone) or who end
        if e and e.quest or src and src.quest then return L.S_QUEST end
        return src and L["SRC_" .. src.kind:upper()] or (ns.StateText(state))
    end
    if state == "skill" and r then return L.NOTE_SKILL:format(r.learn, ns.Rank(r.line)) end
    if state == "rep" then
        local entry = e or (type(w.arg) == "table" and w.arg) or nil
        if entry then
            local st = ns.Standing(entry.faction)
            local ask = ns.AskStanding(entry) or entry.standing
            local need = math.max(0, (ns.REP_AT[ask] or 0) - st.earned)
            return L.NOTE_REP:format(ns.StandingName(ask), number(need))
        end
    end
    if state == "hunt" and r then
        local where = r.kind == "drop" and ns.RaidWhere(r.ref)
        return where and where[1] or L["SRC_" .. r.kind:upper()]
    end
    if state == "hunt" and e and e.world then return L.SRC_WORLD end
    if state == "class" and e then return (classNames(e)) end
    return (ns.StateText(state, e or w.arg))
end

local SECTION_TEXT = { prof = "TAB_PROFESSIONS", rep = "TAB_REPUTATIONS", real = "TAB_REALS", world = "TAB_WORLD",
                       pvp = "TAB_PVP", fair = "TAB_FAIR" }
local WISH_SIGN = { can = "dot", grow = "ring", got = "check" }

-- The wish list at the right of every page (owner's request of 2026-12-09) ------------------------
-- Open: the wishes in their groups, a row each with what it waits for and what it costs, and
-- under them what all of them cost, with Buy all here at a vendor who sells some of them. Folded:
-- a narrow strip with the count of each group, which a click opens again. A click on a wish shows
-- it in the panel under the list, as a row of the page would; a right click takes it off.

local MONEY_ICON = TI .. "INV_Misc_Coin_01"
local side
local SIDE_ROW, SIDE_HEAD, SIDE_TOP = 34, 22, 34

local function sideRow(f, i)
    local c = f.rows[i]
    if c then return c end
    c = CreateFrame("Button", nil, f.sheet)
    c:SetFrameLevel((tonumber(f.sheet:GetFrameLevel()) or 0) + 2)
    S.Box(c, S.CLEAR, S.CLEAR, S.R_SM)
    c.icon = S.IconBox(c, 22)
    c.icon:SetPoint("LEFT", 4, 0)
    c.sign = newMark(c)
    c.sign:SetPoint("LEFT", 7, 0)
    c.head = S.Text(c, 12, S.GOLD_DIM, nil, "bold")
    c.head:SetPoint("LEFT", 24, 0)
    c.head:SetPoint("RIGHT", -6, 0)
    c.head:SetJustifyH("LEFT")
    c.head:SetWordWrap(false)
    c.mark = newMark(c)
    c.mark:SetPoint("TOPRIGHT", -5, -5)
    c.name = S.Text(c, 12)
    c.name:SetPoint("TOPLEFT", 31, -3)
    c.name:SetPoint("TOPRIGHT", -20, -3)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.cost = S.Text(c, 12, S.GOLD_DIM)
    c.cost:SetPoint("BOTTOMRIGHT", -6, 3)
    c.cost:SetJustifyH("RIGHT")
    c.cost:SetWordWrap(false)
    c.note = S.Text(c, 12, S.MUTED)
    c.note:SetPoint("BOTTOMLEFT", 31, 3)
    c.note:SetPoint("RIGHT", c.cost, "LEFT", -6, 0)
    c.note:SetJustifyH("LEFT")
    c.note:SetWordWrap(false)
    if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    c:SetScript("OnEnter", function(self)
        if rawget(self, "section") or (self.view and self.view.key ~= ns.wishPick) then S.Fill(self, S.RAISED_HOVER) end
    end)
    c:SetScript("OnLeave", function(self)
        if rawget(self, "section") or (self.view and self.view.key ~= ns.wishPick) then S.Fill(self, S.CLEAR) end
    end)
    c:SetScript("OnClick", function(self, button)
        local section = rawget(self, "section")
        if section then ns.ShowPage(section) else ns.ClickWish(self.view, button) end
    end)
    rawset(c, "tipClicks", true)
    f.rows[i] = c
    return c
end

-- One line of the strip under the wishes: a currency, what all wishes ask of it, what is short.
local function sideLine(foot, i)
    local l = foot.lines[i]
    if l then return l end
    l = CreateFrame("Frame", nil, foot)
    l:SetHeight(18)
    l:EnableMouse(true)
    l.icon = S.IconBox(l, 16)
    l.icon:SetPoint("LEFT")
    l.need = S.Text(l, 12, S.TEXT, nil, "bold")
    l.need:SetPoint("LEFT", 22, 0)
    l.need:SetWordWrap(false)
    l.have = S.Text(l, 12, S.MUTED)
    l.have:SetPoint("RIGHT")
    l.have:SetJustifyH("RIGHT")
    l.have:SetWordWrap(false)
    textTip(l)
    foot.lines[i] = l
    return l
end

local function buildSide(body)
    local f = S.Card(body)
    f.rows, f.items, f.offset, f.total = {}, {}, 0, 0
    -- open
    local o = CreateFrame("Frame", nil, f)
    o:SetAllPoints()
    f.open = o
    o.star = o:CreateTexture(nil, "ARTWORK")
    o.star:SetTexture(WISH_STAR)
    o.star:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    o.star:SetSize(14, 14)
    o.star:SetPoint("TOPLEFT", 10, -10)
    o.title = S.Text(o, 12, S.GOLD_DIM, nil, "bold")
    o.title:SetPoint("TOPLEFT", 30, -10)
    o.title:SetPoint("RIGHT", -36, 0)
    o.title:SetJustifyH("LEFT")
    o.title:SetWordWrap(false)
    f.fold = S.Button(f, 26, 26)
    f.fold:SetPoint("TOPRIGHT", -5, -5)
    f.fold:SetText("»")
    f.fold.tip = L.WISH_FOLD
    textTip(f.fold)
    f.fold:SetScript("OnClick", function() ns.SetWishOpen(not (ns.db.wishOpen ~= false)) end)
    o.rule = S.Divider(o)
    o.rule:SetHeight(1)
    o.rule:SetPoint("TOPLEFT", 1, -SIDE_TOP)
    o.rule:SetPoint("TOPRIGHT", -1, -SIDE_TOP)
    f.clip = CreateFrame("Frame", nil, o)
    if f.clip.SetClipsChildren then f.clip:SetClipsChildren(true) end
    f.sheet = CreateFrame("Frame", nil, f.clip)
    f.sheet:SetPoint("TOPLEFT")
    f.sheet:SetSize(SIDE_W - 8, 1)
    f.clip:EnableMouseWheel(true)
    f.clip:SetScript("OnMouseWheel", function(_, delta) ns.ScrollWishes(f.offset - delta * D.WHEEL) end)
    f.empty = S.Text(o, 12, S.MUTED)
    f.empty:SetPoint("TOPLEFT", 12, -SIDE_TOP - 12)
    f.empty:SetPoint("RIGHT", -12, 0)
    f.empty:SetJustifyH("LEFT")
    f.empty:SetWordWrap(true)
    -- what all wishes cost
    local foot = CreateFrame("Frame", nil, o)
    foot:SetPoint("BOTTOMLEFT", 6, 6)
    foot:SetPoint("BOTTOMRIGHT", -6, 6)
    foot:EnableMouse(true)
    S.Box(foot, { 1, 0.925, 0.784, 0.05 }, S.LINE, S.R_MD)
    foot.head = S.Text(foot, 12, S.GOLD_DIM, nil, "bold")
    foot.head:SetPoint("TOPLEFT", 8, -7)
    foot.head:SetPoint("RIGHT", -8, 0)
    foot.head:SetJustifyH("LEFT")
    foot.head:SetWordWrap(false)
    foot.head:SetText(S.Upper(L.TOTAL_HEAD))
    foot.lines = {}
    foot.sub = S.Text(foot, 12, S.FAINT)
    foot.sub:SetJustifyH("LEFT")
    foot.sub:SetWordWrap(false)
    foot.buy = S.Button(foot, 100, 28)
    foot.buy:SetPoint("BOTTOMLEFT", 6, 6)
    foot.buy:SetPoint("BOTTOMRIGHT", -6, 6)
    S.SetButtonIcon(foot.buy, ACT_ICON.price)
    S.Primary(foot.buy)
    textTip(foot.buy)
    foot.buy:SetScript("OnClick", function() ns.BuyAllWishes() end)
    textTip(foot)
    f.foot = foot
    -- folded: the strip
    local m = CreateFrame("Button", nil, f)
    m:SetAllPoints()
    f.mini = m
    m.star = m:CreateTexture(nil, "ARTWORK")
    m.star:SetTexture(WISH_STAR)
    m.star:SetVertexColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    m.star:SetSize(14, 14)
    m.star:SetPoint("TOP", 0, -42)
    m.total = S.Text(m, 13, S.TEXT, nil, "bold")
    m.total:SetPoint("TOP", m.star, "BOTTOM", 0, -4)
    m.groups = {}
    for i, g in ipairs(ns.WISH_GROUPS) do
        local it = CreateFrame("Frame", nil, m)
        it:SetSize(SIDE_MINI, 34)
        it:SetPoint("TOP", 0, -84 - (i - 1) * 38)
        it.mark = newMark(it)
        it.mark:SetPoint("TOP", 0, -2)
        it.icon = S.IconBox(it, 14)
        it.icon:SetPoint("TOP", 0, -1)
        it.count = S.Text(it, 12, S.MUTED)
        it.count:SetPoint("TOP", 0, -18)
        it.group = g
        m.groups[i] = it
    end
    m:SetScript("OnClick", function() ns.SetWishOpen(true) end)
    m.tip, m.tip2 = L.TAB_WISHES, L.WISH_UNFOLD
    textTip(m)
    return f
end

-- Where the panel stands: beside the filter row and the page, down to the bottom, or to the
-- panel of the chosen row, which takes the whole width under both.
function placeSide(chosen)
    if not side then return end
    side:ClearAllPoints()
    side:SetPoint("TOPRIGHT", frame.body, "TOPRIGHT", 0, -38)
    side:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", 0, chosen and (D.INSPECT + D.ROW_GAP) or 0)
    side:SetWidth(sideW())
end

-- The wish of a key as a view for the panel under the list, while it is on the list.
function wishView(key)
    if not (key and ns.cdb and ns.cdb.want and ns.cdb.want[key]) then return nil end
    local w = ns.WishOf(key)
    if not w then return nil end
    local v = newView(w.recipe or w.entry, w.state, w.arg)
    v.wish = true
    return v
end

-- The list's room: under the head, over the strip of what it all costs.
local function sideViewH()
    if not side then return 0 end
    local h = tonumber(side:GetHeight()) or 0
    if h <= 1 then h = S.DOCK_H - S.HEADER_H - 2 * S.PAD - 38 end
    return math.max(0, h - SIDE_TOP - 2 - (side.footH or 0) - 12)
end

function ns.ScrollWishes(to)
    local f = side
    if not f then return end
    local view = sideViewH()
    local max = math.max(0, f.total - view)
    f.offset = math.max(0, math.min(max, math.floor((to or 0) + 0.5)))
    f.sheet:ClearAllPoints()
    f.sheet:SetPoint("TOPLEFT", f.clip, "TOPLEFT", 0, f.offset)
    local k = 0
    for _, it in ipairs(f.items) do
        if it.y + it.h > f.offset and it.y < f.offset + view + SIDE_ROW then
            k = k + 1
            local c = sideRow(f, k)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -it.y)
            c:SetSize(SIDE_W - 10, it.h)
            c.view = it.view
            local head = it.head ~= nil
            c.sign:Set(nil)
            c.head:SetShown(head)
            c.icon:SetShown(true)
            c.name:SetShown(not head)
            c.note:SetShown(not head)
            c.cost:SetShown(not head)
            -- a section's head opens its page
            rawset(c, "section", head and it.head or nil)
            if head then
                c.icon:ClearAllPoints()
                c.icon:SetPoint("LEFT", 4, 0)
                c.icon:SetSize(14, 14)
                c.icon:SetAlpha(1)
                c.icon:SetIcon(PAGE_ICON[ns.PAGES[it.head]])
                c.head:SetText(S.Upper(L[SECTION_TEXT[it.head]]) .. "  " .. colour(it.count, S.FAINT))
                c.mark:Set(nil)
                S.Fill(c, S.CLEAR)
                S.SetBorder(c, S.CLEAR)
                rawset(c, "tipOf", nil)
            else
                local v = it.view
                decorate(v)
                c.icon:SetSize(22, 22)
                c.icon:SetIcon(v.icon)
                c.icon:SetAlpha(v.dim and 0.6 or 1)
                c.name:SetText(v.name)
                c.note:SetText(it.note or "")
                c.cost:SetText(it.cost or "")
                c.cost:SetTextColor(unpack(it.costBad and S.BAD or S.GOLD_DIM))
                c.mark:Set(v.mark, v.markColor)
                local on = v.key == ns.wishPick
                S.Fill(c, on and SELECTED or S.CLEAR)
                S.SetBorder(c, on and S.FILL_EDGE or S.CLEAR)
                tipOn(c, v)
            end
            c:Show()
        end
    end
    for i = k + 1, #f.rows do
        f.rows[i]:Hide()
        f.rows[i].view = nil
    end
end

-- The strip under the wishes: one line per currency (money, honor, marks, Reals) with what all
-- the wishes still to get ask and what is short; at a vendor who sells some of them, Buy all here.
local function paintSideFoot(list, total)
    local foot = side.foot
    foot:SetShown(total > 0)
    if total == 0 then
        side.footH = 0
        return
    end
    local rows, unpriced = ns.WishTotals(list)
    local offers = ns.merchant and ns.MerchantOffers() or {}
    local lines, tip = 0, {}
    local w = SIDE_W - 12 - 16
    for i, t in ipairs(rows) do
        if i > 5 then break end
        local l = sideLine(foot, i)
        local icon, name
        if t.cur > 0 then
            local cur = ns.Currency(t.cur)
            icon, name = cur.icon or ns.REAL_ICON, cur.name or L.CURRENCY
        elseif t.cur < 0 then
            icon, name = ns.ItemIcon(-t.cur), ns.ItemName(-t.cur)
        else
            icon, name = MONEY_ICON, L.MONEY
        end
        local function amount(n) return t.cur ~= 0 and number(n) or S.MoneyText(n, true) end
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 18)
        l:SetWidth(w)
        l.icon:SetIcon(icon)
        l.need:SetText(amount(t.need))
        l.have:SetText(t.short > 0 and colour(L.TOTAL_SHORT:format(amount(t.short)), S.BAD)
            or colour(L.TOTAL_ENOUGH, S.GOOD))
        l.tip = name
        l.tip2 = L.TOTAL_HAVE:format(amount(t.have)) .. "\n" .. L.TOTAL_TIP
        tip[#tip + 1] = name .. ": " .. amount(t.need) .. ", " .. L.TOTAL_HAVE:format(amount(t.have))
        l:Show()
        lines = i
    end
    for i = lines + 1, #foot.lines do foot.lines[i]:Hide() end
    local y = 24 + lines * 18
    if lines == 0 then
        local l = sideLine(foot, 1)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 8, -24)
        l:SetWidth(w)
        l.icon:SetIcon(MONEY_ICON)
        l.need:SetText(L.TOTAL_NONE)
        l.have:SetText("")
        l.tip, l.tip2 = nil, nil
        l:Show()
        y = y + 18
    end
    foot.sub:SetShown(unpriced > 0)
    if unpriced > 0 then
        foot.sub:ClearAllPoints()
        foot.sub:SetPoint("TOPLEFT", 8, -y - 2)
        foot.sub:SetPoint("RIGHT", -8, 0)
        foot.sub:SetText(L.TOTAL_UNPRICED:format(unpriced))
        y = y + 18
    end
    foot.buy:SetShown(offers[1] ~= nil)
    if offers[1] then
        local sum = 0
        for _, of in ipairs(offers) do sum = sum + of.price end
        local text = L.BUY_ALL_HERE:format(#offers)
        foot.buy:SetText(text)
        foot.buy.tip = text .. (sum > 0 and ("  " .. S.MoneyText(sum, true)) or "")
        foot.buy.tip2 = L.BUY_ALL_TIP
        y = y + 34
    end
    side.footH = y + 6
    foot:SetHeight(side.footH)
    foot.tip = L.TOTAL_HEAD
    foot.tip2 = table.concat(tip, "\n") .. "\n" .. (offers[1] and L.TOTAL_TIP or L.VENDOR_HINT)
end

-- The panel shows the wishes of the page it stands beside, and only those (the battlegrounds
-- are the PvP page's second part).
local PAGE_SECTION = { "prof", "rep", "real", "world", "pvp", "fair", "pvp" }
function ns.SideSection() return PAGE_SECTION[shownPage and shownPage() or 1] or "prof" end

local function paintSide()
    local f = side
    if not f then return end
    local open = ns.db.wishOpen ~= false
    local list, counts, total, _, all = ns.Wishes(ns.SideSection())
    local elsewhere = (all or total) - total
    f.open:SetShown(open)
    f.mini:SetShown(not open)
    f.fold:SetText(open and "»" or "«")
    f.fold.tip = open and L.WISH_FOLD or L.WISH_UNFOLD
    f.fold:SetShown(true)
    f.list, f.counts, f.count = list, counts, total
    if not open then
        f.mini.total:SetText(tostring(total))
        local y = 0
        for _, it in ipairs(f.mini.groups) do
            local n = counts[it.group] or 0
            it:SetShown(n > 0)
            if n > 0 then
                it:ClearAllPoints()
                it:SetPoint("TOP", 0, -84 - y)
                y = y + 38
                it.mark:Set(WISH_SIGN[it.group])
                it.icon:SetShown(it.group == "hunt")
                if it.group == "hunt" then it.icon:SetIcon(ns.KIND_ICON.drop) end
                it.count:SetText(tostring(n))
            end
        end
        local parts = {}
        for _, g in ipairs(ns.WISH_GROUPS) do
            if (counts[g] or 0) > 0 then parts[#parts + 1] = L["WISH_" .. g:upper()] .. ": " .. counts[g] end
        end
        f.mini.tip2 = (parts[1] and (table.concat(parts, "\n") .. "\n") or "") .. L.WISH_UNFOLD
        return
    end
    f.open.title:SetText(S.Upper(L.TAB_WISHES) .. "  " .. colour(total, S.FAINT))
    paintSideFoot(list, total)
    f.clip:ClearAllPoints()
    f.clip:SetPoint("TOPLEFT", 4, -SIDE_TOP - 4)
    f.clip:SetPoint("BOTTOMRIGHT", -4, (f.footH or 0) + 10)
    -- the rows: a head per group, a wish with what it waits for and its price
    local items, y = {}, 0
    if ns.wishPick and not (ns.cdb.want and ns.cdb.want[ns.wishPick]) then ns.wishPick = nil end
    for _, w in ipairs(list) do
        if w.head then
            items[#items + 1] = { head = w.head, count = w.count, y = y, h = SIDE_HEAD }
            y = y + SIDE_HEAD
        else
            local v = newView(w.recipe or w.entry, w.state, w.arg)
            local cost, cur = ns.WishCost(w)
            v.wishNote = ns.WishNote(w)
            local it = { view = v, note = v.wishNote, y = y, h = SIDE_ROW }
            if cost then
                local short = w.state == "cost"
                it.cost = (cur > 0 and (S.IconTag(ns.Currency(cur).icon or ns.REAL_ICON, 12) .. " " .. number(cost)))
                    or S.MoneyText(cost, true)
                it.costBad = short
            end
            items[#items + 1] = it
            y = y + SIDE_ROW
        end
    end
    local views = {}
    for _, it in ipairs(items) do if it.view then views[#views + 1] = it.view end end
    f.items, f.total, f.views = items, y, views
    f.empty:SetShown(total == 0)
    f.empty:SetText(total > 0 and "" or elsewhere > 0
        and (colour(L.WISH_EMPTY_HERE, S.TEXT) .. "\n\n" .. L.WISH_ELSEWHERE:format(elsewhere))
        or (colour(L.WISH_EMPTY, S.TEXT) .. "\n\n" .. L.WISH_EMPTY_SUB))
    ns.ScrollWishes(f.offset)
end

-- A click on a wish: the left button shows it in the panel under the list (again closes it), with
-- Shift it goes into the chat as a link; the right button takes it off the list.
function ns.ClickWish(v, button)
    if not v then return end
    local x = v.recipe or v.entry
    if button == "RightButton" then
        if ns.wishPick == v.key then ns.wishPick = nil end
        ns.SetWish(x, false)
        return
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        ns.LinkToChat(x)
        return
    end
    ns.wishPick = (ns.wishPick ~= v.key) and v.key or nil
    local P = ns.CurrentPage and ns.CurrentPage()
    if P and ns.wishPick then P.selected = nil end
    ns.Refresh()
end

-- The window ----------------------------------------------------------------------------------------

-- Is the window on the screen (docked in the hub: only while the hub shows).
function ns.Shown()
    return frame ~= nil and frame:IsShown() and frame:IsVisible() and true or false
end

function ns.Refresh()
    if not ns.db then return end
    if not ns.Shown() then return end
    local world, real, pvp, fair = current == WORLD, current == REAL, current == PVP, current == FAIR
    -- the two lists keep the search at least SEARCH_MIN wide beside them: narrower while the
    -- wish panel is open
    local facs = current == REP or (pvp and pvpP.bg ~= nil)     -- a faction with its standing
    local w1 = facs and 300 or (real or pvp or fair) and 220 or 196
    local w2 = facs and 132 or world and 190 or 150
    -- on the rank gear a third list, the ranks, stands between them
    local ranked = pvp and not pvpP.bg
    local rd = pvpP.rankDrop
    if ranked and not rd then
        rd = dropdown(frame.row, 150, L.F_RANK, rankItems)
        rd.menuW = 260
        pvpP.rankDrop = rd
    end
    local w3 = ranked and 150 or 0
    local room = pageW() - (ranked and 18 or 12) - SEARCH_MIN
    if ranked and w1 + w2 + w3 > room then
        -- beside the open wish panel the class keeps its name, the ranks and the state give way
        w1, w3, w2 = 200, 125, 111
    end
    if w1 + w2 + w3 > room then
        local k = room / (w1 + w2 + w3)
        w1, w2, w3 = math.floor(w1 * k), math.floor(w2 * k), math.floor(w3 * k)
    end
    drops[1]:SetWidth(w1)
    drops[2]:SetWidth(w2)
    drops[2]:ClearAllPoints()
    if rd then
        rd:SetShown(ranked)
        rd:SetWidth(math.max(1, w3))
        rd:ClearAllPoints()
        rd:SetPoint("LEFT", drops[1], "RIGHT", 6, 0)
    end
    drops[2]:SetPoint("LEFT", ranked and rd or drops[1], "RIGHT", 6, 0)
    drops[2].tip = world and L.F_QUALITY or L.F_STATE
    if not world then
        -- the Professions page's own filters that are on show as a gold number beside the state
        local n = current == PROF and ns.FiltersOn() or 0
        drops[2]:Set(L["FILTER_" .. ns.db.filter:upper()], FILTER_ICON[ns.db.filter], n > 0 and "+" .. n or nil, S.GOLD)
    end
    drops[2].menuW = current == PROF and 200 or nil
    for j, p in pairs(pages) do p:SetShown(j == shownPage()) end
    if current == PROF then paintProfessions()
    elseif current == REP then paintReputations()
    elseif real then paintReals()
    elseif world then paintWorld()
    elseif fair then paintFair()
    else paintPvp() end
    paintSide()
    ns.Warm()
end

-- line: a profession's skill line, or 0 for every profession.
function ns.PickLine(line)
    profP.line, profP.slot, profP.selected = line, nil, nil
    ns.Refresh()
end
function ns.PickSlot(key)
    profP.slot, profP.selected = key, nil
    ns.Refresh()
end
-- The Professions page's own filters; they stay while the profession or the slot changes.
function ns.PickHigh(on)
    profP.high, profP.selected = on and true or nil, nil
    ns.Refresh()
end
function ns.PickForever(on)
    profP.forever, profP.selected = on and true or nil, nil
    ns.Refresh()
end
-- key: one of ns.SOURCES, or nil for any source.
function ns.PickSource(key)
    profP.source, profP.selected = key, nil
    ns.Refresh()
end
function ns.ClearFilters()
    profP.high, profP.forever, profP.source, profP.selected = nil, nil, nil, nil
    ns.Refresh()
end
-- A battleground's faction opens on the PvP tab, any other on Reputations.
function ns.PickFaction(id)
    if id and ns.PVP_FACTIONS[id] then
        pvpP.bg, bgP.faction, bgP.line, bgP.selected = id, id, nil, nil
        if current ~= PVP and tabs then tabs:Select(PVP) return end
    else
        repP.faction, repP.line, repP.selected = id, nil, nil
        if current ~= REP and tabs then tabs:Select(REP) return end
    end
    ns.Refresh()
end
function ns.PickRepLine(line, P)
    P = P or (current == PVP and bgP) or repP
    P.line, P.selected = line, nil
    ns.Refresh()
end
function ns.PickRealSlot(key)
    realP.slot, realP.selected = key, nil
    ns.Refresh()
end
-- class: "mine" (this character's), 0 (every class) or a class id.
function ns.PickRealClass(class)
    realP.class, realP.selected = class, nil
    ns.Refresh()
end
function ns.PickFairPart(key)
    fairP.part, fairP.selected = key, nil
    ns.Refresh()
end
function ns.PickDropSlot(key)
    worldP.slot, worldP.selected = key, nil
    ns.Refresh()
end
-- on: only the tier 0 pieces, together with the slot chosen.
function ns.PickDropT0(on)
    worldP.t0, worldP.selected = on and true or nil, nil
    ns.Refresh()
end
-- t: an item type (class * 100 + subclass), or nil for every type.
function ns.PickDropType(t)
    worldP.type, worldP.selected = t, nil
    ns.Refresh()
end
-- q: 3 rare, 4 epic, or nil for both.
function ns.PickDropQuality(q)
    worldP.quality, worldP.selected = q, nil
    ns.Refresh()
end
-- The PvP tab: the rank gear of a class ("mine" or a class id), a part of it (a chip: "set<n>",
-- "weapon", "reward" or nil), what one rank opens (nil for every rank).
function ns.PickPvpClass(class)
    pvpP.bg, pvpP.class, pvpP.chip, pvpP.selected = nil, class, nil, nil
    ns.Refresh()
end
function ns.PickPvpChip(key)
    pvpP.chip, pvpP.selected = key, nil
    ns.Refresh()
end
function ns.PickPvpRank(rank)
    pvpP.bg, pvpP.rank, pvpP.selected = nil, rank, nil
    ns.Refresh()
end
-- The part of the PvP tab: "gear" the rank gear, "bg" the battlegrounds (the one shown last,
-- else the first).
function ns.PickPvpSection(key)
    if key == "bg" then
        if not pvpP.bg then
            local first = ns.PvpFactions()[1]
            local id = bgP.faction or (first and first.id)
            if id then ns.PickFaction(id) end
            return
        end
    else
        pvpP.bg, pvpP.selected = nil, nil
    end
    ns.Refresh()
end
function ns.SetFind(text)
    find = strtrim(text or "")
    ns.Refresh()
end

-- The page the window shows: the tab's, or on the PvP tab a battleground's ladder.
function shownPage()
    if current == PVP and pvpP.bg then return BG end
    return current
end
local PAGE_STATE = { profP, repP, realP, worldP, pvpP, fairP, bgP }
-- The state of the page shown (for the tests and the previews too).
function ns.CurrentPage() return PAGE_STATE[shownPage()] end

-- The pages and the filter row take the width the wish list leaves.
local function layout()
    local right = -(sideW() + SIDE_GAP)
    frame.row:SetPoint("RIGHT", right, 0)
    for _, p in pairs(pages) do p:SetPoint("BOTTOMRIGHT", right, 0) end
    for _, P in ipairs(PAGE_STATE) do P.memo, P.lastSig = nil, nil end
    placeSide(insp and insp:IsShown())
end

-- Opens (true) or folds (false) the wish list.
function ns.SetWishOpen(on)
    ns.db.wishOpen = on and true or false
    if not frame then return end
    layout()
    ns.Refresh()
end

-- A page's frames are made the first time the page shows: the window opens with one page built.
function page(i)
    if pages[i] then return pages[i] end
    local P = PAGE_STATE[i]
    pages[i] = listPage(frame.body, P)
    pages[i]:SetPoint("BOTTOMRIGHT", -(sideW() + SIDE_GAP), 0)
    if P == realP then realP.strip = buildRealStrip(realP.card) end
    if P == fairP then fairP.strip = buildFairStrip(fairP.card) end
    if P == pvpP then pvpP.strip = buildPvpStrip(pvpP.card) end
    if P == pvpP or P == bgP then P.nav = buildPvpNav(P.card) end
    return pages[i]
end

local function build()
    frame = S.Window("GulliTreasuryFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body = frame.body
    tabs = S.PageTabs(body, { L.TAB_PROFESSIONS, L.TAB_REPUTATIONS, L.TAB_REALS, L.TAB_WORLD, L.TAB_PVP, L.TAB_FAIR }, nil, function(i)
        current = i
        closeMenu()
        page(i)
        if i == PVP then page(BG) end
        ns.Refresh()
    end, nil, PAGE_ICON)
    tabs.frame:ClearAllPoints()
    tabs.frame:SetPoint("TOPLEFT", 0, 0)
    local row = CreateFrame("Frame", nil, body)
    row:SetPoint("TOPLEFT", 0, -38)
    row:SetPoint("RIGHT", -(sideW() + SIDE_GAP), 0)
    row:SetHeight(28)
    frame.row = row
    -- what (a profession, a faction, a class or an item type; on PvP a class or a battleground)
    -- with the skill or the standing at its right, then the state (for world drops: the quality)
    drops[1] = dropdown(row, 196, nil, function()
        return (current == REP and factionItems()) or (current == REAL and classItems())
            or (current == WORLD and typeItems()) or (current == PVP and pvpItems())
            or (current == FAIR and siteItems()) or professionItems()
    end)
    drops[2] = dropdown(row, 150, L.F_STATE, function()
        return current == WORLD and qualityItems() or filterItems()
    end)
    drops[1]:SetPoint("LEFT")
    drops[2]:SetPoint("LEFT", drops[1], "RIGHT", 6, 0)
    drops[1]:HookScript("OnEnter", function(self)
        self.tip = (current == REP and L.F_FACTION) or (current == REAL and L.F_CLASS)
            or (current == WORLD and L.F_TYPE) or (current == PVP and (pvpP.bg and L.F_FACTION or L.F_CLASS))
            or (current == FAIR and L.FAIR_SITE) or L.F_PROF
        self.tip2 = current == FAIR and L.FAIR_SITE_TIP or nil
    end)
    -- the count stands on the row of the page tabs, over the wish panel, so the search keeps its room
    countText = S.Text(body, 12, S.MUTED)
    countText:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -10)
    countText:SetWidth(SIDE_W + SIDE_GAP)
    countText:SetJustifyH("RIGHT")
    countText:SetWordWrap(false)
    search = S.Edit(row, 160, 28)
    search:SetPoint("LEFT", drops[2], "RIGHT", 6, 0)
    search:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.SEARCH)
    search:HookScript("OnTextChanged", function(self) ns.SetFind(self:GetText()) end)
    side = buildSide(body)
    placeSide(false)
    page(1)
    frame:HookScript("OnShow", function() ns.Refresh() end)
    frame:HookScript("OnHide", closeMenu)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- Opens the window on a page: a key of ns.PAGES (prof, rep, real, world, pvp) or its number;
-- "wish" (or "want") opens the wish list at the right instead.
function ns.ShowPage(i)
    local f = ns.Window()
    if not f:IsShown() then ns.Toggle() end
    if i == "wish" or i == "want" then
        if ns.db.wishOpen == false then ns.SetWishOpen(true) else ns.Refresh() end
        return
    end
    i = ns.PAGES[i] or i
    tabs:Select(i)
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- For the tests and the previews: the window, the page's state (its list, chips, legend, blocks
-- and views), the tabs, the drop-down buttons, the search box, the chosen row's panel and the
-- wish list at the right.
function ns.Parts()
    return frame, ns.CurrentPage(), tabs, drops, search, insp, side
end
