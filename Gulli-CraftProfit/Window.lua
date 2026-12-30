-- Craft Profit in the game's own profession window: the profit of every recipe in its list, and
-- what the chosen recipe costs, brings and returns. This file holds the rules: when each part
-- shows (ns.WindowOn), the figures (ns.WindowCalc, ns.WindowFigure) and the words of the chosen
-- recipe's block (ns.WindowFacts). WindowUI.lua only draws. Nothing here runs before the game's
-- window shows.

local _, ns = ...
local L = ns.L

-- The settings, each "auto" (on while no other addon shows the same), "on" or "off", and the part
-- of the window each one is about.
ns.WIN_KEYS = { winList = "list", winBlock = "block" }
ns.WIN_WAIT = 0.2 -- seconds: a burst of changes counts once
ns.WIN_BATCH = 2 -- the same while a batch of crafts runs: every craft changes the bags
local JOB = "craftProfitWindow"

-- ---------- other addons that show the same ----------

-- A value of another addon's saved variable, by its path; nil when any step is missing.
local function read(name, ...)
    local v = _G[name]
    for i = 1, select("#", ...) do
        if type(v) ~= "table" then return nil end
        v = v[(select(i, ...))]
    end
    return v
end
-- Its switch is on unless the save says false: a switch we cannot read counts as on, so we
-- never draw over another addon by a guess.
local function on(name, ...)
    local path = { ... }
    return function() return read(name, unpack(path)) ~= false end
end
local function always() return true end

-- Auctionator writes the cost and the profit under the reagents.
local function auctionator()
    local A = _G.Auctionator
    local C = type(A) == "table" and A.Config
    if type(C) ~= "table" or type(C.Get) ~= "function" or type(C.Options) ~= "table" then return true end
    for _, key in ipairs({ "CRAFTING_INFO_SHOW", "CRAFTING_INFO_SHOW_PROFIT" }) do
        local option = C.Options[key]
        if option then
            local ok, v = pcall(C.Get, option)
            if ok and v == false then return false end
        end
    end
    return true
end

-- EllesmereUI lays the recipe rows out anew (its own column at the right); it shows no profit
-- there, but our text needs another place.
local function called(t, key)
    if type(t[key]) ~= "function" then return false end
    local ok, v = pcall(t[key])
    return ok and v and true or false
end
function ns.WindowRestyled()
    local E, db = _G.EllesmereUI, _G.EllesmereUIDB
    if type(E) ~= "table" or type(db) ~= "table" or _G.EUI_CLIENT_BLOCKED == true then return false end
    if not ns.AddonLoaded("EllesmereUIBlizzardSkin") then return false end
    if db.reskinProfessions == false or db.professionTabs == false then return false end
    return not called(E, "PadGamepadUI") and not called(E, "BlizzWindowSkinsKilled")
end

-- The addons that show a profit in the game's profession window: the folder (from its TOC), the
-- name to show, and for each part whether it shows it now. An addon whose own window replaces the
-- game's needs no row. A new one gets a row here and a case in the tests.
ns.WIN_OTHERS = {
    { "Auctionator", "Auctionator", block = auctionator },
    { "CraftProfit", "CraftProfit", list = on("CraftProfitDB", "settings", "showRowTags"),
      block = on("CraftProfitDB", "settings", "showPanel") },
    { "Arbitrage", "Arbitrage", list = on("ARBITRAGE_CONFIG", "showCraftingWindowProfits") },
    { "ProfessionSage", "Profession Sage", list = on("ProfessionSageDB", "showRowProfit") },
    { "BelToolbox", "BelToolbox", list = on("BelToolboxDB", "professionProfit", "enabled") },
    { "Peon_Profession", "Peon", list = on("PeonProfessionDB", "craftList"), block = on("PeonProfessionDB", "craftBlock") },
    { "Everloot", "Everloot", list = always, block = always },
    { "KorwinEconomy", "Korwin Economy", block = always },
    { "AzerothMeteorology", "Azeroth Meteorology", block = on("AzerothMeteorologyDB", "settings", "showCraftProfit") },
    -- it leaves the rows alone where EllesmereUI lays them out
    { "TradeCraft", "TradeCraft", list = function() return not ns.WindowRestyled() end },
}

function ns.AddonLoaded(folder)
    local fn = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, folder)
    return ok and loaded and true or false
end

-- The name of a loaded addon that shows this part ("list" or "block") now, or nil.
function ns.WindowOther(part)
    for _, o in ipairs(ns.WIN_OTHERS) do
        if o[part] and ns.AddonLoaded(o[1]) and o[part]() then return o[2] end
    end
end

-- ---------- the settings ----------

-- Is this part on, and why not when it is off by itself. The player's own choice wins over
-- another addon; without auction prices there is nothing to show, and the choice is kept.
function ns.WindowOn(key)
    if not ns.HasPrices or not ns.HasPrices() then return false, L.WIN_NO_PRICES end
    local prefs = ns.db and ns.db.prefs
    local v = type(prefs) == "table" and prefs[key] or nil
    if v == "on" then return true end
    if v == "off" then return false end
    local other = ns.WindowOther(ns.WIN_KEYS[key])
    if other then return false, L.WIN_OTHER:format(other) end
    return true
end

function ns.SetWindowPref(key, value)
    if not ns.db or not ns.WIN_KEYS[key] then return end
    if type(ns.db.prefs) ~= "table" then ns.db.prefs = {} end
    ns.db.prefs[key] = value and "on" or "off"
    ns.WindowDirty()
    if ns.Refresh then ns.Refresh() end
end

-- ---------- the figures ----------

local figures, figuresOf = {}, nil -- recipe id -> what ns.CraftRow gives and `chance`; whose they are
local again, waiting

function ns.WindowFigure(rid)
    if ns.paused or not figuresOf or not rid then return nil end
    return figures[rid]
end

-- One recipe's figures; nil when its reagents are not known. A reagent nobody has a price for
-- leaves only `noprice` and the chance of a skill point.
local function figure(state, P, st, known, rid)
    local r = state.recipes[rid]
    if r.other or not next(r.r) then return nil end
    local f = ns.CraftRow(state, P, st, known, rid)
    local chance = r.learned and r.skill and ns.Chance(r, state.skill) or nil
    if not f then return { noprice = true, chance = chance, can = 0 } end
    f.chance = chance
    return f
end

-- The item's tooltip tells the sum also where another addon's figures keep both parts away; a
-- player who switched both off wants none of it.
local function wanted()
    local prefs = ns.db and ns.db.prefs
    if not ns.HasPrices or not ns.HasPrices() then return false end
    return type(prefs) ~= "table" or prefs.winList ~= "off" or prefs.winBlock ~= "off"
end

-- Reads the profession the game's window shows and works its figures out, as a job. The last
-- figures stay on the screen meanwhile.
function ns.WindowCalc()
    local S = ns.Skin
    local name = not ns.paused and ns.WindowVisible and ns.WindowVisible() and wanted()
        and ns.WindowProfession() or nil
    if not name then
        S.JobCancel(JOB)
        figures, figuresOf, again = {}, nil, nil
        ns.WindowDraw()
        return
    end
    if figuresOf and figuresOf ~= name then figures, figuresOf = {}, nil end
    -- a change while it runs: once more when it is done, so a burst never keeps it from ending
    if S.JobRunning(JOB) then again = true; return end
    S.Job(JOB, function()
        local state = ns.WindowState(name, S.JobTick)
        local P = ns.Prefs(ns.db.prefs)
        local known, st = ns.LearnedSet(state), ns.Real(ns.Stock, state, P)
        local out = {}
        for rid in pairs(state.recipes) do
            out[rid] = ns.Real(figure, state, P, st, known, rid)
            S.JobTick()
        end
        return out
    end, function(out)
        figures, figuresOf = out, name
        ns.WindowDraw()
        if again then again = nil; ns.WindowDirty() end
    end, function()
        if again then again = nil; ns.WindowDirty() end
    end)
end

-- The game's window closed: nothing of it is kept for the next one.
function ns.WindowForget()
    ns.Skin.JobCancel(JOB)
    figures, figuresOf, again = {}, nil, nil
    ns.WindowDraw()
    ns.WindowDirty() -- a switch between two professions may say "closed" after "open"
end

-- Something the figures depend on changed: bags, prices, a scan, a setting. Costs nothing while
-- the game's window is closed.
function ns.WindowDirty()
    if waiting or not ns.WindowVisible or not ns.WindowVisible() then return end
    waiting = true
    local batch = ns.run and ns.run.state == "run" -- the batch of Bar.lua
    C_Timer.After(batch and ns.WIN_BATCH or ns.WIN_WAIT, function()
        waiting = nil
        ns.WindowCalc()
    end)
end

-- ---------- the words ----------

-- The profit of a recipe for its row in the list, with whether it is a gain; nil shows nothing.
function ns.WindowRowText(rid, short)
    local f = ns.WindowFigure(rid)
    if not f or not f.sold then return nil end
    if short then return (f.profit < 0 and "-" or "+") .. ns.Short(f.profit), f.profit >= 0 end
    return ns.Brief(f.profit, true), f.profit >= 0
end

-- The profit in percent of the cost; nil when the reagents cost nothing.
function ns.Roi(f)
    if not f.sold or f.cost < 1 then return nil end
    return math.floor(f.profit / f.cost * 100 + 0.5)
end

-- What an auction price older than a few days says of itself: the profit may be another one by now.
local function withAge(f, text, key)
    return f.how == "ah" and f.stale and L[key]:format(text, math.floor(f.age)) or text
end
local function withCount(f, text) return f.count > 1 and text .. " x" .. f.count or text end

-- How a craft's profit is worked out, line by line as { label, amount, tone }, the same in every
-- tooltip: the price, the auction's cut, the reagents, the profit, and apart from the sum the
-- profit when only a share of the crafts sells. Empty for a craft nobody buys.
function ns.CalcLines(f)
    if not f or not f.sold then return {} end
    local function round(v) return math.floor(v + 0.5) end
    local function tone(v) return v >= 0 and "good" or "bad" end
    local price, cost, profit = round(f.price), round(f.cost), round(f.profit)
    local lines = { { withAge(f, withCount(f, ns.Text("CALC_" .. f.how)), "WIN_OLD"), ns.Money(price) } }
    -- what is left between the rounded amounts, so the lines add up
    if f.cut then lines[2] = { L.CALC_CUT:format(round(f.cut * 100)), ns.Money(profit + cost - price) } end
    lines[#lines + 1] = { L.CALC_COST, ns.Money(-cost) }
    lines[#lines + 1] = { L.WIN_PROFIT, ns.Money(profit, true), tone(profit) }
    if f.risk then lines[#lines + 1] = { L.CALC_RISK:format(f.share), ns.Money(f.risk, true), tone(round(f.risk)) } end
    return lines
end

-- The block of the chosen recipe: two columns of { label, value, tone } (tone "good", "bad" or
-- nil), the money on the left, the rest on the right; nil when nothing is known about it.
function ns.WindowFacts(rid)
    local f = ns.WindowFigure(rid)
    if not f then return nil end
    local left, right = {}, {}
    left[1] = { L.WIN_COST, f.noprice and L.WIN_NOT_SOLD or ns.Skin.MoneyText(math.floor(f.cost + 0.5)) }
    if f.sold then
        local tone = f.profit >= 0 and "good" or "bad"
        left[2] = { L.WIN_PROFIT, ns.Money(f.profit, true), tone }
        local roi = ns.Roi(f)
        if roi then left[3] = { L.WIN_ROI, (roi > 0 and "+" or "") .. roi .. "%", tone } end
        -- the block has room for the count or the age; the tooltip says both
        local where = ns.Text("HOW_" .. f.how)
        right[#right + 1] = { f.how == "ah" and f.stale and withAge(f, where, "WIN_AGE") or withCount(f, where), ns.Money(f.price) }
    elseif not f.noprice then
        right[#right + 1] = { L.WIN_SELL, L.WIN_NOT_SOLD }
    end
    if f.chance then right[#right + 1] = { L.WIN_SKILL, math.floor(f.chance * 100 + 0.5) .. "%" } end
    if f.can > 0 then right[#right + 1] = { L.WIN_CAN, tostring(f.can) } end
    return left, right
end
