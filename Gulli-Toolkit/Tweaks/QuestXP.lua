-- Quest XP: the tooltip of a quest in the quest log says from which level the quest pays less
-- experience and from which level it turns grey, so the player knows how long it can wait.

local _, ns = ...

local active, hooked

local readable = ns.Game.Readable
local ICON = "Interface\\Icons\\Spell_ChargePositive"

-- The classic rule: full experience while the character is at most this many levels above the
-- quest, then 80%, 60%, 40%, 20% and 10% from ten levels above.
ns.QXP_FULL_ABOVE = 5

local function num(v)
    if not readable(v) then return nil end
    v = tonumber(v)
    if not v or v ~= v then return nil end
    return v
end

-- The green range at a level by the classic grey levels (0 up to 5, then level - 5 - floor(level/10)
-- up to 39, level - 1 - floor(level/5) up to 59, level - 9 from 60).
function ns.QuestGreenRange(level)
    if level <= 5 then return 5 end
    if level <= 39 then return 4 + math.floor(level / 10) end
    if level <= 59 then return math.floor(level / 5) end
    return 8
end

-- The share of the experience a quest pays at a level, 1 for all of it.
function ns.QuestXPShare(quest, level)
    return math.max(1, math.min(10, 2 * (quest - level) + 20)) / 10
end

-- The level from which a quest pays less (nil when the character cannot reach it while it still
-- earns experience), and the level from which it is grey (true when it is grey now). `now` is the
-- game's green range for the character's own level, which wins over the table there.
function ns.QuestXPLevels(quest, mine, maxLevel, now)
    quest, mine, maxLevel, now = num(quest), num(mine), num(maxLevel) or 60, num(now)
    if not quest or quest <= 0 or not mine or mine <= 0 or mine >= maxLevel then return nil end
    local function range(level)
        if level == mine and now and now > 0 then return now end
        return ns.QuestGreenRange(level)
    end
    local less = quest + ns.QXP_FULL_ABOVE + 1
    if less >= maxLevel then less = nil end
    local grey
    if mine - quest > range(mine) then
        grey = true
    else
        for level = math.max(quest, mine + 1), maxLevel - 1 do
            if level - quest > range(level) then grey = level; break end
        end
    end
    return less, grey
end

local function maxLevel()
    local f = rawget(_G, "GetMaxLevelForPlayerExpansion") or rawget(_G, "GetMaxPlayerLevel")
    local ok, v = false, nil
    if f then ok, v = pcall(f) end
    v = ok and num(v)
    if not v or v < 1 then v = 60 end
    return v
end

local function greenNow()
    local f = C_QuestLog and C_QuestLog.GetTrivialRange
    local ok, v = false, nil
    if f then ok, v = pcall(f)
    elseif rawget(_G, "UnitQuestTrivialLevelRange") then ok, v = pcall(UnitQuestTrivialLevelRange, "player") end
    return ok and num(v) or nil
end

-- The lines of the Gulli block for a quest of `quest` level, for a character of `mine`.
function ns.QuestXPLines(quest, mine, maxL, now)
    local S, L = ns.Skin, ns.L
    local less, grey = ns.QuestXPLevels(quest, mine, maxL, now)
    if not less and not grey then return {} end
    local lines = {}
    local function add(left, right, color)
        lines[#lines + 1] = { group = "quest", icon = #lines == 0 and ICON or nil, sub = #lines > 0,
            left = left, right = right, color = color or S.MUTED, rcolor = S.TEXT }
    end
    local share = ns.QuestXPShare(quest, mine)
    if grey == true then
        add(L.QXP_GREY_NOW, ("%d%%"):format(share * 100), S.MUTED)
        return lines
    end
    if less and grey and less == grey and mine < less then
        add(L.QXP_BOTH, tostring(less), S.WARN)
        return lines
    end
    local function addLess()
        if mine >= less then add(L.QXP_SHARE, ("%d%%"):format(share * 100), S.WARN)
        else add(L.QXP_LESS, tostring(less), S.WARN) end
    end
    -- What comes first stands first (at low levels a quest turns grey before it pays less).
    if grey and (not less or (grey < less and mine < grey)) then
        add(L.QXP_GREY, tostring(grey), S.MUTED)
        if less then addLess() end
    else
        if less then addLess() end
        if grey then add(L.QXP_GREY, tostring(grey), S.MUTED) end
    end
    return lines
end

local function questLevelOf(button, questID)
    local info = button and rawget(button, "info")
    local level = info and (num(info.difficultyLevel) or num(info.level))
    if (not level or level <= 0) and questID and C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
        local ok, v = pcall(C_QuestLog.GetQuestDifficultyLevel, questID)
        level = ok and num(v) or nil
    end
    return level
end

local function show(button, questID)
    if not active or not GameTooltip then return 0 end
    if GameTooltip.IsForbidden and GameTooltip:IsForbidden() then return 0 end
    local quest = questLevelOf(button, questID)
    if not quest or quest <= 0 then return 0 end
    local lines = ns.QuestXPLines(quest, num(UnitLevel and UnitLevel("player")), maxLevel(), greenNow())
    if #lines == 0 then return 0 end
    return ns.Skin.TipDraw(GameTooltip, lines)
end
ns.QuestXPShow = show

local function hook()
    if hooked then return end
    local reg = rawget(_G, "EventRegistry")
    if reg and reg.RegisterCallback then
        hooked = true
        reg:RegisterCallback("QuestMapLogTitleButton.OnEnter", function(_, button, questID)
            show(button, questID)
        end, ns)
    elseif hooksecurefunc and rawget(_G, "QuestMapLogTitleButton_OnEnter") then
        hooked = true
        hooksecurefunc("QuestMapLogTitleButton_OnEnter", function(button)
            show(button, button and rawget(button, "questID"))
        end)
    end
end

ns.AddTweak({
    key = "questXP", group = "quests", icon = ICON, star = true,
    enable = function() active = true; hook() end,
    disable = function() active = false end,
})
