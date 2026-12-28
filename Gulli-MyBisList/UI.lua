-- The window: the gear page (every slot at the left, the chosen slot's whole list as a table at the
-- right, with where an item comes from on a click and the slot's enchant under it), the sets page
-- (the sets of a class, and the chosen one piece by piece) and the settings with the player's
-- lists. It only shows what Core.lua worked out.

local addonName, ns = ...
local L = ns.L
local S = ns.Skin
local D = ns.Data

local frame, tabs, statBar
local pages, builders = {}, {}
local gear = {}         -- the gear page's parts
local sets = {}         -- the sets page's parts
local conf = {}         -- the settings page's parts
local SETS, SETTINGS = 2, 3
ns.setClass = nil       -- the class whose sets are shown; nil is the character's
ns.setId = nil          -- the set shown
ns.setTier = nil        -- the group of ns.SET_GROUPS the sets page shows; nil is every one
local current = 1       -- the page tab shown
ns.view = nil           -- the list shown (a ref); nil shows the main list
ns.slot = "head"        -- the slot whose list the card shows
ns.pick = nil           -- the item of that slot whose "where to get" strip is open
ns.piece = nil          -- the set piece whose strip is open

local LEFT_W, SLOT_H, ROW_H, STRIP_H, ENCH_H = 284, 24, 26, 50, 42
local SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
                "finger1", "finger2", "trinket1", "trinket2", "main", "off", "ranged" }
local PD = "Interface\\PaperDoll\\UI-PaperDoll-Slot-"
local SLOT_ART = {
    head = "Head", neck = "Neck", shoulder = "Shoulder", back = "Chest", chest = "Chest", wrist = "Wrists",
    hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger1 = "Finger", finger2 = "Finger",
    trinket1 = "Trinket", trinket2 = "Trinket", main = "MainHand", off = "SecondaryHand", ranged = "Ranged",
}
local STAR_ON, STAR_OFF = "Interface\\Icons\\INV_Misc_Gem_Topaz_02", "Interface\\Icons\\INV_Misc_Gem_Topaz_01"
local OWN_ICON = "Interface\\Icons\\INV_Misc_Note_05"
local DEL = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local TARGET = "Interface\\Icons\\Ability_Hunter_SniperShot"
local JOURNAL_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local LINK_ICON = "Interface\\Icons\\INV_Misc_Note_01"
local TRACK_ICON = "Interface\\Icons\\Ability_Hunter_MarkedForDeath"
local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local SEP_H = 16        -- the line over what is worn when it is not on the list
-- where an item is, as a short word and a mark of its own shape (never by colour alone)
local AT_WORD = { worn = "ST_WORN", bag = "ST_BAG", miss = "ST_MISS" }

function ns.ClassIcon(class)
    return "Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()
end

local function colour(text, c) return S.Hex(c) .. text .. "|r" end
-- A whole change with its sign, rounded away from nothing (-40 stays -40).
local function signed(v) return ("%+d"):format(v < 0 and -math.floor(-v + 0.5) or math.floor(v + 0.5)) end

-- The state of a slot as a short line and its colour (never by colour alone: a word goes with it).
-- Where the list's first item is: its colour and the word for the tooltip.
ns.AT_COLOR = { worn = S.GOOD, bag = S.WARN, alt = S.WARN, miss = S.BAD }

-- The slot's tooltip lines of where the first item is; with "alt", which item of the list the
-- player has instead and where.
function ns.AtLines(r)
    local at = r and r.topAt
    if not at then return {} end
    if at ~= "alt" then return { { L["AT_" .. at:upper()], ns.AT_COLOR[at] } } end
    local name = S.QualityHex(ns.ItemQuality(r.alt)) .. ns.ItemName(r.alt) .. "|r"
    return { { L.AT_MISS, S.BAD }, { L.AT_ALT:format(r.altRank, name), S.WARN },
             { L["AT_" .. r.altAt:upper()], S.MUTED } }
end
function ns.TopText(r)
    if r.state == "covered" then return L.ST_COVERED, S.FAINT end
    if not r.top then return L.ST_NONE, S.FAINT end
    return S.QualityHex(ns.ItemQuality(r.top)) .. ns.ItemName(r.top) .. "|r", ns.AT_COLOR[r.topAt]
end

local function itemTip(self)
    local id = self.itemId
    if not (GameTooltip and id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

-- A tooltip of the window: the item (its Gulli block without the enchant), the lines of `extra`
-- ({ text, colour }), then the enchant of the shown list as its own block at the very end.
local function itemTipWith(self, extra, e, worn)
    if not GameTooltip then return end
    ns.tipNoEnch = e ~= nil
    if self.itemId then
        itemTip(self)
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.slot and L["SLOT_" .. self.slot] or "")
    end
    ns.tipNoEnch = nil
    for _, line in ipairs(extra or {}) do
        local c = line[2]
        GameTooltip:AddLine(line[1], c[1], c[2], c[3])
    end
    if e and S.TipDraw then S.TipDraw(GameTooltip, ns.EnchantTipLines(e, worn)) end
    GameTooltip:Show()
end

-- The list shown --------------------------------------------------------------------------------------

function ns.ViewRef() return ns.view or ns.MainRef() end
function ns.Shown() return ns.Resolve(ns.ViewRef()) or ns.Resolve("auto") end

-- Shows a list by its ref (an own list, or a site ref).
function ns.ViewRefSet(ref)
    if not ns.Resolve(ref) then return end
    ns.view = ref
    ns.Refresh()
end

-- Shows a site list of a spec at a stage.
function ns.ViewList(spec, stage)
    if not ns.SpecInfo(spec) then return end
    stage = stage or (ns.Shown() or {}).stage or ns.AutoStage()
    if not (D.lists[spec] and D.lists[spec][stage]) then stage = "PRE" end
    ns.view = ns.Ref(spec, stage)
    ns.Refresh()
end

-- The site ref of what is shown (the main list may be "auto").
function ns.ShownRef() return ns.RefOf(ns.Shown()) end

-- A small tooltip of one or two lines for a button.
local function tipOf(b, title, text)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local t = title
        if type(t) == "function" then t = t(self) end
        if type(t) ~= "string" or t == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(t)
        local more = text
        if type(more) == "function" then more = more(self) end
        if type(more) == "string" and more ~= "" then GameTooltip:AddLine(more, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", hideTip)
end

-- A button of an icon alone.
local function iconButton(parent, size, icon, inner)
    local b = S.Button(parent, size, size)
    S.SetButtonIcon(b, icon, inner or (size - 10))
    b.btnIcon:ClearAllPoints()
    b.btnIcon:SetPoint("CENTER")
    return b
end

-- A button with a game icon before its text, as wide as both need.
local function textButton(parent, text, icon, height)
    local b = S.FitButton(parent, text, height or 26, 60)
    if icon then
        S.SetButtonIcon(b, icon, 14)
        b:SetWidth(b:GetWidth() + 20)
    end
    return b
end

local function linkItem(id)
    if not (IsModifiedClick and IsModifiedClick("CHATLINK") and id) then return false end
    local info = C_Item and C_Item.GetItemInfo
    local _, link
    if info then _, link = info(id) elseif GetItemInfo then _, link = GetItemInfo(id) end
    if link then ns.Game.InsertLink(link) end
    return true
end

-- Wowhead and Dungeon Journal ------------------------------------------------------------------------

function ns.WowheadURL(kind, id)
    if not kind or not tonumber(id) then return nil end
    return "https://www.wowhead.com/forever/" .. kind .. "=" .. tonumber(id)
end

-- The game cannot open a link: a small box shows it, selected, to copy.
local linkBox
function ns.ShowLink(url, title)
    if not (url and frame) then return nil end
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
        f.title:SetJustifyH("LEFT")
        f.title:SetWordWrap(false)
        f.edit = S.Edit(f, 412, 28)
        f.edit:SetPoint("TOPLEFT", 14, -34)
        f.edit:SetJustifyH("LEFT")
        f.hint = S.Text(f, 12, S.MUTED)
        f.hint:SetPoint("BOTTOMLEFT", 14, 12)
        f.hint:SetPoint("RIGHT", -14, 0)
        f.hint:SetJustifyH("LEFT")
        f.hint:SetWordWrap(false)
        f.hint:SetText(L.LINK_HINT)
        local function close() f:Hide() end
        f.close = S.Close(f, close)
        f.close:SetPoint("TOPRIGHT", -4, -4)
        local function whole(self) if self.HighlightText then self:HighlightText() end end
        f.edit:SetScript("OnEscapePressed", close)
        f.edit:SetScript("OnEnterPressed", close)
        -- the link stays as it is, and stays selected, whatever the player types
        f.edit:HookScript("OnTextChanged", function(self, user)
            if user and f.url then self:SetText(f.url); whole(self) end
        end)
        f.edit:HookScript("OnMouseUp", whole)
    end
    f.url = url
    f.title:SetText(title and (L.WOWHEAD .. ": " .. title) or L.WOWHEAD)
    f.edit:SetText(url)
    f:Show()
    if f.Raise then f:Raise() end
    if f.edit.SetFocus then f.edit:SetFocus() end
    if f.edit.HighlightText then f.edit:HighlightText() end
    return f
end

-- The Dungeon Journal key of the dungeon an item drops in, while that module can open it.
function ns.JournalKey(id)
    local key = ns.DungeonOf(id)
    local dj = GulliDungeonJournal
    if not (key and type(dj) == "table" and type(dj.Open) == "function" and type(dj.Name) == "function") then return nil end
    local ok, name = pcall(dj.Name, key)
    if ok and name then return key end
end
function ns.OpenJournal(id)
    local key = ns.JournalKey(id)
    if not key then return false end
    local ok, done = pcall(GulliDungeonJournal.Open, key)
    return ok and done ~= false
end

-- What the strip under a list says about an item: { id, name, text, kind, need, price, journal }.
function ns.Where(id, line)
    if not id then return nil end
    local text, kind = ns.SourceText(id)
    if line and line ~= "" then text = line end
    if text == "" and ns.PieceSource then text = ns.PieceSource(id) end
    local have = ns.Worn(id) or ns.Carried(id)
    return { id = id, name = S.QualityHex(ns.ItemQuality(id)) .. ns.ItemName(id) .. "|r",
             text = text ~= "" and text or L.WHERE_UNKNOWN, kind = kind or "unknown",
             need = ns.NeedsLevel(id), price = not have and ns.OnAuction(id) or nil, journal = ns.JournalKey(id) }
end

-- The "where to get" strip: the item, its source in full, and the ways out (Journal, Wowhead).
local function buildStrip(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetHeight(STRIP_H)
    S.Box(s, S.INPUT, S.CARD_EDGE, S.R_MD)
    s.icon = S.IconBox(s, 26)
    s.icon:SetPoint("LEFT", 8, 0)
    s.wow = textButton(s, L.WOWHEAD, LINK_ICON)
    s.wow:SetPoint("RIGHT", -8, 0)
    s.wow:SetScript("OnClick", function()
        if s.info then ns.ShowLink(ns.WowheadURL("item", s.info.id), ns.ItemName(s.info.id)) end
    end)
    s.journal = textButton(s, L.JOURNAL, JOURNAL_ICON)
    s.journal:SetPoint("RIGHT", s.wow, "LEFT", -6, 0)
    s.journal:SetScript("OnClick", function() if s.info then ns.OpenJournal(s.info.id) end end)
    s.head = S.Text(s, 12, S.GOLD_DIM, nil, "bold")
    s.head:SetPoint("TOPLEFT", s.icon, "TOPRIGHT", 8, 2)
    s.head:SetJustifyH("LEFT")
    s.head:SetWordWrap(false)
    s.text = S.Text(s, 12)
    s.text:SetPoint("BOTTOMLEFT", s.icon, "BOTTOMRIGHT", 8, -2)
    s.text:SetJustifyH("LEFT")
    s.text:SetWordWrap(false)
    s.hit = CreateFrame("Button", nil, s)
    s.hit:SetPoint("TOPLEFT")
    s.hit:SetPoint("BOTTOMLEFT")
    s.hit:SetScript("OnEnter", function(self)
        local info = s.info
        if not (GameTooltip and info) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(info.name)
        GameTooltip:AddLine(info.text, 1, 1, 1, true)
        for _, line in ipairs(info.more or {}) do GameTooltip:AddLine(line, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
    end)
    s.hit:SetScript("OnLeave", hideTip)
    function s:Set(info)
        self.info = info
        self:SetShown(info ~= nil)
        if not info then return end
        self.icon:SetIcon(ns.SRC_ICON[info.kind] or ns.SRC_ICON.unknown or ns.ItemIcon(info.id))
        self.journal:SetShown(info.journal ~= nil)
        local last = info.journal and self.journal or self.wow
        local head = S.Upper(L.WHERE)
        if info.need then head = head .. "  " .. colour(L.TAG_LEVEL:format(info.need), S.WARN) end
        if info.price then head = head .. "  " .. L.AH_PRICE:format(S.MoneyText(info.price, true)) end
        self.head:SetText(head)
        self.text:SetText(info.text)
        self.head:SetPoint("RIGHT", last, "LEFT", -8, 0)
        self.text:SetPoint("RIGHT", last, "LEFT", -8, 0)
        self.hit:SetPoint("RIGHT", last, "LEFT", -4, 0)
    end
    s:Hide()
    return s
end

-- The slot rows (the left column) -----------------------------------------------------------------

ns.ENCH_COLOR = { on = S.GOOD, none = S.BAD, empty = S.MUTED }

-- The place of what is worn in a slot, as the left column shows it: "#2", or a dash for an item
-- that is not on the list.
function ns.PlaceText(r)
    if r.state == "covered" or not r.worn then return "", S.FAINT end
    if r.rank then return "#" .. r.rank, r.rank == 1 and S.GOOD or S.WARN end
    return "-", S.BAD
end

local function slotRow(parent, slot)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(SLOT_H)
    S.Box(b, S.CLEAR, S.CLEAR, S.R_MD)
    b.slot = slot
    b.label = S.Text(b, 12, S.MUTED)
    b.label:SetPoint("LEFT", 4, 0)
    b.label:SetWidth(80)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.label:SetText(L["SLOT_" .. slot])
    -- the book: the slot's name in the display font, and a red pennant beside the chosen slot
    ns.BookFont(b.label, 12, false, 12)
    ns.BookOrnament(function(on)
        local c = on and S.GOLD_DIM or S.MUTED
        b.label:SetTextColor(c[1], c[2], c[3], 1)
    end)
    b.pennant = b:CreateTexture(nil, "OVERLAY")
    b.pennant:SetTexture(ns.BOOK_ART .. "Pennant")
    b.pennant:SetSize(12, 16)
    b.pennant:SetPoint("RIGHT", b, "LEFT", 1, 0)
    b.pennant:SetVertexColor(0.74, 0.18, 0.16, 1)
    b.pennant:Hide()
    b.icon = S.IconBox(b, 18)
    b.icon:SetPoint("LEFT", 86, 0)
    -- an upgrade for this slot is on sale at the auction house: a coin on the icon's corner
    b.ah = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.ah:SetSize(10, 10)
    b.ah:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 3, -3)
    b.ah:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    b.ah:Hide()
    b.place = S.Text(b, 12, S.MUTED, nil, "bold")
    b.place:SetPoint("RIGHT", -6, 0)
    b.place:SetWidth(24)
    b.place:SetJustifyH("RIGHT")
    b.place:SetWordWrap(false)
    -- whether the worn item has an enchant: a red cross or a green tick (the words are in the tooltip)
    b.noEnch = b:CreateTexture(nil, "OVERLAY")
    b.noEnch:SetSize(12, 12)
    b.noEnch:SetPoint("RIGHT", -32, 0)
    b.noEnch:SetTexture(ns.ENCH_MARK.none)
    b.noEnch:Hide()
    b.okEnch = b:CreateTexture(nil, "OVERLAY")
    b.okEnch:SetSize(12, 12)
    b.okEnch:SetPoint("RIGHT", -32, 0)
    b.okEnch:SetTexture(ns.ENCH_MARK.on)
    b.okEnch:Hide()
    b.name = S.Text(b, 12)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.name:SetPoint("RIGHT", -48, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        if ns.slot ~= self.slot then ns.pick = nil end
        ns.slot = self.slot
        ns.Refresh()
    end)
    b:SetScript("OnEnter", function(self)
        local extra = self.itemId and ns.AtLines(self.row) or {}
        if self.enchant and self.enchant.state then
            extra[#extra + 1] = { L["ENCH_" .. self.enchant.state:upper()], ns.ENCH_COLOR[self.enchant.state] }
        end
        if self.auction then
            extra[#extra + 1] = { L.AH_SLOT, S.GOLD_DIM }
            for _, w in ipairs(self.auction) do
                local name = S.QualityHex(ns.ItemQuality(w.item)) .. ns.ItemName(w.item) .. "|r"
                extra[#extra + 1] = { "#" .. w.rank .. " " .. name .. "  " .. S.MoneyText(w.price, true), S.TEXT }
            end
        end
        itemTipWith(self, extra, self.enchant, true)
        if not self.selected then S.Fill(self, S.HOVER) end
    end)
    b:SetScript("OnLeave", function(self)
        hideTip()
        S.Fill(self, self.selected and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
    end)
    return b
end

local function paintSlot(b, r, list, auction)
    b.row = r
    local covered = r.state == "covered"
    b.auction = not covered and auction or nil
    b.ah:SetShown(b.auction ~= nil)
    local e = not covered and ns.Enchant(list, r.slot) or nil
    b.enchant = e
    b.noEnch:SetShown(e ~= nil and e.state == "none")
    b.okEnch:SetShown(e ~= nil and e.state == "on")
    local top = not covered and r.top or nil
    b.itemId = top
    b.icon:SetIcon(top and ns.ItemIcon(top) or (PD .. SLOT_ART[r.slot]))
    local text, c = ns.TopText(r)
    b.name:SetText(text)
    if top then b.name:SetTextColor(1, 1, 1, 1) else b.name:SetTextColor(c[1], c[2], c[3], 1) end
    b.icon:SetGlow(top and c or nil)
    b.icon:SetAlpha(r.counted and 1 or 0.45)
    local place, pc = ns.PlaceText(r)
    b.place:SetText(place)
    b.place:SetTextColor(pc[1], pc[2], pc[3], 1)
    b.selected = ns.slot == r.slot
    b.pennant:SetShown(b.selected and ns.IsBook())
    S.Fill(b, b.selected and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
end

-- The table of the chosen slot ------------------------------------------------------------------------

local COL_SRC, COL_AH = 140, 62
-- without prices the level tag alone stands in the last column, and the source takes its room
local COL_SRC_WIDE, COL_LEVEL = 158, 78   -- a level tag in its longest language

local function makeRow(r)
    r.body = CreateFrame("Frame", nil, r)
    r.body:SetPoint("BOTTOMLEFT")
    r.body:SetPoint("BOTTOMRIGHT")
    r.body:SetHeight(ROW_H)
    S.Box(r.body, S.CLEAR, S.CLEAR, S.R_MD)
    r.sep = S.Text(r, 12, S.MUTED, nil, "bold")
    r.sep:SetPoint("TOPLEFT", 4, -2)
    r.sep:SetPoint("TOPRIGHT", -4, -2)
    r.sep:SetJustifyH("LEFT")
    r.sep:SetWordWrap(false)
    r.sep:SetText(S.Upper(L.WORN_NOW))
    r.sepLine = S.Divider(r)
    r.sepLine:SetPoint("TOPLEFT", 0, 0)
    r.sepLine:SetPoint("TOPRIGHT", 0, 0)
    r.sepLine:SetHeight(1)
    r.rank = S.Text(r, 12, S.MUTED, nil, "bold")
    r.rank:SetPoint("LEFT", r.body, "LEFT", 2, 0)
    r.rank:SetWidth(18)
    r.rank:SetJustifyH("CENTER")
    -- the book: the list's first item wears a gold medal under its number
    r.medal = r:CreateTexture(nil, "BORDER")
    r.medal:SetTexture(ns.BOOK_ART .. "Medal")
    r.medal:SetSize(20, 20)
    r.medal:SetPoint("CENTER", r.rank, "CENTER", 0, 0)
    r.medal:Hide()
    r.icon = S.IconBox(r, 20)
    r.icon:SetPoint("LEFT", r.body, "LEFT", 24, 0)
    -- "My target" on every row but the first; an own list's rows can be removed
    r.tools = CreateFrame("Frame", nil, r)
    r.tools:SetPoint("RIGHT", r.body, "RIGHT", -2, 0)
    r.tools:SetSize(1, 22)
    r.aim = iconButton(r.tools, 22, TARGET, 14)
    r.aim:SetPoint("LEFT", 0, 0)
    r.aim:SetScript("OnClick", function()
        local it = r.item
        if it then ns.SetTarget(ns.ShownRef(), it.slot, it.id) end
    end)
    tipOf(r.aim, L.TARGET, L.TARGET_TIP)
    r.del = iconButton(r.tools, 22, DEL, 14)
    r.del:SetScript("OnClick", function()
        local it = r.item
        if it then ns.OwnRemove(it.ref, it.slot, it.id) end
    end)
    tipOf(r.del, L.REMOVE)
    -- where it is: a tick worn, a bag carried, nothing while it is not found (the word in the tooltip)
    r.mark = r:CreateTexture(nil, "OVERLAY")
    r.mark:SetSize(14, 14)
    r.mark:SetPoint("RIGHT", r.tools, "LEFT", -4, 0)
    r.ah = S.Text(r, 12, S.MUTED)
    r.ah:SetPoint("RIGHT", r.tools, "LEFT", -24, 0)
    r.ah:SetJustifyH("RIGHT")
    r.ah:SetWordWrap(false)
    r.src = S.Text(r, 12, S.MUTED)
    r.src:SetPoint("RIGHT", r.ah, "LEFT", -8, 0)
    r.src:SetWidth(COL_SRC)
    r.src:SetJustifyH("LEFT")
    r.src:SetWordWrap(false)
    r.name = S.Text(r, 12)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.src, "LEFT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints(r.body)
    r.hit:SetFrameLevel((tonumber(r:GetFrameLevel()) or 1))
    r.tools:SetFrameLevel((tonumber(r:GetFrameLevel()) or 1) + 2)
    r.hit:SetScript("OnEnter", function(self)
        if not r.chosen then S.Fill(r.body, S.HOVER) end
        local c = self.at and ns.AT_COLOR[self.at]
        local list = ns.Shown()
        local e = list and self.slot and ns.Enchant(list, self.slot) or nil
        local extra = c and { { L["AT_" .. self.at:upper()], c } } or {}
        if self.price then extra[#extra + 1] = { L.AH_PRICE:format(S.MoneyText(self.price)), S.TEXT } end
        extra[#extra + 1] = { L.ROW_HINT, S.FAINT }
        itemTipWith(self, extra, e, self.at == "worn")
    end)
    r.hit:SetScript("OnLeave", function()
        S.Fill(r.body, r.chosen and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        hideTip()
    end)
    r.hit:SetScript("OnClick", function(self)
        -- Shift-click links the item in chat, like the game's own lists
        if linkItem(self.itemId) then return end
        ns.pick = ns.pick ~= self.itemId and self.itemId or nil
        ns.Refresh()
    end)
end

local function fillRow(r, it)
    r.item = it
    r.hit.itemId = it.id
    local own = it.ref ~= nil
    local onList = it.rank ~= nil
    r.sep:SetShown(it.sep == true)
    r.sepLine:SetShown(it.sep == true)
    local edit = own and onList
    local aim = it.rank ~= 1
    r.aim:SetShown(aim)
    r.del:SetShown(edit)
    r.del:ClearAllPoints()
    r.del:SetPoint("LEFT", aim and 24 or 0, 0)
    -- the tools keep their room on every row, so the columns stand under their heads
    r.tools:SetWidth(it.tools or 24)
    r.rank:SetText(onList and tostring(it.rank) or "")
    local medal = it.rank == 1 and ns.IsBook()
    r.medal:SetShown(medal)
    r.rank:SetTextColor(unpack(medal and ns.BOOK_INK or (it.rank == 1 and S.GOLD or S.MUTED)))
    r.icon:SetIcon(ns.ItemIcon(it.id))
    r.icon:SetGlow(S.QUALITY[ns.ItemQuality(it.id)])
    r.name:SetText(S.QualityHex(ns.ItemQuality(it.id)) .. ns.ItemName(it.id) .. "|r")
    r.src:SetText(ns.SourcePlace(it.id))
    r.at = it.worn and "worn" or (it.have and "bag") or "miss"
    r.mark:SetShown(r.at ~= "miss")
    if r.at == "worn" then r.mark:SetTexture(TICK) elseif r.at == "bag" then r.mark:SetTexture(BAG_ICON) end
    r.hit.at = r.at
    r.hit.slot = it.slot
    -- on sale at the auction house: its price; else the level it needs while too high
    local price = not it.worn and not it.have and ns.OnAuction(it.id) or nil
    r.hit.price = price
    local need = ns.NeedsLevel(it.id)
    r.ah:SetWidth(it.ahw or COL_AH)
    r.src:SetWidth(it.srcw or COL_SRC)
    r.ah:SetText(price and S.MoneyText(price, true) or (need and colour(L.TAG_LEVEL:format(need), S.WARN)) or "")
    r.chosen = ns.pick == it.id
    S.Fill(r.body, r.chosen and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
end

local function buildCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    S.Box(c, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(c, S.R_LG)
    ns.BookPage(c, S.SURFACE, S.CARD_EDGE)
    c.body = CreateFrame("Frame", nil, c)
    c.body:SetPoint("TOPLEFT", 10, -10)
    c.body:SetPoint("BOTTOMRIGHT", -10, 10)
    local b = c.body
    c.add = textButton(b, L.ADD_ITEM, "Interface\\Icons\\INV_Misc_Spyglass_03")
    c.add:SetPoint("TOPRIGHT", 0, 0)
    c.add:SetScript("OnClick", function(self) ns.OpenAdd(self) end)
    c.title = S.Text(b, 16, S.GOLD, nil, "title")
    c.title:SetPoint("TOPLEFT", 2, -4)
    c.title:SetJustifyH("LEFT")
    c.title:SetWordWrap(false)
    ns.BookFont(c.title, 20, true, 16, "title")
    c.sub = S.Text(b, 12, S.MUTED)
    c.sub:SetPoint("BOTTOMLEFT", c.title, "BOTTOMRIGHT", 8, 1)
    c.sub:SetPoint("RIGHT", c.add, "LEFT", -8, 0)
    c.sub:SetJustifyH("LEFT")
    c.sub:SetWordWrap(false)
    -- the column heads, over the columns of the rows
    c.heads = {}
    local function head(key, text)
        local t = S.Text(b, 12, S.GOLD_DIM, nil, "bold")
        t:SetText(S.Upper(text))
        t:SetWordWrap(false)
        c.heads[key] = t
        return t
    end
    head("rank", "#"):SetPoint("TOPLEFT", 6, -34)
    head("item", L.COL_ITEM):SetPoint("TOPLEFT", 50, -34)
    head("src", L.COL_SOURCE)
    head("ah", L.COL_AH)
    c.heads.src:SetJustifyH("LEFT")
    c.heads.ah:SetJustifyH("RIGHT")
    -- the book: the heads stand dark on a strip of parchment
    c.band = ns.HeadBand(b)
    ns.BookOrnament(function(on)
        local col = on and ns.BOOK_INK or S.GOLD_DIM
        for _, t in pairs(c.heads) do
            if on then ns.DisplayFont(t, 12) else S.SetFont(t, 12, nil, "bold") end
            t:SetTextColor(col[1], col[2], col[3], 1)
        end
    end)
    c.list = S.List(b, ROW_H, makeRow, fillRow)
    c.list.heightOf = function(it) return it.sep and ROW_H + SEP_H or ROW_H end
    c.empty = S.Text(b, 12, S.MUTED)
    c.empty:SetPoint("TOPLEFT", 4, -60)
    c.empty:SetPoint("RIGHT", 0, 0)
    c.empty:SetJustifyH("LEFT")
    c.news = S.Banner(b, "Interface\\Icons\\INV_Misc_Note_01")
    c.news:SetPoint("TOPLEFT", 0, -30)
    c.news:SetPoint("TOPRIGHT", 0, -30)
    c.news.onClose = function() ns.AckNews(ns.ShownRef()) end
    c.strip = buildStrip(b)
    -- the slot's enchant, under the list: its icon and name, whether the worn item has one, and
    -- the way to pick another
    local e = CreateFrame("Button", nil, b)
    e:SetHeight(ENCH_H)
    e:SetPoint("BOTTOMLEFT", 0, 0)
    e:SetPoint("BOTTOMRIGHT", 0, 0)
    e.line = S.Divider(e)
    e.line:SetPoint("TOPLEFT", 0, 0)
    e.line:SetPoint("TOPRIGHT", 0, 0)
    e.line:SetHeight(1)
    e.kind = S.IconBox(e, 16)
    e.kind:SetPoint("LEFT", 4, -2)
    e.icon = S.IconBox(e, 28)
    e.icon:SetPoint("LEFT", 26, -2)
    -- the book: a flourish in place of the line, and the enchant's icon in a brass plaque
    e.flourish = ns.Flourish(e)
    e.flourish:SetPoint("LEFT", e, "TOPLEFT", 60, 3)
    e.flourish:SetPoint("RIGHT", e, "TOPRIGHT", -60, 3)
    e.plaque = e:CreateTexture(nil, "BORDER")
    e.plaque:SetTexture(ns.BOOK_ART .. "Plaque")
    e.plaque:SetSize(42, 42)
    e.plaque:SetPoint("CENTER", e.icon, "CENTER", 0, 0)
    ns.BookOrnament(function(on)
        e.flourish:SetShown(on)
        e.plaque:SetShown(on)
        e.line:SetShown(not on)
    end)
    e.change = textButton(e, L.ENCH_CHANGE, nil, 26)
    e.change:SetPoint("RIGHT", 0, -2)
    e.change:SetScript("OnClick", function(self) ns.OpenEnchant(self) end)
    e.src = S.Text(e, 12, S.MUTED)
    e.src:SetPoint("TOPRIGHT", e.change, "TOPLEFT", -8, 0)
    e.src:SetJustifyH("RIGHT")
    e.src:SetWordWrap(false)
    e.name = S.Text(e, 13)
    e.name:SetPoint("TOPLEFT", e.icon, "TOPRIGHT", 8, 1)
    e.name:SetPoint("RIGHT", e.src, "LEFT", -6, 0)
    e.name:SetJustifyH("LEFT")
    e.name:SetWordWrap(false)
    e.mark = e:CreateTexture(nil, "OVERLAY")
    e.mark:SetSize(12, 12)
    e.mark:SetPoint("BOTTOMLEFT", e.icon, "BOTTOMRIGHT", 8, -1)
    e.state = S.Text(e, 12, S.MUTED)
    e.state:SetPoint("BOTTOMLEFT", e.icon, "BOTTOMRIGHT", 24, -2)
    e.state:SetPoint("RIGHT", e.change, "LEFT", -8, 0)
    e.state:SetJustifyH("LEFT")
    e.state:SetWordWrap(false)
    e:SetScript("OnEnter", function(self)
        local it = self.enchant
        if not (GameTooltip and it) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(it.id) else GameTooltip:SetText(it.name) end
        GameTooltip:Show()
    end)
    e:SetScript("OnLeave", hideTip)
    c.ench = e
    return c
end

-- The rows of a slot's list for the card: { rank, id, worn, have }, and for an own list its ref,
-- slot and last (the tools of the row). What is worn and not on the list comes last, under a
-- line, without a rank (sep), so it can be made the target too.
function ns.CardItems(list, r)
    local out = {}
    local ref = list.own and ns.RefOf(list) or nil
    for i, id in ipairs(r.ids) do
        out[#out + 1] = { rank = i, id = id, worn = r.worn == id or ns.Worn(id), have = ns.Carried(id),
                          ref = ref, slot = r.slot, last = i == #r.ids }
    end
    if r.worn and not r.rank and r.state ~= "covered" then
        out[#out + 1] = { id = r.worn, worn = true, sep = true, ref = ref, slot = r.slot }
    end
    return out
end

-- The spec picker ------------------------------------------------------------------------------------

local picker
local function pickRow(r)
    S.NavRow(r)
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 8, 4)
    r.head:SetPoint("RIGHT", -8, 0)
    r.head:SetJustifyH("LEFT")
    r.icon = S.IconBox(r, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = S.Text(r, 13)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnClick", function(self)
        local it = self:GetParent().item
        if not it then return end
        picker:Hide()
        if it.ref then ns.ViewRefSet(it.ref)
        elseif it.stage then ns.ViewList(it.spec, it.stage) else ns.ViewList(it.spec) end
    end)
end
local function pickFill(r, it)
    r.item = not it.head and it or nil
    r.head:SetShown(it.head ~= nil)
    r.icon:SetShown(not it.head)
    r.name:SetShown(not it.head)
    r.hit:SetShown(not it.head)
    r.line:SetShown(not it.head)
    if it.head then r.head:SetText(S.Upper(it.head)); r:SetSelected(false); return end
    local s = ns.SpecInfo(it.spec)
    local shown = ns.Shown()
    if it.ref then
        r.icon:SetIcon(OWN_ICON)
        r.name:SetText(it.name .. "  " .. colour(ns.StageName(it.stage), S.FAINT))
        r:SetSelected(shown ~= nil and ns.RefOf(shown) == it.ref)
        return
    end
    r.icon:SetIcon(ns.SpecIcon(it.spec))
    local text = ns.SpecName(it.spec) .. "  " .. colour(ns.ClassName(s[2]), S.FAINT)
    if it.stage then text = text .. colour(S.DOT .. ns.StageName(it.stage), S.FAINT) end
    r.name:SetText(text)
    r:SetSelected(shown ~= nil and not shown.own and shown.spec == it.spec and (not it.stage or shown.stage == it.stage) or false)
end

-- Own lists first, then favourites, then this class's specs, then every other class.
function ns.PickItems()
    local out = {}
    local own = ns.OwnLists()
    if #own > 0 then
        out[#out + 1] = { head = L.PICK_OWN }
        for _, o in ipairs(own) do out[#out + 1] = o end
    end
    local favs = ns.Favs()
    if #favs > 0 then
        out[#out + 1] = { head = L.PICK_FAV }
        for _, f in ipairs(favs) do out[#out + 1] = { spec = f.spec, stage = f.stage } end
    end
    local _, mine = UnitClass("player")
    local order = { mine }
    for _, c in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        if c ~= mine then order[#order + 1] = c end
    end
    for _, class in ipairs(order) do
        local specs = ns.Specs(class)
        if #specs > 0 then
            out[#out + 1] = { head = ns.ClassName(class) }
            for _, s in ipairs(specs) do out[#out + 1] = { spec = s[1] } end
        end
    end
    return out
end

-- A menu over the window. The hub is a toplevel window in FULLSCREEN_DIALOG whose level climbs with
-- every raise, and a page docked in it follows, so a menu that is a child of the window, or sits at
-- a fixed level of that strata, ends up under the page's cards. A menu is a frame of UIParent in
-- TOOLTIP, the one strata over every window: no level of the hub can reach it. It takes the
-- window's scale each time it shows, and the window's OnHide and the page tabs close it.
ns.MENU_STRATA, ns.MENU_LEVEL = "TOOLTIP", 10
local function newMenu(w, h)
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetSize(w, h)
    -- The game ignores SetFrameStrata and SetFrameLevel while they are fixed: unfix, set, fix again.
    local function raise(self)
        if self.SetFixedFrameStrata then self:SetFixedFrameStrata(false) end
        if self.SetFixedFrameLevel then self:SetFixedFrameLevel(false) end
        self:SetFrameStrata(ns.MENU_STRATA)
        self:SetFrameLevel(ns.MENU_LEVEL)
        if self.SetFixedFrameStrata then self:SetFixedFrameStrata(true) end
        if self.SetFixedFrameLevel then self:SetFixedFrameLevel(true) end
        local mine = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale())
        local base = UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())
        if mine and base and mine > 0 and base > 0 then self:SetScale(mine / base) end
    end
    raise(p)
    p:HookScript("OnShow", raise)
    p:EnableMouse(true)
    S.Box(p, S.SOLID, S.EDGE, S.R_LG)
    ns.menus = ns.menus or {}
    ns.menus[#ns.menus + 1] = p
    return p
end
-- The game's tooltip lives in the same strata: over a menu's rows it goes above the menu.
local function tipOverMenu()
    if GameTooltip and GameTooltip.SetFrameLevel and GameTooltip.IsShown and GameTooltip:IsShown() then
        GameTooltip:SetFrameLevel(ns.MENU_LEVEL + 100)
    end
end

local function buildPicker(anchor)
    local p = newMenu(300, 380)
    p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    p.list = S.List(p, 30, pickRow, pickFill)
    p.list:SetPoint("TOPLEFT", 6, -6)
    p.list:SetPoint("BOTTOMRIGHT", -6, 6)
    p:Hide()
    return p
end

-- The search to add an item to a slot of an own list -------------------------------------------------

local adder
local function addRow(r)
    S.NavRow(r)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 6, 0)
    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
    r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.lvl = S.Text(r, 12, S.FAINT)
    r.lvl:SetPoint("BOTTOMRIGHT", -8, 3)
    r.src = S.Text(r, 12, S.MUTED)
    r.src:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
    r.src:SetPoint("RIGHT", r.lvl, "LEFT", -6, 0)
    r.src:SetJustifyH("LEFT")
    r.src:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnEnter", function(self) itemTip(self); tipOverMenu() end)
    r.hit:SetScript("OnLeave", hideTip)
    r.hit:SetScript("OnClick", function(self)
        if self.itemId and not self.onList then ns.AddTo(ns.ShownRef(), ns.slot, self.itemId) end
        adder:Hide()
    end)
end
local function addFill(r, id)
    r.hit.itemId = id
    local at = ns.addOnList and ns.addOnList[id]
    r.hit.onList = at
    r.icon:SetIcon(ns.ItemIcon(id))
    r.icon:SetGlow(S.QUALITY[ns.ItemQuality(id)])
    r.name:SetText(S.QualityHex(ns.ItemQuality(id)) .. ns.ItemName(id) .. "|r")
    local it = D.item[id]
    r.lvl:SetText(it and it[3] and L.ILVL:format(it[3]) or "")
    r.src:SetText(at and (S.Hex(S.GOOD) .. L.ADD_ON_LIST:format(at) .. "|r") or ns.SourceText(id))
end

function ns.AddItems(query)
    local list = ns.Shown()
    if not list then return {} end
    local ids, onList = ns.Candidates(ns.RefOf(list), ns.slot, query)
    ns.addOnList = onList or {}
    local out = {}
    for i = 1, math.min(#ids, 60) do out[i] = ids[i] end
    return out
end

local function buildAdder()
    local p = newMenu(420, 400)
    p.title = S.Text(p, 13, S.GOLD, nil, "bold")
    p.title:SetPoint("TOPLEFT", 12, -12)
    p.title:SetPoint("RIGHT", -40, 0)
    p.title:SetJustifyH("LEFT")
    p.title:SetWordWrap(false)
    p.close = S.Close(p, function() p:Hide() end)
    p.close:SetPoint("TOPRIGHT", -6, -6)
    p.search = S.Edit(p, 396, 28)
    p.search:SetJustifyH("LEFT")
    p.search:SetPoint("TOPLEFT", 12, -36)
    S.Placeholder(p.search, L.SEARCH)
    p.list = S.List(p, 40, addRow, addFill)
    p.list:SetPoint("TOPLEFT", 6, -72)
    p.list:SetPoint("BOTTOMRIGHT", -6, 46)
    p.empty = S.Text(p, 12, S.MUTED)
    p.empty:SetPoint("TOPLEFT", 12, -80)
    p.empty:SetPoint("RIGHT", -12, 0)
    p.empty:SetJustifyH("LEFT")
    p.empty:SetText(L.ADD_NONE)
    p.hint = S.Text(p, 12, S.FAINT)
    p.hint:SetPoint("BOTTOMLEFT", 12, 10)
    p.hint:SetPoint("RIGHT", -12, 0)
    p.hint:SetJustifyH("LEFT")
    p.hint:SetText(L.ADD_HINT)
    p.search:SetScript("OnTextChanged", function(self)
        local items = ns.AddItems(self:GetText() or "")
        p.list:SetData(items)
        p.empty:SetShown(#items == 0)
    end)
    p:Hide()
    return p
end

-- A Shift-click on an item while the search box has the focus puts the item's id there.
function ns.OnLink(link)
    if not (adder and adder:IsShown() and adder.search:HasFocus()) then return end
    local id = ns.ParseId(link)
    if id then adder.search:SetText(tostring(id)) end
end
ns.Game.OnLink(function(link) ns.OnLink(link) end)

function ns.OpenAdd(anchor)
    adder = adder or buildAdder()
    adder:ClearAllPoints()
    adder:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
    adder.title:SetText(L.ADD_TITLE:format(L["SLOT_" .. ns.slot]))
    adder.search:SetText("")
    local items = ns.AddItems("")
    adder.list:SetData(items)
    adder.empty:SetShown(#items == 0)
    adder:Show()
end

-- The enchant picker ---------------------------------------------------------------------------------

local enchMenu
local function enchRowMake(r)
    S.NavRow(r)
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 8, 4)
    r.head:SetPoint("RIGHT", -8, 0)
    r.head:SetJustifyH("LEFT")
    r.head:SetWordWrap(false)
    r.icon = S.IconBox(r, 22)
    r.icon:SetPoint("LEFT", 6, 0)
    r.tick = r:CreateTexture(nil, "OVERLAY")
    r.tick:SetSize(14, 14)
    r.tick:SetPoint("RIGHT", -8, 0)
    r.tick:SetTexture(TICK)
    r.who = S.Text(r, 12, S.FAINT)
    r.who:SetPoint("RIGHT", -28, 0)
    r.who:SetWidth(120)
    r.who:SetJustifyH("RIGHT")
    r.who:SetWordWrap(false)
    r.name = S.Text(r, 13)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", r.who, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnClick", function(self)
        local it = self:GetParent().item
        if not it then return end
        enchMenu:Hide()
        ns.PickEnchant(it)
    end)
    r.hit:SetScript("OnEnter", function(self)
        local it = self:GetParent().item
        if not (GameTooltip and it and it.id) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(it.id) else GameTooltip:SetText(it.name) end
        if it.who and it.who ~= "" then GameTooltip:AddLine(it.who, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        GameTooltip:Show()
        tipOverMenu()
    end)
    r.hit:SetScript("OnLeave", hideTip)
end
local function enchRowFill(r, it)
    local head = it.head ~= nil
    r.item = not head and it or nil
    r.head:SetShown(head)
    for _, k in ipairs({ "icon", "name", "who", "hit" }) do r[k]:SetShown(not head) end
    if r.line then r.line:SetShown(not head) end
    r.tick:SetShown(not head and it.picked == true)
    if head then
        local list = ns.Shown()
        local class = list and ns.SpecInfo(list.spec)[2]
        local text = it.head == "REC" and L.ENCH_PICK_REC or (it.head == "ALL" and L.ENCH_PICK_ALL)
            or L.ENCH_PICK_CLASS:format(class and ns.ClassName(class) or "")
        r.head:SetText(S.Upper(text))
        r:SetSelected(false)
        return
    end
    if it.none then
        r.icon:SetIcon(ns.ENCH_MARK.none)
        r.name:SetText(colour(L.ENCH_PICK_NONE, S.MUTED))
        r.who:SetText("")
    else
        r.icon:SetIcon(it.icon)
        r.name:SetText(it.name)
        r.who:SetText(it.who or "")
    end
    -- who else takes it stands at the right, as wide as its words; the name has the rest
    local who = r.who:GetText() or ""
    r.who:SetWidth(who == "" and 1 or math.min(120, math.ceil(tonumber(r.who:GetStringWidth()) or 0) + 2))
    r:SetSelected(it.picked == true)
end

-- The player's pick in the enchant menu, for the slot shown. What is picked already stays; on a
-- site list the pick goes into its own copy.
function ns.PickEnchant(it)
    if not it or it.head or it.picked then return nil end
    if it.none then return ns.SetEnchant(ns.ShownRef(), ns.slot, false) end
    return ns.SetEnchant(ns.ShownRef(), ns.slot, it.id)
end

local function fillEnchMenu(p)
    local items = ns.EnchantChoices(ns.Shown(), ns.slot, p.search:GetText() or "")
    p.list:SetData(items)
end

function ns.OpenEnchant(anchor)
    if not enchMenu then
        local p = newMenu(420, 380)
        enchMenu = p
        p.title = S.Text(p, 13, S.GOLD, nil, "bold")
        p.title:SetPoint("TOPLEFT", 12, -12)
        p.title:SetPoint("RIGHT", -40, 0)
        p.title:SetJustifyH("LEFT")
        p.title:SetWordWrap(false)
        p.close = S.Close(p, function() p:Hide() end)
        p.close:SetPoint("TOPRIGHT", -6, -6)
        p.search = S.Edit(p, 396, 28)
        p.search:SetJustifyH("LEFT")
        p.search:SetPoint("TOPLEFT", 12, -36)
        S.Placeholder(p.search, L.SEARCH)
        p.list = S.List(p, 30, enchRowMake, enchRowFill)
        p.list.heightOf = function(it) return it.head and 26 or 30 end
        p.list:SetPoint("TOPLEFT", 6, -72)
        p.list:SetPoint("BOTTOMRIGHT", -6, 6)
        p.search:SetScript("OnTextChanged", function() fillEnchMenu(p) end)
        p:Hide()
    end
    local p = enchMenu
    if p:IsShown() then p:Hide(); return p end
    p:ClearAllPoints()
    p:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6)
    p.title:SetText(L.ENCH_PICK_TITLE:format(L["SLOT_" .. ns.slot]))
    p.forSlot, p.forRef = ns.slot, ns.ShownRef()
    p.search:SetText("")
    p:Show()
    fillEnchMenu(p)
    return p
end
function ns.EnchantMenu() return enchMenu end

-- The gear page ----------------------------------------------------------------------------------------

local STAGE_TABS = { "L20", "L30", "L40", "L50", "PRE", "T1" }

-- Whether the list shown is the one the tooltips and notices follow.
function ns.ShownIsMain()
    if ns.view == nil then return true end
    local main = ns.Main()
    return main ~= nil and ns.ShownRef() == ns.RefOf(main)
end

local function gearPage(body)
    local p = CreateFrame("Frame", nil, body)
    -- the control row: which list, its stage and version, and what to do with it
    local chip = S.Button(p, 176, 30)
    S.SetButtonIcon(chip, ns.ROLE_ICON.dps)
    chip:SetPoint("TOPLEFT", 0, 0)
    chip:SetScript("OnClick", function(self)
        picker = picker or buildPicker(self)
        if picker:IsShown() then picker:Hide(); return end
        picker:Show()
        picker.list:SetData(ns.PickItems())
    end)
    gear.chip = chip
    local labels = {}
    for i, s in ipairs(STAGE_TABS) do labels[i] = L["STAGE_TAB_" .. s] end
    gear.stages = S.Tabs(p, labels, nil, function(i)
        local list = ns.Shown()
        if list then ns.ViewList(list.spec, STAGE_TABS[i]) end
    end, 30)
    gear.stages.frame:ClearAllPoints()
    gear.stages.frame:SetPoint("LEFT", chip, "RIGHT", 8, 0)
    -- an own list has no stages: its name stands there, to rename it
    gear.name = S.Edit(p, 230, 30)
    gear.name:SetJustifyH("LEFT")
    gear.name:SetPoint("LEFT", chip, "RIGHT", 8, 0)
    gear.name:SetScript("OnEnterPressed", function(self)
        local list = ns.Shown()
        if list and list.own then ns.RenameOwn(ns.RefOf(list), self:GetText()) end
        self:ClearFocus()
    end)
    gear.name:SetScript("OnEditFocusLost", function(self)
        S.SetBorder(self, S.EDGE)
        local list = ns.Shown()
        if list and list.own then self:SetText(ns.ListName(list)) end
    end)
    gear.real = S.SwitchLabel(p, L.REALISTIC, function()
        local list = ns.Shown()
        return list ~= nil and list.stage == "REAL"
    end, function(v)
        local list = ns.Shown()
        if not list then return end
        if list.own then ns.SetOwnReal(ns.RefOf(list), v) else ns.ViewList(list.spec, v and "REAL" or "PRE") end
    end, 130)
    gear.real.label:SetWidth(math.ceil(tonumber(gear.real.label:GetStringWidth()) or 0) + 10)
    -- on a level list the switch stays in its place, off and dim, so the row never moves
    if gear.real.SetMotionScriptsWhileDisabled then gear.real:SetMotionScriptsWhileDisabled(true) end
    tipOf(gear.real, function(self) return rawget(self, "gulliOff") and L.REALISTIC or nil end, L.REAL_ONLY)
    -- the stage of an own list of one version, in words
    gear.stage = S.Text(p, 12, S.MUTED)
    gear.stage:SetJustifyH("LEFT")
    gear.stage:SetWordWrap(false)
    gear.stage:SetPoint("LEFT", gear.name, "RIGHT", 10, 0)

    gear.track = textButton(p, L.TRACK_SHORT, TRACK_ICON, 30)
    gear.track:SetPoint("TOPRIGHT", 0, 0)
    gear.track:SetScript("OnClick", function()
        local ref = ns.ShownRef()
        if ref then ns.SetMain(ref); ns.view = nil; ns.Refresh() end
    end)
    tipOf(gear.track, function() return ns.ShownIsMain() and L.TRACKED or L.TRACK end, L.TRACK_TIP)
    gear.copy = textButton(p, L.COPY, OWN_ICON, 30)
    gear.copyIcon = iconButton(p, 30, OWN_ICON, 18)
    local function copy()
        local ref = ns.CopyList(ns.ShownRef())
        if ref then ns.ViewRefSet(ref) end
    end
    gear.copy:SetScript("OnClick", copy)
    gear.copyIcon:SetScript("OnClick", copy)
    tipOf(gear.copy, L.COPY, L.COPY_TIP)
    tipOf(gear.copyIcon, L.COPY, L.COPY_TIP)
    gear.site = textButton(p, L.SITE_LIST, "Interface\\Icons\\INV_Misc_Book_11", 30)
    gear.site:SetScript("OnClick", function()
        local list = ns.Shown()
        local own = list and list.own and ns.db.own[list.own]
        if not (own and own.from) then return end
        local spec = ns.ParseRef(own.from)
        if spec and list.stage == "REAL" and D.lists[spec].REAL then ns.ViewRefSet(ns.Ref(spec, "REAL"))
        else ns.ViewRefSet(own.from) end
    end)
    gear.star = iconButton(p, 30, STAR_OFF, 18)
    gear.star:SetScript("OnClick", function()
        local ref = ns.ShownRef()
        if ref then ns.SetFav(ref, not ns.IsFav(ref)) end
    end)
    tipOf(gear.star, function() return ns.IsFav(ns.ShownRef()) and L.FAV_OFF or L.FAV_ON end)

    local area = CreateFrame("Frame", nil, p)
    area:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    area:SetPoint("BOTTOMRIGHT")
    -- the left column: how far the list is, then every slot as a row
    local left = CreateFrame("Frame", nil, area)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(LEFT_W)
    S.Box(left, S.SURFACE, S.CARD_EDGE, S.R_LG)
    ns.BookPage(left, S.SURFACE, S.CARD_EDGE)
    gear.left = left
    -- the book: the two cards are two pages, with the spine's shade between them
    local spine = area:CreateTexture(nil, "BACKGROUND")
    spine:SetColorTexture(0, 0, 0, 0.55)
    spine:SetWidth(1)
    spine:SetPoint("TOPLEFT", LEFT_W + math.floor(S.GAP / 2), 0)
    spine:SetPoint("BOTTOMLEFT", LEFT_W + math.floor(S.GAP / 2), 0)
    local lip = area:CreateTexture(nil, "BACKGROUND")
    lip:SetColorTexture(1, 0.86, 0.62, 0.08)
    lip:SetWidth(1)
    lip:SetPoint("TOPLEFT", spine, "TOPRIGHT")
    lip:SetPoint("BOTTOMLEFT", spine, "BOTTOMRIGHT")
    ns.BookOnly(spine); ns.BookOnly(lip)
    gear.count = S.Text(left, 16, S.TEXT, nil, "bold")
    gear.count:SetPoint("TOPLEFT", 10, -8)
    ns.BookFont(gear.count, 24, true, 16, "bold")
    ns.BookOrnament(function(on)
        local c = on and S.GOLD or S.TEXT
        gear.count:SetTextColor(c[1], c[2], c[3], 1)
        gear.count:ClearAllPoints()
        gear.count:SetPoint("TOPLEFT", 10, on and -2 or -8)
    end)
    gear.countLabel = S.Text(left, 12, S.MUTED)
    gear.countLabel:SetPoint("BOTTOMLEFT", gear.count, "BOTTOMRIGHT", 6, 1)
    gear.countLabel:SetJustifyH("LEFT")
    gear.countLabel:SetWordWrap(false)
    ns.BookFont(gear.countLabel, 12, false, 12)
    -- how many of the worn items that take an enchant have one
    local ec = CreateFrame("Button", nil, left)
    ec:SetSize(70, 18)
    ec:SetPoint("TOPRIGHT", -8, -8)
    ec.count = S.Text(ec, 12, S.TEXT, nil, "bold")
    ec.count:SetPoint("RIGHT", 0, 0)
    ns.BookFont(ec.count, 16, true, 12, "bold")
    ec.icon = ec:CreateTexture(nil, "OVERLAY")
    ec.icon:SetSize(14, 14)
    ec.icon:SetTexture("Interface\\Icons\\Trade_Engraving")
    ec.icon:SetPoint("RIGHT", ec.count, "LEFT", -4, 0)
    ec:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.count:GetText() .. " " .. L.ENCH_DONE)
        if self.missing and #self.missing > 0 then
            local names = {}
            for _, slot in ipairs(self.missing) do names[#names + 1] = L["SLOT_" .. slot] end
            GameTooltip:AddLine(L.ENCH_LEFT .. " " .. table.concat(names, ", "), S.BAD[1], S.BAD[2], S.BAD[3], true)
        end
        GameTooltip:Show()
    end)
    ec:SetScript("OnLeave", hideTip)
    gear.enchCount = ec
    gear.countLabel:SetPoint("RIGHT", ec, "LEFT", -6, 0)
    gear.bar = S.Progress(left, 6)
    gear.bar:SetPoint("TOPLEFT", 10, -32)
    gear.bar:SetPoint("TOPRIGHT", -10, -32)
    gear.slots = {}
    for i, slot in ipairs(SLOTS) do
        local b = slotRow(left, slot)
        b:SetPoint("TOPLEFT", 4, -(44 + (i - 1) * SLOT_H))
        b:SetPoint("RIGHT", -4, 0)
        gear.slots[slot] = b
    end
    local card = buildCard(area)
    card:SetPoint("TOPLEFT", LEFT_W + S.GAP, 0)
    card:SetPoint("BOTTOMRIGHT", 0, 0)
    gear.card = card
    return p
end

-- The stats beside the page tabs ------------------------------------------------------------------
-- Hit, crit, attack power or spell damage, healing: now, and what the shown list's first items
-- change. Only on the Gear page.

local STAT_FULL = {
    melee = { hit = "STAT_HIT", crit = "STAT_CRIT", ap = "STAT_AP" },
    ranged = { hit = "STAT_RHIT", crit = "STAT_RCRIT", ap = "STAT_RAP" },
    spell = { hit = "STAT_SHIT", crit = "STAT_SCRIT" },
    heal = { crit = "STAT_SCRIT" },
}
local PERCENT = { hit = true, crit = true, exp = true }
local STAT_MAX_ITEMS = 8

function ns.StatFull(kind, key)
    return L[(STAT_FULL[kind] or {})[key] or ("STAT_" .. key:upper())]
end
function ns.StatNumber(key, v)
    if v == nil then return "?" end
    if PERCENT[key] then return ("%.1f%%"):format(v) end
    return ("%d"):format(math.floor(v + 0.5))
end
-- A change with its sign, in the colour of good or bad news; a change of nothing is a faint 0.
function ns.StatGain(key, v)
    local small = PERCENT[key] and 0.05 or 0.5
    if not v or math.abs(v) < small then return colour("0", S.FAINT) end
    local text = PERCENT[key] and ("%+.1f"):format(v) or signed(v)
    return colour(text, v > 0 and S.GOOD or S.BAD)
end
-- An arrow head in a line of text, tinted (the game's fonts lack the arrow signs).
local ART = "Interface\\AddOns\\" .. tostring(addonName) .. "\\Art\\"
function ns.StatArrow(up, c)
    local function b(v) return math.floor(v * 255 + 0.5) end
    return "|T" .. ART .. (up and "Up" or "Down") .. ":12:12:0:0:32:32:0:32:0:32:"
        .. b(c[1]) .. ":" .. b(c[2]) .. ":" .. b(c[3]) .. "|t"
end
-- What a stat will be with the list on (owner's request of 2026-12-03): the value after, green
-- with an arrow up when it grows, red with an arrow down when it falls, the change in brackets.
-- Nothing changes: the value alone. The value now is in the tooltip.
function ns.StatResult(key, now, gain, compact)
    local small = PERCENT[key] and 0.05 or 0.5
    local with = now and (now + (gain or 0)) or nil
    if not gain or math.abs(gain) < small then return colour(ns.StatNumber(key, with), S.TEXT) end
    local up = gain > 0
    local c = up and S.GOOD or S.BAD
    local change = PERCENT[key] and ("%+.1f"):format(gain) or signed(gain)
    if compact then return colour(ns.StatNumber(key, with), c) .. " " .. ns.StatArrow(up, c) end
    return colour(ns.StatNumber(key, with), c) .. " " .. ns.StatArrow(up, c) .. " " .. colour("(" .. change .. ")", c)
end
-- One cell's text: short label, then what the stat will be with the list.
function ns.StatCell(st, compact)
    return colour(L["STATS_" .. st.key:upper()], S.MUTED) .. " " .. ns.StatResult(st.key, st.now, st.gain, compact)
end

-- The tooltip of one stat: now, with the list, the hit cap, the items behind the change.
function ns.StatTipLines(sum, st, list)
    local out = {}
    local with = st.now and (st.now + st.gain) or nil
    out[#out + 1] = { L.STATS_NOW, ns.StatNumber(st.key, st.now) }
    out[#out + 1] = { L.STATS_WITH, ns.StatResult(st.key, st.now, st.gain) }
    if st.key == "exp" then out[#out + 1] = { L.STATS_EXP_HOW } end
    if st.cap then
        local pct = PERCENT[st.key]
        local cap = pct and ("%d%%"):format(st.cap) or tostring(st.cap)
        local base = with or st.now
        local state = ""
        if base then
            local left = pct and ("%.1f%%"):format(st.cap - base) or tostring(math.ceil(st.cap - base - 0.5))
            state = base >= st.cap - (pct and 0.05 or 0.5) and colour(L.STATS_CAP_DONE, S.GOOD)
                or colour(L.STATS_CAP_LEFT:format(left), S.WARN)
        end
        out[#out + 1] = { (pct and L.STATS_CAP or L.STATS_DEF_CAP):format(cap), state }
        if st.talent then
            local pct = ("%d%%"):format(st.talent)
            if st.talentSchool then
                out[#out + 1] = { L.STATS_TALENT_SCHOOL:format(pct, L["SCHOOL_" .. st.talentSchool]) }
            else
                out[#out + 1] = { L.STATS_TALENT:format(pct, ("%d%%"):format(st.cap - st.talent)) }
            end
        end
        if st.dual then out[#out + 1] = { L.STATS_DUAL:format(("%d%%"):format(st.dual)) } end
    end
    local items = sum.items[st.key] or {}
    if #items > 0 then
        out[#out + 1] = { head = L.STATS_CHANGES }
        for i, it in ipairs(items) do
            if i > STAT_MAX_ITEMS then
                out[#out + 1] = { L.STATS_MORE:format(#items - STAT_MAX_ITEMS), "" }
                break
            end
            local name
            if it.set then
                name = colour(L.STATS_SET:format(ns.SetNameOf(it.set), it.was, it.pieces), S.TEXT)
            elseif it.ench then
                name = colour(L.STATS_ENCH, S.TEXT)
            else
                name = S.QualityHex(ns.ItemQuality(it.id)) .. ns.ItemName(it.id) .. "|r"
            end
            out[#out + 1] = { name, ns.StatGain(st.key, it.gain), id = it.id }
        end
    elseif not sum.wait then
        out[#out + 1] = { L.STATS_SAME }
    end
    if sum.wait then out[#out + 1] = { L.STATS_WAIT } end
    out[#out + 1] = { foot = L.STATS_BUFFS }
    if list then out[#out + 1] = { foot = L.STATS_LIST:format(ns.ListName(list)) } end
    return out
end

local function statTip(self)
    if not (self.st and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(ns.StatFull(self.sum.kind, self.st.key), S.GOLD[1], S.GOLD[2], S.GOLD[3])
    local foot
    for _, l in ipairs(ns.StatTipLines(self.sum, self.st, self.list)) do
        if l.head then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(S.Upper(l.head), S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3])
        elseif l.foot then
            if not foot then GameTooltip:AddLine(" ") end
            foot = true
            GameTooltip:AddLine(l.foot, S.FAINT[1], S.FAINT[2], S.FAINT[3], true)
        elseif l[2] then
            GameTooltip:AddDoubleLine(l[1], l[2], S.MUTED[1], S.MUTED[2], S.MUTED[3], 1, 1, 1)
        else
            GameTooltip:AddLine(l[1], S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        end
    end
    GameTooltip:Show()
end

local function buildStats(body)
    local bar = CreateFrame("Frame", nil, body)
    -- beside the page tabs, its text level with theirs and clear of the hairline under them
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -1)
    bar:SetSize(10, 28)
    bar.cells, bar.dots = {}, {}
    for i = 1, 5 do
        local c = CreateFrame("Button", nil, bar)
        c:SetHeight(28)
        c.text = S.Text(c, 12, S.TEXT)
        c.text:SetPoint("LEFT")
        c.text:SetWordWrap(false)
        c:SetScript("OnEnter", statTip)
        c:SetScript("OnLeave", hideTip)
        ns.ClothTag(c) -- the book: a stat is a cloth tag in the header
        bar.cells[i] = c
        local d = S.Text(bar, 12, S.FAINT)
        d:SetJustifyH("CENTER")
        d:SetText(S.DOT_MARK)
        bar.dots[i] = d
    end
    return bar
end

-- room: how wide the bar may be (the page row less the tabs).
local function paintStats(bar, list, room)
    local sum = list and ns.StatSummary(list)
    if not sum then bar:Hide(); return end
    bar:Show()
    -- in the book each stat is a tag with room round its text, and no dots between them
    local book = ns.IsBook()
    local widths, total, gap, pad = {}, 0, book and 8 or 16, book and 20 or 0
    -- a tank shows five stats: when the changes in brackets leave no room for all of them, the
    -- cells drop the brackets (the change stays in the tooltip) before a stat gives way
    local function measure(compact)
        local sumw = 0
        for i, c in ipairs(bar.cells) do
            local st = sum.stats[i]
            c.st, c.sum, c.list = st, sum, list
            if st then
                c.text:SetText(ns.StatCell(st, compact))
                widths[i] = math.ceil(c.text:GetStringWidth() or 0) + pad
                sumw = sumw + widths[i] + (i > 1 and gap or 0)
            end
        end
        return sumw
    end
    bar.compact = false
    if room and measure(false) > room then
        bar.compact = true
        if measure(true) > room then
            -- still too wide: the cells move closer together
            gap, pad = book and 4 or 8, book and 10 or 0
            measure(true)
        end
    end
    -- the last stats give way when the row is too narrow
    local n = 0
    for i = 1, #sum.stats do
        local w = total + (i > 1 and gap or 0) + widths[i]
        if room and w > room then break end
        total, n = w, i
    end
    local x = 0
    for i, c in ipairs(bar.cells) do
        local show = i <= n
        c:SetShown(show)
        bar.dots[i]:SetShown(show and i > 1 and not book)
        c:SetHeight(book and 24 or 28)
        c.text:ClearAllPoints()
        c.text:SetPoint("LEFT", pad / 2, 0)
        if show then
            if i > 1 then
                bar.dots[i]:ClearAllPoints()
                bar.dots[i]:SetPoint("LEFT", bar, "LEFT", x, 0)
                bar.dots[i]:SetWidth(gap)
                x = x + gap
            end
            c:ClearAllPoints()
            c:SetPoint("LEFT", bar, "LEFT", x, 0)
            c:SetWidth(widths[i])
            x = x + widths[i]
        end
    end
    bar:SetWidth(math.max(1, x))
    bar.shown = n
end
ns.PaintStats = paintStats

-- A button's text and the width it then needs (its icon counted).
local function setButton(b, text)
    b:SetText(text)
    b:SetWidth(math.max(60, math.floor((tonumber(b.text:GetStringWidth()) or 0) + 0.5) + 28 + (b.btnIcon and 20 or 0)))
end

local function paintControls(list)
    local own = list.own ~= nil
    gear.chip:SetText(ns.SpecName(list.spec))
    if gear.chip.btnIcon then gear.chip.btnIcon:SetTexture(own and OWN_ICON or ns.SpecIcon(list.spec)) end
    gear.stages.frame:SetShown(not own)
    gear.name:SetShown(own)
    if own and not gear.name:HasFocus() then gear.name:SetText(ns.ListName(list)) end
    local stage = list.stage == "REAL" and "PRE" or list.stage
    for i, s in ipairs(STAGE_TABS) do
        if s == stage then gear.stages:Select(i, true) end
        gear.stages.buttons[i]:SetEnabled(D.lists[list.spec][s] ~= nil)
    end
    -- the Realistic switch: a site list at 60 that has that version, an own list that holds both
    local pre = list.stage == "PRE" or list.stage == "REAL"
    local real = own and list.two == true or (not own and pre and D.lists[list.spec].REAL ~= nil)
    -- a site list always keeps the switch's place: on a level stage it is only switched off
    local slot = real or not own
    gear.real:SetShown(slot)
    gear.real:SetChecked(list.stage == "REAL")
    gear.real:SetEnabled(real)
    gear.real:SetAlpha(real and 1 or 0.4)
    gear.real.label:SetAlpha(real and 1 or 0.4)
    rawset(gear.real, "gulliOff", not real)
    gear.real:ClearAllPoints()
    gear.real:SetPoint("LEFT", own and gear.name or gear.stages.frame, "RIGHT", 10, 0)
    gear.stage:SetShown(own and not real)
    gear.stage:SetText(ns.StageName(list.stage))
    -- from the right: Track, then Copy, then the star (a site list) or the way to the site's list
    local main = ns.ShownIsMain()
    -- as wide as its longer text, so tracking a list moves nothing
    setButton(gear.track, main and L.TRACK_SHORT or L.TRACKED)
    local trackW = tonumber(gear.track:GetWidth()) or 0
    setButton(gear.track, main and L.TRACKED or L.TRACK_SHORT)
    gear.track:SetWidth(math.max(trackW, tonumber(gear.track:GetWidth()) or 0))
    gear.track:SetEnabled(not main)
    local o = own and ns.db.own[list.own] or nil
    gear.site:SetShown(o ~= nil and o.from ~= nil and ns.Resolve(o.from) ~= nil)
    gear.star:SetShown(not own)
    local fav = ns.IsFav(ns.Ref(list.spec, list.stage))
    if gear.star.btnIcon then
        gear.star.btnIcon:SetTexture(fav and STAR_ON or STAR_OFF)
        gear.star.btnIcon:SetAlpha(fav and 1 or 0.5)
    end
    -- what the left part takes; Copy keeps its words only while there is room for them
    local used = 8 + (own and 230 or (tonumber(gear.stages.frame:GetWidth()) or 280))
    local realW = (tonumber(gear.real:GetWidth()) or 44) + 4 + (tonumber(gear.real.label:GetWidth()) or 80)
    if slot then used = used + 10 + realW elseif own then used = used + 10 + (tonumber(gear.stage:GetStringWidth()) or 0) end
    local right = (tonumber(gear.track:GetWidth()) or 0) + 6
    if gear.site:IsShown() then right = right + (tonumber(gear.site:GetWidth()) or 0) + 6 end
    if gear.star:IsShown() then right = right + 30 + 6 end
    local total = (tonumber(gear.track:GetParent():GetWidth()) or 0)
    if total <= 0 then total = S.WIDE_W - 2 * S.PAD end
    -- the chip gives way first, down to its narrowest, so nothing of the row lies over another part
    local free = total - used - right - 12 - 36
    local chipW = math.max(96, math.min(176, math.floor(free)))
    gear.chip:SetWidth(chipW)
    used = used + chipW
    local words = total - used - right - 12 >= (tonumber(gear.copy:GetWidth()) or 0)
    gear.copy:SetShown(words)
    gear.copyIcon:SetShown(not words)
    gear.copyWords = words
    local last = gear.track
    for _, b in ipairs({ words and gear.copy or gear.copyIcon, gear.site, gear.star }) do
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", last, "LEFT", -6, 0)
            last = b
        end
    end
end

local function paintEnchant(c, list, r)
    local e = c.ench
    local covered = r.state == "covered"
    local ench = not covered and ns.Enchant(list, r.slot) or nil
    local off = ns.EnchantOff(list, r.slot)
    -- the block shows while the slot has an enchant or something to pick from
    local shown = not covered and (ench ~= nil or off or #ns.EnchantChoices(list, r.slot) > 1)
    e.enchant = ench
    e:SetShown(shown)
    if not shown then return false end
    e.kind:SetShown(ench ~= nil)
    e.mark:SetShown(ench ~= nil and ench.state ~= nil)
    if ench then
        e.kind:SetIcon(ns.ENCH_ICON[ench.kind])
        e.icon:SetIcon(ench.icon)
        e.name:SetText(ench.name)
        local src = ench.kind ~= "other" and L["ENCH_SRC_" .. ench.kind:upper()] or ""
        if ench.mine then src = colour(L.ENCH_MINE, S.Accent()) .. (src ~= "" and (", " .. src) or "") end
        e.src:SetText(src)
        if ench.state then e.mark:SetTexture(ns.ENCH_MARK[ench.state]) end
        e.state:SetText(colour(L["ENCH_" .. (ench.state or "empty"):upper()], ns.ENCH_COLOR[ench.state or "empty"]))
        e.state:SetPoint("BOTTOMLEFT", e.icon, "BOTTOMRIGHT", ench.state and 24 or 8, -2)
    else
        e.icon:SetIcon(ns.ENCH_MARK.none)
        e.name:SetText(colour(L.ENCH_PICK_NONE, S.MUTED))
        e.src:SetText(off and colour(L.ENCH_MINE, S.Accent()) or "")
        e.state:SetText(off and L.ENCH_OFF or L.ENCH_UNSET)
        e.state:SetPoint("BOTTOMLEFT", e.icon, "BOTTOMRIGHT", 8, -2)
    end
    e.src:SetWidth(math.min(170, math.ceil(tonumber(e.src:GetStringWidth()) or 0) + 2))
    return true
end

local function paintGear()
    local list = ns.Shown()
    if not list then return end
    local rows = ns.SlotRows(list)
    local byslot, ah = {}, {}
    for _, w in ipairs(ns.AuctionWants(list)) do
        ah[w.slot] = ah[w.slot] or {}
        local t = ah[w.slot]
        if #t < 5 then t[#t + 1] = w end
    end
    for _, r in ipairs(rows) do byslot[r.slot] = r end
    if not byslot[ns.slot] then ns.slot = rows[1] and rows[1].slot or "head" end
    for _, r in ipairs(rows) do
        if gear.slots[r.slot] then paintSlot(gear.slots[r.slot], r, list, ah[r.slot]) end
    end
    if statBar then paintStats(statBar, list, ns.StatRoom and ns.StatRoom()) end
    paintControls(list)
    -- the enchant menu is for one slot of one list: another slot or list closes it
    if enchMenu and enchMenu:IsShown() and (enchMenu.forSlot ~= ns.slot or enchMenu.forRef ~= ns.ShownRef()) then
        enchMenu:Hide()
    end
    local own = list.own ~= nil

    local have, of = ns.Progress(list)
    gear.count:SetText(have .. "/" .. of)
    gear.countLabel:SetText(L.BIS_WORN)
    gear.bar:Set(of > 0 and have / of or 0, have == of and of > 0 and S.GOOD or nil)
    local eh, eof = ns.EnchantProgress(list)
    local ec = gear.enchCount
    ec:SetShown(eof > 0)
    ec.count:SetText(eh .. "/" .. eof)
    local col = eh == eof and S.GOOD or S.BAD
    ec.count:SetTextColor(col[1], col[2], col[3], 1)
    ec.missing = ns.EnchantMissing(list)
    ec:SetWidth(20 + math.ceil(tonumber(ec.count:GetStringWidth()) or 0))

    local r = byslot[ns.slot] or rows[1]
    if not r then return end
    local c = gear.card
    c.title:SetText(L["SLOT_" .. r.slot])
    c.sub:SetText(ns.ListName(list))
    local items = ns.CardItems(list, r)
    -- the tools of a row and the price column keep one width for the whole list
    local prices = S.HasPrices and S.HasPrices() or false
    local tools, ahw = own and 48 or 24, prices and COL_AH or COL_LEVEL
    local srcw = prices and COL_SRC or COL_SRC_WIDE
    local picked = false
    -- with no price and no level tag on any row the last column is empty: the name takes its room
    local tag = false
    for _, it in ipairs(items) do if ns.NeedsLevel(it.id) then tag = true end end
    if tag then ahw = COL_LEVEL elseif not prices then ahw = 1 end
    for _, it in ipairs(items) do
        it.tools, it.ahw, it.srcw = tools, ahw, srcw
        if it.id == ns.pick then picked = true end
    end
    if not picked then ns.pick = nil end
    local edge = 2 + tools + 24
    c.heads.ah:ClearAllPoints()
    c.heads.ah:SetPoint("TOPRIGHT", c.body, "TOPRIGHT", -edge, -34)
    c.heads.ah:SetText(prices and S.Upper(L.COL_AH) or "")
    c.heads.src:ClearAllPoints()
    c.heads.src:SetPoint("TOPLEFT", c.body, "TOPRIGHT", -(edge + ahw + 8 + srcw), -34)
    for _, h in pairs(c.heads) do h:SetShown(#items > 0) end
    c.list:SetData(items)
    c.list:SetShown(#items > 0)
    c.empty:SetShown(#items == 0)
    c.empty:SetText(r.state == "covered" and L.EMPTY_COVERED or (own and L.EMPTY_OWN) or L.EMPTY_SLOT)
    c.add:SetShown(r.state ~= "covered" and (not own or #r.ids < ns.OWN_MAX))
    c.sub:SetPoint("RIGHT", c.add:IsShown() and c.add or c.body, c.add:IsShown() and "LEFT" or "RIGHT", -8, 0)

    local news = own and ns.SiteNews(ns.RefOf(list)) or {}
    if #news > 0 then
        local names = {}
        for i, slot in ipairs(news) do if i <= 3 then names[#names + 1] = L["SLOT_" .. slot] end end
        c.news:Set(L.NEWS:format(table.concat(names, ", ")))
        c.news:Show()
    else
        c.news:Hide()
    end
    local top = c.news:IsShown() and (30 + S.BANNER_H + 6) or 30
    c.heads.rank:ClearAllPoints()
    c.heads.rank:SetPoint("TOPLEFT", 6, -(top + 4))
    c.heads.item:ClearAllPoints()
    c.heads.item:SetPoint("TOPLEFT", 50, -(top + 4))
    c.heads.ah:SetPoint("TOPRIGHT", c.body, "TOPRIGHT", -edge, -(top + 4))
    c.heads.src:SetPoint("TOPLEFT", c.body, "TOPRIGHT", -(edge + ahw + 8 + srcw), -(top + 4))
    c.empty:SetPoint("TOPLEFT", 4, -(top + 26))
    c.band:Place(top)
    c.band:SetShown(ns.IsBook() and #items > 0)

    local ench = paintEnchant(c, list, r)
    local bottom = ench and ENCH_H + 4 or 0
    c.strip:Set(ns.pick and ns.Where(ns.pick) or nil)
    c.strip:ClearAllPoints()
    c.strip:SetPoint("BOTTOMLEFT", 0, bottom)
    c.strip:SetPoint("BOTTOMRIGHT", 0, bottom)
    if c.strip:IsShown() then bottom = bottom + STRIP_H + 4 end
    c.list:ClearAllPoints()
    c.list:SetPoint("TOPLEFT", 0, -(top + 22))
    c.list:SetPoint("BOTTOMRIGHT", 0, bottom)
end

-- The sets page ----------------------------------------------------------------------------------------

local SET_LEFT, SET_ROW, PIECE_H = 236, 44, 26
-- the bonuses never scroll: every row gets its share of the room left, two lines of text while
-- a row is BONUS_TWO high or more (three from BONUS_THREE), and no more than BONUS_MAX of it
local BONUS_ROWS, BONUS_MAX, BONUS_TWO, BONUS_THREE, PIECES_Y = 8, 48, 28, 42, 76
-- a set made from no other has its pieces' sources in that column, which are longer
local PIECE_FROM, PIECE_FROM_WIDE = 160, 226
local PIP = 7

function ns.SetClass()
    local _, mine = UnitClass("player")
    return ns.setClass or mine
end

local function codeName(code) return ns.Text("SLOT_" .. (ns.CODE_SLOT[code] or code)) or code end

-- Where a set piece comes from: the data's line, else the boss Dungeon Journal knows.
function ns.PieceSource(id)
    local text = ns.SourceText(id)
    if text ~= "" then return text end
    local dj = GulliDungeonJournal
    local d = dj and dj.DropsOf and dj.DropsOf(id)
    d = d and d[1]
    if d and d.boss then
        local where = dj.Name and dj.Name(d.key)
        return where and (d.boss .. S.DOT .. where) or d.boss
    end
    return ""
end

-- The second line of a piece: the tier 0 piece it is made from and whether it is there, else
-- where the piece comes from.
function ns.PieceLine(g, short)
    if g.from then
        local have = g.fromHave and colour(L.SET_HAVE, S.GOOD) or colour(L.SET_NOT, S.FAINT)
        local name = S.QualityHex(ns.ItemQuality(g.from)) .. ns.ItemName(g.from) .. "|r"
        -- under the column's head "Made from" the name alone says it
        return (short and name or L.SET_FROM:format(name)) .. S.DOT .. have
    end
    -- a tier 1 raid piece: only who drops its token (the quest is on the chain line and in the tooltip)
    local tok = ns.TokenOf and ns.TokenOf(g.id)
    if tok then return tok[3] ~= "" and L.SRC_TOKEN:format(tok[3]) or L.SRC_TOKEN_ANY end
    return ns.PieceSource(g.id)
end

local function pips(parent, n)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(n * (PIP + 2), PIP)
    f.dots = {}
    for i = 1, n do
        local d = S.Circle(f, PIP, S.FAINT, "OVERLAY")
        d:SetPoint("LEFT", (i - 1) * (PIP + 2), 0)
        f.dots[i] = d
    end
    function f:Set(have, of)
        of = math.min(of, #self.dots)
        for i, d in ipairs(self.dots) do
            d:SetShown(i <= of)
            local c = i <= have and S.GOOD or S.FAINT
            d:SetVertexColor(c[1], c[2], c[3], i <= have and 1 or 0.45)
        end
        self:SetWidth(math.max(1, of * (PIP + 2)))
    end
    return f
end

local function setRowMake(r)
    S.NavRow(r)
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 8, 5)
    r.head:SetPoint("RIGHT", -8, 0)
    r.head:SetJustifyH("LEFT")
    r.head:SetWordWrap(false)
    r.icon = S.IconBox(r, 32)
    r.icon:SetPoint("LEFT", 6, 0)
    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.pips = pips(r, 8)
    r.pips:SetPoint("BOTTOMRIGHT", -8, 8)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 0)
    r.sub:SetPoint("RIGHT", r.pips, "LEFT", -6, 0)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnClick", function(self)
        local it = self:GetParent().item
        if it then ns.setId = it.set; ns.Refresh() end
    end)
    r.hit:SetScript("OnEnter", function(self)
        local row = self:GetParent()
        if not (GameTooltip and row.item and row.full) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.full)
        if row.where then GameTooltip:AddLine(row.where, S.MUTED[1], S.MUTED[2], S.MUTED[3]) end
        GameTooltip:Show()
    end)
    r.hit:SetScript("OnLeave", hideTip)
end

local function setRowFill(r, it)
    local head = it.head ~= nil
    r.item = not head and it or nil
    r.head:SetShown(head)
    for _, k in ipairs({ "icon", "name", "sub", "pips", "hit" }) do r[k]:SetShown(not head) end
    if r.line then r.line:SetShown(not head) end
    if head then r.head:SetText(S.Upper(L["SETS_" .. it.head])); r:SetSelected(false); return end
    local info = ns.SetInfo(it.set)
    local first = info.groups[1]
    local q = first and ns.ItemQuality(first.id) or 3
    r.icon:SetIcon(first and ns.ItemIcon(first.id) or ns.SET_ICON)
    r.icon:SetGlow(S.QUALITY[q])
    r.full = info.name
    r.name:SetText(S.QualityHex(q) .. info.name .. "|r")
    -- a set for anyone says where its first piece comes from, when the data knows
    local where = info.kind == "any" and first and ns.PieceSource(first.id) or ""
    local place = info.kind == "any" and first and ns.SourcePlace(first.id) or ""
    r.where = where ~= "" and where or nil
    r.sub:SetText(place ~= "" and place or L["SET_KIND_" .. info.kind:upper()])
    r.pips:Set(info.worn, info.of)
    r:SetSelected(ns.setId == it.set)
end

local function bonusRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.line = S.Divider(r)
    r.line:SetPoint("TOPLEFT", 0, 0)
    r.line:SetPoint("TOPRIGHT", 0, 0)
    r.line:SetHeight(1)
    r.pill = CreateFrame("Frame", nil, r)
    r.pill:SetSize(30, 20)
    r.pill:SetPoint("LEFT", 2, 0)
    -- a filled chip with no outline: a 1 pixel edge drops out at some window scales
    S.Box(r.pill, S.INPUT, S.CLEAR, S.R_MD)
    r.n = S.Text(r.pill, 12, S.MUTED, nil, "bold")
    r.n:SetPoint("CENTER")
    r.state = S.Text(r, 12, S.MUTED)
    r.state:SetPoint("RIGHT", -4, 0)
    r.state:SetJustifyH("RIGHT")
    r.state:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetPoint("LEFT", r.pill, "RIGHT", 8, 0)
    r.text:SetPoint("RIGHT", r.state, "LEFT", -8, 0)
    r.text:SetJustifyH("LEFT")
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnEnter", function(self)
        local it = self:GetParent().item
        if not (GameTooltip and it and it.text) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(it.text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.hit:SetScript("OnLeave", hideTip)
    return r
end

-- How high each of n bonus rows is in a box of that height, and how many lines its text takes.
function ns.BonusLayout(n, height)
    if n < 1 then return BONUS_MAX, 2 end
    local h = math.max(1, math.min(BONUS_MAX, math.floor(height / n)))
    return h, (h >= BONUS_THREE and 3) or (h >= BONUS_TWO and 2) or 1
end

local function bonusFill(r, b)
    r.item = b
    r.n:SetText(b.count and tostring(b.count) or "")
    S.Fill(r.pill, b.on and S.GOOD or S.INPUT)
    r.n:SetTextColor(unpack(b.on and S.BG or S.MUTED))
    r.text:SetText(b.text or L.SET_BONUS_WAIT)
    r.text:SetTextColor(unpack((b.on and S.TEXT) or (b.text and S.MUTED) or S.FAINT))
    if b.on then
        r.state:SetText(colour(L.SET_ACTIVE, S.GOOD))
    else
        r.state:SetText(b.count and L.SET_MORE:format(b.count - b.worn) or "")
    end
end

local classMenu
local function classRow(r)
    S.NavRow(r)
    r.icon = S.IconBox(r, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = S.Text(r, 13)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.hit = CreateFrame("Button", nil, r)
    r.hit:SetAllPoints()
    r.hit:SetScript("OnClick", function(self)
        classMenu:Hide()
        ns.PickSetClass(self:GetParent().class)
    end)
end
local function classFill(r, class)
    r.class = class
    r.icon:SetIcon(ns.ClassIcon(class))
    r.name:SetText(ns.ClassName(class))
    r:SetSelected(ns.SetClass() == class)
end

-- Shows the sets of a class (nil: the character's) and the first of them.
function ns.PickSetClass(class)
    local _, mine = UnitClass("player")
    ns.setClass = class ~= mine and class or nil
    ns.setId = nil
    ns.Refresh()
end

-- The bonuses stand in two columns: the first half at the left, the rest at the right.
local function layBonuses(box)
    local n = box.n or 0
    local per = math.ceil(n / 2)
    local h, lines = ns.BonusLayout(per, box:GetHeight() or 0)
    local w = tonumber(box:GetWidth()) or 0
    local half = math.floor((w - S.GAP) / 2)
    for i, r in ipairs(box.rows) do
        r:SetShown(i <= n)
        r:ClearAllPoints()
        local right = i > per
        local at = right and i - per or i
        r:SetPoint("TOPLEFT", right and (half + S.GAP) or 0, -(at - 1) * h)
        r:SetWidth(math.max(1, half))
        r:SetHeight(h)
        if r.text.SetMaxLines then r.text:SetMaxLines(lines) end
        r.text:SetWordWrap(lines > 1)
    end
end

-- The tiers of the filter over the sets, and the groups of ns.SET_GROUPS each one shows.
ns.SET_TIERS = { false, "T0", "T05", "T1" }
local TIER_OF = { TIER0 = "T0", TIER05 = "T05", TIER1 = "T1", TIER1C = "T1" }
local TIER_LABEL = { T0 = "T0", T05 = "T0.5", T1 = "T1" }

-- A class's sets as the list shows them: every group, or the groups of one tier (ns.setTier).
function ns.SetRows(class, tier)
    local out, keep = {}, true
    for _, it in ipairs(ns.SetList(class)) do
        if it.head then keep = not tier or TIER_OF[it.head] == tier end
        if keep then out[#out + 1] = it end
    end
    return out
end

function ns.PickSetTier(tier)
    ns.setTier = tier or nil
    ns.piece = nil
    ns.Refresh()
end

-- The set shown: the chosen one while the list has it, else the list's first.
function ns.ShownSet()
    local items = ns.SetRows(ns.SetClass(), ns.setTier)
    local first
    for _, it in ipairs(items) do
        if it.set then
            first = first or it.set
            if it.set == ns.setId then return ns.setId, items end
        end
    end
    ns.setId = first
    return first, items
end

-- Where a piece is, as a word and a colour.
local function atOf(g) return g.worn and "worn" or (g.have and "bag") or "miss" end

-- A piece of the set as a row of the table: its slot, the piece, what it is made from or where it
-- comes from, and whether the character has it.
local function pieceRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(PIECE_H)
    S.Box(b, S.CLEAR, S.CLEAR, S.R_MD)
    b.slot = S.Text(b, 12, S.MUTED)
    b.slot:SetPoint("LEFT", 4, 0)
    b.slot:SetWidth(62)
    b.slot:SetJustifyH("LEFT")
    b.slot:SetWordWrap(false)
    b.icon = S.IconBox(b, 20)
    b.icon:SetPoint("LEFT", 70, 0)
    b.state = S.Text(b, 12, S.MUTED)
    b.state:SetPoint("RIGHT", -4, 0)
    b.state:SetWidth(66)
    b.state:SetJustifyH("LEFT")
    b.state:SetWordWrap(false)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(14, 14)
    b.mark:SetPoint("RIGHT", b.state, "LEFT", -4, 0)
    b.from = S.Text(b, 12, S.MUTED)
    b.from:SetPoint("RIGHT", b.mark, "LEFT", -8, 0)
    b.from:SetWidth(PIECE_FROM)
    b.from:SetJustifyH("LEFT")
    b.from:SetWordWrap(false)
    -- a place with variants: which one is shown, and the way to the next
    b.var = S.Button(b, 34, 20)
    b.var:SetPoint("RIGHT", b.from, "LEFT", -6, 0)
    b.var:SetScript("OnClick", function()
        local g = b.group
        if g and #g.ids > 1 and not (g.worn or g.have) then ns.piece = nil; ns.SetTurn(ns.setId, g.code, #g.ids) end
    end)
    tipOf(b.var, function() local g = b.group; return g and L.SET_TURN:format(g.at, #g.ids) end)
    b.name = S.Text(b, 12)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        local g = self.group
        if not g then return end
        if not self.chosen then S.Fill(self, S.HOVER) end
        self.itemId = g.id
        itemTip(self)
        -- the tooltip makes the client load the piece: the bonuses it waits for come with it
        if ns.bonusWait and ns.Later then ns.Later() end
        if not GameTooltip then return end
        local c = ns.AT_COLOR[self.at]
        GameTooltip:AddLine(L["AT_" .. self.at:upper()], c[1], c[2], c[3])
        local line = ns.PieceLine(g)
        if line ~= "" then GameTooltip:AddLine(line, S.MUTED[1], S.MUTED[2], S.MUTED[3]) end
        if g.step then
            GameTooltip:AddLine(L.SRC_QUEST:format(D.setSteps[g.step]), S.MUTED[1], S.MUTED[2], S.MUTED[3])
        end
        GameTooltip:AddLine(L.ROW_HINT, S.FAINT[1], S.FAINT[2], S.FAINT[3])
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        S.Fill(self, self.chosen and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
        hideTip()
    end)
    b:SetScript("OnClick", function(self)
        local g = self.group
        if not g or linkItem(g.id) then return end
        ns.piece = ns.piece ~= g.id and g.id or nil
        ns.Refresh()
    end)
    return b
end

local function paintPiece(b, g, fromW)
    b.group = g
    b.from:SetWidth(fromW or PIECE_FROM)
    local q = ns.ItemQuality(g.id)
    b.slot:SetText(codeName(g.code))
    b.icon:SetIcon(ns.ItemIcon(g.id))
    b.icon:SetGlow(S.QUALITY[q])
    b.name:SetText(S.QualityHex(q) .. ns.ItemName(g.id) .. "|r")
    b.at = atOf(g)
    local c = ns.AT_COLOR[b.at]
    b.mark:SetShown(b.at ~= "miss")
    if b.at == "worn" then b.mark:SetTexture(TICK) elseif b.at == "bag" then b.mark:SetTexture(BAG_ICON) end
    b.state:SetText(colour(L[AT_WORD[b.at]], c))
    local many = #g.ids > 1
    b.var:SetShown(many)
    if many then
        b.var:SetText(g.at .. "/" .. #g.ids)
        b.var:SetEnabled(not (g.worn or g.have))
    end
    b.name:SetPoint("RIGHT", many and b.var or b.from, "LEFT", -6, 0)
    local from = ns.PieceLine(g, true)
    if g.step and not g.from then from = L.SET_STEP:format(g.step) .. (from ~= "" and (", " .. from) or "") end
    b.from:SetText(from)
    b.chosen = ns.piece == g.id
    S.Fill(b, b.chosen and { S.FILL[1], S.FILL[2], S.FILL[3], 0.34 } or S.CLEAR)
end

local function setsPage(body)
    local p = CreateFrame("Frame", nil, body)
    local chip = S.Button(p, SET_LEFT, 30)
    S.SetButtonIcon(chip, ns.ClassIcon("WARRIOR"))
    chip:SetPoint("TOPLEFT", 0, 0)
    chip:SetScript("OnClick", function(self)
        if not classMenu then
            classMenu = newMenu(SET_LEFT, 9 * 30 + 12)
            classMenu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -4)
            classMenu.list = S.List(classMenu, 30, classRow, classFill)
            classMenu.list:SetPoint("TOPLEFT", 6, -6)
            classMenu.list:SetPoint("BOTTOMRIGHT", -6, 6)
            classMenu:Hide()
        end
        if classMenu:IsShown() then classMenu:Hide(); return end
        classMenu:Show()
        classMenu.list:SetData(ns.CLASSES)
    end)
    sets.chip = chip
    local labels = { L.TIER_ALL }
    for i = 2, #ns.SET_TIERS do labels[i] = TIER_LABEL[ns.SET_TIERS[i]] end
    sets.tiers = S.Tabs(p, labels, nil, function(i) ns.PickSetTier(ns.SET_TIERS[i]) end, 30)
    sets.tiers.frame:ClearAllPoints()
    sets.tiers.frame:SetPoint("LEFT", chip, "RIGHT", S.GAP, 0)
    sets.note = S.Text(p, 12, S.FAINT)
    sets.note:SetPoint("RIGHT", p, "TOPRIGHT", 0, -15)
    sets.note:SetPoint("LEFT", sets.tiers.frame, "RIGHT", 12, 0)
    sets.note:SetJustifyH("RIGHT")
    sets.note:SetWordWrap(false)
    sets.note:SetText(L.SETS_STATUS)

    local left = CreateFrame("Frame", nil, p)
    left:SetPoint("TOPLEFT", 0, -(30 + S.GAP))
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(SET_LEFT)
    S.Box(left, S.SURFACE, S.CARD_EDGE, S.R_LG)
    ns.BookPage(left, S.SURFACE, S.CARD_EDGE)
    local spine = p:CreateTexture(nil, "BACKGROUND")
    spine:SetColorTexture(0, 0, 0, 0.55)
    spine:SetWidth(1)
    spine:SetPoint("TOPLEFT", SET_LEFT + math.floor(S.GAP / 2), -(30 + S.GAP))
    spine:SetPoint("BOTTOMLEFT", SET_LEFT + math.floor(S.GAP / 2), 0)
    local lip = p:CreateTexture(nil, "BACKGROUND")
    lip:SetColorTexture(1, 0.86, 0.62, 0.08)
    lip:SetWidth(1)
    lip:SetPoint("TOPLEFT", spine, "TOPRIGHT")
    lip:SetPoint("BOTTOMLEFT", spine, "BOTTOMRIGHT")
    ns.BookOnly(spine); ns.BookOnly(lip)
    sets.list = S.List(left, SET_ROW, setRowMake, setRowFill)
    sets.list.heightOf = function(it) return it.head and 26 or SET_ROW end
    sets.list:SetPoint("TOPLEFT", 4, -4)
    sets.list:SetPoint("BOTTOMRIGHT", -4, 4)
    sets.none = S.Text(left, 12, S.MUTED)
    sets.none:SetPoint("TOPLEFT", 12, -14)
    sets.none:SetPoint("RIGHT", -12, 0)
    sets.none:SetJustifyH("LEFT")
    sets.none:SetText(L.SETS_EMPTY)

    local c = CreateFrame("Frame", nil, p)
    c:SetPoint("TOPLEFT", SET_LEFT + S.GAP, -(30 + S.GAP))
    c:SetPoint("BOTTOMRIGHT", 0, 0)
    S.Box(c, S.SURFACE, S.CARD_EDGE, S.R_LG)
    S.Depth(c, S.R_LG)
    ns.BookPage(c, S.SURFACE, S.CARD_EDGE)
    c.body = CreateFrame("Frame", nil, c)
    c.body:SetPoint("TOPLEFT", 10, -10)
    c.body:SetPoint("BOTTOMRIGHT", -10, 10)
    local b = c.body
    c.icon = S.IconBox(b, 36)
    c.icon:SetPoint("TOPLEFT", 0, 0)
    c.add = textButton(b, L.SET_ADD, OWN_ICON, 28)
    c.add:SetPoint("TOPRIGHT", 0, -2)
    c.add:SetScript("OnClick", function() ns.AddShownSet() end)
    tipOf(c.add, L.SET_ADD, L.SET_ADD_TIP)
    c.count = S.Text(b, 16, S.TEXT, nil, "bold")
    c.count:SetPoint("TOPRIGHT", c.add, "TOPLEFT", -12, 0)
    c.countLabel = S.Text(b, 12, S.MUTED)
    c.countLabel:SetPoint("TOPRIGHT", c.count, "BOTTOMRIGHT", 0, -1)
    c.name = S.Text(b, 16, S.GOLD, nil, "title")
    ns.BookFont(c.name, 20, true, 16, "title")
    ns.BookFont(c.count, 20, true, 16, "bold")
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, 0)
    c.name:SetPoint("RIGHT", c.count, "LEFT", -12, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.sub = S.Text(b, 12, S.MUTED)
    c.sub:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 10, 1)
    c.sub:SetJustifyH("LEFT")
    c.sub:SetWordWrap(false)
    c.bar = S.Progress(b, 6)
    c.bar:SetPoint("TOPLEFT", 0, -42)
    c.bar:SetPoint("TOPRIGHT", 0, -42)
    -- the chain of a tier 0.5 set (or a tier 1 token), on the line of the bonuses' head, where it
    -- has the card's width: the step to do now
    local ch = CreateFrame("Button", nil, b)
    ch:SetHeight(18)
    ch.text = S.Text(ch, 12, S.MUTED)
    ch.text:SetPoint("LEFT", 0, 0)
    ch.text:SetPoint("RIGHT", 0, 0)
    ch.text:SetJustifyH("RIGHT")
    ch.text:SetWordWrap(false)
    ch:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.title) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.title, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        GameTooltip:AddLine(self.quest, 1, 1, 1, true)
        GameTooltip:AddLine(self.slots, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        for _, line in ipairs(self.more or {}) do
            GameTooltip:AddLine(line, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        end
        GameTooltip:Show()
    end)
    ch:SetScript("OnLeave", hideTip)
    c.chain = ch
    -- the column heads over the pieces
    c.heads = {}
    local function head(key, text)
        local t = S.Text(b, 12, S.GOLD_DIM, nil, "bold")
        t:SetText(S.Upper(text))
        t:SetWordWrap(false)
        t:SetJustifyH("LEFT")
        c.heads[key] = t
        return t
    end
    head("slot", L.COL_SLOT):SetPoint("TOPLEFT", 4, -(PIECES_Y - 20))
    head("piece", L.COL_PIECE):SetPoint("TOPLEFT", 96, -(PIECES_Y - 20))
    head("from", L.COL_FROM):SetPoint("TOPLEFT", b, "TOPRIGHT", -(4 + 66 + 4 + 14 + 8 + PIECE_FROM), -(PIECES_Y - 20))
    head("state", L.COL_STATE):SetPoint("TOPLEFT", b, "TOPRIGHT", -(4 + 66 + 4 + 14), -(PIECES_Y - 20))
    -- the book: the heads stand dark on a strip of parchment
    c.band = ns.HeadBand(b)
    c.band:Place(PIECES_Y - 24)
    ns.BookOrnament(function(on)
        local col = on and ns.BOOK_INK or S.GOLD_DIM
        for _, t in pairs(c.heads) do
            if on then ns.DisplayFont(t, 12) else S.SetFont(t, 12, nil, "bold") end
            t:SetTextColor(col[1], col[2], col[3], 1)
        end
        c.band:SetShown(on)
    end)
    c.rows = {}
    for i = 1, 8 do
        local r = pieceRow(b)
        r:SetPoint("TOPLEFT", 0, -(PIECES_Y + (i - 1) * PIECE_H))
        r:SetPoint("RIGHT", 0, 0)
        c.rows[i] = r
    end
    c.strip = buildStrip(b)
    c.bonusHead = S.Text(b, 12, S.GOLD_DIM, nil, "bold")
    c.bonusHead:SetText(S.Upper(L.SET_BONUSES))
    c.bonusHead:SetJustifyH("LEFT")
    c.bonusHead:SetWordWrap(false)
    local box = CreateFrame("Frame", nil, b)
    box.rows = {}
    for i = 1, BONUS_ROWS do box.rows[i] = bonusRow(box) end
    box:SetScript("OnSizeChanged", layBonuses)
    c.bonuses = box
    sets.card = c
    return p
end

local function paintSets()
    local class = ns.SetClass()
    sets.chip:SetText(ns.ClassName(class))
    if sets.chip.btnIcon then sets.chip.btnIcon:SetTexture(ns.ClassIcon(class)) end
    for i, t in ipairs(ns.SET_TIERS) do
        if (t or nil) == ns.setTier then sets.tiers:Select(i, true) end
    end
    local id, items = ns.ShownSet()
    sets.list:SetData(items)
    sets.none:SetShown(#items == 0)
    local c = sets.card
    c:SetShown(id ~= nil)
    sets.info = nil
    if not id then return end
    local info = ns.SetInfo(id, ns.Shown())
    sets.info = info
    local first = info.groups[1]
    c.icon:SetIcon(first and ns.ItemIcon(first.id) or ns.SET_ICON)
    c.icon:SetGlow(first and S.QUALITY[ns.ItemQuality(first.id)] or nil)
    c.name:SetText(info.name)
    c.sub:SetText(L.SET_SUB:format(L["SET_KIND_" .. info.kind:upper()], info.of))
    c.sub:SetWidth(math.ceil(tonumber(c.sub:GetStringWidth()) or 0) + 2)
    c.count:SetText(info.worn .. "/" .. info.of)
    c.countLabel:SetText(L.SET_WORN)
    c.bar:Set(info.of > 0 and info.worn / info.of or 0, info.worn == info.of and info.of > 0 and S.GOOD or nil)
    c.add:SetEnabled(ns.SetMine(info))
    local shown, picked = math.min(#info.groups, #c.rows), nil
    local made = false
    for _, g in ipairs(info.groups) do if g.from then made = true end end
    local fromW = made and PIECE_FROM or PIECE_FROM_WIDE
    c.heads.from:ClearAllPoints()
    c.heads.from:SetPoint("TOPLEFT", c.body, "TOPRIGHT", -(4 + 66 + 4 + 14 + 8 + fromW), -(PIECES_Y - 20))
    c.heads.from:SetText(S.Upper(made and L.COL_FROM or L.COL_SOURCE))
    for i, row in ipairs(c.rows) do
        local g = info.groups[i]
        row:SetShown(g ~= nil)
        if g then
            if g.id == ns.piece then picked = g end
            paintPiece(row, g, fromW)
        end
    end
    if not picked and ns.piece then
        ns.piece = nil
        for i = 1, shown do c.rows[i].chosen = false; S.Fill(c.rows[i], S.CLEAR) end
    end
    local y = PIECES_Y + shown * PIECE_H + 4
    c.strip:Set(picked and ns.Where(picked.id, ns.PieceLine(picked)) or nil)
    c.strip:ClearAllPoints()
    c.strip:SetPoint("TOPLEFT", 0, -y)
    c.strip:SetPoint("RIGHT", 0, 0)
    if picked then y = y + STRIP_H + 4 end
    y = y + 6
    c.bonusHead:ClearAllPoints()
    c.bonusHead:SetPoint("TOPLEFT", 0, -y)
    c.bonusHead:SetWidth(math.ceil(tonumber(c.bonusHead:GetStringWidth()) or 0) + 2)
    c.chain:ClearAllPoints()
    c.chain:SetPoint("LEFT", c.bonusHead, "RIGHT", 16, 0)
    c.chain:SetPoint("RIGHT", c.body, "RIGHT", 0, 0)
    local chain = ns.SetChain(info)
    c.chain:SetShown(chain ~= nil)
    if chain and chain.token then
        -- a tier 1 piece from a raid token: the slot's token, its quest, where to hand it in
        c.chain.title = L.SRC_TOKEN:format(codeName(chain.codes[1]))
        local dg = chain.dungeon ~= "" and (GulliDungeonJournal and GulliDungeonJournal.Name
            and GulliDungeonJournal.Name(chain.dungeon) or D.dungeons[chain.dungeon]) or nil
        c.chain.quest = L.SRC_QUEST:format(chain.quest) .. (dg and (", " .. dg) or "")
        c.chain.slots = chain.boss ~= "" and L.SET_TOKEN_DROP:format(chain.boss, chain.raid) or L.SRC_TOKEN_ANY
        c.chain.more = { L.SET_TOKEN_TURNIN }
        if chain.crafted then c.chain.more[2] = L.SET_T1_CRAFT end
        c.chain.text:SetText(c.chain.title .. S.DOT .. colour(chain.quest, S.TEXT))
    elseif chain then
        local names = {}
        for _, code in ipairs(chain.codes) do names[#names + 1] = codeName(code) end
        c.chain.title = L.SET_CHAIN:format(chain.step, chain.of)
        c.chain.quest, c.chain.slots, c.chain.more = chain.quest, table.concat(names, ", "), nil
        c.chain.text:SetText(c.chain.title .. S.DOT .. colour(chain.quest, S.TEXT))
    end
    local bonuses = ns.SetBonuses(info)
    for _, x in ipairs(bonuses) do x.worn = info.worn end
    c.bonuses:ClearAllPoints()
    c.bonuses:SetPoint("TOPLEFT", 0, -(y + 18))
    c.bonuses:SetPoint("BOTTOMRIGHT", 0, 0)
    c.bonuses.n = math.min(#bonuses, BONUS_ROWS)
    for i, r in ipairs(c.bonuses.rows) do
        if bonuses[i] then bonusFill(r, bonuses[i]) end
    end
    layBonuses(c.bonuses)
end

-- The footer's button on the sets page: the set's pieces go on the list shown on the gear page.
function ns.AddShownSet()
    local info = sets.info or (ns.ShownSet() and ns.SetInfo(ns.ShownSet(), ns.Shown()))
    if not (info and ns.SetMine(info)) then return 0 end
    local n = ns.SetAdd(info, ns.ViewRef())
    if S.Toast then
        S.Toast({ key = "setadd", icon = ns.ICON, title = L.TITLE,
                  text = n > 0 and L.SET_ADDED:format(n) or L.SET_ADD_NONE, seconds = 6 })
    end
    return n
end

-- Settings: the switches as small cells, then the player's lists -------------------------------------

local LIST_ROW = 40

local function deleteList(ref)
    local list = ns.Resolve(ref)
    if not (list and list.own) then return end
    local name = ns.ListName(list)
    local undo = ns.DeleteOwn(ref)
    if undo and S.Toast then
        S.Toast({ key = "deleted", icon = OWN_ICON, title = L.TITLE, text = L.DELETED:format(name), seconds = 10,
                  buttons = { { text = L.UNDO, onClick = function() ns.RestoreOwn(undo) end } } })
    end
end

-- The rows of the "Your lists" card: the list by level first, then the player's own lists.
-- { ref, name, sub, icon, main, own, news }
function ns.ListRows()
    local out = {}
    local auto = ns.Resolve("auto")
    local main = ns.MainRef()
    if auto then
        out[#out + 1] = { ref = "auto", name = L.LIST_AUTO:format(ns.ListName(auto)), sub = L.LIST_AUTO_SUB,
                          icon = ns.SpecIcon(auto.spec), main = main == "auto" }
    end
    for _, o in ipairs(ns.OwnLists()) do
        local from = o.from and ns.Resolve(o.from)
        local parts = {}
        if from then parts[#parts + 1] = L.LIST_FROM:format(ns.SpecName(from.spec)) else parts[#parts + 1] = L.LIST_OWN_SUB end
        parts[#parts + 1] = o.two and L.VER_TWO or ns.StageName(o.stage)
        local news = #ns.SiteNews(o.ref)
        out[#out + 1] = { ref = o.ref, name = o.name or L.OWN_NAME:format(ns.SpecName(o.spec)),
                          sub = table.concat(parts, ", "), icon = OWN_ICON, main = main == o.ref, own = true,
                          news = news > 0 and news or nil }
    end
    return out
end

-- Shows a list on the gear page (a row of the lists card, a notice).
function ns.OpenList(ref, rename)
    if ref == "auto" then ns.view = nil else ns.view = ns.Resolve(ref) and ref or nil end
    ns.pick = nil
    ns.ShowTab(1)
    if rename and gear.name and gear.name:IsShown() and gear.name.SetFocus then
        gear.name:SetFocus()
        if gear.name.HighlightText then gear.name:HighlightText() end
    end
end

local function listRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(LIST_ROW)
    S.Box(r, S.CLEAR, S.CLEAR, S.R_MD)
    r.line = S.Divider(r)
    r.line:SetPoint("TOPLEFT", 0, 0)
    r.line:SetPoint("TOPRIGHT", 0, 0)
    r.line:SetHeight(1)
    r.icon = S.IconBox(r, 26)
    r.icon:SetPoint("LEFT", 4, 0)
    r.del = iconButton(r, 26, DEL, 14)
    r.del:SetPoint("RIGHT", -4, 0)
    r.del:SetScript("OnClick", function() if r.item then deleteList(r.item.ref) end end)
    tipOf(r.del, L.DELETE)
    r.rename = iconButton(r, 26, "Interface\\Icons\\INV_Inscription_Tradeskill01", 16)
    r.rename:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
    r.rename:SetScript("OnClick", function() if r.item then ns.OpenList(r.item.ref, true) end end)
    tipOf(r.rename, L.RENAME)
    r.track = textButton(r, L.TRACK_SHORT, TRACK_ICON, 26)
    r.track:SetScript("OnClick", function()
        if r.item then ns.SetMain(r.item.ref); ns.view = nil; ns.Refresh() end
    end)
    r.show = textButton(r, L.LIST_SHOW, LINK_ICON, 26)
    r.show:SetScript("OnClick", function() if r.item then ns.OpenList(r.item.ref) end end)
    r.name = S.Text(r, 13)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 38, -5)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 38, 5)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)
    r:SetScript("OnEnter", function(self) S.Fill(self, S.HOVER) end)
    r:SetScript("OnLeave", function(self) S.Fill(self, S.CLEAR) end)
    r:SetScript("OnClick", function(self) if self.item then ns.OpenList(self.item.ref) end end)
    return r
end

local function fillListRow(r, it)
    r.item = it
    r.icon:SetIcon(it.icon)
    r.name:SetText(it.name)
    local sub = it.sub
    if it.news then sub = sub .. S.DOT .. colour(L.LIST_NEWS:format(it.news), S.WARN) end
    r.sub:SetText(sub)
    r.del:SetShown(it.own == true)
    r.rename:SetShown(it.own == true)
    r.track:SetText(it.main and L.TRACKED or L.TRACK_SHORT)
    r.track:SetWidth(math.max(60, math.floor((tonumber(r.track.text:GetStringWidth()) or 0) + 0.5) + 48))
    r.track:SetEnabled(not it.main)
    r.track:ClearAllPoints()
    if it.own then r.track:SetPoint("RIGHT", r.rename, "LEFT", -6, 0) else r.track:SetPoint("RIGHT", -4, 0) end
    r.show:SetShown(it.news ~= nil)
    r.show:ClearAllPoints()
    r.show:SetPoint("RIGHT", r.track, "LEFT", -6, 0)
    local last = it.news and r.show or r.track
    r.name:SetPoint("RIGHT", last, "LEFT", -8, 0)
    r.sub:SetPoint("RIGHT", last, "LEFT", -8, 0)
end

local function settingsPage(body, width)
    local page = S.ScrollPage(body, width)
    conf.page = page
    local function row(key, when)
        local up = key:upper()
        return { L["OPT_" .. up], L["OPT_" .. up .. "_TIP"], function() return ns.db[key] ~= false and ns.db[key] ~= nil end,
                 function(v) ns.SetPref(key, v) end, icon = ns.OPT_ICON[key], short = L["S_" .. up], when = when }
    end
    local card, h, grid = S.CompactCard(page.inner, width - 10, {
        { L.SEC_TIPS, { row("tooltip"), row("ench"), row("enchMine", function() return ns.db.ench ~= false end) } },
        { L.SEC_NOTES, { row("notify"), row("drop"), row("dropTop") } },
        { L.SEC_LISTS, { row("real"), row("both") } },
    }, 3)
    conf.card, conf.cardH, conf.grid = card, h, grid
    local lists = S.Card(page.inner, L.LISTS_HEAD, nil, OWN_ICON)
    conf.lists = lists
    conf.rows = {}
    conf.new = textButton(lists.body, L.NEW_LIST, OWN_ICON, 28)
    conf.new:SetScript("OnClick", function()
        local ref = ns.NewList()
        if ref then ns.OpenList(ref, true) end
    end)
    conf.foot = CreateFrame("Frame", nil, page.inner)
    conf.foot:SetHeight(30)
    conf.reset = S.FitButton(conf.foot, L.RESET, 28, 80)
    conf.reset:SetPoint("RIGHT", 0, 0)
    conf.reset:SetScript("OnClick", function() ns.Reset() end)
    tipOf(conf.reset, L.RESET, L.RESET_TIP)
    conf.credit = S.Text(conf.foot, 12, S.MUTED)
    conf.credit:SetPoint("LEFT", 2, 0)
    conf.credit:SetPoint("RIGHT", conf.reset, "LEFT", -12, 0)
    conf.credit:SetJustifyH("LEFT")
    conf.credit:SetWordWrap(false)
    conf.credit:SetText(L.CREDIT:format(D.ver))
    return page
end

local function paintSettings()
    if conf.grid and conf.grid.Refresh then conf.grid:Refresh() end
    local items = ns.ListRows()
    conf.items = items
    local body = conf.lists.body
    for i, it in ipairs(items) do
        local r = conf.rows[i]
        if not r then
            r = listRow(body)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * LIST_ROW)
            r:SetPoint("RIGHT", 0, 0)
            conf.rows[i] = r
        end
        r.line:SetShown(i > 1)
        r:Show()
        fillListRow(r, it)
    end
    for i = #items + 1, #conf.rows do conf.rows[i]:Hide() end
    conf.new:ClearAllPoints()
    conf.new:SetPoint("TOPLEFT", 0, -(#items * LIST_ROW + 6))
    local st = S.Stack(conf.page.inner)
    st:Add(conf.card, conf.cardH)
    st:Add(conf.lists, conf.lists:Fit(#items * LIST_ROW + 6 + 28))
    st:Add(conf.foot, 30)
    conf.page:SetContent(st:Height())
end

-- The window -------------------------------------------------------------------------------------------

builders[1] = function(body) return gearPage(body) end
builders[SETS] = function(body) return setsPage(body) end
builders[SETTINGS] = function(body, width) return settingsPage(body, width) end

-- A page is built when it first shows.
-- Where a page starts under the body's top: under the page tabs, and in the book, which has
-- its tabs on the cover, right under the flourish.
local function pageTop() return ns.IsBook() and 10 or (30 + S.GAP) end
function ns.PageTop() return pageTop() end

local function placePage(p)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", 0, -pageTop())
    p:SetPoint("BOTTOMRIGHT")
end

local function ensure(i)
    if pages[i] or not frame then return pages[i] end
    local p = builders[i](frame.body, frame.inner[1])
    placePage(p)
    pages[i] = p
    return p
end

local function closeMenus()
    for _, m in ipairs(ns.menus or {}) do m:Hide() end
end

-- The book (Book.lua): alone the window wears its cover, the page tabs are bookmarks on its
-- top edge and the stats stand in the header; in the hub everything is as the skin has it.
local TAB_LABELS
local function dressBook()
    local on = ns.BookDress(frame)
    tabs.frame:SetShown(not on)
    if ns.pagesBook ~= on then
        ns.pagesBook = on
        for j = 1, SETTINGS do if pages[j] then placePage(pages[j]) end end
    end
    if on then ns.BookTabs(TAB_LABELS, current, function(i) tabs:Select(i) end) end
    -- the window size button of a window without the hub stands at the header's right
    local size = rawget(frame, "sizeButton")
    if statBar and (statBar.book ~= on or statBar.size ~= size) then
        statBar.book, statBar.size = on, size
        statBar:ClearAllPoints()
        if on and size then statBar:SetPoint("RIGHT", size, "LEFT", -8, 0)
        elseif on then statBar:SetPoint("RIGHT", frame.bar, "RIGHT", -14, 0)
        else statBar:SetPoint("TOPRIGHT", frame.body, "TOPRIGHT", 0, -1) end
        local host = on and frame.bar or frame.body
        statBar:SetFrameLevel((tonumber(host:GetFrameLevel()) or 1) + 2)
    end
    return on
end

function ns.WindowOpen() return frame ~= nil and frame:IsShown() end
function ns.SetsShown() return frame ~= nil and frame:IsShown() and current == SETS end

function ns.Refresh()
    if not ns.db then return end
    if not (frame and frame:IsShown()) then return end
    dressBook()
    ensure(current)
    if current == 1 then paintGear() elseif current == SETS then paintSets() else paintSettings() end
end

local function build()
    frame = S.Window("GulliMyBisListFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body, width = frame.body, frame.inner[1]
    ns.BookScale(frame)
    ns.BookFont(frame.title, 20, true, 16, "title")
    TAB_LABELS = { L.TAB_GEAR, L.TAB_SETS, L.TAB_SETTINGS }
    -- the book: a flourish between the header and the page
    local rule = ns.Flourish(body)
    rule:SetPoint("TOPLEFT", 0, 11)
    rule:SetPoint("TOPRIGHT", 0, 11)
    ns.BookOnly(rule)
    tabs = S.PageTabs(body, TAB_LABELS, nil, function(i)
        current = i
        ensure(i)
        for j = 1, SETTINGS do
            if pages[j] then pages[j]:SetShown(j == i) end
        end
        closeMenus()
        if statBar then statBar:SetShown(i == 1) end
        ns.Refresh()
    end, nil, { "Interface\\Icons\\INV_Chest_Plate06", ns.SET_ICON, S.TAB.settings })
    statBar = buildStats(body)
    -- the room beside the tabs: the page row less the tabs and a gap
    function ns.StatRoom()
        if ns.IsBook() then
            -- in the header: what the title and the command leave
            local used = 14 + 26 + 10 + (tonumber(frame.title:GetStringWidth()) or 0) + 8 + (tonumber(frame.sub:GetStringWidth()) or 0)
            local size = rawget(frame, "sizeButton")
            if size then used = used + (tonumber(size:GetWidth()) or 0) + 8 end
            return frame.size[1] - used - 14 - 30
        end
        local last = tabs.buttons[#tabs.buttons]
        local w = tonumber(body:GetWidth()) or 0
        if w <= 0 then w = (tonumber(width) or 0) > 0 and width or S.WIDE_W end
        return w - ((last.x or 0) + (tonumber(last:GetWidth()) or 0)) - 16
    end
    frame:HookScript("OnShow", function() ns.Refresh() end)
    frame:HookScript("OnHide", closeMenus)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- Opens the window on the main list at one slot (a notice's button).
function ns.Show(slot)
    local f = ns.Window()
    if not f:IsShown() then ns.Toggle() end
    tabs:Select(1)
    ns.view = nil
    if slot then ns.slot = slot; ns.pick = nil end
    ns.Refresh()
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- For the tests and the previews: the gear page's parts, the page tabs, the sets page's and the
-- settings page's (the second and third values are the footer the window no longer has).
function ns.Parts() return gear, nil, nil, tabs, sets, conf end
function ns.StatBar() return statBar end
function ns.ShowTab(i) ns.Window(); tabs:Select(i) end
