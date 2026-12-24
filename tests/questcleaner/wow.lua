-- A fake WoW client for tests: just the API Gulli-QuestCleaner calls.
-- Fake{ quests = {...}, texts = {...}, bag = {...}, locale = "enUS" } sets the globals,
-- Load() runs the addon files on it and returns the addon table.

local W = {}

local function stub()
    return setmetatable({}, { __index = function(t, k)
        if k == "TitleText" then return nil end
        if k == "GetWidth" then return function() return 616 end end
        if k == "GetHeight" then return function() return 32 end end
        if k == "GetStringWidth" or k == "GetValue" then return function() return 0 end end
        if k == "IsShown" or k == "IsEnabled" then return function() return true end end
        if k == "GetChecked" then return function() return true end end
        if k == "GetText" then return function() return rawget(t, "_text") end end
        if k == "SetText" then return function(_, v) rawset(t, "_text", v) end end
        if k == "SetScript" then return function(_, n, f) rawset(t, "_" .. n, f) end end
        return function() return stub() end
    end })
end

function Fake(spec)
    W.quests = spec.quests or {}
    W.texts = spec.texts or {}
    W.bag = spec.bag or {}
    W.done = spec.done or {}
    W.abandoned = {}
    W.selected = 0
    W.cursor = nil
    W.frames = {}
    W.printed = {}
    W.combat, W.refuseDelete, W.slowCursor = false, false, false
    W.tags = spec.tags or {}
    W.sold = {}

    C_QuestLog = {
        GetNumQuestLogEntries = function() return #W.quests end,
        GetInfo = function(i)
            local q = W.quests[i]
            if not q then return nil end
            if q.questID and W.abandoned[q.questID] then return { title = "", isHeader = true } end
            return q
        end,
        GetQuestObjectives = function(id)
            for _, q in ipairs(W.quests) do
                if q.questID == id then return q.objectives or {} end
            end
        end,
        GetSelectedQuest = function() return W.selected end,
        SetSelectedQuest = function(id) W.selected = id end,
        SetAbandonQuest = function() W.aimed = spec.aimed or W.selected end,
        GetAbandonQuest = function() return W.aimed end,
        CanAbandonQuest = function(id) return not (spec.stuck and spec.stuck[id]) end,
        AbandonQuest = function() W.abandoned[W.aimed] = true end,
        IsQuestFlaggedCompleted = function(id) return W.done[id] == true end,
        GetQuestTagInfo = function(id) return W.tags[id] end,
        GetMaxNumQuestsCanAccept = function() return spec.maxQuests or 20 end,
        IsComplete = function(id) return spec.complete and spec.complete[id] or false end,
        IsFailed = function(id) return spec.failed and spec.failed[id] or false end,
        GetTitleForQuestID = function(id) return spec.titles and spec.titles[id] end,
    }
    C_Map = { GetAreaInfo = function(id) return spec.areas and spec.areas[id] end }
    GetRealZoneText = function() return spec.zone or "Zone" end
    W.bank = spec.bank or {}
    W.bindings = {}
    SetOverrideBindingClick = function(_, _, key, name) W.bindings[key] = name end
    ClearOverrideBindings = function() W.bindings = {} end
    GetQuestLogQuestText = function(i)
        local q = W.quests[i]
        if q then return q.description, q.summary end
    end
    GetQuestLogSpecialItemInfo = function(i)
        local q = W.quests[i]
        return q and q.special and ("|Hitem:" .. q.special .. "|h[x]|h") or nil
    end
    NUM_BAG_SLOTS = 4
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil
    C_Container = {
        GetContainerNumSlots = function(b) return (b == 0 and #W.bag) or (b == -1 and #W.bank) or 0 end,
        GetContainerItemInfo = function(b, s)
            local it = (b == 0 and W.bag[s]) or (b == -1 and W.bank[s])
            if not it or it.gone then return nil end
            return { itemID = it.id, hyperlink = "|cffffffff|Hitem:" .. it.id .. "|h[" .. it.name .. "]|h|r",
                     stackCount = it.count or 1, isLocked = false, iconFileID = 1 }
        end,
        GetContainerItemQuestInfo = function(b, s)
            local it = b == -1 and W.bank[s] or W.bag[s]
            return { isQuestItem = it and it.questItem or false, questID = it and it.starts }
        end,
        PickupContainerItem = function(b, s) W.cursor, W.cursorBag = s, b end,
        UseContainerItem = function(b, s) W.sold[W.bag[s].name] = true; W.bag[s].gone = true end,
        GetContainerNumFreeSlots = function(b) if b == 1 and spec.quiver then return spec.quiver, 1 end return b == 0 and (spec.free or 0) or 0, 0 end,
    }
    C_Item = {
        GetItemInfoInstant = function(id)
            for _, it in ipairs(W.bag) do
                if it.id == id then return id, nil, nil, nil, nil, it.class end
            end
            for _, it in ipairs(W.bank) do
                if it.id == id then return id, nil, nil, nil, nil, it.class end
            end
        end,
        GetItemNameByID = function(id)
            for _, it in ipairs(W.bag) do if it.id == id and it.name ~= "" then return it.name end end
        end,
        GetItemInfo = function(id)
            for _, it in ipairs(W.bag) do
                if it.id == id then return it.name, nil, nil, nil, nil, nil, nil, nil, nil, nil, it.price or 0, it.class, 0, it.bind or 0 end
            end
        end,
    }
    local function held() return (W.cursorBag == -1 and W.bank or W.bag)[W.cursor] end
    GetCursorInfo = function() if W.cursor then return "item", held().id end end
    ClearCursor = function() W.cursor = nil end
    -- The real client allows one DeleteCursorItem per hardware event and blocks the
    -- next one; W.Click() is a new click.
    W.hw = true
    W.Click = function() W.hw = true end
    DeleteCursorItem = function()
        if not W.hw then error("ADDON_ACTION_BLOCKED: DeleteCursorItem()") end
        W.hw = false
        if W.refuseDelete then return end
        held().gone = true
        -- The real client confirms a delete later; until then the cursor may still show it.
        if not W.slowCursor then W.cursor = nil end
    end
    InCombatLockdown = function() return W.combat == true end
    GetLocale = function() return spec.locale or "enUS" end
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    SlashCmdList = {}
    CreateFrame = function() local f = stub(); W.frames[#W.frames + 1] = f; return f end
    UIParent, GameTooltip, UISpecialFrames = stub(), stub(), {}
    tinsert = table.insert
    UnitLevel = function() return spec.level or 40 end
    UnitClass = function() return "Mage", "MAGE", 8 end
    UnitRace = function() return "Human", "Human", spec.race or 1 end
    UnitQuestTrivialLevelRange = spec.greenRange and function() return spec.greenRange end or nil
    GetQuestGreenRange = nil
    time = function() return 1000 end
    RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    GetQuestDifficultyColor = function() return { r = 1, g = 0.5, b = 0 } end
    C_Timer = { After = function(_, f) f() end }
    print = function(...) W.printed[#W.printed + 1] = table.concat({ ... }, " ") end
    GulliQuestCleanerDB = spec.db
    GulliQuestCleanerCharDB = spec.charDB
    return W
end

function Load(dir)
    dir = dir or "Gulli-QuestCleaner/"
    local ns = {}
    for line in io.lines(dir .. "Gulli-QuestCleaner.toc") do
        line = line:gsub("\r", "")
        if line:match("%.lua$") then assert(loadfile(dir .. line))("Gulli-QuestCleaner", ns) end
    end
    for _, f in ipairs(W.frames) do
        local onEvent = rawget(f, "_OnEvent")
        if onEvent then onEvent(f, "ADDON_LOADED", "Gulli-QuestCleaner") end
    end
    return ns
end

-- Sends a game event to every frame that listens.
function Fire(event, ...)
    for _, f in ipairs(W.frames) do
        local onEvent = rawget(f, "_OnEvent")
        if onEvent then onEvent(f, event, ...) end
    end
end

-- The text shown on a widget: its own, or that of its label (flat buttons keep it there).
function TextOf(f)
    local t = rawget(f, "_text")
    if t then return t end
    local label = rawget(f, "text")
    return label and rawget(label, "_text")
end

-- Buttons of the built window, found by their text or a field.
function Find(test)
    for _, f in ipairs(W.frames) do
        if test(f) then return f end
    end
end

dofile("tests/protected.lua")(W)

return W
