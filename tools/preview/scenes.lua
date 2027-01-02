-- Sample data for each window in tools/preview. scenes[test folder][scene] =
-- { spec = Fake() spec, before = fn(W, R), open = fn(ns, W, R), crop = global frame name }.
local S = {}

local function mod(name, key, enabled)
    return { name = "Gulli-" .. name, enabled = enabled ~= false, loaded = enabled ~= false,
             meta = { ["X-Gulli-Module"] = key or name, Version = "1.0.0" } }
end
local HUB_MODS = { "QuestCleaner", "PartyQuests", "AutoQuest", "GroupBuffs", "InstanceLimit", "Attune", "DungeonPrep",
    "BagSpace", "Restock", "Merchant", "Mail", "CraftProfit", "Bulletin", "Chores", "XP", "FarmTrack", "BuffAdvisor",
    "CraftsmansWrit", "Crates", "Fishing", "Gathering", "Legacy", "MyBisList", "QuickChat", "Reminders", "SimpleMacros",
    "Social", "Tooltip", "Treasury", "VendorFlip", "WorthIt" }
-- the version in the folder's TOC, so a picture never shows an old one
local function version(folder)
    local f = io.open(folder .. "/" .. folder .. ".toc")
    local v = f and f:read("*a"):match("## Version: ([%d%.]+)")
    if f then f:close() end
    return v or "1.0.0"
end
local function hubAddons()
    local out = { { name = "Gulli-Toolkit", enabled = true, loaded = true, meta = { Version = version("Gulli-Toolkit") } } }
    for _, k in ipairs(HUB_MODS) do out[#out + 1] = mod(k) end
    out[#out + 1] = mod("MobFinder", nil, false)
    out[#out + 1] = { name = "Gulli-Loot", enabled = false, loaded = true, meta = { ["X-Gulli-Module"] = "Loot", Version = "1.0.0" } }
    return out
end
S.toolkit = { default = {
    spec = { addons = hubAddons() },
    open = function(ns)
        UpdateAddOnMemoryUsage = function() end
        GetAddOnMemoryUsage = function(name)
            return ({ ["Gulli-CraftProfit"] = 14540, ["Gulli-DungeonPrep"] = 11570, ["Gulli-QuestCleaner"] = 6350,
                      ["Gulli-XP"] = 360 })[name] or 900
        end
        GulliToolkit.Register({ key = "Loot", open = function() end, slash = "/glt",
            icon = "Interface\\AddOns\\Gulli-Loot\\icon", summary = function() return "12 item rules" end })
        GulliToolkitDB.paused = { Restock = true }
        for _, k in ipairs(HUB_MODS) do
            GulliToolkit.Register({ key = k, open = function() end, slash = "/g" .. k:sub(1, 2):lower(),
                pause = function() end,
                icon = "Interface\\AddOns\\Gulli-" .. k .. "\\icon",
                options = k == "QuestCleaner" and {
                    { label = "Keep class quests", get = function() return true end, set = function() end,
                      icon = "Interface\\Icons\\INV_Misc_Book_09" },
                    { label = "Keep dungeon and raid quests", get = function() return false end, set = function() end,
                      icon = "Interface\\Icons\\INV_Misc_Key_14" },
                } or nil })
        end
        local ru = os.getenv("LOCALE") == "ruRU"
        local sums = ru and {
            GroupBuffs = { "1 бафф не наложен", { tone = "bad" } },
            DungeonPrep = { "Мародон: 0 в журнале, 8 можно взять", { value = 8, tone = "warn" } },
            InstanceLimit = { "5 из 5 входов осталось", { pips = { 5, 5 }, tone = "good" } },
            Bulletin = { "3 группы ищут игроков, 45 объявлений торговли" },
            Merchant = { "3 предмета хлама на 1з 10с" },
            AutoQuest = { "12 сдано, 8 взято" },
            BagSpace = { "26 свободных ячеек", { ready = "BAGS" } },
            Chores = { "У персонажей ничего не ждёт", { quiet = true } },
            XP = { "Уровень 48 через 1 ч 30 мин (19k опыта/ч)" },
        } or {
            GroupBuffs = { "1 buffs missing", { tone = "bad" } },
            DungeonPrep = { "Maraudon: 0 in log, 8 to pick up", { value = 8, tone = "warn" } },
            InstanceLimit = { "5 of 5 entries left", { pips = { 5, 5 }, tone = "good" } },
            Bulletin = { "3 groups looking for players, 45 trade posts" },
            Merchant = { "3 junk items worth 1g 10s" },
            AutoQuest = { "12 handed in, 8 taken" },
            BagSpace = { "26 free bag slots", { ready = "BAGS" } },
            Chores = { "Nothing waits on your characters", { quiet = true } },
            XP = { "Level 48 in 1 h 30 min (19k XP/h)" },
        }
        for k, v in pairs(sums) do GulliToolkit.modules[k].summary = function() return v[1], nil, v[2] end end
        GulliToolkit.modules.XP.session = function()
            return { value = "19k", unit = ru and "опыта / ч" or "XP / h",
                     line = ru and "Уровень 48 через 1 ч 30 мин" or "Level 48 in 1 h 30 min",
                     span = ru and "2 ч 40 мин" or "2 h 40 min", at = 1000,
                     bars = { 1100, 1500, 1900, 1700, 2400, 2700, 2200, 3000, 2600, 3100, 2900, 2800 },
                     progress = { value = 0.77, extra = 0.12, left = 47, right = "77%" },
                     tile = { value = "+50k", label = ru and "Опыт" or "XP" },
                     tip = { head = ru and "Опыт" or "Experience", value = "50.6k",
                             rows = { { ru and "Убийства" or "Kills", "61%" }, { ru and "Квесты" or "Quests", "39%" } } } }
        end
        GulliToolkit.modules.InstanceLimit.session = function()
            return { value = "2", unit = ru and "подземелья" or "dungeons", at = 400, bars = { 41, 36 },
                     line = ru and "В среднем 38 мин" or "38 min on average",
                     tile = { value = "2", label = ru and "Подземелья" or "Dungeons", icon = "Interface\\Icons\\INV_Misc_Key_03" },
                     tip = { head = ru and "Подземелья" or "Dungeons", value = "2", icon = "Interface\\Icons\\INV_Misc_Key_03",
                             rows = { { ru and "Мародон" or "Maraudon", "41:10" }, { ru and "Мародон" or "Maraudon", "36:02" } } } }
        end
        -- What the core counted itself: two hours and forty minutes of everything.
        ns.SesStart(1000 - 9600)
        local ses = ns.ses
        ses.active, ses.lastActive = 9600, 1000
        ses.honor, ses.hk, ses.honorAt, ses.honorB = 1240, 18, 700, { [28] = 300, [29] = 520, [30] = 420 }
        ses.gold = { loot = 81000, quest = 30000, vendor = 21500, repair = 8500 }
        ses.goldAt, ses.goldB = 990, { [25] = 9000, [27] = 14000, [29] = 11000, [30] = 16000, [31] = 21000, [32] = 18000, [33] = 24000 }
        ses.kills, ses.quests, ses.deaths = 214, 6, 1
        ses.best = { name = ru and "Посох Природной Ярости" or "Staff of Nature's Fury", q = 3 }
        -- Sample checks for the Ready card, as a mage of 47 on the road has them.
        local L, I = ns.L, "Interface\\Icons\\"
        local function check(key, ok, value, text, frac, mark, label)
            return { key = key, ok = ok, value = value, text = text, icon = ns.READY_ICON[key], frac = frac, mark = mark,
                     label = label or L["RD_L_" .. key] }
        end
        ns.Readiness = function()
            local bf, bm = ns.ReadyBar(26, 6)
            local ff, fm = ns.ReadyBar(50, 20)
            local df, dm = ns.ReadyBar(71, 20)
            return {
                check("REPAIR", false, "42%", L.RD_REPAIR:format(42), 0.42, 0.5),
                check("BAGS", true, "26", L.RD_BAGS:format(26), bf, bm),
                check("FOOD", true, "50", L.RD_FOOD:format(50), ff, fm),
                check("DRINK", true, "71", L.RD_DRINK:format(71), df, dm),
                check("HEARTH", false, L.RD_MIN:format(29), L.RD_HEARTH_CD:format(29), 0.52),
                check("RESTOCK", false, "0/20", L.RD_RESTOCK:format("Morning Glory Dew 0/20"), 0, nil,
                    ru and "Утренняя роса" or "Morning Glory Dew"),
            }
        end
        local feed = ru and {
            { "Mail", "Забрано 6 писем, 12з 40с", 18000 }, { "Bulletin", "Ищут в Мародон, нужен лекарь", 14400 },
            { "Merchant", "Продано 14 предметов хлама за 3з 20с", 11000 }, { "XP", "Уровень 47 за 2 ч 05 мин", 10800 },
            { "InstanceLimit", "Вход снова свободен", 7300 }, { "AutoQuest", "Взято 1, сдано 0", 4000 },
            { "AutoQuest", "Взято 0, сдано 1", 3900 }, { "AutoQuest", "Сдано 2, взято 2", 3700 },
        } or {
            { "Mail", "Took 6 letters, 12g 40s", 18000 }, { "Bulletin", "LFM Maraudon, need healer", 14400 },
            { "Merchant", "Sold 14 junk items for 3g 20s", 11000 }, { "XP", "Level 47 in 2 h 05 min", 10800 },
            { "InstanceLimit", "An entry is free again", 7300 }, { "AutoQuest", "Taken 1, handed in 0", 4000 },
            { "AutoQuest", "Taken 0, handed in 1", 3900 }, { "AutoQuest", "Handed in 2, taken 2", 3700 },
        }
        for _, e in ipairs(feed) do
            GulliToolkit.Notify(e[1], e[2])
            GulliToolkitDB.feed[1].t = 1000 - e[3]
        end
        SlashCmdList.GULLITOOLKIT("")
    end,
} }

-- The Setup page: the presets, the tools and the hub's own switches.
S.toolkit.setuppage = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.default.open(ns, W, R)
        ns.SetPinned("DungeonPrep", true)
        ns.SetPinned("QuestCleaner", true)
        ns.OpenSetupPage()
    end,
}

-- The Ready page: the limits and the switches (Reagent Economy among them).
S.toolkit.ready = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.default.open(ns, W, R)
        ns.ShowPanel("ready")
    end,
}

-- The Tweaks page: own tweaks, rows that
-- modules lend, a paused module's row, and the settings of two tweaks open.
S.toolkit.tweaks = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.default.open(ns, W, R)
        local db = { gossip = true, quests = true, repair = true, sell = false }
        local function row(key, group, label, desc, icon)
            return { key = key, group = group, label = label, desc = desc, icon = "Interface\\Icons\\" .. icon,
                     get = function() return db[key] end, set = function(on) db[key] = on end }
        end
        GulliToolkit.modules.AutoQuest.tweaks = { row("gossip", "quests", "Pick the only chat line", "Chooses the line when an NPC offers just one", "INV_Letter_02") }
        GulliToolkit.modules.Merchant.tweaks = { row("repair", "loot", "Repair at a vendor", "Repairs your gear when you open a vendor who can", "Trade_BlackSmithing"),
            row("sell", "loot", "Sell junk", "Sells grey items when you open a vendor", "INV_Misc_Coin_02") }
        GulliToolkit.modules.Restock.tweaks = { row("quests", "loot", "Buy reagents", "Restock is paused in this sample", "INV_Misc_Bag_08") }
        -- a module's row with settings of its own under it
        local feed = row("feed", "loot", "Loot feed", "A small panel of what you just looted", "INV_Misc_Bag_10")
        db.feed, db.feedRows = true, 5
        local function part(kind, key, label, more)
            local p = { kind = kind, key = key, label = label,
                        get = function() return db[key] end, set = function(v) db[key] = v end }
            for k, v in pairs(more or {}) do p[k] = v end
            return p
        end
        feed.panel = { part("switch", "feedCompact", "Compact lines"), part("switch", "feedBare", "No background"),
            part("step", "feedRows", "Lines at most", { min = 1, max = 8 }),
            part("step", "feedWidth", "Panel width", { min = 160, max = 400, step = 10 }) }
        GulliToolkit.modules.Merchant.tweaks[#GulliToolkit.modules.Merchant.tweaks + 1] = feed
        ns.SetTweak("levelShot", true)
        ns.SetTweak("skipGossip", true)
        ns.OpenTweaks()
        ns.TweaksView().open["Merchant:feed"] = true
        ns.TweaksView().open.skipGossip = true
        ns.TweaksView().open.hideTracker = true
        ns.TweaksView().open.levelShot = true
        ns.Refresh()
    end,
}

-- The Quests group with the settings of every tweak there open.
S.toolkit.tweaksquests = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.tweaks.open(ns, W, R)
        ns.TweaksView().filter = "quests"
        ns.TweaksPage().track:Select(4, true)
        for _, k in ipairs({ "skipGossip", "hideTracker", "plateMarks", "questSounds", "spellRanks" }) do
            ns.TweaksView().open[k] = true
        end
        ns.Refresh()
    end,
}

-- The Combat group with the combat log's settings open and Advanced Combat Logging off.
S.toolkit.tweakscombat = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.tweaks.open(ns, W, R)
        ns.CombatLog.AdvancedOff = function() return true end
        ns.TweaksView().filter = "combat"
        ns.TweaksPage().track:Select(5, true)
        ns.TweaksView().open.combatLog = true
        ns.Refresh()
    end,
}

-- The Tweaks page on its Loot & bags group: rows that modules lend, one of a paused module.
S.toolkit.tweaksloot = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.tweaks.open(ns, W, R)
        ns.TweaksView().filter = "loot"
        ns.TweaksPage().track:Select(6, true)
        ns.Refresh()
    end,
}

-- The hub's search finds tweaks too.
S.toolkit.tweakssearch = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.tweaks.open(ns, W, R)
        ns.Enter(nil)
        ns.HubSearch("vendor")
    end,
}

-- The session card in other sessions: nothing yet, honor and dungeons at the top level, only
-- dungeons, only gold with a Farm Tracker goal.
local function sessionScene(change)
    return { spec = S.toolkit.default.spec,
        open = function(ns, W, R)
            S.toolkit.default.open(ns, W, R)
            GulliToolkit.modules.XP.session = nil
            change(ns, os.getenv("LOCALE") == "ruRU")
            ns.Refresh()
        end }
end
S.toolkit.nosession = sessionScene(function(ns)
    GulliToolkit.modules.InstanceLimit.session = nil
    ns.SesStart(1000 - 120)
end)
S.toolkit.seshonor = sessionScene(function(ns)
    local s = ns.ses
    s.honor, s.hk, s.honorAt, s.kills, s.quests, s.deaths = 6820, 74, 950, 0, 0, 7
    s.honorB = { [21] = 300, [22] = 500, [23] = 900, [24] = 1200, [25] = 1000, [28] = 150, [29] = 900, [30] = 1300, [31] = 1400, [32] = 1100 }
    s.best = { name = "Blade of Eternal Darkness", q = 4 }
end)
S.toolkit.sesdungeon = sessionScene(function(ns, ru)
    local s = ns.ses
    s.honor, s.kills, s.quests = 0, 0, 0
    GulliToolkit.modules.InstanceLimit.session = function()
        return { value = "3", unit = ru and "подземелья" or "dungeons", at = 1000, bars = { 41, 36, 38, 12 },
                 line = ru and "В среднем 38 мин, сейчас Мародон 12 мин" or "38 min on average, now Maraudon 12 min",
                 tip = { head = ru and "Подземелья" or "Dungeons", value = "3", rows = {} } }
    end
end)
S.toolkit.sesgold = sessionScene(function(ns, ru)
    local s = ns.ses
    s.honor, s.quests, s.deaths, s.kills, s.best = 0, 0, 0, 0, nil
    s.gold = { loot = 352000, quest = 0, vendor = 41000, repair = 10500 }
    GulliToolkit.modules.InstanceLimit.session = nil
    GulliToolkit.modules.FarmTrack.session = function()
        return { tile = { value = "86", label = ru and "Руническая ткань" or "Runecloth", icon = "Interface\\Icons\\INV_Fabric_PurpleFire_01" } }
    end
end)

-- The Unlock mode: the panel of every frame on the screen, with the grid behind it.
S.toolkit.minimaplist = { spec = S.toolkit.default.spec, crop = "GulliToolkitMinimapListPanel", margin = 12,
    open = function(ns, W, R)
        -- Other addons' buttons at the minimap, as LibDBIcon and older addons make them.
        local list = { { "LibDBIcon10_Details", "Spell_Nature_Lightning" }, { "LibDBIcon10_BugSack", "INV_Misc_Bag_10_Green" },
            { "AtlasLootMinimapButton", "INV_Box_01" }, { "LibDBIcon10_Leatrix_Plus", "INV_Misc_Gear_01" },
            { "WeakAurasMinimapButton", "Spell_Holy_PowerInfusion" }, { "LibDBIcon10_Auctionator", "INV_Misc_Coin_01" } }
        -- The fake frames lack the two calls the scan reads; the game has them.
        local kids = {}
        for _, b in ipairs(list) do
            local f = CreateFrame("Button", b[1], Minimap)
            f:SetSize(31, 31)
            f.IsObjectType = function(_, t) return t == "Button" end
            f.icon = f:CreateTexture(nil, "ARTWORK")
            f.icon:SetTexture("Interface\\Icons\\" .. b[2])
            f:Show()
            kids[#kids + 1] = f
        end
        Minimap.GetChildren = function() return unpack(kids) end
        ns.SetTweak("minimapList", true)
        ns.MinimapListToggle(true)
    end }

S.toolkit.unlock = { spec = S.toolkit.default.spec, crop = "GulliToolkitUnlock",
    open = function(ns, W, R)
        S.toolkit.default.open(ns, W, R)
        local shown = { XP = true, Bulletin = false, Attune = true }
        for k, label in pairs({ XP = "XP bar", Bulletin = "Group feed" }) do
            GulliToolkit.modules[k].frames = { { key = k, label = label,
                get = function() return shown[k] end, set = function(v) shown[k] = v end } }
        end
        GulliToolkit.modules.MobFinder = nil
        GulliToolkit.modules.Attune.frames = { { key = "card", label = "Rare card" } }
        ns.SetMoving(true)
    end,
}

-- A narrow module open inside the hub, with the card beside it.
S.toolkit.inside = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        S.toolkit.default.open(ns, W, R)
        local Sk = ns.Skin
        local win = Sk.Window("GulliPreviewMerchant", "Gulli Merchant", Sk.NARROW_W, 400, { sub = "/gmc",
            icon = "Interface\\AddOns\\Gulli-Merchant\\icon" })
        local c = Sk.SettingsCard(win.body, "Settings", {
            { "Sell gray items", nil, function() return true end, function() end, icon = "Interface\\Icons\\INV_Misc_Coin_02" },
            { "Repair", nil, function() return true end, function() end, icon = "Interface\\Icons\\Trade_BlackSmithing" } })
        c:SetPoint("TOPLEFT"); c:SetPoint("TOPRIGHT")
        GulliToolkit.modules.Merchant.window = function() return win end
        GulliToolkit.modules.Merchant.reset = function() end
        ns.Enter("Merchant")
    end,
}

-- The home page with errors saved, and the errors page.
local function sampleErrors(ns)
    ns.RecordError("Interface/AddOns/Gulli-Crates/Core.lua:412: attempt to compare nil with number",
        "[string \"@Interface/AddOns/Gulli-Crates/Core.lua\"]:412: in function 'Plan'\n[string \"@Interface/AddOns/Gulli-Crates/UI.lua\"]:88: in function <...>")
    ns.RecordError("ADDON_ACTION_BLOCKED: C_AuctionHouse.ConfirmCommoditiesPurchase()", nil, "blocked", "Gulli-Crates")
    ns.RecordError("Interface/AddOns/Gulli-XP/Core.lua:120: bad argument #1 to 'format'", nil)
end
S.toolkit.errors = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        sampleErrors(ns)
        S.toolkit.default.open(ns, W, R)
    end,
}
S.toolkit.errorspage = { spec = S.toolkit.default.spec,
    open = function(ns, W, R)
        sampleErrors(ns)
        S.toolkit.default.open(ns, W, R)
        ns.OpenErrors()
    end,
}

-- The minimap button on a stand-in minimap, after a drag to the lower left.
S.toolkit.minimap = {
    spec = { addons = { { name = "Gulli-Toolkit", enabled = true, loaded = true, meta = { Version = "1.5.0" } } } },
    crop = "GulliToolkitMinimapStage",
    before = function()
        local stage = CreateFrame("Frame", "GulliToolkitMinimapStage", UIParent)
        stage:SetSize(220, 220)
        stage:SetPoint("CENTER")
        local bg = stage:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.067, 0.071, 0.082, 1)
        Minimap = CreateFrame("Frame", "Minimap", stage)
        Minimap:SetSize(140, 140)
        Minimap:SetPoint("CENTER")
        local map = Minimap:CreateTexture(nil, "BACKGROUND")
        map:SetAllPoints()
        map:SetColorTexture(0.32, 0.38, 0.26, 1)
        map:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end,
    open = function() end,
}

-- Real names in place of the fake client's "Item<id>".
local MERCHANT_ITEMS = { [10] = "Broken Boar Tusk", [11] = "Frayed Cloth Robe", [13] = "Cracked Pottery" }
local MERCHANT_ICONS = { [10] = "INV_Misc_Bone_01", [11] = "INV_Chest_Cloth_21", [13] = "INV_Misc_Bowl_01" }
local function merchantNames()
    local info = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id) return MERCHANT_ITEMS[id] or info(id), select(2, info(id)) end
    local slot = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, i)
        local it = slot(bag, i)
        if it and MERCHANT_ICONS[it.itemID] then it.iconFileID = "Interface\\Icons\\" .. MERCHANT_ICONS[it.itemID] end
        return it
    end
end
S.merchant = { default = {
    before = merchantNames,
    spec = { slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 0 }, { 0, 4, 13, 1, 0 } },
             prices = { [10] = 125, [11] = 4210, [13] = 80 }, db = { sell = true, repair = true, guild = false,
             visits = {
                 { at = 1700000000 - 720, who = "Kaylee Fizzbang", sold = 9, value = 13420, repair = 4810 },
                 { at = 1700000000 - 7600, who = "Grubb", sold = 4, value = 2150, repair = 0 },
                 { at = 1700000000 - 26000, who = "Innkeeper Gryshka", sold = 0, value = 0, repair = 1290 },
                 { at = 1700000000 - 180000, who = "Zarena Cromwind", sold = 14, value = 32030, repair = 7610 } },
             total = { visits = 41, sold = 310, value = 1286400, repair = 241000 } } },
    open = function(ns, W)
        W.now = 1700000000
        local dur = { [1] = { 54, 60 }, [5] = { 31, 100 }, [7] = { 70, 75 }, [16] = { 80, 105 } }
        GetInventoryItemDurability = function(slot) local d = dur[slot]; if d then return d[1], d[2] end end
        ns.session.sold, ns.session.value, ns.session.repair = 9, 13420, 4810
        ns.atVendor = true; ns.Toggle()
    end,
}, always = {
    -- the "always sell" tab: the list with the place to drop an item
    spec = { slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 0 }, { 0, 4, 13, 1, 0 } },
             prices = { [10] = 125, [11] = 4210, [13] = 80 }, db = { sell = true, repair = false, guild = true } },
    open = function(ns)
        ns.J.SetAlways(10, true); ns.J.SetAlways(11, true)
        ns.tab = 2; ns.Toggle()
    end,
}, suggest = {
    spec = { slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 0 }, { 0, 4, 13, 1, 0 } },
             prices = { [10] = 125, [11] = 4210, [13] = 80 }, db = { sell = true, repair = true, guild = true, safe = true } },
    open = function(ns)
        ns.db.manual[11] = 2; ns.db.manual[13] = 3
        ns.atVendor = true; ns.tab = 3; ns.Toggle()
    end,
}, rich = {
    -- a long money value in the junk tile
    spec = { slots = { { 0, 1, 10, 3, 0 }, { 0, 2, 11, 1, 0 }, { 0, 4, 13, 1, 0 } },
             prices = { [10] = 4892, [11] = 8189, [13] = 112 }, db = { sell = true, repair = true, guild = false } },
    open = function(ns) ns.atVendor = true; ns.Toggle() end,
} }

local BAG_ITEMS = {
    [1] = { name = "Broken Fang", quality = 0, price = 5, maxStack = 20 },
    [2] = { name = "Torn Hide", quality = 0, price = 50 },
    [3] = { name = "Worn Shortsword", quality = 1, price = 30, classID = 2 },
    [4] = { name = "Linen Cloth", quality = 1, price = 10, maxStack = 20, classID = 7 },
    [5] = { name = "Tough Jerky", quality = 1, price = 1, maxStack = 20, classID = 0 },
    [9] = { name = "Cracked Pottery", quality = 0, price = 12 },
    [10] = { name = "Patched Leather Boots", quality = 1, price = 45, classID = 4 },
    [11] = { name = "Chipped Claw", quality = 0, price = 8, maxStack = 20 },
    [6948] = { name = "Hearthstone", quality = 1, price = 0, classID = 15 },
    [12] = { name = "Sentinel Boots of the Whale", quality = 2, price = 1450, classID = 4 },
    [13] = { name = "Ravager's Cord", quality = 2, price = 620, classID = 4 },
}
S.bagspace = { default = {
    spec = { items = BAG_ITEMS, bags = {
        [0] = { size = 16, slots = {
            [1] = { id = 1, count = 3 }, [2] = { id = 2, count = 1 }, [3] = { id = 3, count = 1 },
            [4] = { id = 4, count = 15 }, [5] = { id = 4, count = 8 }, [6] = { id = 9, count = 1 },
            [7] = { id = 10, count = 1 }, [8] = { id = 6948, count = 1 }, [9] = { id = 11, count = 4 },
            [10] = { id = 5, count = 6 }, [11] = { id = 11, count = 2 }, [12] = { id = 3, count = 1 },
            [13] = { id = 4, count = 3 }, [14] = { id = 1, count = 1 } } },
    }, db = { want = 6 } },
},
-- an enchanter: the Disenchant next strip over the settings
next = {
    spec = { items = BAG_ITEMS, known = { [13262] = true }, bags = {
        [0] = { size = 16, slots = {
            [1] = { id = 1, count = 3 }, [2] = { id = 2, count = 1 }, [3] = { id = 12, count = 1 },
            [4] = { id = 4, count = 15 }, [5] = { id = 13, count = 1 }, [6] = { id = 9, count = 1 },
            [8] = { id = 6948, count = 1 } } },
    }, db = { want = 6, deLog = { { at = 1, id = 12, mats = { { 11083, 2 } } } } } },
    open = function(ns)
        ns.Skin.AuctionPrice = function(id) return ({ [11083] = 400, [11082] = 3000, [11084] = 10000 })[id] end
        ns.Toggle()
    end,
} }

local atSpec = { name = "Gulliby", faction = "Horde", party = { "Thorn", "Mirela" }, guild = true,
    done = { [4903] = true, [4941] = true, [4974] = true, [6566] = true, [6567] = true, [6568] = true, [6569] = true,
             [6570] = true, [6583] = true, [4742] = true, [3801] = true, [3802] = true },
    db = { chars = {
        ["Thorn-Realm"] = { name = "Thorn", class = "WARRIOR", level = 60, faction = "Horde", done = { [4742] = true, [4743] = true }, active = {} },
        ["Bank-Realm"] = { name = "Bankalt", class = "MAGE", level = 12, faction = "Horde", done = {}, active = {} },
    } } }
local function atOthers(ns)
    ns.Scan()
    ns.Receive("GulliAT", "S\tONY=14/14,UBRS=R,BRD=R,SCHOLO=3/8,MARA=0/2", "PARTY", "Thorn")
    ns.Receive("GulliAT", "S\tONY=R,UBRS=R,BRD=R,SCHOLO=R,MARA=R", "GUILD", "Oldguard")
end
S.attune = {
    default = { spec = atSpec, open = function(ns) atOthers(ns); ns.Toggle() end },
    all = { spec = atSpec, open = function(ns) atOthers(ns); ns.Toggle(); ns.ShowTab(2) end },
    group = { spec = atSpec, open = function(ns) atOthers(ns); ns.Toggle(); ns.ShowTab(3) end },
    settings = { spec = atSpec, open = function(ns) atOthers(ns); ns.Toggle(); ns.ShowTab(4) end },
}

local function xpQuests()
    local quests = { { questID = 1, xp = 2450 }, { questID = 2, xp = 1800 } }
    C_QuestLog = { GetNumQuestLogEntries = function() return #quests end, GetInfo = function(i) return quests[i] end,
                   IsComplete = function() return true end }
    GetQuestLogRewardXP = function(id) return quests[id].xp end
end
local function xpPlay(W)
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    for i = 1, 30 do W.now = i * 120; W.Fire("CHAT_MSG_COMBAT_XP_GAIN", "Wolf dies, you gain 215 experience."); W.Gain(215) end
    W.now = 3700; W.Fire("QUEST_TURNED_IN", 1, 1450, 0); W.Gain(1450)
end
S.xp = { default = {
    spec = { level = 41, xp = 12000, xpMax = 31000, rested = 4200, now = 0,
             cdb = { levels = { { level = 40, time = 4380, kills = 212, killXP = 38100, questXP = 21400 },
                                { level = 39, time = 3900, kills = 190, killXP = 33000, questXP = 22800 },
                                { level = 38, time = 5100, kills = 260, killXP = 37200, questXP = 15900, partial = true } } } },
    before = xpQuests,
    open = function(ns, W) xpPlay(W); ns.Toggle() end,
}, levels = {
    before = xpQuests,
    open = function(ns, W) S.xp.default.open(ns, W); ns.Tabs():Select(2) end,
}, settings = {
    before = xpQuests,
    open = function(ns, W) S.xp.default.open(ns, W); ns.Tabs():Select(3) end,
}, bar = {
    spec = { level = 41, xp = 12000, xpMax = 31000, rested = 6200, now = 0, db = { alpha = 60, scale = 140 } },
    before = xpQuests,
    open = function(ns, W) xpPlay(W); ns.Refresh() end,
    crop = "GulliXPBar",
} }
S.xp.bar = { before = xpQuests, crop = "GulliXPBar",
    open = function(ns, W) xpPlay(W); ns.SetPref("bar", true); ns.SetPref("wide", false); ns.Refresh() end }
S.xp.bar.spec = S.xp.default.spec
S.xp.levels.spec = S.xp.default.spec
S.xp.settings.spec = S.xp.default.spec

S.loot = { default = {
    spec = { db = { quality = { [0] = "pass", [1] = "greed", [2] = "safe" }, types = { [9] = "safe" },
                    items = { [2589] = "need", [2592] = "greed", [10940] = "pass", [12364] = "ask" }, feed = true,
                    log = { { id = 2589, link = "|cffffffff[Linen Cloth]|r", rule = "greed", reason = "type", winner = "Player" },
                            { id = 9999, link = "|cff1eff00[Sage's Ring]|r", rule = "greed", reason = "nofit", winner = "Brakka" },
                            { id = 9998, link = "|cff0070dd[Sandstorm Blade]|r", reason = "bop" },
                            { id = 9997, link = "|cff9d9d9d[Broken Fang]|r", rule = "pass", reason = "quality" } } } },
    before = function()
        C_Item = C_Item or {}
        C_Item.GetItemNameByID = function(id)
            return ({ [2589] = "Linen Cloth", [2592] = "Wool Cloth", [10940] = "Strange Dust", [12364] = "Huge Emerald" })[id]
        end
    end,
},
-- The loot feed with every kind of line: gold, better gear, cloth, a quest item, a quest item
-- to sell, junk. `feedcompact` is the same loot in the one-line look.
feed = { spec = { db = { feed = true }, worn = { [5] = 30 }, bags = { [14047] = 43, [8146] = 7, [50001] = 7 },
        items = { [10058] = { 4, "INVTYPE_CHEST", 44, 2, 2, 9200 }, [14047] = { 7, nil, 50, 1, 0, 400 },
                  [8146] = { 7, nil, 45, 1, 0, 505 }, [50001] = { 12, nil, 1, 1, 4, 0 },
                  [50002] = { 12, nil, 1, 1, 4, 250 }, [50003] = { 15, nil, 1, 0, 0, 375 } },
        quests = { { 77, "Hope for Hatchlings", { { "7/12 Hyjal Owl Egg", 7, 12 } } } } },
    crop = "GulliLootFeed",
    before = function()
        local names = { [10058] = "Nightscape Tunic", [14047] = "Runecloth", [8146] = "Wicked Claw", [50001] = "Hyjal Owl Egg",
                        [50002] = "Torn Field Report", [50003] = "Broken Antler" }
        local icons = { [10058] = "INV_Chest_Leather_08", [14047] = "INV_Fabric_PurpleFire_01", [8146] = "INV_Misc_MonsterClaw_03",
                        [50001] = "INV_Egg_03", [50002] = "INV_Scroll_03", [50003] = "INV_Misc_Dust_02" }
        local old = C_Item.GetItemInfo
        C_Item.GetItemInfo = function(id)
            local r = { old(id) }
            r[1] = names[id] or r[1]
            return unpack(r, 1, 14)
        end
        C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (icons[id] or "INV_Misc_QuestionMark") end
    end,
    open = function(ns, W)
        ns.Skin.AuctionPrice = function(id) return ({ [10058] = 18500, [14047] = 480, [8146] = 620 })[id] end
        local q = { [10058] = "1eff00", [50003] = "9d9d9d" }
        local function loot(id, name, n)
            W.Fire("CHAT_MSG_LOOT", "You receive loot: |cff" .. (q[id] or "ffffff") .. "|Hitem:" .. id .. "|h[" .. name .. "]|h|r" .. (n and ("x" .. n) or "") .. ".")
        end
        loot(50003, "Broken Antler"); loot(50002, "Torn Field Report"); loot(50001, "Hyjal Owl Egg")
        loot(8146, "Wicked Claw"); loot(14047, "Runecloth", 3); loot(10058, "Nightscape Tunic")
        W.Fire("LOOT_READY"); W.money = W.money + 1682; W.Fire("PLAYER_MONEY")
    end },
pickup = { open = function(ns) ns.Toggle(); ns.ShowPage(2) end },
items = { open = function(ns) ns.Toggle(); ns.ShowPage(3) end },
history = { open = function(ns) ns.Toggle(); ns.ShowPage(4) end },
-- Who rolled what: the sample the Unlock mode shows under the roll frames.
rollers = { spec = { db = { rollers = true } }, crop = "GulliLootRollers",
    open = function(ns) ns.MoveRollers(true) end },
-- One window for all rolls: the sample the Unlock mode shows.
rollwindow = { spec = { db = { rollWindow = true } }, crop = "GulliLootRolls",
    open = function(ns) ns.MoveRollWindow(true) end },
-- The same as in a fight for loot, without the handle of the Unlock mode (the picture of the docs).
rollwindowdoc = { spec = { db = { rollWindow = true } }, crop = "GulliLootRolls",
    open = function(ns) ns.MoveRollWindow(true); ns.RollWindowFrame():SetMoving(false) end },
-- Real rolls: Need refused with its reason, Transmog in place of Greed.
rollwindowcant = { spec = { db = { rollWindow = true, on = false }, rolls = { { 7, 3, true, false, true, true }, { 8, 4, true } } },
    crop = "GulliLootRolls", open = function(ns, W) W.Fire("START_LOOT_ROLL", 1); W.Fire("START_LOOT_ROLL", 2) end },
}

for _, k in ipairs({ "pickup", "items", "history" }) do
    S.loot[k].spec, S.loot[k].before = S.loot.default.spec, S.loot.default.before
end

-- The same potion from three slots: a long name is cut, the count beside the price stays.
S.loot.feedstack = { spec = { db = { feed = true }, bags = { [13446] = 12 }, items = { [13446] = { 0, nil, 1, 1, 0, 250 } } }, crop = "GulliLootFeed",
    open = function(ns, W)
        for _, c in ipairs({ "x5", "", "" }) do
            local name = ns.lang == "ru" and "Крупный флакон с лечебным зельем" or "Major Healing Potion"
            W.Fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:13446|h[" .. name .. "]|h|r" .. c .. ".")
        end
    end }
S.loot.feedcompact = { spec = { db = { feed = true, feedCompact = true }, worn = S.loot.feed.spec.worn, bags = S.loot.feed.spec.bags,
    items = S.loot.feed.spec.items, quests = S.loot.feed.spec.quests }, crop = "GulliLootFeed",
    before = S.loot.feed.before, open = S.loot.feed.open }

-- Three lines at most and no background: the rest of the loot is only in the total.
S.loot.feedbare = { spec = { db = { feed = true, feedRows = 3, feedBare = true }, worn = S.loot.feed.spec.worn, bags = S.loot.feed.spec.bags,
    items = S.loot.feed.spec.items, quests = S.loot.feed.spec.quests }, crop = "GulliLootFeed",
    before = S.loot.feed.before, open = S.loot.feed.open }

-- One plain line, as most loot is: the panel is only as big as it.
S.loot.feedone = { spec = { db = { feed = true }, items = { [50004] = { 0, nil, 1, 1, 0, 200 } } }, crop = "GulliLootFeed",
    before = function() C_Item.GetItemIconByID = function() return "Interface\\Icons\\INV_Mushroom_03" end end,
    open = function(_, W) W.Fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:50004|h[Dried King Bolete]|h|r.") end }

-- PartyQuests: a level 47 character with quests in several zones, and a group of three: Ann runs
-- the module (progress and zones), Bob does not, Cid is offline.
local function pqSpec(party)
    return { level = 47,
        quests = {
            { title = "Tanaris", isHeader = true },
            { title = "Overseas Delivery", questID = 301, level = 38 },
            { title = "Screecher Spirits", questID = 302, level = 44 },
            { title = "Gadgetzan Water Survey", questID = 303, level = 46 },
            { title = "Dunemaul Dues", questID = 304, level = 47 },
            { title = "The Dunemaul Compound", questID = 305, level = 49, suggestedGroup = 3 },
            { title = "Thistleshrub Valley", questID = 306, level = 50 },
            { title = "Riverglades", isHeader = true },
            { title = "I Know a Guy", questID = 311, level = 40 },
            { title = "On the Other Side", questID = 312, level = 41 },
            { title = "The Hinterlands", isHeader = true },
            { title = "A Sticky Situation", questID = 321, level = 48 },
            { title = "Summoning Shadra", questID = 322, level = 55 },
            { title = "Sunken Temple", isHeader = true },
            { title = "Jammal'an the Prophet", questID = 331, level = 53 },
        },
        party = party or {},
        complete = { [304] = true, [305] = true },
        turned = { [402] = true },
        titles = { [401] = "Super Sticky", [402] = "The Thirsty Goblin", [403] = "Rescue OOX-09/HL!", [404] = "Into the Temple" },
        objectives = {
            [302] = { { text = "Screecher Spirits collected: 0/3", type = "monster", numFulfilled = 0, numRequired = 3 } },
            [303] = { { text = "Tapped Dowsing Widget: 0/1", type = "item", numFulfilled = 0, numRequired = 1 } },
            [304] = { { text = "Dunemaul Ogres slain: 1/1", type = "monster", numFulfilled = 1, numRequired = 1 } },
            [305] = { { text = "Dunemaul Brutes slain: 21/21", type = "monster", numFulfilled = 21, numRequired = 21 } },
            [306] = { { text = "Thistleshrub Dew Collector slain: 4/16", type = "monster", numFulfilled = 4, numRequired = 16 } },
            [321] = { { text = "Hinterlands Honey Ripple: 0/10", type = "item", numFulfilled = 0, numRequired = 10 } },
            [322] = { { text = "Shadra's Venom: 0/1", type = "item", numFulfilled = 0, numRequired = 1 } },
            [331] = { { text = "Head of Jammal'an: 0/1", type = "item", numFulfilled = 0, numRequired = 1 } },
        },
        zone = "Tanaris" }
end
local PQ_PARTY = {
    { name = "Ann", quests = { [302] = true, [303] = true, [304] = true, [305] = true, [321] = true, [331] = true } },
    { name = "Bob", quests = { [302] = true, [305] = true, [306] = true, [331] = true } },
    { name = "Cid", quests = {}, offline = true },
}
local function pqOpen(tab, zoneOnly)
    return function(ns)
        RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 },
                              PRIEST = { r = 1, g = 1, b = 1 } }
        local classes = { party1 = "MAGE", party2 = "HUNTER", party3 = "PRIEST" }
        UnitClass = function(u) return "", classes[u] or "MAGE" end
        for _, p in ipairs({ "B", "Q302,303,304*,305,321,331,401,402,403,404", "O302:2/3,303:0/1,304:1/1,305:9/21,321:6/10,331:0/1",
                             "C311,312", "ZTanaris|401:45,402:46", "ZThe Hinterlands|403:48", "ZSunken Temple|404:50", "E" }) do
            ns.Receive(p, "Ann")
        end
        ns.Set("zoneOnly", zoneOnly and true or false)
        ns.ShowTab(tab)
    end
end
S.partyquests = {
    default = { spec = pqSpec(PQ_PARTY), open = pqOpen(1) },
    zone = { spec = pqSpec(PQ_PARTY), open = pqOpen(1, true) },
    solo = { spec = pqSpec(), open = pqOpen(1) },
    theirs = { spec = pqSpec(PQ_PARTY), open = pqOpen(2) },
    settings = { spec = { party = { { name = "Ann", quests = {} } } }, open = function(ns) ns.ShowTab(3) end },
}

S.bulletin = { default = { spec = { level = 56, guids = { P1 = "WARRIOR", P2 = "PRIEST", P3 = "MAGE", P4 = "ROGUE" } },
    open = function(ns, W)
        local msgs = {
            { "LF2M Deadmines need tank and heal", "Thrall" }, { "Priest LFG Scholo or Strat", "Anduin" },
            { "LFM SM:GY pst, 1 dps left", "Varian" }, { "UBRS 8/10 need 2", "Jaina" }, { "LF1M Strat UD need heals", "Sylvanas" },
            { "WTS |cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r 20x 1g", "Gelbin" },
        }
        for i, m in ipairs(msgs) do
            W.Fire("CHAT_MSG_CHANNEL", m[1], m[2] .. "-Realm", "", "2. Trade", "", "", 0, 2, "Trade", nil, i, "P" .. i)
        end
        ns.Toggle()
    end,
}, trade = { spec = { level = 56 },
    open = function(ns, W)
        ns.Add("WTS |cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r 20x 1g, |cff1eff00|Hitem:7909::::::::|h[Aquamarine]|h|r 3g", "Gelbin")
        ns.Add("WTS [Arcanite Bar] cheap, pst", "Rexxar")
        ns.ShowTab(2)
    end,
}, craft = { spec = { level = 56 },
    open = function(ns)
        ns.Add("LF enchanter for Crusader, have mats", "Ann")
        ns.Add("Tailor LFW, your mats, tips welcome", "Bob")
        ns.Add("need a BS to make Arcanite Reaper", "Cid")
        ns.Add("WTS |cffffd000|Henchant:13644|h[Enchant Boots - Lesser Stamina]|h|r 1s/each", "Dan")
        ns.Add("any lockpick around? got a lockbox", "Eve")
        ns.ShowTab(4)
    end,
}, setup = { spec = { level = 56, channels = { 1, "General", false, 2, "Trade", false } },
    open = function(ns)
        ns.AddWord("Arcanite Bar"); ns.AddWord("Strat"); ns.AddWord("enchanter")
        ns.Add("LFM Strat UD need heals", "Ann"); ns.Add("WTS [Arcanite Bar] 20g", "Bob")
        ns.ShowTab(7)
    end,
} }

S.quickchat = {
    default = {},
    picked = { open = function(ns)
        ns.AddPhrase("Pull in 5, ready?"); ns.ToggleFav("Ready!"); ns.db.orderOf["Need a heal!"] = { "PARTY" }
        ns.Toggle(); ns.PickPhrase("Pull in 5, ready?")
    end },
    order = { spec = { channels = { 1, "General - Elwynn", false, 2, "Trade - City", false } }, open = function(ns)
        ns.db.orderOf["WTS {item}, pst"] = { "TRADE", "GENERAL", "SAY" }
        ns.Toggle(); ns.EditOrder("WTS {item}, pst")
    end },
    setup = { spec = { channels = { 1, "General - Elwynn", false, 4, "LookingForGroup", false } }, open = function(ns)
        ns.db.wheelKey = "F5"; ns.db.order = { "RAID", "PARTY", "LFG", "SAY" }; ns.ShowPage(2)
    end },
    wheel = { crop = "GulliQuickChatRing", open = function(ns)
        ns.OpenWheel(true)
        ns.WheelHover(2)
    end },
}

local QC = {
    quests = {
        { title = "Elwynn Forest", isHeader = true },
        { title = "Wolves Across the Border", level = 6, questID = 101, objectives = { { text = "Tough Wolf Meat: 3/8" } } },
        { title = "Kobold Candles", level = 8, questID = 102, objectives = { { text = "Large Candle: 2/8" } } },
        { title = "Westfall", isHeader = true },
        { title = "The Killing Fields", level = 14, questID = 103, objectives = { { text = "Harvest Watcher: 4/20" } } },
        { title = "Red Leather Bandanas", level = 15, questID = 104, objectives = { { text = "Red Leather Bandana: 5/15" } } },
        { title = "Redridge Mountains", isHeader = true },
        { title = "Blackrock Menace", level = 21, questID = 105 },
    },
    bag = {
        { id = 1, name = "Tough Wolf Meat", class = 12, count = 3 },
        { id = 2, name = "Large Candle", class = 12, count = 2 },
        { id = 3, name = "Red Leather Bandana", class = 12, count = 5 },
        { id = 4, name = "Old Note", class = 12 },
    },
    level = 22,
}
S.questcleaner = {
    default = { spec = QC, open = function(ns) ns.Toggle() end },
    preview = { spec = QC, open = function(ns, W, R)
        ns.Skin.AuctionPrice = function(id) return id == 4 and 5000 or nil end -- one that sells
        ns.Toggle()
        ns.charDB().level = 16
        GulliQuestCleanerFrame:GetScript("OnShow")()
        local function find(f)
            if f.GetText and f:GetText() == ns.L.CLEAR and rawget(f, "_OnClick") then return f end
            for _, c in ipairs(f.__children) do local x = find(c); if x then return x end end
        end
        find(GulliQuestCleanerFrame):GetScript("OnClick")()
    end },
}

local function gbUnits(class)
    return { player = { name = "Me", class = class, auras = {} },
             party1 = { name = "Tank", class = "WARRIOR", auras = {}, role = "TANK", inGroup = true },
             party2 = { name = "Mage", class = "MAGE", auras = {}, inGroup = true } }
end
local function gbOpen(ns) ns.Toggle() end
S.groupbuffs = {
    default = { spec = { units = gbUnits("PRIEST") }, open = gbOpen, crop = "GulliGroupBuffsSettings" },
    shaman = { spec = { units = gbUnits("SHAMAN") }, open = gbOpen, crop = "GulliGroupBuffsSettings" },
    paladin = { spec = { units = gbUnits("PALADIN") }, open = gbOpen, crop = "GulliGroupBuffsSettings" },
}

local function choresChars(W)
    W.char.mail, W.char.free, W.char.durability = true, 2, { 22, 60 }
    W.char.spells[18560], W.char.rested = true, 600
    W.char.cooldowns[18560] = { W.now - 3600, 4 * 86400 }
    W.char.items[6948], W.char.bind = 1, "Goldshire"
    -- Dedicated Study (a Legacy talent): the game's own picture of the spell
    C_Spell.GetSpellTexture = function(id) if id == 1225469 then return "Interface\\Icons\\INV_Misc_Book_08" end end
    W.char.profs = { { "Tailoring", 150, 150, "Interface\\Icons\\Trade_Tailoring", 197 }, { "Cooking", 112, 225, "Interface\\Icons\\INV_Misc_Food_15" },
                     { "First Aid", 1, 75, "Interface\\Icons\\Spell_Holy_SealOfSacrifice" } }
    W.char.inbox = { { 0, 0, 1.6, 2 } }
    W.char.reps = { { 69, "Darnassus", 5, 3000, 9000, 5100 }, { 72, "Stormwind", 6, 9000, 21000, 15500 },
                    { 529, "Argent Dawn", 4, 0, 3000, 400 } }
    GulliChoresDB = { cdFix = 1, ghostFix = 1, chars = {
        ["Lirra-Realm"] = { name = "Lirra", class = "MAGE", level = 38, t = W.now - 30 * 3600, realm = "Realm",
            faction = "Alliance", rested = 0.9, resting = true, money = 1234500, durability = 88, free = 9,
            trainer = 38, mail = true, cooldowns = { CD_MOONCLOTH = W.now - 60 }, cdProf = { CD_MOONCLOTH = "Tailoring" }, hearth = W.now - 10, bind = "Shadowprey Village",
            played = 3 * 86400 + 14 * 3600, mailUntil = W.now + 2 * 86400, mailItems = 3, ilvl = 41,
            auctions = { active = 4, sold = 2, money = 186000, ends = W.now + 5 * 3600, endsAll = { W.now + 5 * 3600 }, t = W.now - 3600 },
            reps = { [69] = { n = "Darnassus", r = 6, v = 4200, m = 12000 }, [72] = { n = "Stormwind", r = 5, v = 2100, m = 6000 },
                     [21] = { n = "Booty Bay", r = 4, v = 800, m = 3000 } },
            profs = { { name = "Tailoring", icon = "Interface\\Icons\\Trade_Tailoring", skill = 171, cap = 225 },
                      { name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving", skill = 164, cap = 225 },
                      { name = "Fishing", icon = "Interface\\Icons\\Trade_Fishing", skill = 198, cap = 225 },
                      { name = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15", skill = 150, cap = 150 },
                      { name = "First Aid", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", skill = 1, cap = 75 } } },
        ["Bankie-Realm"] = { name = "Bankie", class = "ROGUE", level = 6, t = W.now - 5 * 86400, realm = "Realm",
            faction = "Alliance", rested = 1.5, resting = true, money = 40000, durability = 100, free = 1,
            trainer = 6, cooldowns = {}, note = "bank" },
        ["Thorn-Realm"] = { name = "Thorn", class = "WARRIOR", level = 60, maxLevel = true, t = W.now - 2 * 86400,
            realm = "Realm", faction = "Alliance", money = 8705000, durability = 54, free = 14, trainer = 60,
            cooldowns = { CD_TRANSMUTE = W.now + 9 * 3600, CD_LEGIONITE = W.now - 600, CD_STUDY = W.now + 14 * 3600 }, ilvl = 62,
            cdSpells = { [1225469] = true },
            lockouts = { { name = "Onyxia's Lair", til = W.now + 2 * 86400 + 5 * 3600, raid = true, done = 1, of = 1, id = 249 },
                         { name = "The Barrow Deeps", til = W.now + 2 * 86400 + 5 * 3600, raid = true, done = 3, of = 8 },
                         { name = "Hyjal Summit", til = W.now + 2 * 86400 + 5 * 3600, raid = true, done = 5, of = 5 } },
            reps = { [69] = { n = "Darnassus", r = 8, v = 999, m = 1000 }, [529] = { n = "Argent Dawn", r = 7, v = 9000, m = 21000 },
                     [21] = { n = "Booty Bay", r = 3, v = 100, m = 3000 } },
            cdProf = { CD_TRANSMUTE = "Alchemy", CD_LEGIONITE = "Alchemy" },
            profs = { { name = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy", skill = 300, cap = 300 },
                      { name = "Herbalism", icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow", skill = 300, cap = 300 } } },
        ["Vexa-Realm"] = { name = "Vexa", class = "HUNTER", level = 52, t = W.now - 4 * 86400, realm = "Realm",
            faction = "Alliance", rested = 1.2, resting = false, money = 310000, durability = 71, free = 22, trainer = 52,
            cooldowns = { CD_HIDE = W.now + 2 * 86400, CD_SALT = W.now - 2 * 86400 }, ilvl = 50,
            cdProf = { CD_HIDE = "Leatherworking", CD_SALT = "Leatherworking" },
            reps = { [69] = { n = "Darnassus", r = 4, v = 1500, m = 3000 }, [72] = { n = "Stormwind", r = 7, v = 3000, m = 21000 },
                     [576] = { n = "Timbermaw Hold", r = 2, v = 1200, m = 3000 } },
            profs = { { name = "Leatherworking", icon = "Interface\\Icons\\INV_Misc_ArmorKit_17", skill = 285, cap = 300 },
                      { name = "Skinning", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", skill = 300, cap = 300 } } },
    }, hidden = { ["Bankie-Realm"] = true }, mute = { ["Thorn-Realm:CD_TRANSMUTE"] = true },
       skip = { ["Lirra-Realm:MAIL"] = true } }
end
local function choresTab(i)
    return function(ns) ns.Toggle(); ns.ReadMail(); ns.Tabs():Select(i) end
end
-- A notice of each kind, as ns.CheckAlerts makes them. "long" is the longest name of the data
-- for a character with a surname.
local function choresAlert(kind)
    return function(ns)
        local L = ns.L
        local function note(who, what, key, charKey, soon)
            return { text = L.ALERT:format(who, what), who = who, what = what, key = key, charKey = charKey, soon = soon }
        end
        local list
        if kind == "ready" then
            list = { note("Thorn", L.CD_MOONCLOTH, "CD_MOONCLOTH", "Thorn-Realm") }
        elseif kind == "soon" then
            list = { note("Thorn", L.SOON:format(L.CRAFT_MOONCLOTH, ns.Span(14 * 60)), "CD_MOONCLOTH", "Thorn-Realm", true) }
        elseif kind == "long" then
            list = { note("Bullet Rainy", L.SOON:format(L.CRAFT_HIDE, ns.SpanExact(119 * 60)), "CD_HIDE", "Vexa-Realm", true) }
        else
            list = { note("Lirra", L.TASK_EXPIRE:format(ns.Span(23 * 3600)), "EXPIRE", "Lirra-Realm"),
                     note("Thorn", L.TASK_AUCTION, "AUCTION", "Thorn-Realm"),
                     note("Vexa", L.TASK_RESTED, "RESTED", "Vexa-Realm") }
        end
        ns.ShowAlert(list)
    end
end
S.chores = {
    default = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresTab(1) },
    cooldowns = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresTab(2) },
    overview = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresTab(3) },
    reputation = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresTab(4) },
    settings = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresTab(5) },
    thorn = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
              open = function(ns) ns.Toggle(); ns.Select("Thorn-Realm") end },
    lirra = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
              open = function(ns) ns.Toggle(); ns.Select("Lirra-Realm") end },
    hidden = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
               open = function(ns) ns.Toggle(); ns.Select("Bankie-Realm") end },
    -- Lirra with Well Rested 5/5 (the lit "Rested 120%"), then the question before Forget.
    wellrested = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
                   open = function(ns) ns.db.chars["Lirra-Realm"].wellRested = 5; ns.Toggle(); ns.Select("Lirra-Realm") end },
    forget = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
               open = function(ns) ns.Toggle(); ns.Select("Vexa-Realm"); ns.AskForget("Vexa-Realm") end },
    allchars = { spec = { level = 42, class = "PRIEST" }, before = choresChars,
                 open = function(ns) ns.Toggle(); ns.SetPref("showHidden", true); ns.Tabs():Select(3) end },
    -- The notice card: who on top, what and when under it, in the client's language.
    alert = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresAlert("ready") },
    alertsoon = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresAlert("soon") },
    alertlong = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresAlert("long") },
    alertmany = { spec = { level = 42, class = "PRIEST" }, before = choresChars, open = choresAlert("many") },
}

S.craftprofit = { default = {
    spec = {
        items = {
            [1] = { name = "Silk Cloth", ah = 160, sell = 38, bags = 120, bank = 80, icon = "Interface\\Icons\\INV_Fabric_Silk_01" },
            [2] = { name = "Bolt of Silk Cloth", ah = 900, sell = 150, icon = "Interface\\Icons\\INV_Fabric_Silk_02" },
            [3] = { name = "Blue Dye", sell = 12, icon = "Interface\\Icons\\INV_Potion_13" },
            [4] = { name = "Azure Silk Hood", ah = 1500, sell = 420, quality = 2, icon = "Interface\\Icons\\INV_Helmet_29" },
            [5] = { name = "Fine Thread", sell = 25, icon = "Interface\\Icons\\INV_Fabric_Linen_02" },
            [6] = { name = "Silk Headband", ah = 2600, sell = 520, quality = 2, icon = "Interface\\Icons\\INV_Misc_Bandana_03" },
            [7] = { name = "Pattern: Crimson Silk Vest", sell = 1, icon = "Interface\\Icons\\INV_Scroll_03" },
        },
        prof = { name = "Tailoring", skill = 150, cap = 225, recipes = {
            { id = 101, name = "Bolt of Silk Cloth", learned = true, diff = 3, grey = 145, out = 2, r = { [1] = 4 } },
            { id = 102, name = "Azure Silk Hood", learned = true, diff = 0, grey = 175, out = 4, r = { [2] = 2, [3] = 2 } },
            { id = 103, name = "Silk Headband", learned = true, diff = 0, grey = 185, out = 6, r = { [2] = 3, [5] = 2 } },
            { id = 104, name = "Crimson Silk Vest", learned = false, out = 7, r = { [1] = 1 }, source = "Vendor: Somebody" },
        } },
        vendor = { { 3, 50 }, { 5, 100 } },
        trainer = { { "Silk Headband", 300 } },
    },
    before = function()
        GetProfessions = function() return 1, 2 end
        GetProfessionInfo = function(i)
            if i == 1 then return "Tailoring", "Interface\\Icons\\Trade_Tailoring", 150, 225 end
            return "Enchanting", "Interface\\Icons\\Trade_Engraving", 92, 150, 0, 0, 333
        end
    end,
    open = function(ns, W)
        W.Fire("MERCHANT_SHOW")
        W.Fire("TRADE_SKILL_SHOW")
        W.RunTimers()
        ns.Toggle(); ns.Calculate()
    end,
} }

-- A profit run's craft stop: why it ends there (`limit` a setting to end it early) and, with
-- `count`, the player's own number of crafts.
local function cpEarn(prefs, count, cloth)
    local spec = {}
    for k, v in pairs(S.craftprofit.default.spec) do spec[k] = v end
    spec.items = {}
    for id, it in pairs(S.craftprofit.default.spec.items) do
        spec.items[id] = {}
        for k, v in pairs(it) do spec.items[id][k] = v end
    end
    spec.items[1].bags = cloth or 120
    spec.items[6].ah = 9000 -- a craft that gains
    return { spec = spec, before = S.craftprofit.default.before, open = function(ns, W)
        for k, v in pairs(prefs) do ns.db.prefs[k] = v end
        S.craftprofit.default.open(ns, W)
        ns.ChooseMode("earn")
        local function stop() for i, s in ipairs(ns.view.route) do if s.title == "STOP_EARN" then ns.Select(i); return s end end end
        local s = stop()
        if count and s then ns.SetEarnCount(s.segs[1].rid, count); stop() end
    end }
end
S.craftprofit.earnbuy = cpEarn({ maxBuy = 40, maxSell = 100 })
S.craftprofit.earnsell = cpEarn({ maxSell = 5 })
S.craftprofit.earngain = cpEarn({ minGain = 4500 })
S.craftprofit.earnown = cpEarn({ maxSell = 5 }, 60)

-- The craft bar: a batch of bolts on the screen. `made` crafts of `of` are done, each takes `len`
-- seconds; `how` ends it ("stop" cut, "done" all made).
local function cpBar(made, of, len, how)
    return { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before, crop = "GulliCraftProfitBar",
        open = function(ns, W)
            W.Fire("TRADE_SKILL_SHOW"); W.RunTimers()
            ns.SetBarPref("bar", true)
            local skill = 150
            C_TradeSkillUI.GetProfessionInfoByRecipeID = function() return { professionName = ns.L.PROF_197 or "Tailoring", skillLevel = skill } end
            date = function(f, t) return os.date("!" .. f, 20 * 3600 + 25 * 60 + (t - W.now)) end
            local function cast(left)
                local from = W.now
                UnitCastingInfo = function()
                    return "Bolt of Silk Cloth", "", "Interface\\Icons\\INV_Fabric_Silk_02", from * 1000, (from + len) * 1000, true, "g", false, 101
                end
                C_TradeSkillUI.GetRemainingRecasts = function() return left end
                W.Fire("UNIT_SPELLCAST_START", "player", "g", 101)
            end
            for i = 1, made do
                cast(of - i + 1)
                W.now = W.now + len
                W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 101)
                W.now = W.now + 0.4
            end
            skill = 153
            if how ~= "done" then
                cast(of - made)
                W.now = W.now + len * 0.6
                if how == "stop" then W.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", 101) end
            end
            ns.RefreshBar()
        end }
end
S.craftprofit.bar = cpBar(12, 40, 3)
S.craftprofit.barlong = cpBar(63, 200, 36)
S.craftprofit.barstop = cpBar(12, 40, 3, "stop")
S.craftprofit.bardone = cpBar(40, 40, 3, "done")

-- The game's own profession window with our figures in it: a rough stand-in for its frame, its
-- recipe list and the chosen recipe's page, with the sizes of the client's.
local function cpWindow(restyled)
    return { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before, crop = "ProfessionsFrame",
        open = function(ns, W)
            local K = ns.Skin
            local pf = CreateFrame("Frame", "ProfessionsFrame", UIParent)
            ProfessionsFrame = pf
            pf:SetSize(690, 420); pf:SetPoint("CENTER")
            K.Box(pf, { 0.13, 0.11, 0.09, 1 }, K.EDGE)
            local page = CreateFrame("Frame", nil, pf)
            page:SetAllPoints()
            pf.CraftingPage = page
            local rows, nodes = {}, {}
            local names = { { 101, "Bolt of Silk Cloth" }, { 102, "Azure Silk Hood" }, { 103, "Silk Headband with a Long Name" }, { 104, "Crimson Silk Vest" } }
            for i, r in ipairs(names) do
                local row = CreateFrame("Button", nil, page)
                row:SetSize(250, 20); row:SetPoint("TOPLEFT", 14, -40 - i * 20)
                row.Label = K.Text(row, 12)
                row.Label:SetWordWrap(false); row.Label:SetPoint("LEFT", 30, 0)
                row.Label:SetText(r[2]); row.Label:SetWidth(math.min(210, row.Label:GetStringWidth()))
                row.Count = K.Text(row, 12); row.Count:SetPoint("LEFT", row.Label, "RIGHT", 0, 0)
                row.Count:SetText(i == 1 and " [50] " or "")
                row.LockedIcon = CreateFrame("Frame", nil, row); row.LockedIcon:Hide()
                rows[i], nodes[i] = row, { GetData = function() return { recipeInfo = { recipeID = r[1] } } end }
            end
            page.RecipeList = { ScrollBox = { ForEachFrame = function(_, fn) for i, row in ipairs(rows) do fn(row, nodes[i]) end end } }
            local form = CreateFrame("Frame", nil, page)
            form:SetSize(360, 380); form:SetPoint("TOPLEFT", 300, -30)
            K.Box(form, { 0.2, 0.17, 0.13, 1 }, K.EDGE)
            form.Reagents = CreateFrame("Frame", nil, form)
            form.Reagents:SetSize(300, 130); form.Reagents:SetPoint("TOPLEFT", 20, -70)
            local t = K.Text(form, 16); t:SetPoint("TOPLEFT", 20, -20); t:SetText("Bolt of Silk Cloth")
            local g = K.Text(form.Reagents, 12); g:SetPoint("TOPLEFT"); g:SetText("200/4 Silk Cloth")
            form.GetRecipeInfo = function() return { recipeID = 101 } end
            page.SchematicForm = form
            if restyled then ns.WindowRestyled = function() return true end end
            W.Fire("MERCHANT_SHOW"); W.Fire("TRADE_SKILL_SHOW"); W.RunTimers()
            ns.WindowDirty(); W.RunTimers(); W.RunTimers()
        end }
end
S.craftprofit.window = cpWindow()
S.craftprofit.windowellesmere = cpWindow(true)
-- The block's tooltip drawn beside it: the sum behind the profit; a craft of five at an old price.
S.craftprofit.windowtip = (function()
    local scene = cpWindow()
    local open = scene.open
    scene.open = function(ns, W)
        local figure = ns.WindowFigure
        ns.WindowFigure = function(rid)
            local f = figure(rid)
            if rid ~= 101 or not f then return f end
            return { sold = true, how = "ah", count = 5, price = 110000, cut = 0.05, value = 104500, cost = 80000, profit = 24500,
                     share = 80, risk = 5000, stale = true, age = 12, chance = f.chance, can = f.can }
        end
        open(ns, W)
        local K = ns.Skin
        local _, block = ns.WindowParts({})
        local box = CreateFrame("Frame", nil, ProfessionsFrame)
        box:SetSize(270, 230); box:SetPoint("BOTTOMLEFT", 14, 20)
        K.Box(box, { 0.05, 0.05, 0.08, 1 }, K.EDGE)
        local y = -10
        local function line(l, r, lr, lg, lb, rr, rg, rb)
            local t = K.Text(box, 12, { lr or 1, lg or 1, lb or 1 })
            t:SetPoint("TOPLEFT", 10, y); t:SetText(l)
            if r then
                local v = K.Text(box, 12, { rr, rg, rb })
                v:SetPoint("TOPRIGHT", -10, y); v:SetText(r); t:SetWordWrap(false)
            else t:SetWidth(250); t:SetJustifyH("LEFT") end
            y = y - math.max(16, t:GetStringHeight() + 3)
        end
        GameTooltip.SetText = function(_, l, r, g, b) line(l, nil, r, g, b) end
        GameTooltip.AddLine = GameTooltip.SetText
        GameTooltip.AddDoubleLine = function(_, ...) line(...) end
        block:GetScript("OnEnter")(block)
    end
    return scene
end)()

S.craftprofit.prompt = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) W.Fire("MERCHANT_SHOW"); W.Fire("TRADE_SKILL_SHOW"); W.RunTimers(); ns.Toggle() end }
S.craftprofit.busy = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.prompt.open(ns, W)
        local t = 0
        debugprofilestop = function() t = t + 3; return t end
        ns.Calculate()
        for _ = 1, 3 do if ns.Busy() then ns.calcDriver:GetScript("OnUpdate")() end end
        debugprofilestop = nil
    end }
S.craftprofit.many = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        for _, x in ipairs(ns.view.variants) do x.plan = x.plan or ns.view.plan end
        ns.Refresh()
    end }
-- no auction addon: the auction stop buys at guessed prices
do
    local spec = {}
    for k, v in pairs(S.craftprofit.default.spec) do spec[k] = v end
    spec.auctionator = false
    spec.items = {}
    for id, it in pairs(S.craftprofit.default.spec.items) do
        local c = {}
        for k, v in pairs(it) do c[k] = v end
        c.bags, c.bank = nil, nil
        spec.items[id] = c
    end
    S.craftprofit.noprices = { spec = spec, before = S.craftprofit.default.before,
        open = function(ns, W)
            S.craftprofit.default.open(ns, W)
            for i, n in ipairs(ns.view.route or {}) do if n.kind == "ah" then ns.Select(i) end end
        end }
end
-- Cooking to 260: the rank quest in Gadgetzan (Clamlette Surprise), its items bought with the route
local function cpCooking(title)
    return {
        spec = {
            items = {
                [12207] = { name = "Giant Egg", ah = 300, sell = 50, icon = "Interface\\Icons\\INV_Egg_01" },
                [7974] = { name = "Zesty Clam Meat", ah = 200, sell = 20, icon = "Interface\\Icons\\INV_Misc_Food_Fish_11" },
                [8932] = { name = "Alterac Swiss", sell = 100, icon = "Interface\\Icons\\INV_Cheese_02" },
                [16072] = { name = "Expert Cookbook", sell = 2500, icon = "Interface\\Icons\\INV_Misc_Book_08" },
                [21] = { name = "Raptor Flesh", ah = 60, sell = 5, icon = "Interface\\Icons\\INV_Misc_Food_14" },
                [22] = { name = "Raptor Steak", ah = 90, sell = 15, icon = "Interface\\Icons\\INV_Misc_Food_15" },
                [23] = { name = "Tender Wolf Meat", ah = 70, sell = 5, icon = "Interface\\Icons\\INV_Misc_Food_07" },
                [24] = { name = "Monster Omelet", ah = 120, sell = 25, icon = "Interface\\Icons\\INV_Misc_Food_12" },
            },
            prof = { name = "Cooking", skill = 215, cap = 225, recipes = {
                { id = 201, name = "Monster Omelet", learned = true, diff = 1, grey = 265, out = 24, r = { [23] = 1 } },
                { id = 202, name = "Raptor Steak", learned = true, diff = 2, grey = 225, out = 22, r = { [21] = 1 } },
            } },
            vendor = { { 8932, 400 } },
        },
        before = function()
            GetProfessions = function() return nil, nil, nil, nil, 1 end
            GetProfessionInfo = function(i)
                if i == 1 then return "Cooking", "Interface\\Icons\\INV_Misc_Food_15", 215, 225, 0, 0, 185 end
            end
        end,
        open = function(ns, W)
            W.Fire("MERCHANT_SHOW")
            W.Fire("TRADE_SKILL_SHOW")
            W.RunTimers()
            ns.Toggle(); ns.SetPref("target", 260); ns.Calculate()
            ns.SelectLeg(2)
            for i, n in ipairs(ns.view.route or {}) do if n.title == title then ns.Select(i) break end end
        end,
    }
end
S.craftprofit.rankquest = cpCooking("STOP_RANK_QUEST")
S.craftprofit.rankbuy = cpCooking("STOP_AH_BUY")
-- A craft stop whose recipe needs a camp station: `state` is where the station is.
local function cpStation(state)
    local base = S.craftprofit.default.spec
    local spec = {}
    for k, v in pairs(base) do spec[k] = v end
    spec.items = {}
    for id, it in pairs(base.items) do spec.items[id] = it end
    spec.items[279945] = { name = "Sewing Machine", sell = 1, bags = (state == "bags" or state == "cd") and 1 or 0 }
    spec.prof = { name = base.prof.name, skill = base.prof.skill, cap = base.prof.cap, recipes = {} }
    for i, r in ipairs(base.prof.recipes) do
        local x = {}
        for k, v in pairs(r) do x[k] = v end
        if r.id ~= 101 then x.places = { { "Sewing Machine", state == "near" } } end
        spec.prof.recipes[i] = x
    end
    return { spec = spec, before = S.craftprofit.default.before, open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        if state == "cd" then C_Item.GetItemCooldown = function() return GetTime() - 60, 3600, 1 end end
        for i, n in ipairs(ns.view.route) do if n.kind == "craft" and not n.prep then ns.Select(i); break end end
    end }
end
S.craftprofit.station = cpStation("bags")
S.craftprofit.stationnear = cpStation("near")
S.craftprofit.stationmissing = cpStation("missing")
S.craftprofit.stationcd = cpStation("cd")
-- Another recipe for a stretch: the list of them, a pick that is made, one that cannot be crafted.
local function cpPick(how)
    local base = S.craftprofit.default.spec
    local spec = {}
    for k, v in pairs(base) do spec[k] = v end
    spec.items = {}
    for id, it in pairs(base.items) do spec.items[id] = it end
    spec.items[8] = { name = "Crimson Silk Vest", ah = 900, sell = 610, quality = 2, icon = "Interface\\Icons\\INV_Shirt_Red_01" }
    spec.items[9] = { name = "Azure Silk Gloves", ah = 700, sell = 480, quality = 2, icon = "Interface\\Icons\\INV_Gauntlets_18" }
    spec.prof = { name = base.prof.name, skill = base.prof.skill, cap = base.prof.cap, recipes = {
        base.prof.recipes[1], base.prof.recipes[2], base.prof.recipes[3],
        { id = 105, name = "Crimson Silk Vest", learned = true, diff = 1, grey = 205, out = 8, r = { [2] = 4, [5] = 2 } },
        { id = 106, name = "Azure Silk Gloves", learned = true, diff = 0, grey = 190, out = 9, r = { [2] = 3, [3] = 2, [5] = 1 } },
    } }
    return { spec = spec, before = S.craftprofit.default.before, open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        local function stop() for i, n in ipairs(ns.view.route) do if n.title == "STOP_CRAFT" then ns.Select(i); break end end end
        stop()
        if how == "list" then ns.ui.panel.pick.btn.run(); ns.Refresh(); return end
        local st = ns.PickStretch()
        local x = ns.StretchAlts(st, ns.view.prefs)[1]
        ns.SetPick(x.rid, x.from, x.to)
        if how == "stuck" then
            local real = ns.CanGet
            ns.CanGet = function(r, P) return r.name ~= ns.view.state.recipes[x.rid].name and real(r, P) end
            ns.Recalc(false)
            ns.CanGet = real
            ns.Refresh()
        end
        stop()
    end }
end
S.craftprofit.pick = cpPick("list")
S.craftprofit.picked = cpPick("mine")
S.craftprofit.pickstuck = cpPick("stuck")
S.craftprofit.legs = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.SelectLeg(2) end }
S.craftprofit.nolimit = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.SetPref("maxSell", 0); ns.SetPref("maxBuy", 0); ns.SetPref("guard", -1); ns.SetPref("maxCrafts", -1); ns.SetPref("minGain", 0); ns.Tab(5) end }
S.craftprofit.unknown = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.SelectLeg(#ns.view.legs) end }
S.craftprofit.crafts = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.Tab(2) end }

S.craftprofit.recipes = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.Tab(4) end }

-- a pinned route: part of the cloth bought since, the price climbed; then its comparison and the list
do
    local function pinned(ns, W)
        W.items[1].bags, W.items[1].bank = 0, 0
        S.craftprofit.default.open(ns, W)
        ns.PinNow(false)
        W.items[1].bags = 600
        W.items[1].ah = 240
        ns.Calculate()
        for i, n in ipairs(ns.view.route) do if n.title == "STOP_AH_BUY" then ns.Select(i) end end
    end
    local base = S.craftprofit.default
    S.craftprofit.pinned = { spec = base.spec, before = base.before, open = pinned }
    S.craftprofit.pinsettings = { spec = base.spec, before = base.before, open = function(ns, W) pinned(ns, W); ns.Tab(5) end }
    S.craftprofit.pincompare = { spec = base.spec, before = base.before, open = function(ns, W)
        pinned(ns, W)
        W.items[2].ah = 60
        ns.Calculate()
        ns.CompareStart()
    end }
    S.craftprofit.pinlist = { spec = base.spec, before = base.before, open = function(ns, W)
        pinned(ns, W)
        local pins = ns.Pins()
        pins[#pins + 1] = { key = "sim|171", prof = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy", from = 1, to = 300, skill = 1,
                            left = 4215000, ofN = 31, haveN = 0, segs = {}, buys = {}, sim = { line = 171, from = 1, to = 300 } }
        pins[#pins + 1] = { key = "Other|Blacksmithing", guid = "Other", who = "Borgrim", class = "WARRIOR", prof = "Blacksmithing",
                            icon = "Interface\\Icons\\Trade_BlackSmithing", from = 120, to = 225, skill = 164, left = 187300, ofN = 9,
                            haveN = 5, segs = {}, buys = {} }
        pins[#pins + 1] = { key = "Other|Leatherworking", guid = "Other", who = "Borgrim", class = "WARRIOR", prof = "Leatherworking",
                            icon = "Interface\\Icons\\INV_Misc_ArmorKit_17", from = 1, to = 150, skill = 150, done = 1, segs = {}, buys = {} }
        ns.PinShowPage("list")
    end }
end

S.craftprofit.earn = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.SetPref("mode", "earn") end }

S.craftprofit.auction = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.atAH = true; ns.Select(2) end }
S.craftprofit.craft = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        for i, n in ipairs(ns.view.route) do if n.segs then ns.Select(i) break end end
    end }

-- The simulation: Tailoring 1 » 230 for Mooncloth on a character that has Enchanting.
do
    local NAMES = { [2589] = "Linen Cloth", [2996] = "Bolt of Linen Cloth", [2320] = "Coarse Thread", [2321] = "Fine Thread",
        [2592] = "Wool Cloth", [2997] = "Bolt of Woolen Cloth", [4306] = "Silk Cloth", [4305] = "Bolt of Silk Cloth",
        [4338] = "Mageweave Cloth", [4339] = "Bolt of Mageweave", [2570] = "Linen Cloak", [4307] = "Heavy Linen Gloves",
        [2580] = "Reinforced Linen Cape", [2584] = "Woolen Cape", [4314] = "Double-stitched Woolen Shoulders",
        [7048] = "Azure Silk Hood", [9998] = "Black Mageweave Vest", [9999] = "Black Mageweave Leggings",
        [10003] = "Black Mageweave Gloves", [14256] = "Felcloth", [14342] = "Mooncloth", [4291] = "Silken Thread",
        [8343] = "Heavy Silken Thread", [2605] = "Green Dye", [2604] = "Red Dye", [6260] = "Blue Dye", [2318] = "Light Leather" }
    local function open(then_)
        return function(ns, W)
            for _, row in ipairs(ns.Data.book[197]) do
                for k = 9, #row, 2 do
                    local id = row[k]
                    W.items[id] = W.items[id] or { name = NAMES[id] or ("Reagent " .. id), ah = 60 + id % 90, sell = 10, age = 0.1 }
                end
                if row[2] > 0 then
                    W.items[row[2]] = W.items[row[2]] or { name = NAMES[row[2]] or ("Tailored Item " .. row[2]), ah = 150 + row[2] % 400, sell = 30, age = 0.1 }
                end
            end
            W.items[14342] = { name = "Mooncloth", ah = 150000, sell = 4000, age = 0.1, icon = "Interface\\Icons\\INV_Fabric_Moonrag_01" }
            W.items[14256] = { name = "Felcloth", ah = 40000, sell = 1000, age = 0.1, icon = "Interface\\Icons\\INV_Fabric_FelRag" }
            ns.Toggle()
            ns.SimOpen()
            ns.SimSet({ line = 197, from = 1, to = 230, goal = 18560 })
            if then_ then then_(ns, W) end
        end
    end
    local before = function()
        GetProfessions = function() return 1, 2 end
        GetProfessionInfo = function(i)
            if i == 1 then return "Enchanting", "Interface\\Icons\\Trade_Engraving", 92, 150, 0, 0, 333 end
            return "Cooking", "Interface\\Icons\\INV_Misc_Food_15", 40, 75, 0, 0, 185
        end
    end
    local spec = { items = {} }
    S.craftprofit.simsetup = { spec = spec, before = before, open = open() }
    S.craftprofit.simfind = { spec = spec, before = before, open = open(function(ns)
        ns.SimSet({ goal = false }); ns.simUI.find:SetText("cloth"); ns.SimFindRefresh() end) }
    S.craftprofit.sim = { spec = spec, before = before, open = open(function(ns) ns.SimCalculate() end) }
    S.craftprofit.simrun = { spec = spec, before = before, open = open(function(ns) ns.SimCalculate(); ns.SelectLeg(2) end) }
    S.craftprofit.simcrafts = { spec = spec, before = before, open = open(function(ns) ns.SimCalculate(); ns.Tab(2) end) }
    S.craftprofit.simsettings = { spec = spec, before = before, open = open(function(ns)
        ns.SimCalculate(); ns.Tab(5); ns.SetPref("chance", 60); ns.SetPref("useBank", false) end) }
    -- the settings the simulation does not read, dim, and why
    S.craftprofit.simfixed = { spec = spec, before = before, open = open(function(ns) ns.SimCalculate(); ns.Tab(5) end) }
    -- the shopping list at the auction house: one line bought, the next asked for
    local function shop(ns, W)
        ns.SimCalculate()
        W.Fire("AUCTION_HOUSE_SHOW")
        ns.BuyClick()
        local l = ns.BuyLine()
        W.Fire("COMMODITY_PRICE_UPDATED", l.unit or 100, (l.unit or 100) * l.n)
        ns.BuyClick()
        W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
        ns.BuyClick()
        l = ns.BuyLine()
        if l then W.Fire("COMMODITY_PRICE_UPDATED", l.unit or 100, (l.unit or 100) * l.n) end
    end
    S.craftprofit.simshop = { spec = spec, before = before, open = open(shop) }
    S.craftprofit.simside = { spec = spec, before = before, crop = "GulliCraftProfitSide", open = open(function(ns, W)
        AuctionHouseFrame = nil
        ns.Toggle()
        shop(ns, W)
    end) }
end

-- A vendor stop whose patterns name who sells them, with Show on map (`trainer`: the trainer stop).
local function cpPin(trainer)
    return function(ns, W)
        S.craftprofit.default.open(ns, W)
        ns.Data.npc["Quartermaster Miranda Breechlock"] = { 33, 50, 50 }
        ns.view.route = {
            { kind = "vendor", title = "STOP_VENDOR_BUY", index = 1, sig = "v", cost = 9000, lines = {
                { recipe = 104, name = "Pattern: Black Swashbuckler's Shirt", n = 1, src = "vendor", price = 6000, npc = { "Narkk" } },
                { recipe = 104, name = "Pattern: Crimson Silk Vest", n = 1, src = "vendor", price = 3000,
                  npc = { "Quartermaster Miranda Breechlock" } },
                { id = 5, name = "Fine Thread", n = 6, src = "vendor", price = 100 } } },
            { kind = "trainer", title = "STOP_TRAINER", index = 2, sig = "t", cost = 5000, at = 175, lines = {
                { recipe = 12052, name = "Shadoweave Pants", n = 1, src = "trainer", price = 5000, npc = { "Jalane Ayrole" } } } },
        }
        ns.atVendor = false
        ns.Refresh(); ns.Select(trainer and 2 or 1)
    end
end
S.craftprofit.pin = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before, open = cpPin() }
S.craftprofit.pintrainer = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before, open = cpPin(true) }
-- Patterns left out because the reputation was not read yet: the banner over the route.
S.craftprofit.rep = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        ns.repUnknown = { ["Thorium Brotherhood"] = true, ["Cenarion Circle"] = true, ["Timbermaw Hold"] = true }
        ns.Refresh()
    end }

-- The run with nothing in the bags, so it has an auction stop of several lines.
local function cpSpec(extra)
    local spec = {}
    for k, v in pairs(S.craftprofit.default.spec) do spec[k] = v end
    spec.db = { prefs = { useBags = false, useBank = false } }
    -- the thread comes from the auction too, so the auction stop has two lines
    spec.items = {}
    for id, it in pairs(S.craftprofit.default.spec.items) do
        spec.items[id] = {}
        for k, v in pairs(it) do spec.items[id][k] = v end
    end
    spec.items[5].ah = 90
    spec.vendor = { { 3, 50 } }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end
local function cpStop(ns, title)
    for i, n in ipairs(ns.view.route) do if n.title == title then return i end end
end
-- At the auction house: the first line bought, the second priced (`over`: that much above the plan).
local function cpBuying(ns, W, over)
    W.Fire("AUCTION_HOUSE_SHOW")
    local node = ns.view.route[cpStop(ns, "STOP_AH_BUY")]
    local l = node.lines[1]
    ns.BuyClick()
    local first = math.floor(l.price * ((#node.lines == 1 and over) or 1))
    W.Fire("COMMODITY_PRICE_UPDATED", first, first * l.n)
    if #node.lines > 1 then
        ns.BuyClick()
        W.Fire("COMMODITY_PURCHASE_SUCCEEDED")
        l = node.lines[2]
        ns.BuyClick()
        local unit = math.floor(l.price * (over or 1))
        W.Fire("COMMODITY_PRICE_UPDATED", unit, unit * l.n)
    end
end
S.craftprofit.buy = { spec = cpSpec(), before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); cpBuying(ns, W) end }
S.craftprofit.dear = { spec = cpSpec(), before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); cpBuying(ns, W, 1.4) end }
S.craftprofit.away = { spec = cpSpec(), before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        W.Fire("MERCHANT_CLOSED")
        ns.Select(cpStop(ns, "STOP_AH_BUY"))
    end }
S.craftprofit.vendor = { spec = cpSpec({ vendor = { { 3, 50 }, { 5, 500, 5 } }, items = S.craftprofit.default.spec.items }), before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.Select(cpStop(ns, "STOP_VENDOR_BUY")) end }
S.craftprofit.settings = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.Tab(5) end }
-- The bottom of the Settings page: the Sell card and the Disenchant card under it.
S.craftprofit.settingsde = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W) S.craftprofit.default.open(ns, W); ns.Tab(5); ns.ui.page.scroll:SetVerticalScroll(400) end }
-- A craft stop with its "Without this craft" tool, and the Settings card of the avoided crafts.
S.craftprofit.craft = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        for i, n in ipairs(ns.view.route) do if n.segs then ns.Select(i); break end end
    end }
S.craftprofit.skip = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        local ids = {}
        for rid in pairs(ns.view.state.recipes) do ids[#ids + 1] = rid end
        table.sort(ids, function(x, y) return tostring(x) < tostring(y) end)
        for k = 1, math.min(2, #ids) do ns.SetSkip(ids[k], true) end
        ns.Tab(5)
    end }
-- The window beside the auction house, alone and as a tab next to another module's.
local function cpSide(ns, W, over)
    AuctionHouseFrame = nil -- the preview has no auction window to stand beside
    W.Fire("MERCHANT_SHOW"); W.Fire("TRADE_SKILL_SHOW"); W.RunTimers()
    ns.Recalc(false)
    cpBuying(ns, W, over)
end
S.craftprofit.side = { spec = cpSpec(), before = S.craftprofit.default.before, crop = "GulliCraftProfitSide",
    open = function(ns, W) cpSide(ns, W) end }
S.craftprofit.sidedear = { spec = cpSpec(), before = S.craftprofit.default.before, crop = "GulliCraftProfitSide",
    open = function(ns, W) cpSide(ns, W, 1.4) end }
S.craftprofit.sidetabs = { spec = cpSpec(), before = S.craftprofit.default.before, crop = "GulliCraftProfitSide",
    open = function(ns, W)
        ns.Skin.Toast = nil -- the notice of a pinned route would cover the list
        cpSide(ns, W)
        local other = ns.Skin.Window(nil, "Gulli Waylaid Crates", ns.Skin.NARROW_W, ns.Skin.DOCK_H)
        ns.Skin.SideAdd({ key = "Crates", order = 10, title = "Gulli Waylaid Crates",
                          icon = "Interface\\Icons\\INV_Crate_01", window = function() return other end,
                          badge = function() return 1 end })
        ns.Skin.SideOpen("Crates")
        ns.Skin.SideOpen("CraftProfit", true)
    end }
-- A craft stop while the profession window is closed: the button opens it first.
-- A craft stop part made: the first craft done, the button on the next one, and Mark done.
S.craftprofit.made = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.default.open(ns, W)
        for i, n in ipairs(ns.view.route) do
            if n.kind == "craft" then
                local rid = n.segs and n.segs[1].rid or n.lines[1].recipe
                ns.view.made[rid] = 2
                ns.Select(i)
                break
            end
        end
    end }
S.craftprofit.craftopen = { spec = S.craftprofit.default.spec, before = S.craftprofit.default.before,
    open = function(ns, W)
        S.craftprofit.craft.open(ns, W)
        ns.CanOpenProfession = function() return true end
        ns.profOpen = false
        ns.char.current = ns.char.current or "Tailoring"
        ns.Refresh()
    end }

-- The mailbox with a Craftsman's Writ plan: `n` days from day 3, the things of the first days in
-- the letters, one day's letter about to run out.
local function mailWrits(locale, n)
    local WD = { enUS = { "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }, ruRU = { "Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс" },
                 deDE = { "Mo", "Di", "Mi", "Do", "Fr", "Sa", "So" } }
    local inbox = { { sender = "Bob", subject = "Herbs", items = { 765 }, days = 12 } }
    for d = 1, math.min(n, 9) do
        inbox[#inbox + 1] = { sender = "Auction House", subject = "Auction won: Craftsman's Writ", invoice = "buyer",
                              items = { 264011 }, days = d == 6 and 1.5 or 29 }
        inbox[#inbox + 1] = { sender = "Auction House", subject = "Auction won: Elixir", invoice = "buyer",
                              items = { 3391 }, days = d == 6 and 1.5 or 29 }
    end
    return { spec = { locale = locale, inbox = inbox, free = 14, classes = { [765] = { 7, 9 }, [3391] = { 0, 2 } } },
        open = function(ns, W)
            local icons = { [765] = "Interface\\Icons\\INV_Misc_Flower_02", [3391] = "Interface\\Icons\\INV_Potion_61",
                            [264011] = "Interface\\Icons\\INV_Scroll_03" }
            C_Item.GetItemIconByID = function(id) return icons[id] end
            GulliCraftsmansWrit = { api = 1, MailPlan = function()
                local days = {}
                for i = 1, n do
                    days[i] = { d = 2 + i, wd = (WD[locale] or WD.enUS)[(i - 1) % 7 + 1], dn = (13 + i - 1) % 30 + 1, writs = 1,
                                needs = i == 1 and {} or { { id = 264011, n = 1, writ = true }, { id = 3391, n = 1 } } }
                end
                return { pinned = true, today = 3, last = 2 + n, days = days }
            end }
            W.Fire("PLAYER_LOGIN"); W.Fire("MAIL_SHOW"); ns.Refresh()
        end,
        crop = "GulliMailPanel" }
end

-- The mailbox with a Craft Profit route bought whole: First Aid in `n` stages, the cloth of every
-- stage in the letters, the silk short and two letters about to run out. `second`: a second
-- profession with a route here, so the head is the list to pick from.
local function mailRoute(locale, n, second)
    local PROF = { enUS = { "First Aid", "Tailoring" }, ruRU = { "Первая помощь", "Портняжное дело" },
                   deDE = { "Erste Hilfe", "Schneiderei" }, frFR = { "Secourisme", "Couture" },
                   esES = { "Primeros auxilios", "Sastrería" }, ptBR = { "Primeiros Socorros", "Alfaiataria" },
                   plPL = { "Pierwsza pomoc", "Krawiectwo" }, zhCN = { "急救", "裁缝" } }
    local names = PROF[locale] or PROF.enUS
    local CLOTH = { 2589, 2589, 2592, 4306, 4306, 4338, 4338, 14047, 14047, 14047, 14047, 14047 }
    local OUT = { 1251, 2581, 3530, 6450, 6451, 8544, 8545, 14529, 14530, 14530, 14530, 14530 }
    local AT = { 1, 59, 115, 150, 180, 210, 240, 260, 290, 300, 310, 320, 330 }
    local inbox = { { sender = "Bob", subject = "Herbs", items = { 765 }, days = 12 } }
    for i = 1, n do
        inbox[#inbox + 1] = { sender = "Auction House", subject = "Auction won", invoice = "buyer",
                              items = { CLOTH[i], CLOTH[i] }, days = i >= 8 and 2.4 or 29 }
    end
    return { spec = { locale = locale, inbox = inbox, free = 9,
                      classes = { [765] = { 7, 9 }, [2589] = { 7, 5 }, [2592] = { 7, 5 }, [4306] = { 7, 5 }, [4338] = { 7, 5 }, [14047] = { 7, 5 } } },
        open = function(ns, W)
            local icons = { [765] = "Interface\\Icons\\INV_Misc_Flower_02", [2589] = "Interface\\Icons\\INV_Fabric_Linen_01",
                            [2592] = "Interface\\Icons\\INV_Fabric_Wool_01", [4306] = "Interface\\Icons\\INV_Fabric_Silk_01",
                            [4338] = "Interface\\Icons\\INV_Fabric_Mageweave_01", [14047] = "Interface\\Icons\\INV_Fabric_PurpleFire_01",
                            [1251] = "Interface\\Icons\\INV_Misc_Bandage_15", [2581] = "Interface\\Icons\\INV_Misc_Bandage_18",
                            [3530] = "Interface\\Icons\\INV_Misc_Bandage_14", [6450] = "Interface\\Icons\\INV_Misc_Bandage_01",
                            [6451] = "Interface\\Icons\\INV_Misc_Bandage_02", [8544] = "Interface\\Icons\\INV_Misc_Bandage_19",
                            [8545] = "Interface\\Icons\\INV_Misc_Bandage_20", [14529] = "Interface\\Icons\\INV_Misc_Bandage_11",
                            [14530] = "Interface\\Icons\\INV_Misc_Bandage_12" }
            C_Item.GetItemIconByID = function(id) return icons[id] end
            local stages = {}
            for i = 1, n do
                stages[i] = { k = i, from = AT[i], to = AT[i + 1], out = OUT[i],
                              needs = i == 1 and {} or { { id = CLOTH[i], n = i == 4 and 5 or 2 } } }
            end
            local routes = { { prof = names[1], icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", stages = stages } }
            if second then
                routes[2] = { prof = names[2], icon = "Interface\\Icons\\Trade_Tailoring",
                              stages = { { k = 1, from = 130, to = 145, needs = { { id = 4306, n = 1 } } } } }
            end
            GulliCraftProfit = { api = 1, MailPlan = function() return { routes = routes } end }
            W.Fire("PLAYER_LOGIN"); W.Fire("MAIL_SHOW"); ns.Refresh()
        end,
        crop = "GulliMailPanel" }
end

-- the list under a tile: `kind` one of the tiles, `n` more materials for a list that scrolls
local function mailTake(locale, kind, n)
    local names = { [14047] = "Runecloth", [4306] = "Silk Cloth", [4338] = "Mageweave Cloth", [2589] = "Linen Cloth",
                    [2592] = "Wool Cloth", [765] = "Silverleaf", [785] = "Mageroyal", [2770] = "Copper Ore",
                    [12808] = "Essence of Undeath", [2318] = "Light Leather" }
    if locale == "ruRU" then names[14047], names[4306], names[4338] = "Руническая ткань", "Шёлк", "Магическая ткань" end
    local icons = { [14047] = "INV_Fabric_PurpleFire_01", [4306] = "INV_Fabric_Silk_01", [4338] = "INV_Fabric_Mageweave_01",
                    [2589] = "INV_Fabric_Linen_01", [2592] = "INV_Fabric_Wool_01", [765] = "INV_Misc_Flower_02",
                    [785] = "INV_Misc_Flower_01", [2770] = "INV_Ore_Copper_01", [12808] = "INV_Stone_02", [2318] = "INV_Misc_LeatherScrap_03" }
    local counts = { [14047] = 880, [4306] = 480, [4338] = 163, [2589] = 100, [2592] = 40, [765] = 20, [785] = 8, [2770] = 121,
                     [2318] = 3 }
    local cl = { [14047] = { 7, 5 }, [4306] = { 7, 5 }, [4338] = { 7, 5 }, [2589] = { 7, 5 }, [2592] = { 7, 5 },
                 [765] = { 7, 9 }, [785] = { 7, 9 }, [2770] = { 7, 7 }, [2318] = { 7, 6 } }
    for i = 1, n or 0 do cl[90000 + i] = { 7, 9 }; names[90000 + i] = "Herb number " .. i; counts[90000 + i] = 100 - i end
    local inbox, letter = {}, nil
    for id in pairs(cl) do
        if not letter or #letter.items == 4 then letter = { sender = "Niviera Cheeky", items = {}, days = 27 }; inbox[#inbox + 1] = letter end
        letter.items[#letter.items + 1] = id
    end
    return { spec = { locale = locale, inbox = inbox, classes = cl },
        open = function(ns, W)
            C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (icons[id] or "INV_Misc_Flower_02") end
            GetInboxItem = function(i, j)
                local id = W.inbox[i].items and W.inbox[i].items[j]
                if id then return names[id], id, 1, counts[id] or 1 end
            end
            W.Fire("PLAYER_LOGIN"); W.Fire("MAIL_SHOW"); ns.Refresh(); ns.ClickTake(kind)
        end,
        crop = "GulliMailPanel" }
end

S.mail = { take = mailTake("enUS", "cloth"), take_ru = mailTake("ruRU", "cloth"), take_de = mailTake("deDE", "cloth"),
    take_fr = mailTake("frFR", "cloth"), take_es = mailTake("esES", "cloth"), take_pt = mailTake("ptBR", "cloth"),
    take_zh = mailTake("zhCN", "cloth"), take_pl = mailTake("enUS", "cloth"),
    take_all = mailTake("enUS", "all", 9), route = mailRoute("enUS", 4), route_long = mailRoute("enUS", 12, true),
    route_ru = mailRoute("ruRU", 12, true), route_de = mailRoute("deDE", 12, true), route_fr = mailRoute("frFR", 12, true),
    route_es = mailRoute("esES", 12, true), route_pt = mailRoute("ptBR", 12, true), route_pl = mailRoute("plPL", 12, true),
    route_zh = mailRoute("zhCN", 12, true),
    writs = mailWrits("enUS", 5), writs_ru = mailWrits("ruRU", 5), writs_de = mailWrits("deDE", 5),
    writs_long = mailWrits("enUS", 30), writs_long_ru = mailWrits("ruRU", 30), writs_long_de = mailWrits("deDE", 30),
    panel = {
    spec = { inbox = { { sender = "Auction House", subject = "Auction successful: Linen Cloth", invoice = "seller", money = 4210 },
                       { sender = "Auction House", subject = "Auction won: Silk Cloth", invoice = "buyer", items = { 2589, 13446 } },
                       { sender = "Bob", subject = "Herbs", items = { 765, 785 }, days = 2.4 },
                       { sender = "Auction House", subject = "Auction expired: Copper Ore", items = { 2770 }, days = 25, player = false } },
             classes = { [2589] = { 7, 5 }, [765] = { 7, 9 }, [785] = { 7, 9 }, [2770] = { 7, 7 }, [13446] = { 0, 1 } } },
    open = function(ns, W)
        local icons = { [2589] = "Interface\\Icons\\INV_Fabric_Linen_01", [765] = "Interface\\Icons\\INV_Misc_Flower_02",
                        [785] = "Interface\\Icons\\INV_Misc_Flower_01", [2770] = "Interface\\Icons\\INV_Ore_Copper_01",
                        [2318] = "Interface\\Icons\\INV_Misc_LeatherScrap_03", [10940] = "Interface\\Icons\\INV_Enchant_DustStrange",
                        [774] = "Interface\\Icons\\INV_Misc_Gem_Emerald_03", [7067] = "Interface\\Icons\\INV_Stone_02",
                        [13446] = "Interface\\Icons\\INV_Potion_54" }
        C_Item.GetItemIconByID = function(id) return icons[id] end
        W.Fire("PLAYER_LOGIN"); W.Fire("MAIL_SHOW"); ns.visit.items, ns.visit.money, ns.visit.sold = 3, 26664, 26664; ns.Refresh() end,
    crop = "GulliMailPanel",
}, write = {
    spec = { friends = { "Amy", "Zed" }, guild = { "Gil" }, inbox = {},
             db = { rules = { { kind = "ore", to = "Brakka" } },
                    alts = { Realm = { Alliance = { Lirien = true, Brakka = true } } },
                    profs = { Realm = { Alliance = { Lirien = { [197] = 225, [333] = 180 }, Brakka = { [164] = 150 } } } } },
             bags = { [0] = { { id = 2589, count = 20 }, { id = 2589, count = 20 }, { id = 4306, count = 12 },
                              { id = 2770, count = 10 }, { id = 2318, count = 8 }, { id = 2318, count = 4 },
                              { id = 10940, count = 6 }, { id = 774, count = 1 } } },
             classes = { [2589] = { 7, 5 }, [4306] = { 7, 5 }, [2770] = { 7, 7 }, [2318] = { 7, 6 },
                         [10940] = { 7, 12 }, [774] = { 3, 0 } } },
    open = function(ns, W)
        local icons = { [2589] = "Interface\\Icons\\INV_Fabric_Linen_01", [4306] = "Interface\\Icons\\INV_Fabric_Silk_01", [2770] = "Interface\\Icons\\INV_Ore_Copper_01",
                        [2318] = "Interface\\Icons\\INV_Misc_LeatherScrap_03", [10940] = "Interface\\Icons\\INV_Enchant_DustStrange", [774] = "Interface\\Icons\\INV_Misc_Gem_Emerald_03",
                        [2447] = "Interface\\Icons\\INV_Misc_Flower_02", [7067] = "Interface\\Icons\\INV_Stone_02" }
        C_Item.GetItemIconByID = function(id) return icons[id] end
        W.money = 1250000
        W.Fire("PLAYER_LOGIN"); W.Fire("MAIL_SHOW"); ns.ShowTab(2)
        ns.Pick("Amy"); W.sendItems, W.sendMoney = 3, 1249970; ns.Refresh()
    end,
    crop = "GulliMailPanel",
}, settings = {
    spec = { db = { rules = { { kind = "ore", to = "Brakka" }, { kind = "elemental", to = "" } },
                    alts = { Realm = { Alliance = { Lirien = true, Brakka = true, Tovan = true } } },
                    profs = { Realm = { Alliance = { Lirien = { [197] = 225, [333] = 180 }, Brakka = { [164] = 150 }, Tovan = { [171] = 260 } } } },
                    ruleOff = { enchanting = true },
                    log = { { t = 99000, sender = "Auction House", kind = "sold", money = 42100, items = 0 },
                            { t = 98000, sender = "Bob", kind = "player", money = 0, items = 4 },
                            { t = 90000, sender = "Auction House", kind = "bought", money = 0, items = 2 } } } },
    open = function(ns)
        local icons = { [2589] = "Interface\\Icons\\INV_Fabric_Linen_01", [2770] = "Interface\\Icons\\INV_Ore_Copper_01",
                        [2447] = "Interface\\Icons\\INV_Misc_Flower_02", [7067] = "Interface\\Icons\\INV_Stone_02",
                        [10940] = "Interface\\Icons\\INV_Enchant_DustStrange" }
        C_Item.GetItemIconByID = function(id) return icons[id] end
        ns.Toggle()
    end,
}, log = {
    spec = { db = { log = { { t = 99000, sender = "Auction House", kind = "sold", money = 42100, items = 0 },
                            { t = 98000, sender = "Bob", kind = "player", money = 0, items = 4 } } } },
    open = function(ns) ns.Toggle(); ns.ShowRules(); ns.ShowLogTab() end,
} }

-- A level 33 Horde tauren in Orgrimmar, Gnomeregan chosen.
local dpIcons = { "INV_Pants_03", "INV_Weapon_Rifle_05", "INV_Chest_Chain_05", "INV_Gauntlets_04", "INV_Boots_05" }
-- The Gnomeregan boss loot by name, for the journal pages.
local DP_LOOT = { [9445] = { "Grubbis Paws", "INVTYPE_HAND", "INV_Gauntlets_04" },
    [9446] = { "Electrocutioner Leg", "INVTYPE_2HWEAPON", "INV_Mace_04" },
    [9454] = { "Acidic Walkers", "INVTYPE_FEET", "INV_Boots_05" }, [9452] = { "Hydrocane", "INVTYPE_2HWEAPON", "INV_Staff_08" },
    [9453] = { "Toxic Revenger", "INVTYPE_WEAPON", "INV_Weapon_ShortBlade_05" },
    [9447] = { "Electrocutioner Lagnut", "INVTYPE_FINGER", "INV_Jewelry_Ring_15" },
    [9448] = { "Spidertank Oilrag", "INVTYPE_WRIST", "INV_Bracer_07" },
    [9449] = { "Manual Crowd Pummeler", "INVTYPE_2HWEAPON", "INV_Hammer_05" },
    [9450] = { "Gnomebot Operating Boots", "INVTYPE_FEET", "INV_Boots_02" },
    [9492] = { "Electromagnetic Gigaflux Reactivator", "INVTYPE_HEAD", "INV_Helmet_49" },
    [9459] = { "Thermaplugg's Left Arm", "INVTYPE_2HWEAPON", "INV_Axe_09" },
    [9461] = { "Charged Gear", "INVTYPE_FINGER", "INV_Misc_Gear_01" },
    [9458] = { "Thermaplugg's Central Core", "INVTYPE_SHIELD", "INV_Shield_05" },
    [4415] = { "Schematic: Craftsman's Monocle", "", "INV_Scroll_03" },
    [9455] = { "Emissary Cuffs", "INVTYPE_WRIST", "INV_Bracer_04" },
    [9457] = { "Royal Diplomatic Scepter", "INVTYPE_WEAPON", "INV_Mace_06" } }
local dpItems = setmetatable({ [6893] = { "Workshop Key", 1, 1, "", 13, 0, "Interface\\Icons\\INV_Misc_Key_06" } },
    { __index = function(_, id)
        local l = DP_LOOT[id]
        if l then return { l[1], 3, 34, l[2], l[2] == "" and 9 or 4, id % 3, "Interface\\Icons\\" .. l[3] } end
        return { "Reward " .. id, 2, 34 + id % 4, ({ "INVTYPE_LEGS", "INVTYPE_RANGEDRIGHT", "INVTYPE_CHEST" })[id % 3 + 1],
                 id % 3 == 1 and 2 or 4, id % 3 == 1 and 3 or (id % 2 == 0 and 3 or 1),
                 "Interface\\Icons\\" .. dpIcons[id % #dpIcons + 1] }
    end })
local dpSpec = { level = 33, raceID = 6, faction = "Horde", className = "HUNTER", ammo = 320, counts = { [6893] = 1 },
    items = dpItems, active = { [2841] = true },
    objectives = { [2841] = { { text = "0/1 Rig Blueprints", finished = false },
                              { text = "Thermaplugg's Safe Combination: 1/1", finished = true } } },
    party = { { name = "Thorn", quests = { [2841] = true } } },
    areas = { [1637] = "Orgrimmar", [33] = "Stranglethorn Vale", [721] = "Gnomeregan", [1497] = "Undercity", [1] = "Dun Morogh" },
    map = { best = 1454, pos = { 0.70, 0.30 },
            maps = { [1414] = { "Kalimdor", 2 }, [1454] = { "Orgrimmar", 3, 1414 } } },
    bags = { [0] = { size = 16, slots = { [1] = { 4540, 4 } } } } }
-- Maraudon at level 48: two quests in the log whose work is inside, one chain step taken inside.
local dpMara = { level = 48, raceID = 6, faction = "Horde", className = "PRIEST", items = dpItems,
    active = { [96776] = true, [93404] = true }, done = { [7044] = true, [93594] = true },
    objectives = { [96776] = { { text = "0/1 An'she's Radiance", finished = false } },
                   [93404] = { { text = "0/1 Vial of Earth Song Water", finished = false },
                               { text = "0/1 Woodwyrd extinguished", finished = false } } },
    areas = { [1637] = "Orgrimmar", [405] = "Desolace", [215] = "Mulgore", [2100] = "Maraudon", [493] = "Moonglade",
              [16651] = "Forlorn Gardens" },
    map = { best = 1454, pos = { 0.70, 0.30 },
            maps = { [1414] = { "Kalimdor", 2 }, [1454] = { "Orgrimmar", 3, 1414 } } } }
-- Sample bosses for the journal pages (the real ones come from JournalData.lua).
local function dpBosses(ns)
    ns.Data.boss = ns.Data.boss or {}
    ns.Data.boss.GNOMER = {
        { 7361, "Grubbis", "", 32, 32, 6533, 0, { 9143 }, { { 9445, 3, 21.4 }, { 9446, 3, 18.9 } } },
        { 7079, "Viscous Fallout", "", 30, 30, 6531, 0, { 9459 }, { { 9454, 3, 34.2 }, { 9452, 3, 29.8 }, { 9453, 3, 27.1 } } },
        { 6235, "Electrocutioner 6000", "", 32, 32, 6942, 0, { 11085 }, { { 9447, 3, 31.5 }, { 9446, 3, 24.6 }, { 9448, 3, 22 } } },
        { 6229, "Crowd Pummeler 9-60", "", 32, 32, 6774, 0, { 10887 }, { { 9449, 3, 41.3 }, { 9450, 3, 37 } } },
        { 7800, "Mekgineer Thermaplugg", "Leper Gnome King", 34, 34, 6980, 0, { 10101, 11518 },
          { { 9492, 3, 18.7 }, { 9459, 3, 17.2 }, { 9461, 3, 16.4 }, { 9458, 3, 15.3 }, { 4415, 3, 4.1 } } },
        { 6228, "Dark Iron Ambassador", "", 33, 33, 6669, 1, {}, { { 9455, 3, 33.3 }, { 9457, 3, 30.6 } } },
    }
    ns.Data.zone = ns.Data.zone or {}
    ns.Data.zone.GNOMER = { { 9445, 3 }, { 9450, 3 } }
    ns.db.kills = { [7800] = 3, [7361] = 2, [7079] = 2, [6235] = 12 }
    ns.SetWish(9492, true)
end
-- The top level, for the Reals and My BiS orders of the contents.
local dp60 = { level = 60, raceID = 2, faction = "Horde", className = "WARRIOR", items = dpItems,
    active = { [4134] = true, [3907] = true }, done = { [3906] = true },
    areas = { [1637] = "Orgrimmar", [1584] = "Blackrock Depths", [1583] = "Blackrock Spire" },
    map = { best = 1454, pos = { 0.70, 0.30 },
            maps = { [1414] = { "Kalimdor", 2 }, [1454] = { "Orgrimmar", 3, 1414 } } } }
local DP_BIG = dofile("tools/preview/dploot.lua")
local dpBig = {}
for k, v in pairs(dp60) do dpBig[k] = v end
dpBig.items = setmetatable({}, { __index = function(_, id) return DP_BIG[id] or dpItems[id] end })
-- My BiS List beside the journal: the wanted items are the first drops of a few real bosses.
local function dpBis(ns)
    GulliMyBisList = { api = 1, ListName = function() return "Fury Warrior, pre-raid" end,
        Wants = function()
            local D = ns.Data
            local out, slots = {}, { "Head", "Neck", "Chest", "Hands", "Ring", "Trinket", "Main hand", "Legs", "Feet", "Waist" }
            local n = 0
            -- three items a dungeon; every third one the character has better than (worse)
            for _, key in ipairs({ "BRD", "LBRS", "UBRS", "STRATL", "STRATU", "SCHOLO", "DMW" }) do
                local got = 0
                for _, b in ipairs(D.boss[key] or {}) do
                    local drop = b[9] and b[9][1]
                    if got < 3 and drop and not out[drop[1]] and b[7] ~= 1 then
                        n = n + 1
                        got = got + 1
                        out[drop[1]] = true
                        table.insert(out, { item = drop[1], slot = "S" .. n, slotName = slots[(n - 1) % #slots + 1],
                                            rank = (n - 1) % 4 + 1, worse = n % 3 == 0 or nil })
                    end
                end
            end
            return out
        end }
end
S.dungeonprep = {
    home = { spec = dpSpec, margin = 70, open = function(ns) ns.Toggle() end },
    -- The top level: the contents by the Reals left today, two bosses already looted.
    reals = { spec = dp60, margin = 70, open = function(ns)
        ns.db.kills = { [9019] = 4, [9938] = 2, [10363] = 1 }
        ns.db.reals = { [UnitGUID("player")] = { [9938] = time() + 3600, [9033] = time() + 3600, [10363] = time() + 3600 } }
        ns.Toggle()
    end },
    -- The same with My BiS List installed: the dungeons by the wanted items they drop.
    bis = { spec = dp60, margin = 70, open = function(ns) dpBis(ns); ns.db.sort = "bis"; ns.Toggle() end },
    -- The raids' shelf of the contents (the bookmarks on the left edge), and a raid's bosses and map page.
    raids = { spec = dp60, margin = 110, open = function(ns) ns.db.shelf = "raids"; ns.Toggle() end },
    raidpage = { spec = dp60, margin = 110, open = function(ns)
        ns.db.shelf = "raids"; ns.Toggle(); ns.home, ns.selected = false, "BARROW"; ns.Refresh() end },
    raid = { spec = dp60, margin = 70, open = function(ns)
        ns.home = false; ns.selected = os.getenv("MAPKEY") or "HYJAL"; ns.Toggle()
    end },
    raidboss = { spec = dp60, margin = 70, open = function(ns)
        ns.home = false; ns.selected = "HYJAL"; ns.boss = 249790; ns.modelBoss = 249790; ns.Toggle()
    end },
    raidtactics = { spec = dp60, margin = 480, open = function(ns)
        ns.home = false; ns.selected = os.getenv("MAPKEY") or "HYJAL"; ns.Toggle(); ns.ShowTab(7)
        ns.tacBoss = tonumber(os.getenv("TACBOSS")) or 249787
        -- TACRAID=1 puts the player in a raid, so the panel of who stands where has people
        if os.getenv("TACRAID") then
            local raid = { { "Brann", "WARRIOR", "MAINTANK" }, { "Olga Stone", "WARRIOR", nil, "TANK" },
                { "Stab", "ROGUE" }, { "Slash", "WARRIOR" }, { "Holy", "PALADIN" }, { "Claw", "DRUID" },
                { "Mend", "PRIEST", nil, "HEALER" }, { "Rain", "DRUID", nil, "HEALER" }, { "Wave", "SHAMAN", nil, "HEALER" },
                { "Frost", "MAGE" }, { "Fire", "MAGE" }, { "Dot", "WARLOCK" }, { "Bow", "HUNTER" }, { "Gun", "HUNTER" },
                { "Shade", "PRIEST" }, { "Tester", "HUNTER" } }
            IsInRaid = function() return true end
            IsInGroup = function() return true end
            GetNumGroupMembers = function() return #raid end
            GetRaidRosterInfo = function(i)
                local m = raid[i]
                if m then return m[1], 0, 1, 60, m[2], m[2], "", true, false, m[3] or "NONE", false, m[4] or "NONE" end
            end
            RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, ROGUE = { r = 1, g = 0.96, b = 0.41 },
                PALADIN = { r = 0.96, g = 0.55, b = 0.73 }, DRUID = { r = 1, g = 0.49, b = 0.04 }, PRIEST = { r = 1, g = 1, b = 1 },
                SHAMAN = { r = 0, g = 0.44, b = 0.87 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 },
                WARLOCK = { r = 0.53, g = 0.53, b = 0.93 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }
            UIParent.GetRight = function() return 4000 end -- room beside the journal, as on a wide screen
            if os.getenv("TACMOVE") then ns.AssignMove(ns.tacBoss, "Fire", "m") end
        end
        -- TACOPEN=1 unfolds the tanks' and the healers' parts
        if os.getenv("TACOPEN") then ns.SetTacticOpen("tank", true); ns.SetTacticOpen("heal", true) end
        ns.Refresh()
        -- TACPICK=<name> picks a player in the panel, as the first click does
        if os.getenv("TACPICK") then ns.AssignState().pick = os.getenv("TACPICK"); ns.Refresh() end
    end },
    raidmap = { spec = dp60, open = function(ns) ns.home = false; ns.selected = "ONYXIA"; ns.Toggle(); ns.ShowTab(5) end },
    homeinside = { spec = dp60, margin = 70, open = function(ns)
        IsInInstance = function() return true, "party" end
        GetInstanceInfo = function() return "Stratholme" end
        ns.Toggle(); ns.home = true; ns.Refresh()
    end },
    book = { spec = dp60, margin = 70, open = function(ns) ns.home = false; ns.selected = "BRD"; ns.Toggle() end },
    default = { spec = dpSpec, open = function(ns) dpBosses(ns); ns.home = false; ns.selected = "GNOMER"; ns.Toggle() end },
    boss = { spec = dpSpec, margin = 70, open = function(ns) dpBosses(ns); ns.home = false; ns.selected = "GNOMER"; ns.boss = 7800; ns.modelBoss = 7800; ns.Toggle() end },
    -- A group of bosses: one row with a strip of faces (the Ring of Law, the temple's trolls).
    group = { spec = dp60, margin = 70, open = function(ns)
        ns.NoteReal(9029); ns.NoteReal(9019)
        ns.home = false; ns.selected = os.getenv("MAPKEY") or "BRD"; ns.Toggle()
    end },
    -- A run under way: the first bosses dead (skulls in the list and the header), one Real taken.
    run = { spec = dp60, margin = 70, open = function(ns)
        local key = os.getenv("MAPKEY") or "STRATL"
        local list = ns.Bosses(key)
        for i = 1, 3 do if list[i] then ns.NoteRunKill(list[i].npc) end end
        if list[1] then ns.NoteReal(list[1].npc); ns.db.kills = { [list[1].npc] = 7 } end
        ns.home = false; ns.selected = key; ns.boss = list[1] and list[1].npc; ns.Toggle()
    end },
    wings = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "SM"; ns.Toggle() end },
    loot = { spec = dpSpec, open = function(ns) dpBosses(ns); ns.home = false; ns.selected = "GNOMER"; ns.Toggle(); ns.ShowTab(2) end },
    lootmine = { spec = dpSpec, open = function(ns) dpBosses(ns); ns.home = false; ns.selected = "GNOMER"; ns.lootFilter = "mine"; ns.Toggle(); ns.ShowTab(2) end },
    -- Dire Maul North: the Gordok Tribute's loot apart, with how the chest is opened.
    lootchest = { spec = dp60, open = function(ns) ns.home = false; ns.selected = "DMN"; ns.lootFilter = "chest"; ns.Toggle(); ns.ShowTab(2) end },
    -- The dense Loot page on real loot: Blackrock Depths' mobs by kind and boss by boss for a
    -- warrior, Barrow Deeps' recipes a block per profession.
    lootbrd = { spec = dpBig, open = function(ns) ns.home = false; ns.selected = "BRD"; ns.lootFilter = "mobs"; ns.Toggle(); ns.ShowTab(2) end },
    lootbrdmine = { spec = dpBig, open = function(ns) ns.NoteRunKill(9025); ns.home = false; ns.selected = "BRD"; ns.lootFilter = "mine"; ns.Toggle(); ns.ShowTab(2) end },
    lootbarrow = { spec = dpBig, open = function(ns) ns.home = false; ns.selected = "BARROW"; ns.lootFilter = "mobs"; ns.Toggle(); ns.ShowTab(2) end },
    quests = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "GNOMER"; ns.Toggle(); ns.ShowTab(3) end },
    settings = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "GNOMER"; ns.Toggle(); ns.ShowTab(6) end },
    -- The Deadmines map: Rhahk'Zor killed, Sneed's Shredder skipped, Gilnid killed, Mr. Smite next.
    map = { spec = dpSpec, open = function(ns)
        ns.NoteRunKill(644); ns.NoteRunKill(1763)
        ns.home = false; ns.selected = "DM"; ns.Toggle(); ns.ShowTab(5); ns.mapFloor = 1; ns.Refresh()
    end },
    -- The player's arrow in the Deadmines, looking north-east.
    maparrow = { spec = dpSpec, open = function(ns)
        ns.CanLocate = function() return true end
        ns.LocateFloor = function() return 1, true, 0 end
        ns.PlayerOnFloor = function() return 0.5, 0.45, math.rad(-45) end
        ns.home = false; ns.selected = "DM"; ns.Toggle(); ns.ShowTab(5); ns.Refresh(); ns.MapPlaceMe()
    end },
    -- Rhahk'Zor killed, Sneed's Shredder next.
    mapnext = { spec = dpSpec, open = function(ns)
        ns.NoteRunKill(644)
        ns.home = false; ns.selected = "DM"; ns.Toggle(); ns.ShowTab(5); ns.mapFloor = 1; ns.Refresh()
    end },
    -- Mr. Smite picked in the strip: floor 2, the map closer on him.
    mappick = { spec = dpSpec, open = function(ns)
        ns.NoteRunKill(644); ns.NoteRunKill(1763)
        ns.home = false; ns.selected = "DM"; ns.Toggle(); ns.ShowTab(5); ns.mapFloor = 1; ns.Refresh()
        ns.MapClick(ns.MapView("DM"), 646); ns.Refresh()
    end },
    -- Any dungeon's map, nothing killed: MAPKEY=RFC MAPFLOOR=1 (the Deadmines' floor 1 without them).
    mapof = { spec = dpSpec, open = function(ns)
        local key = os.getenv("MAPKEY") or "DM"
        ns.home = false; ns.selected = key; ns.Toggle(); ns.ShowTab(5)
        ns.mapFloor = tonumber(os.getenv("MAPFLOOR") or "1"); ns.Refresh()
    end },
    -- The wing picker of the map: inside Stratholme's living side, the undead side looked at.
    mapwing = { spec = { level = 60, raceID = 1, className = "WARRIOR", instance = "party" }, open = function(ns)
        GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
        ns.db.runTracker = false
        ns.RunEnter()
        ns.NoteRunKill(ns.Data.boss.STRATL[1][1])
        ns.home = false; ns.selected = os.getenv("MAPKEY") or "STRATU"; ns.Toggle(); ns.ShowTab(5); ns.Refresh()
    end },
    map2 = { spec = dpSpec, open = function(ns)
        ns.NoteRunKill(644); ns.NoteRunKill(1763)
        ns.home = false; ns.selected = "DM"; ns.Toggle(); ns.ShowTab(5); ns.mapFloor = 2; ns.Refresh()
    end },
    chains = { spec = { level = 54, raceID = 2, faction = "Horde", className = "WARRIOR",
                        done = { [3906] = true, [3981] = true }, active = { [3982] = true, [3907] = true, [4134] = true } },
               open = function(ns) ns.home = false; ns.selected = "BRD"; ns.Toggle(); ns.ShowTab(4) end },
    real = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "THANES"; ns.Toggle() end },
    levels = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "SM"; ns.Toggle() end },
    empty = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "DALARAN"; ns.Toggle() end },
    quest = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "GNOMER"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(2841) end },
    -- A quest with many rewards: the left column scrolls instead of running over the buttons.
    rewards = { spec = dpSpec, open = function(ns)
        ns.Data.reward = ns.Data.reward or {}
        ns.Data.reward[2841] = { 9492, 9445, 9450, 6893, 9446, 9447 }
        ns.home = false; ns.selected = "GNOMER"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(2841)
    end },
    forever = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "DROWNED"; ns.Toggle(); ns.ShowTab(3) end },
    scholo = { spec = { level = 58, raceID = 2, faction = "Horde", className = "WARRIOR", areas = { [28] = "Western Plaguelands", [85] = "Tirisfal Glades" } },
               open = function(ns) ns.home = false; ns.selected = "SCHOLO"; ns.Toggle(); ns.ShowTab(3) end },
    -- The tier 0.5 set at the top level, folded and open; a class quest of the Sunken Temple.
    set = { spec = { level = 60, raceID = 1, faction = "Alliance", className = "WARRIOR", classID = 1 },
            open = function(ns) ns.home = false; ns.selected = "STRATU"; ns.Toggle(); ns.ShowTab(3) end },
    setopen = { spec = { level = 60, raceID = 1, faction = "Alliance", className = "WARRIOR", classID = 1 },
            open = function(ns)
                -- The levelling chains done, so the open set shows on the first screen.
                local done, was = {}, C_QuestLog.IsQuestFlaggedCompleted
                for _, id in ipairs(ns.Data.main.STRATU) do done[id] = true end
                C_QuestLog.IsQuestFlaggedCompleted = function(id) return done[id] or was(id) end
                ns.home = false; ns.selected = "STRATU"; ns.showSet = true; ns.Toggle(); ns.ShowTab(3)
            end },
    classquest = { spec = { level = 52, raceID = 1, faction = "Alliance", className = "WARRIOR", classID = 1 },
            open = function(ns) ns.home = false; ns.selected = "ST"; ns.Toggle(); ns.ShowTab(3) end },
    chain = { spec = dpSpec, open = function(ns) ns.home = false; ns.selected = "DROWNED"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(95775) end },
    -- A single quest with no chain and no rewards, done inside the dungeon: the way takes the page.
    inside = { spec = dpMara, open = function(ns) ns.home = false; ns.selected = "MARA"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(96776) end },
    -- A chain whose step is taken and handed in inside the dungeon.
    outside = { spec = dpMara, open = function(ns) ns.home = false; ns.selected = "MARA"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(93601, 93404) end },
    wowhead = { spec = dpMara, open = function(ns) ns.home = false; ns.selected = "MARA"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(7046)
                    local d = ns.DetailFrame(); d.link:GetScript("OnClick")(d.link) end },
    -- Alcaz Prison: guide tips on every stage, the quest item, the boss row and the summary.
    alcaz = { spec = { level = 50, raceID = 2, faction = "Horde", className = "WARRIOR", active = { [96335] = true },
                       objectives = { [96335] = { { text = "Ornate Shackle Key: 0/1", finished = false } } } },
              open = function(ns) ns.home = false; ns.selected = "ALCAZ"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(96335) end },
    -- Blackrock Depths' Ever After: a long tip on its first stage, shown whole.
    everafter = { spec = { level = 54, raceID = 2, faction = "Horde", className = "WARRIOR" },
              open = function(ns) ns.home = false; ns.selected = "BRD"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(82062) end },
    alcaztake = { spec = { level = 50, raceID = 2, faction = "Horde", className = "WARRIOR" },
              open = function(ns) ns.home = false; ns.selected = "ALCAZ"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(96335) end },
    insidechain = { spec = dpMara, open = function(ns) ns.home = false; ns.selected = "MARA"; ns.Toggle(); ns.ShowTab(3); ns.OpenQuest(7046) end },
    insidelist = { spec = dpMara, open = function(ns) ns.home = false; ns.selected = "MARA"; ns.Toggle(); ns.ShowTab(3) end },
    insidetracker = { spec = dpMara, crop = "GulliDungeonPrepTrackerStage",
                before = function()
                    local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                    stage:SetSize(360, 460)
                    stage:SetPoint("CENTER")
                    local bg = stage:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints()
                    bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                end,
                open = function(ns)
                    ns.db.trackerPoint = { "CENTER", "CENTER", 0, 0 }
                    ns.ShowTracker("MARA")
                end },
    -- The run tracker inside a dungeon: coins, experience, the bosses as circles, two dead,
    -- My BiS List's counts on two of them, the rares under them.
    runtracker = { spec = { level = tonumber(os.getenv("RUNLEVEL")) or 58, raceID = 1, className = "WARRIOR", instance = "party" },
                crop = "GulliDungeonPrepTrackerStage",
                before = function()
                    local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                    stage:SetSize(320, 400)
                    stage:SetPoint("CENTER")
                    local bg = stage:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints()
                    bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                end,
                open = function(ns)
                    local key = os.getenv("MAPKEY") or "STRATL"
                    local name = ({ STRATL = "Stratholme", STRATU = "Stratholme", BRD = "Blackrock Depths",
                        DMN = "Dire Maul", DME = "Dire Maul", DMW = "Dire Maul", LBRS = "Blackrock Spire",
                        UBRS = "Blackrock Spire" })[key] or key
                    local id = ({ ["Dire Maul"] = 429, ["Blackrock Spire"] = 229 })[name] or 329
                    GetInstanceInfo = function() return name, "party", 1, "", 5, 0, false, id end
                    UnitXPMax = function() return 150000 end
                    local rows = ns.Data.boss[key]
                    GulliMyBisList = { api = 1, Wants = function()
                        local out = {}
                        for _, i in ipairs({ 3, 3, 4 }) do
                            local l = rows[i] and rows[i][9] and rows[i][9][#out + 1]
                            if l then out[#out + 1] = { item = l[1], slot = "HEAD", slotName = "Head", rank = #out + 1 } end
                        end
                        return out
                    end }
                    ns.db.runPoint = { "CENTER", "CENTER", 0, 0 }
                    ns.RunEnter()
                    if not os.getenv("RUNGUESS") then
                        ns.NoteRunKill(rows[1][1]); ns.NoteRunKill(rows[2][1])
                    end
                    ns.db.runStat.money, ns.db.runStat.xp, ns.db.runStat.at = 184250, 41800, time() - 24 * 60
                    -- RUNSTEP=1: a wing picked by the arrows (the line under the name says so)
                    for _ = 1, tonumber(os.getenv("RUNSTEP") or "0") do ns.StepWing(1) end
                    ns.RefreshRun(true)
                end },
    -- The run tracker inside a raid: the id, the strip, the raid's parts and the note of the
    -- player's role. RAIDFIGHT=<npc> pulls that boss, RAIDROLE=tank|heal|dps picks the role,
    -- RAIDFOLD=1 folds the note, RAIDDEAD=<n> kills the first n bosses (3 at first), RAIDPICK=<n> picks the n-th boss as the next one.
    raidtracker = { spec = { level = 60, raceID = 1, className = "PRIEST", instance = "raid" },
                crop = "GulliDungeonPrepTrackerStage",
                before = function()
                    local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                    stage:SetSize(320, 760)
                    stage:SetPoint("CENTER")
                    local bg = stage:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints()
                    bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                end,
                open = function(ns)
                    local key = os.getenv("MAPKEY") or "HYJAL"
                    local name = ({ HYJAL = "Hyjal Summit", BARROW = "Barrow Deeps", ONYXIA = "Onyxia's Lair" })[key] or key
                    GetInstanceInfo = function() return name, "raid", 0, "", 20, 0, false, 9001 end
                    C_DateAndTime = C_DateAndTime or {}
                    C_DateAndTime.GetSecondsUntilWeeklyReset = function() return 3 * 86400 + 5 * 3600 end
                    ns.db.runPoint = { "TOP", "CENTER", 0, 350 }
                    ns.RunEnter()
                    local rows = ns.Data.boss[key]
                    for i = 1, tonumber(os.getenv("RAIDDEAD") or "3") do
                        if rows[i] then ns.NoteRunKill(rows[i][1]) end
                    end
                    ns.db.runStat.money, ns.db.runStat.at = 184250, time() - 84 * 60
                    ns.noteRole = os.getenv("RAIDROLE") or "heal"
                    if os.getenv("RAIDFOLD") then ns.db.runNote = false end
                    local fight = tonumber(os.getenv("RAIDFIGHT") or "")
                    if fight then ns.runFight = { npc = fight, at = time() } end
                    local pick = tonumber(os.getenv("RAIDPICK") or "")
                    if pick and rows[pick] then ns.PickNext(key, rows[pick][1]) end
                    local high = tonumber(os.getenv("RAIDH") or "")
                    if high then ns.db.runHeight = high end
                    ns.RefreshRun(true)
                    local down = tonumber(os.getenv("RAIDSCROLL") or "")
                    if down then for _ = 1, down do ns.RunScroll(1) end end
                end },
    -- The tracker of Lead me on its own, on a dark stand-in screen.
    tracker = { spec = dpSpec, crop = "GulliDungeonPrepTrackerStage",
                before = function()
                    local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                    stage:SetSize(360, 420)
                    stage:SetPoint("CENTER")
                    local bg = stage:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints()
                    bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                end,
                open = function(ns)
                    ns.db.trackerPoint = { "CENTER", "CENTER", 0, 0 }
                    ns.ShowTracker("GNOMER")
                end },    -- The tracker on the Drowned City, with one chain's steps in the card beside it.
    -- Blackrock Depths for the Horde: sections, a long list, and a chain that forks in its card.
    trackbrd = { spec = { level = 54, raceID = 2, faction = "Horde", className = "WARRIOR",
                          active = { [4134] = true } },
                 crop = "GulliDungeonPrepTrackerStage",
                 before = function()
                     local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                     stage:SetSize(700, 620)
                     stage:SetPoint("CENTER")
                     local bg = stage:CreateTexture(nil, "BACKGROUND")
                     bg:SetAllPoints()
                     bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                 end,
                 open = function(ns)
                     ns.db.trackerPoint = { "CENTER", "CENTER", 170, 0 }
                     ns.ShowTracker("BRD")
                     for _, it in ipairs(ns.TrackerItems("BRD", 54)) do
                         if it.fork then ns.ToggleTracked(it.key) break end
                     end
                 end },
    -- The same tracker scrolled by three notches of the wheel, no chain card.
    trackscroll = { spec = { level = 54, raceID = 2, faction = "Horde", className = "WARRIOR",
                             active = { [4134] = true } },
                    crop = "GulliDungeonPrepTrackerStage",
                    before = function()
                        local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                        stage:SetSize(420, 620)
                        stage:SetPoint("CENTER")
                        local bg = stage:CreateTexture(nil, "BACKGROUND")
                        bg:SetAllPoints()
                        bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                    end,
                    open = function(ns)
                        ns.db.trackerPoint = { "CENTER", "CENTER", 0, 0 }
                        ns.ShowTracker("BRD")
                        ns.TrackerScroll(3)
                    end },
    -- A side quest behind a quest in the log waits in Later ("After: ...").
    tracklater = { spec = { level = 54, raceID = 2, faction = "Horde", className = "WARRIOR",
                            active = { [3906] = true } },
                   crop = "GulliDungeonPrepTrackerStage",
                   before = function()
                       local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                       stage:SetSize(420, 620)
                       stage:SetPoint("CENTER")
                       local bg = stage:CreateTexture(nil, "BACKGROUND")
                       bg:SetAllPoints()
                       bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                   end,
                   open = function(ns)
                       ns.db.trackerPoint = { "CENTER", "CENTER", 0, 0 }
                       ns.ShowTracker("BRD")
                       ns.TrackerGoTo("later")
                   end },
    trackchain = { spec = { level = 40, raceID = 2, faction = "Horde", className = "WARRIOR",
                            areas = { [33] = "Stranglethorn Vale" }, done = { [629] = true }, active = { [95748] = true } },
                   crop = "GulliDungeonPrepTrackerStage",
                   before = function()
                       local stage = CreateFrame("Frame", "GulliDungeonPrepTrackerStage", UIParent)
                       stage:SetSize(680, 420)
                       stage:SetPoint("CENTER")
                       local bg = stage:CreateTexture(nil, "BACKGROUND")
                       bg:SetAllPoints()
                       bg:SetColorTexture(0.16, 0.2, 0.16, 1)
                   end,
                   open = function(ns)
                       ns.db.trackerPoint = { "CENTER", "CENTER", 160, 0 }
                       ns.ShowTracker("DROWNED")
                       for _, it in ipairs(ns.TrackerItems("DROWNED", 40)) do
                           if it.steps then ns.ToggleTracked(it.key) break end
                       end
                   end },
}

-- Spell icons by id for the Reminders previews (the fake client has none).
local REM_ICONS = { [1243] = "Interface\\Icons\\Spell_Holy_WordFortitude", [588] = "Interface\\Icons\\Spell_Holy_InnerFire",
    [14752] = "Interface\\Icons\\Spell_Holy_DivineSpirit", [976] = "Interface\\Icons\\Spell_Shadow_AntiShadow",
    [13165] = "Interface\\Icons\\Spell_Nature_RavenForm", [19506] = "Interface\\Icons\\Ability_TrueShot",
    [883] = "Interface\\Icons\\Ability_Hunter_BeastCall", [324] = "Interface\\Icons\\Spell_Nature_LightningShield" }
-- Items and imbues of the class supplies, with their names, for the same previews.
local REM_ITEMS = { [2892] = { "Deadly Poison", "Interface\\Icons\\Ability_Rogue_DualWeild" },
    [6949] = { "Instant Poison II", "Interface\\Icons\\Ability_Poisons" },
    [13928] = { "Grilled Squid", "Interface\\Icons\\INV_Misc_Fish_13" },
    [13457] = { "Greater Fire Protection Potion", "Interface\\Icons\\INV_Potion_24" },
    [13510] = { "Flask of the Titans", "Interface\\Icons\\INV_Potion_62" },
    [12404] = { "Dense Sharpening Stone", "Interface\\Icons\\INV_Stone_SharpeningStone_05" },
    [12643] = { "Dense Weightstone", "Interface\\Icons\\INV_Stone_WeightStone_05" },
    [20750] = { "Wizard Oil", "Interface\\Icons\\INV_Potion_105" } }
local REM_SPELLS = { [8232] = { "Windfury Weapon", "Interface\\Icons\\Spell_Nature_Cyclone" },
    [8024] = { "Flametongue Weapon", "Interface\\Icons\\Spell_Fire_FlameTounge" },
    [8017] = { "Rockbiter Weapon", "Interface\\Icons\\Spell_Nature_RockBiter" },
    [3552] = { "Conjure Mana Jade", "Interface\\Icons\\INV_Misc_Gem_Emerald_02" },
    [759] = { "Conjure Mana Agate", "Interface\\Icons\\INV_Misc_Gem_Emerald_01" },
    [1459] = { "Arcane Intellect", "Interface\\Icons\\Spell_Holy_MagicalSentry" },
    [168] = { "Frost Armor", "Interface\\Icons\\Spell_Frost_FrostArmor02" },
    [324] = { "Lightning Shield", "Interface\\Icons\\Spell_Nature_LightningShield" },
    -- a hunter's pet skills (rank 1 spells) and Beast Training
    [17253] = { "Bite", "Interface\\Icons\\Ability_Racial_Cannibalize" },
    [16827] = { "Claw", "Interface\\Icons\\Ability_Druid_Rake" },
    [2649] = { "Growl", "Interface\\Icons\\Ability_Physical_Taunt" },
    [1742] = { "Cower", "Interface\\Icons\\Ability_Druid_Cower" },
    [23099] = { "Dash", "Interface\\Icons\\Ability_Druid_Dash" },
    [5149] = { "Beast Training", "Interface\\Icons\\Ability_Hunter_BeastCall02" } }
local REM_AREAS = { [45] = "Arathi Highlands", [1519] = "Stormwind City", [3] = "Badlands", [16591] = "Riverglades",
    [400] = "Thousand Needles", [15] = "Dustwallow Marsh" }
local function remIcons()
    C_Spell.GetSpellTexture = function(id) return REM_ICONS[id] or (REM_SPELLS[id] or {})[2] end
    C_Spell.GetSpellName = function(id) return (REM_SPELLS[id] or {})[1] or ("Spell" .. id) end
    C_Item.GetItemIconByID = function(id) return (REM_ITEMS[id] or {})[2] end
    C_Item.GetItemNameByID = function(id) return (REM_ITEMS[id] or {})[1] or ("Item" .. id) end
    C_Map.GetAreaInfo = function(id) return REM_AREAS[id] or ("Area " .. id) end
end
-- The panel on a dark stand-in screen, with room for its names.
local function remStage(W)
    remIcons()
    local stage = CreateFrame("Frame", "GulliRemindersStage", UIParent)
    stage:SetSize(460, 260)
    stage:SetPoint("CENTER")
    local bg = stage:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.16, 0.2, 0.16, 1)
end
S.reminders = {
    -- The panel goes to a corner, out of the window's picture.
    default = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, auras = { "Spell1243" },
                         left = { Spell1243 = 140 }, db = { point = { "BOTTOMLEFT", 0, 0 } } }, before = remIcons },
    panel = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, auras = { "Spell1243" },
                       left = { Spell1243 = 140 } },
              before = remStage, open = function(ns) ns.db.point = { "CENTER", 0, 20 }; ns.Refresh() end,
              crop = "GulliRemindersStage" },
    -- With Gulli Buff Advisor a Kit tab joins: its switch, what of it, the items switched off.
    kit = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, auras = { "Spell1243" }, left = { Spell1243 = 140 },
                     db = { point = { "BOTTOMLEFT", 0, 0 }, kitOff = { boss = true }, places = { kit = { pvp = true } },
                            kitItemOff = { [13457] = true, [13510] = true } } },
            before = function(W, ...)
                GulliBuffAdvisor = { api = 1, Missing = function() return {} end }
                return remIcons(W, ...)
            end,
            open = function(ns) ns.Toggle(); ns.ShowTab("kit") end },
    -- The one table of what is reminded where, with the kit's row while Buff Advisor is there.
    where = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, auras = { "Spell1243" }, left = { Spell1243 = 140 },
                       db = { point = { "BOTTOMLEFT", 0, 0 } } },
              before = function(W, ...)
                  GulliBuffAdvisor = { api = 1, Missing = function() return {} end }
                  return remIcons(W, ...)
              end,
              open = function(ns) ns.Toggle(); ns.ShowTab("where") end },
    items = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, items = { [13928] = 3 },
                       db = { point = { "BOTTOMLEFT", 0, 0 }, food = true, foodItem = 13928 } },
              before = remIcons, open = function(ns) ns.Toggle(); ns.ShowTab("items") end },
    checks = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, db = { point = { "BOTTOMLEFT", 0, 0 } } },
               before = remIcons, open = function(ns) ns.Toggle(); ns.ShowTab("checks") end },
    look = { spec = { class = "PRIEST", known = { 1243, 588, 976 }, db = { point = { "BOTTOMLEFT", 0, 0 } } },
             before = remIcons, open = function(ns) ns.Toggle(); ns.ShowTab("look") end },
    -- A row with captions: each short caption sits under its own icon.
    captions = { spec = { class = "ROGUE", level = 30, items = { [6949] = 5, [13928] = 3 }, offHand = 50,
                          weapon = { false, 0, false, 0 }, db = { labels = true, food = true, foodItem = 13928 } },
                 before = remStage, open = function(ns) ns.db.point = { "CENTER", 0, 20 }; ns.Refresh() end,
                 crop = "GulliRemindersStage" },
    unlocked = { spec = { class = "HUNTER", known = { 13165, 19506, 883 }, auras = { "Spell13165" }, ammo = 120,
                          db = { vertical = true } },
                 before = remStage, open = function(ns) ns.db.point = { "CENTER", -60, 0 }; ns.Move(true) end,
                 crop = "GulliRemindersStage" },
    -- A hunter with a level 32 pet in Arathi: a rank to teach, a beast in this zone, a pet
    -- trainer elsewhere and the ranks that wait for a pet level.
    hunter = { spec = { class = "HUNTER", known = { 13165, 19506, 883, 5149 }, ammo = 120, level = 40,
                        pet = true, petLevel = 32, mapId = 1417, parents = { [1417] = 1415 },
                        petSpells = { { spellID = 17256, name = "Bite", subName = "Rank 3" },
                                      { spellID = 16830, name = "Claw", subName = "Rank 4" },
                                      { spellID = 14917, name = "Growl", subName = "Rank 3" },
                                      { spellID = 1754, name = "Cower", subName = "Rank 3" },
                                      { spellID = 23099, name = "Dash", subName = "Rank 1" } },
                        cdb = { petKnown = { [16827] = { [5] = true } } },
                        db = { point = { "BOTTOMLEFT", 0, 0 } } }, before = remIcons },
    -- Class supplies: the picks show the item or imbue a click uses.
    rogue = { spec = { class = "ROGUE", items = { [6949] = 5, [2892] = 5, [13928] = 3 }, offHand = 50,
                       db = { point = { "BOTTOMLEFT", 0, 0 }, foodItem = 13928, classes = { ROGUE = { main = 2892 } } } },
              before = remIcons },
    warrior = { spec = { class = "WARRIOR", items = { [12404] = 5, [12643] = 5 }, mainHand = 70, offHand = 71,
                         sub = { [70] = 7, [71] = 4 }, db = { point = { "BOTTOMLEFT", 0, 0 }, classes = { WARRIOR = { weapon = true } } } },
                before = remIcons },
    shaman = { spec = { class = "SHAMAN", known = { 324, 8017, 8024, 8232 }, db = { point = { "BOTTOMLEFT", 0, 0 } } },
               before = remIcons },
    mage = { spec = { class = "MAGE", known = { 1459, 168, 759, 3552 }, items = { [20750] = 2 },
                      db = { point = { "BOTTOMLEFT", 0, 0 } } }, before = remIcons },
    -- A hunter's hawk bar: two hawks, one about to fly off.
    hawks = { spec = { class = "HUNTER", known = { 1293241 }, db = { hawks = true, point = { "BOTTOMLEFT", 0, 0 } } },
              open = function(ns, W)
                  C_Spell.GetSpellTexture = function() return "Interface\\Icons\\Ability_Hunter_Pet_Owl" end
                  W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1293241)
                  W.now = W.now + 14
                  W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b", 1293241)
                  W.now = W.now + 2
                  ns.RefreshHawks()
              end, crop = "GulliRemindersHawks", margin = 12 },
}

S.autoquest = {
    default = { spec = { db = { session = { taken = 12, done = 9, clicks = 63 } } } },
    rules = { spec = {}, open = function(ns) ns.ShowTab(2) end },
    -- The quest mob button with its rows: the first mob has a quest item to use on it.
    mobs = { spec = { qlog = { { title = "Elwynn Forest", isHeader = true },
                 { questID = 9900001, obj = { { type = "monster", text = "Raptor of the Northern Hills slain: 2/8" } } },
                 { questID = 9900002, obj = { { type = "monster", text = "Young Wolf slain: 10/12" } } } } },
             open = function(ns)
                 GetQuestLogSpecialItemInfo = function(i) if i == 2 then return "|Hitem:5868::|h[Net]|h" end end
                 C_Item.GetItemCount = function() return 1 end
                 C_Item.ItemHasRange = function() return true end
                 C_Item.GetItemIconByID = function() return "Interface\\Icons\\INV_Misc_Net_01" end
                 ns.SetTargetButton(true)
             end, crop = "GulliAutoQuestTargetFrame", margin = 170 },
    ignored = { spec = { db = { ignoreNpc = { [500] = "Marshal Dughan" }, ignoreQuest = { [7] = "Kobold Camp Cleanup" } } },
                open = function(ns) ns.ShowTab(3) end },
}

S.instancelimit = { default = { spec = { name = "Gulliby" },
    open = function(ns, W)
        local now = W.now
        ns.db.entries = {
            { t = now - 3000, name = "The Deadmines", char = "Gulliby", class = "MAGE", out = now - 1500, secs = 1500, xp = 4200, money = 13250, kills = 41 },
            { t = now - 1200, name = "Wailing Caverns", char = "Gulliby", class = "MAGE", out = now - 200, secs = 1000, xp = 3100, money = 870, kills = 28 },
            { t = now - 900, name = "Shadowfang Keep", char = "Thorn", class = "WARRIOR", out = now - 100, secs = 800, xp = 2500, kills = 30 },
            { t = now - 60, name = "Blackfathom Deeps", char = "Gulliby", class = "MAGE" },
        }
        ns.group = { Bob = { leftHour = 1, wait = 0, t = now }, Fernard = { leftHour = 4, wait = 0, t = now } }
        ns.Toggle()
    end,
}, runs = { spec = { name = "Gulliby" },
    open = function(ns, W)
        local now = W.now
        local function b(n, t0, s) return { n = n, at = t0 + s } end
        local t1, t2, t3, t4 = now - 90000, now - 7000, now - 3000, now - 400
        ns.db.entries = {
            { t = t1, name = "The Deadmines", char = "Gulliby", class = "MAGE", out = t1 + 1980, secs = 1980, xp = 5100, money = 15400, kills = 48,
              bosses = { b("Rhahk'Zor", t1, 260), b("Sneed", t1, 640), b("Gilnid", t1, 900), b("Mr. Smite", t1, 1400), b("Captain Greenskin", t1, 1600), b("Edwin VanCleef", t1, 1930) },
              died = { t1 + 700 }, drops = { { id = 5196, q = 3, at = t1 + 1400 } } },
            { t = t2, name = "The Deadmines", char = "Gulliby", class = "MAGE", out = t2 + 1560, secs = 1560, xp = 4800, money = 13250, kills = 44,
              bosses = { b("Rhahk'Zor", t2, 230), b("Sneed", t2, 590), b("Gilnid", t2, 860), b("Mr. Smite", t2, 1210), b("Captain Greenskin", t2, 1350), b("Edwin VanCleef", t2, 1520) },
              drops = { { id = 872, q = 4, at = t2 + 1500 }, { id = 5191, q = 3, at = t2 + 1510 } } },
            { t = t3, name = "Wailing Caverns", char = "Gulliby", class = "MAGE", out = t3 + 2200, secs = 2200, xp = 6100, money = 8700, kills = 61,
              bosses = { b("Lady Anacondra", t3, 420), b("Lord Cobrahn", t3, 900) }, died = { t3 + 500, t3 + 1500 } },
            { t = t4, name = "The Deadmines", char = "Gulliby", class = "MAGE", bosses = { b("Rhahk'Zor", t4, 250) } },
        }
        ns.ShowPage(2)
    end,
}, dungeon = { spec = { name = "Gulliby" },
    open = function(ns, W)
        S.instancelimit.runs.open(ns, W)
        ns.SetRunFilter("The Deadmines")
    end,
}, settings = { open = function(ns) ns.ShowPage(3) end } }

local RESTOCK_SPEC = { level = 42, class = "MAGE", money = 254000,
    bags = { [17031] = 3, [17032] = 8, [17020] = 34, [1708] = 12, [4599] = 30, [8766] = 0 },
    bank = { [17020] = 40, [17031] = 10 },
    items = { [17031] = { stack = 20, classID = 5 }, [17032] = { stack = 20, classID = 5 },
              [17020] = { stack = 20, classID = 5 }, [4599] = { stack = 20, classID = 0 } },
    vendor = { { 17031, 1000 }, { 17032, 2000 }, { 17020, 1000 }, { 1708, 200, 5 }, { 1645, 400, 5 }, { 3927, 500, 5 },
               { 8766, 800, 5 } },
    char = { sets = { Main = { [17031] = 10, [17032] = 10, [17020] = 40, ["best:water"] = 40, [4599] = 20 },
                      Raid = { [17020] = 60 } }, set = "Main" } }
-- Real names and pictures in place of the fake client's "Item<id>".
local RESTOCK_ITEMS = { [17020] = { "Arcane Powder", "INV_Misc_Dust_01" }, [17031] = { "Rune of Teleportation", "INV_Misc_Rune_06" },
    [17032] = { "Rune of Portals", "INV_Misc_Rune_04" }, [1708] = { "Sweet Nectar", "INV_Drink_12" },
    [1645] = { "Moonberry Juice", "INV_Drink_02" }, [8766] = { "Morning Glory Dew", "INV_Drink_18" },
    [4599] = { "Cured Ham Steak", "INV_Misc_Food_13" }, [3927] = { "Fine Aged Cheddar", "INV_Misc_Food_37" } }
local function restockNames()
    local info, sold = C_Item.GetItemInfo, C_MerchantFrame and C_MerchantFrame.GetItemInfo
    local function named(id) return RESTOCK_ITEMS[id] and RESTOCK_ITEMS[id][1] end
    C_Item.GetItemNameByID = function(id) return named(id) or ("Item" .. id) end
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (RESTOCK_ITEMS[id] and RESTOCK_ITEMS[id][2] or "INV_Misc_Bag_10") end
    C_Item.GetItemInfo = function(id) return named(id) or info(id), select(2, info(id)) end
end
S.restock = { default = { spec = RESTOCK_SPEC, before = restockNames, open = function(ns) ns.Toggle() end },
    vendor = { spec = RESTOCK_SPEC, before = restockNames, open = function(ns) ns.atVendor = true; ns.Toggle(); ns.ShowTab(2) end },
    settings = { spec = RESTOCK_SPEC, before = restockNames, open = function(ns) ns.Toggle(); ns.ShowTab(3) end },
    plan = { spec = RESTOCK_SPEC, before = restockNames, crop = "GulliRestockPlan", open = function(ns) ns.atVendor = true; ns.ShowPlan(ns.Plan()) end },
}
S.social = { default = {}, recent = { spec = { group = { 3, true } },
    open = function(ns, W)
        ns.db.blockStrangers, ns.db.noDuels = true, true
        W.Fire("PARTY_INVITE_REQUEST", "Randomguy")
        W.Fire("DUEL_REQUESTED", "Ganker")
        W.Fire("CHAT_MSG_WHISPER", "inv", "Thrall")
        ns.Log("spam", "Goldseller")
        ns.ShowPage(2)
    end,
} }


-- Gulli HUD: things on the game screen, each on a dark stand-in screen named GulliHudStage.
local function hudStage(w, h)
    return function()
        local stage = CreateFrame("Frame", "GulliHudStage", UIParent)
        stage:SetSize(w or 460, h or 220)
        stage:SetPoint("CENTER")
        local bg = stage:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.13, 0.16, 0.12, 1)
    end
end
local function fire(W, event, ...)
    for _, f in ipairs(W.frames) do
        local fn = f:GetScript("OnEvent")
        if fn then fn(f, event, ...) end
    end
end
local GB_ICONS = { [1243] = "Interface\\Icons\\Spell_Holy_WordFortitude", [588] = "Interface\\Icons\\Spell_Holy_InnerFire",
    [14752] = "Interface\\Icons\\Spell_Holy_DivineSpirit", [976] = "Interface\\Icons\\Spell_Shadow_AntiShadow",
    [21562] = "Interface\\Icons\\Spell_Holy_PrayerOfFortitude" }
local function gbBar(W)
    hudStage(460, 200)()
    C_Spell.GetSpellTexture = function(id) return GB_ICONS[id] end
end
S.groupbuffs.bar = { spec = { units = gbUnits("PRIEST"), known = { [1243] = true, [588] = true, [14752] = true, [976] = true },
    db = { point = { "CENTER", -40, 20 }, key = "F" } },
    before = gbBar, open = function(ns, W) fire(W, "PLAYER_LOGIN") end, crop = "GulliHudStage" }
S.groupbuffs.move = { spec = S.groupbuffs.bar.spec, before = gbBar,
    open = function(ns, W) fire(W, "PLAYER_LOGIN"); ns.Move(true) end, crop = "GulliHudStage" }

-- Every Gulli HUD widget on one stand-in screen: notices, an action icon, reminders, a counter,
-- a feed and the move bar.
S.toolkit.hud = { spec = S.toolkit.default.spec, before = hudStage(900, 470), crop = "GulliHudStage",
    open = function(ns)
        local Sk = ns.Skin
        local stage = GulliHudStage
        GulliHUD = nil
        local I = "Interface\\Icons\\"
        Sk.Toast({ key = "1", icon = I .. "INV_Misc_Bag_08", kind = "warn", title = "Bags are full",
            text = "Free 1 slot: Cracked Pottery", seconds = 10, buttons = { { text = "Sell", primary = true } } })
        Sk.Toast({ key = "2", icon = I .. "INV_Letter_15", title = "Ann asks for a quest", text = "The Defias Brotherhood",
            seconds = 30, buttons = { { text = "Share", primary = true } } })
        Sk.Toast({ key = "3", icon = I .. "Spell_Nature_TimeStop", kind = "good", title = "A dungeon entry is free again.",
            text = "2 of 5 entries left this hour", seconds = 12 })
        for _, t in ipairs(GulliHUD.toasts) do
            local p = { t:GetPoint() }
            t:ClearAllPoints()
            t:SetPoint("TOP", stage, "TOP", 0, (p[5] or 0) + 130)
        end
        local act = Sk.HudIcon(CreateFrame("Button", nil, stage), 52)
        act:SetPoint("TOPLEFT", 24, -40)
        act:SetIcon(I .. "Spell_Holy_WordFortitude"); act:SetState("need"); act:SetKey("F"); act:SetCount("+3")
        local cap = Sk.HudCaption(stage, 52)
        cap:SetPoint("TOPLEFT", act, "TOPRIGHT", -1, 0)
        cap:Set("Power Word: Fortitude", "|cffc79c6eHero|r")
        for i, ic in ipairs({ "Spell_Holy_InnerFire", "Spell_Holy_DivineSpirit", "Spell_Shadow_AntiShadow" }) do
            local m = Sk.HudIcon(CreateFrame("Button", nil, stage), 28)
            m:SetPoint("TOPLEFT", act, "BOTTOMLEFT", (i - 1) * 32, -5)
            m:SetIcon(I .. ic)
            m:SetDone(i == 3)
        end
        local rem = { { "Spell_Holy_InnerFire", "need" }, { "Spell_Holy_WordFortitude", "soon", "4m" },
                      { "INV_Misc_Food_14", "need" }, { "INV_Ammo_Arrow_02", "soon" } }
        for i, r in ipairs(rem) do
            local b = Sk.HudIcon(CreateFrame("Button", nil, stage), 40)
            b:SetPoint("BOTTOMLEFT", 24 + (i - 1) * 44, 24)
            b:SetIcon(I .. r[1]); b:SetState(r[2]); b:SetMid(r[3])
            if i == 4 then b:SetCount("120") end
        end
        local chip = Sk.Chip(stage)
        chip:SetPoint("BOTTOMLEFT", 220, 30)
        chip:Set(I .. "Spell_Nature_TimeStop", "3/5", nil, 3, 5, "18 m")
        local list = Sk.HudList(nil, 300, 3, stage)
        list:SetPoint("BOTTOMRIGHT", -24, 24)
        list.title:SetText("Bulletin Board")
        list.right:SetText("3")
        list:SetRows({ { tag = "Deadmines", tagColor = Sk.LevelColor(20), text = "|cff3fc7ebLFM|r heal  Thorn", right = "1 m" },
            { tag = "Shadowfang", tagColor = Sk.LevelColor(24), text = "|cff3fc7ebLFM|r tank  Mirela", right = "3 m" },
            { tag = "Wailing Caverns", tagColor = Sk.LevelColor(19), text = "|cff3fc7ebLFG|r dps  Ann", right = "6 m" } })
    end }
S.mobfinder = S.mobfinder or {}
S.mobfinder.card = { spec = { level = 14 }, before = hudStage(500, 170), crop = "GulliHudStage",
    open = function(ns)
        ns.db.cardPoint = { "CENTER", 0, 0 }
        ns.ShowFind({ { name = "Foreman Grills" } })
    end }
-- A long name found in a fight while in a group: Tell and Pin, Target waits for the fight's end.
S.mobfinder.cardcombat = { spec = { level = 14 }, before = hudStage(500, 170), crop = "GulliHudStage",
    open = function(ns, W)
        ns.db.cardPoint = { "CENTER", 0, 0 }
        IsInGroup = function() return true end
        InCombatLockdown = function() return true end
        ns.ShowFind({ { name = "Nascent Pylon Protector", vignette = true }, { name = "Second" } })
    end }
S.instancelimit.badge = { spec = S.instancelimit.default.spec, before = function(W, R)
        hudStage(300, 120)()
        if S.instancelimit.default.before then S.instancelimit.default.before(W, R) end
    end, crop = "GulliInstanceLimitBadge",
    open = function(ns, W, R)
        ns.db.badgePoint = { "CENTER", "CENTER", 0, 0 }
        ns.db.badgeMode = ns.BADGE_MODES[1]
        ns.SetupBadge()
    end }
-- Legacy: the sample account of its test, with an alt and the XP module's pace.
local function lgSpec()
    local W = dofile("tests/legacy/wow.lua")
    return W.World({ db = { chars = { ["Gulliwar-Realm"] = { name = "Gulliwar", class = "WARLOCK", level = 22, skills = { [333] = 61 }, rate = 9800, spent = 4 },
                                       ["Gullihunt-Realm"] = { name = "Gullihunt", class = "HUNTER", level = 14, skills = {} } } },
                     xpdb = { s = { active = 3600, gained = 11800 } } })
end
local function lgOpen(tab)
    return function(ns)
        ns.Scan(); ns.Snapshot()
        ns.Pin(70010)
        ns.Toggle()
        if tab then ns.ShowTab(tab) end
    end
end
S.legacy = { default = { open = lgOpen() }, chars = { open = lgOpen(2) }, all = { open = lgOpen(3) },
    settings = { open = lgOpen(4) },
    goal = { open = function(ns) lgOpen()(ns); ns.SetGoal(15) end },
    tracker = { crop = "GulliLegacyTracker", open = function(ns) ns.Scan(); ns.Snapshot(); ns.SetPref("tracker", true); ns.Refresh() end },
    explore = { open = function(ns) lgOpen()(ns); ns.ShowDetail(70040) end },
    detail = { open = function(ns) lgOpen()(ns); ns.ShowDetail(70010) end } }
-- The compact window that stands beside the game's Legacy window: the plan and its settings.
local function lgCompact(settings, goal)
    return function(ns)
        ns.Scan(); ns.Snapshot()
        ns.Pin(70010)
        if goal then ns.SetGoal(goal) end
        local c = ns.Compact()
        c:Show()
        ns.Refresh()
        if settings then c.ShowSettings(true) end
    end
end
S.legacy.compact = { crop = "GulliLegacyCompact", open = lgCompact() }
S.legacy.compactgoal = { crop = "GulliLegacyCompact", open = lgCompact(false, 15) }
S.legacy.compactset = { crop = "GulliLegacyCompact", open = lgCompact(true) }
for _, sc in pairs(S.legacy) do sc.spec = lgSpec() end
-- Explore Azeroth with zones of every level, and Lord Valthalak for a level 37 character.
local function lgWorld(spec)
    spec.cats[7].achs = { 80000, 80010 }
    spec.ach[80010] = { name = "Lord Valthalak Laid to Rest", points = 1, crit = {}, icon = "Interface\\Icons\\INV_Jewelry_Amulet_07" }
    spec.ach[80000] = { name = "Explorer", points = 1, crit = { { "Explore Eastern Kingdoms", 8, false, 0, 1, 80001 } } }
    local zones = { { "Redridge Mountains", 15, 25, 11, 0 }, { "Silverpine Forest", 10, 20, 15, 11 }, { "Stranglethorn Vale", 30, 45, 27, 2 },
        { "Swamp of Sorrows", 35, 45, 11, 0 }, { "Searing Gorge", 43, 50, 7, 0 }, { "Western Plaguelands", 51, 58, 13, 0 },
        { "Tirisfal Glades", 1, 10, 16, 16 } }
    local crit, levels = {}, {}
    for i, z in ipairs(zones) do
        local id = 80100 + i
        local c = {}
        for j = 1, z[4] do c[j] = { z[1] .. " area " .. j, 0, j <= z[5] } end
        spec.ach[id] = { name = "Explore " .. z[1], points = 0, done = z[5] == z[4], crit = c }
        crit[i] = { "Explore " .. z[1], 8, z[5] == z[4], 0, 1, id }
        levels[i] = { mapID = i, name = z[1], lo = z[2], hi = z[3] }
    end
    spec.ach[80001] = { name = "Explore Eastern Kingdoms", points = 0, crit = crit }
    return levels
end
local function lgExplore(id)
    local spec = lgSpec()
    local levels = lgWorld(spec)
    return { spec = spec, open = function(ns)
        C_Map = { GetMapChildrenInfo = function(root) return root == 947 and levels or {} end,
                  GetMapLevels = function(m) return levels[m].lo, levels[m].hi end }
        lgOpen()(ns)
        ns.ShowDetail(id)
    end }
end
S.legacy.zones = lgExplore(80000)
S.legacy.valthalak = lgExplore(80010)
-- The settings pages with the Lock switch of their frame on the screen.
S.instancelimit.settings = { spec = S.instancelimit.default.spec, open = function(ns) ns.ShowPage(2) end }
S.instancelimit.free = { spec = S.instancelimit.default.spec, open = function(ns) ns.db.entries = {}; ns.Toggle() end }
S.mobfinder.mobs = { spec = { level = 14 }, open = function(ns)
    ns.db.names = { "Sandfury Guardian", "firebird" }
    ns.db.ids = { [5400] = "Cyclok the Mad" }
    ns.Info("Sandfury Guardian").count = 2; ns.Info("Sandfury Guardian").zone = "Tanaris"
    ns.Toggle(); ns.ShowPage(1)
end }
-- The quest mobs nearby from Auto Quest's quest mob button, over the player's own list.
S.mobfinder.quest = { spec = { level = 14 }, open = function(ns)
    ns.db.names = { "Sandfury Guardian" }
    ns.Info("Sandfury Guardian").count = 2; ns.Info("Sandfury Guardian").zone = "Tanaris"
    GulliAutoQuest = { QuestMobs = function()
        return { { name = "Hippogryph Matriarch", have = 0, need = 1 },
                 { name = "Hippogryph Protector", have = 2, need = 6 },
                 { name = "Shen'dar Harpy Windcaller", have = 3, need = 8, item = 731 } }
    end }
    ns.Toggle(); ns.ShowPage(1)
end }
S.mobfinder.settings = { spec = { level = 14 }, open = function(ns) ns.Toggle(); ns.ShowPage(3) end }
-- Crates: two Flowering crates, Apprentice Herbs and Expert Ore at the auction house, with some
-- herbs in the bags and the bank, after Calculate and the first price asked.
local function crSpec(locale)
    return { locale = locale, order = { 248691, 248682, 248692, 3819, 2447 },
        bags = { [248691] = 2, [248682] = 1, [248692] = 1, [3819] = 6, [2447] = 20 },
        bank = { [3819] = 4, [3858] = 8 },
        names = { [248691] = "Waylaid Crate: Flowering Expert Herbs", [248682] = "Waylaid Crate: Apprentice Herbs",
                  [248692] = "Waylaid Crate: Expert Ore", [3819] = "Wintersbite", [4625] = "Firebloom", [8831] = "Purple Lotus",
                  [8836] = "Arthas' Tears", [2447] = "Peacebloom", [765] = "Silverleaf", [2449] = "Earthroot", [785] = "Mageroyal",
                  [2450] = "Briarthorn", [2776] = "Gold Ore", [3858] = "Mithril Ore" },
        prices = { [3819] = 2450, [4625] = 3100, [8831] = 1890, [8836] = 2900, [2447] = 35, [765] = 40, [2449] = 120,
                   [785] = 160, [2450] = 210, [2776] = 6900, [3858] = 1350 } }
end
local function crIcons(W)
    local icons = { [248691] = "INV_Crate_01", [248682] = "INV_Crate_01", [248692] = "INV_Crate_01", [3819] = "INV_Misc_Herb_14",
        [4625] = "INV_Misc_Herb_19", [8831] = "INV_Misc_Herb_17", [8836] = "INV_Misc_Herb_13", [2447] = "INV_Misc_Flower_02",
        [765] = "INV_Misc_Herb_10", [2776] = "INV_Ore_Copper_01", [3858] = "INV_Ore_Mithril_02" }
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (icons[id] or "INV_Misc_QuestionMark") end
end
local function crOpen(quote)
    return function(ns, W)
        crIcons(W)
        AuctionHouseFrame = nil -- the preview has no auction window to stand beside
        W.Fire("AUCTION_HOUSE_SHOW")
        ns.Calculate()
        if quote then ns.BuyClick(); W.Fire("COMMODITY_PRICE_UPDATED", 2450, 24500) end
        ns.Refresh()
    end
end
S.crates = { default = { spec = crSpec(), open = crOpen(true) },
    done = { spec = crSpec(), open = function(ns, W)
        crOpen(false)(ns, W)
        ns.buy.phase, ns.buy.spent = "done", 3760
        ns.Refresh()
    end }, plan = { spec = crSpec(), open = crOpen(false) },
    ru = { spec = crSpec("ruRU"), open = crOpen(true) },
    -- Herbs bought before that still wait in the mailbox.
    way = { spec = crSpec(), open = function(ns, W)
        ns.NoteWay(3819, 6); ns.NoteWay(2447, 20)
        crOpen(false)(ns, W)
    end },
    stale = { spec = (function() local sp = crSpec(); sp.now = 1000000; return sp end)(), open = function(ns, W)
        Auctionator.SavedState = { TimeOfLastReplicateScan = W.now - 6 * 3600 }
        crOpen(false)(ns, W)
    end },
    history = { spec = (function()
        local sp = crSpec()
        sp.db = { history = {
            { at = 99600, crate = 248691, item = 3819, n = 10, paid = 1920, bought = 6, who = "Gulliby" },
            { at = 99000, crate = 248682, item = 2447, n = 20, paid = 700, bought = 20, who = "Gulliby" },
            { at = 60000, crate = 248692, item = 2776, n = 10, paid = 0, bought = 0, who = "Tinkerbolt" },
            { at = 10000, crate = 248691, item = 8831, n = 20, paid = 37800, bought = 20, who = "Gulliby" } } }
        return sp
    end)(), open = function(ns, W)
        crIcons(W)
        ns.Window():Show()
        ns.ShowTab(3)
    end } }
-- The strip over the bags: two crates the bags can fill, one filled already.
local function crStrip(state)
    return function(ns, W)
        crIcons(W)
        W.bags[3819], W.bags[2447] = 20, 20
        W.Fire("BAG_UPDATE_DELAYED")
        ContainerFrameCombinedBags = nil
        ns.fill.done = 1
        if state == "done" then W.bags[248691], W.bags[248682], W.bags[248692] = nil, nil, nil; W.Fire("BAG_UPDATE_DELAYED"); ns.fill.done = 3 end
        if state == "combat" then W.combat = true end
        ns.BagsOpen = function() return true end
        ns.RefreshStrip()
    end
end
S.crates.strip = { spec = crSpec(), open = crStrip(), crop = "GulliCratesStrip" }
S.crates.strip_ru = { spec = crSpec("ruRU"), open = crStrip(), crop = "GulliCratesStrip" }
S.crates.strip_de = { spec = crSpec("deDE"), open = crStrip(), crop = "GulliCratesStrip" }
S.crates.strip_done = { spec = crSpec("ruRU"), open = crStrip("done"), crop = "GulliCratesStrip" }
S.crates.strip_combat = { spec = crSpec("ruRU"), open = crStrip("combat"), crop = "GulliCratesStrip" }
-- Away from the auction house: the longest footer line (the estimate) in German.
S.crates.estimate_de = { spec = crSpec("deDE"), open = function(ns, W)
    crIcons(W)
    ns.Window():Show()
    ns.Calculate()
    ns.Refresh()
end }
-- The Favor tab: 30 Merchant's Favor from the crates in the bags and the auction house.
local function crFavor(locale)
    local sp = crSpec(locale)
    sp.level = 40
    for id, p in pairs({ [248682] = 9000, [248686] = 12000, [248690] = 15000, [248691] = 14000, [248692] = 11000,
                         [248683] = 8000, [2770] = 60, [2771] = 90, [2775] = 300, [2772] = 140 }) do sp.prices[id] = p end
    sp.names[248683], sp.names[2770], sp.names[2771] = "Waylaid Crate: Apprentice Ore", "Copper Ore", "Tin Ore"
    sp.db = { goal = 30 }
    return sp
end
local function crFavorOpen(ns, W)
    crIcons(W)
    AuctionHouseFrame = nil
    W.Fire("AUCTION_HOUSE_SHOW")
    ns.Window():Show()
    ns.ShowTab(2)
    ns.TokenCalculate()
    ns.Refresh()
end
S.crates.favor = { spec = crFavor(), open = crFavorOpen }
S.crates.favor_ru = { spec = crFavor("ruRU"), open = crFavorOpen }
local function crSettings(ns, W)
    crIcons(W)
    ns.Window():Show()
    ns.ShowTab(4)
end
S.crates.settings = { spec = crSpec(), open = crSettings }
S.crates.settings_ru = { spec = crSpec("ruRU"), open = crSettings }
-- The first-run window: Leatrix Plus sells junk, SilverDragon finds rares, Auctionator is on.
S.toolkit.setup = {
    spec = { addons = { { name = "Gulli-Toolkit", enabled = true, loaded = true, meta = { Version = "1.20.0" } },
        mod("QuestCleaner"), mod("AutoQuest"), mod("PartyQuests"), mod("GroupBuffs"), mod("DungeonPrep"),
        mod("InstanceLimit"), mod("Loot"), mod("BagSpace"), mod("Merchant"), mod("Mail"), mod("Crates"),
        mod("CraftProfit"), mod("Bulletin"), mod("Social"), mod("XP"), mod("MobFinder"), mod("Tooltip"),
        { name = "Leatrix_Plus", enabled = true, loaded = true }, { name = "SilverDragon", enabled = true, loaded = true },
        { name = "Auctionator", enabled = true, loaded = true } } },
    crop = "GulliToolkitSetup",
    open = function(ns)
        LeaPlusDB = { AutoSellJunk = "On", AutoRepairGear = "On" }
        for _, k in ipairs({ "QuestCleaner", "AutoQuest", "PartyQuests", "GroupBuffs", "DungeonPrep", "InstanceLimit",
                             "Loot", "BagSpace", "Merchant", "Mail", "Crates", "CraftProfit", "Bulletin", "Social",
                             "XP", "MobFinder", "Tooltip" }) do
            GulliToolkit.Register({ key = k, open = function() end, pause = function() end,
                icon = "Interface\\AddOns\\Gulli-" .. k .. "\\icon" })
        end
        ns.OpenSetup()
    end,
}
-- FarmTrack: an hour of farming Mageweave and gold, with a goal for each, plus other loot.
local function ftItems()
    local names = { [4338] = "Mageweave Cloth", [4306] = "Silk Cloth", [3858] = "Mithril Ore", [4304] = "Thick Leather",
                    [8838] = "Sungrass", [10285] = "Shadow Silk" }
    local icons = { [4338] = "INV_Fabric_Mageweave_01", [4306] = "INV_Fabric_Silk_01", [3858] = "INV_Ore_Mithril_02",
                    [4304] = "INV_Misc_LeatherScrap_08", [8838] = "INV_Misc_Herb_18", [10285] = "INV_Fabric_Silk_02" }
    C_Item.GetItemNameByID = function(id) return names[id] end
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (icons[id] or "INV_Misc_QuestionMark") end
end
local function ftPlay(ns, W)
    ftItems()
    ns.AddTarget("item", 4338, 200)
    ns.AddTarget("gold", nil, 500000)
    for i = 1, 30 do
        W.now = i * 110
        W.Loot(4338, 3 + i % 3)
        if i % 4 == 0 then W.Loot(4306, 2) end
        if i % 7 == 0 then W.Loot(10285, 1) end
        if i % 5 == 0 then W.Loot(8838, 1) end
        W.Money(2150 + i * 37)
    end
    ns.Refresh()
end
-- Beside the auction house with another module's work there: the strip of tabs over the header.
S.crates.tabs = { spec = crSpec(), open = function(ns, W)
    crOpen(true)(ns, W)
    local other = ns.Skin.Window(nil, "Gulli Craft Profit", ns.Skin.NARROW_W, ns.Skin.DOCK_H)
    ns.Skin.SideAdd({ key = "CraftProfit", order = 20, title = "Gulli Craft Profit",
                      icon = "Interface\\Icons\\Trade_Tailoring", window = function() return other end,
                      badge = function() return 2 end })
    ns.Skin.SideOpen("CraftProfit")
    ns.Refresh()
end }

-- Farm Tracker in a dungeon: the third run of Zul'Farrak, the hour's limit from Instance Limit,
-- and the places farmed before.
local ftSpec = { now = 0, zone = "Tanaris", ah = { [4338] = 1800, [10285] = 3500, [8838] = 900 },
                 items = { [4338] = { class = 7, sell = 25 }, [4306] = { class = 7, sell = 38 },
                           [10285] = { class = 7, sell = 120 }, [8838] = { class = 7, sell = 15 } } }
local function ftLife()
    local function runs(list)
        local out = {}
        for i, r in ipairs(list) do out[i] = { at = 1000 - i, copper = r[1], confirmed = r[2], sec = r[3] } end
        return out
    end
    GulliFarmTrackDB = GulliFarmTrackDB or {}
    GulliFarmTrackDB.life = { ["Player-1-0001"] = { name = "Tester", sec = 61200, repair = 84000, zones = {
        ["inst:209"] = { name = "Zul'Farrak", inst = true, raw = 1420000, vendor = 980000, est = 1260000, runs = 14,
            sec = 16200, runSec = 15800, measuredRuns = 14, measuredCopper = 3660000, measuredSec = 15800, best = 1012, bestAt = 900,
            samples = runs({ { 262000, 171000, 1122 }, { 248000, 166000, 1087 }, { 301000, 170000, 1204 },
                             { 239000, 158000, 1012 }, { 255000, 169000, 1140 } }) },
        ["inst:429"] = { name = "Dire Maul", inst = true, raw = 690000, vendor = 410000, est = 880000, runs = 6,
            sec = 9900, runSec = 9700, measuredRuns = 6, measuredCopper = 1980000, measuredSec = 9700, best = 1420, bestAt = 700,
            samples = runs({ { 342000, 188000, 1630 }, { 318000, 179000, 1580 }, { 330000, 184000, 1420 },
                             { 301000, 170000, 1702 }, { 352000, 190000, 1655 } }) },
        ["inst:329"] = { name = "Stratholme", inst = true, raw = 310000, vendor = 150000, est = 420000, runs = 2,
            sec = 5400, runSec = 5300, measuredRuns = 2, measuredCopper = 880000, measuredSec = 5300, best = 2510, bestAt = 500,
            samples = runs({ { 450000, 230000, 2790 }, { 430000, 230000, 2510 } }) },
        ["world:Tanaris"] = { name = "Tanaris", raw = 220000, vendor = 310000, est = 540000, runs = 0, sec = 14400 },
        ["world:Winterspring"] = { name = "Winterspring", raw = 90000, vendor = 120000, est = 610000, runs = 0, sec = 10800 },
        ["world:Felwood"] = { name = "Felwood", raw = 40000, vendor = 60000, est = 150000, runs = 0, sec = 4500 },
    } } }
end
local function ftFarm(ns, W)
    ftItems()
    ftLife()
    GulliFarmTrackDB.life["Player-1-0001"].zones["inst:209"].best = 1012
    ns.s.done = { ["inst:209"] = 2 }
    GulliInstanceLimit = { api = 1, Run = function() return { t = 10 } end,
                           Status = function() return { hour = 3, limit = 5, nextFree = 754 } end }
    W.Enter({ name = "Zul'Farrak", id = 209 })
    ns.SetPref("panel", true)
    for i = 1, 10 do
        W.now = i * 110
        W.Loot(4338, 3 + i % 3)
        if i % 4 == 0 then W.Loot(4306, 2) end
        if i % 7 == 0 then W.Loot(10285, 1) end
        if i % 5 == 0 then W.Loot(8838, 1) end
        W.Money(2150 + i * 37)
    end
    W.now = 1122
    ns.s.repair = 3400
    ns.Dirty()
    ns.Refresh()
end
local function ftTab(i)
    return function(ns, W) ftFarm(ns, W); ns.Toggle(); select(3, ns.Parts()):Select(i); ns.Refresh() end
end
S.farmtrack = { default = { spec = ftSpec, open = ftTab(1) },
    farm = { spec = ftSpec, open = function(ns, W) ftFarm(ns, W); ns.AddTarget("item", 4338, 200); ns.AddTarget("gold", nil, 500000); ns.Toggle(); select(3, ns.Parts()):Select(2); ns.Refresh() end },
    places = { spec = ftSpec, open = function(ns, W) ftTab(4)(ns, W); ns.SetPref("panel", false) end },
    placesempty = { spec = { now = 0 }, open = function(ns) ns.Toggle(); select(3, ns.Parts()):Select(4) end },
    settings = { spec = ftSpec, open = ftTab(5) },
    panel = { spec = ftSpec, open = function(ns, W) ftFarm(ns, W); ns.AddTarget("item", 4338, 200); ns.Refresh() end,
              crop = "GulliFarmTrackPanel" },
    -- no target, no dungeon: the money alone
    worth = { spec = ftSpec, open = function(ns, W) ftItems(); ns.SetPref("panel", true); ftPlay(ns, W); ns.RemoveTarget(2); ns.RemoveTarget(1); ns.Refresh() end,
              crop = "GulliFarmTrackPanel" },
    compact = { spec = ftSpec, open = function(ns, W) ftFarm(ns, W); ns.SetPref("compact", true) end,
                crop = "GulliFarmTrackPanel" },
    paused = { spec = ftSpec, open = function(ns, W) ftFarm(ns, W); ns.TogglePause() end,
               crop = "GulliFarmTrackPanel" },
    session = { spec = ftSpec,
                open = function(ns, W)
                    ftFarm(ns, W)
                    W.Fire("MERCHANT_SHOW"); W.Money(20400); W.Fire("MERCHANT_CLOSED")
                    ns.ToggleVendor(8838)
                    ns.Toggle()
                end },
    empty = { spec = { now = 0 }, open = function(ns) ns.Toggle() end } }
-- Farm Tracker's Gold page, the mobs, a route and the card of a finished run, at a real date.
local ftNow = 1767000000
local FT_TILES = { [1448] = "Felwood" }
local ftBook = { now = ftNow, zone = "Felwood", gold = 4821300, ah = { [4338] = 1100, [8846] = 4200, [12803] = 98000, [14047] = 900, [13468] = 610000 },
    items = { [4338] = { class = 7, sell = 25, quality = 1 }, [8846] = { class = 7, sell = 60, quality = 1 }, [12803] = { class = 7, sell = 400, quality = 2 },
              [14047] = { class = 7, sell = 40, quality = 1 }, [13468] = { class = 7, sell = 1000, quality = 1 }, [2589] = { class = 7, sell = 13, quality = 1 } } }
local FT_ITEMS = { [4338] = { "Mageweave Cloth", "INV_Fabric_Mageweave_01" }, [8846] = { "Gromsblood", "INV_Misc_Herb_16" },
    [12803] = { "Living Essence", "Spell_Nature_AbolishMagic" }, [14047] = { "Runecloth", "INV_Fabric_PurpleFire_01" },
    [13468] = { "Black Lotus", "INV_Misc_Herb_BlackLotus" } }
local function ftBooks(ns, W)
    ftItems()
    for id, x in pairs(FT_ITEMS) do W.names = W.names or {}; W.names[id] = x end
    local name, icon = C_Item.GetItemNameByID, C_Item.GetItemIconByID
    C_Item.GetItemNameByID = function(id) return FT_ITEMS[id] and FT_ITEMS[id][1] or name and name(id) end
    C_Item.GetItemIconByID = function(id) return FT_ITEMS[id] and "Interface\\Icons\\" .. FT_ITEMS[id][2] or icon and icon(id) end
    local db, me = ns.db, ns.CharKey()
    local days = {}
    for i = 0, 13 do
        local k = (i * 7) % 5 + 1
        days[ns.DayKey(ftNow - i * 86400)] = { i = { ah = 41000 * k, loot = 23000 + 5100 * ((i * 3) % 4), vendor = 11800, quest = i % 3 == 0 and 9000 or 0, mail = i == 2 and 25000 or 0 },
            o = { ah = i % 4 == 1 and 76000 or 8000, repair = 6400, flight = 900 * (i % 3), trainer = i == 5 and 52000 or 0, fees = 2100 }, own = i == 1 and 150000 or 0 }
    end
    db.gold = { [me] = { name = "Tester", class = "ROGUE", days = days } }
    ns.s.gold = { i = { loot = 41200, vendor = 18400, ah = 96300, quest = 7500 }, o = { repair = 6400, flight = 1250, fees = 900, ah = 12000 }, own = 0 }
    db.sold = {}
    for i = 1, 26 do
        local x = ({ { 14047, 20, 800 }, { 4338, 20, 1000 }, { 8846, 5, 4600 }, { 12803, 1, 91000 }, { 13468, 1, 560000 } })[i % 9 == 0 and 5 or i % 4 + 1]
        local price = x[2] * (x[3] + x[3] * ((i * 7) % 11 - 5) / 60)
        price = math.floor(price)
        db.sold[i] = { t = ftNow - i * 19000, name = FT_ITEMS[x[1]][1], id = x[1], n = x[2], price = price, cut = math.floor(price * .05), who = me }
    end
    ftLife()
    db.life = { [me] = GulliFarmTrackDB.life["Player-1-0001"] }
    local zf = db.life[me].zones["inst:209"]
    local function log(list)
        local out = {}
        for i, r in ipairs(list) do out[i] = { at = ftNow - i * 5000, sec = r[1], copper = r[2], safe = math.floor(r[2] * .64), b = r[3] } end
        return out
    end
    zf.by = { s = { runs = 9, sec = 10460, copper = 2360000, best = 1012, bestAt = ftNow - 90000,
                    log = log({ { 1040, 262000, "24799" }, { 1087, 248000, "24799" }, { 1012, 301000, "24799,11406" }, { 1204, 239000, "" }, { 1230, 255000, "11406" }, { 1188, 243000, "" } }) },
              g = { runs = 5, sec = 5340, copper = 1300000, best = 905, bestAt = ftNow - 190000,
                    log = log({ { 980, 171000, "" }, { 905, 182000, "24799" }, { 1010, 169000, "" }, { 995, 176000, "" } }) } }
    C_Spell = { GetSpellInfo = function(id)
        if id == 24799 then return { name = "Well Fed", iconID = "Interface\\Icons\\Spell_Misc_Food" } end
        if id == 11406 then return { name = "Elixir of Demonslaying", iconID = "Interface\\Icons\\INV_Potion_27" } end
    end }
    local function mob(n, w, c, m, i) return { n = n, w = w, c = c, m = m, i = i, k = { [14047] = math.floor(c * .4), [12803] = 7, [4338] = math.floor(c * .2), [8846] = 13 }, at = ftNow } end
    db.mobs = { [me] = { [7086] = mob("Cursed Ooze", "Felwood", 64, 9100, { [14047] = 12 }), [7149] = mob("Withered Protector", "Felwood", 128, 51000, { [12803] = 9, [8846] = 14 }),
        [7156] = mob("Deadwood Den Watcher", "Felwood", 212, 168000, { [14047] = 171, [4338] = 60 }), [7271] = mob("Witch Doctor Zum'rah", "Zul'Farrak", 9, 21000, { [4338] = 4 }),
        [7246] = mob("Sandfury Shadowhunter", "Zul'Farrak", 88, 71000, { [4338] = 74 }), [7440] = mob("Winterfall Den Watcher", "Winterspring", 143, 131000, { [14047] = 128 }) } }
    local pts, drops = {}, {}
    for i = 0, 60 do
        local a = i / 60 * 5.6
        pts[#pts + 1] = math.floor((.47 + .10 * math.cos(a) + .012 * math.sin(a * 5)) * 10000)
        pts[#pts + 1] = math.floor((.42 + .27 * math.sin(a) + .010 * math.cos(a * 7)) * 10000)
        if i % 5 == 2 then drops[#drops + 1] = { pts[#pts - 1], pts[#pts], i % 3 == 0 and 14047 or 8846, i % 4 + 1 } end
    end
    drops[#drops + 1] = { pts[61], pts[62], 12803, 1 }
    drops[#drops + 1] = { pts[91], pts[92], 13468, 1 }
    drops[#drops + 1] = { pts[31], pts[32], "gold", 1400 }
    db.routes = { { who = me, zone = "world:Felwood", name = "Felwood", map = 1448, at = ftNow - 4000, sec = 2520, copper = 846000, pts = table.concat(pts, ","), drops = drops },
                  { who = me, zone = "world:Felwood", name = "Felwood", map = 1448, at = ftNow - 94000, sec = 1980, copper = 163000, pts = table.concat(pts, ",", 1, 60), drops = {} },
                  { who = me, zone = "world:Tanaris", name = "Tanaris", map = 1446, at = ftNow - 194000, sec = 1500, copper = 98000, pts = "3000,4000,3500,4200", drops = {} } }
    C_Map = C_Map or {}
    C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
    C_Map.GetMapArtLayerTextures = function(id)
        local z, files = FT_TILES[id], {}
        for i = 1, z and 12 or 0 do files[i] = "Interface\\WorldMap\\" .. z .. "\\" .. z .. i end
        return files
    end
    ns.SetPref("panel", false)
end
local function ftPage(tab, part, more)
    return { spec = ftBook, open = function(ns, W)
        ftBooks(ns, W)
        ns.Toggle(); select(3, ns.Parts()):Select(tab)
        if tab == 3 then ns.PickGoldPart(part) else ns.PickPlacePart(part) end
        if more then more(ns, W) end
        ns.Refresh()
    end }
end
S.farmtrack.gold = ftPage(3, 1, function(ns) ns.PickGoldPart(1); ns.GoldState().period = 3 end)
S.farmtrack.sales = ftPage(3, 2)
S.farmtrack.goldempty = { spec = { now = ftNow }, open = function(ns) ns.Toggle(); select(3, ns.Parts()):Select(3); ns.Refresh() end }
S.farmtrack.kinds = ftPage(4, 1, function(ns) ns.PlaceState().pick = "inst:209" end)
S.farmtrack.mobs = ftPage(4, 2)
S.farmtrack.routes = ftPage(4, 3)
S.farmtrack.routesempty = { spec = { now = ftNow }, open = function(ns) ns.PlaceState().part = 3; ns.Toggle(); select(3, ns.Parts()):Select(4); ns.Refresh() end }
S.farmtrack.result = { spec = ftBook, crop = "GulliFarmTrackResult", open = function(ns, W)
    ftBooks(ns, W)
    ns.SetPref("runCard", true)
    C_Timer.After = function() end -- the card stays for the picture
    ns.OnResult({ key = "inst:209", name = "Zul'Farrak", group = false, runs = 10, sec = 1004, copper = 291000, hour = 1043000, record = true,
                  usual = { sec = 1137, copper = 251000 }, dSec = -0.12, dCopper = 0.16, dHour = 0.31 })
end }


-- Fishing: half an hour at a pool, a lure on the pole.
local function fiPlay(ns, W)
    local names = { [6303] = "Raw Slitherskin Mackerel", [6291] = "Raw Brilliant Smallfish", [6358] = "Oily Blackmouth",
                    [6643] = "Bloated Smallfish", [6299] = "Sickly Looking Fish" }
    local icons = { [6303] = "INV_Misc_Fish_14", [6291] = "INV_Misc_Fish_02", [6358] = "INV_Misc_Fish_07",
                    [6643] = "INV_Misc_Fish_17", [6299] = "INV_Misc_Fish_09" }
    C_Item.GetItemNameByID = function(id) return names[id] end
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (icons[id] or "INV_Misc_QuestionMark") end
    for i = 1, 23 do
        local id = (i % 5 == 0 and 6358) or (i % 7 == 0 and 6643) or (i % 3 == 0 and 6291) or 6303
        W.Catch({ { id, 1 } })
    end
    W.Catch({ { 6299, 1 } })
    W.lureLeft = 420
    ns.s.secs = 38 * 60
    ns.got, ns.idleUntil = nil, nil
    ns.Refresh()
end
S.fishing = { default = { spec = { interact = "F", skill = { 187, 225 } },
                          open = function(ns, W) ns.Toggle(); fiPlay(ns, W) end },
    settings = { spec = { interact = "F" }, open = function(ns, W) ns.Toggle(); fiPlay(ns, W); select(4, ns.Parts()):Select(2) end },
    -- the first time: no pole in the hand, one in the bags, the steps open
    empty = { spec = { pole = false, interact = "F", slots = { [0] = { 6256 } } },
              open = function(ns, W)
                  C_Item.GetItemNameByID = function() return "Strong Fishing Pole" end
                  ns.Toggle()
              end },
    -- the bar on the screen while the bobber is out
    bar = { spec = { interact = "F", skill = { 187, 225 }, channel = 20 },
            open = function(ns, W) fiPlay(ns, W); W.Cast(); W.now = W.now + 8; ns.TickBar() end },
    -- the steps opened again while fishing
    steps = { spec = { interact = "F", skill = { 187, 225 } },
              open = function(ns, W) ns.Toggle(); fiPlay(ns, W); ns.howto = true; ns.Refresh() end } }

-- Combat: a Retribution paladin at a raid boss, every frame on. The game's own drawing (an aura
-- container, a cooldown sweep) is not there outside the game, so the pictures show the cells.
local cbKeys -- ns.Rules.KeysOf of the scene
local function cbIcons()
    -- without the game's containers our own clock draws the effects
    C_AddOns.LoadAddOn = function() return false end
    local spells = { [7386] = "Ability_Warrior_Sunder", [770] = "Spell_Nature_FaerieFire", [1311680] = "Spell_Shadow_ChillTouch",
        [23605] = "Spell_Holy_ElunesGrace", [1160] = "Ability_Warrior_WarCry", [6343] = "Spell_Nature_ThunderClap",
        [1130] = "Ability_Hunter_SniperShot", [20375] = "Ability_Warrior_InnerRage" }
    local keys = { judgement = "Spell_Holy_RighteousFury", holyStrike = "Ability_ThunderBolt", exorcism = "Spell_Holy_Excorcism_02",
        hammerOfWrath = "Ability_ThunderClap", vengeanceBuff = "Ability_Racial_Avatar",
        consecration = "Spell_Holy_InnerFire", holyShock = "Spell_Holy_SearingLight", judgementDebuff = "Spell_Holy_RighteousFury",
        holyWrath = "Spell_Holy_Excorcism" }
    C_Spell.GetSpellTexture = function(id)
        if spells[id] then return "Interface\\Icons\\" .. spells[id] end
        for _, key in ipairs(cbKeys and cbKeys(id) or {}) do
            if keys[key] then return "Interface\\Icons\\" .. keys[key] end
        end
        return "Interface\\Icons\\Spell_Holy_HolyBolt"
    end
    local items = { [901] = "INV_Jewelry_Talisman_08", [902] = "INV_Misc_Head_Dragon_01", [903] = "INV_Jewelry_Necklace_13",
        [11] = "INV_Mace_36", [12] = "INV_Shield_06", [21] = "INV_Sword_39" }
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (items[id] or "INV_Misc_QuestionMark") end
end
local cbAll = setmetatable({}, { __index = function() return true end })
local function cbSpec(db)
    return { class = "PALADIN", tree = 3, spells = cbAll, target = { boss = true }, db = db,
             worn = { [13] = 901, [14] = 902, [16] = 21 }, bags = { [903] = 1 },
             cdb = { weapons = { { 21 }, { 11, 12 } }, weaponKey = "SHIFT-F" } }
end
local function cbHub() GulliToolkit = { Register = function() return true end, Unlock = function() end } end
S.combat = {
    default = { spec = cbSpec({ show_cooldowns = true, show_debuffs = true, show_swing = true, show_fight = true }),
                before = function() cbIcons(); cbHub() end, open = function(ns) ns.Toggle() end },
    class = { spec = cbSpec({ show_cooldowns = true, show_next = true, off = { ["cooldowns.consecration"] = true } }),
              before = function()
                  cbIcons(); cbHub()
                  C_Spell.GetSpellName = function(id)
                      local key = (cbKeys and cbKeys(id) or {})[1]
                      return key and (key:sub(1, 1):upper() .. key:sub(2):gsub("Buff", ""):gsub("Debuff", ""):gsub("(%u)", " %1")) or nil
                  end
              end,
              open = function(ns) cbKeys = ns.Rules.KeysOf; ns.Relay(); ns.Toggle(); ns.ShowTab(2) end },
    gear = { spec = (function()
                 local sp = cbSpec({ show_weapons = true, show_trinkets = true, autoTrinket13 = true })
                 sp.cdb.trinkets = { [3] = { [13] = { 901, 903, 0, 902 } } }
                 return sp
             end)(),
             before = function() cbIcons(); cbHub(); C_Item.GetItemNameByID = function(id) return ({ [901] = "Diamond Flask", [902] = "Blackhand's Breadth", [903] = "Earthstrike" })[id] end end,
             open = function(ns) ns.Toggle(); ns.ShowTab(3) end },
    cards = { spec = cbSpec({ show_cards = true }), before = function() cbIcons(); cbHub() end, open = function(ns) ns.Toggle(); ns.ShowTab(4) end },
    enemies = { spec = cbSpec({ show_boss = true }), before = function() cbIcons(); cbHub(); C_Spell.GetSpellName = function(id) return ({ [7386] = "Sunder Armor", [770] = "Faerie Fire" })[id] or "Judgement of Wisdom" end end,
                open = function(ns) ns.Toggle(); ns.ShowTab(5) end },
    sounds = { spec = cbSpec({ soundProc = "alarm3", soundMiss = "own:kick.ogg" }), before = function() cbIcons(); cbHub() end,
               open = function(ns) ns.Toggle(); ns.ShowTab(6) end },
    alone = { spec = cbSpec({ show_cooldowns = true, show_fight = true }), before = cbIcons, open = function(ns) ns.Toggle() end },
    fight = { spec = cbSpec({ show_next = true, show_cooldowns = true, show_debuffs = true, show_procs = true, show_power = true, show_swing = true,
                              show_fight = true, show_boss = true, show_trinkets = true, show_weapons = true,
                              at = { fight = { "CENTER", "CENTER", 0, 120 }, boss = { "CENTER", "CENTER", 0, 70 },
                                     trinkets = { "CENTER", "CENTER", 170, -120 }, weapons = { "CENTER", "CENTER", 170, -170 } } }),
              before = function()
                  cbIcons(); cbHub()
                  local stage = CreateFrame("Frame", "GulliCombatStage", UIParent)
                  stage:SetSize(520, 460)
                  stage:SetPoint("CENTER", 0, -40)
                  local bg = stage:CreateTexture(nil, "BACKGROUND")
                  bg:SetAllPoints()
                  bg:SetColorTexture(0.16, 0.2, 0.16, 1)
              end,
              open = function(ns, W)
                  cbKeys = ns.Rules.KeysOf
                  ns.Relay()
                  W.Fight(); W.Cast(20375)
                  W.now = W.now + 134
                  W.Cast(20375)
                  for _ = 1, 3 do W.Fire("PLAYER_SWING", 3.4, 0); W.now = W.now + 2 end
                  W.combat = false
                  ns.RefreshFrames()
              end,
              crop = "GulliCombatStage" },
}

-- Gathering: a herbalist and miner in Arathi Highlands. The zones carry their English names, or the
-- names of tools/preview/gathering.lua in the preview's language.
local gaData = dofile("tools/preview/gathering.lua")
local function gaSpec(t)
    t = t or {}
    t.level, t.map = t.level or 37, t.map or 1417
    if t.herb == nil then t.herb = { 187, 225 } end
    if t.ore == nil then t.ore = { 142, 150 } end
    t.prices = t.prices or gaData.prices
    return t
end
local function gaNames()
    local zones = (gaData.names or {})[os.getenv("LOCALE") or "enUS"] or gaData.zones
    local info = C_Map.GetMapInfo
    C_Map.GetMapInfo = function(id)
        local m = info(id)
        m.name = zones[id] or gaData.zones[id] or m.name
        return m
    end
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (gaData.icons[id] or "INV_Misc_QuestionMark") end
    C_Item.GetItemNameByID = function(id) return gaData.items[id] or "Item" .. id end
    C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
    C_Map.GetMapArtLayerTextures = function(id)
        local z, files = gaData.art[id], {}
        for i = 1, z and 12 or 0 do files[i] = "Interface\\WorldMap\\" .. z .. "\\" .. z .. i end
        return files
    end
end
local function gaScene(page, spec, fn)
    return { spec = gaSpec(spec), before = gaNames, open = function(ns, W, R)
        ns.Enter()
        ns.Toggle()
        if page ~= "go" then ns.ShowPage(page) end
        if fn then fn(ns, W, R) end
        ns.Refresh()
    end }
end
-- the game's world map as far as we draw on it: a canvas with the zone's picture
local function gaWorldMap(id)
    local map = CreateFrame("Frame", "WorldMapFrame", UIParent)
    map:SetSize(1002, 668)
    map:SetPoint("CENTER")
    map:Hide()
    map.ScrollContainer = CreateFrame("Frame", nil, map)
    map.ScrollContainer:SetAllPoints()
    local canvas = CreateFrame("Frame", nil, map.ScrollContainer)
    canvas:SetSize(1002, 668)
    canvas:SetPoint("TOPLEFT")
    map.ScrollContainer.Child = canvas
    for i, file in ipairs(C_Map.GetMapArtLayerTextures(id)) do
        local t = canvas:CreateTexture(nil, "BACKGROUND")
        local x, y = (i - 1) % 4 * 256, math.floor((i - 1) / 4) * 256
        local w, h = math.min(256, 1002 - x), math.min(256, 668 - y)
        t:SetTexture(file)
        t:SetTexCoord(0, w / 256, 0, h / 256)
        t:SetSize(w, h)
        t:SetPoint("TOPLEFT", x, -y)
    end
    map.GetMapID = function() return id end
    return map
end
local function gaMapScene(prefs, live)
    return { spec = gaSpec(), crop = "WorldMapFrame", margin = 24, before = gaNames, open = function(ns)
        local map = gaWorldMap(1417)
        ns.Enter()
        -- one place in thirty has something standing now
        local seen, count = {}, 0
        if live then ns.Grows = function(p)
            if seen[p] == nil then count = count + 1; seen[p] = count % 30 == 1 end
            return seen[p]
        end end
        for key, value in pairs(prefs) do ns.SetPref(key, value) end
        ns.HookWorldMap()
        map:Show()
    end }
end
-- Scenes whose frames move by themselves: every frame made is kept, so that a scene can let time pass for them.
local gaFrames = {}
local function gaMoving()
    gaNames()
    local make = CreateFrame
    CreateFrame = function(...)
        local f = make(...)
        gaFrames[#gaFrames + 1] = f
        return f
    end
end
local function gaRun(W, n)
    for _ = 1, n do
        W.now = W.now + 0.05
        for i = 1, #gaFrames do
            local f = gaFrames[i]
            local fn = f:GetScript("OnUpdate")
            if fn and f:IsShown() then fn(f, 0.05) end
        end
    end
end
-- An herb or vein before the character: the light on it and the plate with the key.
local function gaNear(o, noProf)
    local spec = gaSpec({ key = "F", cvars = { SoftTargetInteract = "1", SoftTargetNameplateInteract = "0",
        SoftTargetIconInteract = "1", SoftTargetIconGameObject = "0", SoftTargetInteractRange = "10" } })
    if noProf then spec.herb, spec.ore, spec.db = false, false, { noProf = true } end
    return { spec = spec, crop = "GaPreviewPlate", margin = 8, before = gaMoving, open = function(ns, W)
        CreateFrame("Frame", "GaPreviewPlate", UIParent):SetSize(420, 220)
        GaPreviewPlate:SetPoint("CENTER")
        o.plate = true
        W.Front(o)
        o.frame = CreateFrame("Frame", nil, GaPreviewPlate)
        o.frame:SetSize(120, 20)
        o.frame:SetPoint("CENTER", -90, 30)
        o.frame.UnitFrame = { SoftTargetFrame = o.icon }
        ns.Enter()
        ns.entered = true
        ns.NearApply()
        ns.CircleApply()
        gaRun(W, 20)
    end }
end
S.gathering = {
    -- the light on what stands before the character: ready, too far, the skill too low
    near = gaNear({ name = "Goldthorn", guid = "GameObject-0-1-1-1-2046-1", cursor = "GatherHerbs", near = true }),
    nearfar = gaNear({ name = "Mithril Deposit", guid = "GameObject-0-1-1-1-2040-1", cursor = "Mine", near = false }),
    nearlow = gaNear({ name = "Dreamfoil", guid = "GameObject-0-1-1-1-176584-1", cursor = "UnableGatherHerbs", near = true }),
    -- what gives the skill often, rarely and not at all any more, and a herb for a character without Herbalism
    nearoften = gaNear({ name = "Liferoot", guid = "x", cursor = "GatherHerbs", near = true }),
    nearrare = gaNear({ name = "Bruiseweed", guid = "x", cursor = "GatherHerbs", near = true }),
    nearnever = gaNear({ name = "Peacebloom", guid = "x", cursor = "GatherHerbs", near = true }),
    nearnoprof = gaNear({ name = "Goldthorn", guid = "x", cursor = "UnableGatherHerbs", near = true }, true),
    -- the circle in a cave, on a loop
    circle = { spec = gaSpec({ indoors = true, ground = false }), crop = "GulliGatheringCircle", margin = 60, before = gaMoving, open = function(ns, W)
        ns.Enter()
        ns.entered = true
        ns.NearApply()
        ns.CircleApply()
        ns.LeadBest()
        local route = ns.Loop().route
        W.map, W.world, W.zone, W.indoors = route.map, route.continent, ns.Routes.Zone, true
        W.east, W.north = ns.Routes.PointAt(route, 40)
        W.facing = 0.6
        gaRun(W, 80)
    end },
    -- the marks over the world map with the bar of what shows, all on and half of it off
    map = gaMapScene({ high = true }),
    maplive = gaMapScene({}, true),
    mapoff = gaMapScene({ mapOre = false, high = false }),
    default = gaScene("go", { skin = { 168, 225 } }),
    gold = gaScene("go", nil, function(ns) ns.SetPref("mode", "gold") end),
    -- herbs alone at the top level: more places of more kinds
    goldherb = gaScene("go", { level = 60, herb = { 300, 300 }, ore = false, map = 1448 }, function(ns) ns.SetPref("mode", "gold") end),
    craft = gaScene("go", { needs = { [3356] = 20, [2772] = 40, [3821] = 10 } }, function(ns) ns.SetPref("mode", "craft") end),
    none = gaScene("go", { herb = false, ore = false }),
    -- nothing to rank by: a character without a profession, and nothing needed
    nonecraft = gaScene("go", { herb = false, ore = false, prices = {} }, function(ns) ns.SetPref("mode", "craft") end),
    nocraft = gaScene("go", nil, function(ns) ns.SetPref("mode", "craft") end),
    lead = gaScene("go", nil, function(ns) ns.Lead() end),
    -- the panel that leads round a loop
    next = { spec = gaSpec(), crop = "GulliGatheringNext", margin = 12, before = gaNames, open = function(ns, W)
        ns.Enter()
        ns.LeadBest()
        local route = ns.Loop().route
        W.map, W.world = route.map, route.continent
        W.east, W.north = ns.Routes.PointAt(route, 40)
        W.facing = 0.6
        W.Pass(2)
    end },
    book = gaScene("book"),
    settings = gaScene("settings"),
    settingslow = gaScene("settings", nil, function(ns)
        ns.SetPref("live", true)
        ns.Refresh()
        local sheet = ns.Parts().settings
        ;(sheet.scroll or sheet):SetVerticalScroll(170)
    end),
}

-- Simple Macros: the one panel. Every spell of the templates has a name and an icon from
-- tools/preview/simplemacros.lua, in the preview's language. A shadow priest who lacks a few
-- spells and changed one macro; another class to look at; one kind, one state, the text of a
-- macro, a sequence, a search with no hit, and the classes with the longest lists.
local smData = dofile("tools/preview/simplemacros.lua")
local smNames = smData.names[os.getenv("LOCALE") or "enUS"] or smData.names.enUS
local SM_FORMS = { WARRIOR = { 2457, 71, 2458 }, DRUID = { 9634, 1066, 768, 783 }, ROGUE = { 1784 }, PRIEST = { 15473 } }
local function smSpec(class, points, lacks)
    local skip, known = {}, {}
    for _, id in ipairs(lacks or {}) do skip[id] = true end
    for id in pairs(smData.icons) do if not skip[id] then known[#known + 1] = id end end
    return { class = class, level = 60, points = points, names = smNames, icons = smData.icons, known = known,
             forms = SM_FORMS[class] }
end
local smPriest = smSpec("PRIEST", { 5, 0, 46 }, { 47540, 10060, 6346, 32379 })
-- the player rewrote one macro and turned a few more on
local function smOpen(change)
    return function(ns, W, R)
        local m = W.Macro(ns.cdb.made.PRI_PAIN and ns.cdb.made.PRI_PAIN.name or "")
        if m then m.body = m.body .. "\n/petattack" end
        for _, key in ipairs({ "PRI_SHIELD", "PRI_SILENCE", "PRI_OPENER" }) do ns.SetOn(key, true) end
        ns.Toggle()
        if change then change(ns, W, R) end
        ns.Refresh()
    end
end
local function smPage(i) return function(ns) local _, ui = ns.Parts(); ui.page = i end end
S.simplemacros = {
    default = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_FLAY") end) },
    other = { spec = smPriest, open = smOpen(function(ns) ns.SetView("DRUID"); ns.Select("DRU_NS") end) },
    kind = { spec = smPriest, open = smOpen(function(ns) ns.SetFilter("kind", "h"); ns.Select("PRI_HEAL") end) },
    state = { spec = smPriest, open = smOpen(function(ns) ns.SetFilter("state", "on") end) },
    role = { spec = smPriest, open = smOpen(function(ns) ns.SetFilter("role", "h"); ns.Select("PRI_FORT") end) },
    text = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_SILENCE"); smPage(2)(ns) end) },
    sequence = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_OPENER") end) },
    lock = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_FEARWARD") end) },
    trinket = { spec = smPriest, open = smOpen(function(ns) ns.SetFilter("kind", "u"); ns.Select("ALL_TRINKET1") end) },
    edited = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_PAIN") end) },
    empty = { spec = smPriest, open = smOpen(function(ns) ns.SetFilter("find", "zzz") end) },
    druid = { spec = smSpec("DRUID", { 0, 46, 5 }), open = function(ns) ns.Toggle(); ns.Select("DRU_CLEANSE"); ns.Refresh() end },
    warrior = { spec = smSpec("WARRIOR", { 0, 5, 46 }), open = function(ns) ns.Toggle(); ns.Select("WAR_CHARGE"); ns.Refresh() end },
    pick = { spec = smSpec("WARLOCK", { 30, 0, 21 }), open = function(ns) ns.Toggle(); ns.Select("WLK_CURSE"); ns.Refresh() end },
    paladin = { spec = smSpec("PALADIN", { 31, 20, 0 }), open = function(ns) ns.Toggle(); ns.Select("PAL_BLESS"); ns.Refresh() end },
    -- a macro with a key and targets of its own, and the settings for all macros behind the gear
    own = { spec = smPriest, open = smOpen(function(ns)
        ns.SetOpt("PRI_SILENCE", "mod", "ctrl")
        ns.SetOpt("PRI_SILENCE", "mouse", false)
        ns.Select("PRI_SILENCE")
    end) },
    focus = { spec = smPriest, open = smOpen(function(ns) ns.Select("PRI_SILENCE") end) },
    heal = { spec = smPriest, open = smOpen(function(ns)
        ns.SetOpt("PRI_FLASH", "self", false)
        ns.Select("PRI_FLASH")
    end) },
    settings = { spec = smPriest, open = smOpen(function(ns)
        ns.SetOpt("PRI_SILENCE", "mod", "ctrl")
        ns.SetOpt("PRI_FLASH", "self", false)
        ns.OpenSettings(true)
    end) },
    hunter = { spec = smSpec("HUNTER", { 0, 46, 5 }), open = function(ns) ns.Toggle(); ns.Select("HUN_HYBRID"); ns.Refresh() end },
    -- 1.11.0: a pick of items (a poison), a form button's own options, a DoT with the focus on the key
    poison = { spec = smSpec("ROGUE", { 31, 20, 0 }), open = function(ns) ns.Toggle(); ns.Select("ROG_POISON_MH"); ns.Refresh() end },
    forms = { spec = smSpec("DRUID", { 0, 46, 5 }), open = function(ns) ns.Toggle(); ns.Select("DRU_BEAR"); ns.Refresh() end },
    dot = { spec = smSpec("WARLOCK", { 30, 0, 21 }), open = function(ns) ns.Toggle(); ns.Select("WLK_CORRUPTION"); ns.Refresh() end },
    lowheal = { spec = smPriest, open = smOpen(function(ns) ns.SetOpt("PRI_HEAL", "low", true); ns.Select("PRI_HEAL") end) },
}

-- Worth It: a level 20 hunter in Westfall with small bags, one chain in the log.
local wiNames = { [1537] = "Old Blanchy's Feed Pouch", [3343] = "Captain Sander's Booty Bag", [1729] = "Gunnysack of the Night Watch",
    [3604] = "Bandolier of the Night Watch", [3605] = "Quiver of the Night Watch", [918] = "Deviate Hide Pack",
    [3573] = "Hunting Quiver", [3574] = "Hunting Ammo Sack", [270017] = "Hunting Satchel", [2082] = "Wizbang's Gunnysack",
    [277977] = "Canvas Latchbag", [279936] = "Book Bag", [280088] = "Soft Saber Sack", [286734] = "Ban'ethil Quiver",
    [277332] = "Scuffed Shipping Crate", [3352] = "Ooze-covered Bag", [221498] = "Old Toolbox", [11324] = "Explorer's Knapsack",
    [9587] = "Thawpelt Sack", [10959] = "Demon Hide Sack", [226697] = "Red Bag", [282286] = "Shipwright's Satchel" }
local wiSpec = { level = 20, class = "HUNTER", zone = 40, x = 52, y = 30, bags = { 6, 6, 8, 8 }, family = { [4] = 1 },
    done = { [136] = true, [138] = true, [97277] = true, [87288] = true }, log = { [139] = true, [151] = true }, ready = { [151] = true },
    slots = { [1537] = 8, [3343] = 8, [1729] = 10, [3604] = 12, [3605] = 12, [918] = 10, [3573] = 10, [3574] = 10, [270017] = 8,
              [2082] = 8, [277977] = 6, [279936] = 6, [280088] = 6, [286734] = 8, [277332] = 8, [3352] = 10, [221498] = 10,
              [11324] = 14, [9587] = 14, [10959] = 16, [226697] = 16, [282286] = 12 } }
local function wiOpen(ns)
    local icons = { ammo = "INV_Misc_Quiver_03", bag = "INV_Misc_Bag_10" }
    C_Item.GetItemNameByID = function(id) return wiNames[id] or ns.Data.names[id] or ("Bag " .. id) end
    C_Item.GetItemIconByID = function(id)
        local n = wiNames[id] or ""
        return "Interface\\Icons\\" .. ((n:find("Quiver") and "INV_Misc_Quiver_03") or (n:find("Bandolier") and "INV_Misc_AmmoSack_02")
            or (id > 5000 and id < 5100 and "INV_Misc_Bag_09") or "INV_Misc_Bag_10")
    end
    C_Item.GetItemQualityByID = function(id) return (id == 3604 or id == 3605 or id == 918) and 2 or 1 end
    C_Map.GetAreaInfo = function(id)
        return ({ [40] = "Westfall", [10] = "Duskwood", [12] = "Elwynn Forest", [38] = "Loch Modan", [17] = "The Barrens",
                  [141] = "Teldrassil", [148] = "Darkshore", [1] = "Dun Morogh", [1519] = "Stormwind City" })[id] or ("Area " .. id)
    end
    ns.Toggle()
end
-- The library: book names from the comments of Data.lua, a few handed in, two in the bags.
local function wiLibrary(ns, W)
    local names = {}
    for line in io.lines("Gulli-WorthIt/Data.lua") do
        local item, name = line:match("^{%d+,(%d+),.-}, %-%- (.+)$")
        if item then names[tonumber(item)] = name end
    end
    local name, icon = C_Item.GetItemNameByID, C_Item.GetItemIconByID
    C_Item.GetItemNameByID = function(id) return names[id] or name(id) end
    C_Item.GetItemIconByID = function(id)
        if names[id] then return "Interface\\Icons\\INV_Misc_Book_0" .. (id % 9 + 1) end
        return icon(id)
    end
    for i = 1, 11 do W.done[ns.Data.books[i][1]] = true end
    W.done[78150] = true
    W.items = { [ns.Data.books[14][2]] = 1, [ns.Data.books[15][2]] = 1 }
end
local wiLibSpec = { level = 38, class = "MAGE", zone = 38, x = 60, y = 30, bags = { 10, 10, 12, 12 } }
S.worthit = { default = { spec = wiSpec, open = function(ns) wiOpen(ns); ns.Show(140) end },
    rest = { spec = wiSpec, open = function(ns) wiOpen(ns); ns.Show(79976) end },
    secret = { spec = { level = 55, zone = 46, x = 30, y = 40, bags = { 14, 14, 16, 16 } },
               open = function(ns) wiOpen(ns); ns.Show(-221315) end },
    lead = { spec = wiSpec, open = function(ns) wiOpen(ns); ns.StartGuide(); ns.Refresh() end },
    settings = { spec = wiSpec, open = function(ns) wiOpen(ns); select(4, ns.Parts()):Select(4) end },
    library = { spec = wiLibSpec, open = function(ns, W) wiOpen(ns); wiLibrary(ns, W); ns.Show(79093) end },
    libraryLead = { spec = wiLibSpec, open = function(ns, W) wiOpen(ns); wiLibrary(ns, W); ns.Show(79093); ns.StartLibrary(); ns.Refresh() end },
    libraryGoal = { spec = wiLibSpec, open = function(ns, W) wiOpen(ns); wiLibrary(ns, W); ns.SetLibGoal(79536); ns.Show(79093) end },
    class = { spec = { level = 30, class = "WARRIOR", faction = "Horde", raceId = 2, zone = 17, bags = { 6, 6, 8, 8 },
                       done = { [1505] = true, [1498] = true, [1502] = true, [1503] = true, [1823] = true, [1824] = true },
                       log = { [1825] = true } },
              open = function(ns) wiOpen(ns); ns.Show(1845) end },
    set = { spec = { level = 60, class = "PRIEST", faction = "Alliance", raceId = 1, zone = 1537, bags = { 16, 16, 16, 16 },
                     done = { [84151] = true }, log = { [84167] = true } },
            open = function(ns)
                wiOpen(ns)
                local D = ns.Data
                local slot = { Bindings = "INVTYPE_WRIST", Cuffs = "INVTYPE_WRIST", Belt = "INVTYPE_WAIST", Cord = "INVTYPE_WAIST",
                    Gloves = "INVTYPE_HAND", Handwraps = "INVTYPE_HAND", Mantle = "INVTYPE_SHOULDER", Leggings = "INVTYPE_LEGS",
                    Pants = "INVTYPE_LEGS", Boots = "INVTYPE_FEET", Sandals = "INVTYPE_FEET", Robe = "INVTYPE_CHEST",
                    Vestments = "INVTYPE_CHEST", Robes = "INVTYPE_CHEST", Crown = "INVTYPE_HEAD", Diadem = "INVTYPE_HEAD",
                    Circlet = "INVTYPE_HEAD", Cowl = "INVTYPE_HEAD", Wraps = "INVTYPE_WRIST", Spaulders = "INVTYPE_SHOULDER",
                    Shoulderpads = "INVTYPE_SHOULDER", Girdle = "INVTYPE_WAIST", Slippers = "INVTYPE_FEET" }
                INVTYPE_SHOULDER, INVTYPE_LEGS, INVTYPE_FEET, INVTYPE_HEAD = "Shoulder", "Legs", "Feet", "Head"
                INVTYPE_CHEST, INVTYPE_WRIST, INVTYPE_WAIST, INVTYPE_HAND = "Chest", "Wrist", "Waist", "Hands"
                C_Item.GetItemNameByID = function(id) return D.names[id] or ("Item " .. id) end
                C_Item.GetItemIconByID = function(id)
                    local n = D.names[id] or ""
                    return "Interface\\Icons\\" .. ((n:find("Bindings") or n:find("Wraps")) and "INV_Bracer_09" or "INV_Chest_Cloth_11")
                end
                C_Item.GetItemQualityByID = function() return 3 end
                C_Item.GetItemInfoInstant = function(id)
                    local word = (D.names[id] or ""):match("(%a+)$")
                    return id, "Armor", "Cloth", slot[word or ""] or "INVTYPE_CHEST"
                end
                C_Item.GetItemInfo = function(id)
                    return D.names[id], nil, 3, 60, 58, "Armor", "Cloth", 1, "", "", 1, 4, 1, 1, 0, 1675
                end
                C_Item.GetItemSetInfo = function() return "Vestments of the Virtuous" end
                ns.Show(84167)
            end },
    other = { spec = { level = 30, class = "WARRIOR", faction = "Horde", raceId = 2, zone = 17, bags = { 6, 6, 8, 8 } },
              open = function(ns) wiOpen(ns); ns.Show(1845); ns.ViewClass(9) end },
    empty = { spec = { level = 60, bags = { 18, 18, 18, 18 } }, open = function(ns) ns.Toggle() end } }
-- Vendor Flip: the market after a scan, the belt bought, a price asked for the copper ore.
local VF_ICONS = { [2770] = "INV_Ore_Copper_01", [3300] = "INV_Misc_Bone_08", [5001] = "INV_Belt_03", [5002] = "INV_Misc_Cape_01",
    [2318] = "INV_Misc_LeatherScrap_03", [765] = "INV_Misc_Herb_10", [2449] = "INV_Misc_Herb_07", [5003] = "INV_Staff_02",
    [5004] = "INV_Gauntlets_04", [5005] = "INV_Bracer_07", [4234] = "INV_Misc_LeatherScrap_07", [2862] = "INV_Stone_SharpeningStone_01",
    [5006] = "INV_Helmet_08", [5007] = "INV_Misc_Cape_02", [3667] = "INV_Misc_Ribbon_01", [4304] = "INV_Misc_Pelt_Wolf_01" }
local function vfSpec(locale)
    local items = {
        [2770] = { "Copper Ore", 1, 10, 20 }, [3300] = { "Broken Fang", 0, 230, 10 }, [5001] = { "Chain Belt of the Warrior", 2, 11200, 1 },
        [5002] = { "Cloak of the Dark Shore", 2, 3500, 1 }, [5003] = { "Woodland Staff", 2, 7100, 1 },
        [2318] = { "Light Leather", 1, 15, 20 }, [765] = { "Silverleaf", 1, 5, 20 }, [2449] = { "Earthroot", 1, 10, 20 },
        [5004] = { "Hunter's Leather Gloves", 2, 2600, 1 }, [5005] = { "Nighthaven Bracers", 2, 4100, 1 },
        [4234] = { "Heavy Leather", 1, 150, 20 }, [2862] = { "Rough Sharpening Stone", 1, 50, 20 },
        [5006] = { "Thelsamar Guard Helm", 2, 9400, 1 }, [3667] = { "Chitin Shard", 0, 155, 20 }, [4304] = { "Soft Fur", 0, 100, 10 } }
    local browse = { { 2770, 4 }, { 3300, 75 }, { 5001, 4800 }, { 5003, 5500 }, { 765, 1 }, { 4234, 70 }, { 5004, 1900 },
        { 3667, 47 }, { 2862, 12 }, { 5005, 3000 }, { 4304, 24 }, { 2449, 1 }, { 5006, 6200 }, { 5002, 2000 } }
    return { locale = locale, items = items, browse = browse, money = 2340000, free = 11,
        commodity = { [2770] = { { 4, 30 }, { 6, 12 } }, [3300] = { { 75, 12 } }, [765] = { { 1, 20 } }, [4234] = { { 70, 15 } },
                      [3667] = { { 47, 31 } }, [2862] = { { 12, 20 } }, [4304] = { { 24, 8 } }, [2449] = { { 1, 10 } } },
        lots = { [5001] = { { 901, 1, 4800 } }, [5003] = { { 902, 1, 5500 } }, [5004] = { { 903, 1, 1900 } },
                 [5005] = { { 904, 1, 3000 } }, [5006] = { { 905, 1, 6200 } }, [5002] = { { 906, 1, 2000 } } },
        db = { minGain = 100, history = {
            { at = 99950, id = 5006, n = 1, paid = 6200, value = 9400, sold = 0, who = "Tester-Realm" },
            { at = 99900, id = 2770, n = 40, paid = 168, value = 400, sold = 40, who = "Tester-Realm" },
            { at = 98600, id = 3300, n = 12, paid = 900, value = 2760, sold = 12, who = "Tester-Realm" },
            { at = 60000, id = 4304, n = 8, paid = 192, value = 800, sold = 8, keep = true, who = "Tester-Realm" } } } }
end
local function vfIcons()
    local get = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(item)
        local r = { get(item) }
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        if r[1] then r[10] = "Interface\\Icons\\" .. (VF_ICONS[id] or "INV_Misc_QuestionMark") end
        return unpack(r, 1, 12)
    end
end
local function vfOpen(tab, quote)
    return function(ns, W)
        vfIcons()
        AuctionHouseFrame = nil -- the preview has no auction window to stand beside
        W.ScanAll(ns)
        for _, line in ipairs(ns.lines) do
            if line.id == 5006 then line.state = "bought" end
            if line.id == 5002 then line.state = "gone" end
        end
        if quote then
            for _, line in ipairs(ns.lines) do if line.id == 2770 then ns.Click(line) end end
            W.Fire("COMMODITY_PRICE_UPDATED", 4, 168)
        end
        W.now = W.now + 42
        ns.Window():Show()
        ns.ShowTab(tab)
        ns.Refresh()
    end
end
-- An enchanter at the auction house: gear that costs less than its dust, essence or shard.
VF_ICONS[10940], VF_ICONS[10938], VF_ICONS[10978] = "INV_Enchant_DustStrange", "INV_Enchant_EssenceMagicSmall", "INV_Enchant_ShardGlimmeringSmall"
VF_ICONS[11083], VF_ICONS[11082], VF_ICONS[11084] = "INV_Enchant_DustSoul", "INV_Enchant_EssenceAstralLarge", "INV_Enchant_ShardGlimmeringLarge"
VF_ICONS[6001], VF_ICONS[6002], VF_ICONS[6003], VF_ICONS[6004], VF_ICONS[6005] =
    "INV_Chest_Leather_04", "INV_Axe_09", "INV_Bracer_05", "INV_Staff_08", "INV_Boots_05"
local function vfDeSpec(locale)
    local items = { [10940] = { "Strange Dust", 1, 1, 20, 7 }, [10938] = { "Lesser Magic Essence", 2, 1, 10, 7 },
        [10978] = { "Small Glimmering Shard", 3, 1, 10, 7 }, [11083] = { "Soul Dust", 1, 1, 20, 7 },
        [11082] = { "Greater Astral Essence", 2, 1, 10, 7 }, [11084] = { "Large Glimmering Shard", 3, 1, 10, 7 },
        [6001] = { "Bandit Jerkin of the Monkey", 2, 310, 1, 4, 14 }, [6002] = { "Skullsplitter Tomahawk of Power", 3, 2100, 1, 2, 28 },
        [6003] = { "Wrangler's Wristbands of the Owl", 2, 520, 1, 4, 27 }, [6004] = { "Staff of the Shade", 3, 4400, 1, 2, 30 },
        [6005] = { "Scouting Boots of the Eagle", 2, 180, 1, 4, 12 } }
    return { locale = locale, items = items, money = 2340000, free = 11, enchanter = true,
        browse = { { 10940, 610 }, { 10938, 1450 }, { 10978, 9800 }, { 11083, 2400 }, { 11082, 3300 }, { 11084, 21500 },
                   { 6001, 320 }, { 6002, 12400 }, { 6003, 1500 }, { 6004, 16000 }, { 6005, 450 } },
        commodity = { [10940] = { { 610, 80 } }, [10938] = { { 1450, 22 } }, [10978] = { { 9800, 6 } }, [11083] = { { 2400, 40 } },
                      [11082] = { { 3300, 9 } }, [11084] = { { 21500, 3 } } },
        lots = { [6001] = { { 931, 3, 320 } }, [6002] = { { 932, 1, 12400 } }, [6003] = { { 933, 1, 1500 } },
                 [6004] = { { 934, 2, 16000 } }, [6005] = { { 935, 1, 450 } } },
        db = { minGain = 100 } }
end
local function vfDeOpen(ns, W)
    vfIcons()
    AuctionHouseFrame = nil
    W.ScanAll(ns)
    W.now = W.now + 42
    ns.Window():Show()
    ns.ShowView("d")
    ns.Refresh()
end

S.vendorflip = { default = { spec = vfSpec(), open = vfOpen(1) },
    quote = { spec = vfSpec(), open = vfOpen(1, true) },
    ru = { spec = vfSpec("ruRU"), open = vfOpen(1, true) },
    history = { spec = vfSpec(), open = vfOpen(2) },
    queue = { spec = vfSpec(), open = function(ns, W)
        vfOpen(1, true)(ns, W)
        local n = 0
        for _, line in ipairs(ns.Shown()) do
            if not line.state and line ~= ns.buy.line and n < 2 then n = n + 1; ns.Click(line) end
        end
        ns.Refresh()
    end },
    settings = { spec = vfSpec(), open = vfOpen(3) },
    -- a long list: the scroll bar shows beside the rows
    many = { spec = vfSpec(), open = function(ns, W)
        vfOpen(1)(ns, W)
        local base = {}
        for _, line in ipairs(ns.lines) do base[#base + 1] = line end
        for k = 1, 10 do
            for _, line in ipairs(base) do
                local copy = {}
                for key, v in pairs(line) do copy[key] = v end
                copy.state = nil
                ns.lines[#ns.lines + 1] = copy
            end
        end
        ns.Refresh()
    end },
    filters = { spec = vfSpec(), open = function(ns, W)
        vfOpen(3)(ns, W)
        local sc = ns.Window().settingsPage.scroll
        local sf = sc.scroll or sc
        sf:SetVerticalScroll(560)
    end },
    empty = { spec = { items = {} }, open = function(ns) ns.Window():Show(); ns.Refresh() end },
    disenchant = { spec = vfDeSpec(), open = vfDeOpen },
    disenchant_ru = { spec = vfDeSpec("ruRU"), open = vfDeOpen },
    disenchant_de = { spec = vfDeSpec("deDE"), open = vfDeOpen },
    noenchanter = { spec = vfSpec("ruRU"), open = function(ns, W) vfOpen(1)(ns, W); ns.ShowView("d") end },
    sidetabs = { spec = vfSpec("ruRU"), open = function(ns, W)
        vfOpen(1)(ns, W)
        local S2 = ns.Skin
        local crates = S2.Window(nil, "Gulli Waylaid Crates", S2.NARROW_W, S2.DOCK_H)
        local cp = S2.Window(nil, "Gulli Craft Profit", S2.NARROW_W, S2.DOCK_H)
        S2.SideAdd({ key = "Crates", order = 10, title = "Ящики", icon = "Interface\\Icons\\INV_Crate_01",
                     window = function() return crates end, badge = function() return 3 end })
        S2.SideAdd({ key = "CraftProfit", order = 20, title = "Craft Profit", icon = "Interface\\Icons\\INV_Misc_Herb_10",
                     window = function() return cp end })
        S2.SideOpen("Crates")
        S2.SideOpen("CraftProfit")
        S2.SideOpen("VendorFlip", true)
        ns.Refresh()
    end } }

-- My BiS List: an arms warrior at 60 wearing part of the pre-raid list, two better items in the bags.
local MB_ICON = { head = "INV_Helmet_03", neck = "INV_Jewelry_Necklace_07", shoulder = "INV_Shoulder_29", back = "INV_Misc_Cape_18",
    chest = "INV_Chest_Plate06", wrist = "INV_Bracer_07", hands = "INV_Gauntlets_26", waist = "INV_Belt_27", legs = "INV_Pants_04",
    feet = "INV_Boots_Plate_06", finger = "INV_Jewelry_Ring_15", trinket = "INV_Misc_Orb_02", ["2h"] = "INV_Sword_50",
    mh = "INV_Sword_27", ["1h"] = "INV_Sword_27", oh = "INV_Shield_05", held = "INV_Misc_Book_09", ranged = "INV_Weapon_Bow_08" }
local function mbOpen(ns, W, slot)
    local D = ns.Data
    C_Item.GetItemNameByID = function(id) return D.item[id] and D.item[id][7] or ("Item " .. id) end
    C_Item.GetItemIconByID = function(id) return "Interface\\Icons\\" .. (MB_ICON[D.item[id] and D.item[id][1]] or "INV_Misc_QuestionMark") end
    C_Item.GetItemQualityByID = function(id) return D.item[id] and D.item[id][2] or 1 end
    local l = D.lists.WARRIOR_ARMS.PRE
    W.worn = { [1] = l.head[1], [2] = l.neck[3], [3] = l.shoulder[3], [15] = l.back[1], [5] = l.chest[2], [9] = l.wrist[1],
               [16] = l.main[1], [11] = l.finger1[1], [13] = l.trinket1[2], [8] = l.feet[4] }
    W.items = { [l.legs[1]] = 1, [l.hands[3]] = 1 }
    for _, id in pairs(W.worn) do W.items[id] = (W.items[id] or 0) + 1 end
    -- head, cloak, chest and weapon are enchanted; the game names the enchants and gives their icons
    W.enchanted = { [1] = 1, [15] = 1, [5] = 1, [16] = 1 }
    local icon = { ench = "Spell_Holy_GreaterHeal", arcanum = "INV_Misc_Gem_02", kit = "INV_Misc_ArmorKit_17" }
    local names, icons = {}, {}
    for _, e in pairs(D.ench.WARRIOR_ARMS.PRE) do names[e[1]], icons[e[1]] = e[2], icon[e[3]] end
    C_Spell.GetSpellName = function(id) return names[id] end
    C_Spell.GetSpellTexture = function(id) return icons[id] and ("Interface\\Icons\\" .. icons[id]) or nil end
    -- stats for the bar beside the tabs: made up from the item id, so every item adds something
    W.char = { hit = 3, crit = 14.2, ap = 1124, shit = 1, scrit = 6.2, sd = 212, heal = 231 }
    C_Item.GetItemStats = function(link)
        local id = tonumber(link:match("item:(%d+)")) or 0
        return { ITEM_MOD_STRENGTH_SHORT = id % 13, ITEM_MOD_AGILITY_SHORT = id % 7,
                 ITEM_MOD_HIT_RATING_SHORT = id % 5 == 0 and 1 or nil, ITEM_MOD_INTELLECT_SHORT = id % 11,
                 ITEM_MOD_SPELL_POWER_SHORT = id % 17 }
    end
    ns.SetMySpec("WARRIOR_ARMS")
    ns.Toggle()
    ns.Show(slot or "head")
end
-- Buff Advisor: a Fury warrior in a raid with half the kit in the bags, and a raid of twelve.
local BA_ICON = { flask = "INV_Potion_62", elixir1 = "INV_Potion_33", elixir2 = "INV_Potion_32", elixir = "INV_Potion_33",
    drink = "INV_Drink_03", food = "INV_Misc_Food_14", main = "INV_Stone_SharpeningStone_05", off = "INV_Stone_02",
    camp = "INV_Misc_Bag_10", boss = "INV_Potion_24", combat = "INV_Potion_41", blasted = "INV_Potion_61",
    chili = "INV_Misc_Food_65", rune = "INV_Misc_Rune_04", bomb = "INV_Misc_Bomb_08", weapon = "INV_Stone_SharpeningStone_05" }
local function baOpen(ns, W, page)
    C_Item.GetItemNameByID = function(id) local it = ns.Item(id); return it and it.name or ("Item " .. id) end
    C_Item.GetItemIconByID = function(id)
        local it = ns.Item(id)
        return "Interface\\Icons\\" .. (BA_ICON[it and it.slot] or "INV_Misc_QuestionMark")
    end
    C_Spell.GetSpellName = function(id) return id == ns.WELL_FED and "Well Fed" or ("Spell " .. id) end
    W.instance = "raid"
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    local kit = ns.Kit()
    local by = {}
    for _, r in ipairs(kit) do by[r.slot] = r.pick end
    W.items = { [by.elixir1 or 0] = 3, [by.food or 0] = 12, [by.drink or 0] = 4 }
    W.auras.player = { { name = "Buff" .. (by.flask or 0), left = 5400 }, { name = "Buff" .. (by.elixir2 or 0), left = 95 } }
    if by.elixir2 then W.items[by.elixir2] = 2 end
    local names = ns.AuraNames()
    local flask, elixir = next(names.flask), next(names.elixir)
    local classes = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "WARRIOR", "PRIEST", "MAGE", "ROGUE" }
    local who = { "Gulliby", "Aldana", "Brom", "Cassia", "Derwen", "Elric", "Fenna", "Garrick", "Hilde", "Ivo", "Jorun", "Kestrel" }
    W.raid = {}
    for i, n in ipairs(who) do
        W.raid[i] = { name = n, class = classes[i], group = math.floor((i - 1) / 5) + 1, me = i == 1 }
        local a = {}
        if i % 4 ~= 2 then a[#a + 1] = { name = names.food, left = 900 } end
        if i % 3 ~= 0 then a[#a + 1] = { name = elixir, left = 900 } end
        if i % 5 == 0 then a[#a + 1] = { name = flask, left = 900 } end
        W.auras["raid" .. i] = a
    end
    ns.Invalidate()
    ns.Toggle()
    if page then ns.ShowPage(page) end
end
-- Buff Advisor's Raid page: a raid of forty with what each member drank and ate.
local function baRaid(ns, W, pick, flask)
    baOpen(ns, W)
    ns.SetBoss(256409)
    local boss = ns.Boss()
    local school = boss and boss[3]
    local names = ns.AuraNames()
    local flasks, elixirs = {}, {}
    for n, id in pairs(names.flask) do flasks[#flasks + 1] = { n = n, id = id } end
    for n, id in pairs(names.elixir) do elixirs[#elixirs + 1] = { n = n, id = id } end
    table.sort(flasks, function(a, b) return a.id < b.id end)
    table.sort(elixirs, function(a, b) return a.id < b.id end)
    local prot = {}
    for n, id in pairs((school and names.prot[school]) or names.prot.all or {}) do prot[#prot + 1] = { n = n, id = id } end
    table.sort(prot, function(a, b) return a.id < b.id end)
    local POTS = { "08", 12, 25, 30, 32, 41, 43, 44, 54, 61, 66, 92, 93, 94, 97, 32 }
    local classes = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN" }
    local who = { "Gulliby", "Aldana", "Brom", "Cassia", "Derwen", "Elric", "Fenna", "Garrick", "Hilde", "Ivo",
        "Jorun", "Kestrel", "Lysa", "Morwen", "Nils", "Odalys", "Perrin", "Quill", "Rhosyn", "Sigrun",
        "Tobias", "Ulrika", "Varek", "Wynne", "Xandre", "Ysolde", "Zoran", "Bartholomew", "Elowen", "Faramund",
        "Gwendolyn", "Hadrian", "Isolde", "Jareth", "Katarina", "Leofric", "Mirabel", "Nikolai", "Ottoline", "Peregrine" }
    W.raid = {}
    for i, n in ipairs(who) do
        W.raid[i] = { name = n, class = classes[(i * 7) % #classes + 1], group = math.floor((i - 1) / 5) + 1, me = i == 1 }
        local a = {}
        if i % 9 ~= 4 then a[#a + 1] = { name = names.food, left = i % 11 == 3 and 80 or 900 + i * 31, icon = "Interface\\Icons\\Spell_Misc_Food" } end
        if i % 3 == 1 and flasks[1] then
            local f = flasks[i % #flasks + 1]
            a[#a + 1] = { name = f.n, left = 4200 + i * 40, icon = "Interface\\Icons\\INV_Potion_" .. (i % 2 == 0 and 62 or 79) }
        end
        if i % 4 ~= 0 and prot[1] then a[#a + 1] = { name = prot[1].n, left = 2400, icon = "Interface\\Icons\\INV_Potion_24" } end
        local count = i == 3 and 8 or (i % 7 == 5 and 0 or (i * 5) % 6 + 1)
        for k = 1, count do
            local e = elixirs[(i * 3 + k * 5) % #elixirs + 1]
            a[#a + 1] = { name = e.n, left = (k == 2 and i % 6 == 1) and 70 or 600 + k * 240,
                          icon = "Interface\\Icons\\INV_Potion_" .. POTS[(e.id + k) % #POTS + 1] }
        end
        if i == 17 then a = { W.SECRET } end
        W.auras["raid" .. i] = a
    end
    ns.db.needFlask = flask and true or false
    ns.Invalidate()
    ns.ShowPage(2)
    ns.raidPick = pick
    ns.Refresh()
end
-- sample auction prices: most items have one, every seventh none
local baPrices = setmetatable({}, { __index = function(_, id)
    if type(id) ~= "number" or id % 7 == 0 then return nil end
    return 900 + (id * 37) % 64000
end })
local function baWith(spec) spec.auctionator = true; spec.prices = baPrices; return spec end
local baSpec = function() return baWith({ level = 60, class = "WARRIOR", tabs = { 5, 31, 15 }, worn = { [16] = 1, [17] = 2 } }) end
local baRogue = function() return baWith({ level = 60, class = "ROGUE", tabs = { 5, 31, 15 }, worn = { [16] = 1, [17] = 2 }, eng = 300 }) end
local baMage = function() return baWith({ level = 60, class = "MAGE", tabs = { 0, 31, 0 }, worn = { [16] = 1 } }) end
S.buffadvisor = { default = { spec = baSpec(), open = function(ns, W) baOpen(ns, W) end },
    boss = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.SetBoss(256409); ns.kitSlot = "boss"; ns.Refresh() end },
    slot = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.kitSlot = "elixir1"; ns.Refresh() end },
    raid = { spec = baSpec(), open = function(ns, W) baRaid(ns, W, "Brom") end },
    raidnone = { spec = baSpec(), open = function(ns, W) baRaid(ns, W, nil, true) end },
    raidsmall = { spec = baSpec(), open = function(ns, W) baOpen(ns, W, 2); ns.raidPick = "Aldana"; ns.Refresh() end },
    compare = { spec = baSpec(), open = function(ns, W) baOpen(ns, W, 3); ns.libType = "elixir"; ns.libPick = { 13452, 9206 }; ns.Refresh() end },
    library = { spec = baSpec(), open = function(ns, W) baOpen(ns, W, 3) end },
    settings = { spec = baSpec(), open = function(ns, W) baOpen(ns, W, 4) end },
    ring = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.db.hudLayout = "ring"; ns.ShowPage(4) end },
    fan = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.db.hudLayout = "fan"; ns.db.hudDir = "up"; ns.ShowPage(4) end },
    double = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.db.hudLayout = "double"; ns.db.hudDir = "down"; ns.ShowPage(4) end },
    column = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.db.hudDir = "down"; ns.ShowPage(4) end },
    view = { spec = baSpec(), open = function(ns, W) baOpen(ns, W); ns.SetView("PRIEST", 3); ns.Refresh() end },
    rogue = { spec = baRogue(), open = function(ns, W) baOpen(ns, W) end },
    healer = { spec = baWith({ level = 60, class = "PRIEST", tabs = { 0, 31, 0 }, worn = { [16] = 1 } }),
               open = function(ns, W) baOpen(ns, W); ns.kitSlot = "elixir1"; ns.Refresh() end },
    pinned = { spec = baWith({ level = 60, class = "PRIEST", tabs = { 0, 31, 0 }, worn = { [16] = 1 } }),
               open = function(ns, W)
                   baOpen(ns, W)
                   for _, s in ipairs({ "flask", "elixir1", "elixir2", "elixir3" }) do
                       local e = ns.KitEntry(s)
                       if e and e.pick then ns.PinItem(s, e.pick) end
                   end
                   ns.kitSlot = "elixir1"; ns.Refresh()
               end },
    extra = { spec = baWith({ level = 60, class = "PRIEST", tabs = { 0, 31, 0 }, worn = { [16] = 1 } }),
              open = function(ns, W)
                  baOpen(ns, W)
                  ns.kitMore = true
                  local x = ns.Kit().extra[1]
                  ns.kitSlot = x and x.slot or nil
                  ns.Refresh()
              end },
    crit = { spec = baMage(), open = function(ns, W) baOpen(ns, W); ns.kitSlot = "elixir2"; ns.Refresh() end },
    noprice = { spec = { level = 60, class = "WARRIOR", tabs = { 5, 31, 15 }, worn = { [16] = 1, [17] = 2 } },
                open = function(ns, W) baOpen(ns, W) end },
    tank = { spec = { level = 60, class = "WARRIOR", tabs = { 0, 5, 31 }, worn = { [16] = 1, [17] = 2 } },
             open = function(ns, W) baOpen(ns, W) end } }
for _, sc in pairs(S.buffadvisor) do sc.margin = 70 end

local mbSpec = function() return { level = 60, class = "WARRIOR", faction = "Alliance", spec = 71 } end
S.mybislist = { default = { spec = mbSpec(), open = function(ns, W) mbOpen(ns, W, "legs") end },
    caster = { spec = mbSpec(), open = function(ns, W) mbOpen(ns, W, "legs"); W.char.heal = 260; ns.ViewList("PRIEST_SHADOW", "PRE") end },
    -- a tank: defense, expertise, hit, crit and attack power in one row
    tank = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "head")
        W.char.def, W.char.exp = 396, 1.2
        ns.ViewList("PALADIN_PROTECTION", "T1")
    end },
    head = { spec = mbSpec(), open = function(ns, W) mbOpen(ns, W, "head") end },
    level = { spec = { level = 34, class = "PRIEST", faction = "Horde", spec = 258 }, open = function(ns, W)
        mbOpen(ns, W); W.worn = {}; ns.SetMySpec("PRIEST_SHADOW"); ns.SetMain("auto"); ns.Show("main") end },
    settings = { spec = mbSpec(), open = function(ns, W) mbOpen(ns, W); ns.ShowTab(3) end },
    -- the Sets tab: the tier 0.5 set, two pieces worn, three tier 0 pieces to make the next from
    sets = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W)
        local D = ns.Data
        C_Item.GetItemNameByID = function(id) return D.item[id] and D.item[id][7] or D.names[id] or ("Item " .. id) end
        W.worn[9], W.worn[6] = 226863, 226864
        W.items[226863], W.items[226864] = 1, 1
        W.worn[1], W.worn[3] = 16731, 16733
        W.items[16731], W.items[16733], W.items[16737] = 1, 1, 1
        W.tipLines[226857] = { "(2) Set: +200 Armor.",
            "(3) Set: Increases damage and healing done by magical spells and effects by up to 18.",
            "(4) Set: +40 Attack Power.",
            "(5) Set: When struck in combat has a 2% chance of shielding the wearer in a protective shield which will absorb 488 damage. Can only occur once every 30 sec.",
            "(6) Set: Your melee attacks have a chance to grant you 20 Strength for 10 sec.",
            "(8) Set: +8 All Resistances." }
        ns.setId = 1778
        ns.ShowTab(2)
    end },
    -- a crafted tier 1 set (Guardians of Hyjal patterns): a paladin with one Justice piece worn
    setscraft = { spec = { level = 60, class = "PALADIN", faction = "Horde", spec = 70 }, open = function(ns, W)
        mbOpen(ns, W); W.worn = { [10] = 273909 }; W.items = { [273909] = 1, [273911] = 1 }
        ns.SetMySpec("PALADIN_RETRIBUTION"); ns.SetMain("auto")
        local D = ns.Data
        C_Item.GetItemNameByID = function(id) return D.item[id] and D.item[id][7] or D.names[id] or ("Item " .. id) end
        W.tipLines[273908] = { "(2) Set: Increases your attack speed and casting speed by 1%.",
            "(3) Set: +20 Stamina.", "(4) Set: +12 Strength.", "(5) Set: +10 Holy damage." }
        ns.setId = 2106
        ns.ShowTab(2)
    end },
    setsmage = { spec = { level = 60, class = "MAGE", faction = "Horde", spec = 63 }, open = function(ns, W)
        mbOpen(ns, W); W.worn = {}; ns.SetMySpec("MAGE_FIRE"); ns.SetMain("auto")
        local D = ns.Data
        C_Item.GetItemNameByID = function(id) return D.item[id] and D.item[id][7] or D.names[id] or ("Item " .. id) end
        ns.ShowTab(2)
    end },
    four = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "neck")
        local ref = ns.CopyList("site:WARRIOR_ARMS:PRE")
        ns.ViewRefSet(ref)
        ns.OwnRemove(ref, "neck", ns.Resolve(ref).slots.neck[5])
        W.worn[2] = 18723
        ns.Refresh()
    end },
    offlist = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "neck")
        W.worn[2] = 18723
        ns.Refresh()
    end },
    own = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "legs")
        local ref = ns.CopyList("site:WARRIOR_ARMS:PRE")
        ns.RenameOwn(ref, "Arms: my dungeon set")
        ns.db.own[1].snap.head = 1
        ns.ViewRefSet(ref)
    end },
    -- the redesign: a click on an item opens the "where to get" strip under the table
    where = { spec = mbSpec(), open = function(ns, W)
        GulliDungeonJournal = { Name = function(key) return ns.Data.dungeons[key] or key end, Open = function() return true end }
        mbOpen(ns, W, "legs")
        ns.pick = ns.Shown().slots.legs[2]
        ns.Refresh()
    end },
    where_ru = { spec = { level = 60, class = "WARRIOR", faction = "Alliance", spec = 71, locale = "ruRU" }, open = function(ns, W)
        mbOpen(ns, W, "legs")
        ns.pick = ns.Shown().slots.legs[2]
        ns.Refresh()
    end },
    where_de = { spec = { level = 60, class = "WARRIOR", faction = "Alliance", spec = 71, locale = "deDE" }, open = function(ns, W)
        mbOpen(ns, W, "legs")
        ns.pick = ns.Shown().slots.legs[2]
        ns.Refresh()
    end },
    -- the enchant menu of a slot, on an own list of two versions with a pick of the player's
    enchant = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "main")
        local ref = ns.CopyList("site:WARRIOR_ARMS:PRE")
        ns.ViewRefSet(ref)
        ns.SetMain(ref)
        ns.Refresh()
        ns.OpenEnchant(select(1, ns.Parts()).card.ench.change)
    end },
    settings_own = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W)
        local ref = ns.CopyList("site:WARRIOR_ARMS:PRE")
        ns.RenameOwn(ref, "Arms: my dungeon set")
        ns.db.own[1].snap.head = 1
        ns.NewList("WARRIOR_FURY")
        ns.SetMain(ref)
        ns.ShowTab(3)
    end },
    settings_ru = { spec = { level = 60, class = "WARRIOR", faction = "Alliance", spec = 71, locale = "ruRU" }, open = function(ns, W)
        mbOpen(ns, W); ns.CopyList("site:WARRIOR_ARMS:PRE"); ns.ShowTab(3) end },
    settings_de = { spec = { level = 60, class = "WARRIOR", faction = "Alliance", spec = 71, locale = "deDE" }, open = function(ns, W)
        mbOpen(ns, W); ns.CopyList("site:WARRIOR_ARMS:PRE"); ns.ShowTab(3) end },
    add = { spec = mbSpec(), open = function(ns, W)
        mbOpen(ns, W, "legs")
        local ref = ns.CopyList("site:WARRIOR_ARMS:PRE")
        ns.ViewRefSet(ref)
        ns.OwnRemove(ref, "legs", ns.Resolve(ref).slots.legs[5])
        ns.OpenAdd(select(1, ns.Parts()).card.add)
    end } }
-- alone the window is a book: room for its cover
for _, sc in pairs(S.mybislist) do sc.margin = 70 end

-- Craftsman's Writ: a Friendly character with writs in the bags, two of them ready, and a plan.
local WR_NAMES = { [264011] = "Craftsman's Writ: Elixir of Ogre's Strength", [3391] = "Elixir of Ogre's Strength",
    [264012] = "Craftsman's Writ: Elixir of Wisdom", [3383] = "Elixir of Wisdom",
    [264056] = "Craftsman's Writ: Frost Protection Potion", [6050] = "Frost Protection Potion",
    [264037] = "Craftsman's Writ: Crafted Solid Shot", [8069] = "Crafted Solid Shot",
    [264116] = "Craftsman's Writ: Potion of Demonslaying", [9224] = "Potion of Demonslaying",
    [262888] = "Sealed Journeyman's Writ", [262889] = "Sealed Expert's Writ", [262890] = "Sealed Artisan's Writ" }
local function wrSpec(locale)
    return { locale = locale, names = WR_NAMES, rep = { 5, 6240 }, reset = 4 * 3600 + 23 * 60,
             bags = { [264011] = 1, [3391] = 1, [264012] = 1, [3383] = 1, [264056] = 1, [264037] = 1, [262889] = 2 },
             done = { [94316] = true },
             prices = { [264011] = 9000, [3391] = 2500, [264012] = 12000, [3383] = 4200, [264056] = 26000, [6050] = 9800,
                        [264037] = 14000, [8069] = 6, [264116] = 41000, [9224] = 22000, [262888] = 15000,
                        [262889] = 30000, [262890] = 52000 },
             db = { days = 3, goal = 6, history = {
                 { at = 90000, writ = 264116, rep = 200, paid = 63000, pouch = 15179, who = "Tester" },
                 { at = 80000, writ = 264011, rep = 75, paid = 0, pouch = 3490, who = "Tester" } } } }
end
local WR_ZONES = { [1416] = "Alterac Mountains", [1417] = "Arathi Highlands", [1418] = "Badlands", [1437] = "Wetlands",
    [1440] = "Ashenvale", [1447] = "Azshara" }
local function wrOpen(tab, plan)
    return function(ns)
        C_Map.GetMapInfo = function(id) return { name = WR_ZONES[id] or "Stranglethorn Vale" } end
        local get = C_Reputation.GetFactionDataByID
        C_Reputation.GetFactionDataByID = function(id)
            local d = get(id)
            if d then d.name = "Azeroth Commerce Authority" end
            return d
        end
        if plan then ns.Calculate() end
        ns.Window():Show()
        ns.ShowTab(tab)
        ns.Refresh()
    end
end
-- At the auction house in the middle of a step: its writs bought, part of its items.
local function wrBuying(ns)
    ns.atAH = true
    ns.db.live, ns.db.days = false, 5
    wrOpen(2, true)(ns)
    local b = ns.buy
    for i, line in ipairs(b.queue) do
        if line.part == "item" and line.n > 1 then
            for j = 1, i - 1 do b.queue[j].got = b.queue[j].n end
            line.got = math.floor(line.n / 2)
            b.i = i
            break
        end
    end
    ns.Refresh()
end
local function wrFind(text)
    return function(ns)
        wrOpen(3)(ns)
        if ns.SetWritFind then ns.SetWritFind(text) end
    end
end
-- A pinned plan on its second day, with yesterday's writ missed; mode "days", "buys", "list", "today".
-- Leading to the customers: one item still in the mailbox, one customer whose place is not known.
local function wrLead(tracker)
    return function(ns, W)
        W.bags[264023], W.bags[15869] = 1, 1
        W.bags[264037] = nil
        ns.NoteMailed(6050, 1)
        ns.Invalidate()
        wrOpen(1)(ns)
        ns.StartGuide()
        ns.SkipStage("accept")
        if tracker then ns.Window():Hide() end
        ns.Refresh()
    end
end
-- The guide before the route: at the mailbox with Gulli Mail there, or accepting the writs.
local function wrStage(stage)
    return function(ns, W)
        if stage == "mail" then
            GulliMail = { api = 1, IsOpen = function() return true end, Paused = function() return false end,
                          TakeWrits = function() return true end }
            ns.NoteMailed(6050, 1)
            ns.NoteMailed(264056, 1)
        end
        ns.Invalidate()
        wrOpen(1)(ns)
        ns.StartGuide()
        ns.Window():Hide()
        ns.Refresh()
    end
end
local function wrPinned(mode)
    return function(ns, W)
        ns.db.days, ns.db.goal = 5, 6
        wrOpen(2, true)(ns)
        ns.Skin.Toast = function() end
        ns.PinNow()
        W.now = (W.now or 0) + 86400
        W.done = {}
        ns.Invalidate()
        if mode == "buys" then ns.pinMode = "buys" end
        if mode == "list" then ns.PinShowList(true) end
        if mode == "compare" then ns.PinCompareStart() end
        ns.ShowTab(mode == "today" and 1 or 2)
        ns.Refresh()
    end
end
S.craftsmanswrit = { default = { spec = wrSpec(), open = wrOpen(1) },
    lead = { spec = wrSpec(), open = wrLead() },
    lead_ru = { spec = wrSpec("ruRU"), open = wrLead() },
    tracker = { spec = wrSpec(), open = wrLead(true), crop = "GulliCraftsmansWritTracker" },
    tracker_ru = { spec = wrSpec("ruRU"), open = wrLead(true), crop = "GulliCraftsmansWritTracker" },
    tracker_de = { spec = wrSpec("deDE"), open = wrLead(true), crop = "GulliCraftsmansWritTracker" },
    stage_mail = { spec = wrSpec(), open = wrStage("mail"), crop = "GulliCraftsmansWritTracker" },
    stage_mail_ru = { spec = wrSpec("ruRU"), open = wrStage("mail"), crop = "GulliCraftsmansWritTracker" },
    stage_mail_de = { spec = wrSpec("deDE"), open = wrStage("mail"), crop = "GulliCraftsmansWritTracker" },
    stage_accept = { spec = wrSpec(), open = wrStage("accept"), crop = "GulliCraftsmansWritTracker" },
    stage_accept_ru = { spec = wrSpec("ruRU"), open = wrStage("accept"), crop = "GulliCraftsmansWritTracker" },
    stage_accept_de = { spec = wrSpec("deDE"), open = wrStage("accept"), crop = "GulliCraftsmansWritTracker" },
    pin_days = { spec = wrSpec(), open = wrPinned("days") },
    pin_days_ru = { spec = wrSpec("ruRU"), open = wrPinned("days") },
    pin_days_de = { spec = wrSpec("deDE"), open = wrPinned("days") },
    pin_buys = { spec = wrSpec(), open = wrPinned("buys") },
    pin_buys_ru = { spec = wrSpec("ruRU"), open = wrPinned("buys") },
    pin_buys_de = { spec = wrSpec("deDE"), open = wrPinned("buys") },
    pin_list = { spec = wrSpec(), open = wrPinned("list") },
    pin_compare = { spec = wrSpec(), open = wrPinned("compare") },
    pin_compare_ru = { spec = wrSpec("ruRU"), open = wrPinned("compare") },
    pin_compare_de = { spec = wrSpec("deDE"), open = wrPinned("compare") },
    pin_list_de = { spec = wrSpec("deDE"), open = wrPinned("list") },
    pin_today = { spec = wrSpec(), open = wrPinned("today") },
    pin_today_ru = { spec = wrSpec("ruRU"), open = wrPinned("today") },
    pin_today_de = { spec = wrSpec("deDE"), open = wrPinned("today") },
    buying = { spec = wrSpec(), open = wrBuying },
    buying_ru = { spec = wrSpec("ruRU"), open = wrBuying },
    buying_de = { spec = wrSpec("deDE"), open = wrBuying },
    writs_find = { spec = wrSpec(), open = wrFind("wetlands") },
    writs_find_ru = { spec = wrSpec("ruRU"), open = wrFind("алхим") },
    ru = { spec = wrSpec("ruRU"), open = wrOpen(1) },
    de = { spec = wrSpec("deDE"), open = wrOpen(1) },
    plan = { spec = wrSpec(), open = wrOpen(2, true) },
    plan_ru = { spec = wrSpec("ruRU"), open = wrOpen(2, true) },
    plan_de = { spec = wrSpec("deDE"), open = wrOpen(2, true) },
    empty = { spec = { rep = { 5, 6240 } }, open = wrOpen(2) },
    writs = { spec = wrSpec(), open = wrOpen(3) },
    history = { spec = wrSpec(), open = wrOpen(4) },
    settings = { spec = wrSpec(), open = wrOpen(5) },
    settings_ru = { spec = wrSpec("ruRU"), open = wrOpen(5) },
    settings_de = { spec = wrSpec("deDE"), open = wrOpen(5) } }

-- Treasury: a tailor and enchanter, Friendly with the trade camp. The fake client names a recipe
-- "Spell<id>"; the names of tools/preview/.cache/treasury-names.lua show when that file is there.
local function trSpec(locale)
    return { locale = locale, level = 48, class = "MAGE", faction = "Alliance",
             profs = { [197] = 225, [333] = 180 },
             rep = { [2586] = { 5, 4200 }, [609] = { 4, 1200 }, [529] = { 6, 9800 }, [730] = { 6, 14000 },
                     [890] = { 6, 9800 }, [509] = { 5, 4000 } },
             currency = { [3402] = 640 }, items = { [2589] = 40, [2592] = 12 } }
end
-- The game's own words for the item types of the world drops: { armour, weapon, type -> name }.
local TR_TYPES = {
    en = { "Armor", "Weapon", { [401] = "Cloth", [402] = "Leather", [403] = "Mail", [404] = "Plate", [406] = "Shields",
        [400] = "Miscellaneous", [407] = "Librams", [408] = "Idols", [409] = "Totems", [200] = "One-Handed Axes",
        [201] = "Two-Handed Axes", [202] = "Bows", [203] = "Guns", [204] = "One-Handed Maces",
        [205] = "Two-Handed Maces", [206] = "Polearms", [207] = "One-Handed Swords", [208] = "Two-Handed Swords",
        [210] = "Staves", [213] = "Fist Weapons", [215] = "Daggers", [216] = "Thrown", [218] = "Crossbows",
        [219] = "Wands" } },
    ruRU = { "Доспехи", "Оружие", { [401] = "Ткань", [402] = "Кожа", [403] = "Кольчуга", [404] = "Латы", [406] = "Щиты",
        [400] = "Разное", [407] = "Манускрипты", [408] = "Идолы", [409] = "Тотемы", [200] = "Одноручные топоры",
        [201] = "Двуручные топоры", [202] = "Луки", [203] = "Огнестрельное", [204] = "Одноручное дробящее",
        [205] = "Двуручное дробящее", [206] = "Древковое", [207] = "Одноручные мечи", [208] = "Двуручные мечи",
        [210] = "Посохи", [213] = "Кистевое", [215] = "Кинжалы", [216] = "Метательное", [218] = "Арбалеты",
        [219] = "Жезлы" } },
    deDE = { "Rüstung", "Waffe", { [401] = "Stoff", [402] = "Leder", [403] = "Schwere Rüstung", [404] = "Platte",
        [406] = "Schilde", [400] = "Verschiedenes", [407] = "Buchbände", [408] = "Götzen", [409] = "Totems",
        [200] = "Einhandäxte", [201] = "Zweihandäxte", [202] = "Bogen", [203] = "Schusswaffen",
        [204] = "Einhandstreitkolben", [205] = "Zweihandstreitkolben", [206] = "Stangenwaffen",
        [207] = "Einhandschwerter", [208] = "Zweihandschwerter", [210] = "Stäbe", [213] = "Faustwaffen",
        [215] = "Dolche", [216] = "Wurfwaffen", [218] = "Armbrüste", [219] = "Zauberstäbe" } },
    zhCN = { "护甲", "武器", { [401] = "布甲", [402] = "皮甲", [403] = "锁甲", [404] = "板甲", [406] = "盾牌",
        [400] = "其它", [407] = "圣契", [408] = "神像", [409] = "图腾", [200] = "单手斧", [201] = "双手斧",
        [202] = "弓", [203] = "枪械", [204] = "单手锤", [205] = "双手锤", [206] = "长柄武器", [207] = "单手剑",
        [208] = "双手剑", [210] = "法杖", [213] = "拳套", [215] = "匕首", [216] = "投掷武器", [218] = "弩",
        [219] = "魔杖" } },
}
-- The game's class names where the previews show another language.
local TR_CLASSES = {
    ruRU = { WARRIOR = "Воин", PALADIN = "Паладин", HUNTER = "Охотник", ROGUE = "Разбойник", PRIEST = "Жрец",
             SHAMAN = "Шаман", MAGE = "Маг", WARLOCK = "Чернокнижник", DRUID = "Друид" },
    deDE = { WARRIOR = "Krieger", PALADIN = "Paladin", HUNTER = "Jäger", ROGUE = "Schurke", PRIEST = "Priester",
             SHAMAN = "Schamane", MAGE = "Magier", WARLOCK = "Hexenmeister", DRUID = "Druide" },
}
-- A level 60 character with some Reals, for the page of what they buy.
local function trReal(locale, class, reals)
    local spec = trSpec(locale)
    spec.level, spec.class = 60, class or "DRUID"
    spec.currency[3469] = reals or 85
    spec.items[272406] = 1
    return spec
end
local function trOpen(page, more, rank)
    return function(ns, W)
        UnitPVPRank = function() return rank and rank > 0 and rank + 4 or 0 end
        GetPVPRankInfo = nil
        local types = TR_TYPES[GetLocale()] or TR_TYPES.en
        C_Item.GetItemClassInfo = function(class) return class == 4 and types[1] or types[2] end
        C_Item.GetItemSubClassInfo = function(class, sub) return types[3][class * 100 + sub] end
        local ok, names = pcall(dofile, "tools/preview/.cache/treasury-names.lua")
        if ok and type(names) == "table" then
            C_Spell.GetSpellName = function(id) return names[id] or ("Spell" .. id) end
        end
        -- the data's own English names in place of the fake client's "Item<id>" and "Faction<id>"
        C_Item.GetItemNameByID = function(id) return ns.Data.names[id] or (ok and names["i" .. id]) or ("Item" .. id) end
        local real = C_Reputation.GetFactionDataByID
        C_Reputation.GetFactionDataByID = function(id)
            local d = real(id)
            if d and ns.factionRow[id] then d.name = ns.factionRow[id][2] end
            return d
        end
        C_CurrencyInfo.GetCurrencyInfo = function(id)
            if id == 3469 then
                return { quantity = W.currency[id] or 0, name = "Tarnished Undermine Real", maxQuantity = 250 }
            end
            if id == 515 then return { quantity = W.currency[id] or 0, name = "Darkmoon Prize Ticket" } end
            return { quantity = W.currency[id] or 0, name = "Merchant's Favor" }
        end
        local maps = { [1433] = "Redridge Mountains", [1434] = "Stranglethorn Vale", [1429] = "Elwynn Forest",
                       [1412] = "Mulgore" }
        C_Map.GetMapInfo = function(id) return { mapType = 3, name = maps[id] or ("Map" .. id) } end
        LOCALIZED_CLASS_NAMES_MALE = TR_CLASSES[GetLocale()]
        -- a price addon with a price for most items, and what a vendor pays, so the panel shows its sums
        Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id)
            if id % 11 == 0 then return nil end
            return (id % 97 + 3) * 137
        end } } }
        local info = C_Item.GetItemInfo
        C_Item.GetItemInfo = function(id)
            local name, link = info(id)
            -- no level: the data's own shows, as for an item the client has not loaded
            return name, link, 1, 1, 0, "", "", 20, "", 1, (id % 40 + 1) * 25
        end
        for i, r in ipairs(ns.lineRows[197]) do
            if r.learn <= 225 and i % 3 ~= 0 then W.known[r.spell] = true end
        end
        ns.Toggle()
        ns.ShowPage(page)
        if more then more(ns, W) end
    end
end
local function trWish(ns)
    local n = 0
    for _, r in ipairs(ns.lineRows[197]) do
        if n < 9 and r.learn > 150 and r.learn < 290 then
            ns.cdb.want[ns.WishKey(r)] = 1
            n = n + 1
        end
    end
    -- and two world drops
    for _, id in ipairs({ 871, 873 }) do
        if ns.Drop(id) then ns.cdb.want["i" .. id] = 1 end
    end
    ns.Invalidate()
    ns.Refresh()
end
-- At a vendor who sells some of the wishes: their patterns on his list, and a faction's pattern
-- wished too, so the strip shows money and Merchant's Favor.
local function trVendor(pick)
    return function(ns, W)
        trWish(ns)
        for _, e in ipairs(ns.repRows[2586]) do
            if e.spell > 0 and e.cur > 0 then ns.cdb.want[ns.WishKey(e)] = 1; break end
        end
        W.money, W.merchant = 520000, {}
        for key in pairs(ns.cdb.want) do
            local id = tonumber(key:match("^s(%d+)$"))
            local r = id and ns.bySpell[id]
            local pattern = r and ns.PatternOf(r)
            if pattern and #W.merchant < 3 then W.merchant[#W.merchant + 1] = { pattern, 4000 + 1500 * #W.merchant } end
        end
        W.Fire("MERCHANT_SHOW")
        ns.Invalidate()
        ns.Refresh()
        if pick then
            local side = select(7, ns.Parts())
            for _, v in ipairs(side.views or {}) do
                if v.wishNote == ns.L.NOTE_HERE then ns.ClickWish(v, "LeftButton"); break end
            end
        end
    end
end
local function trPick(ns)
    local _, P = ns.Parts()
    for _, v in ipairs(P.views) do
        if v.key and (v.recipe and #v.recipe.reagents > 2 or v.entry) then P.selected = v.key; break end
    end
    ns.Refresh()
end
-- A wish chosen in the panel at the right.
local function trSideWish(ns)
    local side = select(7, ns.Parts())
    if side and side.views and side.views[1] then ns.ClickWish(side.views[1], "LeftButton") end
end
-- A level 60 priest with honor and marks, for the PvP gear.
local function trPvp(locale)
    local spec = trSpec(locale)
    spec.level, spec.class = 60, "PRIEST"
    spec.currency[1792] = 14200
    spec.items[20560], spec.items[20559], spec.items[20558] = 12, 31, 8
    spec.items[272678] = 1
    return spec
end
-- The epic chest chosen: its panel tells the two steps.
local function trPvpPick(ns)
    local _, P = ns.Parts()
    for _, v in ipairs(P.views) do
        if v and v.entry and v.entry.role == "epic" and v.entry.slot == "chest" then P.selected = v.key; break end
    end
    ns.Refresh()
end
-- At the Darkmoon Faire: some tickets, a few cards of two decks, things to hand in, tier 1 passed.
local function trFair(locale)
    local spec = trSpec(locale)
    spec.level = 60
    spec.currency[515] = 64
    spec.rep[909] = { 4, 640 }
    for _, id in ipairs({ 19227, 19230, 19231, 19232, 19233, 19268, 19269, 19295, 11407 }) do spec.items[id] = 1 end
    spec.items[11407], spec.items[2314] = 5, 3
    return spec
end
-- A deck's trinket chosen: its panel lists the cards.
local function trFairPick(ns)
    local _, P = ns.Parts()
    for _, v in ipairs(P.views) do
        if v and v.entry and v.entry.item == 19288 then P.selected = v.key; break end
    end
    ns.Refresh()
end
local function trQuests(locale)
    local spec = trSpec(locale)
    spec.profs = { [333] = 320, [197] = 225 }
    spec.rep[2765] = { 5, 4000 }
    spec.items[274392] = 1
    spec.quests = { [96344] = true }
    return spec
end
local function trQuestPick(ns)
    ns.PickFaction(2765)
    local _, P = ns.Parts()
    for _, v in ipairs(P.views) do
        if v.entry and v.entry.quest and ns.RepState(v.entry) == "can" then P.selected = v.key; break end
    end
    ns.Refresh()
end
S.treasury = { default = { spec = trSpec(), open = trOpen(1) },
    -- the Darkmoon Faire: everything, the deck trinkets with one chosen, the turn-ins, the site list
    fair = { spec = trFair(), open = trOpen("fair") },
    fair_ru = { spec = trFair("ruRU"), open = trOpen("fair") },
    fair_de = { spec = trFair("deDE"), open = trOpen("fair") },
    fair_picked = { spec = trFair(), open = trOpen("fair", trFairPick) },
    fair_picked_ru = { spec = trFair("ruRU"), open = trOpen("fair", trFairPick) },
    fair_picked_de = { spec = trFair("deDE"), open = trOpen("fair", trFairPick) },
    fair_turnin_ru = { spec = trFair("ruRU"), open = trOpen("fair", function(ns) ns.PickFairPart("turnin") end) },
    -- the hand-ins with auction prices: a price a ticket, the cheapest first in each tier
    fair_prices_ru = { spec = (function()
        local spec = trFair("ruRU")
        spec.prices = { [11407] = 1450, [3486] = 2200, [2314] = 9900, [4582] = 3100, [3835] = 18000,
                        [5117] = 4500, [7945] = 52000, [11404] = 6200, [12644] = 31000, [15564] = 47500 }
        return spec
    end)(), open = trOpen("fair", function(ns) ns.PickFairPart("turnin") end) },
    fair_menu = { spec = trFair(), open = trOpen("fair", function(ns)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end) },
    ru = { spec = trSpec("ruRU"), open = trOpen(1) },
    de = { spec = trSpec("deDE"), open = trOpen(1) },
    all = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(0) end) },
    all_ru = { spec = trSpec("ruRU"), open = trOpen(1, function(ns) ns.PickLine(0) end) },
    picked = { spec = trSpec(), open = trOpen(1, trPick) },
    picked_ru = { spec = trSpec("ruRU"), open = trOpen(1, trPick) },
    picked_de = { spec = trSpec("deDE"), open = trOpen(1, trPick) },
    menu = { spec = trSpec(), open = trOpen(1, function(ns)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end) },
    enchant = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(333) end) },
    enchant_ru = { spec = trSpec("ruRU"), open = trOpen(1, function(ns) ns.PickLine(333) end) },
    enchant_de = { spec = trSpec("deDE"), open = trOpen(1, function(ns) ns.PickLine(333) end) },
    enchant_picked = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(333); ns.PickSlot("wrist"); trPick(ns) end) },
    search = { spec = trSpec(), open = trOpen(1, function(ns) ns.SetFind("silk") end) },
    all_slot = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(0); ns.PickSlot("chest") end) },
    rep_menu = { spec = trSpec(), open = trOpen(2, function(ns)
        ns.PickFaction(2586)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end) },
    -- a quest's rewards at a standing (Guardians of Hyjal): to do, in the bags, done
    rep_quest = { spec = trQuests(), open = trOpen(2, trQuestPick) },
    rep_quest_ru = { spec = trQuests("ruRU"), open = trOpen(2, trQuestPick) },
    rep_quest_de = { spec = trQuests("deDE"), open = trOpen(2, trQuestPick) },
    rep_picked = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(2586); trPick(ns) end) },
    rep_picked_ru = { spec = trSpec("ruRU"), open = trOpen(2, function(ns) ns.PickFaction(2586); trPick(ns) end) },
    slot = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(333); ns.PickSlot("weapon") end) },
    slot_ru = { spec = trSpec("ruRU"), open = trOpen(1, function(ns) ns.PickLine(333); ns.PickSlot("weapon") end) },
    slot_de = { spec = trSpec("deDE"), open = trOpen(1, function(ns) ns.PickLine(197); ns.PickSlot("chest") end) },
    missing = { spec = trSpec(), open = trOpen(1, function(ns) ns.SetPref("filter", "miss") end) },
    -- the page's own filters: only the high-end recipes, and the state list with its switches
    high = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickHigh(true) end) },
    filters = { spec = trSpec(), open = trOpen(1, function(ns)
        ns.PickLine(333); ns.PickHigh(true); ns.PickSource("drop")
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[2], drops[2].items())
    end) },
    filters_ru = { spec = trSpec("ruRU"), open = trOpen(1, function(ns)
        ns.PickLine(333); ns.PickHigh(true)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[2], drops[2].items())
    end) },
    filters_de = { spec = trSpec("deDE"), open = trOpen(1, function(ns)
        ns.PickForever(true)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[2], drops[2].items())
    end) },
    noprof = { spec = trSpec(), open = trOpen(1, function(ns) ns.PickLine(164) end) },
    rep = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(2586) end) },
    rep_ru = { spec = trSpec("ruRU"), open = trOpen(2, function(ns) ns.PickFaction(2586) end) },
    rep_de = { spec = trSpec("deDE"), open = trOpen(2, function(ns) ns.PickFaction(2586) end) },
    rep_line = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(2586); ns.PickRepLine(197) end) },
    rep_small = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(609) end) },
    -- what the Undermine Trader sells for Reals: this class's, every class's, a chosen row
    reals = { spec = trReal(), open = trOpen("real") },
    reals_ru = { spec = trReal("ruRU"), open = trOpen("real") },
    reals_de = { spec = trReal("deDE"), open = trOpen("real") },
    reals_all = { spec = trReal(), open = trOpen("real", function(ns) ns.PickRealClass(0) end) },
    reals_all_ru = { spec = trReal("ruRU"), open = trOpen("real", function(ns) ns.PickRealClass(0) end) },
    reals_all_de = { spec = trReal("deDE"), open = trOpen("real", function(ns) ns.PickRealClass(0) end) },
    reals_picked = { spec = trReal(), open = trOpen("real", trPick) },
    reals_picked_ru = { spec = trReal("ruRU"), open = trOpen("real", trPick) },
    reals_picked_de = { spec = trReal("deDE"), open = trOpen("real", trPick) },
    reals_menu = { spec = trReal(nil, "MAGE", 0), open = trOpen("real", function(ns)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end) },
    reals_slot_ru = { spec = trReal("ruRU", "SHAMAN", 240), open = trOpen("real", function(ns) ns.PickRealSlot("ranged") end) },
    -- the battlegrounds: Alterac Valley (no standing in the data), Warsong Gulch (an item per level
    -- bracket), Arathi Basin
    pvp = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(730) end) },
    pvp_ru = { spec = trSpec("ruRU"), open = trOpen(2, function(ns) ns.PickFaction(730) end) },
    pvp_de = { spec = trSpec("deDE"), open = trOpen(2, function(ns) ns.PickFaction(730) end) },
    pvp_picked = { spec = trSpec(), open = trOpen(2, function(ns)
        ns.PickFaction(730)
        local _, P = ns.Parts()
        for _, v in ipairs(P.views) do
            if v.entry and v.entry.kind == "mount" then P.selected = v.key end
        end
        ns.Refresh()
    end) },
    pvp_warsong = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(890) end) },
    pvp_arathi = { spec = trSpec(), open = trOpen(2, function(ns) ns.PickFaction(509) end) },
    -- the world drops: every slot, one slot by type, a type by level, a chosen row
    world = { spec = trSpec(), open = trOpen("world") },
    world_ru = { spec = trSpec("ruRU"), open = trOpen("world") },
    world_de = { spec = trSpec("deDE"), open = trOpen("world") },
    world_zh = { spec = trSpec("zhCN"), open = trOpen("world") },
    world_slot = { spec = trSpec(), open = trOpen("world", function(ns) ns.PickDropSlot("chest") end) },
    world_type = { spec = trSpec(), open = trOpen("world", function(ns) ns.PickDropType(207) end) },
    world_epic = { spec = trSpec(), open = trOpen("world", function(ns) ns.PickDropQuality(4) end) },
    world_picked = { spec = trSpec(), open = trOpen("world", function(ns) ns.PickDropSlot("twohand"); trPick(ns) end) },
    world_picked_ru = { spec = trSpec("ruRU"), open = trOpen("world", function(ns) ns.PickDropSlot("twohand"); trPick(ns) end) },
    -- tier 0: the filter on, the mark after the names, a piece in the panel
    world_t0 = { spec = trSpec(), open = trOpen("world", function(ns) ns.PickDropT0(true) end) },
    world_t0_ru = { spec = trSpec("ruRU"), open = trOpen("world", function(ns) ns.PickDropT0(true) end) },
    world_t0_waist_ru = { spec = trSpec("ruRU"), open = trOpen("world", function(ns) ns.PickDropSlot("waist") end) },
    world_t0_picked = { spec = trSpec(), open = trOpen("world", function(ns)
        ns.PickDropT0(true); local _, P = ns.Parts(); P.selected = "i16737"; ns.Refresh() end) },
    world_t0_picked_ru = { spec = trSpec("ruRU"), open = trOpen("world", function(ns)
        ns.PickDropT0(true); local _, P = ns.Parts(); P.selected = "i16737"; ns.Refresh() end) },
    world_t0_picked_de = { spec = trSpec("deDE"), open = trOpen("world", function(ns)
        ns.PickDropT0(true); local _, P = ns.Parts(); P.selected = "i16737"; ns.Refresh() end) },
    world_menu = { spec = trSpec(), open = trOpen("world", function(ns)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end) },
    -- the wish list is a panel at the right of every page; folded it is a strip
    wish = { spec = trSpec(), open = trOpen(1, trWish) },
    wish_ru = { spec = trSpec("ruRU"), open = trOpen(1, trWish) },
    wish_de = { spec = trSpec("deDE"), open = trOpen(1, trWish) },
    wish_picked = { spec = trSpec(), open = trOpen(1, function(ns) trWish(ns); trSideWish(ns) end) },
    wish_vendor = { spec = trSpec(), open = trOpen(1, trVendor()) },
    wish_vendor_ru = { spec = trSpec("ruRU"), open = trOpen(1, trVendor()) },
    wish_vendor_de = { spec = trSpec("deDE"), open = trOpen(1, trVendor()) },
    wish_vendor_picked = { spec = trSpec(), open = trOpen(1, trVendor(true)) },
    wish_vendor_picked_ru = { spec = trSpec("ruRU"), open = trOpen(1, trVendor(true)) },
    wish_folded = { spec = trSpec(), open = trOpen(1, function(ns) trWish(ns); ns.SetWishOpen(false) end) },
    wish_folded_ru = { spec = trSpec("ruRU"), open = trOpen("pvp", function(ns) trWish(ns); ns.SetWishOpen(false) end, 10) },
    wish_empty_ru = { spec = trSpec("ruRU"), open = trOpen(1) },
    wish_empty = { spec = trSpec(), open = trOpen(1) },
    -- the PvP gear: a priest of rank 10 with honor and some marks
    pvp_gear = { spec = trPvp(), open = trOpen("pvp", nil, 10) },
    pvp_gear_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", nil, 10) },
    pvp_gear_de = { spec = trPvp("deDE"), open = trOpen("pvp", nil, 10) },
    pvp_gear_zh = { spec = trPvp("zhCN"), open = trOpen("pvp", nil, 10) },
    pvp_rank13 = { spec = trPvp(), open = trOpen("pvp", function(ns) ns.PickPvpRank(13) end, 10) },
    pvp_weapons = { spec = trPvp(), open = trOpen("pvp", function(ns) ns.PickPvpChip("weapon") end, 10) },
    pvp_rewards_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", function(ns) ns.PickPvpChip("reward") end, 10) },
    pvp_new = { spec = trPvp(), open = trOpen("pvp", nil, 0) },
    -- the wish list by section (recipes, world drops, PvP, Reals), and the PvP tab with it folded
    pvp_sections_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", function(ns)
        trWish(ns)
        ns.cdb.want["i" .. ns.Data.real.rows[1][1]] = 1
        for _, set in ipairs(ns.PvpClassSets("mine")) do
            local e = set.pieces[1] and set.pieces[1].epic
            if e then ns.cdb.want["i" .. (type(e) == "table" and e.item or e)] = 1 break end
        end
        ns.Invalidate(); ns.Refresh()
    end, 0) },
    pvp_folded_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", function(ns) ns.SetWishOpen(false) end, 0) },
    pvp_folded = { spec = trPvp(), open = trOpen("pvp", function(ns) ns.SetWishOpen(false) end, 0) },
    pvp_bg_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", function(ns) ns.PickPvpSection("bg") end, 10) },
    pvp_bg_de = { spec = trPvp("deDE"), open = trOpen("pvp", function(ns) ns.PickPvpSection("bg") end, 10) },
    pvp_epic_picked = { spec = trPvp(), open = trOpen("pvp", trPvpPick, 10) },
    pvp_epic_picked_ru = { spec = trPvp("ruRU"), open = trOpen("pvp", trPvpPick, 10) },
    pvp_epic_picked_de = { spec = trPvp("deDE"), open = trOpen("pvp", trPvpPick, 10) },
    pvp_menu = { spec = trPvp(), open = trOpen("pvp", function(ns)
        local _, _, _, drops = ns.Parts()
        ns.OpenMenu(drops[1], drops[1].items())
    end, 10) } }

return S
