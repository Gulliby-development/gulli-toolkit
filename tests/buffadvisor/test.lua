-- Tests of Gulli-BuffAdvisor: lua5.1 tests/buffadvisor/test.lua
local W = dofile("tests/buffadvisor/wow.lua")
local test, eq = W.test, W.eq

local function entry(ns, slot)
    for _, r in ipairs(ns.Kit()) do if r.slot == slot then return r end end
end
local function enter(ns)
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    return ns
end
-- A warrior with nothing: what the kit picks, to build other states from.
local function picks(spec)
    spec = spec or {}
    spec.class = spec.class or "WARRIOR"
    Fake(spec)
    local ns = enter(Load())
    local out = {}
    for _, r in ipairs(ns.Kit()) do out[r.slot] = r.pick end
    out.fed = ns.AuraNames().food
    return out
end

test("every language has every text", function()
    Fake({})
    local ns = Load()
    W.CheckLocales(ns)
    for _, slot in ipairs(ns.SLOTS) do assert(ns.L["SLOT_" .. slot], "a name for " .. slot) end
    for _, c in ipairs(ns.CONTEXTS) do assert(ns.L["CTX_" .. c:upper()], "a name for " .. c) end
    for _, raid in ipairs(ns.RAIDS) do assert(ns.L["RAID_" .. raid.key], raid.key) end
end)

test("the data: every item has a slot of the kit and a name, every class three specs", function()
    Fake({})
    local ns = Load()
    local D = ns.Data()
    local slots = { elixir = true }
    for _, s in ipairs(ns.SLOTS) do slots[s] = true end
    local n = 0
    for id, it in pairs(D.items) do
        n = n + 1
        assert(type(it.name) == "string" and it.name ~= "", "a name for " .. id)
        assert(type(it.slot) == "string", "a slot for " .. id)
    end
    assert(n > 300, "the whole list: " .. n)
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        eq(#D.weights[class], 3, class)
    end
    for item, row in pairs(D.recipes) do
        assert(type(row.r) == "table" and #row.r > 0, "reagents of " .. item)
    end
end)

test("loading and entering the game cost nothing: no data, no window, no button, no timer", function()
    Fake({ class = "WARRIOR", hub = true })
    local ns = Load()
    local frames = #W.frames
    W.calls = 0
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    for _ = 1, 10 do
        W.Fire("BAG_UPDATE_DELAYED")
        W.Fire("UNIT_AURA", "player")
        W.Fire("GET_ITEM_INFO_RECEIVED", 13510, true)
    end
    W.now = W.now + 5
    W.RunTimers()
    eq(ns.data, nil, "the data is not built")
    eq(W.calls, 0, "no game call about an item or an aura")
    eq(#W.frames, frames, "no frame made after the files ran")
    eq(#W.timers, 0, "no timer waits")
    eq((ns.Parts()).page, nil, "the window is not built")
    eq(ns.BookParts(), nil, "nor its cover")
    eq(GulliBuffAdvisorHud, nil)
    eq(ns.HudShown(), false, "the satchel starts hidden")
end)

test("the kit: a slot's state follows the bags and the buffs", function()
    local p = picks()
    assert(p.flask and p.elixir1 and p.food, "a warrior's kit has a flask, an elixir and food")
    Fake({ class = "WARRIOR", items = { [p.elixir1] = 3, [p.food] = 20 },
           auras = { player = { { name = p.fed, left = 1500 } } } })
    local ns = enter(Load())
    local e = entry(ns, "elixir1")
    eq(e.state, "bag"); eq(e.use, p.elixir1); eq(e.count, 3)
    local f = entry(ns, "food")
    eq(f.state, "on"); eq(f.left, 1500)
    eq(entry(ns, "elixir2").state, "none", "nothing in the bags")
    eq(entry(ns, "flask").state, "idle", "a flask is optional outside a raid")
    eq(ns.Next().slot, "elixir1", "the next thing to use")
    local act = ns.UseAction(ns.Next())
    eq(act.type, "item"); eq(act.item, "item:" .. p.elixir1)
    local on, of, missing = ns.KitTotals()
    eq(on, 1); eq(missing >= 1, true)
    assert(of >= 3, "the slots that count")
    -- the buff's last minutes
    W.auras.player[1].left = 60
    ns.Invalidate("auras")
    eq(entry(ns, "food").state, "soon")
    -- and gone
    W.auras.player = {}
    ns.Invalidate("auras")
    eq(entry(ns, "food").state, "bag")
    eq(ns.Next().slot, "elixir1", "the kit's order")
end)

test("what is read is kept until its event", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 5 } })
    local ns = enter(Load())
    ns.Kit()
    W.calls = 0
    for _ = 1, 20 do ns.Kit(); ns.Next(); ns.KitTotals() end
    eq(W.calls, 0, "asked once")
    W.items[p.food] = 0
    eq(entry(ns, "food").state, "bag", "until the bags say so")
    W.Fire("BAG_UPDATE_DELAYED")
    ns.Invalidate("bags")
    eq(entry(ns, "food").state, "none")
end)

test("a weapon slot is used onto its hand", function()
    Fake({})
    local ns = enter(Load())
    local act = ns.UseAction({ slot = "main", use = 12404 })
    eq(act.type, "macro")
    eq(act.macrotext, "/use item:12404\n/use 16")
    eq(ns.UseAction({ slot = "off", use = 12404 }).macrotext, "/use item:12404\n/use 17")
    eq(ns.UseAction({ slot = "food" }), nil, "nothing in the bags, nothing to click")
end)

test("the context: auto follows where the character is, the player's pick wins", function()
    Fake({ class = "WARRIOR", level = 30 })
    local ns = enter(Load())
    eq(ns.Context(), "level")
    W.level = 60; eq(ns.Context(), "dungeon")
    W.instance = "raid"; eq(ns.Context(), "raid")
    W.instance = "party"; eq(ns.Context(), "dungeon")
    ns.SetPref("context", "raid")
    eq(ns.Context(), "raid")
    eq(entry(ns, "flask").optional, false, "in a raid the flask counts")
end)

test("budget takes a cheaper item only with prices; the switch changes the pick list, never breaks it", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local best = entry(ns, "elixir1").pick
    ns.SetPref("budget", true)
    local e = entry(ns, "elixir1")
    assert(e.pick, "still a pick")
    eq(e.best, best, "and the best one is still named")
end)

test("the spec: the talent tab with the most points, else the player's pick", function()
    Fake({ class = "WARRIOR", tabs = { 5, 31, 15 } })
    local ns = enter(Load())
    eq(ns.SpecIndex(), 2)
    ns.SetSpec(3)
    eq(ns.SpecIndex(), 3)
    eq(GulliBuffAdvisorCharDB.spec, 3)
    eq(ns.SpecName(2), "Tab2", "the game's name")
end)

test("a raid boss in the target becomes the kit's boss", function()
    Fake({ class = "WARRIOR", instance = "raid", target = 256409 })
    local ns = enter(Load())
    W.Fire("PLAYER_TARGET_CHANGED")
    local b = ns.Boss()
    eq(b[1], 256409); eq(b[3], "nature")
    local e = entry(ns, "boss")
    assert(e, "a protection slot")
    local it = ns.Item(e.pick)
    assert(it.school == "nature" or it.school == nil or it.absorbs, "for the boss's school")
end)

test("a hidden aura is never read as missing", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 5 }, combat = true, hiding = true,
           auras = { player = { W.SECRET } } })
    local ns = enter(Load())
    eq(entry(ns, "food").state, "unsure")
    eq(ns.Next(), nil, "nothing is offered while the game hides buffs")
    eq(ns.StateText(entry(ns, "food")), ns.L.ST_UNSURE)
end)

test("the raid: who lacks food, elixirs and protection; in a fight the last reading stays", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = {
        { name = "Anna", class = "PRIEST", group = 1, me = true }, { name = "Bob", class = "MAGE", group = 1 },
        { name = "Cid", class = "ROGUE", group = 2 }, { name = "Dee", class = "DRUID", group = 2 } } })
    local ns = enter(Load())
    local names = ns.AuraNames()
    local flask, elixir = next(names.flask), next(names.elixir)
    assert(flask and elixir and names.food, "the buff names")
    W.auras.raid1 = { { name = names.food, left = 600 }, { name = elixir, left = 600 } }
    W.auras.raid2 = { { name = elixir, left = 600 } }
    W.auras.raid3 = { { name = names.food, left = 600 } }
    W.auras.raid4 = { W.SECRET }
    local raid = ns.RaidScan()
    eq(raid.total, 4); eq(raid.ready, 1); eq(raid.noFood, 1); eq(raid.hidden, 1)
    eq(#ns.RaidRows("all"), 4); eq(#ns.RaidRows("no"), 2); eq(#ns.RaidRows("mine"), 2)
    local lines = ns.RaidLines(raid, false)
    local text = table.concat(lines, "\n")
    assert(text:find("Bob", 1, true), "Bob has no food")
    assert(text:find("Cid", 1, true), "Cid has no elixir")
    assert(not text:find("Dee", 1, true), "a hidden member is never blamed")
    assert(not text:find("Anna", 1, true), "a ready one neither")
    for _, l in ipairs(lines) do assert(#l <= ns.CHAT_MAX, "a line fits the chat") end
    eq(ns.MemberVerdict({ food = true, elixirs = 1, flask = false }, nil, true), "no", "a flask when the leader wants one")
    eq(ns.MemberVerdict({ food = true, elixirs = 0, flask = true }, "fire", false), "no", "no protection")
    -- in a fight
    W.combat = true
    W.auras.raid2 = {}
    eq(ns.RaidScan(), raid, "the old reading")
end)

test("posting: only out of a fight, in a group, not twice in a row; never while paused", function()
    Fake({ class = "WARRIOR", instance = "raid", raid = { { name = "Anna", me = true }, { name = "Bob" } } })
    local ns = enter(Load())
    local list = ns.Post(true)
    assert(list and #list >= 1, "sent")
    eq(#W.chat, #list); eq(W.chat[1][2], "RAID")
    local again, why = ns.Post(true)
    eq(again, nil); eq(why, "wait")
    W.now = W.now + ns.POST_GAP + 1
    W.combat = true
    again, why = ns.Post(true)
    eq(again, nil); eq(why, "combat")
    W.combat = false
    local n = #W.chat
    assert(ns.Post(false), "only to me")
    eq(#W.chat, n, "says nothing to the group")
    ns.Pause(true)
    eq(ns.Post(true), nil)
    eq(#W.chat, n)
    -- alone
    Fake({ class = "WARRIOR" })
    ns = enter(Load())
    again, why = ns.Post(true)
    eq(again, nil); eq(why, "alone")
    eq(#W.chat, 0)
end)

test("the library: every item once, by type, new ones and a search", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local rows, counts, total = ns.Library({})
    assert(total > 300, "all of them")
    local seen, n = {}, 0
    for _, r in ipairs(rows) do
        if r.id then
            assert(not seen[r.id], "once: " .. r.id)
            seen[r.id] = true
            n = n + 1
        end
    end
    eq(n, total)
    local _, _, fresh = ns.Library({ new = true })
    assert(fresh > 0 and fresh < total, "new in WoW Forever")
    local found = ns.Library({ find = "mightfish" })
    local hit
    for _, r in ipairs(found) do if r.id == 13934 then hit = true end end
    assert(hit, "a search by name, in any case")
    local _, _, none = ns.Library({ find = "zzzzqq" })
    eq(none, 0)
    for _, t in ipairs(ns.TYPES) do assert(ns.L["T_" .. t] or t == "all", "a name for " .. t) end
    assert(counts, "the counts")
end)

test("where to get an item: its reagents, and nothing odd for an item without a recipe", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local D = ns.Data()
    local item = next(D.recipes)
    local src = ns.Source(item)
    assert(src.recipe and #src.recipe.reagents > 0, "the recipe")
    local bare
    for id in pairs(D.items) do if not D.recipes[id] then bare = id break end end
    local s = ns.Source(bare)
    eq(s.recipe, nil)
    for _, r in ipairs(ns.Kit()) do
        local rows = ns.DetailRows(r, select(2, ns.Kit()))
        assert(#rows > 0, "the card of " .. r.slot)
        assert(type(ns.Why(r, select(2, ns.Kit()))) == "string")
    end
end)

test("the public answer for other addons: copies, nothing while paused", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 } })
    local ns = enter(Load())
    eq(GulliBuffAdvisor.api, 1)
    local list = GulliBuffAdvisor.Missing()
    eq(#list, 1)
    eq(list[1].slot, "food"); eq(list[1].item, p.food); eq(list[1].count, 4); eq(list[1].unsure, false)
    eq(list[1].icon, "icon" .. p.food)
    list[1].slot = "x"
    eq(GulliBuffAdvisor.Missing()[1].slot, "food", "a copy")
    eq(GulliBuffAdvisor.Context(), "dungeon")
    ns.Pause(true)
    eq(#GulliBuffAdvisor.Missing(), 0)
end)

test("the tooltip line of a kit item", function()
    local p = picks()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    local lines = ns.TipLines(p.food)
    assert(#lines >= 1, "a line")
    assert(lines[1].group and lines[1].left, "of the Gulli block")
    eq(#(ns.TipLines(1) or {}), 0, "nothing for another item")
    ns.SetPref("tooltip", false)
    eq(#(ns.TipLines(p.food) or {}), 0, "behind its switch")
end)

test("a buff that ends soon is told once, only in a dungeon or raid", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, instance = "raid",
           auras = { player = { { name = p.fed, left = 90 } } } })
    local ns = enter(Load())
    ns.CheckSoon(); ns.CheckSoon()
    eq(#W.toasts, 1, "once")
    ns.SetPref("notify", false)
    ns.told = nil
    ns.CheckSoon()
    eq(#W.toasts, 1, "behind its switch")
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, auras = { player = { { name = p.fed, left = 90 } } } })
    ns = enter(Load())
    ns.CheckSoon()
    eq(#W.toasts, 0, "not in town")
end)

test("the window: four pages, each built when it first shows; a click on a slot shows its card", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, hub = true })
    local ns = enter(Load())
    ns.Toggle()
    eq(ns.Shown(), true)
    local kit, raid, lib, conf, tabs = ns.Parts()
    assert(kit.page, "the kit page")
    eq(raid.page, nil, "the raid page waits"); eq(lib.page, nil); eq(conf.page, nil)
    eq(#kit.rows, #ns.Kit(), "a row per slot")
    assert(#kit.detailRows > 0, "the chosen slot's card")
    for i = 2, 4 do ns.ShowPage(i) end
    assert(raid.page and lib.page and conf.page, "every page builds")
    assert(#lib.rows > 300, "the library lists the data")
    ns.ShowPage(1)
    ns.kitSlot = "food"; ns.Refresh()
    local rows = kit.detailRows
    assert(#rows > 0)
    assert(tabs, "the page tabs")
    -- a redraw in a fight changes no secure frame
    W.combat = true
    ns.Refresh()
    eq(#W.blocked, 0, "nothing the game refuses")
    eq(kit.use:IsEnabled(), false, "the use button waits for the fight's end")
    W.combat = false
    -- paused: the window does not open
    ns.Toggle()
    ns.Pause(true)
    ns.Toggle()
    eq(ns.Shown(), false)
end)

test("the settings: every cell has its name, and the mouse on one raises no error", function()
    Fake({ class = "PRIEST", hub = true })
    local ns = enter(Load())
    ns.Toggle()
    ns.ShowPage(4)
    local _, _, _, conf = ns.Parts()
    local cells = conf.grid.cells
    assert(#cells >= 6, "the cells")
    for _, c in ipairs(cells) do
        if c.text then
            local t = c.text:GetText()
            assert(type(t) == "string" and t ~= "", "a cell without a name")
        end
        local on = c:GetScript("OnEnter")
        if on then on(c) end
    end
    eq(ns.db.hudDir, "right")
    -- the button's own card: its cells, and the picture follows the layout without an error
    assert(#conf.hudGrid.cells >= 2, "the button's cells")
    assert(conf.preview and conf.pvMain and #conf.pvIcons >= 3, "the picture of the list")
    for _, k in ipairs(ns.HUD_LAYOUTS) do
        for _, d in ipairs(ns.HUD_DIRS) do
            ns.SetPref("hudLayout", k); ns.SetPref("hudDir", d); ns.Refresh()
        end
    end
    eq(ns.db.hud, false, "and no show switch for the button here")
end)

test("another class's spec is only looked at: the own kit and the satchel stay", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 }, hub = true })
    local ns = enter(Load())
    local own = ns.Kit()
    eq(ns.View(), nil)
    eq(ns.ShownKit(), own, "no view: the own kit")
    assert(#ns.CLASSES >= 9)
    for _, class in ipairs(ns.CLASSES) do
        eq(#ns.Specs(class), 3, class)
        for i = 1, 3 do
            assert(ns.SpecIcon(i, class), class .. " spec icon")
            local n = ns.SpecName(i, class)
            assert(type(n) == "string" and n ~= "", class .. " spec name")
        end
    end
    ns.SetView("PRIEST", 1)
    local view = ns.ShownKit()
    assert(view ~= own)
    assert(#view > 0)
    for _, r in ipairs(view) do eq(r.state, "view"); eq(r.use, nil) end
    local now = ns.Kit()
    eq(#now, #own)
    for i, r in ipairs(own) do eq(now[i].pick, r.pick, "the own kit is the character's"); eq(now[i].state, r.state) end
    eq(#GulliBuffAdvisor.Missing(), 1, "the public answer stays the character's")
    ns.Toggle()
    eq(#W.blocked, 0)
    local kit = ns.Parts()
    eq(#kit.rows, #view)
    -- the own class again
    ns.SetView("WARRIOR", 2)
    eq(ns.View(), nil)
    eq(ns.SpecIndex(), 2)
    -- the menu: own specs first, with icons, then the other classes
    local items = ns.SpecItems(kit.spec)
    for i = 1, 3 do assert(items[i].icon, "an own spec's icon") end
    eq(#items, 3 + #ns.CLASSES - 1)
end)

test("the use overlay: aimed out of a fight only", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4 } })
    local ns = enter(Load())
    ns.Toggle()
    local kit = ns.Parts()
    local act = ns.UseAction(ns.Next())
    eq(ns.UseOver(kit.use, act), true)
    local o = ns.UseOverlay()
    eq(o:GetAttribute("type1"), "item")
    eq(o:GetAttribute("item1"), "item:" .. p.food)
    eq(o:IsShown(), true)
    W.combat = true
    eq(ns.UseOver(kit.use, { type = "item", item = "item:1" }), false, "refused in a fight")
    eq(o:GetAttribute("item1"), "item:" .. p.food, "and left as it was")
    eq(#W.blocked, 0)
end)

test("the satchel: a plain button, its list flies out under the mouse and uses only by a click on an icon", function()
    local p = picks()
    Fake({ class = "WARRIOR", items = { [p.food] = 4, [p.elixir1] = 2 } })
    local ns = enter(Load())
    eq(ns.HudShown(), false)
    ns.SetPref("hud", true)
    eq(ns.HudShown(), true)
    local hud = ns.HudFrame()
    eq(hud:IsShown(), true)
    eq(hud.main:GetAttribute("type1"), nil, "a click on the satchel uses nothing")
    eq(hud.main:GetAttribute("item1"), nil)
    eq(#ns.HudRows(), 2)
    eq(hud.icons[1]:GetAttribute("item1"), "item:" .. p.elixir1)
    eq(hud.icons[2]:GetAttribute("item1"), "item:" .. p.food)
    eq(hud.icons[1].state, "need")
    eq(hud.list:IsShown(), false, "closed until the mouse comes")
    -- the mouse on the satchel opens the list; off both for a moment closes it
    ns.hudMouse = true
    hud.main:GetScript("OnEnter")(hud.main)
    eq(ns.HudIsOpen(), true)
    ns.HudTick(1)
    eq(ns.HudIsOpen(), true, "open while the mouse is on it")
    ns.hudMouse = false
    ns.HudTick(0.1)
    eq(ns.HudIsOpen(), true, "a short way off keeps it")
    ns.HudTick(0.3)
    eq(ns.HudIsOpen(), false)
    -- the side it flies out to
    local side = ns.HudDir
    eq(side(), "right", "to the right at first")
    ns.SetPref("hudDir", "left");  eq(side(), "left")
    ns.SetPref("hudDir", "down");  eq(side(), "down")
    ns.SetPref("hudDir", "up");    eq(side(), "up")
    ns.db.hudDir = "sideways"
    ns.ShowHud();                  eq(side(), "right", "a broken save flies right")
    ns.SetPref("hudDir", "right")
    -- how it unfolds
    eq(ns.HudLayout(), "line", "a line at first")
    for _, k in ipairs(ns.HUD_LAYOUTS) do ns.SetPref("hudLayout", k); eq(ns.HudLayout(), k) end
    ns.db.hudLayout = 7
    ns.ShowHud();                  eq(ns.HudLayout(), "line", "a broken save is a line")
    ns.SetPref("hudLayout", "line")
    -- a fight: the list opens before it and stays; the elixir is drunk, only pictures change
    W.Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(hud.list:IsShown(), true, "open for the whole fight")
    ns.hudMouse = false
    ns.HudTick(5)
    eq(hud.list:IsShown(), true)
    ns.HudOpen(false)
    eq(hud.list:IsShown(), true, "never closed in a fight")
    W.auras.player = { { name = "Buff" .. p.elixir1, left = 3000 } }
    W.Fire("UNIT_AURA", "player")
    ns.Invalidate("auras")
    ns.RefreshHud()
    ns.SetPref("hud", false)
    eq(#W.blocked, 0, "nothing the game refuses")
    eq(hud:IsShown(), true, "it stays until the fight ends")
    eq(hud.icons[1]:GetAttribute("item1"), "item:" .. p.elixir1)
    -- after it
    W.combat = false
    W.Fire("PLAYER_REGEN_ENABLED")
    eq(hud:IsShown(), false, "then the switch counts")
    ns.SetPref("hud", true)
    eq(hud.icons[1].state, "ok", "the elixir runs")
    eq(hud.icons[1].time:GetText(), "50m", "and shows the time it has left")
    eq(hud.icons[2].time:GetText(), "", "nothing on an item that waits")
    -- the hub's Unlock mode shows it with its list for placing and aims nothing
    ns.SetPref("hud", false)
    ns.MoveHud(true)
    eq(hud:IsShown(), true)
    eq(hud.list:IsShown(), true)
    eq(hud.icons[1]:GetAttribute("type1"), nil, "no click while it is placed")
    ns.MoveHud(false)
    eq(hud:IsShown(), false)
    -- paused
    ns.SetPref("hud", true)
    ns.Pause(true)
    eq(hud:IsShown(), false)
    eq(#W.blocked, 0)
end)

test("the satchel's layouts: no icon and no time lies over another, whatever the count", function()
    Fake({ class = "PRIEST", hub = true })
    local ns = enter(Load())
    local B = ns.HUD_BOX
    local function boxes(cells)
        local out = {}
        -- the satchel itself
        out[#out + 1] = { -B.main / 2, B.main / 2, -B.main / 2, B.main / 2 }
        for _, c in ipairs(cells) do
            out[#out + 1] = { c.x - B.size / 2, c.x + B.size / 2, c.y - B.size / 2, c.y + B.size / 2 }
            local h = B.h / 2
            local w = c.tiny and B.low or B.side
            if c.cap == "RIGHT" then out[#out + 1] = { c.x + B.size / 2 + 4, c.x + B.size / 2 + w, c.y - h, c.y + h }
            elseif c.cap == "LEFT" then out[#out + 1] = { c.x - B.size / 2 - w, c.x - B.size / 2 - 4, c.y - h, c.y + h }
            elseif c.cap == "TOP" then out[#out + 1] = { c.x - B.low / 2, c.x + B.low / 2, c.y + B.size / 2 + 2, c.y + B.size / 2 + B.h }
            elseif c.cap == "BOTTOM" then out[#out + 1] = { c.x - B.low / 2, c.x + B.low / 2, c.y - B.size / 2 - B.h, c.y - B.size / 2 - 2 }
            else error("a cell without a side for its time") end
        end
        return out
    end
    local function over(a, b)
        return a[1] < b[2] - 0.01 and b[1] < a[2] - 0.01 and a[3] < b[4] - 0.01 and b[3] < a[4] - 0.01
    end
    local seen = 0
    for _, layout in ipairs(ns.HUD_LAYOUTS) do
        for _, d in ipairs(ns.HUD_DIRS) do
            for _, side in ipairs({ "RIGHT", "LEFT" }) do
                for n = 0, ns.HUD_MAX do
                    local cells, box = ns.HudPlaces(n, layout, d, side)
                    eq(#cells, n)
                    local all = boxes(cells)
                    local what = layout .. " " .. d .. " " .. n
                    for i = 1, #all do
                        for j = i + 1, #all do
                            assert(not over(all[i], all[j]), what .. ": two things lie over each other")
                        end
                        -- the list's own box holds everything, so the mouse never leaves it on its way
                        local r = all[i]
                        assert(r[1] >= box.x - box.w / 2 - 0.01 and r[2] <= box.x + box.w / 2 + 0.01
                            and r[3] >= box.y - box.h / 2 - 0.01 and r[4] <= box.y + box.h / 2 + 0.01, what .. ": outside the box")
                    end
                    seen = seen + 1
                end
            end
        end
    end
    assert(seen > 300)
    -- an upright line writes the time on the free side, a row under its icons
    eq(ns.HudPlaces(3, "line", "down", "LEFT")[2].cap, "LEFT")
    eq(ns.HudPlaces(3, "line", "down", "RIGHT")[2].cap, "RIGHT")
    eq(ns.HudPlaces(3, "line", "right", "RIGHT")[2].cap, "BOTTOM")
    -- a double list: two columns, the times outside both
    local two = ns.HudPlaces(4, "double", "down", "RIGHT")
    eq(two[1].cap, "LEFT"); eq(two[2].cap, "RIGHT"); eq(two[1].y, two[2].y); eq(two[3].y < two[1].y, true)
end)

test("the hub: registered with its window, its frame and its pause", function()
    Fake({ class = "WARRIOR", hub = true })
    local ns = enter(Load())
    local r = W.registered
    eq(r.key, "BuffAdvisor"); eq(r.slash, "/gba")
    assert(r.window and r.pause and r.reset and r.move and r.export and r.summary, "the contract")
    eq(r.frames[1].key, "hud")
    eq(r.frames[1].get(), false, "the frame starts hidden")
    r.frames[1].set(true)
    eq(ns.db.hud, true)
    r.reset()
    eq(ns.db.hud, false)
    local w = r.window()
    assert(w, "the window for the hub")
    assert(w.size, "one of the two widths")
    local text = r.summary()
    assert(text == nil or type(text) == "string")
    eq(r.export()[1].db, "GulliBuffAdvisorDB")
end)

test("broken saved variables start clean", function()
    Fake({ class = "WARRIOR", db = { context = 5, soonMin = "x", hudPoint = "bad" }, cdb = { spec = 9, boss = "z" } })
    local ns = enter(Load())
    eq(ns.db.context, "auto")
    eq(ns.SpecIndex() >= 1 and ns.SpecIndex() <= 3, true)
    eq(ns.Boss(), nil)
    ns.SetPref("hud", true)
    eq(ns.HudShown(), true, "a broken place falls back to the default one")
end)

test("the book: alone the window wears its cover, in the hub it looks like every module", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    eq(ns.BookParts(), nil, "loading builds no cover")
    local f = ns.Window()
    f:Show()
    ns.Refresh()
    eq(ns.IsBook(), true, "alone it is a book")
    local book = ns.BookParts()
    eq(book.stud:IsShown(), true, "the stud closes it")
    eq(f.close:IsShown(), false, "in place of the cross")
    eq(book.bands[1]:IsShown(), true, "the cover")
    eq(#book.tabs, 4, "a bookmark per page")
    assert(#ns.BOOK_RIBBONS >= #book.tabs, "each with its colour")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), true, "the bookmarks show") end
    assert(ns.PageTop() < 20, "the page starts right under the header")
    ns.BookTab(3):GetScript("OnClick")(ns.BookTab(3))
    local _, _, lib = ns.Parts()
    assert(lib.page, "a bookmark opens its page")
    ns.ShowPage(1)
    f.docked = true
    ns.Refresh()
    eq(ns.IsBook(), false, "docked it is no book")
    eq(book.stud:IsShown(), false, "no stud")
    eq(book.bands[1]:IsShown(), false, "no cover")
    for _, tab in ipairs(book.tabs) do eq(tab:IsShown(), false, "no bookmarks") end
    assert(ns.PageTop() >= 30, "under the page tabs")
    f.docked = false
    ns.Refresh()
    eq(ns.IsBook(), true, "and alone again it is a book")
end)

test("the shopping list: what the kit lacks, only with Auctionator", function()
    Fake({ class = "WARRIOR" })
    local ns = enter(Load())
    eq(ns.CanList(), false)
    eq(ns.ExportList(), nil)
    Fake({ class = "WARRIOR", auctionator = true })
    ns = enter(Load())
    eq(ns.CanList(), true)
    local n = ns.ExportList()
    assert(n and n > 0, "the missing items")
    eq(#W.lists[1][2], n)
end)

W.finish()
