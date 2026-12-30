-- What Window.lua says, drawn in the game's own profession window: a text of ours at the right of
-- each recipe row, and a small block under the chosen recipe's reagents. The game's frames get no
-- field of ours, its list is never sorted or filtered, and nothing takes the mouse over a row.

local _, ns = ...
local L, S = ns.L, ns.Skin

local BLOCK_H, LINE_H, BAR_H = 64, 17, 26 -- the block, one line of it, and its one-line form
local GAP = 10 -- between the reagents and the block
local FLOOR = 52 -- the game's check boxes and buttons at the bottom of the form
local SIDE = 20 -- the block's room at the form's left and right
local NAME_MIN = 40 -- the name of a recipe keeps at least this
local LOCK_W = 17 -- the game's lock at the right of a row
local RESTYLED = 54 -- EllesmereUI's own column at the right of a row

local texts = setmetatable({}, { __mode = "k" }) -- row -> our text
local widths = setmetatable({}, { __mode = "k" }) -- row -> the width the game gave its name
local boxes = setmetatable({}, { __mode = "k" }) -- scroll boxes that call us
local forms = setmetatable({}, { __mode = "k" }) -- recipe pages that call us
local block

local function page()
    local f = _G.ProfessionsFrame
    return type(f) == "table" and type(f.CraftingPage) == "table" and f.CraftingPage or nil, f
end

-- The game's window shows its crafting page (not the specializations or the orders).
function ns.WindowVisible()
    local p, f = page()
    return p ~= nil and f:IsShown() and p:IsShown() and true or false
end

-- ---------- the list ----------

local function recipeOf(node)
    local data = type(node) == "table" and type(node.GetData) == "function" and node:GetData()
    local info = type(data) == "table" and data.recipeInfo
    if type(info) ~= "table" then return nil end
    -- the row shows the highest rank learned
    local P = _G.Professions
    local best = type(P) == "table" and P.GetHighestLearnedRecipe and P.GetHighestLearnedRecipe(info)
    return best and best.recipeID or info.recipeID
end

local function paintRow(row, node, fresh)
    local label = type(row) == "table" and row.Label
    local text = texts[row]
    local rid = label and recipeOf(node)
    -- the game sets the name's width anew each time it fills the row
    if label and (fresh or not widths[row]) then widths[row] = label:GetWidth() end
    local restyled = rid and ns.WindowRestyled()
    local words, gain
    if rid and ns.WindowOn("winList") then words, gain = ns.WindowRowText(rid, restyled) end
    if not words then
        if text then
            text:Hide()
            if label and rid and widths[row] then label:SetWidth(widths[row]) end
        end
        return
    end
    if not text then
        text = S.Text(row, 12)
        text:SetJustifyH("RIGHT")
        text:SetWordWrap(false)
        texts[row] = text
    end
    local lock = row.LockedIcon
    local right = restyled and RESTYLED or 4
    if lock and lock:IsShown() then right = right + LOCK_W end
    text:ClearAllPoints()
    text:SetPoint("RIGHT", row, "RIGHT", -right, 0)
    text:SetText(words)
    local c = gain and S.GOOD or S.BAD
    text:SetTextColor(c[1], c[2], c[3])
    text:Show()
    -- the name ends before our text, as it does before the game's own lock
    local from, at = row:GetLeft(), label:GetLeft()
    local left = from and at and at > from and at - from or 30
    local count = row.Count
    local countW = count and count:IsShown() and count:GetStringWidth() or 0
    local room = row:GetWidth() - left - countW - text:GetStringWidth() - right - 6
    label:SetWidth(math.max(NAME_MIN, math.min(widths[row] or room, room)))
end

local function paintList(box)
    if box.ForEachFrame then box:ForEachFrame(function(row, node) paintRow(row, node) end) end
end

-- ---------- the chosen recipe ----------

local function newLine(parent)
    local line = { label = S.Text(parent, 12, S.MUTED), value = S.Text(parent, 12) }
    line.label:SetWordWrap(false)
    line.value:SetWordWrap(false)
    line.value:SetJustifyH("RIGHT")
    return line
end

local shown -- the recipe the block shows

local function toneOf(fact)
    return fact[3] == "good" and S.GOOD or fact[3] == "bad" and S.BAD or S.TEXT
end

local function build(form)
    block = CreateFrame("Button", nil, form)
    S.Box(block, { 0.07, 0.05, 0.04, 0.72 }, S.EDGE, S.R_LG)
    block.left, block.right = {}, {}
    for i = 1, 3 do
        block.left[i], block.right[i] = newLine(block), newLine(block)
    end
    block.line = S.Text(block, 12)
    block.line:SetPoint("LEFT", 10, 0)
    block.line:SetPoint("RIGHT", -10, 0)
    block.line:SetWordWrap(false)
    block:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.TITLE, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        local calc = ns.CalcLines(ns.WindowFigure(shown))
        for _, l in ipairs(calc) do
            local c = toneOf(l)
            GameTooltip:AddDoubleLine(l[1], l[2], S.MUTED[1], S.MUTED[2], S.MUTED[3], c[1], c[2], c[3])
        end
        if #calc > 0 then GameTooltip:AddLine(" ") end
        GameTooltip:AddLine(L.WIN_TIP, S.TEXT[1], S.TEXT[2], S.TEXT[3], true)
        GameTooltip:AddLine(L.WIN_CLICK, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    block:SetScript("OnLeave", function() GameTooltip:Hide() end)
    block:SetScript("OnClick", function() if ns.Toggle then ns.Toggle() end end)
end

local function fillColumn(lines, facts, x, w)
    for i, line in ipairs(lines) do
        local fact = facts[i]
        line.label:SetShown(fact ~= nil)
        line.value:SetShown(fact ~= nil)
        if fact then
            local y = -7 - (i - 1) * LINE_H
            local c = toneOf(fact)
            line.value:ClearAllPoints()
            line.value:SetPoint("TOPRIGHT", block, "TOPLEFT", x + w, y)
            line.value:SetText(fact[2])
            line.value:SetTextColor(c[1], c[2], c[3])
            line.label:ClearAllPoints()
            line.label:SetPoint("TOPLEFT", block, "TOPLEFT", x, y)
            line.label:SetPoint("RIGHT", line.value, "LEFT", -6, 0)
            line.label:SetText(fact[1])
        end
    end
end

-- How low the reagents reach under the form's top, or nil while the game has not laid them out.
local function reagentsEnd(form)
    local top, low = form:GetTop(), nil
    if not top then return nil end
    for _, key in ipairs({ "Reagents", "OptionalReagents", "FinishingReagents" }) do
        local f = form[key]
        local b = type(f) == "table" and f.IsShown and f:IsShown() and f:GetBottom()
        if b and (not low or b < low) then low = b end
    end
    return low and top - low or nil
end

-- Where the block goes in a form `height` high whose reagents end `low` under its top: its top
-- under the form's top, and whether it is one line; nil when there is no room. Where another
-- addon writes under the reagents too (`under`), ours goes to the bottom.
function ns.WindowPlace(height, low, under)
    local room = height - FLOOR - low - GAP
    local h = room >= BLOCK_H and BLOCK_H or room >= BAR_H and BAR_H or nil
    if not h then return nil end
    return under and height - FLOOR - h or low + GAP, h == BAR_H
end

-- The recipe the game's window shows now.
function ns.WindowRecipe()
    local page = _G.ProfessionsFrame and _G.ProfessionsFrame.CraftingPage
    local form = type(page) == "table" and page.SchematicForm
    local info = form and form.GetRecipeInfo and form:GetRecipeInfo()
    return type(info) == "table" and info.recipeID or nil
end

local function paintBlock(form)
    local info = form.GetRecipeInfo and form:GetRecipeInfo()
    local left, right
    if type(info) == "table" and ns.WindowOn("winBlock") then left, right = ns.WindowFacts(info.recipeID) end
    local low = left and reagentsEnd(form)
    local y, short
    if low then y, short = ns.WindowPlace(form:GetHeight(), low, ns.WindowOther("block") ~= nil) end
    if not y then
        if block then block:Hide() end
        return
    end
    if not block then build(form) end
    shown = info.recipeID
    local w = form:GetWidth() - 2 * SIDE
    block:ClearAllPoints()
    block:SetPoint("TOPLEFT", form, "TOPLEFT", SIDE, -y)
    block:SetSize(w, short and BAR_H or BLOCK_H)
    local col = math.floor((w - 40) / 2)
    fillColumn(block.left, short and {} or left, 10, col)
    fillColumn(block.right, short and {} or right, 30 + col, col)
    block.line:SetShown(short)
    if short then
        local parts = {}
        for i, fact in ipairs(left) do parts[i] = S.Hex(S.MUTED) .. fact[1] .. "|r " .. S.Hex(toneOf(fact)) .. fact[2] .. "|r" end
        block.line:SetText(table.concat(parts, S.DOT))
    end
    block:Show()
end

-- ---------- both ----------

local queued
-- The game and other addons lay the page out in the same frame: ours comes after them.
local function drawSoon()
    if queued then return end
    queued = true
    C_Timer.After(0, function() queued = nil; ns.WindowDraw() end)
end

-- Hears the game's window once it exists: a row filled, another recipe chosen.
local function attach()
    local p = page()
    if not p then return nil end
    local box = type(p.RecipeList) == "table" and p.RecipeList.ScrollBox
    local form = p.SchematicForm
    if type(box) ~= "table" then box = nil end
    if type(form) ~= "table" then form = nil end
    local util = _G.ScrollUtil
    if box and not boxes[box] and type(util) == "table" and util.AddInitializedFrameCallback then
        boxes[box] = true
        util.AddInitializedFrameCallback(box, function(_, row, node)
            if ns.paused then return end
            paintRow(row, node, true)
            if ns.WindowRestyled() then drawSoon() end
        end, boxes)
    end
    if form and not forms[form] and type(form.Init) == "function" then
        forms[form] = true
        hooksecurefunc(form, "Init", drawSoon)
        -- the description comes later than the recipe and moves the reagents down
        if type(form.UpdateRecipeDescription) == "function" then hooksecurefunc(form, "UpdateRecipeDescription", drawSoon) end
    end
    return box, form
end

function ns.WindowDraw()
    if not ns.WindowVisible() then return end
    local box, form = attach()
    if box then paintList(box) end
    if form then paintBlock(form) end
end

-- For the tests and the previews: our text of a row, and the block.
function ns.WindowParts(row) return texts[row], block end
