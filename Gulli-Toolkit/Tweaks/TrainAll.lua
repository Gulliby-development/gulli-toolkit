-- Train all: one button on the trainer's window that learns every available skill the money
-- covers, cheapest first. It buys only inside the player's click.

local _, ns = ...

local frame, button

local KINDS = { available = true, unavailable = true, used = true }

-- The service's state. The retail client gives (name, type, texture, ...), a classic one
-- (name, subText, type, ...): the one that names a state wins.
function ns.TrainKind(i)
    local _, a, b = GetTrainerServiceInfo(i)
    if KINDS[a] then return a end
    if KINDS[b] then return b end
end

local function petTrainer()
    local C = rawget(_G, "C_Trainer")
    local E = rawget(_G, "Enum")
    if not (C and C.GetTrainerType and E and E.TrainerType and E.TrainerType.Pet) then return false end
    local ok, kind = pcall(C.GetTrainerType)
    return ok and kind == E.TrainerType.Pet
end

-- The trainer's available skills and recipes that the money covers, cheapest first:
-- { { index, cost } }, their total, and how many more are available that the money does not cover.
-- A pet trainer costs training points, not money, and a new profession or its next rank
-- (the game asks before it takes a profession slot) stays for the game's own Train button.
function ns.TrainPlan(money)
    local list = {}
    if not GetNumTrainerServices or not GetTrainerServiceInfo or petTrainer() then return list, 0, 0 end
    local step = GetTrainerServiceStepIndex and GetTrainerServiceStepIndex()
    for i = 1, GetNumTrainerServices() or 0 do
        if ns.TrainKind(i) == "available" then
            local cost, isProfession
            if GetTrainerServiceCost then cost, isProfession = GetTrainerServiceCost(i) end
            if not (isProfession and (step == nil or step == i)) then
                list[#list + 1] = { index = i, cost = tonumber(cost) or 0 }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.index < b.index
    end)
    local out, total = {}, 0
    for _, s in ipairs(list) do
        if total + s.cost <= (money or 0) then out[#out + 1] = s; total = total + s.cost end
    end
    return out, total, #list - #out
end

local function money() return GetMoney and GetMoney() or 0 end

local function refresh()
    if not button then return end
    local plan, total = ns.TrainPlan(money())
    local S = ns.Skin
    button:SetText(#plan > 0 and ns.L.TW_TRAIN_BTN:format(#plan, S.MoneyIcons(total, true)) or ns.L.TW_TRAIN_NONE)
    button:SetEnabled(#plan > 0)
    button:SetWidth(math.max(140, math.ceil((button.text:GetStringWidth() or 0) + 28)))
end

-- Buys from the highest index down, so the indexes still to buy do not move.
function ns.TrainAll()
    local plan = ns.TrainPlan(money())
    table.sort(plan, function(a, b) return a.index > b.index end)
    for _, s in ipairs(plan) do
        if BuyTrainerService then BuyTrainerService(s.index) end
    end
    return #plan
end

local function host()
    return ClassTrainerFrame
end

local function build()
    local f = host()
    local S = ns.Skin
    if button or not f or not S then return end
    button = S.Button(f, 170, 28)
    S.Primary(button)
    -- Under the window's bottom right corner: the footer beside the game's Train button holds
    -- the money and has no room left for a second button.
    button:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -4)
    button:SetScript("OnClick", function()
        ns.TrainAll()
        if C_Timer and C_Timer.After then C_Timer.After(0.3, refresh) end
    end)
    button:HookScript("OnEnter", function(self)
        local plan, total, short = ns.TrainPlan(money())
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.L.TW_TRAIN_HEAD)
        GameTooltip:AddLine(ns.L.TW_TRAIN_HOW, 0.82, 0.78, 0.68, true)
        if #plan > 0 then
            GameTooltip:AddLine(ns.L.TW_TRAIN_TIP:format(#plan, S.MoneyText(total)), 1, 1, 1, true)
        else
            GameTooltip:AddLine(ns.L.TW_TRAIN_EMPTY, 1, 1, 1, true)
        end
        if short > 0 then GameTooltip:AddLine(ns.L.TW_TRAIN_SHORT:format(short), 1, 0.45, 0.4, true) end
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function onEvent(_, event)
    if event == "TRAINER_SHOW" then build() end
    if button then
        if event == "TRAINER_CLOSED" then button:Hide()
        elseif event == "TRAINER_SHOW" or button:IsShown() then button:Show(); refresh() end
    end
end
ns.TrainAllEvent = onEvent
ns.TrainAllButton = function() return button end

ns.AddTweak({
    key = "trainAll", group = "level", icon = "Interface\\Icons\\INV_Misc_Book_11", star = true,
    enable = function()
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", onEvent)
        frame:RegisterEvent("TRAINER_SHOW")
        frame:RegisterEvent("TRAINER_UPDATE")
        frame:RegisterEvent("TRAINER_CLOSED")
        frame:RegisterEvent("PLAYER_MONEY")
        if button and host() and host():IsShown() then button:Show(); refresh() end
    end,
    disable = function()
        if frame then frame:UnregisterAllEvents() end
        if button then button:Hide() end
    end,
})
