-- Quest level: the quest window shows the quest's level beside its title before the player takes
-- it, in the colour of its difficulty and with the step from the character's level: "53 (+3)".

local _, ns = ...

local active, hooked

local function readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- "53 (+3)", "50 (-2)" or "52" for the character's own level; nil without a level.
function ns.QuestLevelText(level, mine)
    if not readable(level) or type(level) ~= "number" or level <= 0 then return nil end
    if not readable(mine) or type(mine) ~= "number" or mine <= 0 then return tostring(level) end
    local d = level - mine
    if d == 0 then return tostring(level) end
    return ("%d (%s%d)"):format(level, d > 0 and "+" or "-", math.abs(d))
end

local function questLevel(id)
    local f = C_QuestLog and C_QuestLog.GetQuestDifficultyLevel
    if not f or not id or id == 0 then return nil end
    local ok, level = pcall(f, id)
    if ok and readable(level) then return level end
end

-- The title with the level after it, coloured; the colour is darker on the light parchment.
function ns.QuestLevelTitle(title, level, mine, light)
    local text = ns.QuestLevelText(level, mine)
    if type(title) ~= "string" or not readable(title) or not text then return nil end
    local c = ns.Skin.LevelColor(level)
    local k = light and 1 or 0.62
    return ("%s  |cff%02x%02x%02x%s|r"):format(title, c[1] * k * 255, c[2] * k * 255, c[3] * k * 255, text)
end

local function show(template, parent)
    if not active then return end
    local detail = rawget(_G, "QUEST_TEMPLATE_DETAIL")
    local child = rawget(_G, "QuestDetailScrollChildFrame")
    if not (detail and template == detail) and not (child and parent == child) then return end
    local header = rawget(_G, "QuestInfoTitleHeader")
    if not header or not GetQuestID then return end
    local level = questLevel(GetQuestID())
    local light = QuestTextContrast and QuestTextContrast.UseLightText and QuestTextContrast.UseLightText()
    local text = ns.QuestLevelTitle(header:GetText(), level, UnitLevel and UnitLevel("player"), light)
    if text then header:SetText(text) end
end
ns.QuestLevelShow = show

ns.AddTweak({
    key = "questLevel", group = "quests", icon = "Interface\\Icons\\INV_Misc_Note_02", star = true,
    enable = function()
        active = true
        if not hooked and hooksecurefunc and rawget(_G, "QuestInfo_Display") then
            hooked = true
            hooksecurefunc("QuestInfo_Display", function(template, parent) show(template, parent) end)
        end
    end,
    disable = function() active = false end,
})
