-- Reads the game for Core.lua: the profession window (recipes, reagents, colours), bags and
-- bank, vendor sell prices, Auctionator prices, and the prices seen at vendors and trainers.
-- Every game call goes through a small wrapper with a fallback to the old global API.

local ADDON, ns = ...

local CALLER = "Gulli-CraftProfit"
local OBS_MAX = 8 -- colours kept per recipe, newest skills first

-- Trade supplies every trade vendor sells without a limit (Data.vend). Their price is known
-- before the player ever saw one at a vendor: a vendor asks four times what it pays, less the
-- reputation discount (an estimate until seen).
ns.VENDOR_ITEMS = (ns.Data and ns.Data.vend) or {}
-- a rank quest's item that vendors sell (Alterac Swiss): priced at a vendor like a trade supply
for _, ways in pairs(ns.RANK_WAYS or {}) do
    for _, w in pairs(ways) do
        for _, it in ipairs(w.items or {}) do if it.vendor then ns.VENDOR_ITEMS[it[1]] = true end end
    end
end
-- The capital factions: a trade vendor in a city gives the discount of the standing with it.
local CITY = { Horde = { 76, 68, 81, 530 }, Alliance = { 72, 47, 69, 54 } }
local function standingById(id)
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, d = pcall(R.GetFactionDataByID, id)
        return ok and type(d) == "table" and d.reaction or nil
    elseif GetFactionInfoByID then
        local _, _, s = GetFactionInfoByID(id)
        return s
    end
end
-- The share a vendor of the player's best capital takes off: 5% per standing above Neutral.
local function repDiscount()
    local best = 4
    for _, id in ipairs(CITY[UnitFactionGroup and UnitFactionGroup("player") or ""] or {}) do
        local s = standingById(id)
        if type(s) == "number" and not (issecretvalue and issecretvalue(s)) and s > best then best = s end
    end
    return math.min(best - 4, 4) * 0.05
end

-- Legacy's Bartering (Professions tree, two ranks): every vendor asks 5% less per rank, on every
-- character that took it. Read from the Legacy trees' node that teaches the spell, else 1 rank
-- when the spell is known; kept a few seconds, since a plan asks for every item.
ns.BARTER_SPELL = 1225459
ns.BARTER_STEP = 0.05
ns.LEGACY_TREES = { 1187, 1188, 1189 }
local barter = { at = -100 }
local function pc(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end
local function barterFromTrees()
    local T = C_Traits
    if not T then return nil end
    for _, tree in ipairs(ns.LEGACY_TREES) do
        local cfg = pc(T.GetConfigIDByTreeID, tree)
        local nodes = cfg and pc(T.GetTreeNodes, tree)
        for _, node in ipairs(type(nodes) == "table" and nodes or {}) do
            local info = pc(T.GetNodeInfo, cfg, node)
            for _, entry in ipairs(type(info) == "table" and info.entryIDs or {}) do
                local e = pc(T.GetEntryInfo, cfg, entry)
                local d = type(e) == "table" and e.definitionID and pc(T.GetDefinitionInfo, e.definitionID)
                if type(d) == "table" and d.spellID == ns.BARTER_SPELL then
                    return tonumber(info.currentRank or info.activeRank or info.ranksPurchased) or 0
                end
            end
        end
    end
end
function ns.BarterRank()
    local now = GetTime and GetTime() or 0
    if now - barter.at < 5 and barter.rank then return barter.rank end
    local rank = barterFromTrees()
    if not rank then
        local known = ns.Game.KnowsSpell(ns.BARTER_SPELL)
        rank = known and 1 or 0
    end
    barter.at, barter.rank = now, math.max(0, math.min(rank, 2))
    return barter.rank
end
local function barterShare() return ns.BarterRank() * ns.BARTER_STEP end

-- The share a vendor takes off for this character: the capital's standing and Bartering, one
-- after the other.
function ns.VendorDiscount()
    return 1 - (1 - repDiscount()) * (1 - barterShare())
end

-- The price of one unit at a vendor: what this character saw there (its own discounts in it),
-- else what another character saw, less this one's Bartering (`db.vendor` keeps prices without
-- Bartering), else nil.
function ns.VendorPrice(id)
    local own = ns.char and ns.char.vendor and ns.char.vendor[id]
    if own then return own end
    local base = ns.db.vendor[id]
    if base then return math.floor(base * (1 - barterShare()) + 0.5) end
end
-- The estimate for a vendor that was never seen: four times what it pays, less the discounts.
function ns.VendorGuess(sell)
    if not sell or sell <= 0 then return nil end
    return math.floor(sell * 4 * (1 - ns.VendorDiscount()) + 0.5)
end

-- ---------- wrappers ----------

local function itemName(id)
    local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not n and GetItemInfo then n = GetItemInfo(id) end
    return n
end
-- An item whose name the client had not loaded when a state was built shows as "#<id>". It is
-- asked for, and once the game has it every "#<id>" of the result is renamed and the window drawn again.
ns.nameWaiting, ns.nameFound = {}, {}
ns.repWaiting = {} -- patterns not loaded yet: their reputation line could not be read
local function nameFor(id)
    local n = ns.nameFound[id] or itemName(id)
    if type(n) == "string" and n ~= "" then ns.nameFound[id] = n; return n end
    ns.nameWaiting[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return "#" .. id
end
ns.NameFor = nameFor
-- An item's name for comparing: nil while the client does not have it. It is asked for once, and
-- the window is drawn again when it comes.
local function nameAsked(id)
    local n = itemName(id)
    if type(n) == "string" and n ~= "" then return n end
    if not ns.nameWaiting[id] then
        ns.nameWaiting[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return nil
end
-- Renames every `name = "#<id>"` under `root` whose item is known by now.
function ns.FixNames(root)
    local seen = {}
    local function walk(t)
        if seen[t] then return end
        seen[t] = true
        local n = rawget(t, "name")
        if type(n) == "string" then
            local id = tonumber(n:match("^#(%d+)$"))
            if id and ns.nameFound[id] then rawset(t, "name", ns.nameFound[id]) end
        end
        for _, v in pairs(t) do if type(v) == "table" then walk(v) end end
    end
    if type(root) == "table" then walk(root) end
end
-- Looks again for the names still missing; one redraw for a burst of them.
local nameRedraw
function ns.CheckNames()
    local got
    for id in pairs(ns.nameWaiting) do
        local n = itemName(id)
        if type(n) == "string" and n ~= "" then ns.nameFound[id] = n; ns.nameWaiting[id] = nil; got = true
            -- the pattern's tooltip can be read now: the plan may have counted on a pattern it cannot learn
            -- (the same for a vendor supply: its price was not known either)
            if ns.repWaiting[id] or ns.VENDOR_ITEMS[id] then ns.repWaiting[id] = nil; if ns.view then ns.view.stale = true end end
        end
    end
    if not got or nameRedraw then return end
    nameRedraw = true
    local function redraw()
        nameRedraw = nil
        ns.FixNames(ns.view)
        if ns.Busy and ns.Busy() then ns.nameLate = true end -- a result still being built has the old names
        if ns.Refresh then ns.Refresh() end
        -- what these items sell for was not known either
        if ns.WindowDirty then ns.WindowDirty() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, redraw) else redraw() end
end
function ns.ItemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
        or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- vendor sell price, bind type, quality
local function itemInfo(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return 0, 0, 1 end
    local _, _, quality, ilvl, _, _, _, _, loc, _, sell, class, sub, bind = f(id)
    return sell or 0, bind or 0, quality or 1, ilvl, class, sub, loc
end
local function count(id, bank)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and (f(id, bank) or 0) or 0
end
ns.CountItem = count
local function idFromLink(link)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Auctionator's API, or nil without Auctionator.
local function auctionator()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end
-- Auction prices come from every price addon through the shared reader (S.AuctionPrice in Skin.lua).
function ns.AuctionPrice(id) return ns.Skin.AuctionPrice(id, ns.FRESH_DAYS) end
function ns.PriceAddons() return ns.Skin.PriceAddons() end
function ns.HasPrices() return ns.Skin.HasPrices() end
function ns.HasAuctionator() return auctionator() ~= nil end

-- ---------- the profession window ----------

local DIFF = { optimal = 0, medium = 1, easy = 2, trivial = 3 }

local function charDB() return ns.char end

-- Skill and cap of a profession from the spellbook, which knows them even when the profession
-- window reports 0 (the base line of a profession with expansion lines).
local function spellbookSkill(name)
    if not name or not GetProfessions or not GetProfessionInfo then return nil end
    local list = { GetProfessions() } -- may hold gaps (no second profession, no fishing)
    for k = 1, 6 do
        local i = list[k]
        if i then
            local n, _, skill, cap = GetProfessionInfo(i)
            if n == name then return skill, cap end
        end
    end
end

local function windowLine()
    local T = C_TradeSkillUI
    if T and T.GetChildProfessionInfo then
        local i = T.GetChildProfessionInfo()
        if i and i.professionName and (i.skillLevel or 0) > 0 then return i.professionName, i.skillLevel, i.maxSkillLevel end
    end
    if T and T.GetBaseProfessionInfo then
        local i = T.GetBaseProfessionInfo()
        if i and i.professionName then return i.professionName, i.skillLevel or 0, i.maxSkillLevel or 0 end
    end
    if T and T.GetTradeSkillLine then
        local _, name, rank, max = T.GetTradeSkillLine()
        if name then return name, rank or 0, max or 0 end
    end
    if GetTradeSkillLine then
        local name, rank, max = GetTradeSkillLine()
        if name and name ~= "UNKNOWN" then return name, rank or 0, max or 0 end
    end
end

-- Name, skill and cap of the open profession; nil while the game has no skill for it, so a
-- half-loaded window never saves a profession at 0/0.
local function professionLine()
    local name, skill, cap = windowLine()
    if not name then return nil end
    if (skill or 0) <= 0 or (cap or 0) <= 0 then
        local s2, c2 = spellbookSkill(name)
        if (skill or 0) <= 0 then skill = s2 or 0 end
        if (cap or 0) <= 0 then cap = c2 or 0 end
    end
    if skill <= 0 and cap <= 0 then return nil end
    return name, skill, cap
end

-- Whether this character has the profession, by the spellbook; nil when the spellbook lists none.
-- A profession saved from another player's window (a trade link) is not the character's.
local function owned(name)
    if not GetProfessions or not GetProfessionInfo then return nil end
    local list, any = { GetProfessions() }, false
    for k = 1, 6 do
        local i = list[k]
        if i then
            any = true
            if GetProfessionInfo(i) == name then return true end
        end
    end
    if any then return false end
end
ns.OwnsProfession = owned

-- The window shows another player's profession (a trade link, the guild) or an NPC's.
local function foreign()
    local T = C_TradeSkillUI
    if not T then return false end
    for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if T[f] then
            local ok, v = pcall(T[f])
            if ok and v then return true end
        end
    end
    return false
end

-- A saved profession the game gave no skill for (saved by version 1.1.0 and older).
local function empty(p) return (p.skill or 0) <= 0 and (p.cap or 0) <= 0 end

-- The profession's own icon from the spellbook, for the craft stops.
local function professionIcon(name)
    if not GetProfessions or not GetProfessionInfo then return nil end
    local list = { GetProfessions() } -- may hold gaps (no second profession, no fishing)
    for k = 1, 6 do
        local i = list[k]
        if i then
            local n, icon = GetProfessionInfo(i)
            if n == name then return icon end
        end
    end
end

local function remember(rec, skill, diff)
    if diff == nil then return end
    rec.obs = rec.obs or {}
    rec.obs[skill] = diff
    -- keep the newest few skills
    local ks = {}
    for s in pairs(rec.obs) do ks[#ks + 1] = s end
    if #ks > OBS_MAX then
        table.sort(ks)
        for i = 1, #ks - OBS_MAX do rec.obs[ks[i]] = nil end
    end
end

-- Whether a recipe is of the profession `name`: false only when the game names another one.
-- Right after a switch in the window the game can still list the other profession's recipes.
local function belongs(rid, name)
    local T = C_TradeSkillUI
    if type(rid) ~= "number" or not (T and T.GetProfessionInfoByRecipeID) then return true end
    local ok, i = pcall(T.GetProfessionInfoByRecipeID, rid)
    if not ok or type(i) ~= "table" then return true end
    local a, b = i.professionName, i.parentProfessionName
    if (a == nil or a == "") and (b == nil or b == "") then return true end
    return a == name or b == name
end
ns.RecipeBelongs = belongs

-- ---------- tools ----------

-- The tools profession recipes ask for in the bags (not used up): the enchanting rods, the
-- blacksmith hammer, the engineering spanner and micro-adjustor, the philosopher's stone, with
-- their English names for a client that has not loaded the item yet. Ids from WoW Forever's data
-- (the rods and the engineering tools are made by recipes of tools/craftprofit/wowhead-professions.json).
-- A new tool is a row here, with a case in the tools test.
ns.TOOL_ITEMS = {
    { 6218, "Runed Copper Rod" }, { 6339, "Runed Silver Rod" }, { 11130, "Runed Golden Rod" },
    { 11145, "Runed Truesilver Rod" }, { 16207, "Runed Arcanite Rod" }, { 5956, "Blacksmith Hammer" },
    { 6219, "Arclight Spanner" }, { 10498, "Gyromatic Micro-Adjustor" }, { 9149, "Philosopher's Stone" },
    { 2901, "Mining Pick" }, { 7005, "Skinning Knife" },
}
-- The item of a tool the game names; nil, and whether every tool's name could be compared.
local function toolId(name)
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return nil, false end
    local key, sure = ns.Game.Fold(name), true
    for _, t in ipairs(ns.TOOL_ITEMS) do
        local n = nameAsked(t[1])
        if not n then sure = false
        elseif ns.Game.Fold(n) == key then return t[1], true end
        if ns.Game.Fold(t[2]) == key then return t[1], true end
    end
    return nil, sure
end
ns.ToolId = toolId

-- Notes the tools a recipe needs from the game's requirement lines (`names`: { name, met }).
-- A tool no row of ns.TOOL_ITEMS names, and not in the bags, leaves the recipe out
-- (`toolBlocked`); the ids go into GulliCraftProfitDB.tools too, for the simulation and the
-- other characters.
local function noteTools(rec, key, names)
    local tools, blocked
    for _, q in ipairs(names) do
        local id, sure = toolId(q.name)
        if id then
            tools = tools or {}
            tools[#tools + 1] = id
        elseif sure and not q.met then
            blocked = q.name
        end
    end
    rec.tools, rec.toolBlocked = tools, blocked
    if ns.db and ns.db.tools and not blocked then ns.db.tools[key] = tools or false end
end

-- ---------- crafting stations ----------

-- The stations a player sets up in a camp, which some recipes ask for nearby: the item that
-- places one, with its English name for a client that has not loaded the item yet. Ids from
-- tools/craftprofit/wowhead-professions.json (the recipes that make them). A place the game
-- names that is not here only gets its name: an anvil, a forge or a cooking fire stands in the
-- world, although a camp can have one too. A new station is a row here, with a case in the station tests.
ns.STATIONS = {
    { 279940, "Toxin Study" }, { 279951, "Plague Doctor's Laboratory" }, { 279990, "Alchemy Laboratory" },
    { 279955, "Master Forge" }, { 279952, "Molten Foundry" }, { 279941, "Tanning Rack" },
    { 279945, "Sewing Machine" }, { 279943, "Spinning Wheel" }, { 279959, "Loom" },
    { 279987, "Arcane Forge" }, { 279985, "Arcane Salvager" }, { 279989, "Anarchist's Workbench" },
    { 279970, "Fermenter" }, { 279982, "Iron Oven" }, { 279964, "Greenhouse" }, { 279947, "Seed Hybridizer" },
}
local stationOf = {} -- folded name -> item id or false, once every station's name could be compared
-- The station item the game's name means, nil for a fixed place.
function ns.StationId(name)
    if not ns.Game.Readable(name) or type(name) ~= "string" then return nil end
    local key, sure = ns.Game.Fold(name), true
    if stationOf[key] ~= nil then return stationOf[key] or nil end
    local id
    for _, t in ipairs(ns.STATIONS) do
        local n = nameAsked(t[1])
        if not n then sure = false
        elseif ns.Game.Fold(n) == key then id = t[1]; break end
        if ns.Game.Fold(t[2]) == key then id = t[1]; break end
    end
    if id or sure then stationOf[key] = id or false end
    return id
end

-- What the game asks for before a recipe can be made, the one place that reads it: the tools in
-- the bags and the places to stand at, each { name, met }, and whether it hid one of them. nil when
-- the game does not answer. A new
-- kind of requirement gets its case here, its text in every language and a case in the test.
local function requirements(rid)
    local T = C_TradeSkillUI
    if not (T and T.GetRecipeRequirements) then return nil end
    local ok, reqs = pcall(T.GetRecipeRequirements, rid)
    if not ok or type(reqs) ~= "table" then return nil end
    local E = Enum and Enum.RecipeRequirementType or {}
    local totem, focus, area = E.Totem or 1, E.SpellFocus or 0, E.Area or 2
    local tools, places, hidden = {}, {}, false
    for _, q in ipairs(reqs) do
        if type(q) == "table" and not ns.Game.Readable(q.type) then hidden = true
        elseif type(q) == "table" then
            local met = nil
            if ns.Game.Readable(q.met) then met = q.met and true or false end
            if q.type == totem then tools[#tools + 1] = { name = q.name, met = met }
            elseif q.type == focus or q.type == area then
                if not ns.Game.Readable(q.name) then hidden = true
                elseif type(q.name) == "string" and q.name ~= "" then places[#places + 1] = { name = q.name, met = met } end
            end
        end
    end
    return tools, places, hidden
end

-- Notes both on the recipe; the places by name, also for the simulation and other characters.
local function readRequirements(rec, rid)
    local tools, places, hidden = requirements(rid)
    if not tools or hidden then return end -- what was read before stays
    noteTools(rec, rid, tools)
    local names = {}
    for _, q in ipairs(places) do names[#names + 1] = q.name end
    rec.focus = #names > 0 and names or nil
    if ns.db and ns.db.focus then ns.db.focus[rid] = rec.focus or false end
end

-- The places a recipe asks for by name, and the camp station among them (its item).
local function placesOf(rid, rec)
    local names = rec.focus or (ns.db.focus and ns.db.focus[rid]) or nil
    if not names or #names == 0 then return nil end
    for _, name in ipairs(names) do
        local id = ns.StationId(name)
        if id then return names, id end
    end
    return names
end

-- The camp station of a recipe of a result; one whose name the client had not loaded when the
-- result was made is found once it has.
function ns.StationOf(r)
    if r.station or not r.places then return r.station end
    for _, name in ipairs(r.places) do
        r.station = r.station or ns.StationId(name)
    end
    return r.station
end

-- Seconds until a station can be set up again, 0 when it can.
local function stationWait(id)
    local f = (C_Item and C_Item.GetItemCooldown) or (C_Container and C_Container.GetItemCooldown)
    if not f or not GetTime then return 0 end
    local ok, start, length = pcall(f, id)
    if not ok or not ns.Game.Readable(start) or not ns.Game.Readable(length) then return 0 end
    start, length = tonumber(start) or 0, tonumber(length) or 0
    -- the global cooldown is no wait
    if start <= 0 or length <= 2 then return 0 end
    return math.max(0, math.min(length, start + length - GetTime()))
end

-- Where the camp station of a recipe is now: "near", "bags", "cd" (in the bags, and the seconds
-- until it can be set up again), "bank" or "missing"; nil when that is not known. Whether one stands
-- nearby the game says for the open profession window; away from it that answer may be old, so it
-- does not count, and a station on cooldown may just as well stand beside the player.
function ns.StationState(rid, id)
    local _, places = requirements(rid)
    local met
    local open = ns.ProfessionShown(ns.ProfOf(rid))
    for _, q in ipairs(open and places or {}) do
        if ns.StationId(q.name) == id then met = q.met end
    end
    if met then return "near" end
    if count(id) > 0 then
        local left = stationWait(id)
        if left > 0 then
            if not open then return nil end
            return "cd", left
        end
        return "bags"
    end
    if count(id, true) > 0 then return "bank" end
    if met == false then return "missing" end
    return nil
end

-- A cooldown the game shows (seconds left): when the craft is ready again, and for a recipe
-- ns.COOLDOWNS does not know, that it has one at all (at least as long as what is left, in hours).
local function noteCooldown(rec, left)
    left = tonumber(left)
    if not left or left <= 0 then rec.cdReady = nil; return end
    rec.cdReady = time() + math.ceil(left)
    rec.cd = math.max(rec.cd or 0, math.ceil(left / 3600) * 3600)
end
ns.NoteCooldown = noteCooldown

-- The modern API: every recipe of the profession, learned or not.
local function scanModern(prof, skill, name)
    local T = C_TradeSkillUI
    local ids = T.GetAllRecipeIDs() or {}
    local mine = {}
    for _, rid in ipairs(ids) do if belongs(rid, name) then mine[#mine + 1] = rid end end
    -- a list with none of this profession is the one shown before: wait for the next update
    if #ids > 0 and #mine == 0 then return 0 end
    for rid in pairs(prof.recipes) do
        if not belongs(rid, name) then prof.recipes[rid] = nil end
    end
    local n = 0
    for _, rid in ipairs(mine) do
        local info = T.GetRecipeInfo(rid)
        if info and not info.isDummyRecipe and not info.isGatheringRecipe then
            local rec = prof.recipes[rid] or {}
            rec.name = info.name
            rec.learned = info.learned and true or false
            rec.icon = info.icon
            if info.learned then remember(rec, skill, info.relativeDifficulty) end
            if info.maxTrivialLevel and info.maxTrivialLevel > 0 then rec.grey = info.maxTrivialLevel end
            local sch = T.GetRecipeSchematic and T.GetRecipeSchematic(rid, false)
            if sch then
                rec.out = sch.outputItemID
                rec.count = math.max(1, sch.quantityMin or 1)
                rec.r = {}
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local first = slot.reagents and slot.reagents[1]
                    if first and first.itemID and (slot.reagentType == nil or slot.reagentType == 1) then
                        rec.r[first.itemID] = slot.quantityRequired or 1
                    end
                end
            end
            readRequirements(rec, rid)
            if not rec.learned and T.GetRecipeSourceText then rec.source = T.GetRecipeSourceText(rid) end
            if rec.learned and T.GetRecipeCooldown then
                local ok, left = pcall(T.GetRecipeCooldown, rid)
                noteCooldown(rec, ok and left)
            end
            prof.recipes[rid] = rec
            n = n + 1
        end
    end
    return n
end

-- The classic API: the recipes the character knows, listed by index.
local function scanClassic(prof, skill)
    local n = 0
    for i = 1, GetNumTradeSkills() do
        local name, kind = GetTradeSkillInfo(i)
        local diff = DIFF[kind or ""]
        if name and diff then
            local out = idFromLink(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
            local key = out or name
            local rec = prof.recipes[key] or {}
            rec.name, rec.learned, rec.out = name, true, out
            rec.count = math.max(1, (GetTradeSkillNumMade and GetTradeSkillNumMade(i)) or 1)
            rec.r = {}
            for j = 1, GetTradeSkillNumReagents(i) do
                local _, _, need = GetTradeSkillReagentInfo(i, j)
                local id = idFromLink(GetTradeSkillReagentItemLink(i, j))
                if id then rec.r[id] = need or 1 end
            end
            remember(rec, skill, diff)
            if GetTradeSkillCooldown then noteCooldown(rec, GetTradeSkillCooldown(i)) end
            if GetTradeSkillTools then
                -- name, has, name, has, ...
                local t, names = { GetTradeSkillTools(i) }, {}
                for k = 1, #t, 2 do names[#names + 1] = { name = t[k], met = t[k + 1] and true or false } end
                noteTools(rec, key, names)
            end
            prof.recipes[key] = rec
            n = n + 1
        end
    end
    return n
end

-- Saves the open profession for this character. Returns its name and the recipe count.
function ns.ScanProfession()
    if foreign() then return nil, 0 end
    local name, skill, cap = professionLine()
    if not name or owned(name) == false then return nil, 0 end
    local db = charDB()
    db.profs[name] = db.profs[name] or { recipes = {} }
    local prof = db.profs[name]
    prof.skill, prof.cap, prof.seen = skill, cap, time()
    prof.icon = professionIcon(name) or prof.icon
    -- its skill line, for the rank books and quests while the spellbook does not tell (ns.Skill)
    prof.line = (ns.SkillLineOf and ns.SkillLineOf(name)) or prof.line
    local n
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then n = scanModern(prof, skill, name)
    elseif GetNumTradeSkills then n = scanClassic(prof, skill)
    else n = 0 end
    db.current = db.current or name
    return name, n
end

-- ---------- the state for Core.lua ----------

function ns.Professions()
    local out = {}
    for name, p in pairs(charDB().profs) do if not empty(p) and owned(name) ~= false then out[#out + 1] = { name = name, skill = p.skill or 0, cap = p.cap or 0, icon = p.icon } end end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function ns.SetProfession(name)
    if not charDB().profs[name] or owned(name) == false then return end
    local from = charDB().current
    charDB().current = name
    ns.SwitchView(from, name)
    ns.Rebuild(false, "pick")
end

local function itemFor(state, id)
    if state.items[id] then return end
    local sell, bind, quality, ilvl, class, sub, loc = itemInfo(id)
    local ah, age = ns.AuctionPrice(id)
    local bags = count(id)
    local bank = math.max(0, count(id, true) - bags)
    local alts, who = ns.AltCount(id)
    -- the mailbox as read last, and what our buttons bought at the auction since: it waits there
    -- `way`: what our buttons bought and the mailbox still holds. A mailbox read that did not
    -- show its letter (it was still coming, or the mailbox shows only 50 letters) never forgets it.
    local way = ns.sim and 0 or ns.OnWay(id, 0)
    local mail, gather = math.max((ns.char.mail and ns.char.mail[id] or 0) + ns.OnWay(id, ns.char.mailSeq or 0), way),
        ns.Gathered()[id] == true and ns.CanGather(id)
    -- the simulation with empty bags: a new character owns nothing and gathers nothing
    if ns.sim and ns.sim.empty then bags, bank, alts, who, mail, way, gather = 0, 0, 0, nil, 0, 0, false end
    local seen = ns.VendorPrice(id)
    local buy = seen or (ns.VENDOR_ITEMS[id] and ns.VendorGuess(sell)) or nil
    state.items[id] = { name = nameFor(id), vend = sell, bop = bind == 1, quality = quality,
                        ah = ah, age = age, buy = buy, buyEst = not seen and buy ~= nil or nil, bags = bags, bank = bank,
                        mail = mail, way = way > 0 and way or nil, alts = alts, altWho = who,
                        gather = gather, lots = ns.db.lots[id], ilvl = ilvl, class = class,
                        id = id, sub = sub, loc = loc }
    -- crafted gear an enchanter may disenchant: its materials need their prices too
    if state.enchanter then
        for _, m in ipairs(ns.DisenchantMats(state.items[id]) or {}) do itemFor(state, m[1]) end
    end
end
ns.ItemFor = itemFor

-- The character knows Enchanting (skill line 333), so it can disenchant what it makes.
function ns.Enchanter()
    if not GetProfessions or not GetProfessionInfo then return false end
    local list = { GetProfessions() } -- may hold gaps (no second profession, no fishing)
    for k = 1, 6 do
        local i = list[k]
        if i and select(7, GetProfessionInfo(i)) == 333 then return true end
    end
    return false
end

-- ---------- the mailbox, the other characters, gathering ----------

-- What the mailbox holds: attachments of letters without cash on delivery. Read at the mailbox.
local function snapshotMail()
    if not GetInboxNumItems then return end
    local shown, total = GetInboxNumItems()
    local out = {}
    for i = 1, (shown or 0) do
        local _, _, _, _, _, cod = GetInboxHeaderInfo(i)
        if (cod or 0) == 0 then
            for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                local _, id, _, n = GetInboxItem(i, a)
                if id then out[id] = (out[id] or 0) + (n or 1) end
            end
        end
    end
    -- the mailbox shows 50 letters and the server may hold more: then this is only a part of it
    local partial = type(total) == "number" and type(shown) == "number" and total > shown
    ns.mailPartial = partial
    ns.char.mail = out
    -- a part of the mailbox proves nothing about what it does not show
    if not partial then ns.ClampOnWay(out) end
    ns.char.mailSeq = ns.char.waySeq or 0
end
ns.SnapshotMail = snapshotMail

-- What our buttons bought at the auction house goes to the mailbox, not into the bags. Until it
-- is taken it counts as had, so leaving and coming back, another run on the bar or a new plan
-- never asks to buy it again. GulliCraftProfitCharDB.onWay: item id -> { { n, seq, at } },
-- `seq` counts purchases (a plan or a mailbox read notes the count it saw), `at` is time().
local ARRIVE_WAIT = 30 -- seconds a letter may take before the mailbox read counts against it
-- `real`: a purchase clicked before the simulation started, confirmed while it runs.
function ns.NoteOnWay(id, n, real)
    if not id or not n or n <= 0 or (ns.sim and not real) then return end
    local c = ns.char
    if not c then return end
    c.onWay = c.onWay or {}
    c.waySeq = (c.waySeq or 0) + 1
    local list = c.onWay[id] or {}
    list[#list + 1] = { n = n, seq = c.waySeq, at = time and time() or 0 }
    c.onWay[id] = list
    if ns.StagesBought then ns.StagesBought() end
end
-- Units of an item bought after purchase number `since` and not taken from the mail yet.
function ns.OnWay(id, since)
    local list = ns.char and ns.char.onWay and ns.char.onWay[id]
    local n = 0
    for _, e in ipairs(list or {}) do if (e.seq or 0) > (since or 0) then n = n + e.n end end
    return n
end
-- Units taken from the mailbox: the oldest purchases first.
function ns.CutOnWay(id, n)
    local c = ns.char
    local list = c and c.onWay and c.onWay[id]
    if not list then return end
    local keep = {}
    for _, e in ipairs(list) do
        local cut = math.min(n, e.n)
        e.n, n = e.n - cut, n - cut
        if e.n > 0 then keep[#keep + 1] = e end
    end
    c.onWay[id] = #keep > 0 and keep or nil
end
-- The mailbox was read: what it no longer holds was taken (it is in the bags now), oldest first.
-- A purchase of the last moments may not have arrived yet, so it is left alone.
function ns.ClampOnWay(inbox)
    local c = ns.char
    if not c or not c.onWay then return end
    local now = time and time() or 0
    for id, list in pairs(c.onWay) do
        local total = 0
        for _, e in ipairs(list) do if now - (e.at or 0) >= ARRIVE_WAIT then total = total + e.n end end
        local extra = total - (inbox[id] or 0)
        local keep = {}
        for _, e in ipairs(list) do
            if extra > 0 and now - (e.at or 0) >= ARRIVE_WAIT then
                local cut = math.min(extra, e.n)
                e.n, extra = e.n - cut, extra - cut
            end
            if e.n > 0 then keep[#keep + 1] = e end
        end
        c.onWay[id] = #keep > 0 and keep or nil
    end
end
-- What the bags hold, and what was bought for the plan at the auction since it was made.
function ns.HaveFor(state)
    local since = state and state.waySeq or 0
    return function(id) return count(id) + ns.OnWay(id, since) end
end

-- Units of an item on this account's other characters, from Gulli Chores (read only), and the
-- character with the most.
local altChars -- the characters read once for many items (ns.WindowState)
function ns.AltCount(id)
    local n, who, most = 0, nil, 0
    for _, c in ipairs(altChars or ns.Skin.AccountChars()) do
        if not c.me then
            local k = (tonumber(c.items[id]) or 0) + (tonumber(c.bank[id]) or 0)
            n = n + k
            if k > most then who, most = c.full or c.name or c.key, k end
        end
    end
    return n, who
end

-- Marks an item the player gathers (herbs, ore, skins): the plan never buys it.
-- In the simulation the marks are the simulation's own copy and go with it.
function ns.Gathered() return ns.sim and ns.sim.gather or ns.db.gather end
-- What a vendor sells (a trade supply, or a price seen at a vendor) is never gathered: a mark on
-- it would hide the purchase (Bottle of Dalaran Noir "to gather" x331).
function ns.CanGather(id)
    return id ~= nil and not ns.VENDOR_ITEMS[id] and not ns.VendorPrice(id)
end
-- false when the item cannot be marked
function ns.SetGather(id, on)
    if not id then return false end
    if on and not ns.CanGather(id) then return false end
    ns.Gathered()[id] = on and true or nil
    ns.Rebuild(true)
    return true
end
-- Marks of older versions on what a vendor sells go.
function ns.TidyGather()
    for id in pairs(ns.db.gather) do
        if not ns.CanGather(id) then ns.db.gather[id] = nil end
    end
end

-- Takes a craft out of every route (learned, from a trainer or from a pattern alike), or puts it
-- back. Saved by recipe for every character.
function ns.SkipSet()
    if ns.sim then return ns.sim.skip end
    if type(ns.db.skip) ~= "table" then ns.db.skip = {} end
    return ns.db.skip
end
function ns.SetSkip(rid, on)
    if not rid then return end
    ns.SkipSet()[rid] = on and true or nil
    if not ns.sim then
        if on then ns.ForgetPicks(nil, rid, ns.view.pin) end
        ns.PinRebase(ns.view.pin)
    end
    ns.Rebuild(true)
end

-- The skill levels Data.lua has for a recipe. The modern API keys recipes by spell, the classic
-- one by the item made (then the key is the item and must not be read as a spell).
local function levels(rid, rec)
    local D = ns.Data or {}
    local byItem = rec.out and D.item and D.item[rec.out]
    local bySpell = rid ~= rec.out and D.spell and D.spell[rid]
    if bySpell then
        if byItem then return { byItem[1], bySpell[1], bySpell[2], bySpell[3] } end
        return bySpell
    end
    return byItem
end

-- Recipes the ordinary trainers do not teach: one trainer per faction does (the Shadoweave
-- tailors), named with the city's area id so the city shows in the client's language.
local SHADOWEAVE = { Horde = { "Josephine Lister", 1497 }, Alliance = { "Jalane Ayrole", 1519 } }
ns.TRAINERS = {}
for _, rid in ipairs({ 12052, 12055, 12071, 12076, 12082 }) do ns.TRAINERS[rid] = SHADOWEAVE end

-- TEMPORARY (2026-11-19): WoW Forever's Shadoweave trainers teach these only from skill 200,
-- not 175, which looks like a game bug. The learn level is raised to at least this; the
-- colours stay as the data says. Remove this table once the game teaches them at 175 again.
ns.LEARN_MIN = {}
for rid in pairs(ns.TRAINERS) do ns.LEARN_MIN[rid] = 200 end
local function trainerWho(rid)
    local t = ns.TRAINERS[rid]
    t = t and t[UnitFactionGroup and UnitFactionGroup("player") or ""]
    if not t then return nil end
    local city = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(t[2])
    return { (type(city) == "string" and city ~= "") and (t[1] .. ", " .. city) or t[1] }, { t[1] }
end

-- ---------- profession specializations ----------

-- Recipes only one specialization of a profession can learn (owner's decision of 2026-11-19:
-- offered only when the character chose that specialization; with none, or another, never).
-- Key: the specialization's own spell (what the game gives when it is chosen). The Weaponsmith's
-- masters need the Weaponsmith too, which their spell implies. Tailoring has none in WoW Forever.
-- A recipe of content WoW Forever keeps closed (Data.gone: Thorium Brotherhood, Molten Core, Zul'Gurub)
-- is left out; it comes back here when that content opens.
ns.SPECS = {
    [20219] = { 12899, 12895, 12897, 12902, 12903, 12905, 12906, 12907, 12759, 23489, 23129, 1266937 }, -- Gnomish Engineer
    [20222] = { 12718, 12717, 12716, 12715, 12760, 8895, 12755, 12754, 12908, 12758, 23486 }, -- Goblin Engineer
    [10656] = { 10619, 10650, 19060, 22926 }, -- Dragonscale Leatherworking
    [10658] = { 10630, 10632, 19078 }, -- Elemental Leatherworking
    [10660] = { 10621, 10647, 19073, 19080, 19086, 19104 }, -- Tribal Leatherworking
    [9788] = { 16745, 16742, 16744, 16741, 27829, 16724, 16729, 16660, 16655, 16667, 15296, 9974, 9954 }, -- Armorsmith
    [9787] = { 16995, 15294, 10007, 15292, 10015, 10003 }, -- Weaponsmith
    [17041] = { 16991, 16994, 16970 }, -- Master Axesmith
    [17039] = { 16990, 27832, 16985, 16978 }, -- Master Swordsmith
    [17040] = { 16988, 16993, 27830, 16983, 16973 }, -- Master Hammersmith
}
ns.SPEC_OF = {}
for spec, list in pairs(ns.SPECS) do for _, rid in ipairs(list) do ns.SPEC_OF[rid] = spec end end

local function knowsSpell(id) return ns.Game.KnowsSpell(id) == true end

-- Whether this character has the specialization: the game knows its spell, or the character
-- already knows one of its recipes (a client that names the spell otherwise still shows that).
function ns.HasSpec(spec)
    if knowsSpell(spec) then return true end
    for _, prof in pairs(ns.char and ns.char.profs or {}) do
        for _, rid in ipairs(ns.SPECS[spec] or {}) do
            local rec = prof.recipes and prof.recipes[rid]
            if rec and rec.learned then return true end
        end
    end
    return false
end

-- Recipes the specialization's trainer teaches its own engineers, while the others buy the pattern
-- such an engineer makes (Data.src kind "c"): recipe spell -> specialization spell.
ns.SPEC_TEACHES = { [11454] = 20219, [11456] = 20222 } -- Inlaid Mithril Cylinder, Goblin Rocket Fuel

-- The specialization's name in the client's language.
function ns.SpecName(spec)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spec)
    if type(name) ~= "string" or name == "" then name = GetSpellInfo and GetSpellInfo(spec) end
    return type(name) == "string" and name ~= "" and name or nil
end

-- ---------- where an NPC stands ----------

-- Data.npc has the place of every vendor and trainer the data names (area id, x, y in map
-- percent). The area's name comes from the game, so it shows in the client's language.
local MAP = C_Map or {}
local KALIMDOR, EASTERN = 1414, 1415
function ns.NpcSpot(name)
    local d = name and ns.Data and ns.Data.npc and ns.Data.npc[name]
    if not d then return nil end
    local zone = MAP.GetAreaInfo and MAP.GetAreaInfo(d[1])
    if type(zone) ~= "string" or zone == "" then zone = nil end
    return { who = name, area = d[1], zone = zone, x = d[2], y = d[3], label = zone and (name .. ", " .. zone) or name }
end

-- A rank quest's name: the game's own in the client's language, else ours (Locales).
function ns.QuestName(l)
    local t = l.quest and C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(l.quest)
    if type(t) == "string" and t ~= "" then return t end
    return (l.qname and ns.L[l.qname]) or ""
end

-- The one of `names` to go to: the one in the player's zone, else the first with a known place,
-- else only the first name. Returns { who, label, [area, zone, x, y] }.
function ns.PickNpc(names)
    if type(names) ~= "table" or not names[1] then return nil end
    local id = MAP.GetBestMapForUnit and MAP.GetBestMapForUnit("player")
    local info = id and MAP.GetMapInfo and MAP.GetMapInfo(id)
    local here = info and info.name
    local first
    for _, name in ipairs(names) do
        local s = ns.NpcSpot(name)
        if s and s.zone then
            if here and s.zone == here then return s end
            first = first or s
        end
    end
    return first or { who = names[1], label = names[1] }
end

-- A map pin on a spot of ns.PickNpc, through the world map's own waypoint (and TomTom's arrow
-- when it is installed). With `open` the world map opens there too. Returns true when it is set.
local mapOfZone
function ns.SetPin(spot, open)
    if not (spot and spot.zone and spot.x and MAP.SetUserWaypoint and UiMapPoint and MAP.GetMapChildrenInfo) then return false end
    if not mapOfZone then
        mapOfZone = {}
        for _, c in ipairs({ KALIMDOR, EASTERN }) do
            for _, m in ipairs(MAP.GetMapChildrenInfo(c, nil, true) or {}) do
                if m.name and not mapOfZone[m.name] then mapOfZone[m.name] = m.mapID end
            end
        end
    end
    local id = mapOfZone[spot.zone]
    if not id then return false end
    MAP.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, spot.x / 100, spot.y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    -- one TomTom waypoint of ours at a time: the one before goes, so its map never fills up
    if ns.tomtom and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtom) end
    ns.tomtom = nil
    if TomTom and TomTom.AddWaypoint then
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, id, spot.x / 100, spot.y / 100,
            { title = spot.who, from = CALLER })
        if ok then ns.tomtom = uid end
    end
    if open then ns.OpenMap(id) end
    return true
end

-- Opens the world map on a map id, out of combat only. C_Map.OpenWorldMap lets the game open it
-- from its own event, so the map's pins are made in secure code: an addon's call of
-- OpenWorldMap or SetMapID taints them and the game blocks SetPassThroughButtons.
function ns.OpenMap(id)
    if not id or (InCombatLockdown and InCombatLockdown()) then return false end
    if C_Map and C_Map.OpenWorldMap then
        C_Map.OpenWorldMap(id)
    elseif OpenWorldMap then
        OpenWorldMap(id)
    elseif WorldMapFrame and WorldMapFrame.SetMapID and ShowUIPanel then
        ShowUIPanel(WorldMapFrame)
        WorldMapFrame:SetMapID(id)
    else
        return false
    end
    if ns.BehindMap then ns.BehindMap() end
    return true
end

-- ---------- reputation ----------

local function standingId(label)
    for i = 1, 8 do
        if label == _G["FACTION_STANDING_LABEL" .. i] or label == _G["FACTION_STANDING_LABEL" .. i .. "_FEMALE"] then return i end
    end
end

-- The reputation list as the game gives it now, merged into what this character saw before
-- (GulliCraftProfitCharDB.rep: faction name -> 1 Hated .. 8 Exalted). Before the reputation
-- window was opened the game may give a short list or none, so a pattern's line alone is no
-- proof; a faction read once stays known. `repFull` is set when no group of the list was folded,
-- so a faction missing from it then was never met. Returns whether anything changed.
function ns.ReadRep()
    local c = ns.char
    if not c then return false end
    c.rep = c.rep or {}
    local rep, changed, seen, folded = c.rep, false, 0, false
    local function note(name, reaction, header, collapsed, hasRep)
        if header and collapsed then folded = true end
        if type(name) ~= "string" or name == "" or type(reaction) ~= "number" or reaction < 1 then return end
        if header and not hasRep then return end
        seen = seen + 1
        if rep[name] ~= reaction then rep[name], changed = reaction, true end
    end
    local R = C_Reputation
    if R and R.GetNumFactions and R.GetFactionDataByIndex then
        local ok, num = pcall(R.GetNumFactions)
        for i = 1, ok and tonumber(num) or 0 do
            local okd, d = pcall(R.GetFactionDataByIndex, i)
            if okd and type(d) == "table" then note(d.name, d.reaction, d.isHeader, d.isCollapsed, d.isHeaderWithRep) end
        end
    elseif GetNumFactions and GetFactionInfo then
        for i = 1, GetNumFactions() or 0 do
            local n, _, s, _, _, _, _, _, header, collapsed, hasRep = GetFactionInfo(i)
            note(n, s, header, collapsed, hasRep)
        end
    end
    if seen > 0 and not folded and not c.repFull then c.repFull, changed = true, true end
    return changed
end

-- The character's standing with a faction by name: a number, false when the whole list was read
-- and the faction is not in it (never met), nil when Craft Profit cannot tell yet.
local function standingOf(name)
    local rep = ns.char and ns.char.rep
    if rep and rep[name] then return rep[name] end
    if ns.char and ns.char.repFull then return false end
    return nil
end

-- Factions of patterns left out because their standing is not known yet (filled by ns.State).
ns.repUnknown = {}

-- Whether a pattern asks for a reputation the character does not have, and the tooltip line that
-- says so. The game paints that line red when it is not met, but before the reputation window was
-- opened it may leave it white, so the saved standing decides; a faction whose standing is not
-- known yet counts as not met (and goes into ns.repUnknown for the banner). An item the client
-- has not loaded yet counts as no requirement until its name loads (ns.repWaiting marks the plan).
function ns.RepMissing(item)
    local T = C_TooltipInfo
    if not item or not T or not T.GetItemByID then return false end
    local ok, data = pcall(T.GetItemByID, item)
    if not ok or type(data) ~= "table" or not data.lines then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
        return false
    end
    local repFmt = ITEM_REQ_REPUTATION or "Requires %s - %s"
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
            local fac, label = ns.Skin.FormatMatch(repFmt, text)
            if fac then
                -- the simulated character is new: it has no reputation at all
                if ns.sim then return true, text end
                local err = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ErrorLine
                if err and line.type == err then return true, text end
                local c = line.leftColor
                local red = type(c) == "table" and type(c.r) == "number" and c.r > 0.9 and c.g < 0.3 and c.b < 0.3
                if red then return true, text end
                local need = standingId(label)
                if not need then return false, text end
                local have = standingOf(fac)
                if have == nil then
                    ns.repUnknown[fac] = true
                    return true, text
                end
                return (have or 0) < need, text
            end
        end
    end
    return false
end

-- The character's standing with a faction by its id, and the faction's name in the client's
-- language; each nil when the game does not say (a faction never met).
local function standingById(id)
    local name, have
    local R = C_Reputation
    if R and R.GetFactionDataByID then
        local ok, f = pcall(R.GetFactionDataByID, id)
        if ok and type(f) == "table" then name, have = f.name, f.reaction end
    elseif GetFactionInfoByID then
        local n, _, s = GetFactionInfoByID(id)
        name, have = n, s
    end
    local readable = ns.Game.Readable
    if not readable(name) or type(name) ~= "string" then name = nil end
    if not readable(have) or type(have) ~= "number" then have = nil end
    if not have and name then
        have = standingOf(name)
        if have == nil then ns.repUnknown[name] = true end
    end
    return have or nil, name
end

-- What the last plan read for the factions of vendor patterns: faction id -> standing or 0
-- (ns.RepChanged compares it, since the list may hide a faction under a folded head).
ns.repSeen = {}

-- Whether the vendors of a pattern sell it to this character: WoW Forever keeps most standings on
-- the vendor, not on the pattern, so its tooltip says nothing (Data.rep: pattern -> the standing,
-- then "faction id|side" of each faction that sells it, with "|vendor" where one side has several).
-- Returns true and what it asks for when no faction sells it yet, else false, nil and the vendors
-- that do (nil for all of them). A pattern in the bags, the bank or the mailbox was bought already.
function ns.VendorRepMissing(item, side, it)
    local d = ns.Data and ns.Data.rep and ns.Data.rep[item]
    if not d or (it and (it.bags > 0 or it.bank > 0 or (it.mail or 0) > 0)) then return false end
    local mine, open, asks, who = false, false, nil, nil
    for i = 2, #d do
        local id, s, vendor = d[i]:match("^(%d+)|(%a+)|?(.*)$")
        id = tonumber(id)
        if id and s:find(side, 1, true) then
            mine = true
            local have, name
            -- the simulated character is new: it has no reputation at all
            if not ns.sim then
                have, name = standingById(id)
                ns.repSeen[id] = have or 0
            end
            if have and have >= d[1] then
                open = true
                if vendor ~= "" then who = who or {}; who[#who + 1] = vendor end
            elseif name and not asks then
                local label = _G["FACTION_STANDING_LABEL" .. d[1]]
                asks = label and (ITEM_REQ_REPUTATION or "Requires %s - %s"):format(name, label)
            end
        end
    end
    if open or not mine then return false, nil, who end
    return true, asks
end

-- The factions whose standing the window waits for: left out of the last plan and still not read.
function ns.RepUnknown()
    local out = {}
    for fac in pairs(ns.repUnknown) do
        if standingOf(fac) == nil then out[#out + 1] = fac end
    end
    table.sort(out)
    return out
end

-- Where a recipe not learned yet comes from, and its price. Data.lua names the pattern and its
-- vendors; a pattern sells to a vendor for a quarter of what the vendor asks, so the price is
-- four times its sell price until the vendor was seen. A pattern on the auction costs its
-- Auctionator price. A recipe with no pattern comes from the trainer, whose price is known
-- once a trainer window was open, else from Wowhead (Data.train), and guessed from the skill
-- until then; a recipe Data.how names (no trainer teaches it) is no trainer's.
local function recipeSource(state, rid, rec, skill)
    -- a recipe the trainer teaches is learned there, even when a vendor also sells its pattern
    local cost = rec.name and ns.db.trainer[rec.name]
    local who, npc
    if rid ~= rec.out then who, npc = trainerWho(rid) end
    if cost then return { t = "trainer", cost = cost, est = false, who = who, npc = npc } end
    local train = ns.Data and ns.Data.train and rid ~= rec.out and ns.Data.train[rid]
    if train then return { t = "trainer", cost = train, est = false, who = who, npc = npc } end
    local spec = rid ~= rec.out and ns.SPEC_TEACHES[rid]
    if spec and ns.HasSpec(spec) then
        return { t = "trainer", cost = ns.TrainerGuess(skill and skill[1]), est = true, who = who, npc = npc }
    end
    local D = ns.Data and ns.Data.src
    local d = D and rid ~= rec.out and D[rid]
    if d then
        local item = d[2]
        itemFor(state, item)
        local it = state.items[item]
        if ns.nameWaiting[item] then ns.repWaiting[item] = true end
        local fac = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
        local who = {}
        for i = 3, #d do
            local name, f = d[i]:match("^(.-)|(%a+)$")
            if name and f:find(fac, 1, true) then who[#who + 1] = name end
        end
        local src
        local closed, asks, open = ns.VendorRepMissing(item, fac, it)
        if open then who = open end
        -- a vendor Wowhead names without a faction ("|AH") or with no name at all sells to both
        if d[1] == "v" and not closed and (#who > 0 or #d == 2) then
            local seen = ns.VendorPrice(item)
            src = { t = "vendor", cost = seen or ns.VendorGuess(it.vend), est = not seen, who = #who > 0 and who or nil,
                    npc = #who > 0 and who or nil }
        end
        -- an old auction price of a pattern is only an estimate, like an old reagent price
        local ways
        if it.ah then
            local ah = { t = "ah", cost = it.ah, est = (it.age or 0) > ns.FRESH_DAYS or nil }
            -- a vendor has it too: ns.PickSources says which one it is for the settings
            if src then
                ways = { vendor = src, ah = ah }
                ah.item, ah.text = item, rec.source
            else
                src = ah
            end
        end
        if closed and not src then return { t = "rep", item = item, text = asks or rec.source } end
        -- a pattern another profession makes ("c") comes only from the auction: no price, no way
        src = src or { t = d[1] == "q" and "quest" or d[1] == "c" and "text" or "drop" }
        src.item, src.text = item, rec.source
        -- a pattern this character cannot learn yet for want of reputation is no way to get it
        local missing, line = ns.RepMissing(item)
        if missing then return { t = "rep", item = item, text = line } end
        return src, ways
    end
    -- nothing says a trainer teaches it (no price, no trainer source): never a guessed trainer price
    local how = ns.Data and ns.Data.how and rid ~= rec.out and ns.Data.how[rid]
    if how then return { t = how == "q" and "quest" or how == "d" and "drop" or "text", text = rec.source } end
    if (rec.book and not rec.pattern) or (ns.Data and ns.Data.spell and rid ~= rec.out and ns.Data.spell[rid]) then
        return { t = "trainer", cost = ns.TrainerGuess(skill and skill[1]), est = true }
    end
    return { t = "text", text = rec.source }
end

-- The profession the window shows and its saved data; nil before any scan.
-- { orange, yellow, grey } of one saved recipe and whether it is a guess.
function ns.RecipeSkill(rid, rec)
    local skill, guess
    -- a recipe of the book has its levels with it
    if rec.book then skill, guess = { rec.book[1], rec.book[2], rec.book[3] }, false
    else skill, guess = ns.Thresholds(levels(rid, rec), rec.obs, rec.grey, rec.learned) end
    -- a trainer that asks for another skill than the data says wins: the levels move with it
    local req = not rec.learned and rec.name and ns.db.trainerReq[rec.name]
    if req and skill and skill[1] and req ~= skill[1] then
        local d = req - skill[1]
        skill = { skill[1] + d, skill[2] and skill[2] + d, skill[3] and skill[3] + d, skill[4] and skill[4] + d }
    end
    local min = not rec.learned and ns.LEARN_MIN[rid]
    if min and skill and skill[1] and skill[1] < min then
        skill = { min, skill[2], skill[3], skill[4] }
    end
    return skill, guess
end

local function current()
    -- the simulation: a profession built from the recipe book, never saved
    if ns.sim then
        if not ns.sim.prof then return nil end -- still on its conditions page
        return ns.sim.name, ns.sim.prof
    end
    local db = charDB()
    local name = db.current
    local prof = name and db.profs[name]
    if not prof or empty(prof) or owned(name) == false then
        name, prof = nil, nil
        for n, p in pairs(db.profs) do
            if not empty(p) and owned(n) ~= false and (not name or n < name) then name, prof = n, p end
        end
        if not prof then return nil end
        db.current = name
    end
    return name, prof
end

-- Only the skill of that profession, without its recipes and items: cheap enough for the
-- settings column, which needs the target and the crafts cap on every click.
function ns.Skill()
    local name, prof = current()
    if not name then return nil end
    -- the simulation plans the whole way: the level a rank asks for is told, not a stop
    -- the skill line and the side name the rank books, quests and trainers (ns.RankWay)
    local line = prof.sim and ns.sim and ns.sim.line or (ns.SkillLineOf and ns.SkillLineOf(name)) or prof.line
    local side = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
    return { name = name, skill = prof.skill or 0, cap = prof.cap or 0, level = prof.sim and 60 or (UnitLevel("player") or 0),
             icon = prof.icon, items = {}, recipes = {}, sim = prof.sim or nil, line = line, side = side }
end

-- The profession the window shows, as a plain table for Core.lua; nil before any scan.
-- It reads counts and prices of every item, so it runs only in a calculation (ns.Tick).
function ns.State()
    local name, prof = current()
    if not name then return nil end
    local state = ns.Skill()
    -- no auction price addon: reagents at a guessed price, and no profit routes
    state.noPrices = not ns.HasPrices() or nil
    state.now = time and time() or nil -- how old the lots read at the auction are (ns.MarketTake)
    state.waySeq = ns.char and ns.char.waySeq or 0 -- purchases after this one came after the plan
    local gone = ns.Data and ns.Data.gone or {}
    local sim = prof.sim
    -- a simulated character has no other profession to disenchant with
    state.enchanter = not sim and ns.Enchanter() or nil
    local skips = ns.SkipSet()
    ns.ReadRep()
    ns.repUnknown = {}
    for rid, rec in pairs(prof.recipes) do
        ns.Tick()
        -- a recipe the client lists but WoW Forever does not give (Season of Discovery, closed raids)
        if (rec.learned or not gone[rid]) and (sim or belongs(rid, name)) then
            local skill, guess = ns.RecipeSkill(rid, rec)
            local src, ways
            if not rec.learned then src, ways = recipeSource(state, rid, rec, skill) end
            -- a recipe that comes with the profession costs nothing
            if rec.free and src and src.t == "trainer" then src = { t = "trainer", cost = 0, est = false } end
            -- a recipe of a specialization this character did not choose is no way to go
            local spec = not rec.learned and ns.SPEC_OF[rid]
            if spec and (sim or not ns.HasSpec(spec)) then
                src, ways = { t = "spec", spec = spec, text = ns.SpecName(spec) }, nil
            end
            -- the tools the game named for this recipe, else what another character's scan saw
            local tools = rec.tools
            if tools == nil and ns.db.tools and ns.db.tools[rid] then tools = ns.db.tools[rid] end
            local places, station = placesOf(rid, rec)
            state.recipes[rid] = { name = rec.name or tostring(rid), skill = skill, guess = guess, r = rec.r or {},
                                   out = rec.out, count = rec.count, learned = rec.learned, src = src, ways = ways, icon = rec.icon,
                                   skip = skips[rid] == true or nil, places = places, station = station,
                                   tools = tools or nil, toolBlocked = rec.toolBlocked and true or nil,
                                   cd = ns.COOLDOWNS[rid] or rec.cd, cdReady = rec.cdReady }
            for id in pairs(rec.r or {}) do itemFor(state, id) end
            for _, id in ipairs(tools or {}) do itemFor(state, id) end
            if station then itemFor(state, station) end
            if rec.out then itemFor(state, rec.out) end
        end
    end
    -- the rank books and the items of the rank quests (Clamlette Surprise)
    for _, id in ipairs(ns.RankItems(state.line)) do itemFor(state, id) end
    -- the character's other professions that make a reagent here (Smelting for Blacksmithing and
    -- Engineering): the plan may make that reagent itself when that is cheaper, never levels with it
    local need = {}
    for _, r in pairs(state.recipes) do for id in pairs(r.r) do need[id] = true end end
    for other, p in pairs(charDB().profs) do
        -- the simulated character has no other professions
        if not sim and other ~= name and not empty(p) and owned(other) ~= false then
            for rid, rec in pairs(p.recipes or {}) do
                if rec.learned and rec.out and need[rec.out] and not state.recipes[rid] and belongs(rid, other) then
                    local places, station = placesOf(rid, rec)
                    state.recipes[rid] = { name = rec.name or tostring(rid), r = rec.r or {}, out = rec.out,
                                           count = rec.count, learned = true, icon = rec.icon, other = other,
                                           places = places, station = station,
                                           skip = skips[rid] == true or nil }
                    for id in pairs(rec.r or {}) do itemFor(state, id) end
                    if station then itemFor(state, station) end
                    itemFor(state, rec.out)
                end
            end
        end
    end
    ns.PickSources(state, ns.Prefs(ns.SavedPrefs()))
    return state
end

-- ---------- the game's profession window (Window.lua) ----------

-- The profession the game's window shows, by name, when it is this character's own; nil for a
-- trade link, the guild's or an NPC's, and before its recipes were read.
function ns.WindowProfession()
    if not ns.char or foreign() then return nil end
    local name = windowLine()
    local p = name and ns.char.profs[name]
    if not p or not next(p.recipes or {}) or owned(name) == false then return nil end
    return name
end

-- Runs fn(...) as if no simulation ran: the game's window is about the real character. Never
-- pauses inside, so the simulation is back before anything else looks.
function ns.Real(fn, ...)
    local sim = ns.sim
    ns.sim = nil
    local ok, res = pcall(fn, ...)
    ns.sim = sim
    if not ok then error(res, 0) end
    return res
end

-- That profession as a state for ns.CraftRow: every recipe the window lists, the ones not
-- learned yet too, and the other professions' recipes that make a reagent. No sources and no
-- thresholds of a route, so it costs little. `tick` runs between two recipes.
function ns.WindowState(name, tick)
    local prof = ns.char.profs[name]
    local state = { name = name, skill = prof.skill or 0, cap = prof.cap or 0, items = {}, recipes = {},
                    now = time and time() or nil, enchanter = ns.Enchanter() or nil }
    local chars = ns.Skin.AccountChars()
    local function fill(rid, rec, other)
        state.recipes[rid] = { name = rec.name or tostring(rid), skill = not other and ns.RecipeSkill(rid, rec) or nil,
                               r = rec.r or {}, out = rec.out, count = rec.count, learned = rec.learned, other = other,
                               tools = rec.tools or (ns.db.tools and ns.db.tools[rid]) or nil,
                               toolBlocked = rec.toolBlocked and true or nil,
                               cd = not other and (ns.COOLDOWNS[rid] or rec.cd) or nil, cdReady = rec.cdReady }
        for id in pairs(rec.r or {}) do itemFor(state, id) end
        for _, id in ipairs(state.recipes[rid].tools or {}) do itemFor(state, id) end
        if rec.out then itemFor(state, rec.out) end
    end
    local function add(...)
        altChars = chars
        local ok, err = pcall(ns.Real, fill, ...)
        altChars = nil
        if not ok then error(err, 0) end
    end
    -- the ids first: a scan between two frames may change the saved recipes
    local function ids(recipes)
        local out = {}
        for rid in pairs(recipes or {}) do out[#out + 1] = rid end
        return out
    end
    local need, others = {}, {}
    for other, p in pairs(ns.char.profs) do
        if other ~= name and not empty(p) and owned(other) ~= false then others[#others + 1] = other end
    end
    for _, rid in ipairs(ids(prof.recipes)) do
        local rec = prof.recipes[rid]
        if rec and belongs(rid, name) then
            add(rid, rec)
            for id in pairs(rec.r or {}) do need[id] = true end
        end
        tick()
    end
    for _, other in ipairs(others) do
        local recipes = (ns.char.profs[other] or {}).recipes or {}
        for _, rid in ipairs(ids(recipes)) do
            local rec = recipes[rid]
            if rec and rec.learned and rec.out and need[rec.out] and not state.recipes[rid] and belongs(rid, other) then
                add(rid, rec, other)
                tick()
            end
        end
    end
    return state
end

-- The newest auction price age among the profession's items, in days, or nil.
function ns.PriceAge(state)
    local best
    for _, it in pairs(state and state.items or {}) do
        if it.ah and (not best or (it.age or 0) < best) then best = it.age or 0 end
    end
    return best
end

-- ---------- learning prices at vendors and trainers ----------

-- Retail has only C_MerchantFrame.GetItemInfo; GetMerchantItemInfo is the classic one.
local function merchantInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local t = C_MerchantFrame.GetItemInfo(i)
        if not t then return nil end
        return t.price, t.stackCount, t.hasExtendedCost, t.numAvailable
    end
    if GetMerchantItemInfo then
        local _, _, price, stack, avail, _, _, extended = GetMerchantItemInfo(i)
        return price, stack, extended, avail
    end
end
ns.MerchantInfo = merchantInfo

local function learnVendor()
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local price, stack, extended = merchantInfo(i)
        if id and price and price > 0 and not extended then
            local unit = price / math.max(1, stack or 1)
            ns.char.vendor[id] = math.floor(unit + 0.5)
            ns.db.vendor[id] = math.floor(unit / (1 - barterShare()) + 0.5)
        end
    end
end

local function learnTrainer()
    for i = 1, (GetNumTrainerServices and GetNumTrainerServices() or 0) do
        local name = GetTrainerServiceInfo(i)
        local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
        if name and cost and cost > 0 then ns.db.trainer[name] = cost end
        -- the skill the trainer asks for: the game's own word on when the recipe can be learned
        if name and GetTrainerServiceSkillReq then
            local _, rank = GetTrainerServiceSkillReq(i)
            if type(rank) == "number" and rank > 0 then ns.db.trainerReq[name] = rank end
        end
    end
end

-- ---------- /gcp probe ----------

-- What this client offers, for the first try in WoW Forever.
function ns.Probe()
    local T = C_TradeSkillUI
    local lines = {}
    local function yes(v) return v and "yes" or "no" end
    lines[#lines + 1] = "Auctionator API v1: " .. yes(auctionator())
    lines[#lines + 1] = "Price addons: " .. (#ns.PriceAddons() > 0 and table.concat(ns.PriceAddons(), ", ") or "none")
    lines[#lines + 1] = "C_TradeSkillUI: " .. yes(T) .. ", GetAllRecipeIDs: " .. yes(T and T.GetAllRecipeIDs)
        .. ", GetRecipeSchematic: " .. yes(T and T.GetRecipeSchematic)
    lines[#lines + 1] = "classic GetTradeSkillInfo: " .. yes(GetTradeSkillInfo)
    local name, skill, cap = professionLine()
    lines[#lines + 1] = "open profession: " .. tostring(name) .. " " .. tostring(skill) .. "/" .. tostring(cap)
    if T and T.GetAllRecipeIDs and name then
        local ids = T.GetAllRecipeIDs() or {}
        local learned, first = 0, nil
        for _, rid in ipairs(ids) do
            local i = T.GetRecipeInfo(rid)
            if i and i.learned then learned = learned + 1; first = first or i end
        end
        lines[#lines + 1] = "recipes: " .. #ids .. ", learned " .. learned
        if first then
            lines[#lines + 1] = "first: " .. tostring(first.name) .. " difficulty " .. tostring(first.relativeDifficulty)
                .. " maxTrivialLevel " .. tostring(first.maxTrivialLevel) .. " numSkillUps " .. tostring(first.numSkillUps)
        end
    end
    local ah = ns.AuctionPrice(2589) -- Linen Cloth
    lines[#lines + 1] = "Linen Cloth price: " .. tostring(ah)
    return lines
end

-- ---------- the auction house: lots of the items a run buys ----------

local scan = { queue = {}, busy = nil, sold = {} } -- sold: item -> true, a click found no price for it
ns.scan = scan

local function saveLots(id, lots)
    scan.sold[id] = nil
    table.sort(lots, function(a, b) return a[1] < b[1] end)
    while #lots > ns.LOTS_MAX do table.remove(lots) end
    ns.db.lots[id] = { t = time(), l = lots }
end

-- Reads the answer to the search for `id` (modern commodities, else the classic list).
local function readLots(id)
    local A = C_AuctionHouse
    local lots = {}
    if A and A.GetNumCommoditySearchResults then
        for i = 1, A.GetNumCommoditySearchResults(id) or 0 do
            local r = A.GetCommoditySearchResultInfo(id, i)
            if r and r.unitPrice and r.quantity then lots[#lots + 1] = { r.unitPrice, r.quantity } end
        end
    elseif GetNumAuctionItems and GetAuctionItemInfo then
        for i = 1, (GetNumAuctionItems("list")) or 0 do
            local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
            if itemID == id and buyout and buyout > 0 and (count or 0) > 0 then
                lots[#lots + 1] = { math.floor(buyout / count), count }
            end
        end
    end
    return lots
end

-- The game's own queries go first (S.AuctionReady of the skin): a search of ours sent in the same
-- moment takes their place, and the auction window's list keeps spinning.
local function gateOpen()
    local S = ns.Skin
    return not (S and S.AuctionReady) or S.AuctionReady()
end
local function send(fn, ...)
    local S = ns.Skin
    if S and S.AuctionSend then return S.AuctionSend(fn, ...) end
    return pcall(fn, ...)
end

local function nextSearch()
    local id = scan.queue[1]
    if id and ns.atAH and not gateOpen() then
        -- false: a search waits for the gate, no answer is taken meanwhile
        scan.busy = false
        C_Timer.After(0.5, function() if scan.busy == false then nextSearch() end end)
        return
    end
    id = table.remove(scan.queue, 1)
    scan.busy = id
    if not id then
        if ns.Toast then ns.Toast(ns.L.LOTS_DONE) end
        ns.Rebuild(true)
        return
    end
    local A = C_AuctionHouse
    if A and A.SendSearchQuery and C_AuctionHouse.MakeItemKey then
        send(A.SendSearchQuery, A.MakeItemKey(id), {}, false)
    elseif QueryAuctionItems then
        QueryAuctionItems(itemName(id) or "", nil, nil, 0, false, nil, false, true)
    else
        scan.queue, scan.busy, scan.sold = {}, nil, {}
        return
    end
    -- no answer in time: the next item (one the auction had no price for a moment ago is gone)
    C_Timer.After(5, function()
        if scan.busy ~= id then return end
        if scan.sold[id] then saveLots(id, {}) end
        nextSearch()
    end)
end

-- `item` is whose results came (nil on the classic event): an answer to another search is not ours.
function ns.OnLots(item)
    local id = scan.busy
    if not id or (type(item) == "number" and item ~= id) then return end
    saveLots(id, readLots(id))
    C_Timer.After(0.5, function() if scan.busy == id then nextSearch() end end)
end

-- The answer to a search of an item sold one auction at a time (a pattern, gear): only "nobody
-- sells it" is kept, since lots also cap what the market takes of a product.
function ns.OnItemLots(key)
    local id, A = scan.busy, C_AuctionHouse
    if not id or type(key) ~= "table" or key.itemID ~= id or not (A and A.GetNumItemSearchResults) then return end
    local ok, num = pcall(A.GetNumItemSearchResults, key)
    if not ok then return end
    if (tonumber(num) or 0) > 0 then
        local old = ns.db.lots[id]
        if old and #(old.l or {}) == 0 then ns.db.lots[id] = nil end
    else saveLots(id, {}) end
    C_Timer.After(0.5, function() if scan.busy == id then nextSearch() end end)
end

-- With `allAH`, for the plan on show (a pinned route has its own settings); never in the simulation.
local function allFromAH()
    local v = ns.view
    if ns.sim or not (v and v.plan) then return false end
    local P = v.pin and ns.PinPrefs(v.pin) or ns.Prefs(ns.SavedPrefs())
    return P.allAH and P.buyAH and P.buyVendor or false
end
-- The auction has none of a line that a vendor sells too: the route is calculated again and sends
-- the player to the vendor. `none`: nobody sells it; else there are fewer than wanted, so its lots
-- are read first.
local function soldOut(line, none)
    if not allFromAH() then return end
    if none then
        saveLots(line.id, {})
        local it = ns.view.state and ns.view.state.items[line.id] or {}
        if it.buy or line.pattern or line.forRank then ns.Rebuild(true) end
    else
        scan.sold[line.id] = true
        scan.queue[#scan.queue + 1] = line.id
        if scan.busy == nil then nextSearch() end
    end
end

-- "Update the run's prices": searches each item the run buys at the auction, one at a time.
function ns.ScanLots(route)
    if not ns.atAH then return 0 end
    scan.queue = {}
    local seen = {}
    for _, e in ipairs(ns.Shopping(route)) do
        if e.id and not seen[e.id] then seen[e.id] = true; scan.queue[#scan.queue + 1] = e.id end
    end
    -- and what it buys at a vendor because the auction had none
    if allFromAH() then
        local items = ns.view.state and ns.view.state.items or {}
        for _, node in ipairs(route or {}) do
            for _, l in ipairs(ns.PinBuyStop(node) and node.kind == "vendor" and node.lines or {}) do
                local id = l.id or l.pattern
                if id and not seen[id] and (items[id] or {}).ah then seen[id] = true; scan.queue[#scan.queue + 1] = id end
            end
        end
    end
    -- and what the run sells there: how many are on sale caps what the market takes (ns.MarketTake)
    local plan = ns.view and ns.view.plan
    for id, k in pairs(plan and plan.sellAH or {}) do
        if k > 0 and not seen[id] then seen[id] = true; scan.queue[#scan.queue + 1] = id end
    end
    local n = #scan.queue
    if n > 0 and scan.busy == nil then nextSearch() end
    return n
end

-- ---------- the run as the player walks it ----------

-- Where the player stands: the open place a stop can be done at.
function ns.Place()
    if ns.atAH then return "ah" end
    if ns.atVendor then return "vendor" end
    if ns.atBank then return "bank" end
    if ns.atMail then return "mail" end
    return nil
end

-- The profession's skill now (the plan may be older), and whether the character knows a recipe now.
local function skillNow(v)
    local prof = ns.char and ns.char.profs and ns.char.profs[v.state and v.state.name or ""]
    return prof and prof.skill, prof
end
local function learnedNow(v)
    local _, prof = skillNow(v)
    return function(rid)
        local r = prof and prof.recipes and prof.recipes[rid]
        return (r and r.learned) or false
    end
end

-- A run the player can walk now: the first one, or a later one whose start the skill has
-- reached (the plan was made lower down and the skill went on since).
function ns.LegNow(v, k)
    v = v or ns.view
    k = k or v.leg or 1
    if k == 1 then return true end
    local l = v.legs and v.legs[k]
    if not l or l.unknown or not v.state or v.state.sim then return false end
    local skill = skillNow(v)
    return (skill and l.from and skill >= l.from) or false
end

-- How far the chosen run is (ns.Progress on the bags as they are now). For a later run the
-- stops of the runs before it come first: what came into the bags since the plan, the crafts
-- the game made and the skill go to them in their order, then to this run.
function ns.RunProgress()
    local v = ns.view
    if not v.route or not v.state then return {} end
    -- the simulation's shopping list is ticked off by what its buttons bought
    if v.state.sim and ns.SimShopOn(v) then return ns.SimShopProgress(v.route, v.state) end
    -- a simulated run is never walked: nothing of it is done
    if v.state.sim then
        local out = {}
        for i in ipairs(v.route) do out[i] = { lines = {}, segs = {}, left = 0, done = false } end
        return out
    end
    local skill = skillNow(v)
    local learned = learnedNow(v)
    local leg = v.leg or 1
    if leg == 1 then return ns.Progress(v.route, v.state, ns.HaveFor(v.state), v.made, v.marks, skill, learned) end
    if not v.legs or not v.legs[leg] then return {} end
    local all = {}
    for k = 1, leg - 1 do
        local l = v.legs[k]
        local plan = k == 1 and v.plan or (l and l.plan)
        local st = k == 1 and v.state or (l and l.state)
        if plan and st then
            for _, n in ipairs(ns.Route(st, plan)) do all[#all + 1] = n end
        end
    end
    local at = #all
    for _, n in ipairs(v.route) do all[#all + 1] = n end
    local prog = ns.Progress(all, v.state, ns.HaveFor(v.state), v.made, v.marks, skill, learned)
    local out = {}
    for i in ipairs(v.route) do out[i] = prog[at + i] end
    return out
end

-- Marks stop i done by hand, or not done again: the stops after it go on, whatever the bags say.
function ns.MarkDone(i, on)
    local v = ns.view
    if ns.sim then return end
    local n = v.route and v.route[i]
    if not n or not n.sig then return end
    v.marks = v.marks or {}
    v.marks[n.sig] = on and true or nil
    if ns.Refresh then ns.Refresh() end
end

-- The recipe of a spell the player cast: the spell itself (the modern API's recipe id), else the
-- recipe of that name (a classic recipe keyed by its item). By name: any learned recipe while a
-- profession window is open, else only a recipe of the route shown (every spell of a fight comes
-- here too, and the window may be closed while a batch goes on).
local function routeRecipes(v)
    local out = {}
    for _, n in ipairs(v.route or {}) do
        for _, sg in ipairs(n.segs or {}) do out[sg.rid] = true end
        for _, l in ipairs(n.lines or {}) do if l.recipe and n.kind == "craft" then out[l.recipe] = true end end
    end
    if ns.batch then out[ns.batch.rid] = true end
    return out
end
function ns.CastRecipe(spell)
    local v = ns.view
    local st = v and v.state
    if not st or not spell or st.sim then return nil end
    if st.recipes[spell] then return spell end
    local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)) or (GetSpellInfo and GetSpellInfo(spell))
    if not name then return nil end
    local only = not ns.profOpen and routeRecipes(v) or nil
    for id, r in pairs(st.recipes) do
        if r.name == name and r.learned and (not only or only[id]) then return id end
    end
    return nil
end

-- A craft the game finished: it counts for the craft stops of the run, and for the batch the
-- Make button started.
function ns.OnCast(spell)
    local v = ns.view
    local rid = ns.CastRecipe(spell)
    if not rid then return false end
    v.made = v.made or {}
    v.made[rid] = (v.made[rid] or 0) + 1
    ns.CountMade(rid)
    local b = ns.batch
    if b and b.rid == rid then
        b.made, b.cast = b.made + 1, nil
        if b.made >= b.of then ns.batch = nil end
    end
    if ns.PinPartOf(v, rid) then ns.AutoPin() end
    return true
end

-- The batch of the Make button: { rid, of, made, cast = { from, to } (ms of the cast that
-- runs) }, for the bar on the craft stop. It ends when it is made, the game stops it, or
-- nothing came of it for a while.
ns.batch = nil
local BATCH_QUIET = 15
function ns.BatchStart(rid, n)
    ns.batch = { rid = rid, of = n, made = 0, at = GetTime and GetTime() or 0 }
end
function ns.Batch()
    local b = ns.batch
    local t = GetTime and GetTime()
    -- a cast long past its end that the game never reported (full bags: no item, no success)
    if b and b.cast and t and t * 1000 > b.cast.to + ns.BAR_GAP * 1000 then
        b.at, b.cast = math.max(b.at, b.cast.to / 1000), nil
    end
    if b and not b.cast and t and (t - b.at > BATCH_QUIET or (b.closedAt and t - b.closedAt > ns.BAR_GAP)
        or (b.haltAt and t - b.haltAt > ns.BAR_GAP)) then ns.batch, b = nil, nil end
    return b
end
-- The game said its batch stopped (full bags, out of reagents, the player moved): unless the
-- next craft starts soon, the batch ends, and the craft button wakes up again.
function ns.BatchHalted()
    local b = ns.batch
    if not b then return end
    b.haltAt = GetTime and GetTime() or 0
    if C_Timer and C_Timer.After then
        C_Timer.After(ns.BAR_GAP + 0.2, function() if ns.Refresh then ns.Refresh() end end)
    end
end
-- A cast started or stopped: `event` UNIT_SPELLCAST_START, _INTERRUPTED or _FAILED, `cast` its
-- cast id. Another press of the same recipe while a craft runs fails with an id of its own and
-- ends nothing.
function ns.OnBatchCast(event, spell, cast)
    local b = ns.batch
    if not b or ns.CastRecipe(spell) ~= b.rid then return false end
    if event ~= "UNIT_SPELLCAST_START" and b.cast and b.castId and cast and cast ~= b.castId then return false end
    b.at = GetTime and GetTime() or 0
    if event == "UNIT_SPELLCAST_START" then
        local from, to
        if UnitCastingInfo then from, to = select(4, UnitCastingInfo("player")) end
        b.cast = (from and to and to > from) and { from = from, to = to } or nil
        b.closedAt, b.haltAt, b.started, b.castId = nil, nil, true, cast
    else
        ns.batch = nil
    end
    return true
end

-- ---------- buying at the auction house ----------

-- The game lets an addon buy only inside a click, and both steps are protected: asking the
-- price (StartCommoditiesPurchase) and buying (ConfirmCommoditiesPurchase). So each line takes
-- two clicks of the stop's button; nothing here runs from an event or a timer. An item that is
-- not a commodity (a pattern) takes two clicks too: the first searches its auctions
-- (SendSearchQuery), the second buys the cheapest one out (PlaceBid with its buyout).
local QUOTE_WAIT = 8
-- Purchases a click sent and the game has not answered yet. The answer may come after the wait
-- gave up, the auction house closed or the queue was built anew, and still counts: { id, n,
-- total, line, sim, at }. A commodity's answer names no item, so they are answered in order and
-- one older than PENDING_MAX never is; an item's names its auction.
ns.pendingC, ns.pending = {}, {}
ns.PENDING_MAX = 60
local function clock() return GetTime and GetTime() or 0 end
local function takeCommodity()
    while ns.pendingC[1] do
        local p = table.remove(ns.pendingC, 1)
        if clock() - p.at <= ns.PENDING_MAX then return p end
    end
end
local function auctionSent(id)
    local p = ns.pending[id]
    return p ~= nil and clock() - p.at <= ns.PENDING_MAX
end
-- Errors that say nothing about the lot: too little money, a busy auction house.
local LOT_STAYS = { "NotEnoughMoney", "IsBusy", "Unavailable", "DatabaseError" }
local function lotStays(err)
    local kinds = Enum and Enum.AuctionHouseError
    if err == nil or type(kinds) ~= "table" then return false end
    for _, k in ipairs(LOT_STAYS) do if kinds[k] == err then return true end end
    return false
end
-- `sent` is the purchase the phase "buying" waits for.
ns.buy = { queue = {}, i = 1, phase = "done", byHand = 0, bought = 0, spent = 0 }

local function AH() return C_AuctionHouse end
function ns.CanBuy()
    local a = AH()
    return a and a.StartCommoditiesPurchase and a.ConfirmCommoditiesPurchase and true or false
end
local function cancelQuote()
    local a = AH()
    if ns.buy.phase == "ready" and a and a.CancelCommoditiesPurchase then pcall(a.CancelCommoditiesPurchase) end
end

-- The queue of a stop: what is left of it to buy. Built when the stop or the plan changes.
function ns.BuyReset(node, p)
    local b = ns.buy
    cancelQuote()
    b.queue, b.byHand = ns.BuyQueue(node, p)
    if ns.BuyMode then for _, line in ipairs(b.queue) do ns.BuyMode(line) end end
    b.sig, b.plan = node and node.sig, ns.view.plan
    b.i, b.quote, b.err, b.spent, b.bought, b.token = 1, nil, nil, 0, 0, nil
    -- a purchase on its way: nothing else is bought until the game answers it or the wait is over
    b.phase = #b.queue > 0 and (b.sent and "buying" or "idle") or "done"
end
-- The queue for this stop, built when it is another stop or another plan than before.
function ns.BuyFor(node, p)
    local b = ns.buy
    if not node or b.sig ~= node.sig or b.plan ~= ns.view.plan then ns.BuyReset(node, p) end
    return b
end
function ns.BuyLine() return ns.buy.queue[ns.buy.i] end

-- The price the auction answered is above the plan by more than the guard.
function ns.BuyDear()
    local b, line = ns.buy, ns.BuyLine()
    if b.phase ~= "ready" or not b.quote or not line then return false end
    return ns.Dear(b.quote.unit, line.unit, ns.Prefs(ns.SavedPrefs()).guard)
end

local function nextLine()
    local b = ns.buy
    b.quote = nil
    repeat b.i = b.i + 1 until not (ns.BuyLine() and ns.BuyLine().done)
    b.phase = ns.BuyLine() and "idle" or "done"
end

-- "c" a commodity, "i" sold one auction at a time (gear, a pattern), nil while the client does
-- not know: WoW Forever often answers Unknown for gear, so weapons, armour and recipes count as
-- items by their class, and anything else is tried as a commodity first.
local ITEM_CLASSES = { [2] = true, [4] = true, [9] = true }
local function modeOf(line)
    if line.mode then return line.mode end
    if line.pattern then line.mode = "i"; return "i" end
    local a = AH()
    if a and a.GetItemCommodityStatus then
        local ok, status = pcall(a.GetItemCommodityStatus, line.id)
        if ok and status == 1 then line.mode = "i" elseif ok and status == 2 then line.mode = "c" end
    end
    if not line.mode and C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, line.id)
        if ok and ITEM_CLASSES[class] then line.mode = "i" end
    end
    return line.mode
end
ns.BuyMode = modeOf
local function canBuyItems()
    local a = AH()
    return a and a.MakeItemKey and a.SendSearchQuery and a.GetNumItemSearchResults and a.GetItemSearchResultInfo
        and a.PlaceBid and true or false
end

-- The cheapest auction of the line's item that has a buyout, is not the player's own and was
-- not bought or lost before. A result of an item search is the price of one, and PlaceBid buys one.
function ns.ItemQuote(line)
    local a = AH()
    if not line or not line.key or not canBuyItems() then return nil end
    local best
    local ok, num = pcall(a.GetNumItemSearchResults, line.key)
    for i = 1, ok and tonumber(num) or 0 do
        local okr, r = pcall(a.GetItemSearchResultInfo, line.key, i)
        if okr and type(r) == "table" and r.auctionID and (r.buyoutAmount or 0) > 0 and not r.containsOwnerItem
            and not (line.gone and line.gone[r.auctionID])
            -- a row of several units that keeps its id was not bought from: a bid on it is safe
            and ((tonumber(r.quantity) or 1) > 1 or not auctionSent(r.auctionID)) then
            if not best or r.buyoutAmount < best.total then
                best = { auction = r.auctionID, total = r.buyoutAmount, qty = 1, unit = r.buyoutAmount,
                         more = (tonumber(r.quantity) or 1) > 1 }
            end
        end
    end
    return best
end

-- A row of several units is one auction id, good for one purchase: the rest of it comes under a
-- new id, which only a new search tells. The results held would offer the next dearer row.
-- Kept by item id until the item's answer comes, since the queue may be built anew meanwhile.
local oldRows = {}
local function anew(line) oldRows[line.id] = true end

local function fullResults(line)
    local a = AH()
    if not (a and a.HasFullItemSearchResults) then return true end
    local ok, full = pcall(a.HasFullItemSearchResults, line.key)
    return not ok or full
end

local function wait()
    local b, token = ns.buy, {}
    b.token = token
    C_Timer.After(QUOTE_WAIT, function()
        if b.token == token and b.phase == "quote" then
            local line = ns.BuyLine()
            if line and line.mode == "i" then anew(line) end -- unanswered: the results held are old
            b.phase, b.err = "idle", "BUY_ERR_SILENT"
            if ns.Refresh then ns.Refresh() end
        end
    end)
end
local function waitBought(p)
    local b = ns.buy
    b.sent = p
    C_Timer.After(QUOTE_WAIT, function()
        if b.sent ~= p then return end
        b.sent = nil
        if p.more then anew(p.line) end
        if b.phase == "buying" then b.phase, b.quote, b.err = "idle", nil, "BUY_ERR_SILENT" end
        if ns.Refresh then ns.Refresh() end
    end)
end

-- The answer to the search of the line's item: its price is known now, or nobody sells it.
local function itemAnswer(final)
    local b, line = ns.buy, ns.BuyLine()
    if b.phase ~= "quote" or not line or line.mode ~= "i" then return end
    local q = ns.ItemQuote(line)
    if q then b.phase, b.quote, b.err = "ready", q, nil
    elseif final and fullResults(line) then
        b.phase, b.err = "idle", "BUY_ERR_SOLD"
        soldOut(line, true)
    end
end

-- An item line: the next auction from the results the client holds, else a new search. A search
-- is no purchase, so it may run from an event too.
local function askItem(line)
    local b = ns.buy
    line.mode = "i"
    if not canBuyItems() then
        line.hand = true
        b.byHand = b.byHand + 1
        nextLine()
        b.err = "BUY_ERR_HAND"
        return
    end
    if not line.key then
        local ok, key = pcall(AH().MakeItemKey, line.id)
        line.key = ok and key or nil
    end
    local q = line.searched and not oldRows[line.id] and ns.ItemQuote(line)
    if q then b.phase, b.quote, b.err = "ready", q, nil; return end
    b.phase, b.quote, b.err = "quote", nil, nil
    line.searched = true
    if not line.key or not send(AH().SendSearchQuery, line.key, { { sortOrder = 0, reverseSort = false } }, true) then
        anew(line)
        b.phase, b.err = "idle", "BUY_ERR_START"
        return
    end
    -- the client may have the auctions already; after a purchase they are the old ones
    if not oldRows[line.id] then itemAnswer() end
    if b.phase == "quote" then wait() end
end

local function ask()
    local b, line = ns.buy, ns.BuyLine()
    if not line then b.phase = "done"; return end
    local mode = modeOf(line)
    if mode == "i" then return askItem(line) end
    line.guess = mode == nil
    b.phase, b.quote, b.err = "quote", nil, nil
    if not pcall(AH().StartCommoditiesPurchase, line.id, line.n) then
        if line.guess then return askItem(line) end
        b.phase, b.err = "idle", "BUY_ERR_START"
        return
    end
    wait()
end

-- The stop's button at the auction house: one step a click.
function ns.BuyClick()
    local b = ns.buy
    if not ns.atAH or not ns.CanBuy() then return end
    if b.phase == "idle" then ask()
    elseif b.phase == "ready" then
        local line, q = ns.BuyLine(), b.quote
        b.phase = "buying"
        local item, ok = line.mode == "i", nil
        if item then ok = pcall(AH().PlaceBid, q.auction, q.total)
        else ok = pcall(AH().ConfirmCommoditiesPurchase, line.id, line.n) end
        if ok then
            -- what it is bought for is known now, not when the answer comes
            local p = { id = line.id, n = item and 1 or line.n, total = q.total, line = line, at = clock(),
                        more = q.more,
                        sim = ns.SimShopOn() and ns.sim or nil }
            if q.more then anew(line) end
            if item then ns.pending[q.auction] = p else ns.pendingC[#ns.pendingC + 1] = p end
            waitBought(p)
        else b.phase, b.err = "idle", "BUY_ERR_BUY" end
    end
    if ns.Refresh then ns.Refresh() end
end

-- Leaves the current line (too dear, sold out) and goes on with the next.
function ns.BuySkip()
    local b = ns.buy
    if not ns.BuyLine() then return end
    cancelQuote()
    ns.BuyLine().skipped = true
    b.err = nil
    nextLine()
    if ns.Refresh then ns.Refresh() end
end

-- The game confirmed a purchase: noted for where it was bought, and taken off the queue shown,
-- which may be a new one by now. `auction` is the lot of an item bought one auction at a time.
local function gotUnits(p, auction)
    local b = ns.buy
    if p.sim then
        if p.sim == ns.sim then ns.SimNoteBought(p.id, p.n)
        else p.sim.bought = p.sim.bought or {}; p.sim.bought[p.id] = (p.sim.bought[p.id] or 0) + p.n end
    else ns.NoteOnWay(p.id, p.n, true) end
    b.spent = b.spent + (p.total or 0)
    -- bought since the lots were read: no longer on sale (ns.OnSale)
    local lots = ns.db.lots[p.id]
    if lots then lots.took = (tonumber(lots.took) or 0) + p.n end
    if b.sent == p then b.sent = nil end
    local line
    for _, l in ipairs(b.queue) do
        if l == p.line then line = l; break end
        if not line and l.id == p.id and not l.done then line = l end
    end
    local cur = ns.BuyLine()
    if line and not line.done then
        if auction then line.gone = line.gone or {}; line.gone[auction] = true end
        if p.more then anew(line) end
        line.n = line.n - p.n
        if line.n <= 0 then b.bought, line.done = b.bought + 1, true end
    end
    if line and line == cur then
        if line.done then
            cancelQuote()
            b.err = nil
            nextLine()
        elseif b.phase == "buying" and auction and not b.sent then
            -- the next unit: the next auction of the same results, else the item searched again
            -- at once (the auction just bought is gone from a grouped row), so each click buys one
            local q = not p.more and ns.ItemQuote(line)
            if q then b.phase, b.quote = "ready", q
            elseif ns.atAH then anew(line); askItem(line)
            else anew(line); b.phase, b.quote = "idle", nil end
        elseif not auction then
            cancelQuote() -- it was asked for more units than are left now
            b.phase, b.quote = "idle", nil
        end
    elseif b.phase == "buying" and not b.sent then b.phase, b.quote = "idle", nil end
    ns.AutoPin()
end

function ns.OnBuy(event, a1, a2)
    local b = ns.buy
    if event == "COMMODITY_PRICE_UPDATED" then
        local line = ns.BuyLine()
        if b.phase == "quote" and line and line.mode ~= "i" then b.phase, b.quote = "ready", { unit = a1 or 0, total = a2 or 0 } end
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        local line = ns.BuyLine()
        if b.phase == "quote" and line and line.mode ~= "i" then
            -- not known as a commodity: it is sold one auction at a time, search it as such
            if line.guess then line.guess = nil; askItem(line)
            else
                b.phase, b.err = "idle", "BUY_ERR_SOLD"
                soldOut(line)
            end
        end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        local p = takeCommodity()
        if p then gotUnits(p) end
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        local p = takeCommodity()
        if p and b.sent == p then b.sent = nil end
        if b.phase == "buying" and not b.sent then b.phase, b.quote, b.err = "idle", nil, "BUY_ERR_BUY" end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        local line = ns.BuyLine()
        -- another item's answer (the lots, another addon) says nothing about this line
        if not (type(a1) == "table" and line and a1.itemID and a1.itemID ~= line.id) then
            if line then oldRows[line.id] = nil end
            itemAnswer(true)
        end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local p = a1 and ns.pending[a1]
        if p then
            ns.pending[a1] = nil
            gotUnits(p, a1)
        end
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        -- the auction is gone or the game refused the bid; a commodity has its own event for that
        for id, p in pairs(ns.pending) do
            if p == b.sent then
                ns.pending[id], b.sent = nil, nil
                if not lotStays(a1) then p.line.gone = p.line.gone or {}; p.line.gone[id] = true end
                if p.more then anew(p.line) end
                if b.phase == "buying" then b.phase, b.quote, b.err = "idle", nil, "BUY_ERR_BUY" end
                break
            end
        end
    end
    if ns.Refresh then ns.Refresh() end
end

-- ---------- buying at a vendor ----------

local function goods()
    local out = {}
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local price, stack, extended, avail = merchantInfo(i)
        if id and price and price > 0 and not extended then
            out[#out + 1] = { index = i, id = id, price = price, stack = stack or 1, avail = avail }
        end
    end
    return out
end

-- What a click would buy from the open vendor for this stop (ns.VendorPlan).
function ns.VendorNow(node, p)
    return ns.VendorPlan(node, p, goods(), GetMoney and GetMoney() or 0)
end

-- What the last click bought and the bags do not show yet: item id -> the count to wait for. A
-- second click before that would buy it all again, so it does nothing (at most VENDOR_WAIT seconds:
-- the game may refuse a purchase).
local VENDOR_WAIT = 3
local vendorSent
local function vendorWaits()
    if not vendorSent then return false end
    if clock() - vendorSent.at < VENDOR_WAIT then
        for id, n in pairs(vendorSent.want) do if count(id) < n then return true end end
    end
    vendorSent = nil
    return false
end

-- Buys it: everything of the stop this vendor sells, in whole stacks. Runs from the click.
function ns.BuyVendor(node, p)
    if not ns.atVendor or not BuyMerchantItem or vendorWaits() then return nil end
    local plan = ns.VendorNow(node, p)
    local shop = ns.SimShopOn()
    local want = {}
    for _, e in ipairs(plan.buys) do want[e.id] = (want[e.id] or count(e.id)) + e.units end
    vendorSent = next(want) and { want = want, at = clock() } or nil
    for _, e in ipairs(plan.buys) do
        if shop then ns.SimNoteBought(e.id, e.units) end
        if e.stack > 1 then
            -- sold in fixed stacks: one stack a call
            for _ = 1, e.stacks do BuyMerchantItem(e.index) end
        else
            local n = e.stacks
            local max = math.max(1, GetMerchantItemMaxStack and GetMerchantItemMaxStack(e.index) or 20)
            while n > 0 do
                local k = math.min(n, max)
                BuyMerchantItem(e.index, k)
                n = n - k
            end
        end
    end
    if #plan.buys > 0 then ns.AutoPin() end
    return plan
end

-- ---------- Auctionator shopping list ----------

-- Puts what the run buys at the auction into an Auctionator shopping list with the amounts.
-- Returns the number of lines, or nil without Auctionator.
function ns.ExportShopping(route, listName)
    local api = auctionator()
    if not api or not api.CreateShoppingList then return nil end
    local terms = {}
    for _, e in ipairs(ns.Shopping(route)) do
        local term = { searchString = e.name, isExact = true, quantity = e.n }
        local ok, text = false, nil
        if api.ConvertToSearchString then ok, text = pcall(api.ConvertToSearchString, CALLER, term) end
        terms[#terms + 1] = ok and text or ('"' .. e.name .. '"')
    end
    if #terms == 0 then return 0 end
    local ok = pcall(api.CreateShoppingList, CALLER, listName, terms)
    return ok and #terms or nil
end

-- ---------- crafting from a stop ----------

-- The classic profession window lists recipes by index: the index of a recipe by its name.
local function classicIndex(name)
    if not GetNumTradeSkills then return nil end
    for i = 1, GetNumTradeSkills() do
        if GetTradeSkillInfo(i) == name then return i end
    end
end

-- Shows the recipe in the open profession window. Returns false when the window is closed.
-- The profession a recipe of the plan is crafted in: the current one, or the other profession
-- of the character that makes one of its reagents.
function ns.ProfOf(rid)
    local cur = ns.char.current
    local p = ns.char.profs[cur or ""]
    if p and p.recipes[rid] then return cur end
    for name, q in pairs(ns.char.profs) do
        if name ~= cur and q.recipes and q.recipes[rid] and q.recipes[rid].learned then return name end
    end
    return cur
end
local function recOf(rid)
    local p = ns.char.profs[ns.ProfOf(rid) or ""]
    return p and p.recipes[rid]
end

function ns.OpenRecipe(rid)
    local rec = recOf(rid)
    local name = rec and rec.name
    if C_TradeSkillUI and C_TradeSkillUI.OpenRecipe and type(rid) == "number" and rid ~= (rec and rec.out) then
        C_TradeSkillUI.OpenRecipe(rid)
        return true
    end
    local i = name and classicIndex(name)
    if not i then return false end
    if TradeSkillFrame_SetSelection then TradeSkillFrame_SetSelection(i) elseif SelectTradeSkill then SelectTradeSkill(i) end
    if TradeSkillFrame_Update then TradeSkillFrame_Update() end
    return true
end

-- Crafts n of a recipe; runs from the Make click (the game wants a hardware event).
function ns.Craft(rid, n)
    local rec = recOf(rid)
    if not rec then return false end
    if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe and type(rid) == "number" and rid ~= rec.out then
        C_TradeSkillUI.CraftRecipe(rid, n)
        ns.BatchStart(rid, n)
        return true
    end
    local i = classicIndex(rec.name)
    if not i or not DoTradeSkill then return false end
    DoTradeSkill(i, n)
    ns.BatchStart(rid, n)
    return true
end

-- ---------- the profession window ----------
-- Craft and CraftRecipe work only while the profession window is open, so a craft stop's first
-- click opens it (C_TradeSkillUI.OpenTradeSkill with the profession's skill line from the
-- spellbook) and shows the recipe once it is open; the next click crafts.

ns.profOpen = false
ns.pendingRecipe = nil

local function skillLineOf(name)
    if not name or not GetProfessions or not GetProfessionInfo then return nil end
    local list = { GetProfessions() } -- may hold gaps (no second profession, no fishing)
    for k = 1, 6 do
        local i = list[k]
        if i then
            local n, _, _, _, _, _, line = GetProfessionInfo(i)
            if n == name then return line end
        end
    end
end
ns.SkillLineOf = skillLineOf

-- The window of a profession (the current one by default) shows now.
-- The game's profession window is on the screen. The events alone can mislead: going from one
-- profession's window to another's may send its CLOSE after the new SHOW.
local function windowShown()
    for _, f in ipairs({ _G.ProfessionsFrame, _G.TradeSkillFrame }) do
        if f and f.IsShown and f:IsShown() then return true end
    end
    return false
end

function ns.ProfessionShown(prof)
    if not ns.profOpen and not windowShown() then return false end
    local name = windowLine()
    return name == nil or name == (prof or ns.char.current)
end

-- For the item tooltip while the game's profession window shows: the recipe of that
-- profession that makes item `id` (a learned one first), its { orange, yellow, grey }, whether
-- that is a guess, and the skill now. Never in the simulation.
function ns.RecipeOfItem(id)
    if ns.sim or not id or not ns.char or not windowShown() then return nil end
    local name, skill = windowLine()
    name = name or ns.char.current
    local prof = name and ns.char.profs and ns.char.profs[name]
    if not prof or not prof.recipes then return nil end
    local rid, rec
    -- several recipes may make it (the transmutes): the one the window shows is meant
    local chosen = ns.WindowRecipe and ns.WindowRecipe()
    if chosen and prof.recipes[chosen] and prof.recipes[chosen].out == id then rid, rec = chosen, prof.recipes[chosen] end
    for r, x in pairs(rec and {} or prof.recipes) do
        if x.out == id and (not rec or (x.learned and not rec.learned) or (x.learned == rec.learned and r < rid)) then
            rid, rec = r, x
        end
    end
    if not rec then return nil end
    local sk, guess = ns.RecipeSkill(rid, rec)
    if not (sk and sk[2] and sk[3]) then return nil end
    return rid, sk, guess, (skill and skill > 0) and skill or prof.skill or 0
end

-- The client can open the profession window from a click (else the stop keeps Make).
function ns.CanOpenProfession(prof)
    return C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill and skillLineOf(prof or ns.char.current) and true or false
end

-- Opens the window of the profession `rid` is crafted in; `rid` is shown in it once it is open.
-- Another profession opened this way (Mining for its bars) does not become the current one.
function ns.OpenProfession(rid)
    local prof = rid and ns.ProfOf(rid) or ns.char.current
    local line = skillLineOf(prof)
    local T = C_TradeSkillUI
    if not line or not T or not T.OpenTradeSkill then return false end
    local ok, opened = pcall(T.OpenTradeSkill, line)
    if not ok or opened == false then return false end
    ns.pendingRecipe = rid
    ns.helperOpen = prof ~= ns.char.current and prof or nil
    return true
end

-- ---------- the run log ----------

function ns.StartRun()
    if ns.sim then return nil end
    local e = ns.LogStart(ns.view, GetMoney and GetMoney() or 0, time())
    if not e then return nil end
    ns.char.run = e
    return e
end

function ns.FinishRun()
    local e = ns.char.run
    if not e then return nil end
    local prof = ns.char.profs[e.prof]
    ns.LogFinish(e, prof and prof.skill or e.from, GetMoney and GetMoney() or 0, time())
    ns.char.run = nil
    table.insert(ns.char.log, 1, e)
    while #ns.char.log > 10 do table.remove(ns.char.log) end
    return e
end

-- ---------- events ----------

-- The player opened or left a place: the window shows the stop for it (UI.lua replaces this).
function ns.Arrive(place) if ns.Refresh then ns.Refresh() end end

-- Forever lacks some classic events (TRADE_SKILL_UPDATE, AUCTION_ITEM_LIST_UPDATE): an unknown
-- name must not stop the rest of the list.
function ns.Listen(frame, events)
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    for _, e in ipairs(events) do
        if not valid or valid(e) then pcall(frame.RegisterEvent, frame, e) end
    end
end

-- The reputation list was read again: a standing the plan did not know makes it outdated, and the
-- banner that asks for the reputation window goes away.
function ns.RepChanged()
    local waited = #ns.RepUnknown() > 0
    local moved = false
    for id, had in pairs(ns.repSeen) do
        if (standingById(id) or 0) ~= had then ns.repSeen[id], moved = nil, true end
    end
    if not ns.ReadRep() and not moved then return end
    if ns.view and ns.view.plan then ns.view.stale = true end
    if (waited or ns.view) and ns.Refresh then ns.Refresh() end
end

-- Opening the reputation window is what makes the game give the whole list: read it then.
function ns.HookRepWindow()
    local rf = ReputationFrame
    if rawget(ns, "repHooked") or type(rf) ~= "table" or not rf.HookScript then return end
    ns.repHooked = true
    rf:HookScript("OnShow", function()
        ns.RepChanged()
        if C_Timer and C_Timer.After then C_Timer.After(0.2, ns.RepChanged) end
    end)
end

local pending = false
-- A place closed (or the player walked away from it).
ns.PLACE_CLOSED = {
    merchant = function() ns.atVendor = false; ns.Arrive(nil) end,
    bank = function() ns.atBank = false; ns.Arrive(nil) end,
    mail = function() ns.atMail = false; ns.mailBags, ns.takeFor, ns.mailPartial = nil, nil, nil; ns.Arrive(nil) end,
    auction = function()
        cancelQuote()
        -- a purchase the game has not answered yet stays: its answer may come after the close
        if ns.buy.phase ~= "done" and not (ns.buy.phase == "buying" and ns.buy.sent) then
            ns.buy.phase, ns.buy.quote = "idle", nil
        end
        ns.atAH, scan.queue, scan.busy, scan.sold = false, {}, nil, {}
        ns.Arrive(nil)
    end,
}

-- In a fight the game may hide the player's own casts: a secret value is no recipe of ours.
local function plain(v)
    if ns.Game.Secret(v) then return nil end
    return v
end

-- A broken or old file may hold anything inside the saved tables: what is not of the kind the code
-- reads is dropped here, once, so the module starts and only the broken entry is lost.
local function num(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end
local function tableIn(t, key)
    if type(t[key]) ~= "table" then t[key] = {} end
    return t[key]
end
local function keepList(list, ok)
    local out = {}
    for i = 1, #list do if ok(list[i]) then out[#out + 1] = list[i] end end
    for k in pairs(list) do list[k] = nil end
    for i, e in ipairs(out) do list[i] = e end
end
local function keepMap(map, ok) for k, v in pairs(map) do if not ok(k, v) then map[k] = nil end end end
local function numbers(map) keepMap(map, function(_, v) return num(v) end) end
local function numsOr(e, ...) for _, k in ipairs({ ... }) do if not num(e[k]) then e[k] = nil end end end

local function isText(v) return type(v) == "string" end
local function mendRecipe(_, r)
    if type(r) ~= "table" then return false end
    numsOr(r, "grey", "count", "out", "cdReady", "cd")
    if type(r.name) ~= "string" then r.name = nil end
    if r.r ~= nil then numbers(tableIn(r, "r")) end
    if r.obs ~= nil then keepMap(tableIn(r, "obs"), function(k, v) return num(k) and num(v) end) end
    if r.tools ~= nil then keepList(tableIn(r, "tools"), num) end
    if r.focus ~= nil then keepList(tableIn(r, "focus"), isText) end
    return r.name ~= nil
end
local function mendPin(p)
    if type(p) ~= "table" or type(p.key) ~= "string" or not num(p.from) or not num(p.to) or type(p.segs) ~= "table" then return false end
    for _, sg in ipairs(p.segs) do
        if type(sg) ~= "table" or not num(sg.from) or not num(sg.to) or sg.rid == nil then return false end
    end
    if p.sim ~= nil and (type(p.sim) ~= "table" or not num(p.sim.line) or not num(p.sim.from) or not num(p.sim.to)) then return false end
    numsOr(p, "at", "done", "skill", "w")
    for _, k in ipairs({ "how", "rids", "buys", "prefs" }) do tableIn(p, k) end
    keepMap(p.buys, function(_, e) return type(e) == "table" end)
    if p.bought ~= nil then numbers(tableIn(p, "bought")) end
    return true
end
local function mendRun(e)
    if type(e) ~= "table" or not (num(e.from) and num(e.to) and num(e.net)) then return false end
    numsOr(e, "real", "skill")
    if type(e.prof) ~= "string" then e.prof = nil end
    return true
end
function ns.MendData(db, char)
    for _, k in ipairs({ "prefs", "vendor", "trainer", "trainerReq", "tools", "focus", "gather", "skip", "lots", "pins" }) do tableIn(db, k) end
    numbers(db.vendor)
    numbers(db.trainer)
    numbers(db.trainerReq)
    keepMap(db.tools, function(_, v)
        if type(v) == "table" then keepList(v, num) end
        return v == false or type(v) == "table"
    end)
    keepMap(db.focus, function(_, v)
        if type(v) == "table" then keepList(v, isText) end
        return v == false or type(v) == "table"
    end)
    keepMap(db.lots, function(_, e)
        if type(e) ~= "table" or not num(e.t) or type(e.l) ~= "table" then return false end
        keepList(e.l, function(l) return type(l) == "table" and num(l[1]) and num(l[2]) end)
        return true
    end)
    keepList(db.pins, mendPin)
    for _, k in ipairs({ "profs", "log", "vendor" }) do tableIn(char, k) end
    numbers(char.vendor)
    keepMap(char.profs, function(name, p)
        if type(name) ~= "string" or type(p) ~= "table" then return false end
        numsOr(p, "skill", "cap", "line")
        keepMap(tableIn(p, "recipes"), mendRecipe)
        return true
    end)
    if char.picks ~= nil then
        local function stretch(p) return type(p) == "table" and num(p.from) and num(p.to) and p.to > p.from and p.to - p.from <= 1000 and p.rid ~= nil end
        keepMap(tableIn(char, "picks"), function(_, list)
            if type(list) ~= "table" then return false end
            keepList(list, function(p)
                if not stretch(p) then return false end
                keepList(tableIn(p, "was"), stretch)
                return true
            end)
            return #list > 0
        end)
    end
    if type(char.current) ~= "string" then char.current = nil end
    keepList(char.log, mendRun)
    if not mendRun(char.run) or not num(char.run.money) or not num(char.run.t) then char.run = nil end
    for _, k in ipairs({ "rep", "mail" }) do if char[k] ~= nil then numbers(tableIn(char, k)) end end
    numsOr(char, "waySeq", "mailSeq")
    if char.onWay ~= nil then
        keepMap(tableIn(char, "onWay"), function(_, list)
            if type(list) ~= "table" then return false end
            keepList(list, function(e)
                if type(e) ~= "table" or not num(e.n) then return false end
                numsOr(e, "seq", "at")
                return true
            end)
            return #list > 0
        end)
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
ns.events = f -- the skin guards its start (S.GuardStart)
local function onEvent(self, event, a1, a2, a3)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        if type(GulliCraftProfitDB) ~= "table" then GulliCraftProfitDB = {} end
        ns.db = GulliCraftProfitDB
        -- the craft bar became smaller and starts in the middle: a place saved for the big one goes
        if ns.db.barV ~= 2 then ns.db.barV = 2; ns.db.barPoint = nil end
        if type(GulliCraftProfitCharDB) ~= "table" then GulliCraftProfitCharDB = {} end
        ns.char = GulliCraftProfitCharDB
        ns.MendData(ns.db, ns.char)
        ns.TidyGather()
        for name, p in pairs(ns.char.profs) do if empty(p) then ns.char.profs[name] = nil end end
        if ns.Skin and ns.Skin.AuctionWatch then ns.Skin.AuctionWatch() end -- our searches wait for the game's own
        ns.Listen(self, { "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE",
                          "MERCHANT_SHOW", "TRAINER_SHOW", "MAIL_INBOX_UPDATE",
                          "AUCTION_HOUSE_SHOW", "COMMODITY_SEARCH_RESULTS_UPDATED",
                          "AUCTION_ITEM_LIST_UPDATE", "BANKFRAME_OPENED",
                          "MAIL_SHOW", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
                          "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "GET_ITEM_INFO_RECEIVED",
                          "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
                          "AUCTION_HOUSE_SHOW_ERROR",
                          "UPDATE_FACTION", "PLAYER_ENTERING_WORLD", "UPDATE_TRADESKILL_CAST_STOPPED" })
        if self.RegisterUnitEvent then
            pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
            for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
                pcall(self.RegisterUnitEvent, self, e, "player")
            end
        end
        -- every way a place closes, walking away too: the stop and the window beside it follow
        if ns.Skin and ns.Skin.ClosesWith then
            for place, fn in pairs(ns.PLACE_CLOSED) do ns.Skin.ClosesWith(place, fn) end
        end
        -- bag changes come through the skin, after its one reading of the bags
        if ns.Skin and ns.Skin.OnBags then
            ns.Skin.OnBags("CraftProfit", function() onEvent(self, "BAG_UPDATE_DELAYED") end)
        end
        local api = auctionator()
        if api and api.RegisterForDBUpdate then
            pcall(api.RegisterForDBUpdate, CALLER, function() ns.Rebuild(false, "event") end)
        end
        return
    end
    if next(ns.nameWaiting) then ns.CheckNames() end
    if event == "GET_ITEM_INFO_RECEIVED" then return end
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        ns.OnBarEvent(event)
        ns.BatchHalted()
        if ns.Refresh then ns.Refresh() end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then ns.OnBarEvent(event, a2, a3) end
        if a1 == "player" and ns.OnCast(plain(a3)) and ns.Refresh then ns.Refresh() end
        return
    end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        if a1 == "player" then ns.OnBarEvent(event, a2, a3) end
        if a1 == "player" and ns.OnBatchCast(event, plain(a3), plain(a2)) and ns.Refresh then ns.Refresh() end
        return
    end
    if event == "UPDATE_FACTION" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" then ns.HookRepWindow() end
        ns.RepChanged()
        return
    end
    if event == "MERCHANT_SHOW" then learnVendor(); ns.atVendor = true; ns.Arrive("vendor"); return end
    if event == "BANKFRAME_OPENED" then ns.atBank = true; ns.Arrive("bank"); return end
    if event == "MAIL_SHOW" then ns.atMail = true; if ns.MailArrive then ns.MailArrive() end; ns.Arrive("mail"); return end
    if event == "TRAINER_SHOW" then learnTrainer(); return end
    if event == "TRADE_SKILL_CLOSE" then
        ns.profOpen, ns.pendingRecipe, ns.helperOpen = false, nil, nil
        -- the next window may be another player's: its rows never start with our figures
        if ns.WindowForget then ns.WindowForget() end
        -- the window closed between two crafts: the next one may still start (the game goes on
        -- with its batch, or closed the window at the last craft), so the batch waits a moment
        -- for it before it ends; a cast that runs goes on and tells
        local b = ns.batch
        if b and not b.cast then
            if b.started then b.closedAt = GetTime and GetTime() or 0 else ns.batch = nil end
        end
        if ns.Refresh then ns.Refresh() end
        return
    end
    if event == "TRADE_SKILL_SHOW" then ns.profOpen = true end
    if event == "MAIL_INBOX_UPDATE" then snapshotMail(); return end
    if event == "AUCTION_HOUSE_SHOW" then ns.atAH = true; ns.Arrive("ah"); return end
    if event:sub(1, 10) == "COMMODITY_" and event ~= "COMMODITY_SEARCH_RESULTS_UPDATED" then ns.OnBuy(event, a1, a2); return end
    if event == "ITEM_SEARCH_RESULTS_UPDATED" then ns.OnItemLots(a1) end
    if event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED"
        or event == "AUCTION_HOUSE_SHOW_ERROR" then ns.OnBuy(event, a1, a2); return end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "AUCTION_ITEM_LIST_UPDATE" then
        ns.OnLots(event == "COMMODITY_SEARCH_RESULTS_UPDATED" and a1 or nil)
        return
    end
    -- the run's progress follows the bags at once; the plan itself only goes stale
    if event == "BAG_UPDATE_DELAYED" and ns.atMail and ns.MailBags then ns.MailBags() end
    if event == "BAG_UPDATE_DELAYED" and ns.Refresh then ns.Refresh() end
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        if event ~= "BAG_UPDATE_DELAYED" then
            local name = ns.ScanProfession()
            if name and event == "TRADE_SKILL_SHOW" and name ~= ns.helperOpen then ns.char.current = name end
            -- the window a craft stop opened: show its recipe there
            if ns.pendingRecipe and ns.profOpen then
                local rid = ns.pendingRecipe
                ns.pendingRecipe = nil
                ns.OpenRecipe(rid)
            end
        end
        ns.Rebuild(false, "event")
    end)
end
f:SetScript("OnEvent", onEvent)

-- For other addons (Chores' cooldowns, Tooltip's reagent line): what this character's professions
-- are and which recipes it learned, as copies, read only. A new field is optional for readers;
-- a breaking change raises `api`.
GulliCraftProfit = {
    api = 1,
    -- The routes whose things wait in the mailbox, stage by stage (Mail.lua): see ns.MailPlan.
    MailPlan = function() return ns.MailPlan and ns.MailPlan() or nil end,
    -- Gulli Mail says which stages its take is for: (profession, { stage numbers }).
    MailTaking = function(prof, stages) if ns.MailTaking then ns.MailTaking(prof, stages) end end,
    -- { { name, icon, skill, cap } } of the professions saved for this character
    Professions = function()
        local out = {}
        local profs = ns.char and type(ns.char.profs) == "table" and ns.char.profs or {}
        for name, p in pairs(profs) do
            if type(p) == "table" and p.skill then
                out[#out + 1] = { name = name, icon = p.icon, skill = p.skill, cap = p.cap or 0 }
            end
        end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
    end,
    -- recipe id -> { name, prof, icon, reagents = { item id -> count }, cd, ready } of the learned ones
    Learned = function()
        local out = {}
        local profs = ns.char and type(ns.char.profs) == "table" and ns.char.profs or {}
        for prof, p in pairs(profs) do
            for rid, r in pairs(type(p) == "table" and type(p.recipes) == "table" and p.recipes or {}) do
                if type(rid) == "number" and type(r) == "table" and r.learned then
                    local reagents = {}
                    for id, n in pairs(type(r.r) == "table" and r.r or {}) do reagents[id] = n end
                    out[rid] = { name = r.name, prof = prof, icon = p.icon, reagents = reagents,
                                 cd = tonumber(r.cd), ready = tonumber(r.cdReady) }
                end
            end
        end
        return out
    end,
    -- item id -> units the run shown still has to get (Gathering picks the loop that brings them): what
    -- the bags, the bank and the mail hold, and what its crafts used up already, is off. nil without a
    -- run, for a simulation and while paused.
    Needs = function()
        local v = ns.view
        if ns.paused or not v or not v.route or not v.state or v.state.sim or #v.route == 0 then return nil end
        local out, have = ns.RunNeeds(v.state, v.route), ns.HaveFor(v.state)
        for rid, n in pairs(v.made or {}) do
            local r = v.state.recipes[rid]
            for id, k in pairs(r and r.r or {}) do if out[id] then out[id] = out[id] - k * n end end
        end
        for id, n in pairs(out) do
            n = math.ceil(n - have(id))
            out[id] = n > 0 and n or nil
        end
        return out
    end,
}
