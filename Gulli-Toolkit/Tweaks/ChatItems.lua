-- Bag item links in chat: typing [ and a few letters in a chat box shows the bag items whose
-- name matches. Tab puts the first one in as a link, a click any of them. The chat boxes are
-- only hooked (HookScript), never given a script of ours: a replaced Enter handler would taint
-- the box, and the game then blocks a /cast or /target typed there.

local _, ns = ...
local L = ns.L

ns.CHAT_ITEMS_MAX = 6 -- rows in the list
ns.CHAT_ITEMS_MIN = 2 -- letters typed after [ before the list shows

local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local running, hooked = false, {}
local items, dirty = nil, true
local list, active -- the list frame and { box, start, rows }

-- string.lower for Latin and Cyrillic, so a Russian name matches whatever case is typed.
local function lower(s)
    s = s:lower():gsub("\208\129", "\209\145") -- Ё
    return (s:gsub("\208([\144-\175])", function(c)
        local b = c:byte()
        if b < 160 then return "\208" .. string.char(b + 32) end
        return "\209" .. string.char(b - 32)
    end))
end
ns.ChatLower = lower

local function letters(s) return #(s:gsub("[\128-\191]", "")) end

-- What is typed after the last open [ before the cursor: the query and where its [ stands,
-- or nil when there is none, it is closed, it is a link already or it is too short.
function ns.ChatItemQuery(text, cursor)
    if type(text) ~= "string" then return nil end
    local before = text:sub(1, cursor or #text)
    local at = before:match(".*()%[")
    if not at then return nil end
    local frag = before:sub(at + 1)
    if frag:find("[%]|]") then return nil end
    if at >= 3 and before:sub(at - 2, at - 1) == "|h" then return nil end
    frag = frag:match("^%s*(.-)$")
    if letters(frag) < ns.CHAT_ITEMS_MIN then return nil end
    return frag, at
end

-- The text with the [query replaced by the link, and the cursor right after it.
function ns.ChatItemInsert(text, at, cursor, link)
    local head, tail = text:sub(1, at - 1), text:sub((cursor or #text) + 1)
    return head .. link .. tail, #head + #link
end

local function slotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if i then return i.hyperlink, i.iconFileID, i.stackCount, i.itemID, i.quality end
        return nil
    elseif GetContainerItemInfo then
        local icon, count, _, quality, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
        return link, icon, count, id, quality
    end
end

local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

-- One entry per item in the worn bags (the reagent bag too), the stacks added up.
function ns.ChatBagItems()
    if items and not dirty then return items end
    local out, seen = {}, {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, numSlots(bag) do
            local link, icon, count, id, quality = slotInfo(bag, slot)
            local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
            if name and id then
                local e = seen[id]
                if e then
                    e.count = e.count + (count or 1)
                else
                    e = { id = id, link = link, name = name, low = lower(name), icon = icon, count = count or 1,
                          quality = quality }
                    seen[id] = e
                    out[#out + 1] = e
                end
            end
        end
    end
    items, dirty = out, false
    return out
end

-- The bag items that match: names that start with the query first, then a word that does,
-- then any part of the name; at most CHAT_ITEMS_MAX.
function ns.ChatItemMatches(query)
    local q = lower(query)
    local found = {}
    for _, e in ipairs(ns.ChatBagItems()) do
        local at = e.low:find(q, 1, true)
        if at then
            local rank = 3
            if at == 1 then rank = 1 elseif e.low:sub(at - 1, at - 1):find("[%s%-%(']") then rank = 2 end
            found[#found + 1] = { e = e, rank = rank }
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.e.low < b.e.low
    end)
    local out = {}
    for i = 1, math.min(#found, ns.CHAT_ITEMS_MAX) do out[i] = found[i].e end
    return out
end

local function hide()
    active = nil
    if list then list:Hide() end
end

local function build()
    local S = ns.Skin
    if not S then return nil end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetWidth(280)
    S.Box(f, S.SOLID, S.EDGE, S.R_MD)
    f.rows = {}
    for i = 1, ns.CHAT_ITEMS_MAX do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(28)
        r:SetPoint("LEFT", 4, 0)
        r:SetPoint("RIGHT", -4, 0)
        r:SetPoint("TOP", 0, -4 - (i - 1) * 28)
        r.icon = S.IconBox(r, 22)
        r.icon:SetPoint("LEFT", 2, 0)
        r.text = S.Text(r, 13)
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetPoint("RIGHT", -4, 0)
        r.text:SetWordWrap(false)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(S.FILL[1], S.FILL[2], S.FILL[3], 0.34)
        r:SetScript("OnClick", function(self) ns.ChatItemPick(self.index) end)
        f.rows[i] = r
    end
    f.hint = S.Text(f, 12, S.FAINT)
    f.hint:SetPoint("BOTTOMLEFT", 10, 6)
    f.hint:SetPoint("BOTTOMRIGHT", -10, 6)
    f.hint:SetWordWrap(false)
    f:Hide()
    return f
end

local function show(box, at, rows)
    list = list or build()
    if not list then return end
    local S = ns.Skin
    active = { box = box, at = at, rows = rows }
    for i, r in ipairs(list.rows) do
        local e = rows[i]
        r.index = i
        r:SetShown(e ~= nil)
        if e then
            r.icon:SetIcon(e.icon)
            local count = (e.count or 1) > 1 and (" |cff9c8f7cx" .. e.count .. "|r") or ""
            r.text:SetText(S.QualityHex(e.quality) .. e.name .. "|r" .. count)
            r.hl:SetShown(i == 1)
        end
    end
    list.hint:SetText(L.TW_CHATITEMS_HINT)
    list:SetHeight(8 + #rows * 28 + 22)
    list:ClearAllPoints()
    list:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 4)
    list:Show()
end

-- Looks at a chat box after each change of its text.
function ns.ChatItemsUpdate(box)
    if not running or not box then return hide() end
    local text = box:GetText()
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return hide() end
    local cursor = box.GetCursorPosition and box:GetCursorPosition() or #text
    local query, at = ns.ChatItemQuery(text, cursor)
    if not query then return hide() end
    local rows = ns.ChatItemMatches(query)
    if #rows == 0 then return hide() end
    show(box, at, rows)
end

-- Puts the link of row i (the first without i) in place of what was typed after [.
function ns.ChatItemPick(i)
    local a = active
    local e = a and a.rows[i or 1]
    if not e then return false end
    local box = a.box
    local text = box:GetText() or ""
    local cursor = box.GetCursorPosition and box:GetCursorPosition() or #text
    local _, at = ns.ChatItemQuery(text, cursor)
    if at ~= a.at then cursor = #text end
    local new, pos = ns.ChatItemInsert(text, a.at, cursor, e.link)
    hide()
    box:SetText(new)
    if box.SetCursorPosition then box:SetCursorPosition(pos) end
    if box.SetFocus then box:SetFocus() end
    return true
end

local function hook(box)
    if not box or hooked[box] or not box.HookScript then return end
    hooked[box] = true
    box:HookScript("OnTextChanged", function(self) ns.ChatItemsUpdate(self) end)
    box:HookScript("OnTabPressed", function(self)
        if running and active and active.box == self then ns.ChatItemPick(1) end
    end)
    box:HookScript("OnEscapePressed", hide)
    box:HookScript("OnHide", function(self) if active and active.box == self then hide() end end)
end

local function hookAll()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do hook(_G["ChatFrame" .. i .. "EditBox"]) end
end

local events
ns.AddTweak({
    key = "chatItems", group = "ui", icon = ICON, star = true,
    enable = function()
        running, dirty = true, true
        hookAll()
        -- whisper windows come later
        if not events then
            events = CreateFrame("Frame")
            events:SetScript("OnEvent", function() dirty = true end)
            if hooksecurefunc and FCF_OpenTemporaryWindow then
                hooksecurefunc("FCF_OpenTemporaryWindow", function() hookAll() end)
            end
        end
        events:RegisterEvent("BAG_UPDATE_DELAYED")
    end,
    disable = function()
        running = false
        hide()
        if events then events:UnregisterEvent("BAG_UPDATE_DELAYED") end
    end,
})
