-- Dungeons on the left (icon, name, level range in the game's difficulty colours); on the
-- right the dungeon's header and its pages: Bosses (the bosses in the order a group meets them and
-- the rares under them, the boss's model, kills, abilities, note and loot), Loot (what the mobs
-- drop, what the bosses have for the class, the wishlist), Quests (in the log, the
-- stops of the way to take the rest with the entrance last, the ones that come later, and the
-- guide), and Settings.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, list, tabs, search, entranceBtn, runBtn, settings, questPage, listCard
local detail, head, filterRow, guideBtn, mainSwitch, bossPage, lootPage
-- our map inside the game's world map (ns.WorldMapTick): wm.on while it shows there
local wm = {}
local home, areaFrame, homeBtn, layoutArea
local fillMapPage -- the Map tab, below
local filters, lootFilters = {}, {}
local counts = {}
local bossCache = {}
local showHidden = false
local ICON_OK = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- The game's skull: a boss that died in this run (red on its picture, bone in the header's chain).
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local SKULL_RED = { 0.95, 0.24, 0.2, 1 }
local function sound(id) if PlaySound then pcall(PlaySound, id) end end
ns.SOUND = { page = 836, open = 829, close = 830, coin = 120 }
local REWARD_ICONS = 3
local OBJ_MAX = 5
local TI = "Interface\\Icons\\"
-- One icon per action; every map pin (start, turn-in, entrance) shares the map.
local ACT_ICON = { map = TI .. "INV_Misc_Map_01", track = TI .. "Ability_Hunter_Pathfinding", share = S.TAB.group,
                   hide = TI .. "Ability_Stealth", link = TI .. "INV_Misc_Book_09", later = TI .. "INV_Misc_PocketWatch_01" }
-- The list filters, each with its icon: every quest, the ones to take, the log, the done ones.
local FILTERS = { { "all", "F_ALL", S.TAB.list }, { "take", "F_TAKE", TI .. "INV_Misc_Note_01" },
                  { "log", "F_LOG", S.TAB.quests }, { "done", "F_DONE", TI .. "INV_Misc_Ribbon_01" } }
local WAIT_ICON = "Interface\\RaidFrame\\ReadyCheck-Waiting"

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
        -- over the hub and every window: they are in DIALOG and raise their own children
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
        f.close = S.Button(f, 28, 22)
        f.close:SetPoint("TOPRIGHT", -8, -6)
        f.close:SetText("x")
        local function close() f:Hide() end
        local function whole(self)
            if self.HighlightText then self:HighlightText() end
        end
        f.close:SetScript("OnClick", close)
        f.edit:SetScript("OnEscapePressed", close)
        f.edit:SetScript("OnEnterPressed", close)
        -- the link stays as it is, and stays selected, whatever the player types
        f.edit:HookScript("OnTextChanged", function(self, user)
            if user and f.url then self:SetText(f.url); whole(self) end
        end)
        f.edit:HookScript("OnMouseUp", whole)
        f.edit:HookScript("OnKeyDown", function(_, key)
            if key == "C" and IsControlKeyDown and IsControlKeyDown() then
                if C_Timer and C_Timer.After then C_Timer.After(0.15, close) else close() end
            end
        end)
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

-- A button with a game icon before its text, as wide as both need.
local function iconButton(parent, icon, height)
    local b = S.Button(parent, 110, height or 30)
    S.SetButtonIcon(b, icon)
    return b
end
local function fitIcon(b, text, min)
    b:SetText(text)
    b:SetWidth(math.max(min or 96, math.floor((b.text:GetStringWidth() or 0) + 42)))
end

-- A texture file that the client has: SetTexture answers false for a missing one.
local function setFile(t, path)
    if not path then return false end
    return t:SetTexture(path) ~= false
end

-- The dungeon's game icon. The dungeon finder's portraits (ns.Portraits) are missing from some
-- clients, and SetTexture does not say so: the ring stayed empty.
local function setPortrait(box, key)
    box:SetIcon(ns.Icon(key))
end

function ns.DiffColor(key) return ns.DIFF_COLOR[key] or S.TEXT end

local function coords(stop)
    return string.format("%.1f, %.1f", stop.x, stop.y)
end

local function money(c)
    if not c or c <= 0 then return nil end
    local g, s, b = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return string.format("%dg %ds", g, s) end
    if s > 0 then return string.format("%ds %dc", s, b) end
    return b .. "c"
end

-- The hover card of a quest: where it starts and ends, its chain, the mobs, the rewards.
local function questTooltip(owner, item)
    local q = item.quest
    if not (GameTooltip and q) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("[" .. q.level .. "] " .. q.name, 1, 0.82, 0)
    local where = ns.Where(q)
    if where ~= "" then GameTooltip:AddLine(L.TT_FROM:format(where), 1, 1, 1) end
    if q.turnin and q.turnin.who ~= "" then
        GameTooltip:AddLine(L.TT_TO:format(ns.Where({ who = q.turnin.who, area = q.turnin.area })), 1, 1, 1)
    end
    if q.steps and q.steps > 1 then GameTooltip:AddLine(L.STEP:format(q.step, q.steps), 0.7, 0.7, 0.7) end
    if q.need then GameTooltip:AddLine(ns.NeedText(q.need), 1, 0.5, 0.25, true) end
    if q.targets and #q.targets > 0 then
        GameTooltip:AddLine(L.TT_MOBS:format(table.concat(q.targets, ", ")), 0.7, 0.7, 0.7, true)
    end
    local xpText = item.group ~= "done" and ns.XPText(q.id, ns.level)
    if xpText then GameTooltip:AddLine(xpText) end
    if item.group == "log" then
        local _, cash = ns.LogReward(q.id)
        if money(cash) then GameTooltip:AddLine(L.TT_MONEY:format(money(cash)), 1, 1, 1) end
        local others = ns.GroupOn(q.id)
        if #others > 0 then GameTooltip:AddLine(L.TT_GROUP:format(table.concat(others, ", ")), 0.4, 0.8, 1, true) end
    end
    local rewards = ns.Rewards(q)
    if #rewards > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.TT_REWARDS, 1, 0.82, 0)
        for _, r in ipairs(rewards) do
            local name = r.name and (S.QualityHex(r.quality) .. r.name .. "|r") or ("#" .. r.id)
            local mark = r.better and (" " .. S.Hex(S.GOOD) .. L.BETTER .. "|r")
                or (r.name and not r.fits and (" " .. S.Hex(S.MUTED) .. L.NOT_FOR_YOU .. "|r")) or ""
            GameTooltip:AddLine((r.icon and ("|T" .. r.icon .. ":14|t ") or "") .. name .. mark)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.TT_CLICK_OPEN, 0.6, 0.6, 0.6)
    GameTooltip:AddLine(item.hidden and L.TT_RIGHT_SHOW or L.TT_RIGHT_HIDE, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function onRowClick(self, button)
    local r = self:GetParent()
    local item = r.item
    if not item then return end
    if item.toggleHidden then
        showHidden = not showHidden
        ns.Refresh()
        return
    end
    if item.toggleSet then
        ns.showSet = not ns.showSet
        -- Lead me takes the set's quests to take while its list is open (ns.GuideQuests).
        if ns.guide and ns.guide.key == ns.selected then ns.StepGuide() end
        ns.Refresh()
        return
    end
    if item.stop then ns.SetPin(item.stop, true) return end
    local q = item.quest
    if not q then return end
    if button == "RightButton" then
        ns.SetHidden(q.id, not ns.Hidden(q.id))
        return
    end
    ns.OpenQuest(q.id)
end

-- A pin button targets and marks who it is for when they are near. Only a secure click may
-- target, so while the mouse is on a pin button out of combat one secure button lies over it:
-- its click runs /targetexact, then the pin button's own click. In combat it never shows, and
-- the pin button works alone. It never sets a raid mark: SetRaidTarget is forbidden to addons.
local overlay
local function buildOverlay()
    overlay = CreateFrame("Button", "GulliDungeonPrepTarget", UIParent, "SecureActionButtonTemplate")
    overlay:SetFrameStrata("TOOLTIP")
    overlay:RegisterForClicks("AnyUp", "AnyDown")
    overlay:SetAttribute("type", "macro")
    overlay:SetScript("PostClick", function(self, button, down)
        if down then return end
        local owner = self.owner
        local click = owner and owner:GetScript("OnClick")
        if click then click(owner, button) end
    end)
    overlay:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
    overlay:SetScript("OnLeave", function(self)
        if GameTooltip then GameTooltip:Hide() end
        if not (InCombatLockdown and InCombatLockdown()) then self:Hide() end
    end)
    overlay:SetScript("OnUpdate", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        local owner = self.owner
        if not owner then return end
        -- a row of a list that scrolls may leave from under the mouse while it stays shown
        if not owner:IsVisible() or (self.strict and not (owner:IsMouseOver() or self:IsMouseOver())) then
            self:Hide()
        end
    end)
    overlay:SetScript("OnEvent", function(self) self:Hide() end)
    overlay:RegisterEvent("PLAYER_REGEN_DISABLED")
    overlay:Hide()
end

-- Lays the secure button over `btn`; only out of combat.
local function overlayOn(btn)
    if InCombatLockdown and InCombatLockdown() then return false end
    if not overlay then buildOverlay() end
    local x, y = btn:GetCenter()
    if not x then return false end
    overlay:SetScale(btn:GetEffectiveScale() / UIParent:GetEffectiveScale())
    overlay:ClearAllPoints()
    overlay:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    overlay:SetSize(btn:GetWidth(), btn:GetHeight())
    return true
end

function ns.TargetOver(btn, who, tip)
    if not who or who == "" or who == "?" then return false end
    if not overlayOn(btn) then return false end
    overlay:SetAttribute("type", "macro")
    overlay:SetAttribute("macrotext", "/targetexact " .. who)
    overlay.owner, overlay.who, overlay.tip, overlay.strict, overlay.act = btn, who, tip, false, nil
    overlay:Show()
    return true
end

-- The same button over a mark button of the Tactics page: its click sets a raid target icon
-- on the player's target or puts a floor marker (`act` of ns.MarkAction), which only a secure
-- click may do. It never shows in combat.
function ns.MarkOver(btn, act, tip)
    if type(act) ~= "table" or not act.marker then return false end
    if not overlayOn(btn) then return false end
    overlay:SetAttribute("type", act.type)
    overlay:SetAttribute("marker", act.marker)
    overlay:SetAttribute("action", act.action)
    overlay:SetAttribute("unit", act.unit)
    overlay.owner, overlay.who, overlay.tip, overlay.strict, overlay.act = btn, nil, tip, true, act
    overlay:Show()
    return true
end
function ns.TargetOverlay() return overlay end

-- Quests are cards: a status icon, the name, a status tag, the levels and the chain, and what
-- comes next (the earlier quest to do first, where to hand in). Headers and route stops stay short.
local HEAD_H, STOP_H, CARD_H, STEP_H, STEPS_MAX = 28, 40, 64, 16, 8
-- "Priest only" in the class colour, for a class quest (the list holds only the player's own).
function ns.ClassTag()
    local name, file = UnitClass("player")
    if not name then return "" end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file or ""]
    local text = L.CLASS_ONLY:format(name)
    return c and S.Hex({ c.r, c.g, c.b }) .. text .. "|r" or text
end

local STATUS = {
    log = { "Q_LOG", S.TAB.quests }, take = { "Q_TAKE", TI .. "INV_Misc_Note_01" },
    later = { "Q_LATER", ACT_ICON.later }, done = { "Q_DONE", TI .. "INV_Misc_Ribbon_01" },
    hidden = { "Q_HIDDEN", ACT_ICON.hide },
}
-- The steps of the quest's chain, under each other in its card (nil for a single quest).
function ns.CardSteps(item)
    if item.steps == nil then
        local chain = ns.Chain(item.quest.id)
        item.steps = #chain > 1 and chain or false
    end
    return item.steps or nil
end

local function rowHeight(item)
    if item.header then return HEAD_H end
    if item.stop then return STOP_H end
    local steps = ns.CardSteps(item)
    return CARD_H + (steps and (math.min(#steps, STEPS_MAX) * STEP_H + 4) or 0)
end

local STEP_ICON = { done = "Interface\\RaidFrame\\ReadyCheck-Ready", missing = "Interface\\RaidFrame\\ReadyCheck-NotReady",
                    active = "Interface\\RaidFrame\\ReadyCheck-Waiting" }

-- One line per step: its state, its number and name; this quest in the accent, the step to do
-- first in red. A longer chain ends in "+N" on the last line.
local function fillSteps(r, steps)
    for i = 1, STEPS_MAX do
        local line, st = r.steps[i], steps and steps[i]
        line:SetShown(st ~= nil)
        if st then
            local key = (st.done and "done") or (st.missing and "missing") or (st.active and "active")
            local mark = key and ("|T" .. STEP_ICON[key] .. ":12|t ") or (S.DOT_MARK .. "  ")
            local text = mark .. st.n .. ".  " .. st.name
            if i == STEPS_MAX and #steps > STEPS_MAX then text = text .. "  |cff888888+" .. (#steps - STEPS_MAX) .. "|r" end
            line:SetText(text)
            local c = S.TEXT
            if st.this then c = S.Accent() elseif st.missing then c = S.BAD elseif st.done then c = S.MUTED end
            line:SetTextColor(unpack(c))
        end
    end
end

local function makeRow(r)
    r.num = S.Text(r, 12, S.Accent())
    r.num:SetPoint("LEFT", 10, 0)
    r.num:SetWidth(18)
    r.badge = S.IconBox(r, 30)
    r.badge:SetPoint("LEFT", 10, 0)
    r.tag = S.Text(r, 12)
    r.tag:SetPoint("TOPRIGHT", -10, -9)
    r.tag:SetJustifyH("RIGHT")
    r.tag:SetWordWrap(false)
    r.text = S.Text(r, 12)
    r.text:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -3)
    r.sub:SetWordWrap(false)
    r.chain = S.Text(r, 12, S.FAINT)
    r.chain:SetPoint("TOPLEFT", r.sub, "BOTTOMLEFT", 0, -3)
    r.chain:SetWordWrap(false)
    r.steps = {}
    for i = 1, STEPS_MAX do
        local line = S.Text(r, 12)
        line:SetPoint("TOPLEFT", r.badge, "TOPRIGHT", 10, -(CARD_H - 12) - (i - 1) * STEP_H)
        line:SetPoint("RIGHT", -12, 0)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        line:Hide()
        r.steps[i] = line
    end
    r.rewards = {}
    for i = 1, REWARD_ICONS do
        local ic = S.IconBox(r, 20)
        ic:SetPoint("BOTTOMRIGHT", -10 - (REWARD_ICONS - i) * 24, 8)
        r.rewards[i] = ic
    end
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    if r.click.RegisterForClicks then r.click:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.click:SetScript("OnClick", onRowClick)
    r.click:SetScript("OnEnter", function(self) questTooltip(self, self:GetParent().item) end)
    r.click:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function setRewards(r, q)
    local shown = 0
    local rewards = q and ns.Rewards(q) or {}
    for i = 1, REWARD_ICONS do
        local ic, x = r.rewards[i], rewards[i]
        ic:SetShown(x ~= nil)
        if x then
            shown = i
            ic:SetIcon(x.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            ic:SetAlpha((x.name and not x.fits) and 0.35 or 1)
            S.SetBorder(ic, x.better and S.GOOD or S.BORDER)
        end
    end
    return shown
end

-- A plain row (a header or a route stop): no card, no badge, no tag.
local function plainRow(r)
    S.Fill(r, S.CLEAR)
    S.SetBorder(r, S.CLEAR)
    r.line:Show()
    r.badge:Hide()
    r.tag:SetText("")
    r.chain:SetText("")
    fillSteps(r, nil)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r.text, "RIGHT")
end

local function fillRow(r, item)
    r.item = item
    r.text:ClearAllPoints()
    r.num:SetText("")
    setRewards(r, nil)
    if item.header then
        plainRow(r)
        r.text:SetPoint("LEFT", 10, 0)
        r.text:SetPoint("RIGHT", -8, 0)
        r.text:SetTextColor(unpack((item.toggleHidden or item.toggleSet) and S.Accent() or S.GOLD_DIM))
        r.text:SetText(S.Upper(item.text))
        r.sub:SetText("")
        return
    end
    local stop = item.stop
    if stop then
        plainRow(r)
        r.text:SetPoint("TOPLEFT", 32, -5)
        r.text:SetPoint("RIGHT", -8, 0)
        r.num:SetText(item.n)
        r.text:SetTextColor(unpack(stop.entrance and S.Accent() or S.TEXT))
        if stop.inside then
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", 32, 0)
            r.text:SetPoint("RIGHT", -8, 0)
            r.text:SetText(L.INSIDE)
            r.sub:SetText("")
            return
        end
        if stop.entrance then
            r.text:SetText(L.ENTRANCE:format(stop.who))
            r.sub:SetText((stop.zone and (stop.zone .. S.DOT) or "") .. coords(stop) .. S.DOT .. L.STOP_PIN)
            return
        end
        r.text:SetText(stop.zone and L.WHERE:format(stop.who, stop.zone) or stop.who)
        local at = stop.here and L.STOP_HERE:format(coords(stop)) or L.STOP_AT:format(coords(stop))
        r.sub:SetText(at .. S.DOT .. L.STOP_PIN)
        return
    end
    -- A quest card.
    local q = item.quest
    local group = item.hidden and "hidden" or item.group
    local status = STATUS[group] or STATUS.take
    local faded = group == "later" or group == "hidden" or group == "done"
    S.Fill(r, S.RAISED)
    S.SetBorder(r, S.CARD_EDGE)
    r.line:Hide()
    local left = item.indent and 32 or 10
    r.badge:ClearAllPoints()
    r.badge:SetPoint("TOPLEFT", left, -10)
    r.badge:Show()
    r.badge:SetIcon(status[2])
    r.badge:SetAlpha(faded and 0.55 or 1)
    local tagColor = (group == "log" and S.Accent()) or (group == "take" and S.GOOD)
        or (group == "later" and S.WARN) or S.MUTED
    r.tag:SetText(S.Upper(L[status[1]]))
    r.tag:SetTextColor(unpack(tagColor))
    local icons = setRewards(r, q)
    r.text:SetPoint("TOPLEFT", r.badge, "TOPRIGHT", 10, 1)
    r.text:SetPoint("RIGHT", r.tag, "LEFT", -8, 0)
    local diff = ns.Difficulty(q.level, ns.level or 1)
    r.text:SetTextColor(unpack(faded and S.MUTED or S.TEXT))
    -- A chain is named by its last step in the dungeon; its steps under it show where it is.
    r.text:SetText(q.head and q.head.name or q.name)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -4)
    r.sub:SetPoint("RIGHT", -12 - icons * 24, 0)
    r.chain:SetPoint("RIGHT", -12 - icons * 24, 0)
    for _, line in ipairs(r.steps) do line:SetPoint("RIGHT", -12 - icons * 24, 0) end
    -- The quest's level in its colour, the level it opens at, the step of its chain.
    local parts = { S.Hex(ns.DiffColor(diff)) .. L.LEVEL:format(q.level) .. "|r" }
    if q.minLevel and q.minLevel > 0 then parts[2] = L.FROM_LEVEL:format(q.minLevel) end
    if q.class then parts[#parts + 1] = ns.ClassTag() end
    if q.steps and q.steps > 1 then parts[#parts + 1] = L.STEP:format(q.step, q.steps) end
    if group ~= "done" then parts[#parts + 1] = ns.XPText(q.id, ns.level) end
    r.sub:SetText(table.concat(parts, S.DOT))
    -- What comes next: the earlier quest first, where to hand in, how hard.
    local ahead = {}
    if group == "take" then
        ahead[1] = L["DIFF_" .. diff]
        -- Under a route stop the giver is the stop itself.
        local where = not item.indent and ns.Where(q) or ""
        if where ~= "" then ahead[2] = where end
    elseif group == "later" then
        ahead[1] = "» " .. (q.why == "WHY_LEVEL" and L.WHY_LEVEL:format(q.minLevel) or ns.NeedText(q.need))
    elseif group == "log" then
        if q.turnin and q.turnin.who ~= "" then ahead[1] = L.HAND_TO:format(q.turnin.who) end
        local others = ns.GroupOn(q.id)
        if #others > 0 then ahead[#ahead + 1] = L.ALSO:format(table.concat(others, ", ")) end
    end
    -- What it asks for now happens in the dungeon: the dungeon's icon and name first.
    local ins = (group == "take" or group == "log") and ns.selected and ns.Inside(ns.selected, q.id)
    if ins then
        local ready = C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(q.id) == true
        local now = (group == "take" and ins.take) or (group == "log" and ((ready and ins.turnin) or (not ready and ins.work)))
        if now then
            table.insert(ahead, 1, S.IconTag(ns.Icon(ns.selected)) .. " " .. S.Hex(S.Accent())
                .. L.INSIDE_OF:format(ns.dungeonName or "") .. "|r")
        end
    end
    r.chain:SetTextColor(unpack(group == "later" and S.WARN or S.FAINT))
    r.chain:SetText(table.concat(ahead, S.DOT))
    fillSteps(r, ns.CardSteps(item))
end

-- The dungeon's header: name, levels, bosses and quest counts, the keys, the entrance.
-- A plate in the dungeon's header: a text, with an icon before it or a thin bar after it.
local function headChip(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(26)
    S.Box(c, S.RAISED, S.CARD_EDGE, S.R_MD)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(14, 14)
    c.icon:SetPoint("LEFT", 8, 0)
    c.text = S.Text(c, 12, S.MUTED)
    c.text:SetWordWrap(false)
    c.bar = S.Progress(c, 4)
    c.bar:SetWidth(40)
    c.bar:SetPoint("RIGHT", -9, 0)
    function c:Set(text, icon, share)
        self.icon:SetShown(icon ~= nil)
        if icon then self.icon:SetTexture(icon) end
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", icon and 28 or 9, 0)
        self.text:SetText(text)
        self.bar:SetShown(share ~= nil)
        if share then self.bar:Set(share, S.GOOD) end
        self:SetWidth(math.floor(self.text:GetStringWidth() or 0) + (icon and 28 or 9) + (share and 58 or 9))
        self:Show()
    end
    -- The run as a chain of skulls, one per boss in order: bone for a boss that died in this
    -- run, dark for one that lives. Too many for the plate's room fall back to the numbers.
    c.skulls = {}
    function c:SetSkulls(list, dead)
        local n = #list
        local size = n <= 10 and 14 or 11
        if n == 0 or n > ns.SKULLS_MAX then
            self:Set("|T" .. SKULL .. ":13:13|t " .. S.Emph(dead .. "/" .. n))
        else
            self:Set("")
            for i = 1, n do
                local t = self.skulls[i]
                if not t then
                    t = self:CreateTexture(nil, "ARTWORK")
                    t:SetTexture(SKULL)
                    self.skulls[i] = t
                end
                t:SetSize(size, size)
                t:ClearAllPoints()
                t:SetPoint("LEFT", 8 + (i - 1) * (size + 1), 0)
                if t.SetDesaturated then t:SetDesaturated(not list[i]) end
                if list[i] then t:SetVertexColor(1, 0.93, 0.78, 1) else t:SetVertexColor(0.5, 0.45, 0.38, 0.4) end
                t:Show()
            end
            self:SetWidth(16 + n * (size + 1))
        end
        for i = (n > ns.SKULLS_MAX and 0 or n) + 1, #self.skulls do self.skulls[i]:Hide() end
        self.run = { dead, n }
    end
    c:SetScript("OnEnter", function(self)
        local r = rawget(self, "run")
        if not (r and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.HEAD_RUN:format(r[1], r[2]), S.GOLD[1], S.GOLD[2], S.GOLD[3])
        GameTooltip:AddLine(L.HEAD_RUN_D, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ns.ClothTag(c)
    return c
end
ns.SKULLS_MAX = 22

-- The header's plates: the bosses killed, the quests done (with what is in the log and to
-- take while there is room) and each key, from the right edge leftwards.
local KEY_ICON = TI .. "INV_Misc_Key_03"
local function fillHead(current, level)
    local c = counts[ns.selected] or { log = 0, take = 0, later = 0, done = 0 }
    setPortrait(head.icon, ns.selected or "")
    head.name:SetText(current and ns.DungeonName(current) or "")
    head.range:SetText(current and ns.LevelRange(current.min, current.max) or "")
    if current then head.range:SetTextColor(unpack(ns.DiffColor(ns.DungeonDifficulty(current, level)))) end
    for _, chip in ipairs(head.chips) do chip:Hide() end
    local shown = {}
    -- the bosses of this run as skulls (owner, 2026-12-01): the lifetime kills are on a boss's page
    local run, dead = ns.RunProgress(ns.selected)
    if #run > 0 then
        head.chips[1]:SetSkulls(run, dead)
        shown[#shown + 1] = head.chips[1]
    end
    local total = c.log + c.take + c.later + c.done
    local quests = total > 0 and S.Emph(L.HEAD_QUESTS:format(c.done, total)) or nil
    if quests then
        local more = quests
        if c.log > 0 then more = more .. S.DOT .. L.HEAD_LOG:format(c.log) end
        if c.take > 0 then more = more .. S.DOT .. L.HEAD_TAKE:format(c.take) end
        head.chips[2]:Set(more)
        shown[#shown + 1] = head.chips[2]
    end
    if ns.Get("keys") then
        for i, k in ipairs(ns.KeyState(ns.selected)) do
            local chip = head.chips[2 + i]
            if chip then
                chip:Set(S.Hex(k.have and S.GOOD or S.BAD) .. (k.have and k.name or L.CHECK_NO_KEY:format(k.name)) .. "|r",
                         k.have and ICON_OK or KEY_ICON)
                shown[#shown + 1] = chip
            end
        end
    end
    -- What does not fit beside the name goes: first the quest plate's extras, then the plate.
    local function width()
        local w = 0
        for _, chip in ipairs(shown) do w = w + chip:GetWidth() + 6 end
        return w
    end
    local room = (tonumber(head.body:GetWidth()) or 0)
    if room > 1 then
        room = room - 46 - (head.name:GetStringWidth() or 0) - 8 - (head.range:GetStringWidth() or 0) - 14
               - entranceBtn:GetWidth() - 8 - runBtn:GetWidth() - 6
        if quests and width() > room then head.chips[2]:Set(quests) end
        if quests and width() > room then
            head.chips[2]:Hide()
            for i, chip in ipairs(shown) do if chip == head.chips[2] then table.remove(shown, i) break end end
        end
    end
    local at = runBtn
    for i = #shown, 1, -1 do
        shown[i]:ClearAllPoints()
        shown[i]:SetPoint("RIGHT", at, "LEFT", at == runBtn and -8 or -6, 0)
        at = shown[i]
    end
    entranceBtn:SetEnabled(current ~= nil and current.entrance ~= nil)
end

-- The quests of the list for a filter, in the order the list shows them; ns.listIds keeps
-- that order for the arrows on a quest's page.
local function listItems(current, level)
    local items, ids = {}, {}
    local q = ns.Quests(ns.selected, level, search:GetText())
    local filter = ns.filter or "all"
    local function add(item)
        items[#items + 1] = item
        if item.quest then ids[#ids + 1] = item.quest.id end
    end
    local function section(key, group, quests)
        if #quests == 0 then return end
        add({ header = true, text = L[key]:format(#quests) })
        for _, x in ipairs(quests) do add({ quest = x, group = group }) end
    end
    if filter == "all" or filter == "log" then section("IN_LOG_N", "log", q.log) end
    if (filter == "all" or filter == "take") and (#q.take > 0 or current) then
        local route = ns.Route(q.take, ns.Here(), current)
        if #q.take > 0 then add({ header = true, text = L.TAKE_N:format(#q.take) }) end
        for n, stop in ipairs(route) do
            add({ stop = stop, n = n })
            for _, x in ipairs(stop.quests) do add({ quest = x, group = "take", indent = true }) end
        end
    end
    if filter == "all" then
        if ns.Get("hideLater") then
            if #q.later > 0 then add({ header = true, text = L.LATER_HIDDEN:format(#q.later) }) end
        else
            section("LATER_N", "later", q.later)
        end
        if #q.hidden > 0 then
            add({ header = true, toggleHidden = true, text = (showHidden and L.HIDDEN_OPEN or L.HIDDEN_N):format(#q.hidden) })
            if showHidden then
                for _, x in ipairs(q.hidden) do add({ quest = x, group = "hidden", hidden = true }) end
            end
        end
        -- The tier 0.5 set chain, only at the top level and folded until clicked.
        local set = q.set
        local n = set and (#set.log + #set.take + #set.later) or 0
        if n > 0 then
            add({ header = true, toggleSet = true, text = (ns.showSet and L.SET_OPEN or L.SET_N):format(n) })
            if ns.showSet then
                for _, g in ipairs({ "log", "take", "later" }) do
                    for _, x in ipairs(set[g]) do add({ quest = x, group = g }) end
                end
            end
        end
    end
    if filter == "done" then
        for _, x in ipairs(q.finished) do add({ quest = x, group = "done" }) end
        if #q.finished == 0 then add({ header = true, text = L.NO_DONE }) end
    end
    if #items == 0 then add({ header = true, text = L.NO_QUESTS }) end
    if filter == "take" and #q.take == 0 then items = { { header = true, text = L.NO_QUESTS } } end
    ns.listIds = ids
    ns.listItems = items
    ns.dungeonName = current and ns.DungeonName(current) or ""
    ns.takeCount = #q.take
    return items
end

-- Bosses and loot -----------------------------------------------------------------------------

local MAX_SPELLS = 6
local LOOT_ROW, HEAD_ROW = 38, 26
local STAR = "PetJournal-FavoritesIcon"
local WISH_ICON = "Interface\\Icons\\INV_Misc_Gem_Pearl_04"
local EMPTY_PIP = { 1, 0.93, 0.78, 0.13 }
-- "chest" shows only for a dungeon with a chest of its own (ns.HasChest).
local LOOT_FILTERS = { { "mobs", "F_MOBS", TI .. "INV_Misc_Bone_01" }, { "chest", "F_CHEST", TI .. "INV_Box_02" },
                       { "mine", "F_MINE", TI .. "INV_Chest_Chain_05" }, { "wish", "F_WISH", WISH_ICON } }

-- A plain coloured texture of a frame.
local function plain(f, layer, c)
    local t = f:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end
local function paint(t, c) t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end

-- The wishlist mark: the game's star where the client has it, else the pearl.
local function setStar(t)
    local has = C_Texture and C_Texture.GetAtlasInfo and t.SetAtlas and C_Texture.GetAtlasInfo(STAR)
    if has then t:SetAtlas(STAR) else t:SetTexture(WISH_ICON) end
end

-- An item's tooltip beside a row, with what is worn in that slot: the item pointed at always on
-- the left, the worn one (the game's "Equipped") to its right. The game picks the side by the
-- room on the screen, so the worn item could stand first and read as the one pointed at.
local function placeCompare()
    local tip = GameTooltip
    local owner = tip and tip.GetOwner and tip:GetOwner()
    if type(owner) ~= "table" or not rawget(owner, "gulliCompare") then return end
    local a, b = ShoppingTooltip1, ShoppingTooltip2
    a = a and a:IsShown() and a or nil
    b = a and b and b:IsShown() and b or nil
    local function num(v) return tonumber(v) or 0 end
    local worn = (a and num(a:GetWidth()) or 0) + (b and num(b:GetWidth()) or 0)
    local scale = num(tip.GetEffectiveScale and tip:GetEffectiveScale())
    local oscale = num(owner.GetEffectiveScale and owner:GetEffectiveScale())
    local screen = num(UIParent and UIParent.GetRight and UIParent:GetRight())
        * num(UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
    local right = num(owner.GetRight and owner:GetRight()) * oscale + (num(tip:GetWidth()) + worn + 4) * scale
    tip:ClearAllPoints()
    if screen > 0 and right > screen then
        -- no room to the right of the row: both stand to its left, in the same order
        tip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -(worn + 4), 0)
    else
        tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 4, 0)
    end
    if a then
        a:ClearAllPoints()
        a:SetPoint("TOPLEFT", tip, "TOPRIGHT", 0, 0)
    end
    if b then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", a, "TOPRIGHT", 0, 0)
    end
end
local compareHooked
-- Open the tooltip of an item for a row; ns.ItemTip for the tests.
local function itemTip(owner, id)
    if not (GameTooltip and id) then return false end
    rawset(owner, "gulliCompare", true)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) end
    return true
end
-- Show it, with the worn item beside it. The game lays the two out again when Shift goes down
-- or up, so the order is set after each of its own passes too.
local function showItemTip()
    GameTooltip:Show()
    if not compareHooked and hooksecurefunc and GameTooltip_ShowCompareItem then
        compareHooked = true
        hooksecurefunc("GameTooltip_ShowCompareItem", placeCompare)
    end
    if GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, GameTooltip) end
    placeCompare()
end
function ns.ItemTip(owner, id)
    if itemTip(owner, id) then showItemTip() end
end

-- The hover card of a loot line: the game's item tooltip, then where and how often it drops.
local function lootTooltip(owner, l)
    if not (l and itemTip(owner, l.item)) then return end
    GameTooltip:AddLine(" ")
    if l.zone then
        GameTooltip:AddLine(L.ZONE_DROP, 1, 0.82, 0)
    else
        local chance = l.pct > 0 and L.CHANCE:format(l.pct)
            or (l.seen and L.SEEN or L.CHANCE_NONE)
        GameTooltip:AddLine(l.boss .. ":  " .. chance, 1, 0.82, 0)
    end
    GameTooltip:AddLine(l.wish and L.WISH_REMOVE or L.WISH_ADD, 0.7, 0.7, 0.7)
    showItemTip()
end

-- A click on a loot line: Shift links it, Ctrl tries it on, the right button wishes it.
function ns.LootAction(l, button)
    if not l then return end
    local link = l.link or select(2, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(l.item))
    if IsShiftKeyDown and IsShiftKeyDown() and link and ChatEdit_InsertLink then
        ChatEdit_InsertLink(link)
    elseif IsControlKeyDown and IsControlKeyDown() and link and DressUpItemLink then
        DressUpItemLink(link)
    elseif button == "RightButton" then
        ns.SetWish(l.item, not l.wish)
    end
end
local function onLootClick(self, button) ns.LootAction(self:GetParent().loot, button) end

local BAR_W = 44
local function makeLoot(r)
    r.head = S.Text(r, 12, S.MUTED, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 6, 5)
    r.head:SetPoint("RIGHT", -6, 0)
    r.head:SetWordWrap(false)
    r.icon = S.IconBox(r, 24)
    r.icon:SetPoint("LEFT", 6, 0)
    r.wish = CreateFrame("Button", nil, r)
    r.wish:SetSize(22, 22)
    r.wish:SetPoint("RIGHT", -6, 0)
    r.wish.tex = r.wish:CreateTexture(nil, "ARTWORK")
    r.wish.tex:SetPoint("CENTER")
    r.wish.tex:SetSize(18, 18)
    setStar(r.wish.tex)
    r.wish:SetScript("OnClick", function(self)
        local l = self:GetParent().loot
        if l then ns.SetWish(l.item, not l.wish) end
    end)
    r.wish:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self:GetParent().loot and self:GetParent().loot.wish and L.WISH_REMOVE or L.WISH_ADD)
            GameTooltip:Show()
        end
    end)
    r.wish:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- The chance: the number, and a thin bar under it filled by that share.
    r.pct = S.Text(r, 12, nil, nil, "bold")
    r.pct:SetPoint("RIGHT", r.wish, "LEFT", -10, 4)
    r.pct:SetJustifyH("RIGHT")
    r.pct:SetWordWrap(false)
    r.track = plain(r, "ARTWORK", EMPTY_PIP)
    r.track:SetSize(BAR_W, 3)
    r.track:SetPoint("TOPRIGHT", r.pct, "BOTTOMRIGHT", 0, -3)
    r.fill = plain(r, "OVERLAY", S.Accent())
    r.fill:SetHeight(3)
    r.fill:SetPoint("LEFT", r.track, "LEFT")
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
    r.name:SetPoint("RIGHT", r.pct, "LEFT", -8, 0)
    r.name:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r.pct, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetPoint("TOPLEFT")
    r.click:SetPoint("BOTTOMRIGHT", r.wish, "BOTTOMLEFT", -4, -6)
    if r.click.RegisterForClicks then r.click:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.click:SetScript("OnClick", onLootClick)
    -- the row under the mouse lights up a little
    r.hover = plain(r, "BACKGROUND", { 1, 0.93, 0.78, 0.06 })
    r.hover:SetPoint("TOPLEFT", 0, -1)
    r.hover:SetPoint("BOTTOMRIGHT", 0, 1)
    r.hover:Hide()
    r.click:SetScript("OnEnter", function(self)
        self:GetParent().hover:Show()
        lootTooltip(self, self:GetParent().loot)
    end)
    r.click:SetScript("OnLeave", function(self)
        self:GetParent().hover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-- The ring of an item's icon in its quality's colour (green and better; a plain one keeps the ring).
local function qualityRing(q)
    if (q or 0) < 2 then return S.RING end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.r then return { c.r, c.g, c.b, 1 } end
    return S.QUALITY[q] or S.RING
end
ns.QualityRing = qualityRing

-- The slot or kind of an item, in the game's own words.
local function slotText(l)
    local loc = l.equipLoc
    if loc and loc ~= "" and _G[loc] then return _G[loc] end
    return ""
end

-- A chance under this is told quietly: the eye finds what really drops.
local LOW_PCT = 15

local function fillLoot(r, item)
    local header = item.header == true
    r.head:SetShown(header)
    r.icon:SetShown(not header); r.wish:SetShown(not header); r.click:SetShown(not header)
    r.name:SetShown(not header); r.sub:SetShown(not header); r.pct:SetShown(not header)
    r.line:SetShown(not header)
    if header then
        r.loot = nil
        r.track:Hide(); r.fill:Hide()
        -- a note wraps from the top of its row in the quiet colour, a head sits on its line
        r.head:ClearAllPoints()
        if item.note then
            r.head:SetPoint("TOPLEFT", 6, -6)
            r.head:SetPoint("RIGHT", -6, 0)
            r.head:SetJustifyV("TOP")
            S.SetFont(r.head, 12, nil, "body")
        else
            r.head:SetPoint("BOTTOMLEFT", 6, 5)
            r.head:SetPoint("RIGHT", -6, 0)
            S.SetFont(r.head, 12, nil, "bold")
        end
        r.head:SetWordWrap(item.note == true)
        r.head:SetText(item.text)
        return
    end
    local l = item.loot
    r.loot = l
    local mine = l.fits ~= false
    r.icon:SetIcon(l.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.icon:SetAlpha(mine and 1 or 0.4)
    r.icon:SetGlow(qualityRing(l.quality))
    r.hover:Hide()
    r.name:SetText((S.QualityHex(l.quality or 1)) .. (l.name or "...") .. "|r")
    r.name:SetAlpha(mine and 1 or 0.55)
    r.sub:SetAlpha(mine and 1 or 0.7)
    local sub = {}
    local slot = slotText(l)
    if slot ~= "" then sub[#sub + 1] = slot end
    if l.zone then sub[#sub + 1] = L.ZONE_DROP end
    if l.better then sub[#sub + 1] = S.Hex(S.GOOD) .. L.BETTER .. "|r"
    elseif not mine then sub[#sub + 1] = L.NOT_FOR_YOU end
    if l.seen then sub[#sub + 1] = S.Hex(S.Accent()) .. L.SEEN .. "|r" end
    r.sub:SetText(table.concat(sub, S.DOT))
    local bar = not l.zone and l.pct > 0
    r.track:SetShown(bar); r.fill:SetShown(bar)
    r.pct:ClearAllPoints()
    r.pct:SetPoint("RIGHT", r.wish, "LEFT", -10, bar and 4 or 0)
    if bar then
        local c = l.pct < LOW_PCT and S.FAINT or S.Accent()
        r.pct:SetText(L.CHANCE:format(l.pct))
        r.pct:SetTextColor(unpack(c))
        paint(r.fill, c)
        r.fill:SetWidth(math.max(2, BAR_W * math.min(l.pct, 100) / 100))
    else
        r.pct:SetText(l.zone and L.RARE_DROP or "-")
        r.pct:SetTextColor(unpack(S.FAINT))
    end
    r.wish.tex:SetDesaturated(not l.wish)
    r.wish:SetAlpha(l.wish and 1 or 0.45)
end
local function lootHeight(item)
    -- the row that says how a chest is opened: three lines of small text
    if item.note then return 52 end
    return item.header and HEAD_ROW or LOOT_ROW
end

-- The Loot grid (owner's request of 2026-12-12, after Atlas Treasury): blocks in LOOT_COLS
-- columns, rows of one line. The mobs' loot is a block per kind (ns.LootBlocks "kind"), a
-- recipe a block per profession that shows RECIPE_ROWS rows and scrolls by itself; the bosses'
-- loot a block per boss. The whole sheet scrolls when the blocks are taller than the page.
do
    local LOOT_COLS, G_HEAD, G_ROW, G_GAP, RECIPE_ROWS, G_STEP, RIGHT_MAX = 3, 22, 20, 8, 8, 40, 96
    local KIND_ICON = { weapon = "INV_Sword_39", plate = "INV_Chest_Plate01", mail = "INV_Chest_Chain_05",
                        leather = "INV_Chest_Leather_09", cloth = "INV_Chest_Cloth_17", gear = "INV_Jewelry_Necklace_07",
                        token = "INV_Misc_Bone_HumanSkull_01", mat = "INV_Misc_Gem_Ruby_01", other = "INV_Misc_Note_01",
                        recipe = "INV_Scroll_03" }
    -- the recipe subclasses' professions
    local PROF_ICON = { [1] = "INV_Misc_ArmorKit_17", [2] = "Trade_Tailoring", [3] = "Trade_Engineering",
                        [4] = "Trade_BlackSmithing", [5] = "INV_Misc_Food_15", [6] = "Trade_Alchemy",
                        [7] = "Spell_Holy_SealOfSacrifice", [8] = "Trade_Engraving", [9] = "Trade_Fishing",
                        [10] = "INV_Misc_Gem_01" }
    ns.LOOT_KIND_ICON, ns.LOOT_PROF_ICON = KIND_ICON, PROF_ICON

    local function subclassName(class, sub)
        local f = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo
        local ok, name = pcall(f or error, class, sub)
        return ok and type(name) == "string" and name ~= "" and name or nil
    end
    -- A block's title: the kind in our words, a recipe block its profession in the game's.
    function ns.LootBlockTitle(b)
        if b.kind == "recipe" then return subclassName(9, b.prof or 0) or L.LK_RECIPE end
        if b.kind then return L["LK_" .. b.kind:upper()] end
        local l = b.l
        return (l.zone and L.MOBS) or (l.chest and L["CHEST_" .. l.chest])
            or (l.rare and (L.RARE .. S.DOT .. l.boss))
            or (l.off and (ns.OffTag(l.off) .. S.DOT .. l.boss)) or ((l.bossN or "") .. S.DOT .. (l.boss or ""))
    end
    -- The short word at a mobs' row's right: a weapon's kind, a piece's slot.
    local function rowRight(l, kind)
        if kind == "weapon" then return subclassName(2, l.subclassID) or slotText(l) end
        if kind == "plate" or kind == "mail" or kind == "leather" or kind == "cloth" or kind == "gear" then
            return slotText(l)
        end
        return ""
    end
    -- How many rows a block shows.
    local function shownRows(b) return b.kind == "recipe" and math.min(#b.lines, RECIPE_ROWS) or #b.lines end
    local function blockHeight(b) return G_HEAD + shownRows(b) * G_ROW + 2 end

    local function newCell(box)
        local c = CreateFrame("Button", nil, box.rows)
        c:SetHeight(G_ROW)
        if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        c.icon = S.IconBox(c, 16)
        c.icon:SetPoint("LEFT", 4, 0)
        c.star = CreateFrame("Button", nil, c)
        c.star:SetSize(16, 16)
        c.star:SetPoint("RIGHT", -3, 0)
        c.star.tex = c.star:CreateTexture(nil, "ARTWORK")
        c.star.tex:SetPoint("CENTER")
        c.star.tex:SetSize(12, 12)
        setStar(c.star.tex)
        c.star:SetScript("OnClick", function(self)
            local l = self:GetParent().loot
            if l then ns.SetWish(l.item, not l.wish) end
        end)
        c.pct = S.Text(c, 12, nil, nil, "bold")
        c.pct:SetPoint("RIGHT", c.star, "LEFT", -4, 1)
        c.pct:SetJustifyH("RIGHT")
        c.pct:SetWordWrap(false)
        c.track = plain(c, "ARTWORK", EMPTY_PIP)
        c.track:SetSize(30, 2)
        c.track:SetPoint("TOPRIGHT", c.pct, "BOTTOMRIGHT", 0, -1)
        c.fill = plain(c, "OVERLAY", S.Accent())
        c.fill:SetHeight(2)
        c.fill:SetPoint("LEFT", c.track, "LEFT")
        c.right = S.Text(c, 12, S.MUTED)
        c.right:SetPoint("RIGHT", c.star, "LEFT", -4, 0)
        c.right:SetJustifyH("RIGHT")
        c.right:SetWordWrap(false)
        c.name = S.Text(c, 12)
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
        c.name:SetWordWrap(false)
        c.hover = plain(c, "BACKGROUND", { 1, 0.93, 0.78, 0.06 })
        c.hover:SetAllPoints()
        c.hover:Hide()
        c.line = plain(c, "BACKGROUND", { 1, 0.925, 0.784, 0.04 })
        c.line:SetHeight(1)
        c.line:SetPoint("TOPLEFT", 4, 0)
        c.line:SetPoint("TOPRIGHT", -4, 0)
        c:SetScript("OnClick", function(self, button) ns.LootAction(self.loot, button) end)
        c:SetScript("OnEnter", function(self)
            self.hover:Show()
            lootTooltip(self, self.loot)
        end)
        c:SetScript("OnLeave", function(self)
            self.hover:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        return c
    end

    local function fillCell(c, l, b, first)
        c.loot = l
        local mine = l.fits ~= false
        c.icon:SetIcon(l.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        c.icon:SetGlow(qualityRing(l.quality))
        c.icon:SetAlpha(mine and 1 or 0.4)
        local name = l.name or "..."
        if b.kind == "recipe" then name = ns.RecipeShort(name) end
        c.name:SetText(S.QualityHex(l.quality or 1) .. name .. "|r")
        c.name:SetAlpha(mine and 1 or 0.55)
        c.line:SetShown(not first)
        c.hover:Hide()
        local boss = b.kind == nil
        local bar = boss and not l.zone and (l.pct or 0) > 0
        c.track:SetShown(bar); c.fill:SetShown(bar)
        c.pct:SetShown(boss); c.right:SetShown(not boss)
        local edge
        if boss then
            if bar then
                local col = l.pct < LOW_PCT and S.FAINT or S.Accent()
                c.pct:SetText(L.CHANCE:format(l.pct))
                c.pct:SetTextColor(unpack(col))
                paint(c.fill, col)
                c.fill:SetWidth(math.max(2, 30 * math.min(l.pct, 100) / 100))
            else
                c.pct:SetText("-")
                c.pct:SetTextColor(unpack(S.FAINT))
            end
            edge = c.pct
        else
            local r = rowRight(l, b.kind)
            c.right:SetText(r)
            -- a long kind ("Two-Handed Maces") leaves the name its room
            c.right:SetWidth(0)
            if (tonumber(c.right:GetStringWidth()) or 0) > RIGHT_MAX then c.right:SetWidth(RIGHT_MAX) end
            edge = r ~= "" and c.right or c.star
        end
        c.name:ClearAllPoints()
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
        c.name:SetPoint("RIGHT", edge, "LEFT", -6, 0)
        c.star.tex:SetDesaturated(not l.wish)
        c.star:SetAlpha(l.wish and 1 or 0.4)
        c:Show()
    end

    local function newBox(g)
        local f = CreateFrame("Frame", nil, g.sheet)
        S.Box(f, S.SURFACE, S.LINE, S.R_LG)
        f.headBg = plain(f, "BORDER", { 1, 0.925, 0.784, 0.05 })
        f.headBg:SetPoint("TOPLEFT", 1, -1)
        f.headBg:SetPoint("TOPRIGHT", -1, -1)
        f.headBg:SetHeight(G_HEAD - 1)
        f.icon = S.IconBox(f, 16)
        f.icon:SetPoint("TOPLEFT", 4, -3)
        f.count = S.Text(f, 12, S.FAINT)
        f.count:SetPoint("TOPRIGHT", -7, -5)
        f.count:SetJustifyH("RIGHT")
        f.count:SetWordWrap(false)
        f.title = S.Text(f, 12, S.GOLD_DIM, nil, "bold")
        f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 5, -2)
        f.title:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
        f.title:SetWordWrap(false)
        -- the rows lie in a window of their own, which a recipe block scrolls
        f.rows = CreateFrame("Frame", nil, f)
        if f.rows.SetClipsChildren then f.rows:SetClipsChildren(true) end
        f.rows:SetPoint("TOPLEFT", 0, -G_HEAD)
        f.rows:SetPoint("BOTTOMRIGHT", 0, 1)
        f.bar = plain(f, "OVERLAY", { 1, 0.925, 0.784, 0.08 })
        f.bar:SetWidth(3)
        f.thumb = plain(f, "OVERLAY", S.FILL)
        f.thumb:SetWidth(3)
        f.cells = {}
        f.offset = 0
        function f:Paint()
            local b = self.block
            local n = shownRows(b)
            for i = 1, #self.cells do self.cells[i]:Hide() end
            for i = 1, n do
                local l = b.lines[i + self.offset]
                if l then
                    local c = self.cells[i]
                    if not c then
                        c = newCell(self)
                        self.cells[i] = c
                    end
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", self.rows, "TOPLEFT", 0, -(i - 1) * G_ROW)
                    c:SetPoint("RIGHT", self.rows, "RIGHT", n < #b.lines and -5 or 0, 0)
                    fillCell(c, l, b, i == 1)
                end
            end
            local more = n < #b.lines
            self.bar:SetShown(more); self.thumb:SetShown(more)
            if more then
                local view = n * G_ROW - 4
                self.bar:ClearAllPoints()
                self.bar:SetPoint("TOPRIGHT", -2, -(G_HEAD + 2))
                self.bar:SetHeight(view)
                local th = math.max(12, math.floor(view * n / #b.lines))
                self.thumb:SetHeight(th)
                self.thumb:ClearAllPoints()
                self.thumb:SetPoint("TOPRIGHT", -2, -(G_HEAD + 2 + math.floor((view - th) * self.offset / (#b.lines - n))))
            end
        end
        -- the wheel over a block that holds more than it shows scrolls that block, else the sheet
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(self, delta)
            local b = self.block
            local max = b and (#b.lines - shownRows(b)) or 0
            local to = math.max(0, math.min(max, self.offset - delta * 2))
            if max > 0 and to ~= self.offset then
                self.offset = to
                self:Paint()
            else
                g:Scroll(g.offset - delta * G_STEP)
            end
        end)
        return f
    end

    local function fillBox(f, b, killed)
        f.block = b
        f.offset = 0
        local icon = b.kind == "recipe" and (PROF_ICON[b.prof] or KIND_ICON.recipe) or KIND_ICON[b.kind]
        if not b.kind then
            local l = b.l
            icon = (l.zone and "INV_Misc_Bone_01") or (l.chest and "INV_Box_02") or nil
        end
        -- a boss's block names it alone: its number leads the title
        f.icon:SetShown(icon ~= nil)
        if icon then f.icon:SetIcon(TI .. icon) end
        f.title:ClearAllPoints()
        if icon then f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 5, -2)
        else f.title:SetPoint("TOPLEFT", 8, -5) end
        f.title:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
        local title = ns.LootBlockTitle(b) or ""
        f.title:SetText(b.kind and S.Upper(title) or title)
        f.title:SetTextColor(unpack(b.kind and S.GOLD_DIM or (killed and S.FAINT or S.GOLD)))
        f.count:SetText(tostring(#b.lines))
        f:SetAlpha(killed and 0.6 or 1)
        f:Paint()
        f:Show()
    end

    function ns.BuildLootGrid(parent)
        local g = CreateFrame("Frame", nil, parent)
        if g.SetClipsChildren then g:SetClipsChildren(true) end
        g.sheet = CreateFrame("Frame", nil, g)
        g.sheet:SetPoint("TOPLEFT")
        g.sheet:SetSize(1, 1)
        g.boxes, g.offset, g.total = {}, 0, 0
        g.bar = plain(parent, "OVERLAY", { 1, 0.925, 0.784, 0.06 })
        g.bar:SetWidth(4)
        g.bar:SetPoint("TOPRIGHT", g, "TOPRIGHT", 7, 0)
        g.bar:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 7, 0)
        g.thumb = plain(parent, "OVERLAY", S.FILL)
        g.thumb:SetWidth(4)
        function g:ViewH()
            local h = tonumber(self:GetHeight()) or 0
            return h > 50 and h or 420
        end
        function g:Width()
            local w = tonumber(self:GetWidth()) or 0
            return w > 100 and w or (S.WIDE_W - 2 * S.PAD - 10)
        end
        function g:Scroll(to)
            local view = self:ViewH()
            local max = math.max(0, self.total - view)
            self.offset = math.max(0, math.min(max, math.floor(to + 0.5)))
            self.sheet:ClearAllPoints()
            self.sheet:SetPoint("TOPLEFT", self, "TOPLEFT", 0, self.offset)
            self.bar:SetShown(max > 0); self.thumb:SetShown(max > 0)
            if max > 0 then
                local th = math.max(24, math.floor(view * view / self.total))
                self.thumb:SetHeight(th)
                self.thumb:ClearAllPoints()
                self.thumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", 7, -math.floor((view - th) * self.offset / max))
            end
        end
        g:EnableMouseWheel(true)
        g:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * G_STEP) end)
        -- blocks from ns.LootBlocks; keep: stay where the sheet was scrolled to
        function g:SetBlocks(blocks, keep)
            local w = self:Width()
            local colW = math.floor((w - G_GAP * (LOOT_COLS - 1)) / LOOT_COLS)
            self.total = ns.LootColumns(blocks, LOOT_COLS, blockHeight, G_GAP)
            self.sheet:SetSize(w, math.max(1, self.total))
            for i, b in ipairs(blocks) do
                local f = self.boxes[i]
                if not f then
                    f = newBox(self)
                    self.boxes[i] = f
                end
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", self.sheet, "TOPLEFT", (b.col - 1) * (colW + G_GAP), -b.y)
                f:SetSize(colW, blockHeight(b))
                local killed = not b.kind and b.l.npc and not b.l.zone and not b.l.chest
                    and ns.RunKilled and ns.RunKilled(ns.selected, b.l.npc)
                fillBox(f, b, killed)
            end
            for i = #blocks + 1, #self.boxes do self.boxes[i]:Hide() end
            self.count = #blocks
            self:Scroll(keep and self.offset or 0)
        end
        return g
    end
    ns.LOOT_COLS, ns.RECIPE_ROWS = LOOT_COLS, RECIPE_ROWS
    ns.LootRowRight = rowRight
end

-- The loot under a boss (owner's pick of 2026-12-16, ns.BossLoot): at the left what the class
-- can use, rows of one line, the most wanted first; at the right the rest by kind, all in sight:
-- rows while they fit, else round icons, the one under the mouse named on the line below them.
do
local BL = { HEAD = 22, ROW = 20, ROWS = 9, HINT = 24, LEFT = 0.58, LABEL = 80, W = 516 }
ns.BOSS_LOOT_ROWS = BL.ROWS
function ns.BossLootHeight() return BL.HEAD + BL.ROWS * BL.ROW end

function ns.BuildBossLoot(body)
    local g = CreateFrame("Frame", nil, body)
    g:SetAllPoints()
    g.rows, g.heads, g.cells, g.tiles, g.labels = {}, {}, {}, {}, {}
    g.offset = 0
    g.left = CreateFrame("Frame", nil, g)
    g.left:SetPoint("TOPLEFT")
    g.left:SetPoint("BOTTOMLEFT")
    if g.left.SetClipsChildren then g.left:SetClipsChildren(true) end
    g.right = CreateFrame("Frame", nil, g)
    g.right:SetPoint("TOPRIGHT")
    g.right:SetPoint("BOTTOMRIGHT")
    if g.right.SetClipsChildren then g.right:SetClipsChildren(true) end
    g.split = plain(g, "ARTWORK", S.LINE)
    g.split:SetWidth(1)
    g.empty = S.Text(g, 12, S.MUTED)
    g.empty:SetPoint("TOPLEFT", 6, -6)
    g.empty:SetPoint("RIGHT", -6, 0)
    g.bar = plain(g.left, "OVERLAY", { 1, 0.925, 0.784, 0.08 })
    g.bar:SetWidth(3)
    g.thumb = plain(g.left, "OVERLAY", S.FILL)
    g.thumb:SetWidth(3)

    local function newHead(parent)
        local h = CreateFrame("Frame", nil, parent)
        h:SetHeight(BL.HEAD)
        h.bg = plain(h, "BACKGROUND", { 1, 0.925, 0.784, 0.05 })
        h.bg:SetPoint("TOPLEFT", 0, -1)
        h.bg:SetPoint("BOTTOMRIGHT", 0, 1)
        h.icon = S.IconBox(h, 16)
        h.icon:SetPoint("LEFT", 4, 0)
        h.note = S.Text(h, 12, S.FAINT)
        h.note:SetPoint("RIGHT", -6, 0)
        h.note:SetJustifyH("RIGHT")
        h.note:SetWordWrap(false)
        h.title = S.Text(h, 12, S.GOLD_DIM, nil, "bold")
        h.title:SetPoint("LEFT", h.icon, "RIGHT", 5, 0)
        h.title:SetPoint("RIGHT", h.note, "LEFT", -6, 0)
        h.title:SetWordWrap(false)
        return h
    end
    local function setHead(h, icon, title, count, note)
        h.icon:SetIcon(icon)
        h.title:SetText(S.Upper(title) .. (count and ("  " .. S.Hex(S.FAINT) .. count .. "|r") or ""))
        h.note:SetText(note or "")
        h:Show()
    end

    -- one line: icon, name, a green word for an upgrade, the slot, the chance, the star
    local function newRow(parent)
        local c = CreateFrame("Button", nil, parent)
        c:SetHeight(BL.ROW)
        if c.RegisterForClicks then c:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        c.icon = S.IconBox(c, 16)
        c.icon:SetPoint("LEFT", 4, 0)
        c.star = CreateFrame("Button", nil, c)
        c.star:SetSize(16, 16)
        c.star:SetPoint("RIGHT", -3, 0)
        c.star.tex = c.star:CreateTexture(nil, "ARTWORK")
        c.star.tex:SetPoint("CENTER")
        c.star.tex:SetSize(12, 12)
        setStar(c.star.tex)
        c.star:SetScript("OnClick", function(self)
            local l = self:GetParent().loot
            if l then ns.SetWish(l.item, not l.wish) end
        end)
        c.pct = S.Text(c, 12, nil, nil, "bold")
        c.pct:SetPoint("RIGHT", c.star, "LEFT", -4, 1)
        c.pct:SetWidth(44)
        c.pct:SetJustifyH("RIGHT")
        c.pct:SetWordWrap(false)
        c.track = plain(c, "ARTWORK", EMPTY_PIP)
        c.track:SetSize(30, 2)
        c.track:SetPoint("TOPRIGHT", c.pct, "BOTTOMRIGHT", 0, -1)
        c.fill = plain(c, "OVERLAY", S.Accent())
        c.fill:SetHeight(2)
        c.fill:SetPoint("LEFT", c.track, "LEFT")
        c.slot = S.Text(c, 12, S.MUTED)
        c.slot:SetPoint("RIGHT", c.pct, "LEFT", -6, -1)
        c.slot:SetJustifyH("RIGHT")
        c.slot:SetWordWrap(false)
        c.name = S.Text(c, 12)
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
        c.name:SetPoint("RIGHT", c.slot, "LEFT", -6, 0)
        c.name:SetWordWrap(false)
        c.hover = plain(c, "BACKGROUND", { 1, 0.93, 0.78, 0.06 })
        c.hover:SetAllPoints()
        c.hover:Hide()
        c.line = plain(c, "BACKGROUND", { 1, 0.925, 0.784, 0.04 })
        c.line:SetHeight(1)
        c.line:SetPoint("TOPLEFT", 4, 0)
        c.line:SetPoint("TOPRIGHT", -4, 0)
        c:SetScript("OnClick", function(self, button) ns.LootAction(self.loot, button) end)
        c:SetScript("OnEnter", function(self)
            self.hover:Show()
            lootTooltip(self, self.loot)
        end)
        c:SetScript("OnLeave", function(self)
            self.hover:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        return c
    end
    -- the long name of the jewelry block has a short one for this narrow column
    local function kindTitle(b) return b.kind == "gear" and L.BL_GEAR or ns.LootBlockTitle(b) end
    local function slotOf(l)
        local right = ns.LootRowRight and ns.LootRowRight(l, (ns.LootKind(l))) or ""
        return right ~= "" and right or slotText(l)
    end
    local function chance(l)
        local bar = not l.zone and (tonumber(l.pct) or 0) > 0
        if not bar then return "-", S.FAINT, false end
        return L.CHANCE:format(l.pct), l.pct < LOW_PCT and S.FAINT or S.Accent(), true
    end
    local function fillRow(c, l, first, mine)
        c.loot = l
        c.icon:SetIcon(l.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        c.icon:SetGlow(qualityRing(l.quality))
        c.icon:SetAlpha(mine and 1 or 0.55)
        c.name:SetText(S.QualityHex(l.quality or 1) .. (l.name or "...") .. "|r")
        c.name:SetAlpha(mine and 1 or 0.7)
        local slot = slotOf(l)
        if l.better then slot = S.Hex(S.GOOD) .. L.BL_BIS .. "|r" .. (slot ~= "" and ("  " .. slot) or "") end
        c.slot:SetText(slot)
        local text, col, bar = chance(l)
        c.pct:SetText(text)
        c.pct:SetTextColor(unpack(col))
        c.track:SetShown(bar); c.fill:SetShown(bar)
        if bar then
            paint(c.fill, col)
            c.fill:SetWidth(math.max(2, 30 * math.min(l.pct, 100) / 100))
        end
        c.star.tex:SetDesaturated(not l.wish)
        c.star:SetAlpha(l.wish and 1 or 0.4)
        c.line:SetShown(not first)
        c.hover:Hide()
        c:Show()
    end

    -- the line under the tiles: the item under the mouse, else what the tiles are
    local hint = CreateFrame("Frame", nil, g.right)
    hint:SetHeight(BL.HINT)
    hint:SetPoint("BOTTOMLEFT")
    hint:SetPoint("BOTTOMRIGHT")
    hint.bg = plain(hint, "BACKGROUND", { 1, 0.925, 0.784, 0.05 })
    hint.bg:SetAllPoints()
    hint.icon = S.IconBox(hint, 16)
    hint.icon:SetPoint("LEFT", 6, 0)
    hint.pct = S.Text(hint, 12, nil, nil, "bold")
    hint.pct:SetPoint("RIGHT", -8, 0)
    hint.pct:SetJustifyH("RIGHT")
    hint.pct:SetWordWrap(false)
    hint.slot = S.Text(hint, 12, S.MUTED)
    hint.slot:SetPoint("RIGHT", hint.pct, "LEFT", -6, 0)
    hint.slot:SetJustifyH("RIGHT")
    hint.slot:SetWordWrap(false)
    hint.name = S.Text(hint, 12, S.MUTED)
    hint.name:SetWordWrap(false)
    g.hint = hint
    function g:Hint(l)
        self.hinted = l
        hint.icon:SetShown(l ~= nil)
        hint.name:ClearAllPoints()
        if not l then
            hint.name:SetPoint("LEFT", 8, 0)
            hint.name:SetPoint("RIGHT", -8, 0)
            hint.name:SetText(L.BL_HINT)
            hint.slot:SetText(""); hint.pct:SetText("")
            return
        end
        hint.icon:SetIcon(l.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        hint.icon:SetGlow(qualityRing(l.quality))
        local text, col = chance(l)
        hint.pct:SetText(text)
        hint.pct:SetTextColor(unpack(col))
        hint.slot:SetText(slotOf(l))
        hint.name:SetPoint("LEFT", hint.icon, "RIGHT", 5, 0)
        hint.name:SetPoint("RIGHT", hint.slot, "LEFT", -6, 0)
        hint.name:SetText(S.QualityHex(l.quality or 1) .. (l.name or "...") .. "|r")
    end

    local function newTile()
        local t = CreateFrame("Button", nil, g.right)
        if t.RegisterForClicks then t:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        -- an icon box keeps the size it was made with: one per tile size, made when needed
        t.sized = {}
        function t:Icon(size)
            for _, box in pairs(self.sized) do box:Hide() end
            local box = self.sized[size]
            if not box then
                box = S.IconBox(self, size)
                box:SetPoint("CENTER")
                self.sized[size] = box
            end
            box:Show()
            self.icon = box
            self.mark:SetFrameLevel((tonumber(box:GetFrameLevel()) or 1) + 2)
            return box
        end
        t.mark = CreateFrame("Frame", nil, t)
        t.mark:SetSize(11, 11)
        t.mark:SetPoint("TOPRIGHT", 2, 2)
        t.star = t.mark:CreateTexture(nil, "OVERLAY")
        t.star:SetAllPoints()
        setStar(t.star)
        t:SetScript("OnClick", function(self, button) ns.LootAction(self.loot, button) end)
        t:SetScript("OnEnter", function(self)
            g:Hint(self.loot)
            lootTooltip(self, self.loot)
        end)
        t:SetScript("OnLeave", function()
            g:Hint(nil)
            if GameTooltip then GameTooltip:Hide() end
        end)
        return t
    end

    function g:Width()
        local w = tonumber(self:GetWidth()) or 0
        return w > 100 and w or BL.W
    end
    function g:ViewH()
        local h = tonumber(self:GetHeight()) or 0
        return h > 50 and h or ns.BossLootHeight()
    end

    -- the left list: its head, then as many rows as fit; the wheel moves it by a row
    function g:PaintMine()
        local mine = self.mine
        local fit = math.max(1, math.floor((self:ViewH() - BL.HEAD) / BL.ROW))
        local max = math.max(0, #mine - fit)
        self.offset = math.max(0, math.min(max, self.offset))
        for i = 1, #self.rows do self.rows[i]:Hide() end
        for i = 1, math.min(fit, #mine) do
            local c = self.rows[i]
            if not c then
                c = newRow(self.left)
                self.rows[i] = c
            end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self.left, "TOPLEFT", 0, -(BL.HEAD + (i - 1) * BL.ROW))
            c:SetPoint("RIGHT", self.left, "RIGHT", max > 0 and -6 or 0, 0)
            fillRow(c, mine[i + self.offset], i == 1, true)
        end
        self.bar:SetShown(max > 0); self.thumb:SetShown(max > 0)
        if max > 0 then
            local view = fit * BL.ROW - 4
            self.bar:ClearAllPoints()
            self.bar:SetPoint("TOPRIGHT", -1, -(BL.HEAD + 2))
            self.bar:SetHeight(view)
            local th = math.max(12, math.floor(view * fit / #mine))
            self.thumb:SetHeight(th)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", -1, -(BL.HEAD + 2 + math.floor((view - th) * self.offset / max)))
        end
    end
    g.left:EnableMouseWheel(true)
    g.left:SetScript("OnMouseWheel", function(_, delta)
        local was = g.offset
        g.offset = g.offset - delta
        g:PaintMine()
        if g.offset ~= was and GameTooltip then GameTooltip:Hide() end
    end)

    function g:SetData(lines)
        local mine, blocks, rest = ns.BossLoot(lines)
        self.mine, self.blocks, self.offset = mine, blocks, 0
        local w, h = self:Width(), self:ViewH()
        local none = #mine + rest == 0
        self.empty:SetShown(none)
        self.left:SetShown(not none); self.right:SetShown(rest > 0); self.split:SetShown(rest > 0)
        for _, list in ipairs({ self.cells, self.tiles, self.labels, self.heads }) do
            for i = 1, #list do list[i]:Hide() end
        end
        self.tiled = nil
        if none then
            self.empty:SetText(L.NO_LOOT)
            return
        end
        local lw = rest > 0 and math.floor(w * BL.LEFT) or w
        local rw = w - lw - 1
        self.left:SetWidth(lw)
        self.right:SetWidth(math.max(1, rw))
        self.split:ClearAllPoints()
        self.split:SetPoint("TOPLEFT", self, "TOPLEFT", lw, 0)
        self.split:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", lw, 0)
        -- the left head; with nothing for the class it says so
        local head = self.heads[1]
        if not head then
            head = newHead(self.left)
            head:SetPoint("TOPLEFT")
            head:SetPoint("TOPRIGHT")
            self.heads[1] = head
        end
        setHead(head, "Interface\\Icons\\INV_Chest_Chain_05", #mine > 0 and L.BL_MINE or L.BL_NONE,
                #mine > 0 and tostring(#mine) or nil, #mine > 0 and L.BL_CHANCE or "")
        head.title:SetTextColor(unpack(#mine > 0 and S.GOOD or S.MUTED))
        self:PaintMine()
        if rest == 0 then return end
        local lay = not ns.BossLootFits(blocks, h, BL.HEAD, BL.ROW)
            and ns.BossLootTiles(blocks, rw - 4, h - BL.HINT, BL.LABEL) or nil
        self.hint:SetShown(lay ~= nil)
        if not lay then
            local y, n = 0, 0
            for i, b in ipairs(blocks) do
                local hd = self.heads[i + 1]
                if not hd then
                    hd = newHead(self.right)
                    self.heads[i + 1] = hd
                end
                hd:ClearAllPoints()
                hd:SetPoint("TOPLEFT", self.right, "TOPLEFT", 0, -y)
                hd:SetPoint("RIGHT", self.right, "RIGHT", 0, 0)
                setHead(hd, "Interface\\Icons\\" .. (ns.LOOT_KIND_ICON[b.kind] or "INV_Misc_Note_01"),
                        kindTitle(b), tostring(#b.lines))
                y = y + BL.HEAD
                for j, l in ipairs(b.lines) do
                    n = n + 1
                    local c = self.cells[n]
                    if not c then
                        c = newRow(self.right)
                        self.cells[n] = c
                    end
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", self.right, "TOPLEFT", 0, -y)
                    c:SetPoint("RIGHT", self.right, "RIGHT", 0, 0)
                    fillRow(c, l, j == 1, false)
                    y = y + BL.ROW
                end
            end
            return
        end
        self.tiled = lay
        local y, n = 0, 0
        for i, b in ipairs(blocks) do
            local lb = self.labels[i]
            if not lb then
                lb = S.Text(self.right, 12, S.GOLD_DIM, nil, "bold")
                lb:SetWordWrap(false)
                lb:SetWidth(BL.LABEL - 12)
                lb:SetJustifyH("LEFT")
                self.labels[i] = lb
            end
            lb:ClearAllPoints()
            lb:SetPoint("LEFT", self.right, "TOPLEFT", 8, -(y + lay.line / 2))
            lb:SetText(S.Upper(kindTitle(b)))
            lb:Show()
            for j, l in ipairs(b.lines) do
                n = n + 1
                local t = self.tiles[n]
                if not t then
                    t = newTile()
                    self.tiles[n] = t
                end
                local col, line = (j - 1) % lay.per, math.floor((j - 1) / lay.per)
                t.loot = l
                t:SetSize(lay.size + 2, lay.size + 2)
                t:Icon(lay.size)
                t.icon:SetIcon(l.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                t.icon:SetGlow(qualityRing(l.quality))
                t.mark:SetShown(l.wish and true or false)
                t:ClearAllPoints()
                t:SetPoint("LEFT", self.right, "TOPLEFT", BL.LABEL + col * (lay.size + ns.BOSS_TILE_GAP),
                           -(y + line * lay.line + lay.line / 2))
                t:Show()
            end
            y = y + lay.lines[i] * lay.line
        end
        self:Hint(nil)
    end
    return g
end
end


local function makeBoss(r)
    S.NavRow(r)
    r.line:Hide()
    -- A header of the list: the bosses, a wing, the rares.
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("BOTTOMLEFT", 6, 5)
    r.head:SetWordWrap(false)
    r.note = S.Text(r, 12, S.FAINT)
    r.note:SetPoint("BOTTOMRIGHT", -6, 5)
    r.note:SetJustifyH("RIGHT")
    r.note:SetWordWrap(false)
    r.flourish = ns.Flourish(r)
    r.flourish:SetPoint("LEFT", r.head, "RIGHT", 8, 0)
    r.flourish:SetPoint("RIGHT", r.note, "LEFT", -8, 0)
    -- in the book a header lies on a strip of parchment
    r.band = ns.HeadBand(r)
    -- The boss's picture in a round ring: the journal's, else its portrait, else its number.
    r.pic = S.IconBox(r, 28)
    r.pic:SetPoint("LEFT", 6, 0)
    r.num = S.Text(r, 13, S.Accent(), nil, "bold")
    r.num:SetPoint("CENTER", r.pic, "CENTER", 0, 0)
    r.num:SetJustifyH("CENTER")
    -- Dead in this run: the picture goes grey under a red skull.
    local over = CreateFrame("Frame", nil, r.pic)
    over:SetAllPoints()
    r.done = over:CreateTexture(nil, "OVERLAY")
    r.done:SetSize(20, 20)
    r.done:SetPoint("CENTER", r.pic, "CENTER", 0, 0)
    r.done:SetTexture(SKULL)
    r.done:SetVertexColor(unpack(SKULL_RED))
    r.name = S.Text(r, 12)
    r.name:SetPoint("TOPLEFT", 44, -4)
    r.name:SetPoint("RIGHT", -6, 0)
    r.name:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.FAINT)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", -6, 0)
    r.sub:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click:SetScript("OnClick", function(self)
        local b = self:GetParent().b
        if not b then return end
        -- a group's row goes to its first boss
        local first = rawget(self:GetParent(), "first")
        if first then b = first end
        ns.boss = b.npc
        ns.modelBoss = ns.boss
        ns.Refresh()
    end)
    -- Today's Real at the row's right edge, on the level's line: the coin clinks under the mouse.
    r.real = CreateFrame("Frame", nil, r.click)
    r.real:SetSize(16, 16)
    r.real:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r.real:SetPoint("TOP", r.sub, "TOP", 0, 2)
    r.real.tex = r.real:CreateTexture(nil, "ARTWORK")
    r.real.tex:SetAllPoints()
    r.real.tex:SetTexture(ns.REAL_ICON)
    r.real.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.real.tick = r.real:CreateTexture(nil, "OVERLAY")
    r.real.tick:SetSize(11, 11)
    r.real.tick:SetPoint("BOTTOMRIGHT", 4, -3)
    r.real.tick:SetTexture(ICON_OK)
    r.real.count = S.Text(r.real, 12, S.GOLD)
    r.real.count:SetPoint("RIGHT", r.real, "LEFT", -3, 0)
    r.real:EnableMouse(true)
    r.real:SetScript("OnEnter", function(self)
        local m = rawget(self, "mark")
        if not m then return end
        if m.left > 0 then sound(ns.SOUND.coin) end
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.REAL_NAME, S.GOLD[1], S.GOLD[2], S.GOLD[3])
        GameTooltip:AddLine(m.left > 0 and (m.total > 1 and L.REAL_LEFT_N:format(m.left, m.total) or L.REAL_LEFT) or L.REAL_TAKEN, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.real:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A boss's level, the skull for a skull boss (the data has 0), and its colour against the player's
-- level, as the game colours a mob (a skull is always red).
-- the game's own skull of a boss whose level it does not show (as on the target frame)
local SKULL_TAG = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:13:13|t"
local function bossLevel(b)
    if b.min <= 0 then return SKULL_TAG end
    return b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max)
end
local function bossColor(b)
    if b.min <= 0 then return S.BAD end
    return ns.DiffColor(ns.Difficulty(b.max, ns.level or 1))
end

-- A boss's picture on an icon box: the journal's, else its portrait; false when there is none.
local function bossFace(box, b)
    local icon = ns.selected and ns.BossIcon(ns.selected, b)
    local portrait = not icon and b.display > 0 and SetPortraitTextureFromCreatureDisplayID
    if icon then
        box.tex:SetTexture(icon)
    elseif portrait then
        box.tex:SetTexture(nil)
        portrait(box.tex, b.display)
    else
        box.tex:SetTexture(nil)
    end
    return (icon or portrait) and true or false
end

-- The faces of a group's bosses under its row, left to right: a click shows that boss.
local FACE, FACE_GAP, FACE_ROW = 22, 5, 28
local function groupFaces(r, members)
    local faces = rawget(r, "faces")
    if not faces then faces = {}; rawset(r, "faces", faces) end
    for i, b in ipairs(members or {}) do
        local f = faces[i]
        if not f then
            f = CreateFrame("Button", nil, r.click)
            f:SetSize(FACE, FACE)
            f:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 44 + (i - 1) * (FACE + FACE_GAP), 5)
            f.icon = S.IconBox(f, FACE)
            f.icon:SetPoint("CENTER")
            f.num = S.Text(f.icon, 12, S.Accent(), nil, "bold")
            f.num:SetPoint("CENTER")
            local top = CreateFrame("Frame", nil, f.icon)
            top:SetAllPoints()
            f.dead = top:CreateTexture(nil, "OVERLAY")
            f.dead:SetSize(15, 15)
            f.dead:SetPoint("CENTER")
            f.dead:SetTexture(SKULL)
            f.dead:SetVertexColor(unpack(SKULL_RED))
            f:SetScript("OnClick", function(self)
                if not self.b then return end
                ns.boss, ns.modelBoss = self.b.npc, self.b.npc
                ns.Refresh()
            end)
            f:SetScript("OnEnter", function(self)
                if not self.b then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.b.name, S.GOLD[1], S.GOLD[2], S.GOLD[3])
                if self.b.run then GameTooltip:AddLine(L.RUN_DEAD_TT, SKULL_RED[1], SKULL_RED[2], SKULL_RED[3]) end
                GameTooltip:Show()
            end)
            f:SetScript("OnLeave", function() GameTooltip:Hide() end)
            faces[i] = f
        end
        f.b = b
        local pic = bossFace(f.icon, b)
        f.num:SetText(pic and "" or tostring(i))
        f.icon:SetGlow(b.npc == ns.boss and S.GOLD or (b.run and S.FAINT or S.RING))
        if f.icon.tex.SetDesaturated then f.icon.tex:SetDesaturated(b.run) end
        f.icon.tex:SetAlpha(b.run and 0.45 or 1)
        f.dead:SetShown(b.run)
        f:Show()
    end
    for i = #(members or {}) + 1, #faces do faces[i]:Hide() end
end

-- The Real of a row today (owner, 2026-12-01): the coin bright while it can still be looted,
-- dim with a tick once it was; a row of several Reals adds how many are left.
local function showReal(r, npcs)
    local m = npcs and ns.RealMark and ns.RealMark(ns.selected, npcs) or nil
    rawset(r.real, "mark", m)
    r.real:SetShown(m ~= nil)
    -- the level's line ends before the coin and its count
    r.sub:SetPoint("RIGHT", r, "RIGHT", m and ((m.left > 0 and m.total > 1) and -52 or -28) or -6, 0)
    if not m then return end
    local taken = m.left == 0
    if r.real.tex.SetDesaturated then r.real.tex:SetDesaturated(taken) end
    r.real.tex:SetAlpha(taken and 0.5 or 1)
    r.real.tick:SetShown(taken)
    r.real.count:SetText((not taken and m.total > 1) and (m.left .. "/" .. m.total) or "")
end
local function fillBoss(r, item)
    local b = item.b
    -- a group stands for the boss of it that is shown, else its first
    local members = item.group
    if members then
        for _, m in ipairs(members) do if m.npc == ns.boss then b = m end end
    end
    r.b = b
    if rawget(r, "faces") or members then groupFaces(r, members) end
    rawset(r, "first", members and members[1] or nil)
    local header = b == nil
    r.head:SetShown(header); r.note:SetShown(header)
    r.flourish:SetShown(header and ns.IsBook())
    r.band:SetShown(header and ns.IsBook())
    r.pic:SetShown(not header); r.num:SetShown(not header); r.name:SetShown(not header)
    r.sub:SetShown(not header); r.click:SetShown(not header)
    if header then
        r.done:Hide()
        showReal(r, nil)
        r.head:SetText(S.Upper(item.text))
        r.head:SetTextColor(unpack(item.rare and S.WARN or S.GOLD_DIM))
        r.note:SetText(item.note or "")
        -- a note that does not fit beside the head gives way: the head is never covered
        local w, hw, nw = r:GetWidth() or 0, r.head:GetStringWidth() or 0, r.note:GetStringWidth() or 0
        if w > 0 and hw + nw + 44 > w then r.note:SetText("") end
        r:SetSelected(false)
        return
    end
    local pic = bossFace(r.pic, b)
    -- the row's own parts keep to its top line when faces stand under them
    r.pic:ClearAllPoints()
    if members then r.pic:SetPoint("TOPLEFT", 6, -5) else r.pic:SetPoint("LEFT", 6, 0) end
    -- the list tells this run only (owner, 2026-12-01): the lifetime kills are on the boss's page
    local killed = b.run == true
    local sub
    if members then
        -- the group's name, the levels of its bosses and how many of them were killed
        local lo, hi, dead, sel = 0, 0, 0, false
        for _, m in ipairs(members) do
            if m.min > 0 and (lo == 0 or m.min < lo) then lo = m.min end
            if m.max > hi then hi = m.max end
            if m.run then dead = dead + 1 end
            if m.npc == ns.boss then sel = true end
        end
        killed = dead == #members
        r.name:SetText(ns.GroupName(members[1].group))
        sub = S.Hex(bossColor({ min = lo, max = hi })) .. bossLevel({ min = lo, max = hi }) .. "|r"
            .. S.DOT .. S.Hex(dead > 0 and S.TEXT or S.FAINT) .. dead .. "/" .. #members .. "|r"
        local ids = {}
        for _, m in ipairs(members) do ids[#ids + 1] = m.npc end
        showReal(r, ids)
        r:SetSelected(sel)
    else
        r.name:SetText(b.name)
        -- The level on its own line, so the name keeps the row's width.
        sub = S.Hex(bossColor(b)) .. bossLevel(b) .. "|r"
        if killed then sub = sub .. S.DOT .. S.Hex(S.FAINT) .. L.RUN_DEAD .. "|r" end
        showReal(r, { b.npc })
        if b.off then sub = sub .. S.DOT .. S.Hex(S.FAINT) .. ns.OffTag(b.off) .. "|r" end
        r:SetSelected(b.npc == ns.boss)
    end
    r.pic:SetGlow(killed and S.FAINT or (b.rare and S.WARN or S.RING))
    if r.pic.tex.SetDesaturated then r.pic.tex:SetDesaturated(killed) end
    r.pic.tex:SetAlpha(killed and 0.45 or 1)
    r.name:SetTextColor(unpack(killed and S.MUTED or S.TEXT))
    r.done:SetShown(killed and not members)
    r.num:SetText(pic and "" or (b.rare and "R" or (b.off and "Q") or tostring(b.n)))
    r.num:SetTextColor(unpack(b.rare and S.WARN or S.Accent()))
    r.sub:SetText(sub)
end
local function bossHeight(item) return item.group and (LOOT_ROW + FACE_ROW) or (item.b and LOOT_ROW or HEAD_ROW) end

-- The rows of the boss list: the bosses under one header, or under their wings, in the order a
-- group meets them; the rares under their own header at the end.
local function bossItems(list)
    local items, wings, wing, rares, groups = {}, false, nil, false, {}
    -- wing headers only while the list holds more than one wing (a wing shown alone has none)
    local first
    for _, b in ipairs(list) do
        if not b.rare and not b.off and b.wing ~= "" then
            first = first or b.wing
            if b.wing ~= first then wings = true end
        end
    end
    local offs = false
    for _, b in ipairs(list) do
        if b.off then
            if not offs then
                offs = true
                items[#items + 1] = { header = true, text = L.OFF_HEAD, note = L.OFF_NOTE }
            end
        elseif b.rare then
            if not rares then
                rares = true
                items[#items + 1] = { header = true, rare = true, text = L.RARE, note = L.RARE_NOTE }
            end
        elseif wings then
            if b.wing ~= wing then
                wing = b.wing
                items[#items + 1] = { header = true, text = wing ~= "" and (L["WING_" .. wing] or wing) or L.TAB_BOSSES }
            end
        elseif #items == 0 then
            local walk = ns.Data and ns.Data.walk and ns.Data.walk[ns.selected]
            items[1] = { header = true, text = L.TAB_BOSSES, note = walk and L.IN_ORDER or nil }
        end
        -- the bosses of a group share one row: the first of them, with all as its faces
        local g = b.group and not b.rare and not b.off and b.group
        if g and groups[g] then
            table.insert(groups[g], b)
        elseif g then
            groups[g] = { b }
            items[#items + 1] = { b = b, group = groups[g] }
        else
            items[#items + 1] = { b = b }
        end
    end
    return items
end
ns.BossItems = bossItems

-- The model of the boss shown: at once after a click on it, a moment later for the boss the
-- page opened on, so the window shows before the game loads the model (a load stalls it).
local modelWait
local function wantModel(b)
    if b.display <= 0 then return 0 end
    if ns.modelBoss == b.npc then return b.display end
    if not modelWait then
        modelWait = true
        local function load()
            modelWait = nil
            if ns.boss and frame and frame:IsShown() and tabs.selected == 1 and not ns.home then
                ns.modelBoss = ns.boss
                ns.Refresh()
            end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.2, load) else load() end
    end
    return ns.modelBoss == b.npc and b.display or 0
end

-- The note of a boss: a quiet line until the player writes one, then the edit box.
local function showNote(p, b)
    local text = ns.Note("n" .. b.npc)
    local open = text ~= "" or p.noteOpen == b.npc or p.note:HasFocus()
    p.note:SetShown(open)
    p.noteBtn:SetShown(not open)
    if not p.note:HasFocus() then p.note:SetText(text) end
    p.noteKey = "n" .. b.npc
end

-- The dungeon's picture behind a boss's model: how dark the veil over it is, and the share of
-- the picture's width the upright holder shows.
ns.MODEL_VEIL = 0.55
ns.MODEL_CUT = 0.42
-- A red health potion beside the boss's health.
local HP_ICON = "Interface\\Icons\\INV_Potion_51"
-- The boss page: the model, name, kills, abilities and note on top, the loot under it.
local function fillBossPage()
    local list = bossCache
    bossPage.empty:SetShown(#list == 0)
    bossPage.left:SetShown(#list > 0)
    bossPage.info:SetShown(#list > 0)
    bossPage.lootCard:SetShown(#list > 0)
    if #list == 0 then return end
    local b
    for _, x in ipairs(list) do if x.npc == ns.boss then b = x end end
    if not b then b = list[1]; ns.boss = b.npc end
    bossPage.list:SetData(bossItems(list))
    local p = bossPage
    local want = wantModel(b)
    if p.model.SetDisplayInfo and p.model.shown ~= want then
        p.model.shown = want
        if p.model.ClearModel then p.model:ClearModel() end
        if want > 0 then
            p.model:SetDisplayInfo(want)
            p.model.facing, p.model.zoom = 0, 1
            if p.model.SetFacing then p.model:SetFacing(0) end
            if p.model.SetCamDistanceScale then p.model:SetCamDistanceScale(1) end
        end
    end
    -- the dungeon's picture behind the model, its middle cut to the holder's shape
    if p.backKey ~= ns.selected then
        p.backKey = ns.selected
        local ok = false
        for _, pic in ipairs(ns.Banners(ns.selected, 2)) do
            if p.back:SetTexture(pic[1]) ~= false then
                local c = pic[2]
                local mid, half = (c[1] + c[2]) / 2, (c[2] - c[1]) * ns.MODEL_CUT / 2
                p.back:SetTexCoord(mid - half, mid + half, c[3], c[4])
                ok = true
                break
            end
        end
        p.back:SetShown(ok)
        p.veil:SetShown(ok)
    end
    p.stamp:SetShown(b.run == true)
    p.stamp.text:SetText(S.Upper(L.RUN_DEAD))
    p.name:SetText(b.name)
    p.name:SetTextColor(unpack(b.rare and S.WARN or S.TEXT))
    local parts = { S.Hex(bossColor(b)) .. L.LEVEL:format(bossLevel(b)) .. "|r" }
    if b.tag ~= "" then parts[#parts + 1] = b.tag end
    if b.rare then parts[#parts + 1] = L.RARE
    elseif b.off then parts[#parts + 1] = ns.OffTag(b.off)
    elseif b.of then parts[#parts + 1] = L.BOSS_N:format(b.n, b.of) end
    p.sub:SetText(table.concat(parts, S.DOT))
    -- Kills: how often the player killed this boss, for good (owner's request of 2026-12-11).
    local killed = b.kills > 0
    p.kills:SetText(killed and (S.Hex(S.GOOD) .. L.KILLS:format(b.kills) .. "|r") or L.NO_KILLS)
    local hpText = ns.HealthText(b.hp, b.hpSrc)
    p.hp:SetShown(hpText ~= nil)
    p.hp:SetHeight(hpText and 18 or 1)
    p.hp.text:SetText(hpText or "")
    p.hp.tip = hpText and ns.HealthTip(b.hpSrc, b.hpData)
    local typeName = ns.CreatureTypeName(b.ctype)
    p.ctype:SetShown(typeName ~= nil)
    p.ctype:SetHeight(typeName and 18 or 1)
    p.ctype.text:SetText(typeName and L.CTYPE:format(typeName) or "")
    if typeName then p.ctype.icon:SetIcon(ns.CREATURE_ICON[b.ctype]) end
    p.ctype.tip = typeName and (b.ctypeSrc == "seen" and L.CT_SEEN or L.CT_WOWHEAD)
    for i, row in ipairs(p.spells) do
        local s = b.spells[i]
        row:SetShown(s ~= nil)
        row.spell = s
        if s then
            row.icon:SetIcon(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.name:SetText(s.name)
        end
    end
    showNote(p, b)
    p.lootCard:SetTitle(L.LOOT_OF, tostring(#b.loot))
    p.loot:SetData(b.loot)
end

-- The Loot page: what the ordinary mobs drop, what the bosses have for this class and the
-- wishlist; the last two boss by boss in their order.
local function fillLootPage()
    local text = search:GetText()
    local lists = {}
    for _, f in ipairs(LOOT_FILTERS) do lists[f[1]] = ns.Loot(ns.selected, f[1], text) end
    -- Opens on the mobs' loot; a dungeon without any opens on the class's.
    local chest = ns.HasChest(ns.selected)
    local filter = ns.lootFilter or (#lists.mobs > 0 and "mobs" or "mine")
    if filter == "chest" and not chest then filter = #lists.mobs > 0 and "mobs" or "mine" end
    local x = 0
    for _, f in ipairs(LOOT_FILTERS) do
        local b = lootFilters[f[1]]
        local shown = f[1] ~= "chest" or chest
        b:SetShown(shown)
        if shown then
            b:SetText(L[f[2]]:format(#lists[f[1]]))
            b:SetWidth(math.floor((b.text:GetStringWidth() or 0) + 44))
            b:ClearAllPoints()
            b:SetPoint("LEFT", lootPage.filters, "LEFT", x, 0)
            x = x + b:GetWidth() + 6
            b:SetSelected(filter == f[1])
        end
    end
    -- the chest's loot stays one list with the note how it is opened; the rest are blocks
    local grid = filter ~= "chest"
    lootPage.card:SetShown(not grid)
    lootPage.grid:SetShown(grid)
    local list = lists[filter]
    if grid and #list > 0 then
        local key = filter .. (ns.selected or "") .. (text or "")
        lootPage.grid:SetBlocks(ns.LootBlocks(list, filter == "mobs" and "kind" or "boss"), lootPage.gridKey == key)
        lootPage.gridKey = key
        return
    end
    lootPage.gridKey = nil
    local items, group = {}, nil
    for _, l in ipairs(list) do
        local g = (l.zone and "mobs") or (l.chest and ("chest" .. l.chest)) or l.npc
        if filter ~= "mobs" and g ~= group then
            group = g
            local head = (l.zone and L.MOBS) or (l.chest and L["CHEST_" .. l.chest])
                or (l.rare and (L.RARE .. S.DOT .. l.boss))
                or (l.off and (ns.OffTag(l.off) .. S.DOT .. l.boss)) or (l.bossN .. S.DOT .. l.boss)
            items[#items + 1] = { header = true, text = head }
            if filter == "chest" and l.chest and L["CHEST_" .. l.chest .. "_D"] then
                items[#items + 1] = { header = true, note = true, text = L["CHEST_" .. l.chest .. "_D"] }
            end
        end
        items[#items + 1] = { loot = l }
    end
    if #items == 0 then
        local none = #((ns.Data and ns.Data.boss and ns.Data.boss[ns.selected]) or {}) == 0 and L.NO_BOSSES
        items[1] = { header = true, text = none or (filter == "wish" and L.NO_WISH) or (filter == "mobs" and L.NO_MOB_LOOT) or L.NO_LOOT }
    end
    if grid then
        -- nothing to show: the grid stays empty and the card says why
        lootPage.grid:SetBlocks({})
        lootPage.grid:Hide()
        lootPage.card:Show()
    end
    lootPage.list:SetData(items)
end

local fillChainPage
function ns.Refresh()
    if wm.on and fillMapPage then fillMapPage() end
    if not frame or not frame:IsShown() then return end
    local level = UnitLevel("player") or 1
    ns.level = level
    if ns.home == nil then
        local here = ns.CurrentDungeon and ns.CurrentDungeon()
        ns.home = here == nil
        if here then ns.selected = here.key end
    end
    if not ns.selected then
        local s = ns.Suggest(level)
        ns.selected = s and s.key
    end
    local all = ns.Dungeons(level)
    for _, d in ipairs(all) do counts[d.key] = ns.Counts(d.key, level) end
    home:SetShown(ns.home)
    areaFrame:SetShown(not ns.home)
    -- standing alone the window is a book: the cover, and the page tabs as its dividers
    local book = ns.BookDress(frame, ns.home)
    layoutArea(book)
    if ns.home then return home:Fill(all, level, counts) end
    local current
    for _, d in ipairs(all) do if d.key == ns.selected then current = d end end
    -- The bosses and their loot only for the pages that show them (big dungeons have hundreds of items).
    bossCache = tabs.selected == 1 and ns.Bosses(ns.selected) or {}
    if settings then
        for _, x in ipairs(settings) do
            if x.control then
                if x.control.Refresh then x.control:Refresh() end
            elseif x.get then x.row:SetChecked(x.get()) end
            if x.dim then x.dim() end
        end
    end
    local tab = tabs.selected
    -- the panel of who stands where belongs to the Tactics tab only
    if tab ~= 7 and ns.FillAssign then ns.FillAssign(nil) end
    head:SetShown(tab ~= 6)
    if tab == 6 then return end
    fillHead(current, level)
    if tab == 7 then return ns.FillTactics(ns.selected) end
    if tab == 5 then return fillMapPage() end
    if tab == 4 then return fillChainPage(level) end
    if tab == 1 then return fillBossPage() end
    if tab == 2 then return fillLootPage() end
    local open = ns.openQuest ~= nil
    filterRow:SetShown(not open)
    listCard:SetShown(not open)
    detail:SetShown(open)
    local c = counts[ns.selected] or { log = 0, take = 0, later = 0, done = 0 }
    local n = { all = c.log + c.take + c.later, take = c.take, log = c.log, done = c.done }
    local x = 0
    for _, f in ipairs(FILTERS) do
        local b = filters[f[1]]
        b:SetText(L[f[2]]:format(n[f[1]]))
        b:SetWidth(math.floor((b.text:GetStringWidth() or 0) + 44))
        b:ClearAllPoints()
        b:SetPoint("LEFT", filterRow, "LEFT", x, 0)
        x = x + b:GetWidth() + 6
        b:SetSelected((ns.filter or "all") == f[1])
    end
    mainSwitch:SetShown(ns.MainSet(ns.selected) ~= nil)
    mainSwitch:ClearAllPoints()
    mainSwitch:SetPoint("LEFT", filterRow, "LEFT", x + 6, 0)
    mainSwitch:SetChecked(ns.Get("mainOnly"))
    local guiding = ns.guide ~= nil and ns.guide.key == ns.selected
    fitIcon(guideBtn, guiding and L.GUIDE_STOP or L.GUIDE, 90)
    -- Something to lead to: a quest to take, or one in the log (who takes it back, the entrance).
    -- The counts leave the tier 0.5 set out; Lead me follows it at the top level (ns.GuideQuests).
    local lead = c.take > 0 or c.log > 0
    if not lead and ns.selected then
        local gq = ns.GuideQuests(ns.selected, level)
        lead = #gq.take + #gq.log > 0
    end
    guideBtn:SetEnabled(guiding or lead)
    -- The list is computed even on a quest's page, so its arrows follow the list.
    local items = ns.selected and listItems(current, level) or {}
    if open then
        ns.FillDetail(level)
        return
    end
    list:SetData(items)
end

-- The page of one quest (like a dungeon journal): what to do, where it starts and ends with a
-- map pin for each, the whole chain as numbered steps, the rewards and the mobs, and Track,
-- Share and Hide. ns.openQuest is the quest shown; nil shows the list.
local REWARD_MAX, CHAIN_ROW, REWARD_ROW = 4, 40, 26
-- A stage of the quest's way: its round icon, and the least height of one.
local STAGE_ICON, STAGE_MIN = 30, 72
-- The way's parts: a tip box, an objective row (with its bar), a boss row, the summary strip.
local TIP_ICON, TIP_LINE, OBJ_ROW, BOSS_ROW, BOSS_MAX = "Interface\\FriendsFrame\\InformationIcon", 15, 32, 42, 2
local LABEL_Y = 4 -- a stage's label below its top, so its Done/Now tag is not cut
-- A row of the page's list of the dungeon's other quests, and the game's quest mark per group.
local OTHER_ROW = 26
local OTHER_MARK = { log = ns.QUEST_ART.log, take = ns.QUEST_ART.take,
                     later = ns.QUEST_ART.take, hidden = ns.QUEST_ART.take,
                     done = "Interface\\RaidFrame\\ReadyCheck-Ready" }
local STAGE_ICONS = { take = TI .. "INV_Misc_Note_01", turnin = TI .. "INV_Misc_Ribbon_01" }
local SIDE_TEXT = { A = "FACTION_A", H = "FACTION_H" }
local SIDE_ICON = { A = "Interface\\Icons\\INV_BannerPVP_02", H = "Interface\\Icons\\INV_BannerPVP_01" }
local STATE_COLOR = { log = S.Accent and S.Accent() or S.TEXT, take = S.GOOD, done = S.MUTED, later = S.WARN,
                      closed = S.MUTED, hidden = S.MUTED }

-- `from` is the dungeon quest whose chain a step outside the dungeon was opened from.
function ns.OpenQuest(id, from)
    ns.openQuest, ns.openFrom = id, from
    ns.Refresh()
end

local function label(parent, text)
    local t = S.Text(parent, 12, S.FAINT)
    t:SetText(text)
    t:SetWordWrap(false)
    return t
end

local function makeStep(r)
    r.state = r:CreateTexture(nil, "ARTWORK")
    r.state:SetSize(14, 14)
    r.state:SetPoint("LEFT", 6, 0)
    r.text = S.Text(r, 12)
    r.text:SetPoint("TOPLEFT", 26, -6)
    r.text:SetPoint("RIGHT", -6, 0)
    r.text:SetWordWrap(false)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", -6, 0)
    r.sub:SetWordWrap(false)
    r.click = CreateFrame("Button", nil, r)
    r.click:SetAllPoints()
    r.click.row = r
    r.click:SetScript("OnClick", function(self)
        local st = self.row.step
        if not st then return end
        -- A step opens its own page; the map is only on the page's Show on map.
        if st.this then return end
        local shown = detail and detail.q
        ns.OpenQuest(st.id, shown and (shown.from or shown.id))
    end)
    r.click:SetScript("OnEnter", function(self)
        local st = self.row.step
        if not (GameTooltip and st) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("[" .. (st.level or "?") .. "] " .. st.name, 1, 0.82, 0)
        local where = ns.Where({ who = st.who or "", area = st.area or 0 })
        if where ~= "" then GameTooltip:AddLine(L.TT_FROM:format(where), 1, 1, 1) end
        if not st.this then GameTooltip:AddLine(L.TT_CLICK_OPEN, 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    r.click:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function fillStep(r, st)
    r.step = st
    r.text:SetText(st.n .. ".  " .. st.name)
    -- Who gives the step and where.
    r.sub:SetText((st.who and st.who ~= "") and ns.Where({ who = st.who, area = st.area or 0 }) or "")
    local c = S.TEXT
    if st.this then c = S.Accent() elseif st.missing then c = S.BAD elseif st.done then c = S.MUTED end
    r.text:SetTextColor(unpack(c))
    S.Fill(r, st.this and S.RAISED or S.CLEAR)
    r.state:SetShown(st.done or st.active or st.missing)
    if st.done then r.state:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    elseif st.missing then r.state:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    else r.state:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting") end
end

local function buildDetail(parent)
    local d = CreateFrame("Frame", nil, parent)
    -- Header: back, title, faction and state.
    local top = S.Card(d)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:Fit(44)
    d.topCard = top
    -- Back to the list: a gold button with its words, so it is found at once.
    d.back = S.Return(S.FitButton(top.body, "« " .. L.BACK, 30, 72))
    d.back:SetPoint("LEFT")
    d.back:SetScript("OnClick", function() ns.openQuest = nil; ns.Refresh() end)
    -- The quest before and after this one in the list.
    local function arrow(text, tip, step)
        local a = S.Button(top.body, 30, 30)
        a:SetText(text)
        a:SetScript("OnClick", function()
            local ids, at = ns.listIds or {}, nil
            for i, id in ipairs(ids) do if id == ns.openQuest then at = i end end
            if at and ids[at + step] then ns.OpenQuest(ids[at + step]) end
        end)
        a:HookScript("OnEnter", function(self)
            if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(tip); GameTooltip:Show() end
        end)
        a:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return a
    end
    d.prev = arrow("<", L.PREV, -1)
    d.next = arrow(">", L.NEXT, 1)
    d.side = S.IconBox(top.body, 22)
    d.side:SetPoint("TOPRIGHT", 0, 0)
    d.next:SetPoint("RIGHT", d.side, "LEFT", -10, 0)
    d.prev:SetPoint("RIGHT", d.next, "LEFT", -4, 0)
    d.state = S.Badge(top.body, "")
    d.state.text:SetWordWrap(false)
    d.state:SetPoint("RIGHT", d.prev, "LEFT", -10, 0)
    d.title = S.Text(top.body, 14)
    d.title:SetPoint("TOPLEFT", d.back, "TOPRIGHT", 10, 0)
    d.title:SetPoint("RIGHT", d.state, "LEFT", -8, 0)
    d.title:SetWordWrap(false)
    d.sub = S.Text(top.body, 12, S.MUTED)
    d.sub:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.sub:SetPoint("RIGHT", top.body, "RIGHT")
    d.sub:SetWordWrap(false)

    -- Footer: the actions.
    local foot = CreateFrame("Frame", nil, d)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(30)
    d.foot = foot
    d.track = iconButton(foot, ACT_ICON.track)
    d.track:SetPoint("LEFT")
    d.track:SetScript("OnClick", function() if ns.openQuest then ns.Track(ns.openQuest) end end)
    d.share = iconButton(foot, ACT_ICON.share)
    fitIcon(d.share, L.SHARE)
    d.share:SetPoint("LEFT", d.track, "RIGHT", 8, 0)
    d.share:SetScript("OnClick", function()
        if ns.openQuest and not ns.Share(ns.openQuest) then print("|cff9ad0ffGulli-DungeonPrep|r: " .. L.NOT_IN_GROUP) end
    end)
    d.hide = iconButton(foot, ACT_ICON.hide)
    d.hide:SetPoint("LEFT", d.share, "RIGHT", 8, 0)
    d.hide:SetScript("OnClick", function()
        if ns.openQuest then ns.SetHidden(ns.openQuest, not ns.Hidden(ns.openQuest)) end
    end)
    -- The player's own note on the quest.
    d.link = iconButton(foot, ACT_ICON.link)
    fitIcon(d.link, L.WOWHEAD)
    d.link:SetPoint("LEFT", d.hide, "RIGHT", 8, 0)
    d.link:SetScript("OnClick", function()
        local q = detail and detail.q
        if q then ns.ShowLink(ns.WowheadURL("quest", q.id), q.name) end
    end)
    d.note = S.Edit(foot, 220, 28)
    d.note:SetPoint("RIGHT")
    d.note:SetJustifyH("LEFT")
    S.Placeholder(d.note, L.NOTE_QUEST)
    d.note:HookScript("OnTextChanged", function(self, user)
        if user and ns.openQuest then ns.SetNote("q" .. ns.openQuest, self:GetText()) end
    end)
    d.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    d.status = S.Text(foot, 12, S.MUTED)
    d.status:SetPoint("LEFT", d.link, "RIGHT", 12, 0)
    d.status:SetPoint("RIGHT", d.note, "LEFT", -8, 0)
    d.status:SetWordWrap(false)

    -- Left: the quest's way as three stages under each other, joined by a rail: taking it,
    -- its work (the objectives, inside the dungeon or not), handing it in. Each stage says
    -- whether it is done or the one to do now.
    local info = S.Card(d)
    info:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -S.GAP)
    info:SetPoint("BOTTOMLEFT", foot, "TOPLEFT", 0, S.GAP)
    d.infoCard = info
    -- A long objective and many objectives outgrow the card: its body scrolls.
    d.infoPage = S.ScrollPage(info.body, 380)
    d.infoPage:SetAllPoints()
    local b = d.infoPage.inner
    d.infoBody = b
    -- A hidden copy of the page's text, to measure how high a wrapped text is.
    d.measure = S.Text(b, 12)
    d.measure:SetJustifyH("LEFT")
    d.measure:Hide()
    local TEXT_X = STAGE_ICON + 14
    local function stage(kind, title)
        local s = CreateFrame("Frame", nil, b)
        s:SetPoint("LEFT", b, "LEFT")
        s:SetPoint("RIGHT", b, "RIGHT")
        s.kind = kind
        s.rail = s:CreateTexture(nil, "BACKGROUND")
        s.rail:SetWidth(2)
        s.rail:SetPoint("TOP", s, "TOPLEFT", STAGE_ICON / 2, -STAGE_ICON - 3)
        s.rail:SetPoint("BOTTOM", s, "BOTTOMLEFT", STAGE_ICON / 2, 3)
        s.icon = S.IconBox(s, STAGE_ICON)
        s.icon:SetPoint("TOPLEFT")
        s.label = S.Text(s, 12, S.GOLD_DIM, nil, "bold")
        -- The tag beside the label is higher than the label: both sit low enough for it to fit.
        s.label:SetPoint("TOPLEFT", TEXT_X, -LABEL_Y)
        s.label:SetWordWrap(false)
        s.label:SetText(S.Upper(title))
        s.tag = S.Badge(s, "")
        s.tag.text:SetWordWrap(false)
        s.tag:SetPoint("LEFT", s.label, "RIGHT", 8, 0)
        s.map = iconButton(s, ACT_ICON.map, 28)
        s.map:SetPoint("TOPRIGHT", 0, -16)
        s.title = S.Text(s, 14)
        s.title:SetPoint("TOPLEFT", s.label, "BOTTOMLEFT", 0, -5)
        s.title:SetPoint("RIGHT", s.map, "LEFT", -8, 0)
        s.title:SetWordWrap(false)
        s.sub = S.Text(s, 12, S.MUTED)
        s.sub:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -4)
        s.sub:SetPoint("RIGHT", s.map, "LEFT", -8, 0)
        s.sub:SetWordWrap(false)
        -- A tip from the quest's guide for this stage (D.tips), shown only when there is one.
        s.tip = CreateFrame("Frame", nil, s)
        S.Box(s.tip, S.SURFACE, S.EDGE, S.R_MD)
        s.tip:SetPoint("LEFT", s, "LEFT", TEXT_X, 0)
        s.tip:SetPoint("RIGHT", s, "RIGHT")
        s.tip.icon = s.tip:CreateTexture(nil, "ARTWORK")
        s.tip.icon:SetSize(14, 14)
        s.tip.icon:SetPoint("TOPLEFT", 6, -5)
        s.tip.icon:SetTexture(TIP_ICON)
        s.tip.text = S.Text(s.tip, 12, S.MUTED)
        s.tip.text:SetPoint("TOPLEFT", 26, -5)
        s.tip.text:SetPoint("RIGHT", -6, 0)
        s.tip.text:SetJustifyH("LEFT")
        s.tip.text:SetJustifyV("TOP")
        s.tip:EnableMouse(true)
        s.tip:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L.TIP_GUIDE, 1, 1, 1)
            -- The whole tip again, in case the box was drawn before the client knew its width.
            if self.full then GameTooltip:AddLine(self.full, 0.9, 0.9, 0.9, true) end
            GameTooltip:AddLine("Guidelime_DungeonQuests", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        s.tip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        s.tip:Hide()
        d.stages[#d.stages + 1] = s
        return s
    end
    d.stages = {}
    local take = stage("take", L.DETAIL_START)
    local work = stage("work", L.DETAIL_OBJECTIVE)
    local turn = stage("turnin", L.DETAIL_TURNIN)
    take:SetPoint("TOP", b, "TOP")
    work:SetPoint("TOP", take, "BOTTOM")
    turn:SetPoint("TOP", work, "BOTTOM")
    turn.rail:Hide()
    d.start, d.startXY, d.startMap = take.title, take.sub, take.map
    d.turnin, d.turninXY, d.turninMap = turn.title, turn.sub, turn.map
    d.work = work
    fitIcon(take.map, L.SHOW_ON_MAP)
    fitIcon(turn.map, L.SHOW_ON_MAP)
    fitIcon(work.map, L.PIN_ENTRANCE, 80)
    -- Higher than the others: the quest's sentence runs under it.
    work.map:SetPoint("TOPRIGHT", 0, -4)
    take.map:SetScript("OnClick", function()
        local q = d.q
        if q then ns.PinAt(q.who, q.area, q.x, q.y, true) end
    end)
    turn.map:SetScript("OnClick", function()
        local t = d.q and d.q.turnin
        if t then ns.PinAt(t.who, t.area, t.x, t.y, true) end
    end)
    -- The work is in the dungeon: the way in.
    work.map:SetScript("OnClick", function() ns.PinEntrance(ns.selected) end)
    -- Near by, the map buttons also target the giver (ns.TargetOver).
    local function targets(btn, whoOf)
        local function tip(owner)
            if not GameTooltip then return end
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L.SHOW_ON_MAP, 1, 1, 1)
            GameTooltip:AddLine(L.TR_TARGET, 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
        btn:HookScript("OnEnter", function(self)
            local who = whoOf()
            if who and who ~= "" then tip(self); ns.TargetOver(self, who, tip) end
        end)
        btn:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    targets(take.map, function() return d.q and d.q.who end)
    targets(turn.map, function() return d.q and d.q.turnin and d.q.turnin.who end)

    -- The work: what the quest says, one row per objective (its state, the count, what it
    -- asks for), the dungeon mobs it needs and what still stands in its way.
    d.objText = S.Text(work, 12, S.MUTED)
    d.objText:SetPoint("LEFT", work, "LEFT", TEXT_X, 0)
    d.objText:SetPoint("RIGHT", work, "RIGHT")
    d.objText:SetJustifyH("LEFT")
    d.objText:SetJustifyV("TOP")
    -- One row per objective: the item's icon (else the state's), what it asks for, the count
    -- and a bar of it.
    d.objRows = {}
    for i = 1, OBJ_MAX do
        local r = CreateFrame("Frame", nil, work)
        r:SetHeight(OBJ_ROW - 4)
        r:SetPoint("LEFT", work, "LEFT", TEXT_X, 0)
        r:SetPoint("RIGHT", work, "RIGHT")
        r.icon = S.IconBox(r, 24)
        r.icon:SetPoint("LEFT")
        r.state = r:CreateTexture(nil, "OVERLAY")
        r.state:SetSize(12, 12)
        r.state:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 4, -3)
        r.count = S.Text(r, 12)
        r.count:SetPoint("TOPRIGHT", 0, -1)
        r.count:SetJustifyH("RIGHT")
        r.text = S.Text(r, 12)
        r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
        r.text:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r.bar = S.Progress(r, 4)
        r.bar:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 1)
        r.bar:SetPoint("RIGHT")
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) if self.item then ns.ItemTip(self, self.item) end end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r:Hide()
        d.objRows[i] = r
    end
    -- The dungeon's bosses the quest needs: picture, level, place in the order, a click opens
    -- the boss's page.
    d.bossRows = {}
    for i = 1, BOSS_MAX do
        local r = CreateFrame("Button", nil, work)
        r:SetHeight(BOSS_ROW - 4)
        r:SetPoint("LEFT", work, "LEFT", TEXT_X, 0)
        r:SetPoint("RIGHT", work, "RIGHT")
        S.Box(r, S.SURFACE, S.EDGE, S.R_MD)
        r.pic = S.IconBox(r, 30)
        r.pic:SetPoint("LEFT", 4, 0)
        r.num = S.Text(r.pic, 12, S.Accent(), nil, "bold")
        r.num:SetPoint("CENTER")
        r.go = S.Text(r, 12, S.Accent())
        r.go:SetPoint("RIGHT", -8, 0)
        r.go:SetJustifyH("RIGHT")
        r.go:SetWordWrap(false)
        r.name = S.Text(r, 12, S.GOLD)
        r.name:SetPoint("TOPLEFT", r.pic, "TOPRIGHT", 8, 1)
        r.name:SetPoint("RIGHT", r.go, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.sub = S.Text(r, 12, S.FAINT)
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.sub:SetPoint("RIGHT", r.go, "LEFT", -8, 0)
        r.sub:SetJustifyH("LEFT")
        r.sub:SetWordWrap(false)
        r:SetScript("OnClick", function(self)
            if not self.b then return end
            ns.boss, ns.modelBoss = self.b.npc, self.b.npc
            ns.ShowTab(1)
        end)
        r:Hide()
        d.bossRows[i] = r
    end
    d.mobs = S.Text(work, 12, S.MUTED)
    d.mobs:SetPoint("LEFT", work, "LEFT", TEXT_X, 0)
    d.mobs:SetPoint("RIGHT", work, "RIGHT")
    d.mobs:SetJustifyH("LEFT")
    d.mobs:SetWordWrap(false)
    d.need = S.Text(work, 12, S.BAD)
    d.need:SetPoint("LEFT", work, "LEFT", TEXT_X, 0)
    d.need:SetPoint("RIGHT", work, "RIGHT")
    d.need:SetJustifyH("LEFT")
    d.need:SetWordWrap(false)
    -- Under the way: what the quest gives and where its chain goes on.
    d.summary = CreateFrame("Frame", nil, b)
    S.Box(d.summary, S.SURFACE, S.EDGE, S.R_MD)
    d.summary:SetPoint("LEFT", b, "LEFT")
    d.summary:SetPoint("RIGHT", b, "RIGHT")
    d.summary.gives = S.Text(d.summary, 12, S.MUTED)
    d.summary.gives:SetPoint("TOPLEFT", 10, -7)
    d.summary.gives:SetPoint("RIGHT", -10, 0)
    d.summary.gives:SetJustifyH("LEFT")
    d.summary.gives:SetWordWrap(false)
    d.summary.next = S.Text(d.summary, 12, S.MUTED)
    d.summary.next:SetPoint("TOPLEFT", d.summary.gives, "BOTTOMLEFT", 0, -4)
    d.summary.next:SetPoint("RIGHT", -10, 0)
    d.summary.next:SetJustifyH("LEFT")
    d.summary.next:SetWordWrap(false)
    d.summary:Hide()

    -- Right, only for a quest that has them: the chain, as high as its steps, and the rewards
    -- (each with its icon, its name in its quality colour, and whether it is for you).
    local chain = S.Card(d, L.DETAIL_CHAIN, nil, "Interface\\Icons\\INV_Scroll_03")
    d.chainCard = chain
    d.chain = S.List(chain.body, CHAIN_ROW, makeStep, fillStep)
    d.chain:SetPoint("TOPLEFT")
    d.chain:SetPoint("BOTTOMRIGHT", -10, 0)
    -- Under them, as far as there is room: the dungeon's other quests, a click away.
    local others = S.Card(d, L.DETAIL_OTHERS, nil, S.TAB.list)
    d.othersCard = others
    d.others = S.List(others.body, OTHER_ROW, function(r)
        r.mark = r:CreateTexture(nil, "ARTWORK")
        r.mark:SetSize(16, 16)
        r.mark:SetPoint("LEFT", 4, 0)
        r.tag = S.Text(r, 12, S.FAINT)
        r.tag:SetPoint("RIGHT", -6, 0)
        r.tag:SetWidth(96)
        r.tag:SetJustifyH("RIGHT")
        r.tag:SetWordWrap(false)
        r.text = S.Text(r, 12)
        r.text:SetPoint("LEFT", 28, 0)
        r.text:SetPoint("RIGHT", r.tag, "LEFT", -8, 0)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r.click = CreateFrame("Button", nil, r)
        r.click:SetAllPoints()
        r.click:SetScript("OnClick", function(self)
            local it = self:GetParent().item
            if it then ns.OpenQuest(it.quest.id) end
        end)
    end, function(r, it)
        r.item = it
        local q, group = it.quest, it.hidden and "hidden" or it.group
        r.mark:SetTexture(OTHER_MARK[group] or OTHER_MARK.take)
        r.mark:SetDesaturated(group == "later" or group == "hidden")
        r.mark:SetAlpha((group == "later" or group == "hidden" or group == "done") and 0.6 or 1)
        r.text:SetText(q.head and q.head.name or q.name)
        r.text:SetTextColor(unpack((group == "done" or group == "hidden") and S.MUTED
            or ns.DiffColor(ns.Difficulty(q.level, ns.level or 1))))
        r.tag:SetText(L[(STATUS[group] or STATUS.take)[1]])
    end)
    d.others:SetPoint("TOPLEFT")
    d.others:SetPoint("BOTTOMRIGHT", -10, 0)
    local rew = S.Card(d, L.DETAIL_REWARDS, nil, TI .. "INV_Misc_Bag_10")
    d.rewardCard = rew
    d.rewards = {}
    for i = 1, REWARD_MAX do
        local row = CreateFrame("Frame", nil, rew.body)
        row:SetHeight(REWARD_ROW - 2)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * REWARD_ROW)
        row:SetPoint("RIGHT")
        row.icon = S.IconBox(row, 22)
        row.icon:SetPoint("LEFT", 2, 0)
        row.name = S.Text(row, 12)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetPoint("RIGHT")
        row.name:SetWordWrap(false)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            ns.ItemTip(self, self.id)
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        d.rewards[i] = row
    end
    return d
end

local function dungeonOf(key, level)
    for _, x in ipairs(ns.Dungeons(level or 1)) do if x.key == key then return x end end
end

-- The quest page, for the tests.
function ns.DetailFrame() return detail end

local function whereLine(who, area)
    return ns.Where({ who = who or "", area = area or 0 })
end
local function spot(x, y)
    return (x and x > 0) and string.format("%.1f, %.1f", x, y) or ""
end

-- Fills the page of ns.openQuest.
function ns.FillDetail(level)
    local d = detail
    local q = ns.Quest(ns.openQuest, level, ns.openFrom)
    d.q = q
    if not q then ns.openQuest = nil return end
    local diff = ns.Difficulty(q.level, level)
    d.title:SetText("[" .. q.level .. "] " .. q.name)
    d.title:SetTextColor(unpack(ns.DiffColor(diff)))
    -- A step outside the dungeon: the data has neither its level to take nor its faction.
    local sub = {}
    if not q.outside then sub[1] = L.FROM_LEVEL:format(q.minLevel > 0 and q.minLevel or 1) end
    if q.steps and q.steps > 1 then sub[#sub + 1] = L.STEP:format(q.step, q.steps) end
    if not q.outside then sub[#sub + 1] = L[SIDE_TEXT[q.side] or "FACTION_BOTH"] end
    if q.class then sub[#sub + 1] = ns.ClassTag() end
    sub[#sub + 1] = ns.XPText(q.id, level)
    d.sub:SetText(table.concat(sub, S.DOT))
    local state = q.state == "later" and q.why == "WHY_LEVEL" and "later" or q.state
    d.state:Set(L["STATE_" .. (state == "hidden" and "TAKE" or state):upper()] or "", STATE_COLOR[state] or S.MUTED)
    d.side:SetShown(SIDE_ICON[q.side] ~= nil)
    if SIDE_ICON[q.side] then d.side:SetIcon(SIDE_ICON[q.side]) end

    -- The three stages: whose turn it is, where each happens.
    local key = ns.selected
    local dungeon = ns.DungeonName(dungeonOf(key, level) or {}) or ""
    local insideText = S.IconTag(ns.Icon(key)) .. " " .. L.INSIDE_OF:format(dungeon)
    local stages = ns.Stages(q, key)
    for i, s in ipairs(d.stages) do
        local st = stages[i]
        s.tag:Set((st.state == "done" and L.STATE_DONE) or (st.state == "now" and L.STAGE_NOW) or nil,
                  st.state == "done" and S.GOOD or S.Accent())
        S.SetBorder(s.icon, (st.state == "done" and S.GOOD) or (st.state == "now" and S.Accent()) or S.RING)
        s.icon:SetAlpha(st.state == "wait" and 0.6 or 1)
        local rc = st.state == "done" and S.GOOD or S.EDGE
        s.rail:SetColorTexture(rc[1], rc[2], rc[3], st.state == "done" and 0.8 or rc[4] or 1)
        local faded = st.state == "done"
        s.title:SetTextColor(unpack(faded and S.MUTED or S.TEXT))
        if st.kind == "work" then
            s.icon:SetIcon(st.inside and ns.Icon(key) or S.TAB.quests)
            s.title:SetText(st.inside and L.INSIDE_OF:format(dungeon) or "")
            s.title:SetTextColor(unpack(faded and S.MUTED or S.GOLD))
            s.sub:SetText("")
            s.map:SetShown(st.inside and ns.PinEntrance(key, true))
        else
            s.icon:SetIcon(STAGE_ICONS[st.kind])
            local pin = st.area > 0 and st.x > 0
            if st.inside then
                s.title:SetText(st.who ~= "" and st.who or L.INSIDE)
                s.sub:SetText(insideText)
            elseif st.area > 0 then
                s.title:SetText(st.who ~= "" and st.who or "-")
                local zone, xy = whereLine("", st.area), spot(st.x, st.y)
                s.sub:SetText(zone .. ((zone ~= "" and xy ~= "") and S.DOT or "") .. xy)
            elseif st.who ~= "" then
                s.title:SetText(st.kind == "take" and L.FROM_ITEM:format(st.who) or st.who)
                s.sub:SetText("")
            else
                s.title:SetText(st.kind == "take" and L.INSIDE or "-")
                s.sub:SetText("")
            end
            s.map:SetShown(pin)
        end
        -- Without the map button, the place takes the stage's whole width.
        local edge = s.map:IsShown() and s.map or s
        local gap = s.map:IsShown() and -8 or 0
        s.title:SetPoint("RIGHT", edge, s.map:IsShown() and "LEFT" or "RIGHT", gap, 0)
        s.sub:SetPoint("RIGHT", edge, s.map:IsShown() and "LEFT" or "RIGHT", gap, 0)
    end

    -- The right column: the chain, the rewards, the dungeon's other quests.
    local rewards = ns.Rewards(q)
    local shownRew = math.min(#rewards, #d.rewards)
    for i, row in ipairs(d.rewards) do
        local r = rewards[i]
        row:SetShown(r ~= nil)
        if r then
            row.id = r.id
            row.icon:SetIcon(r.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:SetAlpha((r.name and not r.fits) and 0.35 or 1)
            S.SetBorder(row.icon, r.better and S.GOOD or S.BORDER)
            local name = r.name and (S.QualityHex(r.quality) .. r.name .. "|r") or ("#" .. r.id)
            local mark = r.better and ("  " .. S.Hex(S.GOOD) .. L.BETTER .. "|r")
                or (r.name and not r.fits and ("  " .. S.Hex(S.MUTED) .. L.NOT_FOR_YOU .. "|r")) or ""
            row.name:SetText(name .. mark)
        end
    end
    local hasChain, hasRew = #q.chain > 1, shownRew > 0
    local info, chain, rew, others = d.infoCard, d.chainCard, d.rewardCard, d.othersCard
    local room = (info:GetHeight() or 0) > 80 and info:GetHeight() or 306
    local rewH = hasRew and (36 + shownRew * REWARD_ROW + S.INSET) or 0
    local chainH = 0
    if hasChain then
        -- As high as its steps, at most down to the rewards (or the buttons).
        chainH = math.min(36 + #q.chain * CHAIN_ROW + S.INSET, room - (hasRew and (rewH + S.GAP) or 0))
    end
    -- The other quests of the list, in its order.
    local rest = {}
    for _, it in ipairs(ns.listItems or {}) do
        if it.quest and it.quest.id ~= q.id then rest[#rest + 1] = it end
    end
    local used = chainH + rewH + (hasChain and S.GAP or 0) + (hasRew and S.GAP or 0)
    local hasOthers = #rest > 0 and room - used >= 36 + S.INSET + 2 * OTHER_ROW
    local prev
    local function put(card, shown, height)
        card:SetShown(shown)
        if not shown then return end
        card:ClearAllPoints()
        if prev then card:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -S.GAP)
        else card:SetPoint("TOPLEFT", info, "TOPRIGHT", S.GAP, 0) end
        card:SetPoint("RIGHT", d, "RIGHT")
        if height then card:SetHeight(height) else card:SetPoint("BOTTOM", d.foot, "TOP", 0, S.GAP) end
        prev = card
    end
    put(chain, hasChain, chainH)
    put(rew, hasRew, rewH)
    put(others, hasOthers)
    if hasChain then
        chain:SetTitle(L.DETAIL_CHAIN, tostring(#q.chain))
        d.chain:SetData(q.chain)
        -- keep the shown step in sight
        local bar, view = rawget(d.chain, "bar"), tonumber(d.chain:GetHeight()) or 0
        for i, st in ipairs(q.chain) do
            if st.this and bar and view > 0 then
                local top, at = (i - 1) * CHAIN_ROW, tonumber(bar:GetValue()) or 0
                if top < at then bar:SetValue(top)
                elseif top + CHAIN_ROW > at + view then bar:SetValue(top + CHAIN_ROW - view) end
            end
        end
    end
    if hasOthers then
        others:SetTitle(L.DETAIL_OTHERS, tostring(#rest))
        d.others:SetData(rest)
        d.othersData = rest
    end
    -- With nothing for the right column, the way takes the whole page.
    local full = not (hasChain or hasRew or hasOthers)
    info:ClearAllPoints()
    info:SetPoint("TOPLEFT", d.topCard, "BOTTOMLEFT", 0, -S.GAP)
    info:SetPoint("BOTTOMLEFT", d.foot, "TOPLEFT", 0, S.GAP)
    if full then info:SetPoint("RIGHT", d, "RIGHT") else info:SetPoint("RIGHT", d, "CENTER", 20, 0) end

    -- The page's scroll takes its width from a resize; set it here too, for the first show.
    local cardW = (d:GetWidth() or 0) > 200 and (full and d:GetWidth() or d:GetWidth() / 2 + 20) or 0
    if cardW > 0 then d.infoBody:SetWidth(cardW - 2 * S.INSET - 10) end

    -- The work stage: the quest's own text, the objectives, the bosses, the mobs, what stands
    -- in the way, and its tip.
    local work = d.work
    local wide = math.max(160, (d.infoBody:GetWidth() or 0) - STAGE_ICON - 14)
    -- The height a wrapped text takes at this width, whole: the page scrolls, so nothing is cut.
    -- The game measures it on a hidden copy; where it cannot, a guess by its width.
    local function heightOf(t, width, line)
        local m = d.measure
        m:SetWidth(width)
        m:SetText(t:GetText() or "")
        local h = tonumber((m:GetStringHeight())) or 0
        local guess = math.max(1, math.ceil((tonumber((t:GetStringWidth())) or 0) * 1.12 / width))
        local lines = h > 0 and math.max(1, math.ceil(h / (line - 1) - 0.2)) or guess
        return lines
    end
    -- A stage's tip under what is above it, at y; returns the y under it.
    local function placeTip(st, text, y)
        local tip = st.tip
        tip:SetShown(text ~= nil and text ~= "")
        tip.full = tip:IsShown() and text or nil
        if not tip:IsShown() then return y end
        tip.text:SetText(text)
        local lines = heightOf(tip.text, wide - 32, TIP_LINE)
        tip.text:SetMaxLines(0)
        tip.text:SetHeight(lines * TIP_LINE)
        tip:SetHeight(lines * TIP_LINE + 10)
        tip:ClearAllPoints()
        tip:SetPoint("TOP", st, "TOP", 0, -y - 2)
        tip:SetPoint("LEFT", st, "LEFT", STAGE_ICON + 14, 0)
        tip:SetPoint("RIGHT", st, "RIGHT")
        return y + lines * TIP_LINE + 16
    end
    local y = LABEL_Y + (work.title:GetText() ~= "" and 40 or 20)
    local goals = ns.Goals(q)
    -- The game gives counted lines while the quest is in the log; the data's sentence says
    -- what it is about, over them or alone.
    local sentence = q.text or ""
    if #goals == 0 and #q.objectives > 0 then sentence = q.objectives[1].text end
    d.objText:SetText(sentence)
    d.objText:SetShown(sentence ~= "")
    if sentence ~= "" then
        local lines = heightOf(d.objText, wide, 16)
        d.objText:SetMaxLines(0)
        d.objText:SetHeight(lines * 16)
        d.objText:ClearAllPoints()
        d.objText:SetPoint("TOP", work, "TOP", 0, -y)
        d.objText:SetPoint("LEFT", work, "LEFT", STAGE_ICON + 14, 0)
        d.objText:SetPoint("RIGHT", work, "RIGHT")
        y = y + lines * 16 + 6
    end
    for i, r in ipairs(d.objRows) do
        local o = goals[i]
        r:SetShown(o ~= nil)
        if o then
            r.item = o.item
            r.icon:SetIcon(o.icon or (o.item and "Interface\\Icons\\INV_Misc_QuestionMark") or S.TAB.quests)
            r.icon:SetGlow(o.done and S.GOOD or S.RING)
            r.state:SetShown(o.have ~= nil or o.done)
            r.state:SetTexture(o.done and ICON_OK or WAIT_ICON)
            r.text:SetText(o.text or "")
            r.text:SetTextColor(unpack(o.done and S.MUTED or S.TEXT))
            r.count:SetText(o.have and (o.have .. "/" .. o.need) or "")
            r.count:SetTextColor(unpack(o.done and S.GOOD or S.WARN))
            r.bar:Set(o.done and 1 or (o.have and o.need > 0 and o.have / o.need) or 0, o.done and S.GOOD or nil)
            r:ClearAllPoints()
            r:SetPoint("TOP", work, "TOP", 0, -y)
            r:SetPoint("LEFT", work, "LEFT", STAGE_ICON + 14, 0)
            r:SetPoint("RIGHT", work, "RIGHT")
            y = y + OBJ_ROW
        end
    end
    local bosses = ns.QuestBosses(q, key)
    local named = {}
    for i, r in ipairs(d.bossRows) do
        local bo = bosses[i]
        r.b = bo
        r:SetShown(bo ~= nil)
        if bo then
            named[bo.name] = true
            local icon = ns.BossIcon(key, bo)
            local portrait = not icon and bo.display > 0 and SetPortraitTextureFromCreatureDisplayID
            if icon then r.pic.tex:SetTexture(icon)
            elseif portrait then r.pic.tex:SetTexture(nil); portrait(r.pic.tex, bo.display)
            else r.pic.tex:SetTexture(nil) end
            r.num:SetText((icon or portrait) and "" or tostring(bo.n))
            local level = bo.min <= 0 and SKULL_TAG or (bo.min == bo.max and tostring(bo.min) or (bo.min .. "-" .. bo.max))
            local color = bo.min <= 0 and S.BAD or ns.DiffColor(ns.Difficulty(bo.max, ns.level or 1))
            r.name:SetText(bo.name)
            r.sub:SetText(S.Hex(color) .. level .. "|r" .. (bo.rare and "" or (S.DOT .. L.BOSS_N:format(bo.n, bo.of))))
            r.go:SetText(L.BOSS_PAGE .. " »")
            r:ClearAllPoints()
            r:SetPoint("TOP", work, "TOP", 0, -y)
            r:SetPoint("LEFT", work, "LEFT", STAGE_ICON + 14, 0)
            r:SetPoint("RIGHT", work, "RIGHT")
            y = y + BOSS_ROW
        end
    end
    local function lineAt(t, text)
        t:SetText(text)
        t:SetShown(text ~= "")
        if text == "" then return end
        t:ClearAllPoints()
        t:SetPoint("TOP", work, "TOP", 0, -y - 2)
        t:SetPoint("LEFT", work, "LEFT", STAGE_ICON + 14, 0)
        t:SetPoint("RIGHT", work, "RIGHT")
        y = y + 20
    end
    -- The mobs that are no boss of the list above.
    local mobs = {}
    for _, m in ipairs(q.targets or {}) do if not named[m] then mobs[#mobs + 1] = m end end
    lineAt(d.mobs, #mobs > 0 and (L.DETAIL_MOBS .. ":  " .. S.Hex(S.TEXT) .. table.concat(mobs, ", ") .. "|r") or "")
    local need
    for _, st in ipairs(q.chain) do if st.missing then need = st end end
    if need then
        lineAt(d.need, L.REQUIRES:format(need.name))
    elseif q.state == "later" and q.why == "WHY_LEVEL" then
        lineAt(d.need, L.WHY_LEVEL:format(q.minLevel))
    elseif q.state == "later" then
        lineAt(d.need, ns.NeedText(q.need))
    else
        lineAt(d.need, "")
    end
    -- A stage that is done needs no tip any more.
    local function tipOf(i) return stages[i].state ~= "done" and stages[i].tip or nil end
    y = placeTip(work, tipOf(2), y)

    -- The two ends: who and where, then the tip.
    local function endHeight(i)
        local st = d.stages[i]
        local h = LABEL_Y + 37 + (st.sub:GetText() ~= "" and 18 or 0)
        return math.max(i == 3 and STAGE_MIN - 14 or STAGE_MIN, placeTip(st, tipOf(i), h) + 4)
    end
    local takeH, turnH = endHeight(1), endHeight(3)
    local workH = math.max(y + 8, STAGE_MIN)

    -- Under the way: the XP and the first reward, then the chain's next steps.
    local gives = {}
    gives[#gives + 1] = ns.XPText(q.id, level)
    local r1 = rewards[1]
    if r1 then
        gives[#gives + 1] = (r1.name and (S.QualityHex(r1.quality) .. r1.name .. "|r") or ("#" .. r1.id))
            .. (#rewards > 1 and ("  " .. S.Hex(S.FAINT) .. "+" .. (#rewards - 1) .. "|r") or "")
    end
    local after, seen = {}, false
    for _, st in ipairs(q.chain) do
        if seen and #after < 2 then after[#after + 1] = S.Hex(S.TEXT) .. st.name .. "|r" end
        if st.this then seen = true end
    end
    d.summary.gives:SetText(table.concat(gives, S.DOT))
    d.summary.next:SetText(#after > 0 and L.THEN_STEPS:format(table.concat(after, " » ")) or "")
    local sumLines = (#gives > 0 and 1 or 0) + (#after > 0 and 1 or 0)
    local sumH = sumLines > 0 and (sumLines * 16 + 12) or 0
    d.summary:SetShown(sumH > 0)
    if sumLines == 1 and #gives == 0 then
        d.summary.gives:SetText(d.summary.next:GetText()); d.summary.next:SetText("")
    end

    -- The stages fill the card's height, so the way reaches its bottom; a long one scrolls.
    room = room - 2 * S.INSET
    local total = takeH + workH + turnH + (sumH > 0 and sumH + S.GAP or 0)
    if room > total then
        local spare = math.min(room - total, 60)
        takeH, workH = takeH + math.floor(spare / 3), workH + math.floor(spare / 3)
        total = total + 2 * math.floor(spare / 3)
    end
    d.stages[1]:SetHeight(takeH)
    d.stages[2]:SetHeight(workH)
    d.stages[3]:SetHeight(turnH)
    if sumH > 0 then
        d.summary:SetHeight(sumH)
        d.summary:ClearAllPoints()
        d.summary:SetPoint("TOP", d.infoBody, "TOP", 0, -math.max(total - sumH, room - sumH))
        d.summary:SetPoint("LEFT", d.infoBody, "LEFT")
        d.summary:SetPoint("RIGHT", d.infoBody, "RIGHT")
    end
    d.infoPage:SetContent(math.max(total, sumH > 0 and room or 0))
    if d.shownId ~= q.id then
        d.shownId = q.id
        local bar = d.infoPage.scroll.bar
        if bar then bar:SetValue(0) end
    end

    local at
    for i, id in ipairs(ns.listIds or {}) do if id == q.id then at = i end end
    d.prev:SetEnabled(at ~= nil and at > 1)
    d.next:SetEnabled(at ~= nil and at < #(ns.listIds or {}))
    local inLog = q.state == "log"
    fitIcon(d.track, inLog and ns.Tracked(q.id) and L.UNTRACK or L.TRACK)
    d.track:SetEnabled(inLog)
    d.share:SetEnabled(inLog)
    fitIcon(d.hide, ns.Hidden(q.id) and L.UNHIDE or L.HIDE)
    d.hide:SetEnabled(not q.outside)
    local others = inLog and ns.GroupOn(q.id) or {}
    d.status:SetText(#others > 0 and L.TT_GROUP:format(table.concat(others, ", ")) or "")
    if not d.note:HasFocus() then d.note:SetText(ns.Note("q" .. q.id)) end
end

local SUB_INDENT = 38 -- a setting under another one starts where that one's text starts
local function buildSettings(parent)
    -- It scrolls: long texts in some languages take two lines and the hub may be short.
    local page = S.ScrollPage(parent, S.WIDE_W - 2 * S.PAD)
    local inner = page.inner
    local sw = {}
    for _, o in ipairs({ { "warnEnter", L.OPT_ENTER, L.OPT_ENTER_D }, { "remind", L.OPT_REMIND, L.OPT_REMIND_D },
                         { "wishAlert", L.OPT_WISH, L.OPT_WISH_D }, { "learn", L.OPT_LEARN, L.OPT_LEARN_D },
                         { "keys", L.OPT_KEYS, L.OPT_KEYS_D }, { "tomtom", L.OPT_TOMTOM, L.OPT_TOMTOM_D },
                         { "hideLater", L.OPT_LATER, L.OPT_LATER_D },
                         { "worldMap", L.OPT_WORLDMAP, L.OPT_WORLDMAP_D },
                         { "runTracker", L.OPT_RUN, L.OPT_RUN_D },
                         { "runRares", L.OPT_RUN_RARES, L.OPT_RUN_RARES_D, under = "runTracker" } }) do
        local key = o[1]
        sw[#sw + 1] = { o[2], o[3], function() return ns.Get(key) end, function(v)
            ns.Set(key, v)
            if key == "worldMap" and v then ns.HookWorldMap() end
            if key == "runTracker" and settings then
                for _, x in ipairs(settings) do if x.under then x.dim() end end
            end
        end, icon = ns.OPT_ICON[key], under = o.under }
    end
    -- how high the run tracker may be: a number, so a stepper (the panel's bottom edge sets it too)
    local stepper = S.Stepper(inner, function() return ns.RunHeight() end, function(v)
        ns.Set("runHeight", ns.RunHeightClamp(v))
    end, ns.RUN_H_STEP, ns.RUN_H_MIN, ns.RUN_H_MAX, nil, 110)
    if stepper.AllowTyping then stepper:AllowTyping() end
    sw[#sw + 1] = { L.OPT_RUN_H, L.OPT_RUN_H_D, control = stepper, icon = ns.OPT_ICON.runHeight, under = "runTracker" }
    if ns.alone then
        -- the quest tracker's height: in the hub's Unlock mode, so here only while it stands alone
        sw[#sw + 1] = { L.OPT_TRACK_H, L.OPT_TRACK_H_D, control = S.HeightStepper(inner, ns.TRACK_HEIGHT),
                        icon = "Interface\\Icons\\INV_Misc_Note_06" }
    end
    local card, h = S.SettingsCard(inner, L.SET_SWITCHES, sw)
    settings = {}
    ns.runHeightStepper = stepper
    for i, row in ipairs(card.rows) do
        local x = { row = row, get = sw[i][3], under = sw[i].under, control = sw[i].control }
        if x.under then
            -- a setting under another one: indented, and dim with its switch off while that one is off
            if row.icon then
                row.icon:ClearAllPoints()
                row.icon:SetPoint("LEFT", SUB_INDENT, 0)
            end
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", SUB_INDENT + 38, -9)
            row.label:SetPoint("TOPRIGHT", x.control and -(110 + 12) or -56, -9)
            function x.dim()
                local on = ns.Get(x.under) == true
                if x.control then
                    x.control:SetLocked(not on)
                else
                    row.switch:SetEnabled(on)
                end
                row:SetAlpha(on and 1 or 0.45)
            end
            x.dim()
        end
        settings[#settings + 1] = x
    end
    card:SetPoint("TOPLEFT")
    card:SetPoint("TOPRIGHT")
    card:SetHeight(h)
    local note = S.Note(inner, 12)
    note:SetPoint("TOPLEFT", card, "BOTTOMLEFT", S.INSET, -S.GAP)
    note:SetPoint("RIGHT", -S.INSET, 0)
    note:SetText(L.READY_MOVED)
    page:SetContent(h + S.GAP + 34)
    return page
end

-- The Chains tab: every chain of the dungeon as a lane of its steps, first step first. A chain
-- that branches from another one stands under it, indented, named by the step it comes after.
local chainPage
local PILL_H, PILL_GAP, LANE_PAD, BRANCH_IN, PILL_MAX = 28, 22, 8, 26, 250
local STEP_MARK = {
    done = "Interface\\RaidFrame\\ReadyCheck-Ready", ready = ns.QUEST_ART.ready,
    now = ns.QUEST_ART.log, take = ns.QUEST_ART.take,
}
local STEP_WORD = { done = "Q_DONE", ready = "TR_READY", now = "Q_LOG", take = "Q_TAKE", later = "Q_LATER" }
local function stepColor(state)
    if state == "done" then return S.FAINT end
    if state == "ready" or state == "take" then return S.GOOD end
    if state == "now" then return S.Accent() end
    return S.MUTED
end

local function chainPill(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(PILL_H)
    S.Box(b, S.SURFACE, S.CARD_EDGE, S.R_MD)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(14, 14)
    b.mark:SetPoint("LEFT", 7, 0)
    b.num = S.Text(b, 12, S.FAINT, nil, "bold")
    b.num:SetPoint("CENTER", b, "LEFT", 14, 0)
    b.text = S.Text(b, 12)
    b.text:SetPoint("LEFT", 25, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    -- The dungeon's icon at the right: this step's work is done inside the dungeon.
    b.inside = S.IconBox(b, 16)
    b.inside:SetPoint("RIGHT", -6, 0)
    b.arrow = S.Text(b, 12, S.FAINT)
    b.arrow:SetPoint("RIGHT", b, "LEFT", -7, 0)
    b.arrow:SetText("»")
    b:SetScript("OnClick", function(self)
        if not self.step then return end
        local id, from = self.step.id, self.from
        tabs:Select(3)
        ns.OpenQuest(id, from ~= id and from or nil)
    end)
    b:SetScript("OnEnter", function(self)
        local s = self.step
        S.SetBorder(self, S.Accent())
        if not (GameTooltip and s) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(s.name, 1, 0.82, 0)
        local c = stepColor(s.state)
        local word = L[STEP_WORD[s.state] or "Q_LATER"]
        if s.minLevel then word = word .. S.DOT .. L.FROM_LEVEL:format(s.minLevel) end
        GameTooltip:AddLine(word, c[1], c[2], c[3])
        if s.where and s.where ~= "" then GameTooltip:AddLine(s.where, 1, 1, 1, true) end
        if s.inside then GameTooltip:AddLine(L.INSIDE_OF:format(ns.DungeonName(ns.selected)), 0.7, 0.7, 0.7, true) end
        if s.opens then GameTooltip:AddLine(L.CS_OPENS:format(#s.opens), 0.7, 0.7, 0.7, true) end
        GameTooltip:AddLine(L.CM_HINT, 0.5, 0.5, 0.5, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        S.SetBorder(self, self.edge or S.CARD_EDGE)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end

local function buildChainPage(parent)
    local p = CreateFrame("Frame", nil, parent)
    chainPage = p
    p.sum = S.Text(p, 13, S.MUTED)
    p.sum:SetPoint("TOPLEFT", 2, -2)
    p.sum:SetWordWrap(false)
    p.legend = S.Text(p, 12, S.MUTED)
    p.legend:SetPoint("TOPRIGHT", -12, -2)
    p.legend:SetWordWrap(false)
    local parts = {}
    for _, st in ipairs({ "done", "ready", "now", "take" }) do
        parts[#parts + 1] = "|T" .. STEP_MARK[st] .. ":13|t " .. L[STEP_WORD[st]]
    end
    p.legendBase = table.concat(parts, "   ")
    p.legend:SetText(p.legendBase)
    p.page = S.ScrollPage(p, S.WIDE_W - 2 * S.PAD)
    p.page:SetPoint("TOPLEFT", 0, -24)
    p.page:SetPoint("BOTTOMRIGHT")
    p.empty = S.Empty(p)
    p.empty.title:SetText(L.CM_EMPTY)
    p.empty.sub:SetText("")
    p.lanes, p.pills = {}, {}
    return p
end

-- The lanes as plain data, for the tests: { { from, steps = { ids } } }, the single quests last.
function ns.ChainLanes()
    local out = {}
    if not chainPage then return out end
    for _, l in ipairs(chainPage.shown or {}) do out[#out + 1] = l end
    return out
end

function fillChainPage(level)
    local p = chainPage
    local map = ns.selected and ns.ChainMap(ns.selected, level) or { lanes = {}, singles = {}, chains = 0, quests = 0, done = 0 }
    local inner = p.page.inner
    local width = math.max(200, (inner:GetWidth() or 0) > 1 and inner:GetWidth() or (S.WIDE_W - 2 * S.PAD - 10))
    p.sum:SetText(S.Emph(L.CM_SUM:format(map.chains, map.quests, map.done)))
    local rows = {}
    for _, l in ipairs(map.lanes) do rows[#rows + 1] = l end
    if #map.singles > 0 then rows[#rows + 1] = { steps = map.singles, single = true } end
    p.empty:SetShown(#rows == 0)
    p.page:SetShown(#rows > 0)
    p.legend:SetShown(#rows > 0)
    -- The legend also names the dungeon's icon: a step done inside the dungeon.
    if ns.selected then
        p.legend:SetText(p.legendBase .. "   " .. S.IconTag(ns.Icon(ns.selected)) .. " " .. L.CM_INSIDE)
    end
    p.shown = {}
    local used, y = 0, 0
    for i, l in ipairs(rows) do
        local lane = p.lanes[i]
        if not lane then
            lane = CreateFrame("Frame", nil, inner)
            S.Box(lane, S.SURFACE, S.CARD_EDGE, S.R_LG)
            lane.label = S.Text(lane, 12, S.GOLD_DIM, nil, "bold")
            lane.label:SetPoint("TOPLEFT", LANE_PAD + 2, -LANE_PAD)
            lane.label:SetPoint("RIGHT", -LANE_PAD, 0)
            lane.label:SetJustifyH("LEFT")
            lane.label:SetWordWrap(false)
            p.lanes[i] = lane
        end
        local indent = l.from and BRANCH_IN or 0
        local label = l.single and L.CM_SINGLE or (l.from and L.CM_AFTER:format(l.from.name)) or nil
        lane.label:SetShown(label ~= nil)
        lane.label:SetText(label and S.Upper(label) or "")
        local laneW = width - indent
        local x, ly = LANE_PAD, LANE_PAD + (label and 18 or 0)
        local ids = {}
        for n, s in ipairs(l.steps) do
            used = used + 1
            local b = p.pills[used]
            if not b then b = chainPill(inner); p.pills[used] = b end
            b:SetParent(lane)
            b.step, b.from = s, (not l.single) and l.key or nil
            local c = stepColor(s.state)
            local mark = STEP_MARK[s.state]
            b.mark:SetShown(mark ~= nil)
            if mark then b.mark:SetTexture(mark) end
            b.num:SetShown(mark == nil)
            b.num:SetText(l.single and S.DOT_MARK or tostring(s.n or n))
            b.text:SetText(s.name)
            b.text:SetTextColor(c[1], c[2], c[3])
            b.edge = (s.state == "now" or s.state == "ready" or s.state == "take") and S.EDGE or S.CARD_EDGE
            S.SetBorder(b, b.edge)
            local inside = s.inside and true or false
            b.inside:SetShown(inside)
            if inside then b.inside:SetIcon(ns.Icon(ns.selected)) end
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", 25, 0)
            b.text:SetPoint("RIGHT", inside and -26 or -8, 0)
            local w = math.min(PILL_MAX, math.floor((b.text:GetStringWidth() or 0) + 36 + (inside and 18 or 0)))
            w = math.max(60, math.min(w, laneW - 2 * LANE_PAD))
            b:SetWidth(w)
            local arrow = (not l.single) and n > 1
            local gap = (x > LANE_PAD) and (l.single and 6 or PILL_GAP) or 0
            if x + gap + w > laneW - LANE_PAD and x > LANE_PAD then
                x, ly, gap = LANE_PAD + (arrow and PILL_GAP or 0), ly + PILL_H + 6, 0
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", lane, "TOPLEFT", x + gap, -ly)
            b.arrow:SetShown(arrow)
            b:Show()
            x = x + gap + w
            ids[#ids + 1] = s.id
        end
        local h = ly + PILL_H + LANE_PAD
        lane:ClearAllPoints()
        lane:SetPoint("TOPLEFT", inner, "TOPLEFT", indent, -y)
        lane:SetSize(laneW, h)
        lane:Show()
        y = y + h + 6
        local ins = {}
        for _, s in ipairs(l.steps) do if s.inside then ins[s.id] = true end end
        p.shown[#p.shown + 1] = { from = l.from and l.from.id or nil, single = l.single, steps = ids, inside = ins }
    end
    for i = #rows + 1, #p.lanes do p.lanes[i]:Hide() end
    for i = used + 1, #p.pills do p.pills[i]:Hide(); p.pills[i].arrow:Hide() end
    p.page:SetContent(y)
end

-- The Map tab: the dungeon's floor drawn as a parchment map (Maps/<KEY><floor>.tga) with no
-- route on it (owner's request of 2026-12-01), the bosses as their pictures in a ring of their
-- state (ns.MapView) and, on a map of several floors, a green crosshair where the player came
-- onto the floor (ns.MapCameFrom). The map takes the whole card; over its
-- bottom edge lies the boss strip, the faces of the bosses in run order, a pill per floor
-- (owner's pick of 2026-11-29). A first click on a face or a pin shows that boss closer
-- (ns.MapCamera with a focus), a second one opens its page (ns.MapClick).
local MAP_DIR = "Interface\\AddOns\\Gulli-DungeonPrep\\Maps\\"
local MAP_EDGE = 8 -- New run and Whole floor lie on the map, this far in from its corners
local MAP_PIN, MAP_PIN_NEXT, MAP_PIN_SIDE, MAP_LINK = 26, 32, 20, 24
local MAP_LABEL_INK = { 0.93, 0.84, 0.64 }
local MAP_SHEET_TILE = 256 -- Maps/Sheet's size; it grows with the picture, so its grain matches
local CASING = { 0.09, 0.06, 0.03, 0.85 }
-- The ring of a pin or a face by state: killed green, the next one blue, later ones pale,
-- rare grey; the picked one gets a gold ring round it.
local PIN_RING = {
    done = { 0.36, 0.78, 0.40, 1 },
    next = { 0.38, 0.74, 1.00, 1 },
    ahead = { 0.86, 0.80, 0.66, 0.75 },
    skip = { 0.50, 0.47, 0.44, 0.8 },
    side = { 0.60, 0.57, 0.52, 0.85 },
}
local PICKED = { S.GOLD[1], S.GOLD[2], S.GOLD[3], 1 }
local MAP_STATE_TEXT = { done = "MAP_DONE", skip = "MAP_SKIP", next = "MAP_NEXT", ahead = "MAP_AHEAD", side = "MAP_SIDE" }
local mapPage
-- The dungeon the map shows: the one the world map shows it for, else the journal's.
function wm.mapKey() return wm.on and wm.on.key or ns.selected end
-- A click on the map redraws only the map while it lies in the world map.
function wm.redraw()
    if wm.on then return fillMapPage() end
    ns.Refresh()
end
local placeCanvas -- below: moves the map under a camera

local function mapDot(canvas, x, y, size, c, sub)
    canvas.dotsUsed = canvas.dotsUsed + 1
    local d = canvas.dots[canvas.dotsUsed]
    if not d then
        d = canvas:CreateTexture(nil, "ARTWORK")
        d:SetTexture(S.ROUND)
        canvas.dots[canvas.dotsUsed] = d
    end
    if d.SetDrawLayer then d:SetDrawLayer("ARTWORK", sub) end
    d:SetSize(size, size)
    d:SetVertexColor(c[1], c[2], c[3], c[4])
    d:ClearAllPoints()
    d:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
    d:Show()
end

-- The colours of the bosses' fight zones (ns.MAP_ZONES).
local MAP_ZONE_INK = {
    fire = { 0.86, 0.26, 0.18 },
    arcane = { 0.66, 0.38, 0.92 },
}

-- What a stop of the map is called: a group that is one stop of the run by the group's name.
local function stopName(b)
    if b and b.group and b.group.one then return ns.GroupName(b.group) end
    return b and b.name or "?"
end

local function mapTip(self)
    local s, b = self.stop, self.boss
    if not s then return end
    GameTooltip:SetOwner(self, self.tipAnchor or "ANCHOR_RIGHT")
    GameTooltip:AddLine(stopName(b), S.GOLD[1], S.GOLD[2], S.GOLD[3])
    if b and b.tag ~= "" then GameTooltip:AddLine(b.tag, S.MUTED[1], S.MUTED[2], S.MUTED[3]) end
    if b then
        local lv = b.min <= 0 and SKULL_TAG or (b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max))
        local line = L.LEVEL:format(lv)
        if s.n and b.of then line = line .. S.DOT .. L.BOSS_N:format(s.n, b.of) end
        GameTooltip:AddLine(line, S.TEXT[1], S.TEXT[2], S.TEXT[3])
    end
    local st = MAP_STATE_TEXT[s.state]
    local sc = s.state == "done" and S.GOOD or (s.state == "skip" and S.FAINT or S.MUTED)
    if st then GameTooltip:AddLine(L[st], sc[1], sc[2], sc[3]) end
    if b and #b.spells > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.ABILITIES, S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3])
        for i = 1, math.min(4, #b.spells) do
            GameTooltip:AddLine(b.spells[i].name, S.TEXT[1], S.TEXT[2], S.TEXT[3])
        end
    end
    if b and #b.loot > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.TAB_LOOT, S.GOLD_DIM[1], S.GOLD_DIM[2], S.GOLD_DIM[3])
        for i = 1, math.min(4, #b.loot) do
            local l = b.loot[i]
            local name = l.name and (S.QualityHex(l.quality) .. l.name .. "|r") or "..."
            if (l.pct or 0) > 0 then
                GameTooltip:AddDoubleLine(name, l.pct .. "%", 1, 1, 1, S.FAINT[1], S.FAINT[2], S.FAINT[3])
            else
                GameTooltip:AddLine(name)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.mapSel == s.npc and L.MAP_OPEN or L.MAP_SHOW, S.FAINT[1], S.FAINT[2], S.FAINT[3])
    GameTooltip:Show()
end

-- A way to another floor (the stairs at the end of a floor, the way back up at the start of
-- the next) and the entrance: a round icon alone, its words only in its tooltip (owner's
-- request of 2026-11-28). A click on a way shows that floor.
-- The floor numbers are pictures (owner's request of 2026-12-01): carved gold digits with
-- serpent knotwork, Art/Digits.tga, ten cells of `ns.DIGIT_ART.cell` in a row, cut by
-- tools/dungeonprep/digits.py (which prints ns.DIGIT_W, each digit's width per its height).
ns.DIGIT_ART = { path = "Interface\\AddOns\\Gulli-DungeonPrep\\Art\\Digits", cell = 200, w = 2048, h = 256 }
ns.DIGIT_W = { 0.762, 0.547, 0.688, 0.672, 0.750, 0.676, 0.719, 0.699, 0.719, 0.703 }
ns.PLAQUE = 1.9 -- the plaque under a floor's number, per the digits' height

-- A row of digit pictures on `parent`; :Set(number, height) lays them out round its centre and
-- gives back the width they take.
local function newDigits(parent, layer)
    local row = { tex = {}, parent = parent, layer = layer or "OVERLAY" }
    function row:Set(number, height, dim)
        local text = tostring(number or "")
        local total, gap = 0, -height * 0.06
        for i = 1, #text do
            local d = tonumber(text:sub(i, i)) or 0
            total = total + (ns.DIGIT_W[d + 1] or 0.7) * height + (i > 1 and gap or 0)
        end
        local x = -total / 2
        for i = 1, math.max(#text, #self.tex) do
            local t = self.tex[i]
            if i <= #text then
                if not t then
                    t = self.parent:CreateTexture(nil, self.layer)
                    t:SetTexture(ns.DIGIT_ART.path)
                    self.tex[i] = t
                end
                local d = tonumber(text:sub(i, i)) or 0
                local w = (ns.DIGIT_W[d + 1] or 0.7) * height
                local A = ns.DIGIT_ART
                local px = (ns.DIGIT_W[d + 1] or 0.7) * A.h
                local left = d * A.cell + (A.cell - px) / 2
                t:SetTexCoord(left / A.w, (left + px) / A.w, 0, 1)
                t:SetSize(w, height)
                t:ClearAllPoints()
                t:SetPoint("LEFT", self.parent, "CENTER", x, 0)
                t:SetVertexColor(dim and 0.62 or 1, dim and 0.62 or 1, dim and 0.62 or 1, 1)
                t:Show()
                x = x + w + gap
            elseif t then
                t:Hide()
            end
        end
        return total
    end
    return row
end
ns.NewDigits = newDigits

local LINK_ICON = { down = "Interface\\AddOns\\Gulli-DungeonPrep\\Art\\StairsDown",
    up = "Interface\\AddOns\\Gulli-DungeonPrep\\Art\\StairsUp" } -- tools/dungeonprep/art.py
local function mapLink(canvas)
    local b = CreateFrame("Button", nil, canvas)
    b:SetSize(MAP_LINK, MAP_LINK)
    b:SetFrameLevel((tonumber(canvas:GetFrameLevel()) or 1) + 6)
    b.icon = S.IconBox(b, MAP_LINK)
    b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.tip or "", S.GOLD[1], S.GOLD[2], S.GOLD[3])
        if self.floor then GameTooltip:AddLine(L.MAP_GO_FLOOR, S.FAINT[1], S.FAINT[2], S.FAINT[3]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if not self.floor then return end
        GameTooltip:Hide()
        ns.MapGoFloor(self.floor)
        wm.redraw()
    end)
    return b
end

-- A way's icon at x, y: under the floor tabs or New run it moves down, out from under them.
-- Its place joins `taken`. Returns the y it stands at.
local function placeLink(x, y, taken)
    local r, gap = MAP_LINK / 2, 4
    local icon = { x - r, y - r, x + r, y + r }
    for _ = 1, 4 do
        local moved = false
        for _, t in ipairs(taken) do
            if (t.fixed or t.pin) and icon[3] > t[1] and icon[1] < t[3] and icon[4] > t[2] and icon[2] < t[4] then
                if t.pin then
                    -- a boss stands on the way's end: the icon steps aside, never over the boss
                    if x < (t[1] + t[3]) / 2 then x = t[1] - r - gap else x = t[3] + r + gap end
                else
                    y = t[4] + r + gap
                end
                icon = { x - r, y - r, x + r, y + r }
                moved = true
            end
        end
        if not moved then break end
    end
    taken[#taken + 1] = icon
    return y, x
end
ns.MapPlaceLink = placeLink

-- Where the player came onto this floor (owner's request of 2026-12-01): a green dot in a ring
-- with a crosshair, in place of that way's icon. A click shows the floor it came from.
local CAME = S.GOOD
-- The entrance gets a bigger one (`big`), on every map, also of one floor (owner's request of
-- 2026-12-01: "you enter here" in place of the entrance's icon).
local function cameMark(canvas, big)
    local k = big and 1.5 or 1
    local b = CreateFrame("Button", nil, canvas)
    b:SetSize((MAP_LINK + 10) * k, (MAP_LINK + 10) * k)
    b:SetFrameLevel((tonumber(canvas:GetFrameLevel()) or 1) + 7)
    local disc = S.Circle(b, (MAP_LINK + 6) * k, { CAME[1], CAME[2], CAME[3], 0.25 }, "BACKGROUND", 1)
    disc:SetPoint("CENTER")
    local ring = S.Circle(b, (MAP_LINK - 4) * k, CAME, "BORDER", 1)
    ring:SetPoint("CENTER")
    local hole = S.Circle(b, (MAP_LINK - 4) * k - 4, CASING, "BORDER", 2)
    hole:SetPoint("CENTER")
    local dot = S.Circle(b, 8 * k, CAME, "ARTWORK", 1)
    dot:SetPoint("CENTER")
    -- the crosshair: four short strokes through the ring
    local r, len = (MAP_LINK - 4) * k / 2, 7 * k
    for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
        local t = b:CreateTexture(nil, "ARTWORK", nil, 2)
        t:SetColorTexture(CAME[1], CAME[2], CAME[3], 1)
        if d[1] == 0 then t:SetSize(2, len) else t:SetSize(len, 2) end
        t:SetPoint("CENTER", b, "CENTER", d[1] * (r + 1), d[2] * (r + 1))
    end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.tip or "", CAME[1], CAME[2], CAME[3])
        if self.floor then GameTooltip:AddLine(L.MAP_GO_FLOOR, S.FAINT[1], S.FAINT[2], S.FAINT[3]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if not self.floor then return end
        GameTooltip:Hide()
        ns.MapGoFloor(self.floor)
        wm.redraw()
    end)
    return b
end

local function fillLink(b, x, y, icon, text, floor, ring, taken)
    b.floor = floor
    b.tip = text
    b.icon:SetIcon(icon)
    b.icon:SetGlow(ring)
    y, x = placeLink(x, y, taken)
    b:ClearAllPoints()
    b:SetPoint("CENTER", b:GetParent(), "TOPLEFT", x, -y)
    b:Show()
end


local function ringOf(s)
    return PIN_RING[s.kind ~= "boss" and s.state ~= "done" and "side" or s.state] or PIN_RING.ahead
end

-- The boss's picture in an S.IconBox of `size`: the journal's, else its portrait, else the first
-- letter of its name. Returns whether a picture shows.
local function paintFace(box, letter, size, b, key, s)
    box:SetSize(size, size)
    box.ring:SetSize(size, size)
    box.bg:SetSize(size - 2, size - 2)
    box.tex:SetSize(size - 2, size - 2)
    local icon = b and ns.BossIcon(key, b)
    local portrait = not icon and b and (b.display or 0) > 0 and SetPortraitTextureFromCreatureDisplayID
    if icon then
        box.tex:SetTexture(icon)
    elseif portrait then
        box.tex:SetTexture(nil)
        portrait(box.tex, b.display)
    else
        box.tex:SetTexture(nil)
    end
    local first = b and b.name and b.name:match("^[%z\1-\127\194-\244][\128-\191]*") or (s.n and tostring(s.n)) or "?"
    letter:SetText((icon or portrait) and "" or first)
    if box.tex.SetDesaturated then box.tex:SetDesaturated(s.state == "skip") end
    box:SetGlow({ 0.12, 0.09, 0.06, 1 })
    return (icon or portrait) and true or false
end

-- A boss picked on the map or in the strip: the first click shows it, the second opens its page.
local function pickBoss(npc)
    -- the release of a drag that began on a pin is no click
    local t = mapPage and mapPage.dragEnd
    if t and GetTime and GetTime() - t < 0.2 then return end
    GameTooltip:Hide()
    if ns.MapClick(ns.MapView(wm.mapKey()), npc) == "page" then
        ns.mapSel = nil
        ns.boss, ns.modelBoss = npc, npc
        if wm.on then return ns.WorldMapToJournal() end
        ns.ShowTab(1)
    else
        wm.redraw()
    end
end

local function mapPin(canvas)
    local pin = CreateFrame("Button", nil, canvas)
    pin:SetFrameLevel((tonumber(canvas:GetFrameLevel()) or 1) + 4)
    -- a drag that starts on a pin moves the map too
    if pin.RegisterForDrag then pin:RegisterForDrag("LeftButton") end
    pin:SetScript("OnDragStart", function() if mapPage.dragStart then mapPage.dragStart() end end)
    pin:SetScript("OnDragStop", function() if mapPage.dragStop then mapPage.dragStop() end end)
    -- the gold ring of the picked boss, and a light while the mouse is on its face
    pin.focus = S.Circle(pin, MAP_PIN + 22, { 1, 0.95, 0.80, 0.30 }, "BACKGROUND", -8)
    pin.focus:SetPoint("CENTER")
    pin.focus:Hide()
    pin.sel = S.Circle(pin, MAP_PIN + 14, PICKED, "BACKGROUND", -8)
    pin.sel:SetPoint("CENTER")
    pin.sel:Hide()
    pin.casing = S.Circle(pin, MAP_PIN + 9, CASING, "BACKGROUND", -7)
    pin.casing:SetPoint("CENTER")
    pin.halo = S.Circle(pin, MAP_PIN + 6, PIN_RING.ahead, "BACKGROUND", -6)
    pin.halo:SetPoint("CENTER")
    pin.icon = S.IconBox(pin, MAP_PIN)
    pin.icon:SetPoint("CENTER")
    -- on the icon's own frame, which lies over the pin's textures
    pin.done = pin.icon:CreateTexture(nil, "OVERLAY")
    pin.done:SetSize(16, 16)
    pin.done:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", 5, -5)
    pin.done:SetTexture(ICON_OK)
    pin.num = S.Text(pin.icon, 13, nil, nil, "bold")
    pin.num:SetPoint("CENTER", pin, "CENTER")
    -- the boss's place in the order, a small disc at the top right
    pin.badge = CreateFrame("Frame", nil, pin)
    pin.badge:SetSize(16, 16)
    pin.badge:SetPoint("CENTER", pin, "TOPRIGHT", -1, -1)
    pin.badge:SetFrameLevel((tonumber(pin:GetFrameLevel()) or 1) + 3)
    pin.badge.ring = S.Circle(pin.badge, 16, PIN_RING.ahead, "BACKGROUND", 1)
    pin.badge.ring:SetPoint("CENTER")
    pin.badge.fill = S.Circle(pin.badge, 14, S.SOLID, "BACKGROUND", 2)
    pin.badge.fill:SetPoint("CENTER")
    pin.badge.text = S.Text(pin.badge, 12, S.TEXT, nil, "bold")
    pin.badge.text:SetPoint("CENTER", 0, 0)
    pin:SetScript("OnEnter", mapTip)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pin:SetScript("OnClick", function(self) if self.stop then pickBoss(self.stop.npc) end end)
    return pin
end

local function fillPin(pin, s, b, key)
    pin.stop, pin.boss = s, b
    local size = s.kind ~= "boss" and MAP_PIN_SIDE or (s.state == "next" and MAP_PIN_NEXT or MAP_PIN)
    pin:SetSize(size, size)
    local ring = ringOf(s)
    local thick = s.state == "next" and 4 or 3
    pin.halo:SetSize(size + thick * 2, size + thick * 2)
    pin.halo:SetVertexColor(ring[1], ring[2], ring[3], ring[4])
    pin.casing:SetSize(size + thick * 2 + 3, size + thick * 2 + 3)
    pin.focus:SetSize(size + 22, size + 22)
    pin.sel:SetSize(size + thick * 2 + 9, size + thick * 2 + 9)
    pin.sel:SetShown(ns.mapSel == s.npc)
    local pic = paintFace(pin.icon, pin.num, size, b, key, s)
    local dim = s.state == "skip" or (s.kind ~= "boss" and s.state ~= "done")
    pin:SetAlpha(dim and 0.85 or 1)
    pin.done:SetShown(s.state == "done")
    pin.badge:SetShown(s.kind == "boss" and s.n ~= nil and pic)
    if s.n then
        pin.badge.text:SetText(tostring(s.n))
        pin.badge.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
    end
    pin:Show()
end

local function pinFocus(pin, on)
    if pin and pin.focus then pin.focus:SetShown(on) end
end

-- The boss strip: a pill per floor (ns.MapStrip), its tab first (a click shows that floor
-- whole), then the faces. A face's ring is its state, never colour alone: killed has a check,
-- the next one is bigger, rares and optional bosses smaller and grey; the picked one has a
-- gold ring. Over the picked face (else the next boss) stands its name.
local function stripFace(row)
    local b = CreateFrame("Button", nil, row)
    b.sel = S.Circle(b, 52, PICKED, "BACKGROUND", -8)
    b.sel:SetPoint("CENTER")
    b.casing = S.Circle(b, 46, CASING, "BACKGROUND", -7)
    b.casing:SetPoint("CENTER")
    b.halo = S.Circle(b, 44, PIN_RING.ahead, "BACKGROUND", -6)
    b.halo:SetPoint("CENTER")
    b.icon = S.IconBox(b, 34)
    b.icon:SetPoint("CENTER")
    b.done = b.icon:CreateTexture(nil, "OVERLAY")
    b.done:SetSize(16, 16)
    b.done:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
    b.done:SetTexture(ICON_OK)
    b.letter = S.Text(b.icon, 14, S.TEXT, nil, "bold")
    b.letter:SetPoint("CENTER", b, "CENTER")
    b.tipAnchor = "ANCHOR_TOP"
    b:SetScript("OnEnter", function(self)
        pinFocus(self.pin, true)
        mapTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        pinFocus(self.pin, false)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self) if self.stop then pickBoss(self.stop.npc) end end)
    return b
end

local function fillFace(f, face, b, key)
    local s = face.stop
    f.stop, f.boss = s, b
    local size = face.size
    f:SetSize(size, size)
    local ring = ringOf(s)
    local thick = s.state == "next" and 4 or 3
    f.halo:SetSize(size + thick * 2, size + thick * 2)
    f.halo:SetVertexColor(ring[1], ring[2], ring[3], ring[4])
    f.casing:SetSize(size + thick * 2 + 3, size + thick * 2 + 3)
    f.sel:SetSize(size + thick * 2 + 9, size + thick * 2 + 9)
    f.sel:SetShown(ns.mapSel == s.npc)
    paintFace(f.icon, f.letter, size, b, key, s)
    f.done:SetShown(s.state == "done")
    f:SetAlpha((s.state == "skip" or (s.kind ~= "boss" and s.state ~= "done")) and 0.8 or 1)
    f:Show()
end

local function stripPill(row)
    local g = CreateFrame("Frame", nil, row)
    S.Box(g, { S.SOLID[1], S.SOLID[2], S.SOLID[3], 0.94 }, S.EDGE, 14)
    g.line = g:CreateTexture(nil, "BORDER")
    g.line:SetColorTexture(S.FAINT[1], S.FAINT[2], S.FAINT[3], 0.5)
    g.line:SetHeight(2)
    g.tab = CreateFrame("Button", nil, g)
    g.tab.hl = CreateFrame("Frame", nil, g.tab)
    g.tab.hl:SetAllPoints()
    S.Box(g.tab.hl, { S.FILL[1], S.FILL[2], S.FILL[3], 0.55 }, S.CLEAR, 10)
    -- The floor is only its number, big (owner's request of 2026-12-01: no word "floor").
    g.tab.digits = newDigits(g.tab)
    g.count = S.Text(g, 12, S.MUTED, nil, "bold")
    g.check = g:CreateTexture(nil, "OVERLAY")
    g.check:SetSize(18, 18)
    g.check:SetTexture(ICON_OK)
    g.tab:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        ns.MapShowFloor(self.floor)
        wm.redraw()
    end)
    g.tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.name or "", S.GOLD[1], S.GOLD[2], S.GOLD[3])
        if self.bosses > 0 then
            GameTooltip:AddLine(L.MAP_KILLED:format(self.killed, self.bosses), S.TEXT[1], S.TEXT[2], S.TEXT[3])
        end
        GameTooltip:AddLine(L.MAP_GO_FLOOR, S.FAINT[1], S.FAINT[2], S.FAINT[3])
        GameTooltip:Show()
    end)
    g.tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return g
end

local function placeRow(p)
    local row = p.strip.row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", p.strip, "TOPLEFT", -(p.stripOff or 0), 0)
    local max = math.max(0, (p.stripW or 0) - (p.stripRoom or 0))
    p.stripL:SetShown(max > 0 and (p.stripOff or 0) > 0)
    p.stripR:SetShown(max > 0 and (p.stripOff or 0) < max)
end

local function scrollStrip(p, by)
    p.stripOff = ns.MapStripOffset(p.stripW or 0, p.stripRoom or 0, nil, (p.stripOff or 0) + by)
    placeRow(p)
    if p.placeBubble then p.placeBubble() end
end

local function buildStrip(p, body)
    local st = ns.STRIP
    local strip = CreateFrame("Frame", nil, body)
    strip:SetHeight(st.h)
    strip:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 30)
    if strip.SetClipsChildren then strip:SetClipsChildren(true) end
    if strip.EnableMouseWheel then strip:EnableMouseWheel(true) end
    strip:SetScript("OnMouseWheel", function(_, delta) scrollStrip(p, (delta or 0) > 0 and -80 or 80) end)
    strip.row = CreateFrame("Frame", nil, strip)
    strip.row:SetHeight(st.h)
    strip.pills, strip.faces = {}, {}
    p.strip = strip
    local function arrow(text, by)
        local a = S.Button(body, st.arrow, st.arrow)
        a:SetText(text)
        a:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 31)
        a:SetScript("OnClick", function() scrollStrip(p, by) end)
        a:Hide()
        return a
    end
    p.stripL = arrow("\194\171", -160)
    p.stripL:SetPoint("RIGHT", strip, "LEFT", -6, 0)
    p.stripR = arrow("\194\187", 160)
    p.stripR:SetPoint("LEFT", strip, "RIGHT", 6, 0)
    -- the name over the picked face (else over the next boss)
    local bub = CreateFrame("Frame", nil, body)
    S.Box(bub, S.SOLID, S.EDGE, S.R_MD)
    bub:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 32)
    bub.name = S.Text(bub, 13, S.TEXT, nil, "bold")
    bub.name:SetPoint("TOP", bub, "TOP", 0, -6)
    bub.name:SetWordWrap(false)
    bub.sub = S.Text(bub, 12, S.MUTED)
    bub.sub:SetPoint("TOP", bub.name, "BOTTOM", 0, -2)
    bub.sub:SetWordWrap(false)
    bub:Hide()
    p.bubble = bub
end

-- Lays the strip out for the floor shown; returns the face of each stop (to light its pin).
local function fillStrip(p, view, floor, bosses, key, bw)
    local st = ns.STRIP
    local strip = p.strip
    local room = math.max(120, bw - 24)
    local groups, width = ns.MapStrip(view, floor, room)
    if width > room then room = math.max(120, room - 2 * (st.arrow + 8)) end
    local shown = math.min(width, room)
    strip:SetWidth(shown)
    strip:ClearAllPoints()
    strip:SetPoint("BOTTOM", p.card.body, "BOTTOM", 0, 8)
    strip.row:SetWidth(math.max(1, width))
    p.stripW, p.stripRoom = width, room
    -- keep the picked or next boss in view when the floor or the pick changes
    local focusKey = tostring(key) .. ":" .. floor .. ":" .. tostring(ns.mapSel) .. ":" .. room
    local at = ns.MapStripFocus(groups, floor, ns.mapSel)
    if p.stripKey ~= focusKey then
        p.stripKey = focusKey
        p.stripOff = ns.MapStripOffset(width, room, at, 0)
    else
        p.stripOff = ns.MapStripOffset(width, room, nil, p.stripOff)
    end
    local nf, faceOf, bubbleFace = 0, {}, nil
    for i, g in ipairs(groups) do
        local pill = strip.pills[i] or stripPill(strip.row)
        strip.pills[i] = pill
        pill:ClearAllPoints()
        pill:SetPoint("TOPLEFT", strip.row, "TOPLEFT", g.x, 0)
        pill:SetSize(g.w, st.h)
        local tab = pill.tab
        tab.floor, tab.killed, tab.bosses, tab.name = g.floor, g.killed, g.bosses, ns.FloorName(view, g.floor)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", pill, "TOPLEFT", st.pad, -6)
        tab:SetSize(st.tab, st.h - 12)
        tab.hl:SetShown(g.floor == floor)
        -- the shown floor's digits bright, the others a little dimmer
        tab.digits:Set(g.floor, st.h - 22, g.floor ~= floor)
        pill.count:Hide(); pill.check:Hide()
        if not g.open or (g.passed and #g.faces == 0) then
            local all = g.passed or (g.bosses > 0 and g.killed == g.bosses)
            local mid = st.pad + st.tab + st.count / 2
            if all then
                pill.check:ClearAllPoints()
                pill.check:SetPoint("CENTER", pill, "LEFT", mid, 0)
                pill.check:Show()
            elseif g.bosses > 0 then
                pill.count:ClearAllPoints()
                pill.count:SetPoint("CENTER", pill, "LEFT", mid, 0)
                pill.count:SetText(g.killed .. "/" .. g.bosses)
                pill.count:Show()
            end
        end
        local first, last = g.faces[1], g.faces[#g.faces]
        if first and last ~= first then
            pill.line:ClearAllPoints()
            pill.line:SetPoint("LEFT", pill, "LEFT", first.x - g.x, 0)
            pill.line:SetWidth(last.x - first.x)
            pill.line:Show()
        else
            pill.line:Hide()
        end
        pill:Show()
        for _, face in ipairs(g.faces) do
            nf = nf + 1
            local f = strip.faces[nf] or stripFace(strip.row)
            strip.faces[nf] = f
            f:SetFrameLevel((tonumber(pill:GetFrameLevel()) or 1) + 2)
            f:ClearAllPoints()
            f:SetPoint("CENTER", strip.row, "TOPLEFT", face.x, -st.h / 2)
            fillFace(f, face, bosses[face.stop.npc], key)
            faceOf[face.stop] = f
            if ns.mapSel and face.stop.npc == ns.mapSel then
                bubbleFace = { face = face, picked = true }
            elseif not ns.mapSel and face.stop.state == "next" then
                bubbleFace = { face = face }
            end
        end
    end
    for i = #groups + 1, #strip.pills do strip.pills[i]:Hide() end
    for i = nf + 1, #strip.faces do strip.faces[i]:Hide() end
    placeRow(p)
    -- the name over its face, kept inside the card; hidden while that face is scrolled away
    local bub = p.bubble
    p.placeBubble = function()
        local bf = bubbleFace
        local x = bf and bf.face.x - (p.stripOff or 0)
        if not bf or x < 0 or x > room then bub:Hide() return end
        local b = bosses[bf.face.stop.npc]
        bub.name:SetText(stopName(b))
        bub.sub:SetText(bf.picked and L.MAP_AGAIN or L.MAP_NEXT_BOSS)
        local bwid = math.max(tonumber((bub.name:GetStringWidth())) or 0, tonumber((bub.sub:GetStringWidth())) or 0) + 20
        bub:SetSize(bwid, 40)
        local left = (bw - shown) / 2 + x - bwid / 2
        left = math.max(4, math.min(bw - bwid - 4, left))
        bub:ClearAllPoints()
        bub:SetPoint("BOTTOMLEFT", p.card.body, "BOTTOMLEFT", left, 8 + st.h + 6)
        bub:Show()
    end
    p.placeBubble()
    return faceOf
end

local function buildMapPage(parent)
    local p = CreateFrame("Frame", nil, parent)
    mapPage = p
    p.empty = S.Empty(p)
    p.empty:Set(L.MAP_NONE, L.MAP_NONE_D)
    p.card = S.Card(p)
    p.card:SetAllPoints()
    local body = p.card.body
    body:SetPoint("TOPLEFT", S.INSET, -S.INSET)
    -- the map lies in a window of its own, so a closer map never spills over the card
    local view = CreateFrame("Frame", nil, body)
    view:SetAllPoints()
    if view.SetClipsChildren then view:SetClipsChildren(true) end
    -- round the picture the plain sheet goes on (Maps/Sheet, a tile of maps.py)
    view.bg = view:CreateTexture(nil, "BACKGROUND")
    view.bg:SetAllPoints()
    view.bg:SetTexture(MAP_DIR .. "Sheet", "REPEAT", "REPEAT")
    if view.bg.SetHorizTile then view.bg:SetHorizTile(true); view.bg:SetVertTile(true) end
    p.view = view
    -- the wheel brings the map closer round the cursor, a drag moves it (ns.MapZoomAt, ns.MapPan)
    local function cursor()
        if not GetCursorPosition then return end
        local x, y = GetCursorPosition()
        local sc = tonumber((view:GetEffectiveScale())) or 1
        local l, t = tonumber((view:GetLeft())), tonumber((view:GetTop()))
        if not (x and y and l and t) then return end
        return x / sc - l, t - y / sc
    end
    local function keepFree(cam)
        local d = p.drawn
        if cam then
            ns.mapFree = { key = d.key, floor = d.floor, bw = d.bw, bh = d.bh, s = cam.s, x = cam.x, y = cam.y }
        else
            ns.mapFree = nil
        end
    end
    p.Zoom = function(steps, px, py)
        local d = p.drawn
        if not (d and p.cam) then return end
        if not px then px, py = d.bw / 2, d.ah / 2 end
        keepFree(ns.MapZoomAt(p.cam, steps, px, py, d.base, d.bw, d.ah, d.box, d.bh))
        if not ns.mapFree then ns.mapSel = nil end
        fillMapPage()
    end
    if view.EnableMouseWheel then view:EnableMouseWheel(true) end
    view:SetScript("OnMouseWheel", function(_, delta)
        local px, py = cursor()
        p.Zoom((delta or 0) > 0 and 1 or -1, px, py)
    end)
    local function dragStart()
        local x, y = cursor()
        if not (x and p.cam) then return end
        p.drag = { x = x, y = y, cam = p.cam }
        if SetCursor then SetCursor("UI_MOVE_CURSOR") end
        view:SetScript("OnUpdate", function()
            local cx, cy = cursor()
            local d, g = p.drawn, p.drag
            if not (cx and d and g) then return end
            p.cam = ns.MapPan(g.cam, cx - g.x, cy - g.y, d.bw, d.ah, d.box, d.bh)
            placeCanvas(p.cam)
        end)
    end
    local function dragStop()
        view:SetScript("OnUpdate", nil)
        if ResetCursor then ResetCursor() end
        if not p.drag then return end
        p.drag = nil
        p.dragEnd = GetTime and GetTime() or nil
        keepFree(p.cam)
        fillMapPage()
    end
    p.dragStart, p.dragStop = dragStart, dragStop
    view:EnableMouse(true)
    if view.RegisterForDrag then view:RegisterForDrag("LeftButton") end
    view:SetScript("OnDragStart", dragStart)
    view:SetScript("OnDragStop", dragStop)
    view:SetScript("OnHide", dragStop)
    local canvas = CreateFrame("Frame", nil, view)
    canvas.lines, canvas.used, canvas.pins = {}, 0, {}
    canvas.came = cameMark(canvas)
    canvas.doors = { cameMark(canvas, true) }
    canvas.dots, canvas.dotsUsed = {}, 0
    canvas.zones = {}
    canvas.art = canvas:CreateTexture(nil, "BACKGROUND")
    canvas.art:SetAllPoints()
    canvas.digitBox = CreateFrame("Frame", nil, canvas)
    canvas.digitBox:SetSize(1, 1)
    -- The number stands on a square plaque of its own (owner's request of 2026-12-04, in place of
    -- the long scroll), drawn by tools/dungeonprep/art.py.
    canvas.plaque = canvas.digitBox:CreateTexture(nil, "ARTWORK")
    canvas.plaque:SetTexture("Interface\\AddOns\\Gulli-DungeonPrep\\Art\\Plaque")
    canvas.plaque:SetPoint("CENTER")
    canvas.digits = newDigits(canvas.digitBox)
    canvas.label = canvas:CreateFontString(nil, "OVERLAY")
    S.SetFont(canvas.label, 18, nil, "title")
    canvas.label:SetTextColor(MAP_LABEL_INK[1], MAP_LABEL_INK[2], MAP_LABEL_INK[3])
    canvas.label:SetWordWrap(false)
    canvas.links = {}
    p.canvas = canvas
    -- New run at the top right, Whole floor at the top left while a boss is picked; each on a
    -- dark plate, so it reads on the parchment.
    local function plated(text, height, minW)
        local b = S.FitButton(body, text, height, minW)
        b:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 31)
        local plate = CreateFrame("Frame", nil, body)
        S.Box(plate, S.SOLID, S.EDGE, S.R_MD)
        plate:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 30)
        plate:SetPoint("TOPLEFT", b, "TOPLEFT")
        plate:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT")
        b.plate = plate
        return b
    end
    p.newRun = plated(L.MAP_NEW_RUN, 26, 80)
    p.newRun:SetPoint("TOPRIGHT", body, "TOPRIGHT", -MAP_EDGE, -MAP_EDGE)
    p.newRun:SetScript("OnClick", function()
        if wm.mapKey() then ns.NewRun(wm.mapKey()) end
        wm.redraw()
    end)
    p.newRun:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.MAP_NEW_RUN_D, 1, 1, 1)
        GameTooltip:Show()
    end)
    p.newRun:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.whole = plated(L.MAP_WHOLE, 26, 80)
    p.whole:SetPoint("TOPLEFT", body, "TOPLEFT", MAP_EDGE, -MAP_EDGE)
    p.whole:SetScript("OnClick", function()
        ns.MapShowFloor()
        wm.redraw()
    end)
    -- In the game's world map (worldMap, alpha): back to the game's own map for this open.
    p.gameMap = plated(L.MAP_GAME, 26, 80)
    p.gameMap:SetPoint("TOPRIGHT", p.newRun, "TOPLEFT", -6, 0)
    p.gameMap:SetScript("OnClick", function()
        GameTooltip:Hide()
        ns.WorldMapShut()
    end)
    p.gameMap:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.MAP_GAME_D, 1, 1, 1)
        GameTooltip:Show()
    end)
    p.gameMap:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.gameMap:Hide()
    p.gameMap.plate:Hide()
    -- The wings of the instance, at the top right (ns.MapWings): a click shows that wing's map
    -- and nothing else; a gold dot marks the wing the run tracker follows.
    local wings = CreateFrame("Frame", nil, body)
    wings:SetHeight(26)
    wings:SetFrameLevel((tonumber(body:GetFrameLevel()) or 1) + 30)
    S.Box(wings, S.SOLID, S.EDGE, S.R_MD)
    wings.parts = {}
    wings:Hide()
    p.wings = wings
    function wings:Part(i)
        local b = self.parts[i]
        if b then return b end
        b = CreateFrame("Button", nil, self)
        b:SetHeight(22)
        b:SetFrameLevel((tonumber(self:GetFrameLevel()) or 1) + 2)
        b.sel = CreateFrame("Frame", nil, self)
        b.sel:SetFrameLevel((tonumber(self:GetFrameLevel()) or 1) + 1)
        b.sel:SetAllPoints(b)
        S.Box(b.sel, S.FILL, S.CLEAR, S.R_SM)
        b.text = S.Text(b, 12, S.MUTED)
        b.text:SetPoint("CENTER")
        b.text:SetWordWrap(false)
        b.dot = S.Circle(b, 6, S.GOLD, "OVERLAY", 2)
        b.dot:SetPoint("TOPRIGHT", -2, -2)
        b:SetScript("OnClick", function(self) GameTooltip:Hide(); ns.MapPickWing(self.key) end)
        b:SetScript("OnEnter", function(self)
            if not self.on then self.text:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3], 1) end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(ns.DungeonName(self.key), S.GOLD[1], S.GOLD[2], S.GOLD[3])
            if self.here then GameTooltip:AddLine(L.MAP_WING_TRACKED, 1, 1, 1, true) end
            if not self.on then GameTooltip:AddLine(L.MAP_WING_VIEW, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            local c = self.on and S.TEXT or S.MUTED
            self.text:SetTextColor(c[1], c[2], c[3], 1)
            GameTooltip:Hide()
        end)
        self.parts[i] = b
        return b
    end
    -- Another wing than the player's shows: the way back to it.
    p.wingBack = S.Return(plated(" ", 24, 80))
    p.wingBack:SetPoint("TOPRIGHT", wings, "BOTTOMRIGHT", 0, -6)
    p.wingBack:SetScript("OnClick", function(self) ns.MapPickWing(self.key) end)
    p.wingBack:Hide()
    p.wingBack.plate:Hide()
    buildStrip(p, body)
    return p
end

-- Puts the picture and the sheet round it under a camera; all a drag needs to move.
placeCanvas = function(cam)
    local p, d = mapPage, mapPage.drawn
    local canvas = p.canvas
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", p.view, "TOPLEFT", cam.x, -cam.y)
    canvas:SetSize(math.max(1, cam.w), math.max(1, cam.h))
    local tile = MAP_SHEET_TILE * cam.s
    local u0, v0 = -cam.x / tile, -cam.y / tile
    p.view.bg:SetTexCoord(u0, u0 + d.bw / tile, v0, v0 + d.bh / tile)
end

-- Draws the floor under a camera (ns.MapCamera); p.drawn holds what fillMapPage read.
local function drawMap(cam)
    local p = mapPage
    local d = p.drawn
    if not d then return end
    local canvas, v, view, key = p.canvas, d.v, d.view, d.key
    p.drawnCam = cam
    canvas.art:SetTexture(MAP_DIR .. key .. d.floor)
    canvas.art:SetTexCoord(0, 1, 0, 1)
    placeCanvas(cam)
    local function at(fx, fy) return ns.MapAt(cam, fx, fy) end
    for i = 1, canvas.used do canvas.lines[i]:Hide() end
    canvas.used = 0
    -- The floor's name on its scroll, as large as the scroll takes; a dungeon of one floor shows
    -- its own name there, in English.
    if v.label then
        local lx, ly = at(v.label[1], v.label[2])
        local room = (v.label[3] or 0.15) * (ns.MAP_ART[2] - ns.MAP_ART[1]) * cam.w
        canvas.label:ClearAllPoints()
        canvas.label:SetPoint("CENTER", canvas, "TOPLEFT", lx, -ly)
        local name, bare = ns.FloorName(view, d.floor)
        -- A floor without a name is its number alone, drawn in the carved digits.
        canvas.digitBox:ClearAllPoints()
        canvas.digitBox:SetPoint("CENTER", canvas, "TOPLEFT", lx, -ly)
        if bare and not v.title then
            canvas.label:Hide()
            local h = math.min(48, math.max(24, room * 0.4))
            local w = canvas.digits:Set(d.floor, h)
            local side = math.max(h * ns.PLAQUE, w + h * 0.6)
            canvas.plaque:SetSize(side, side)
            canvas.digitBox:Show()
        else
            canvas.digitBox:Hide()
        end
        canvas.label:SetText((bare and not v.title) and "" or (v.title or name))
        -- A floor without a name is its number alone, as big as the scroll takes.
        local size = (bare and not v.title) and 32 or 20
        S.SetFont(canvas.label, size, nil, "title")
        while size > S.MIN_TEXT and (tonumber((canvas.label:GetStringWidth())) or 0) > room do
            size = size - 1
            S.SetFont(canvas.label, size, nil, "title")
        end
        -- No fixed width: the game measures its own font, and a width from a card not yet laid
        -- out cut the name short ("Ragefire Cha...").
        canvas.label:SetWidth(0)
        canvas.label:SetShown(not (bare and not v.title))
    else
        canvas.label:Hide()
        canvas.digitBox:Hide()
    end
    -- No route on the map (owner's request of 2026-12-01): only the bosses, their fight zones,
    -- the ways to other floors and, on a map of several floors, where the player came in.
    for i = 1, canvas.dotsUsed do canvas.dots[i]:Hide() end
    canvas.dotsUsed = 0
    -- A boss's fight zone: a faint disc of its colour edged by a ring of dots, like the way.
    for _, z in ipairs(canvas.zones) do z:Hide() end
    local nz = 0
    for _, s in ipairs(v.stops) do
        local ink = s.zone and MAP_ZONE_INK[s.zone.kind]
        if ink then
            nz = nz + 1
            local z = canvas.zones[nz] or S.Circle(canvas, 10, ink, "BORDER", 1)
            canvas.zones[nz] = z
            local x, y = at(s.x, s.y)
            local r = s.zone.r * (ns.MAP_ART[2] - ns.MAP_ART[1]) * cam.w
            z:SetVertexColor(ink[1], ink[2], ink[3], 0.2)
            z:SetSize(2 * r, 2 * r)
            z:ClearAllPoints(); z:SetPoint("CENTER", canvas, "TOPLEFT", x, -y); z:Show()
            local n = math.max(14, math.floor(2 * math.pi * r / 9))
            for k = 1, n do
                local a = 2 * math.pi * k / n
                local dx, dy = x + r * math.cos(a), y + r * math.sin(a)
                mapDot(canvas, dx, dy, 7, CASING, 0)
                mapDot(canvas, dx, dy, 4, { ink[1], ink[2], ink[3], 1 }, 1)
            end
        end
    end
    for i, s in ipairs(v.stops) do
        local pin = canvas.pins[i]
        pin:ClearAllPoints()
        local x, y = at(s.x, s.y)
        pin:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
    end
    -- What the ways' icons keep clear of, in the canvas's own pixels: the boss pins (an icon
    -- steps aside) and New run and Whole floor (an icon moves out from under them).
    local function size(f) return tonumber((f:GetWidth())) or 0, tonumber((f:GetHeight())) or 0 end
    local taken = {}
    for _, s in ipairs(v.stops) do
        local x, y = at(s.x, s.y)
        local r = (s.kind ~= "boss" and MAP_PIN_SIDE or MAP_PIN_NEXT) / 2 + 6
        taken[#taken + 1] = { x - r, y - r, x + r, y + r, pin = true }
    end
    local nw, nh = size(p.newRun)
    -- the wing picker stands right of New run, the way back to the player's wing under it
    if p.wings:IsShown() then
        nw = nw + 6 + size(p.wings)
        if p.wingBack:IsShown() then
            local bw2, bh2 = size(p.wingBack)
            nw, nh = math.max(nw, bw2), nh + 6 + bh2
        end
    end
    taken[#taken + 1] = { d.bw - MAP_EDGE - nw - 4 - cam.x, MAP_EDGE - 4 - cam.y, d.bw - MAP_EDGE + 4 - cam.x,
        MAP_EDGE + nh + 4 - cam.y, fixed = true }
    if ns.mapSel or ns.mapFree then
        local ww, wh = size(p.whole)
        taken[#taken + 1] = { MAP_EDGE - 4 - cam.x, MAP_EDGE - 4 - cam.y, MAP_EDGE + ww + 4 - cam.x,
            MAP_EDGE + wh + 4 - cam.y, fixed = true }
    end
    -- The entrance, and each way to another floor: up to a floor before it, down to one after.
    for _, b in ipairs(canvas.links) do b:Hide() end
    local came = ns.MapCameFrom(view, d.floor)
    canvas.came:Hide()
    for _, m in ipairs(canvas.doors) do m:Hide() end
    local doors = 0
    for i, l in ipairs(v.links or {}) do
        local b = canvas.links[i]
        if not b then b = mapLink(canvas); canvas.links[i] = b end
        local x, y = at(l.x, l.y)
        if l.door or l == came then
            -- the entrance is always the big green crosshair, the way the player came by the small one
            local m = canvas.came
            if l.door then
                doors = doors + 1
                canvas.doors[doors] = canvas.doors[doors] or cameMark(canvas, true)
                m = canvas.doors[doors]
            end
            m.floor = not l.door and l.to or nil
            m.tip = l.door and L.MAP_CAME_IN or L.MAP_CAME_FROM:format(ns.FloorName(view, l.to))
            y, x = placeLink(x, y, taken)
            m:ClearAllPoints()
            m:SetPoint("CENTER", canvas, "TOPLEFT", x, -y)
            m:Show()
        elseif l.to < d.floor then
            fillLink(b, x, y, LINK_ICON.up, L.MAP_UP:format(ns.FloorName(view, l.to)), l.to, S.GOLD, taken)
        else
            fillLink(b, x, y, LINK_ICON.down, L.MAP_DOWN:format(ns.FloorName(view, l.to)), l.to, S.GOLD, taken)
        end
    end
end

-- A click on the map's wing picker: that wing's map shows. In the world map only our layer
-- changes, in the journal the wing's own page opens on its Map tab; the run tracker's wing and
-- the wing the journal takes for a guess stay as they are.
function ns.MapPickWing(key)
    if not (key and ns.WINGS[key] and ns.MapView(key)) then return false end
    if wm.on then
        wm.on.key = key
        return fillMapPage() or true
    end
    ns.selected, ns.openQuest, ns.home = key, nil, false
    ns.boss, ns.modelBoss = nil, nil
    ns.Refresh()
    return true
end

-- The picker's parts for the wings of `key`, and what stands beside it.
function wm.fillWings(p, key)
    local list, here = ns.MapWings(key)
    local wings, body = p.wings, p.card.body
    wings:SetShown(list ~= nil)
    local x = 2
    for i, w in ipairs(list or {}) do
        local b = wings:Part(i)
        b.key, b.on, b.here = w.key, w.on, w.here
        b.text:SetText(w.name)
        local c = w.on and S.TEXT or S.MUTED
        b.text:SetTextColor(c[1], c[2], c[3], 1)
        b.sel:SetShown(w.on)
        b.dot:SetShown(w.here)
        b:SetWidth(math.floor((tonumber((b.text:GetStringWidth())) or 40) + 22))
        b:ClearAllPoints()
        b:SetPoint("LEFT", wings, "LEFT", x, 0)
        b:Show()
        x = x + (tonumber((b:GetWidth())) or 60) + 2
    end
    for i = #(list or {}) + 1, #wings.parts do wings.parts[i]:Hide(); wings.parts[i].sel:Hide() end
    wings:SetWidth(x)
    wings:ClearAllPoints()
    wings:SetPoint("TOPRIGHT", body, "TOPRIGHT", -MAP_EDGE, -MAP_EDGE)
    p.newRun:ClearAllPoints()
    if list then p.newRun:SetPoint("TOPRIGHT", wings, "TOPLEFT", -6, 0)
    else p.newRun:SetPoint("TOPRIGHT", body, "TOPRIGHT", -MAP_EDGE, -MAP_EDGE) end
    local other = list ~= nil and here ~= nil and here ~= key
    p.wingBack:SetShown(other)
    p.wingBack.plate:SetShown(other)
    if other then
        local short = ns.WING_SHORT[here]
        p.wingBack.key = here
        p.wingBack:SetText(L.MAP_WING_BACK:format(short and L[short] or ns.DungeonName(here)))
        p.wingBack:SetWidth(math.floor((tonumber((p.wingBack.text:GetStringWidth())) or 80) + 24))
    end
end

fillMapPage = function()
    local p, key = mapPage, wm.mapKey()
    local view = ns.MapView(key)
    p.empty:SetShown(view == nil)
    p.card:SetShown(view ~= nil)
    if not view then return end
    wm.fillWings(p, key)
    if ns.mapKey ~= key then
        ns.mapKey, ns.mapFloor, ns.mapSel, ns.mapCameFrom = key, ns.MapFloor(view), nil, nil
    end
    local floor = math.min(ns.mapFloor or 1, #view)
    local v = view[floor]
    -- a picked boss of another floor (the floor was switched by its tab) is let go
    if ns.mapSel then
        local here
        for _, s in ipairs(v.stops) do if s.npc == ns.mapSel then here = s end end
        if not here then ns.mapSel = nil end
    end
    local bw, bh = tonumber((p.card.body:GetWidth())) or 0, tonumber((p.card.body:GetHeight())) or 0
    bw, bh = math.max(bw, 200), math.max(bh, 160)
    local bosses = {}
    for _, b in ipairs(ns.Bosses(key)) do bosses[b.npc] = b end
    local canvas = p.canvas
    for i, s in ipairs(v.stops) do
        local pin = canvas.pins[i] or mapPin(canvas)
        canvas.pins[i] = pin
        fillPin(pin, s, bosses[s.npc], key)
    end
    for i = #v.stops + 1, #canvas.pins do canvas.pins[i]:Hide() end
    local faceOf = fillStrip(p, view, floor, bosses, key, bw)
    for i, s in ipairs(v.stops) do
        local f = faceOf[s]
        if f then f.pin = canvas.pins[i] end
    end
    -- a free camera holds only for the dungeon, floor and card size it was made on
    local fr = ns.mapFree
    if fr and (fr.key ~= key or fr.floor ~= floor or fr.bw ~= bw or fr.bh ~= bh) then ns.mapFree, fr = nil, nil end
    p.whole:SetShown(ns.mapSel ~= nil or fr ~= nil)
    p.whole.plate:SetShown(ns.mapSel ~= nil or fr ~= nil)
    -- The camera: the whole floor in the part above the strip, or closer on the picked boss.
    local ah = bh - ns.STRIP.h - 16
    local box = ns.MapBox(v)
    local focus
    if ns.mapSel then
        for _, s in ipairs(v.stops) do if s.npc == ns.mapSel then focus = { s.x, s.y } end end
    end
    local cam = ns.MapCamera(bw, bh, ah, box, focus)
    local base = ns.MapCamera(bw, bh, ah, box).s
    if fr then cam = ns.MapKeep(fr, bw, ah, box, bh) end
    p.drawn = { v = v, view = view, key = key, floor = floor, bw = bw, bh = bh, ah = ah, box = box, base = base }
    local camKey = tostring(key) .. ":" .. floor .. ":" .. tostring(ns.mapSel) .. ":" .. bw .. "x" .. bh
    if fr then camKey = "free" end
    local from = p.cam
    local glide = from and p.camKey ~= camKey and p.camFloor == (tostring(key) .. ":" .. floor)
    p.cam, p.camKey, p.camFloor = cam, camKey, tostring(key) .. ":" .. floor
    if glide then
        -- the map glides to the boss and back (calm: it stands there at once)
        S.Tween(p, "camera", 0, 1, S.SLOW, function(t)
            drawMap({ s = from.s + (cam.s - from.s) * t, x = from.x + (cam.x - from.x) * t,
                y = from.y + (cam.y - from.y) * t, w = from.w + (cam.w - from.w) * t,
                h = from.h + (cam.h - from.h) * t })
        end)
    else
        local tw = rawget(p, "gulliTweens")
        if type(tw) == "table" and tw.camera then tw.camera:SetScript("OnUpdate", nil) end
        drawMap(cam)
    end
end

-- The Map tab's page, for the tests.
function ns.MapPage() return mapPage end

-- The dungeon map in the game's world map (owner's request of 2026-12-02, alpha, behind the
-- worldMap switch): inside a dungeon, M shows the Map tab's page over the game's own map. It
-- lies on the world map's scroll area like a layer of ours: the game's map, its pins and
-- frames are never touched, and the world map is never opened or set by us (ns.OpenMap's rule).
-- It shows while the world map shows the map it opened on; another map the player goes to
-- gives the game's map back, and **Game map** hides it until the world map opens again.
wm.STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG" }

function wm.area()
    local f = WorldMapFrame
    return f and (f.ScrollContainer or f)
end

function wm.mapID()
    local f = WorldMapFrame
    if not (f and f.GetMapID) then return nil end
    local ok, id = pcall(f.GetMapID, f)
    return ok and id or nil
end

-- Our page goes back into the journal.
function ns.WorldMapOff()
    local w = wm.on
    if not w then return end
    wm.on = nil
    local p = mapPage
    p.gameMap:Hide()
    p.gameMap.plate:Hide()
    if w.strata then p:SetFrameStrata(w.strata) end
    p:SetParent(w.parent)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -S.GAP)
    p:SetPoint("BOTTOMRIGHT")
    p:SetShown(tabs ~= nil and tabs.selected == 5)
    ns.mapKey, ns.mapFree, ns.mapSel = nil, nil, nil
    if frame and frame:IsShown() then ns.Refresh() end
end

-- Our page over the world map's scroll area, for the dungeon of key.
function wm.show(key)
    ns.Window()
    local p, area = mapPage, wm.area()
    if not (p and area) then return end
    wm.on = { key = key, parent = p:GetParent(), strata = p.GetFrameStrata and p:GetFrameStrata() }
    p:SetParent(area)
    p:ClearAllPoints()
    p:SetAllPoints(area)
    -- one step over the world map, so its pins never lie on our map
    local own = area.GetFrameStrata and area:GetFrameStrata()
    for i, name in ipairs(wm.STRATA) do
        if name == own then p:SetFrameStrata(wm.STRATA[math.min(i + 1, #wm.STRATA)]) end
    end
    p.gameMap:Show()
    p.gameMap.plate:Show()
    ns.mapKey, ns.mapFree, ns.mapSel = nil, nil, nil
    p:Show()
    fillMapPage()
    -- the size of the world map's area is known a frame later
    if C_Timer and C_Timer.After then C_Timer.After(0, function() if wm.on then fillMapPage() end end) end
end

-- What the world map should show now: the dungeon key for our map, or nil for the game's.
-- shown: the world map's map now; opened: the one it opened on; key: the dungeon then.
function ns.WorldMapWants(shown, opened, key, shut)
    if not ns.Get("worldMap") or shut or not key then return nil end
    if opened and shown ~= opened then return nil end
    if not ns.MapView(key) then return nil end
    return key
end

-- Seconds after the world map opened in which a change of its map is another addon's, not the
-- player's: a map addon (OpenMap) sets its own map of the dungeon a moment after the game opened it,
-- and our map gave way to it at once (owner's report of 2026-12-05).
wm.SETTLE = 2

function wm.now() return GetTime and GetTime() or 0 end

-- Four times a second while the world map shows.
function ns.WorldMapTick()
    local shown = wm.mapID()
    if wm.opened == nil then
        wm.opened, wm.openedAt = shown or false, wm.now()
        local here = ns.Get("worldMap") and ns.CurrentDungeon and ns.CurrentDungeon()
        wm.key = here and here.key or false
    elseif shown and shown ~= wm.opened and wm.now() - (wm.openedAt or 0) < wm.SETTLE then
        wm.opened = shown
    end
    local want = ns.WorldMapWants(shown, wm.opened or nil, wm.key or nil, wm.shut)
    if want and not wm.on then
        wm.show(want)
    elseif not want and wm.on then
        ns.WorldMapOff()
    elseif wm.on then
        -- the world map was made bigger or smaller: the map fits again
        local d, body = mapPage.drawn, mapPage.card.body
        local bw = tonumber((body:GetWidth())) or 0
        if d and bw > 0 and math.abs(math.max(bw, 200) - d.bw) > 1 then fillMapPage() end
    end
end

-- **Game map**: the game's own map until the world map opens again.
function ns.WorldMapShut()
    wm.shut = true
    ns.WorldMapOff()
end

-- The second click on a boss in the world map opens its page in the journal.
function ns.WorldMapToJournal()
    local key = wm.on and wm.on.key
    ns.WorldMapShut()
    if InCombatLockdown and InCombatLockdown() then return end
    if HideUIPanel and WorldMapFrame then pcall(HideUIPanel, WorldMapFrame) end
    ns.aimed = true
    ns.selected, ns.home, ns.openQuest = key or ns.selected, false, nil
    if not (frame and frame:IsShown()) then ns.Toggle() end
    ns.ShowTab(1)
end

-- Once the switch is on: a small frame of ours on the world map, which ticks while it shows.
function ns.HookWorldMap()
    if wm.poll or not (WorldMapFrame and CreateFrame) then return end
    wm.poll = CreateFrame("Frame", nil, WorldMapFrame)
    local since = 1
    wm.poll:SetScript("OnShow", function()
        wm.shut, wm.opened, wm.key, since = nil, nil, nil, 1
    end)
    wm.poll:SetScript("OnHide", function()
        wm.opened, wm.key = nil, nil
        ns.WorldMapOff()
    end)
    wm.poll:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.25 then return end
        since = 0
        ns.WorldMapTick()
    end)
end

-- For the tests: the dungeon our map shows in the world map, or nil.
function ns.WorldMapShown() return wm.on and wm.on.key end

-- After a kill: the map redraws when it shows.
function ns.RefreshMap()
    if wm.on then return fillMapPage() end
    if frame and frame:IsShown() and tabs and tabs.selected == 5 and not ns.home then ns.Refresh() end
end

local PAGES
local buildTactics
local function showTab(i)
    if i == 7 and not PAGES[7] and buildTactics then buildTactics() end
    for n, p in ipairs(PAGES) do
        if not (wm.on and p == mapPage) then p:SetShown(n == i) end
    end
    search:SetShown(i < 4)
    if i == 5 then ns.mapKey = nil end
    ns.Refresh()
end

-- Opens a tab: 1 bosses, 2 loot, 3 quests, 4 chains, 5 map, 6 settings, 7 tactics (raids).
function ns.ShowTab(i)
    ns.Window()
    tabs:Select(i)
end

local function buildBossPage(parent)
    local p = CreateFrame("Frame", nil, parent)
    bossPage = p
    p.empty = S.Empty(p)
    p.empty.title:SetText(L.NO_BOSSES)
    p.empty.sub:SetText(L.NO_BOSSES_D)

    local left = S.Card(p)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(248)
    p.left = left
    p.list = S.List(left.body, LOOT_ROW, makeBoss, fillBoss)
    p.list:SetPoint("TOPLEFT")
    p.list:SetPoint("BOTTOMRIGHT", -10, 0)
    p.list.heightOf = bossHeight

    -- The loot keeps the bottom: what the class can use at the left, the rest by kind at the right.
    local loot = S.Card(p, L.LOOT_OF, "", "Interface\\Icons\\INV_Misc_Bag_10")
    loot:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", S.GAP, 0)
    loot:SetPoint("BOTTOMRIGHT")
    loot:Fit(ns.BossLootHeight())
    p.lootCard = loot
    p.loot = ns.BuildBossLoot(loot.body)

    local info = S.Card(p)
    info:SetPoint("TOPLEFT", left, "TOPRIGHT", S.GAP, 0)
    info:SetPoint("TOPRIGHT")
    info:SetPoint("BOTTOM", loot, "TOP", 0, S.GAP)
    p.info = info
    local b = info.body
    -- The boss's own model from the game; drag to turn it.
    local holder = CreateFrame("Frame", nil, b)
    holder:SetPoint("TOPLEFT")
    holder:SetPoint("BOTTOMLEFT")
    holder:SetWidth(150)
    S.Box(holder, S.INPUT, S.CARD_EDGE, S.R_MD)
    -- Behind the model the dungeon's own picture, darkened so any model reads on it: a dark
    -- veil over all of it, and a darker ground and top (owner, 2026-12-01).
    p.back = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
    p.back:SetPoint("TOPLEFT", 3, -3)
    p.back:SetPoint("BOTTOMRIGHT", -3, 3)
    local veil = holder:CreateTexture(nil, "BACKGROUND", nil, 2)
    veil:SetAllPoints(p.back)
    veil:SetColorTexture(0.03, 0.02, 0.02, ns.MODEL_VEIL)
    local function shade(from, to, a0, a1)
        local t = holder:CreateTexture(nil, "BACKGROUND", nil, 3)
        t:SetPoint(from, p.back, from)
        t:SetPoint(to, p.back, to)
        t:SetHeight(64)
        t:SetColorTexture(1, 1, 1, 1)
        if t.SetGradient and CreateColor then
            t:SetGradient("VERTICAL", CreateColor(0, 0, 0, a0), CreateColor(0, 0, 0, a1))
        else
            t:SetColorTexture(0, 0, 0, math.max(a0, a1) / 2)
        end
        return t
    end
    shade("BOTTOMLEFT", "BOTTOMRIGHT", 0.85, 0)
    shade("TOPLEFT", "TOPRIGHT", 0, 0.6)
    p.veil = veil
    local m = CreateFrame("PlayerModel", nil, holder)
    m:SetPoint("TOPLEFT", 2, -2)
    m:SetPoint("BOTTOMRIGHT", -2, 2)
    m:EnableMouse(true)
    -- the wheel brings the model nearer or farther
    if m.EnableMouseWheel then m:EnableMouseWheel(true) end
    m:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.max(0.5, math.min(2, (self.zoom or 1) - delta * 0.1))
        if self.SetCamDistanceScale then self:SetCamDistanceScale(self.zoom) end
    end)
    m:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition and GetCursorPosition() end)
    m:SetScript("OnMouseUp", function(self) self.dragX = nil end)
    m:SetScript("OnUpdate", function(self)
        if not self.dragX or not GetCursorPosition then return end
        local x = GetCursorPosition()
        self.facing = (self.facing or 0) + (x - self.dragX) / 80
        self.dragX = x
        if self.SetFacing then self:SetFacing(self.facing) end
    end)
    m:SetScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.MODEL_TT); GameTooltip:Show() end
    end)
    m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p.model = m
    ns.BossFrame(holder, m)
    -- Dead in this run: a band over the model's foot with the red skull and the word.
    local stamp = CreateFrame("Frame", nil, holder)
    if stamp.SetFrameLevel and m.GetFrameLevel then stamp:SetFrameLevel((tonumber(m:GetFrameLevel()) or 1) + 3) end
    stamp:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 0, 0)
    stamp:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 0, 0)
    stamp:SetHeight(24)
    local sb = stamp:CreateTexture(nil, "BACKGROUND")
    sb:SetAllPoints()
    sb:SetColorTexture(0.08, 0.02, 0.02, 0.82)
    stamp.text = S.Text(stamp, 12, SKULL_RED, nil, "bold")
    stamp.text:SetPoint("CENTER", 9, 0)
    stamp.text:SetWordWrap(false)
    stamp.icon = stamp:CreateTexture(nil, "ARTWORK")
    stamp.icon:SetSize(15, 15)
    stamp.icon:SetTexture(SKULL)
    stamp.icon:SetVertexColor(unpack(SKULL_RED))
    stamp.icon:SetPoint("RIGHT", stamp.text, "LEFT", -4, 0)
    stamp:Hide()
    p.stamp = stamp
    p.link = iconButton(b, ACT_ICON.link, 28)
    fitIcon(p.link, L.WOWHEAD)
    p.link:SetPoint("TOPRIGHT")
    p.link:SetScript("OnClick", function()
        if ns.boss then ns.ShowLink(ns.WowheadURL("npc", ns.boss), p.name:GetText()) end
    end)
    p.name = S.Text(b, 16, nil, nil, "title")
    ns.DisplayFont(p.name, 18)
    p.name:SetPoint("TOPLEFT", holder, "TOPRIGHT", 14, -1)
    p.name:SetPoint("RIGHT", p.link, "LEFT", -8, 0)
    p.name:SetWordWrap(false)
    p.sub = S.Text(b, 12, S.MUTED)
    p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -5)
    p.sub:SetPoint("RIGHT", p.link, "LEFT", -8, 0)
    p.sub:SetWordWrap(false)
    -- Kills: how often the player killed this boss, kept for good (ns.Slain).
    p.kills = S.Text(b, 12, S.FAINT, nil, "bold")
    p.kills:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -7)
    p.kills:SetWordWrap(false)
    -- Health: from the game, Wowhead or a raid log (ns.Health); its source in the tooltip.
    p.hp = CreateFrame("Frame", nil, b)
    p.hp:SetHeight(18)
    p.hp:SetPoint("TOPLEFT", p.kills, "BOTTOMLEFT", 0, -5)
    p.hp:SetPoint("RIGHT", p.link, "LEFT", -8, 0)
    p.hp.icon = S.IconBox(p.hp, 18)
    p.hp.icon:SetPoint("LEFT")
    p.hp.icon:SetIcon(HP_ICON)
    p.hp.text = S.Text(p.hp, 12, S.TEXT)
    p.hp.text:SetPoint("LEFT", p.hp.icon, "RIGHT", 6, 0)
    p.hp.text:SetPoint("RIGHT")
    p.hp.text:SetWordWrap(false)
    p.hp:EnableMouse(true)
    p.hp:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.tip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.text:GetText() or "", 1, 1, 1)
        GameTooltip:AddLine(self.tip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    p.hp:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- Creature type: from the game or Wowhead (ns.CreatureType), its picture beside it.
    p.ctype = CreateFrame("Frame", nil, b)
    p.ctype:SetHeight(18)
    p.ctype:SetPoint("TOPLEFT", p.hp, "BOTTOMLEFT", 0, -4)
    p.ctype:SetPoint("RIGHT", p.link, "LEFT", -8, 0)
    p.ctype.icon = S.IconBox(p.ctype, 18)
    p.ctype.icon:SetPoint("LEFT")
    p.ctype.text = S.Text(p.ctype, 12, S.TEXT)
    p.ctype.text:SetPoint("LEFT", p.ctype.icon, "RIGHT", 6, 0)
    p.ctype.text:SetPoint("RIGHT")
    p.ctype.text:SetWordWrap(false)
    p.ctype:EnableMouse(true)
    p.ctype:SetScript("OnEnter", p.hp:GetScript("OnEnter"))
    p.ctype:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    -- The abilities by name, two to a line.
    p.spells = {}
    for i = 1, MAX_SPELLS do
        local row = CreateFrame("Frame", nil, b)
        row:SetHeight(22)
        local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
        if col == 0 then
            row:SetPoint("TOPLEFT", p.ctype, "BOTTOMLEFT", 0, -7 - line * 23)
            row:SetPoint("RIGHT", b, "RIGHT", -178, 0)
        else
            row:SetPoint("TOPLEFT", p.ctype, "BOTTOMLEFT", 178, -7 - line * 23)
            row:SetPoint("RIGHT", b, "RIGHT")
        end
        row.icon = S.IconBox(row, 20)
        row.icon:SetPoint("LEFT")
        row.name = S.Text(row, 12, S.MUTED)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        row.name:SetPoint("RIGHT")
        row.name:SetWordWrap(false)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            if not (GameTooltip and self.spell) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell.id) else GameTooltip:AddLine(self.spell.name) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        p.spells[i] = row
    end
    p.note = S.Edit(b, 200, 26)
    p.note:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 14, 0)
    p.note:SetPoint("RIGHT", b, "RIGHT")
    p.note:SetJustifyH("LEFT")
    S.Placeholder(p.note, L.NOTE_HINT)
    p.note:HookScript("OnTextChanged", function(self, user)
        if user and p.noteKey then ns.SetNote(p.noteKey, self:GetText()) end
    end)
    p.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    p.note:HookScript("OnEditFocusLost", function()
        p.noteOpen = nil
        if ns.Refresh then ns.Refresh() end
    end)
    p.noteBtn = CreateFrame("Button", nil, b)
    p.noteBtn:SetHeight(26)
    p.noteBtn:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 14, 0)
    p.noteBtn.text = S.Text(p.noteBtn, 12, S.Accent())
    p.noteBtn.text:SetPoint("LEFT")
    p.noteBtn.text:SetText(L.NOTE_ADD)
    p.noteBtn:SetWidth(math.max(80, math.floor((p.noteBtn.text:GetStringWidth() or 0) + 8)))
    p.noteBtn:SetScript("OnClick", function()
        p.noteOpen = ns.boss
        p.note:Show()
        p.noteBtn:Hide()
        if p.note.SetFocus then p.note:SetFocus() end
    end)
    return p
end

local function buildLootPage(parent)
    local p = CreateFrame("Frame", nil, parent)
    lootPage = p
    ns.lootPage = p
    p.filters = CreateFrame("Frame", nil, p)
    p.filters:SetPoint("TOPLEFT")
    p.filters:SetPoint("TOPRIGHT")
    p.filters:SetHeight(28)
    for _, f in ipairs(LOOT_FILTERS) do
        local b = S.Pill(p.filters, 96, 28)
        S.SetButtonIcon(b, f[3], 14)
        if f[1] == "wish" and rawget(b, "btnIcon") then setStar(b.btnIcon) end
        b:SetScript("OnClick", function() ns.lootFilter = f[1]; ns.Refresh() end)
        lootFilters[f[1]] = b
    end
    local card = S.Card(p)
    card:SetPoint("TOPLEFT", p.filters, "BOTTOMLEFT", 0, -S.GAP)
    card:SetPoint("BOTTOMRIGHT")
    p.list = S.List(card.body, LOOT_ROW, makeLoot, fillLoot)
    p.list:SetPoint("TOPLEFT")
    p.list:SetPoint("BOTTOMRIGHT", -10, 0)
    p.list.heightOf = lootHeight
    p.card = card
    -- the blocks of the mobs', the class's and the wished loot, under the filters
    p.grid = ns.BuildLootGrid(p)
    p.grid:SetPoint("TOPLEFT", p.filters, "BOTTOMLEFT", 0, -S.GAP)
    p.grid:SetPoint("BOTTOMRIGHT", -8, 0)
    p.grid:Hide()
    return p
end

local function buildQuestPage(parent)
    questPage = CreateFrame("Frame", nil, parent)
    -- The filters: every quest, to take, in the log, done; the guide on the right.
    filterRow = CreateFrame("Frame", nil, questPage)
    filterRow:SetHeight(28)
    filterRow:SetPoint("TOPLEFT")
    filterRow:SetPoint("TOPRIGHT")
    for _, f in ipairs(FILTERS) do
        local b = S.Pill(filterRow, 96, 28)
        S.SetButtonIcon(b, f[3], 14)
        b:SetScript("OnClick", function() ns.filter = f[1]; ns.Refresh() end)
        filters[f[1]] = b
    end
    -- Only the levelling chains (D.main), or every quest that touches the dungeon.
    mainSwitch = S.SwitchLabel(filterRow, L.F_MAIN, function() return ns.Get("mainOnly") end,
                               function(v) ns.Set("mainOnly", v) end, 110)
    mainSwitch:HookScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.OPT_MAIN_D, 1, 1, 1, true); GameTooltip:Show() end
    end)
    mainSwitch:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    guideBtn = iconButton(filterRow, ACT_ICON.track, 28)
    guideBtn:SetPoint("RIGHT")
    guideBtn:SetScript("OnClick", function()
        if ns.guide and ns.guide.key == ns.selected then ns.StopGuide() else ns.StartGuide(ns.selected) end
    end)
    guideBtn:HookScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.GUIDE_TT, 1, 1, 1, true); GameTooltip:Show() end
    end)
    guideBtn:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    local right = S.Card(questPage)
    listCard = right
    right:SetPoint("TOPLEFT", filterRow, "BOTTOMLEFT", 0, -S.GAP)
    right:SetPoint("BOTTOMRIGHT")
    list = S.List(right.body, CARD_H, makeRow, fillRow, 4)
    list.heightOf = rowHeight
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT", -10, 0)

    detail = buildDetail(questPage)
    detail:SetAllPoints()
    detail:Hide()
    return questPage
end

-- The world map the journal opened must not hide behind it: while that map shows, the window
-- (and the hub around it) lies under the map, and comes back up when the map or the window
-- closes. Only our own frames change strata, never the game's map.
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

local function build()
    frame = S.Window("GulliDungeonPrepFrame", L.TITLE, S.WIDE_W, S.DOCK_H)
    local body = frame.body
    ns.BookScale(frame)
    -- The first spread: the contents and the title page (Home.lua).
    home = ns.BuildHome(body, frame)

    -- Inside a dungeon its pages take the whole width; « All dungeons goes back to the contents.

    local area = CreateFrame("Frame", nil, body)
    areaFrame = area
    area:SetAllPoints()
    homeBtn = S.Return(S.FitButton(area, "« " .. L.ALL_DUNGEONS, 30, 96))
    homeBtn:SetPoint("TOPLEFT")
    homeBtn:SetScript("OnClick", function() ns.home, ns.openQuest = true, nil; ns.Refresh() end)
    -- Settings is the gear alone (its name in a tooltip), so the search keeps its room.
    local tabLabels = { L.TAB_BOSSES, L.TAB_LOOT, L.TAB_QUESTS, L.TAB_CHAINS, L.TAB_MAP, L.TAB_SETTINGS, L.TAB_TACTICS }
    tabs = S.PageTabs(area, { L.TAB_BOSSES, L.TAB_LOOT, L.TAB_QUESTS, L.TAB_CHAINS, L.TAB_MAP, "", L.TAB_TACTICS },
        nil, showTab, nil,
        { TI .. "INV_Misc_Head_Dragon_01", TI .. "INV_Misc_Bag_10", S.TAB.quests, TI .. "Ability_Hunter_Pathfinding",
          TI .. "INV_Misc_Map_01", S.TAB.settings, TI .. "Ability_Warrior_BattleShout" })
    local gear = tabs.buttons[6]
    if gear and gear.HookScript then
        gear:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(L.TAB_SETTINGS, 1, 1, 1)
            GameTooltip:Show()
        end)
        gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    tabs.frame:ClearAllPoints()
    tabs.frame:SetPoint("TOPLEFT", homeBtn, "TOPRIGHT", S.GAP, 0)
    -- beside the page tabs: lower than them and lifted, clear of the hairline under the tabs
    search = S.Edit(area, 140, 28)
    search:SetJustifyH("LEFT")
    S.Placeholder(search, L.SEARCH)
    search:SetPoint("TOPRIGHT", 0, 3)
    search:SetPoint("TOPLEFT", tabs.frame, "TOPRIGHT", 8, 3)
    search:HookScript("OnTextChanged", function() ns.Refresh() end)

    -- The dungeon's header, like the top of a dungeon journal page.
    head = S.Card(area)
    head:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    head:SetPoint("TOPRIGHT", 0, -30 - S.GAP)
    head:Fit(40)
    head.icon = S.IconBox(head.body, 36)
    head.icon:SetPoint("LEFT")
    entranceBtn = iconButton(head.body, ACT_ICON.map)
    fitIcon(entranceBtn, L.PIN_ENTRANCE, 80)
    entranceBtn:SetPoint("RIGHT")
    entranceBtn:SetScript("OnClick", function()
        ns.PinEntrance(ns.selected)
    end)
    -- the run tracker shown again after its cross, or put away: an icon alone, named in its tooltip
    runBtn = iconButton(head.body, ns.OPT_ICON.runTracker)
    runBtn:SetText("")
    runBtn:SetWidth(30)
    runBtn:SetPoint("RIGHT", entranceBtn, "LEFT", -6, 0)
    runBtn:SetScript("OnClick", function() ns.ToggleRun() end)
    runBtn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.OPT_RUN, 1, 1, 1)
        GameTooltip:AddLine(S.Cap(L.RUN_ALT_D), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    runBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    head.range = S.Text(head.body, 13, nil, nil, "bold")
    head.name = ns.Title(head.body, 18)
    head.name:SetPoint("LEFT", head.icon, "RIGHT", 10, 0)
    head.name:SetWordWrap(false)
    head.range:SetPoint("LEFT", head.name, "RIGHT", 8, 0)
    head.range:SetJustifyH("LEFT")
    head.range:SetWordWrap(false)
    head.chips = {}
    for i = 1, 4 do head.chips[i] = headChip(head.body) end

    local function page(p, under)
        p:SetPoint("TOPLEFT", under or head, "BOTTOMLEFT", 0, -S.GAP)
        p:SetPoint("BOTTOMRIGHT")
        p:Hide()
        return p
    end
    PAGES = { page(buildBossPage(area)), page(buildLootPage(area)), page(buildQuestPage(area)),
              page(buildChainPage(area)), page(buildMapPage(area)), buildSettings(area) }
    PAGES[6]:SetPoint("TOPLEFT", 0, -30 - S.GAP)
    PAGES[6]:SetPoint("BOTTOMRIGHT")
    PAGES[6]:Hide()
    -- the Tactics page of a raid is built when it first shows
    buildTactics = function() PAGES[7] = page(ns.BuildTactics(area)) end
    PAGES[1]:Show()
    ns.DisplayFont(frame.title, 17, true)
    -- In the book the way back and the page tabs are dividers on the cover (Book.lua), so the
    -- row they stood in goes and the search moves into the header; in the hub all is as before.
    -- A raid has no quests and no chains (owner's request of 2026-12-11): those tabs go, and
    -- the way back goes to all raids.
    -- Tactics is a raid's tab only (owner's request of 2026-12-11) and stands second there.
    local RAID_GONE, DUNGEON_GONE = { [3] = true, [4] = true }, { [7] = true }
    local TAB_ORDER = { 1, 7, 2, 3, 4, 5, 6 }
    local function fitTabs(raid)
        if tabs.raid == raid then return end
        tabs.raid = raid
        local gone = raid and RAID_GONE or DUNGEON_GONE
        local x = 0
        for _, i in ipairs(TAB_ORDER) do
            local b = tabs.buttons[i]
            local show = not gone[i]
            b:SetShown(show)
            if show then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, 0)
                b.x = x
                x = x + b.w0 + 2
            end
        end
        tabs.frame:SetWidth(x)
        homeBtn:SetText("« " .. (raid and L.ALL_RAIDS or L.ALL_DUNGEONS))
        homeBtn:SetWidth(math.max(96, math.floor((tonumber(homeBtn.text:GetStringWidth()) or 70) + 28)))
        if ns.BookBack then ns.BookBack("« " .. (raid and L.ALL_RAIDS or L.ALL_DUNGEONS)) end
    end
    layoutArea = function(book)
        local raid = not ns.home and ns.selected ~= nil and ns.IsRaid(ns.selected)
        if (raid and RAID_GONE or DUNGEON_GONE)[tabs.selected] then
            tabs:Select(1, true)
            for n, p in ipairs(PAGES) do
                if not (wm.on and p == mapPage) then p:SetShown(n == 1) end
            end
        end
        fitTabs(raid)
        search:SetShown(not ns.home and tabs.selected < 4)
        if book then
            ns.BookTabs(tabLabels, tabs.selected, function(i) tabs:Select(i) end, raid and RAID_GONE or DUNGEON_GONE, TAB_ORDER)
        end
        if area.book == book then return end
        area.book = book
        homeBtn:SetShown(not book)
        tabs.frame:SetShown(not book)
        local top = book and 0 or (-30 - S.GAP)
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 0, top)
        head:SetPoint("TOPRIGHT", 0, top)
        PAGES[6]:ClearAllPoints()
        PAGES[6]:SetPoint("TOPLEFT", 0, top)
        PAGES[6]:SetPoint("BOTTOMRIGHT")
        search:ClearAllPoints()
        if book then
            search:SetParent(frame.bar)
            search:SetPoint("RIGHT", -12, 0)
            search:SetWidth(200)
        else
            search:SetParent(area)
            search:SetPoint("TOPRIGHT", 0, 3)
            search:SetPoint("TOPLEFT", tabs.frame, "TOPRIGHT", 8, 3)
        end
    end
    frame:SetScript("OnShow", function()
        if ns.BisStale then ns.BisStale() end
        ns.Refresh()
    end)
end

function ns.TabNow() return tabs and tabs.selected end

-- Inside a dungeon the journal always opens on that dungeon's list of bosses (owner, 2026-12-01),
-- every time it shows, unless the open asked for something else (ns.aimed: /gdj KEY, a tracker row).
function ns.OpenHere()
    local aimed = ns.aimed
    ns.aimed = nil
    if aimed or not frame then return end
    local here = ns.CurrentDungeon and ns.CurrentDungeon()
    if not here then return end
    ns.selected, ns.home, ns.openQuest = here.key, false, nil
    if tabs and tabs.selected ~= 1 then tabs:Select(1) end
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then
        ns.OpenHere()
        ns.Refresh()
        if not frame.docked then sound(ns.SOUND.open) end
        -- the book only fades in: the skin's slide showed as a jump on the first, slow open
        if not frame.docked then S.MotionIn(frame, 0, S.BASE) end
    else
        ns.aimed = nil
    end
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then
        build()
        rawset(frame, "quietShow", true) -- ns.Toggle gives it its own opening motion
        -- In the hub the window is shown by the hub, not by ns.Toggle.
        frame:HookScript("OnShow", function(self)
            if not self.docked then return end
            ns.OpenHere()
            ns.Refresh()
        end)
        -- the next open of the map starts on its first floor again
        frame:HookScript("OnHide", function(self)
            ns.mapKey = nil
            -- the book closes with its sound; in the hub the window is only a page
            if not self.docked then sound(ns.SOUND.close) end
        end)
    end
    return frame
end
