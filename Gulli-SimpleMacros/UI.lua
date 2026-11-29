-- The window, narrow: three page tabs. My macros lists the macros the module keeps for this
-- character, All for my class every macro of the class by kind (the ones not learned yet dim),
-- Settings the few settings for all of them. A row has the macro's icon (a click puts it on the
-- cursor for a bar), its name and spells, a gear for its own options and its switch.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local frame, tabs, pages, lists, empties = nil, nil, {}, {}, {}
ns.tab = 1
ns.open = {} -- macro key -> its options are shown

local HEAD_H, ROW_H, OPT_H = 30, 46, 34

local function hideTip() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

-- The macro's text in its tooltip, and why it is dim.
local function showTip(owner, info)
    -- Kind heads and option rows have no label: they show no macro tooltip.
    if not (info and info.label and GameTooltip and GameTooltip.SetOwner) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(info.label)
    if info.body then
        for line in info.body:gmatch("[^\n]+") do
            if line ~= "#showtooltip" then GameTooltip:AddLine(line, S.MUTED[1], S.MUTED[2], S.MUTED[3], true) end
        end
    end
    if info.made then GameTooltip:AddLine(L.PICK_TIP, S.FAINT[1], S.FAINT[2], S.FAINT[3], true) end
    GameTooltip:Show()
end
ns.ShowTip = showTip

-- The line under a macro's name: its spells, or what keeps it from being made.
function ns.SubLine(info)
    if info.why == "unknown" then return S.Hex(S.FAINT) .. L.NOT_LEARNED .. "|r" end
    if info.why == "long" then return S.Hex(S.WARN) .. L.TOO_LONG .. "|r" end
    local text = table.concat(info.parts, ", ")
    -- one spell named like the row: what it aims at says more
    if #info.parts <= 1 and (info.parts[1] == nil or info.parts[1] == info.label) then
        local tags = {}
        for _, o in ipairs({ "mouse", "focus", "self", "chan" }) do
            if info.applies[o] and ns.Opt(info.key, o) then tags[#tags + 1] = L["OPT_" .. o] end
        end
        text = table.concat(tags, ", ")
    end
    if info.edited then text = S.Hex(S.WARN) .. L.EDITED .. "|r" end
    return text
end

-- The options a macro has, in window order, plus its spell choice.
function ns.OptionsOf(info)
    local out = {}
    for _, o in ipairs(ns.OPTS) do if info.applies[o] then out[#out + 1] = o end end
    if info.def.picks then out[#out + 1] = "pick" end
    return out
end

-- The rows of a page: macros, kind heads and the open options under a macro.
function ns.Rows(tab)
    tab = tab or ns.tab
    local rows = {}
    local byKind = {}
    for _, d in ipairs(ns.Defs()) do
        local info = ns.Info(d)
        if tab == 2 or info.on then
            byKind[d.kind] = byKind[d.kind] or {}
            table.insert(byKind[d.kind], info)
        end
    end
    for _, kind in ipairs(ns.KINDS) do
        local list = byKind[kind]
        if list then
            -- learned first, so what can be turned on stands on top
            if tab == 2 then
                table.sort(list, function(a, b)
                    if (a.why == "unknown") ~= (b.why == "unknown") then return b.why == "unknown" end
                    return false
                end)
            end
            rows[#rows + 1] = { head = kind }
            for _, info in ipairs(list) do
                rows[#rows + 1] = info
                if ns.open[info.key] then
                    for _, o in ipairs(ns.OptionsOf(info)) do rows[#rows + 1] = { opt = o, info = info } end
                end
            end
        end
    end
    return rows
end

local function makeRow(r)
    r.headIcon = S.IconBox(r, 20)
    r.headIcon:SetPoint("LEFT", 2, 0)
    r.head = S.Text(r, 12, S.GOLD_DIM, nil, "bold")
    r.head:SetPoint("LEFT", r.headIcon, "RIGHT", 8, 0)
    r.head:SetPoint("RIGHT", -8, 0)
    r.head:SetJustifyH("LEFT")
    r.head:SetWordWrap(false)
    r.icon = S.IconBox(r, 30)
    r.icon:SetPoint("LEFT", 2, 0)
    r.pick = CreateFrame("Button", nil, r)
    r.pick:SetAllPoints(r.icon)
    r.pick:SetScript("OnClick", function(self)
        local info = self:GetParent().info
        if info and info.made then ns.PickUp(info.key) end
    end)
    r.pick:SetScript("OnEnter", function(self) local info = self:GetParent().info; if info then showTip(self, info) end end)
    r.pick:SetScript("OnLeave", hideTip)
    r.switch = S.Switch(r)
    r.switch:SetPoint("RIGHT", -4, 0)
    r.switch:SetScript("OnClick", function(self)
        local info = self:GetParent().info
        if info then ns.SetOn(info.key, not info.on) end
    end)
    r.gear = S.Button(r, 30, 28)
    r.gear:SetPoint("RIGHT", r.switch, "LEFT", -6, 0)
    S.SetButtonIcon(r.gear, S.TAB.settings, 16)
    r.gear:SetScript("OnClick", function(self)
        local info = self:GetParent().info
        if not info then return end
        ns.open[info.key] = not ns.open[info.key] or nil
        ns.Refresh()
    end)
    r.gear:HookScript("OnEnter", function(self)
        if not (GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.OPTS_TIP)
        GameTooltip:Show()
    end)
    r.gear:HookScript("OnLeave", hideTip)
    r.name = S.Text(r, 13)
    r.name:SetWordWrap(false)
    r.name:SetJustifyH("LEFT")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 2)
    r.name:SetPoint("RIGHT", r.gear, "LEFT", -8, 0)
    r.sub = S.Text(r, 12, S.MUTED)
    r.sub:SetWordWrap(false)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.sub:SetPoint("RIGHT", r.gear, "LEFT", -8, 0)
    -- an option of the macro above: a switch with its label, or the spell choice
    r.optSwitch = S.Switch(r)
    r.optSwitch:SetPoint("LEFT", 48, 0)
    r.optSwitch:SetScript("OnClick", function(self)
        local p = self:GetParent()
        ns.SetOpt(p.info.key, p.opt, not ns.Opt(p.info.key, p.opt))
    end)
    r.optIcon = S.IconBox(r, 20)
    r.optIcon:SetPoint("LEFT", r.optSwitch, "RIGHT", 6, 0)
    r.optLabel = S.Text(r, 12)
    r.optLabel:SetWordWrap(false)
    r.optLabel:SetJustifyH("LEFT")
    r.optLabel:SetPoint("LEFT", r.optIcon, "RIGHT", 8, 0)
    r.optLabel:SetPoint("RIGHT", -8, 0)
    r.choice = S.Button(r, 200, 28)
    r.choice:SetPoint("RIGHT", -4, 0)
    r.choice:SetScript("OnClick", function(self)
        local info = self:GetParent().info
        local def = info.def
        local now = ns.Pick(def, ns.cdb.picks) or 1
        for step = 1, #def.picks do
            local j = (now + step - 1) % #def.picks + 1
            if ns.Known(def.picks[j][1]) then ns.SetPick(def.key, j) break end
        end
        ns.Refresh()
    end)
    if r.EnableMouse then r:EnableMouse(true) end
    r:SetScript("OnEnter", function(self)
        if not self.info then return end
        if not self.opt then showTip(self, self.info) return end
        local d = L["D_" .. self.opt]
        if self.opt == "pick" or not (GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["OPT_" .. self.opt])
        GameTooltip:AddLine(d, S.MUTED[1], S.MUTED[2], S.MUTED[3], true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", hideTip)
end

local function fillRow(r, item)
    local head, opt = item.head, item.opt
    local info = head and nil or (opt and item.info or item)
    r.info, r.opt = info, opt
    r.headIcon:SetShown(head ~= nil)
    r.head:SetShown(head ~= nil)
    local macro = not head and not opt
    for _, w in ipairs({ r.icon, r.pick, r.switch, r.gear, r.name, r.sub }) do w:SetShown(macro) end
    for _, w in ipairs({ r.optSwitch, r.optIcon, r.optLabel }) do w:SetShown(opt ~= nil and opt ~= "pick") end
    r.choice:SetShown(opt == "pick")
    r:SetAlpha(1)
    if head then
        r.headIcon:SetIcon(ns.KIND_ICON[head])
        r.head:SetText(S.Upper(L["K_" .. head]))
        return
    end
    if opt == "pick" then
        r.optIcon:Show()
        r.optLabel:Show()
        r.optIcon:SetIcon(ns.OPT_ICON.pick)
        r.optLabel:SetText(L.OPT_pick)
        r.optLabel:SetPoint("RIGHT", r.choice, "LEFT", -8, 0)
        local i = ns.Pick(info.def, ns.cdb.picks)
        local id = i and info.def.picks[i][1]
        r.choice:SetText(id and ns.SpellName(id) or "-")
        r.choice:SetEnabled(i ~= nil)
        return
    end
    if opt then
        r.optIcon:SetIcon(ns.OPT_ICON[opt])
        r.optLabel:SetText(L["OPT_" .. opt])
        r.optLabel:SetPoint("RIGHT", -8, 0)
        r.optSwitch:SetChecked(ns.Opt(info.key, opt))
        r:SetAlpha(info.edited and 0.45 or 1)
        return
    end
    r.icon:SetIcon(info.icon)
    r.name:SetText(info.label or info.key)
    local sub = ns.SubLine(info)
    r.sub:SetText(sub)
    -- a name alone stands in the middle of its row
    r.name:ClearAllPoints()
    if sub == "" then r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    else r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 2) end
    r.name:SetPoint("RIGHT", r.gear, "LEFT", -8, 0)
    r.switch:SetChecked(info.on)
    r.switch:SetEnabled(info.why ~= "unknown" or info.on)
    r.gear:SetShown(#ns.OptionsOf(info) > 0)
    r:SetAlpha(info.why == "unknown" and 0.5 or 1)
end

local function heightOf(item)
    if item.head then return HEAD_H end
    if item.opt then return OPT_H end
    return ROW_H
end

local function listPage(body, i)
    local p = CreateFrame("Frame", nil, body)
    local list = S.List(p, ROW_H, makeRow, fillRow)
    list.heightOf = heightOf
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMRIGHT", -10, 0)
    lists[i] = list
    empties[i] = S.Empty(list)
    return p
end

local function settingsPage(body, width)
    local page = S.ScrollPage(body, width)
    local p = page.inner
    local st = S.Stack(p)
    local mods = {}
    for i, m in ipairs(ns.MODS) do mods[i] = L["MOD_" .. m] end
    local modTabs = S.Tabs(p, mods, 70, function(i) ns.SetPref("mod", ns.MODS[i]) end, 28)
    modTabs.frame:SetSize(3 * 70 + 4, 28)
    page.modTabs = modTabs
    local function sw(key)
        return { L["OPT_" .. key], L["D_" .. key], function() return ns.db[key] ~= false end,
                 function(v) ns.SetPref(key, v and true or false) end, icon = ns.OPT_ICON[key] }
    end
    local card, h = S.SettingsCard(p, L.TAB_SET, {
        { L.OPT_mod, L.D_mod, control = modTabs.frame, icon = ns.OPT_ICON.mod },
        sw("mouse"), sw("focus"), sw("self"), sw("auto"), sw("toast"),
    })
    st:Add(card, h)
    local open = S.FitButton(p, L.OPEN, 28, 90)
    open:SetScript("OnClick", function()
        if SlashCmdList and SlashCmdList.GULLITOOLKIT then SlashCmdList.GULLITOOLKIT("tweaks") end
    end)
    page.tweaks = open
    card, h = S.SettingsCard(p, nil, { { L.OPT_tweaks, L.D_tweaks, control = open, icon = ns.OPT_ICON.tweaks } })
    st:Add(card, h)
    page:SetContent(st:Height())
    return page
end

function ns.Refresh()
    if not (frame and frame:IsShown() and ns.cdb) then return end
    if tabs.selected ~= ns.tab then tabs:Select(ns.tab, true) end
    for i, p in ipairs(pages) do p:SetShown(i == ns.tab) end
    if ns.tab <= 2 then
        local rows = ns.Rows(ns.tab)
        lists[ns.tab]:SetData(rows)
        empties[ns.tab]:SetShown(#rows == 0)
        empties[ns.tab]:Set(L.EMPTY_MINE, L.EMPTY_MINE_SUB)
    else
        local sel = 1
        for i, m in ipairs(ns.MODS) do if m == ns.db.mod then sel = i end end
        pages[3].modTabs:Select(sel, true)
        pages[3].tweaks:SetEnabled(SlashCmdList and SlashCmdList.GULLITOOLKIT ~= nil)
    end
    local text = L.STATUS:format(ns.CharMacros(), ns.MaxChar())
    local color = S.MUTED
    if ns.full then text, color = text .. " " .. L.FULL, S.WARN
    elseif ns.pending then text = text .. " " .. L.COMBAT_WAIT end
    frame.footer:SetStatus(text, color)
end

local function build()
    frame = S.Window("GulliSimpleMacrosFrame", L.TITLE, S.NARROW_W, S.DOCK_H)
    local body, width = frame.body, frame.inner[1]
    local ft = S.Footer(frame)
    local update = S.Primary(S.FitButton(ft, L.UPDATE, 32, 110))
    update:SetScript("OnClick", function() ns.ready = true; ns.Sync(); ns.Refresh() end)
    ft:Add(update)
    tabs = S.PageTabs(body, { L.TAB_MINE, L.TAB_ALL, L.TAB_SET }, nil, function(i)
        ns.tab = i
        ns.Refresh()
    end, nil, { S.TAB.list, S.TAB.char, S.TAB.settings })
    pages[1] = listPage(body, 1)
    pages[2] = listPage(body, 2)
    pages[3] = settingsPage(body, width)
    for _, p in ipairs(pages) do
        p:SetPoint("TOPLEFT", 0, -(30 + S.GAP))
        p:SetPoint("BOTTOMRIGHT")
    end
    frame:HookScript("OnShow", function()
        -- a character with nothing made yet starts on the whole list
        if ns.Count() == 0 and ns.tab == 1 then ns.tab = 2 end
        ns.Refresh()
    end)
end

function ns.Toggle()
    if S.ToggleWindow(ns.Window()) then ns.Refresh() end
end

-- The window, for the hub (/gulli) to show inside it.
function ns.Window()
    if not frame then build() end
    return frame
end

-- For the tests and the previews.
function ns.Parts() return frame, tabs, pages, lists end
