local FakeApi = dofile("tests/fakeapis.lua")
-- Run from the repository root: lua5.1 tests/bagspace/test.lua
local W = dofile("tests/bagspace/wow.lua")
local test, eq = W.test, W.eq

local ITEMS = {
    [1] = { name = "Broken Fang", quality = 0, price = 5, maxStack = 20 },
    [2] = { name = "Torn Hide", quality = 0, price = 50 },
    [3] = { name = "Worn Sword", quality = 1, price = 30, classID = 2 },
    [4] = { name = "Linen Cloth", quality = 1, price = 10, maxStack = 20, classID = 7 },
    [5] = { name = "Bread", quality = 1, price = 1, maxStack = 20, classID = 0 },
    [6] = { name = "Green Ring", quality = 2, price = 500, classID = 4 },
    [7] = { name = "Quest Thing", quality = 1, price = 0, classID = 12 },
    [6948] = { name = "Hearthstone", quality = 1, price = 0, classID = 15 },
    [8] = { name = "Herb", quality = 1, price = 2, maxStack = 20, classID = 7 },
}
local function bags()
    return {
        [0] = { size = 8, slots = {
            [1] = { id = 1, count = 3 }, [2] = { id = 2, count = 1 }, [3] = { id = 3, count = 1 },
            [4] = { id = 4, count = 15 }, [5] = { id = 4, count = 8 }, [6] = { id = 6, count = 1 },
            [7] = { id = 7, count = 1 }, [8] = { id = 6948, count = 1 } } },
        [1] = { size = 4, slots = { [1] = { id = 4, count = 5 }, [2] = { id = 5, count = 2 } } },
        [2] = { size = 4, family = 32, slots = { [1] = { id = 8, count = 3 } } },
    }
end

test("space counts normal bags only", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local free, total = ns.Space()
    eq(free, 2); eq(total, 12)
end)

test("merges fill the fullest stack from the emptiest", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local moves, freed = ns.Merges(ns.Items())
    eq(freed, 1, "28 cloth fit in two stacks of 20")
    eq(moves[1].from.slot, 1); eq(moves[1].from.bag, 1, "the 5 goes first")
    eq(moves[1].n, 5)
end)

test("the plan: grays always, white gear while short, other whites unticked; never quest items or better", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(7)
    local names = {}
    for _, it in ipairs(plan.items) do names[#names + 1] = it.name .. (it.checked and "+" or "-") end
    eq(table.concat(names, ","), "Broken Fang+,Torn Hide+,Worn Sword+,Bread-,Linen Cloth-,Linen Cloth-,Linen Cloth-")
    eq(#ns.Plan(6).items, 3, "with enough slots, no suggestions")
    local slots, value = ns.Summary(plan)
    eq(slots, 4, "1 merge + 3 items")
    eq(value, 15 + 50 + 30)
end)

test("white gear is left alone when the grays are enough", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(3)
    for _, it in ipairs(plan.items) do assert(it.name ~= "Worn Sword", "the sword is not needed") end
end)

test("protected items are never offered", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    GulliToolkit = { IsProtected = function(id) return id == 2 end }
    local plan = ns.Plan(6)
    for _, it in ipairs(plan.items) do assert(it.name ~= "Torn Hide") end
    GulliToolkit = nil
end)

test("OK deletes away from a vendor, sells at one, then merges stacks", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(6)
    plan.items[3].checked = false
    local sold, deleted = ns.Run(plan)
    eq(deleted, 1, "one delete per click"); eq(sold, 0)
    eq(W.deleted[1], 1)
    eq(#ns.Leftover(plan), 1, "the next one waits for the next click")
    W.Click()
    sold, deleted = ns.Run(plan)
    eq(deleted, 1); eq(W.deleted[2], 2)
    eq(W.bags[0].slots[3].id, 3, "the unticked sword stays")
    while #W.timers > 0 do W.RunTimers() end
    eq(W.bags[1].slots[1], nil, "the 5 cloth went into another stack")
    eq(W.bags[0].slots[4].count + W.bags[0].slots[5].count, 28)

    Fake({ bags = bags(), items = ITEMS })
    ns = Load()
    W.Fire("MERCHANT_SHOW")
    sold, deleted = ns.Run(ns.Plan(3))
    while #W.timers > 0 do W.RunTimers() end
    eq(sold, 2); eq(deleted, 0); eq(#W.sold, 2)
    eq(#W.deleted, 0)
end)

test("profession tools, fishing poles and equipment set items are never offered", function()
    local items = {
        [2901] = { name = "Mining Pick", quality = 1, price = 10, classID = 2 },
        [50] = { name = "Odd Pole", quality = 1, price = 10, classID = 2, subclassID = 20 },
        [51] = { name = "Set Helm", quality = 1, price = 10, classID = 4 },
        [52] = { name = "Old Axe", quality = 1, price = 10, classID = 2 },
    }
    Fake({ items = items, sets = { [0] = { [3] = true } }, bags = { [0] = { size = 4, slots = {
        [1] = { id = 2901, count = 1 }, [2] = { id = 50, count = 1 }, [3] = { id = 51, count = 1 },
        [4] = { id = 52, count = 1 } } } } })
    local ns = Load()
    local plan = ns.Plan(10)
    eq(#plan.items, 1)
    eq(plan.items[1].name, "Old Axe")
end)

test("a vendor sells in steps of 12; more than 12 says only the last 12 come back", function()
    local items, slots = {}, {}
    for i = 1, 15 do items[100 + i] = { name = "Junk" .. i, quality = 0, price = 1 }; slots[i] = { id = 100 + i, count = 1 } end
    Fake({ items = items, bags = { [0] = { size = 16, slots = slots } } })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    local plan = ns.Plan(1)
    eq(ns.ToSell(plan), 15)
    eq(ns.Run(plan), 15)
    eq(#W.sold, 12, "the first step")
    W.RunTimers()
    eq(#W.sold, 15)
    eq(#ns.Leftover(plan), 0)
end)

test("what the game did not delete is offered again", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(6)
    W.refuse = { [2] = true }
    ns.Run(plan)
    W.Click()
    ns.Run(plan)
    W.Click()
    ns.Run(plan)
    local left = ns.Leftover(plan)
    eq(#left, 1)
    eq(left[1].name, "Torn Hide")
end)

test("an unticked item stays out of later plans until /gbs reset", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(6)
    eq(plan.items[1].name, "Broken Fang")
    ns.SetKept(plan.items[1], true)
    for _, it in ipairs(ns.Plan(6).items) do assert(it.name ~= "Broken Fang") end
    eq(ns.KeptCount(), 1)
    SlashCmdList.GULLIBAGSPACE("reset")
    eq(ns.KeptCount(), 0)
    eq(ns.Plan(6).items[1].name, "Broken Fang")
end)

test("always-sell items come first, ticked", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    ns.J.SetAlways(5, true)
    local plan = ns.Plan(3)
    local bread
    for _, it in ipairs(plan.items) do if it.name == "Bread" then bread = it end end
    assert(bread and bread.checked and bread.tier == 1, "bread is junk now")
end)

test("an item worth more at the auction house is never ticked", function()
    Fake({ bags = bags(), items = ITEMS, ah = { [3] = 500 } })
    local ns = Load()
    local plan = ns.Plan(7)
    for _, it in ipairs(plan.items) do
        if it.name == "Worn Sword" then eq(it.checked, false); eq(it.ah, 500) end
    end
end)

test("Free 1 slot takes the cheapest junk in one click", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    W.Fire("UI_ERROR_MESSAGE", 3, "Inventory is full.")
    local it = ns.FreeOne()
    eq(it.name, "Broken Fang")
    eq(W.deleted[1], 1)
end)

-- Full normal bags (the herb bag keeps free slots) and a loot window with the given items.
local LOOT_ITEMS = {}
for k, v in pairs(ITEMS) do LOOT_ITEMS[k] = v end
LOOT_ITEMS[9] = { name = "Fur Cap", quality = 2, price = 80, classID = 4 }
LOOT_ITEMS[10] = { name = "Wolf Claw", quality = 2, price = 90, classID = 4 }
local function fullBags()
    local b = bags()
    b[1].slots[3] = { id = 2, count = 1 }
    b[1].slots[4] = { id = 3, count = 1 }
    return b
end
local function loot(list)
    GetNumLootItems = function() return #list end
    GetLootSlotLink = function(i) return "|Hitem:" .. list[i][1] .. ":0|h[x]|h" end
    GetLootSlotInfo = function(i) return 1, "x", list[i][2] or 1 end
end

test("two loot items that fit no stack need two slots, and the notice frees both", function()
    Fake({ bags = fullBags(), items = LOOT_ITEMS })
    local ns = Load()
    loot({ { 9 }, { 10 } })
    eq(ns.Space(), 0)
    eq(ns.LootShort(), 2)
    local items = ns.FreeItems(2)
    eq(#items, 2, "two items offered")
    W.Fire("UI_ERROR_MESSAGE", 3, "Inventory is full.")
    -- One delete per click: the first click frees one slot, the loot still misses one.
    W.Click()
    local _, deleted = ns.FreeSome(items)
    eq(deleted, 1)
    eq(ns.Space(), 1)
    eq(ns.LootShort(), 1, "one more slot missing")
    W.Click()
    ns.FreeSome(ns.FreeItems(ns.LootShort()))
    eq(ns.LootShort(), 0, "now everything fits")
    eq(#W.deleted, 2)
    ns.UpdatePopup()
    ns.LootClosed()
end)

test("loot joins a stack in WoW Forever's reagent bag", function()
    -- the normal bags are full and hold no cloth; the only room for cloth is the reagent bag
    local bags = { [0] = { size = 2, slots = { [1] = { id = 9, count = 1 }, [2] = { id = 10, count = 1 } } },
                   [5] = { size = 1, family = 2048, slots = { [1] = { id = 4, count = 15 } } } }
    NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4, 5
    Fake({ bags = bags, items = LOOT_ITEMS })
    local ns = Load()
    loot({ { 4, 5 } })
    eq(ns.Space(), 0, "the normal bags are full")
    eq(ns.LootShort(), 0, "5 cloth fit the 15/20 stack in the reagent bag")
    loot({ { 9 } })
    eq(ns.LootShort(), 1, "an item no stack takes still needs a slot")
    GetNumLootItems = function() return 0 end
end)

test("loot that joins its own stacks or a special bag needs no slot", function()
    Fake({ bags = fullBags(), items = LOOT_ITEMS })
    local ns = Load()
    C_Item.GetItemFamily = function(id) if id == 8 then return 32 end return 0 end
    loot({ { 1, 5 }, { 4, 25 }, { 8, 10 } })
    eq(ns.LootShort(), 0, "fang onto 3/20, cloth into 32 free, herbs into the herb bag")
    loot({ { 1, 30 } })
    eq(ns.LootShort(), 1, "17 fit the stack, 13 need a new one")
    GetNumLootItems = function() return 0 end
    eq(ns.LootShort(), nil, "no loot window")
    eq(#ns.FreeItems(), 1)
end)

test("nothing in combat", function()
    Fake({ bags = bags(), items = ITEMS, combat = true })
    local ns = Load()
    local sold, deleted = ns.Run(ns.Plan(6))
    eq(sold + deleted, 0)
end)

test("a hint when the bags are almost full, once", function()
    Fake({ bags = bags(), items = ITEMS })
    Load()
    W.Fire("BAG_UPDATE_DELAYED")
    W.Fire("BAG_UPDATE_DELAYED")
    eq(#W.printed, 1)
end)

test("the window and /gbs <n>", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    SlashCmdList.GULLIBAGSPACE("8")
    eq(ns.db.want, 8)
    ns.Refresh(true)
    eq(ns.Money(12345), "1g 23s", "no copper from 1 gold up, as in every module")
end)

test("every language has every key, with the same placeholders", function()
    Fake({})
    W.CheckLocales(Load())
end)

test("the hub gets a summary, a reset and a tip on each switch", function()
    Fake({})
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    for _, o in ipairs(reg.options) do assert(o.tip, "a tip for " .. o.label) end
    ns.db.popup = false
    reg.reset()
    eq(ns.db.popup, true)
    assert(reg.summary())
    local _, _, stat = reg.summary()
    eq(stat.ready, "BAGS", "the hub's Ready card shows the same: the tile gives way")
end)

-- Random bags: whatever space is asked for, quest items, keys, the hearthstone, protected items
-- and anything better than white are never offered.
test("random bags: never offer what must stay", function()
    math.randomseed(20261114)
    local offered = 0
    for round = 1, 300 do
        local items, list = {}, {}
        for id = 1, 30 do
            local it = { name = "Item " .. id, quality = math.random(0, 3), price = math.random(0, 3) * 10,
                         classID = ({ 0, 2, 4, 7, 12, 13, 15 })[math.random(7)], maxStack = math.random() < 0.5 and 20 or 1 }
            items[id] = it
        end
        items[6948] = { name = "Hearthstone", quality = 1, price = 0, classID = 15 }
        local slots = { [1] = { id = 6948, count = 1 } }
        for slot = 2, 16 do
            if math.random() < 0.8 then slots[slot] = { id = math.random(30), count = 1 } end
        end
        local protectedId = math.random(30)
        Fake({ bags = { [0] = { size = 16, slots = slots } }, items = items })
        GulliToolkit = { IsProtected = function(id) return id == protectedId end }
        local ok, err = pcall(function()
            local ns = Load()
            local plan = ns.Plan(math.random(1, 16))
            offered = offered + #plan.items
            for _, it in ipairs(plan.items) do
                local id = tonumber(it.name:match("^Item (%d+)$"))
                assert(id, "offered " .. it.name)
                local def = items[id]
                assert(id ~= protectedId, "offered a protected item")
                assert(def.classID ~= 12 and def.classID ~= 13, "offered a quest item or a key: " .. it.name)
                assert(def.quality <= 1, "offered " .. it.name .. " of quality " .. def.quality)
            end
        end)
        GulliToolkit = nil
        if not ok then error("round " .. round .. ": " .. tostring(err), 0) end
    end
    assert(offered > 100, "the rounds offered too little to prove anything: " .. offered)
end)

test("a junk item's tooltip line goes into the Gulli block and warns", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    ns.J.InstallMarks({ JUNK_TIP = "junk: sold at the vendor", ALWAYS_TIP = "on your \"always sell\" list" })
    ns.J.SetAlways(5, true)
    local l = ns.J.TipLines(5)[1]
    assert(l, "no line for a junk item")
    eq(l.group, "state"); eq(l.color, ns.Skin.WARN)
    assert(l.icon and l.left:match("^%u"), "an icon and a capital: " .. l.left)
    ns.J.SetAlways(5, false)
end)

-- Disenchant on a middle click ---------------------------------------------------------------

local DE_ITEMS = {
    [60] = { name = "Green Boots", quality = 2, price = 300, classID = 4 },
    [61] = { name = "Blue Sword", quality = 3, price = 900, classID = 2 },
    [62] = { name = "White Cap", quality = 1, price = 20, classID = 4 },
    [63] = { name = "Gray Rag", quality = 0, price = 2, classID = 4 },
    [64] = { name = "Green Shirt", quality = 2, price = 50, classID = 4, equipLoc = "INVTYPE_BODY" },
    [65] = { name = "Green Potion", quality = 2, price = 50, classID = 0 },
    [66] = { name = "Set Gloves", quality = 2, price = 50, classID = 4 },
    [67] = { name = "Kept Ring", quality = 3, price = 50, classID = 4 },
    [68] = { name = "Legend Axe", quality = 5, price = 50, classID = 2 },
}
local function deBags()
    local slots = {}
    for i = 0, 8 do slots[i + 1] = { id = 60 + i, count = 1 } end
    return { [0] = { size = 9, slots = slots } }
end
local function deFake(known, db)
    Fake({ bags = deBags(), items = DE_ITEMS, sets = { [0] = { [7] = true } },
           known = known == false and {} or { [13262] = true }, db = db })
    GulliToolkit = { IsProtected = function(id) return id == 67 end }
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    return ns
end

test("disenchant: only green, blue and purple gear, never what the junk rules keep", function()
    local ns = deFake()
    local yes = {}
    for slot = 1, 9 do
        local it = ns.DisenchantTarget(0, slot)
        if it then yes[#yes + 1] = it.name end
    end
    eq(table.concat(yes, ","), "Green Boots,Blue Sword")
    eq(ns.DisenchantTarget(-1, 1), nil, "not the bank")
    GulliToolkit = nil
end)

test("disenchant: nothing without Enchanting, with the switch off or in combat", function()
    local ns = deFake(false)
    eq(ns.DisenchantTarget(0, 1), nil, "no Enchanting")
    ns = deFake(true, { disenchant = false })
    eq(ns.DisenchantTarget(0, 1), nil, "switch off")
    ns = deFake()
    W.combat = true
    eq(ns.DisenchantTarget(0, 1), nil, "in combat")
    GulliToolkit = nil
end)

-- A bag item button as the game's bags make it.
local function slotButton(bag, slot)
    local b = W.stub()
    rawset(b, "GetBagID", function() return bag end)
    rawset(b, "GetID", function() return slot end)
    return b
end
local function tipFor(owner)
    rawset(GameTooltip, "_owner", owner)
    return GameTooltip
end

test("disenchant: the key is bound only while a bag item that can go shows its tooltip", function()
    local ns = deFake(true, { deKey = "N" })
    eq(W.Bound("N"), nil, "nothing bound before")
    local lines = ns.DisenchantTip(61, tipFor(slotButton(0, 2)))
    eq(W.Bound("N"), "GulliBagSpaceDisenchant")
    local b = ns.DisenchantButton()
    eq(b:GetAttribute("type"), "spell"); eq(b:GetAttribute("spell"), 13262)
    eq(b:GetAttribute("target-bag"), 0); eq(b:GetAttribute("target-slot"), 2)
    local last = lines[#lines]
    eq(last.group, "note")
    assert(last.left:match("^N"), "the line names the key: " .. tostring(last.left))
    ns.DisenchantTip(62, tipFor(slotButton(0, 3)))
    eq(W.Bound("N"), nil, "a white cap lets go of the key")
    ns.DisenchantTip(61, tipFor(slotButton(0, 2)))
    ns.HideDisenchant()
    eq(W.Bound("N"), nil, "the tooltip hid")
    GulliToolkit = nil
end)

test("disenchant: the tooltip says what a disenchant brings, only to an enchanter, with its own switch", function()
    local ns = deFake()
    -- the green boots are armour of item level 30: 75% of 1.5 Soul Dust, 20% of 1.5 Greater Astral
    -- Essence, 5% a Large Glimmering Shard
    ns.Skin.AuctionPrice = function(id) return ({ [11083] = 400, [11082] = 3000, [11084] = 10000 })[id] end
    C_Item.GetItemNameByID = function(id) return id == 11083 and "Soul Dust" or nil end
    local lines = ns.DisenchantValueLines(60)
    eq(#lines, 4, "the value and a line per material")
    eq(lines[1].group, "price"); eq(lines[1].left, ns.L.TIP_DE_VALUE)
    local worth = math.floor(0.75 * 1.5 * 400 + 0.2 * 1.5 * 3000 + 0.05 * 10000 + 0.5)
    eq(lines[1].right, ns.Skin.MoneyText(worth))
    eq(lines[2].left, "Soul Dust"); eq(lines[2].right, "x1.1"); eq(lines[2].sub, true)
    eq(lines[3].left, "...", "a name the client still loads"); eq(lines[3].right, "x0.3")
    eq(lines[4].right, "x0.1")
    -- any tooltip shows it, in a fight too; the key is another matter
    local other = W.stub()
    W.combat = true
    eq(#ns.DisenchantTip(60, other), 4)
    W.combat = false
    -- without prices the materials still show, with no sum
    ns.Skin.AuctionPrice = function() return nil end
    lines = ns.DisenchantValueLines(60)
    eq(#lines, 4); eq(lines[1].right, nil)
    -- with the Arcane Salvager's buff half a unit more of dust and essence
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return id == ns.Skin.DE_SALVAGER_AURA and {} or nil end }
    lines = ns.DisenchantValueLines(60)
    eq(lines[1].left, ns.L.TIP_DE_BOOSTED); eq(lines[2].right, "x1.5")
    C_UnitAuras = nil
    -- nothing for what cannot be disenchanted, with the switch off or without Enchanting
    eq(#ns.DisenchantValueLines(62), 0, "white"); eq(#ns.DisenchantValueLines(64), 0, "a shirt")
    eq(#ns.DisenchantValueLines(65), 0, "a potion"); eq(#ns.DisenchantValueLines(999), 0, "an unknown item")
    ns.db.deValue = false
    eq(#ns.DisenchantValueLines(60), 0)
    ns = deFake(false)
    eq(#ns.DisenchantValueLines(60), 0, "no Enchanting")
    GulliToolkit = nil
end)

test("disenchant: the skin's rule; what the client flags or the game refused is never offered", function()
    local ns = deFake()
    assert(ns.DisenchantTarget(0, 1), "the green boots")
    W.items[60].ilvl = 3
    eq(ns.DisenchantTarget(0, 1), nil, "under the lowest band")
    W.items[60].ilvl = 30
    W.items[61].subclassID = 20
    eq(ns.DisenchantTarget(0, 2), nil, "a fishing pole")
    W.items[61].subclassID = nil
    -- an item of the client's own list
    W.items[11288] = { name = "Flagged Wand", quality = 2, price = 5, classID = 2 }
    W.bags[0].slots[3] = { id = 11288, count = 1 }
    eq(ns.DisenchantTarget(0, 3), nil)
    -- the game refuses the boots after a press of the key: remembered
    SPELL_FAILED_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
    W.Fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_CANT_BE_DISENCHANTED)
    assert(ns.DisenchantTarget(0, 1), "a refusal with no press says nothing")
    ns.NoteDisenchantTry(60)
    W.Fire("UI_ERROR_MESSAGE", 50, "Inventory is weird")
    assert(ns.DisenchantTarget(0, 1), "another error")
    W.Fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_CANT_BE_DISENCHANTED)
    eq(ns.db.noDE[60], true)
    eq(ns.DisenchantTarget(0, 1), nil, "never offered again")
    eq(#ns.DisenchantValueLines(60), 0, "and no value in its tooltip")
    -- a refusal long after the press is not about it
    ns.NoteDisenchantTry(61)
    W.now = W.now + 10
    W.Fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_CANT_BE_DISENCHANTED)
    eq(ns.db.noDE[61], nil)
    -- the Enchanting skill is too low: passed over for the session, never remembered as refused
    SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL = "Your Enchanting skill is not high enough"
    ns.NoteDisenchantTry(61)
    W.Fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL)
    eq(ns.db.noDE[61], nil)
    eq(ns.deSkip[61], true, "skipped by the queue until /gbs reset")
    SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL = nil
    -- a broken save is no list; /gbs reset forgets
    SlashCmdList.GULLIBAGSPACE("reset")
    eq(next(ns.db.noDE), nil)
    eq(ns.deSkip[61], nil)
    assert(ns.DisenchantTarget(0, 1))
    SPELL_FAILED_CANT_BE_DISENCHANTED = nil
    GulliToolkit = nil
end)

test("disenchant: no key set, no binding", function()
    local ns = deFake()
    for _, line in ipairs(ns.DisenchantTip(61, tipFor(slotButton(0, 2)))) do eq(line.group, "price", "only the value lines") end
    ns.db.deValue = false
    eq(#ns.DisenchantTip(61, tipFor(slotButton(0, 2))), 0)
    eq(ns.Armed(), nil)
    GulliToolkit = nil
end)

test("disenchant: a fight lets go first, and nothing is bound in one", function()
    local ns = deFake(true, { deKey = "N" })
    ns.DisenchantTip(61, tipFor(slotButton(0, 2)))
    W.Fire("PLAYER_REGEN_DISABLED")
    eq(W.Bound("N"), nil, "let go before the lockdown")
    W.combat = true
    ns.DisenchantTip(61, tipFor(slotButton(0, 2)))
    eq(W.Bound("N"), nil, "never bound in a fight")
    GulliToolkit = nil
end)

test("disenchant: the item leaving its slot lets go of the key", function()
    local ns = deFake(true, { deKey = "N" })
    ns.DisenchantTip(61, tipFor(slotButton(0, 2)))
    W.bags[0].slots[2] = nil
    W.Fire("BAG_UPDATE_DELAYED")
    eq(W.Bound("N"), nil)
    GulliToolkit = nil
end)

test("disenchant: a bag addon's button without a bag id is found by its bag frame", function()
    local ns = deFake(true, { deKey = "ALT-B" })
    local frame = W.stub()
    rawset(frame, "GetName", function() return "Baganator_BackpackViewFrame" end)
    local button = W.stub()
    rawset(button, "GetParent", function() return frame end)
    rawset(button, "GetName", function() return nil end)
    rawset(button, "GetBagID", nil)
    ns.DisenchantTip(60, tipFor(button))
    eq(W.Bound("ALT-B"), "GulliBagSpaceDisenchant")
    eq(ns.DisenchantButton():GetAttribute("target-slot"), 1)
    -- an item shown anywhere else (a link, the auction house) never arms the key
    local other = W.stub()
    rawset(other, "GetName", function() return "AuctionHouseFrame" end)
    rawset(other, "GetParent", function() return nil end)
    ns.DisenchantTip(60, tipFor(other))
    eq(W.Bound("ALT-B"), nil)
    GulliToolkit = nil
end)

test("disenchant: the key button takes a key or a mouse button, right-click clears", function()
    local ns = deFake()
    local b = ns.KeyButton(W.stub())
    b:GetScript("OnClick")(b, "LeftButton")
    eq(b:GetText(), ns.L.KEY_PRESS)
    W.alt = true
    b:GetScript("OnKeyDown")(b, "N")
    W.alt = false
    eq(ns.db.deKey, "ALT-N")
    b:GetScript("OnClick")(b, "LeftButton")
    b:GetScript("OnClick")(b, "Button4")
    eq(ns.db.deKey, "BUTTON4")
    b:GetScript("OnClick")(b, "RightButton")
    eq(ns.db.deKey, nil)
    eq(b:GetText(), ns.L.KEY_NONE)
    GulliToolkit = nil
end)

test("disenchant: the switch in the hub turns it off at once", function()
    local opts
    Fake({ bags = deBags(), items = DE_ITEMS, known = { [13262] = true }, db = { deKey = "N" } })
    GulliToolkit = { Register = function(m) opts = m.options end }
    local ns = Load()
    local sw
    for _, o in ipairs(opts) do if o.icon == ns.OPT_ICON.disenchant then sw = o end end
    assert(sw and sw.get(), "on by default")
    ns.DisenchantTip(60, tipFor(slotButton(0, 1)))
    eq(W.Bound("N"), "GulliBagSpaceDisenchant")
    sw.set(false)
    eq(W.Bound("N"), nil, "off lets go of the key")
    eq(ns.DisenchantTarget(0, 1), nil)
    GulliToolkit = nil
end)

-- The bank helper ------------------------------------------------------------------------------

local BANK_ITEMS = {
    [1] = { name = "Broken Fang", quality = 0, price = 5, maxStack = 20 },
    [4] = { name = "Linen Cloth", quality = 1, price = 10, maxStack = 20, classID = 7 },
    [7] = { name = "Quest Thing", quality = 1, price = 0, classID = 12 },
    [20] = { name = "Pattern: Shirt", quality = 1, price = 50, classID = 9 },
    [21] = { name = "Big Sword", quality = 2, price = 900, classID = 2, subclassID = 8, minLevel = 40 },
    [22] = { name = "Plate Boots", quality = 2, price = 400, classID = 4, subclassID = 4, minLevel = 10 },
    [23] = { name = "Light Hide", quality = 1, price = 5, maxStack = 20, classID = 15 },
    [24] = { name = "Bread", quality = 1, price = 1, maxStack = 20, classID = 0 },
    [25] = { name = "Super Potion", quality = 1, price = 20, maxStack = 5, classID = 0, minLevel = 45 },
    [26] = { name = "Copper Ore", quality = 1, price = 5, maxStack = 20, classID = 7 },
    [6948] = { name = "Hearthstone", quality = 1, price = 0, classID = 15 },
}
local function bankBags()
    return {
        [0] = { size = 12, slots = {
            [1] = { id = 1, count = 3 }, [2] = { id = 4, count = 10 }, [3] = { id = 7, count = 1 },
            [4] = { id = 20, count = 1 }, [5] = { id = 21, count = 1 }, [6] = { id = 22, count = 1 },
            [7] = { id = 23, count = 4 }, [8] = { id = 24, count = 5 }, [9] = { id = 25, count = 2 },
            [10] = { id = 6948, count = 1 }, [11] = { id = 26, count = 3 } } },
        [-1] = { size = 4, slots = { [1] = { id = 23, count = 10 } } },
    }
end
local function bankFake(spec)
    spec = spec or {}
    Fake({ bags = bankBags(), items = BANK_ITEMS, level = 30, db = spec.db })
    ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { b, s } end }
    C_Item.IsBound = function() return false end
    BANK_CONTAINER, NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BANKBAGSLOTS = -1, 4, 5, 0
end
local function whys(list)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = e.id .. ":" .. e.why end
    return table.concat(out, " ")
end

test("bank: the plan lists what belongs in the bank, by reason", function()
    bankFake()
    local ns = Load()
    eq(whys(ns.BankPlan()), "23:stack 26:goods 4:goods 20:recipe 21:later 25:later 22:alt")
end)

test("bank: never quest items, junk, the hearthstone, protected or restocked items", function()
    bankFake()
    GulliToolkit = { Register = function() end, IsProtected = function(id) return id == 20 end }
    FakeApi.Restock({ list = { [26] = 20, ["best:food"] = 10 } })
    local ns = Load()
    local plan = whys(ns.BankPlan())
    for _, id in ipairs({ 1, 7, 6948, 20, 26, 24 }) do
        assert(not plan:find("%f[%d]" .. id .. ":"), id .. " must stay: " .. plan)
    end
    GulliToolkit = nil; FakeApi.Restock(nil)
end)

-- A bank window on the screen, as a bank addon draws it.
local function bankWindow(name)
    local f = W.stub()
    rawset(f, "IsVisible", function() return rawget(f, "_shown") == true end)
    rawset(f, "_shown", true)
    _G[name] = f
    return f
end

test("bank: off by default, a column on the bank window with the switch", function()
    bankFake()
    local win = bankWindow("BankFrame")
    local ns = Load()
    eq(ns.db.bank, false)
    W.Fire("BANKFRAME_OPENED")
    assert(not ns.BankFrame():IsShown(), "off: no column")
    ns.db.bank = true
    W.Fire("BANKFRAME_OPENED")
    assert(ns.BankFrame():IsShown(), "on: the column shows")
    eq(ns.BankWindow(), win)
    eq(ns.BankFrame().all.n, 7)
    win:GetScript("OnHide")()
    assert(not ns.BankFrame():IsShown(), "hides with the bank window")
    win:GetScript("OnShow")()
    assert(ns.BankFrame():IsShown(), "comes back with it")
    W.Fire("BANKFRAME_CLOSED")
    assert(not ns.BankFrame():IsShown(), "closes with the bank")
    BankFrame = nil
end)

test("bank: a bank addon's window by name wins, the game's hidden one does not count", function()
    bankFake({ db = { bank = true } })
    local game = bankWindow("BankFrame")
    rawset(game, "IsVisible", function() return false end)
    local eui = bankWindow("EUI_BankFrame")
    local ns = Load()
    W.Fire("BANKFRAME_OPENED")
    eq(ns.BankWindow(), eui)
    assert(ns.BankFrame():IsShown())
    EUI_BankFrame, BankFrame = nil, nil
end)

test("bank: one icon per item with the stacks added up", function()
    bankFake()
    local bags = bankBags()
    bags[0].slots[12] = { id = 4, count = 20 }
    Fake({ bags = bags, items = BANK_ITEMS, level = 30 })
    BANK_CONTAINER, NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BANKBAGSLOTS = -1, 4, 5, 0
    C_Item.IsBound = function() return false end
    local ns = Load()
    local groups = ns.BankGroups()
    local seen = {}
    for _, g in ipairs(groups) do
        assert(not seen[g.id], "one icon per item"); seen[g.id] = true
        if g.id == 4 then eq(g.count, 30); eq(#g.entries, 2) end
    end
    eq(#groups, 7)
end)

test("bank: a click banks every stack of the item, right-click never offers it, Bank all steps", function()
    bankFake({ db = { bank = true } })
    bankWindow("BankFrame")
    local ns = Load()
    W.Fire("BANKFRAME_OPENED")
    local icon = ns.BankFrame().icons[1]
    eq(icon.group.id, 23)
    icon:GetScript("OnClick")(icon, "LeftButton")
    eq(W.sold[1], 23, "moved into the bank")
    ns.RefreshBank()
    icon = ns.BankFrame().icons[1]
    icon:GetScript("OnClick")(icon, "RightButton")
    assert(ns.db.bankNever[26], "kept out")
    eq(ns.BankPlan()[1].id, 4)
    local all = ns.BankFrame().all
    all:GetScript("OnClick")(all)
    for _ = 1, 10 do W.RunTimers() end
    eq(#ns.BankPlan(), 0, "everything banked")
    eq(#W.sold, 6)
    SlashCmdList.GULLIBAGSPACE("reset")
    eq(next(ns.db.bankNever), nil, "reset brings it back")
    BankFrame = nil
end)

test("bank: nothing moves away from the bank or in a fight", function()
    bankFake({ db = { bank = true } })
    local ns = Load()
    local e = ns.BankPlan()[1]
    eq(ns.BankOne(e), false, "bank closed")
    W.Fire("BANKFRAME_OPENED")
    W.combat = true
    eq(ns.BankOne(e), false, "in a fight")
    W.combat = false
    eq(ns.BankOne(e), true)
end)

test("the hub's Tweaks page gets rows on the window's own saved keys", function()
    Fake({})
    local reg
    GulliToolkit = { Register = function(t) reg = t end }
    local ns = Load()
    GulliToolkit = nil
    local GROUPS = { level = true, quests = true, combat = true, loot = true, people = true, ui = true, requests = true }
    assert(#reg.tweaks >= 1)
    local seen = {}
    for _, o in ipairs(reg.tweaks) do
        assert(GROUPS[o.group], "a group of the page for " .. o.key)
        assert(type(o.label) == "string" and o.icon, "label and icon for " .. o.key)
        assert(not seen[o.key], "one row per key"); seen[o.key] = true
        o.set(true); eq(ns.db[o.key], true, o.key .. " on"); eq(o.get(), true)
        o.set(false); eq(ns.db[o.key], false, o.key .. " off"); eq(o.get(), false)
    end
    assert(seen.bank)
end)

-- Disenchant next: the queue, the button and the log -----------------------------------------

local Q_ITEMS = {
    [60] = { name = "Green Boots", quality = 2, price = 300, classID = 4 },
    [61] = { name = "Dear Boots", quality = 2, price = 5000, classID = 4 },
    [62] = { name = "Kept Boots", quality = 2, price = 300, classID = 4 },
    [63] = { name = "Epic Boots", quality = 4, price = 300, classID = 4 },
    [64] = { name = "Set Boots", quality = 2, price = 300, classID = 4 },
    [65] = { name = "Guarded Boots", quality = 2, price = 300, classID = 4 },
    [66] = { name = "Auction Boots", quality = 2, price = 300, classID = 4 },
    [67] = { name = "Cheap Boots", quality = 2, price = 10, classID = 4 },
    [68] = { name = "White Cap", quality = 1, price = 20, classID = 4 },
    [11083] = { name = "Soul Dust", quality = 1, price = 1, classID = 7 },
}
local MAT_PRICE = { [11083] = 400, [11082] = 3000, [11084] = 10000, [66] = 90000 }
local function qFake(spec)
    spec = spec or {}
    local slots = {}
    for i = 0, 8 do slots[i + 1] = { id = 60 + i, count = 1 } end
    Fake({ bags = { [0] = { size = 12, slots = slots } }, items = Q_ITEMS, sets = { [0] = { [5] = true } },
           known = spec.known == false and {} or { [13262] = true }, db = spec.db })
    GulliToolkit = { IsProtected = function(id) return id == 65 end }
    local ns = Load()
    W.Fire("PLAYER_LOGIN")
    ns.db.keep[62] = true
    if spec.prices ~= false then ns.Skin.AuctionPrice = function(id) return MAT_PRICE[id] end end
    return ns
end
local function ids(queue)
    local out = {}
    for _, it in ipairs(queue) do out[#out + 1] = it.id end
    return table.concat(out, ",")
end

test("disenchant next: only green and blue gear that gains over a vendor and the auction", function()
    local ns = qFake()
    -- one disenchant of green armour of item level 30 brings 1850, less the auction's cut
    local queue = ns.DisenchantQueue()
    eq(ids(queue), "67,60", "the biggest gain first; never dear, kept, epic, set, protected, auction or white")
    eq(queue[1].worth, 1758); eq(queue[1].other, 10)
    eq(queue[2].bag, 0); eq(queue[2].slot, 1)
    ns.SkipDisenchant(67)
    eq(ids(ns.DisenchantQueue()), "60", "skipped for the session")
    ns.deSkip = {}
    ns.db.noDE = { [60] = true }
    eq(ids(ns.DisenchantQueue()), "67", "what the game refused is never offered")
    GulliToolkit = nil
end)

test("disenchant next: nothing without prices, Enchanting or its switch", function()
    local ns = qFake({ prices = false })
    ns.Skin.AuctionPrice = function() return nil end
    eq(#ns.DisenchantQueue(), 0, "no prices")
    ns = qFake({ known = false })
    eq(#ns.DisenchantQueue(), 0, "no Enchanting")
    eq(ns.NextView().shown, false)
    ns = qFake({ db = { deQueue = false } })
    eq(#ns.DisenchantQueue(), 0, "switch off")
    eq(ns.NextView().shown, false)
    GulliToolkit = nil
end)

local function lootOf(list)
    GetNumLootItems = function() return #list end
    GetLootSlotLink = function(i) return list[i] and ("|cffffffff|Hitem:" .. list[i][1] .. "::::|h[x]|h|r") end
    GetLootSlotInfo = function(i) return 1, "x", list[i] and list[i][2] end
end

test("disenchant next: a press, its cast and its loot are one line of the log", function()
    local ns = qFake()
    lootOf({ { 11083, 2 }, { 11082, 1 } })
    -- a disenchant nobody pressed for (the game's own button) is not ours to log
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 0)
    ns.NoteDisenchantTry(60)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "cast", 13262)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 133)
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 0, "another unit or spell says nothing")
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("LOOT_READY")
    W.Fire("LOOT_READY")
    local log = ns.DisenchantLog()
    eq(#log, 1, "logged once")
    eq(log[1].id, 60); eq(log[1].mats[1][1], 11083); eq(log[1].mats[1][2], 2); eq(log[1].mats[2][1], 11082)
    eq(log[1].at, W.now)
    -- a loot that comes long after the cast is another loot
    ns.NoteDisenchantTry(67)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.now = W.now + ns.DE_CAST_WAIT + 1
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 1)
    -- a press whose cast never came does not claim a later one
    ns.NoteDisenchantTry(67)
    W.now = W.now + ns.DE_TRY_WAIT + 1
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 1)
    -- a secret spell id is left alone
    issecretvalue = function(v) return v == "hidden" end
    ns.NoteDisenchantTry(67)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", "hidden")
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 1)
    issecretvalue = nil
    -- the Arcane Salvager's buff is noted, and missed later
    eq(ns.SalvagerMissing(), false)
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return id == ns.Skin.DE_SALVAGER_AURA and {} or nil end }
    lootOf({ { 11083, 3 } })
    ns.NoteDisenchantTry(67)
    W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
    W.Fire("LOOT_READY")
    eq(#ns.DisenchantLog(), 2); eq(ns.DisenchantLog()[1].boost, true)
    eq(ns.SalvagerMissing(), false, "the buff is on")
    C_UnitAuras = nil
    eq(ns.SalvagerMissing(), true, "it gave more before and is off now")
    eq(ns.NextView().warn, true)
    local stats = ns.DisenchantStats()
    eq(stats.n, 2); eq(stats.mats[1][1], 11083); eq(stats.mats[1][2], 5); eq(stats.mats[2][2], 1)
    -- other addons get copies
    local got = GulliBagSpace.Disenchants()
    eq(GulliBagSpace.api, 1); eq(#got, 2); eq(got[2].id, 60); eq(got[1].boost, true)
    got[2].mats[1][2] = 99
    eq(ns.DisenchantLog()[2].mats[1][2], 2, "a copy")
    GulliToolkit = nil
end)

test("disenchant next: the log keeps its newest lines, and a broken save is read as empty", function()
    local ns = qFake({ db = { deLog = "broken" } })
    eq(#ns.DisenchantLog(), 0); eq(ns.DisenchantStats().n, 0); eq(#GulliBagSpace.Disenchants(), 0)
    ns.db.deLog = { "x", { id = 1 }, { id = 60, at = "?", mats = { "y", { 11083, 2 } } } }
    eq(ns.DisenchantStats().n, 1)
    eq(#GulliBagSpace.Disenchants(), 1); eq(GulliBagSpace.Disenchants()[1].at, 0)
    ns.db.deLog = {}
    lootOf({ { 11083, 1 } })
    for i = 1, ns.DE_LOG_MAX + 5 do
        ns.NoteDisenchantTry(1000 + i)
        W.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
        W.Fire("LOOT_READY")
    end
    eq(#ns.DisenchantLog(), ns.DE_LOG_MAX)
    eq(ns.DisenchantLog()[1].id, 1000 + ns.DE_LOG_MAX + 5, "newest first")
    GulliToolkit = nil
end)

test("disenchant next: the button is aimed at the first item, again after the bags change, never in a fight", function()
    local ns = qFake()
    ns.Toggle()
    local v = ns.NextView()
    eq(v.shown, true); eq(v.item.id, 67); eq(v.more, 1)
    assert(#v.lines >= 3, "worth, the other way, the log")
    eq(ns.NextButton(), nil, "no secure button before the mouse asks for it")
    eq(ns.NextOver(), true)
    local b, it = ns.NextButton()
    eq(b:GetAttribute("type"), "spell"); eq(b:GetAttribute("spell"), 13262)
    eq(b:GetAttribute("target-bag"), 0); eq(b:GetAttribute("target-slot"), 8); eq(it.id, 67)
    eq(b:GetAttribute("type2"), nil, "the right button casts nothing")
    -- the press names the item for the log; the down half of a click says nothing
    b:GetScript("PostClick")(b, "LeftButton", true)
    eq(ns.dePress, nil)
    b:GetScript("PostClick")(b, "LeftButton", false)
    eq(ns.dePress.id, 67)
    -- the item is gone: the button moves on to the next one
    W.bags[0].slots[8] = nil
    ns.OnBags()
    b, it = ns.NextButton()
    eq(it.id, 60); eq(b:GetAttribute("target-slot"), 1)
    -- a fight: hidden before the lockdown, and nothing changes in it
    W.Fire("PLAYER_REGEN_DISABLED")
    eq(b:IsShown(), false)
    W.combat = true
    eq(ns.NextOver(), false)
    eq(b:IsShown(), false)
    W.combat = false
    -- Skip passes the item over
    ns.SkipDisenchant(60)
    eq(ns.NextView().item, nil); eq(ns.NextOver(), false)
    GulliToolkit = nil
end)

test("an enchanter's junk keeps bound gear that is better disenchanted, with its switch", function()
    local ns = qFake()
    local it = { id = 60, quality = 2, price = 300, classID = 4, subclassID = 4, bound = true, count = 1 }
    local tier, why = ns.Tier(it)
    eq(tier, nil); eq(why, "disenchant")
    ns.db.deKeep = false
    eq(ns.Tier(it), 2, "the switch off: plate a priest cannot wear goes")
    ns.db.deKeep = true
    ns = qFake({ known = false })
    eq(ns.Tier(it), 2, "no Enchanting")
    GulliToolkit = nil
end)

test("junk rules keep gear whose look the player still collects", function()
    Fake({})
    local ns = Load()
    local gray = { id = 77, quality = 0, price = 5, classID = 4, subclassID = 1 }
    eq(ns.J.Tier(gray), 1, "gray gear is junk")
    GulliToolkit = { KeepsAppearance = function(id) return id == 77 end }
    eq(ns.J.Tier(gray), nil, "a new look stays")
    eq(ns.J.Tier({ id = 78, quality = 0, price = 5, classID = 4, subclassID = 1 }), 1, "others still go")
    GulliToolkit = nil
end)

test("full bags with stacks to merge still offer an item for each slot the loot needs", function()
    local b = { [0] = { size = 4, slots = { [1] = { id = 1, count = 3 }, [2] = { id = 2, count = 1 },
        [3] = { id = 4, count = 5 }, [4] = { id = 4, count = 5 } } } }
    Fake({ bags = b, items = ITEMS })
    local ns = Load()
    b[0].slots[1] = { id = 3, count = 1 } -- white gear goes only while slots are short
    b[0].slots[2] = { id = 7, count = 1 }
    eq(#ns.FreeItems(1), 1, "the notice does not merge, so the merge frees nothing for it")
end)

test("what the player kept is never merged into a stack that goes", function()
    local b = { [0] = { size = 4, slots = { [1] = { id = 2, count = 1 }, [2] = { id = 4, count = 12 },
        [3] = { id = 4, count = 5 } } } }
    Fake({ bags = b, items = ITEMS })
    local ns = Load()
    local plan = ns.Plan(4)
    for _, it in ipairs(plan.items) do it.checked = it.id == 2 or (it.id == 4 and it.count == 12) end
    ns.Run(plan)
    for _ = 1, 10 do W.RunTimers() end
    eq(b[0].slots[3].count, 5, "the 5 cloth stay apart")
    W.Click()
    b[0].slots[2].count = 14 -- more was looted onto it since the preview
    local _, deleted = ns.Run(plan)
    eq(deleted, 0, "a stack that grew is not deleted")
end)

test("a merge waits for a locked slot", function()
    local b = { [0] = { size = 4, slots = { [1] = { id = 4, count = 12 }, [2] = { id = 4, count = 5 } } } }
    Fake({ bags = b, items = ITEMS })
    local ns = Load()
    local info, locked = C_Container.GetContainerItemInfo, true
    C_Container.GetContainerItemInfo = function(...)
        local i = info(...)
        if i then i.isLocked = locked end
        return i
    end
    ns.StartMerges((ns.Merges(ns.Items())))
    eq(b[0].slots[1].count, 12)
    locked = false
    W.RunTimers()
    eq(b[0].slots[1].count, 17)
end)

test("a vendor left without MERCHANT_CLOSED is closed", function()
    Fake({ bags = bags(), items = ITEMS })
    local ns = Load()
    W.Fire("MERCHANT_SHOW")
    eq(ns.atMerchant, true)
    W.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", ns.Skin.PlaceKind("merchant"))
    eq(ns.atMerchant, false); eq(ns.J.atVendor, false)
end)

test("the bank is every tab WoW Forever has, never the keyring", function()
    Fake({})
    local ns = Load()
    local enum, idx = Enum, { Keyring = -1 }
    for i = 1, 9 do idx["CharacterBankTab_" .. i] = 5 + i end
    Enum = setmetatable({ BagIndex = idx }, { __index = enum })
    local out = ns.BankContainers()
    Enum = enum
    eq(table.concat(out, " "), "6 7 8 9 10 11 12 13 14")
end)

W.finish()
