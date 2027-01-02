-- The class block: cooldowns, your own effects, procs and the resource, each a frame of its own.
-- What a class and its talent tab show comes from the class rules (Kit.lua, Rules/); this file only
-- draws it.
--   cooldowns  an icon each, the time left drawn by the game; bright while it is worth pressing
--   debuffs    your main effects, on the target and on you: a dim picture until one is up, then the
--              game's own icon and time
--   procs      nothing until an effect is on you or a spell can be used that mostly cannot
--   power      a bar the game fills (the number is hidden in a fight), and combo points

local _, ns = ...
local S = ns.Skin
local R = ns.Rules

local B = { MAX = 6, DOTS = 4, EFFECTS = 6, PROCS = 3, LIT = 3, ICON = 36, GAP = 6, LOW = 0.2 }
ns.Block = B
R.MAX.cooldowns, R.MAX.dots = B.MAX, B.DOTS -- a row here has room for more than the rules' three and two

local TYPE = R.Game.POWER
local POINTS = TYPE.combo
local COLOR = { mana = { 0.24, 0.45, 0.80, 1 }, rage = { 0.72, 0.20, 0.16, 1 }, energy = { 0.85, 0.72, 0.25, 1 } }

local function row(n) return n * B.ICON + (n - 1) * B.GAP end

local function icons(f, n)
    f.cells = {}
    for i = 1, n do
        local b = CreateFrame("Frame", nil, f)
        S.HudIcon(b, B.ICON)
        f.cells[i] = b
    end
end
-- A row stands in the middle of its frame, however many icons it has.
local function lay(f, n, show)
    local at = rawget(f, "at") or f
    local w = row(math.max(1, n))
    for i, b in ipairs(f.cells) do
        if show then b:SetShown(i <= n) end
        b:ClearAllPoints()
        b:SetPoint("LEFT", at, "CENTER", -w / 2 + (i - 1) * (B.ICON + B.GAP), 0)
    end
end

-- The next step -------------------------------------------------------------------------------------
-- The ability the class rules would press now (owner's word of 2027-01-02, on the PC only). Dim while
-- it is only waited for. It is a picture: nothing here is ever pressed for the player.

B.NEXT = 52
ns.Frame{ key = "next", at = { "CENTER", "CENTER", -160, -140 }, size = { B.NEXT, B.NEXT }, step = 0.1,
    there = function()
        local tree = ns.TreeNow()
        return tree ~= nil and tree.Next ~= nil
    end,
    view = function(sample)
        if not (sample or ns.BlockShows()) then return nil end
        local now = ns.ShowNow()
        local key = now and now.next
        -- a rule may name a spell the character has not learned yet: then there is nothing to say
        if key and ns.KeyIcon(key) and R.Game.Known(key) ~= false then return { key = key, hold = now.hold and not sample } end
        return sample and {} or nil
    end,
    build = function(f)
        f.cell = CreateFrame("Frame", nil, f)
        S.HudIcon(f.cell, B.NEXT)
        f.cell:SetPoint("CENTER")
        f.cell.cd = CreateFrame("Cooldown", nil, f.cell, "CooldownFrameTemplate")
        f.cell.cd:SetPoint("TOPLEFT", 1, -1)
        f.cell.cd:SetPoint("BOTTOMRIGHT", -1, 1)
        f.cell.cd:SetDrawEdge(false)
    end,
    paint = function(f, v)
        local b = f.cell
        b:SetIcon(v.key and ns.KeyIcon(v.key) or ns.OPT_ICON.next)
        b:SetDone(v.hold)
        b:SetState(not v.hold and "ok" or nil)
        if v.key and not v.hold and f.said ~= v.key then ns.PlayEvent("soundNext", 1) end
        f.said = not v.hold and v.key or nil
        -- the sweep of the ability before must not stay on this one
        if not (v.key and R.Game.Sweep(b.cd, v.key)) then b.cd:Clear() end
    end }

-- Cooldowns ----------------------------------------------------------------------------------------

ns.Frame{ key = "cooldowns", at = { "CENTER", "CENTER", 0, -140 }, size = { row(B.MAX), B.ICON }, step = 0.1,
    there = function() return #ns.RowsOf("cooldowns", B.MAX) > 0 end,
    view = function(sample)
        if not (sample or ns.BlockShows()) then return nil end
        local now, list = ns.ShowNow(), {}
        for _, x in ipairs(now and now.cooldowns or {}) do if #list < B.MAX then list[#list + 1] = x end end
        if #list == 0 and (sample or not now) then
            for i, x in ipairs(ns.RowsOf("cooldowns", B.MAX)) do list[i] = { key = (R.Item(x)), lit = true } end
        end
        if #list == 0 then return nil end
        return { list = list }
    end,
    build = function(f)
        icons(f, B.MAX)
        for _, b in ipairs(f.cells) do
            b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
            b.cd:SetPoint("TOPLEFT", 1, -1)
            b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
            b.cd:SetDrawEdge(false)
        end
    end,
    paint = function(f, v)
        if f.many ~= #v.list then f.many = #v.list; lay(f, f.many, true) end
        for i, x in ipairs(v.list) do
            local b = f.cells[i]
            b:SetIcon(ns.KeyIcon(x.key))
            b:SetDone(not x.lit)
            R.Game.Sweep(b.cd, x.key)
        end
    end }

-- Rows of cells the game draws in: one row for every tree of the talent tab, at the same place, and
-- only the one of the moment is seen (by its alpha: a fight allows no more).
local TREES = 2
local function rows(f, n, make)
    f.rows = {}
    for t = 1, TREES do
        local r = CreateFrame("Frame", nil, f)
        r:SetAllPoints(f)
        r.cells = {}
        for i = 1, n do r.cells[i] = make(r) end
        f.rows[t] = r
    end
end
local function turn(f)
    local now, trees = ns.TreeNow(), ns.TabTrees()
    local at = 1
    for t, tree in ipairs(trees) do if tree == now then at = t end end
    for t, r in ipairs(f.rows) do r:SetAlpha(t == at and 1 or 0) end
    return f.rows[at]
end

-- Your effects ---------------------------------------------------------------------------------------

-- The ids of an effect, with its stand-in (Bane of Doom in the place of Bane of Agony).
local function idsOf(key, alt)
    local out = {}
    for _, k in ipairs({ key, alt }) do for _, id in ipairs(R.RANKS[k] or {}) do out[#out + 1] = id end end
    return out
end

-- The cells of a tree: { key, ids, target, everyone }, the effects on the target first.
function B.Effects(tree)
    local out = {}
    for _, x in ipairs(ns.RowsOf("dots", B.DOTS, tree)) do
        local key, o = R.Item(x)
        out[#out + 1] = { key = key, ids = idsOf(key, o.alt), target = true, everyone = o.everyone }
    end
    for _, x in ipairs(ns.RowsOf("buffs", B.EFFECTS - #out, tree)) do
        local key, o = R.Item(x)
        out[#out + 1] = { key = key, ids = idsOf(key, o.alt) }
    end
    return out
end
local function any(fn)
    for _, tree in ipairs(ns.TabTrees()) do if fn(tree) then return true end end
    return false
end

ns.Frame{ key = "debuffs", at = { "CENTER", "CENTER", 0, -96 }, size = { row(B.EFFECTS), B.ICON }, quiet = true, step = 0.1,
    there = function() return any(function(tree) return #B.Effects(tree) > 0 end) end,
    view = function(sample)
        if not (sample or ns.BlockShows()) then return nil end
        local now, state = ns.ShowNow(), {}
        for _, l in ipairs(now and { now.dots, now.buffs } or {}) do
            for _, x in ipairs(l) do state[x.key] = x end
        end
        return { list = B.Effects(), state = state }
    end,
    relay = function(f)
        if not f then return end
        -- the cells of a row hold the game's containers, so a fight leaves them as they are
        if ns.InCombat() then S.AfterCombat("combat-effects", function() ns.frameOf.debuffs.relay(f) end) end
        local on, trees = (ns.Shown("debuffs") or ns.moving) and not ns.paused, ns.TabTrees()
        for t, r in ipairs(f.rows) do
            local list = on and trees[t] and B.Effects(trees[t]) or {}
            if not ns.InCombat() then lay({ cells = r.cells, at = f }, #list, true) end
            for i, b in ipairs(r.cells) do
                local e = list[i]
                if e then b:SetIcon(ns.KeyIcon(e.key)) end
                ns.Auras.Watch(b, e and { ids = e.ids, unit = e.target and "target" or "player",
                    filter = not e.target and "HELPFUL" or e.everyone and "HARMFUL" or "HARMFUL|PLAYER", size = B.ICON })
            end
        end
    end,
    build = function(f)
        rows(f, B.EFFECTS, function(r) return S.HudIcon(CreateFrame("Frame", nil, r), B.ICON) end)
    end,
    paint = function(f, v)
        local r = turn(f)
        for i, e in ipairs(v.list) do
            local b = r.cells[i]
            -- where the game draws no cell, our own clock says what it knows from the casts
            local x = not ns.Auras.Drawn(b) and v.state[e.key] or nil
            b:SetDone(not (x and x.left))
            b:SetMid(x and x.left and tostring(math.ceil(x.left)) or "", x and x.state == "low" and S.WARN or S.TEXT)
            b:SetCount(x and (x.stacks or 1) > 1 and x.stacks or "")
        end
    end }

-- Procs ------------------------------------------------------------------------------------------------
-- On the left the effects on you the game draws (a cell each, for good), on the right the spells
-- that can be used now and the ones that wait for much or little of the resource.

function B.Procs(tree) return ns.RowsOf("procs", B.PROCS, tree) end

ns.Frame{ key = "procs", at = { "CENTER", "CENTER", 0, -52 }, size = { row(B.PROCS + B.LIT), B.ICON }, quiet = true, step = 0.1,
    there = function()
        return any(function(tree)
            return #B.Procs(tree) + #ns.RowsOf("lit", 1, tree) + #ns.RowsOf("gates", 1, tree) > 0
        end)
    end,
    view = function(sample)
        if not (sample or ns.BlockShows()) then return nil end
        local now, lit = ns.ShowNow(), {}
        for _, x in ipairs(now and now.lit or {}) do lit[#lit + 1] = { key = x.key } end
        for _, x in ipairs(now and now.gates or {}) do lit[#lit + 1] = { key = x.key, gate = x } end
        if sample and #lit == 0 then
            for _, x in ipairs(ns.RowsOf("lit", B.LIT)) do lit[#lit + 1] = { key = (R.Item(x)) } end
            for _, x in ipairs(ns.RowsOf("gates", B.LIT - #lit)) do lit[#lit + 1] = { key = x.key } end
        end
        return { procs = B.Procs(), lit = lit, sample = sample }
    end,
    relay = function(f)
        if not f then return end
        local on, trees = (ns.Shown("procs") or ns.moving) and not ns.paused, ns.TabTrees()
        for t, r in ipairs(f.rows) do
            local list = on and trees[t] and B.Procs(trees[t]) or {}
            for i, b in ipairs(r.cells) do
                local p = list[i]
                if p then b.pic:SetIcon(ns.KeyIcon(p.shows)) end
                ns.Auras.Watch(b, p and { ids = R.RANKS[p.buff], unit = "player", filter = "HELPFUL", size = B.ICON,
                    atleast = p.atleast, icon = ns.KeyIcon(p.shows), ring = true })
            end
        end
    end,
    build = function(f)
        rows(f, B.PROCS, function(r)
            -- a cell holds the game's container, so it never hides itself; the sample picture is a child
            local b = CreateFrame("Frame", nil, r)
            b:SetSize(B.ICON, B.ICON)
            b.pic = CreateFrame("Frame", nil, b)
            S.HudIcon(b.pic, B.ICON)
            b.pic:SetPoint("CENTER")
            b.pic:SetState("ok")
            return b
        end)
        f.lit = {}
        for i = 1, B.LIT do
            local b = CreateFrame("Frame", nil, f)
            S.HudIcon(b, B.ICON)
            b:SetState("ok")
            b:SetPoint("LEFT", f, "CENTER", B.GAP / 2 + (i - 1) * (B.ICON + B.GAP), 0)
            f.lit[i] = b
        end
        for _, r in ipairs(f.rows) do
            for i, b in ipairs(r.cells) do b:SetPoint("RIGHT", f, "CENTER", -B.GAP / 2 - (i - 1) * (B.ICON + B.GAP), 0) end
        end
    end,
    paint = function(f, v)
        local r = turn(f)
        for _, row in ipairs(f.rows) do
            for i, b in ipairs(row.cells) do b.pic:SetShown(v.sample and row == r and v.procs[i] ~= nil or false) end
        end
        for i, b in ipairs(f.lit) do
            local x = v.lit[i]
            b:SetShown(x ~= nil)
            if x then
                b:SetIcon(ns.KeyIcon(x.key))
                if not (x.gate and R.Game.Gate(b, x.gate)) then b:SetAlpha(1) end
            end
        end
    end }

-- Power ------------------------------------------------------------------------------------------------

-- The resource of the tree: its name in R.Game.POWER, and whether it has combo points.
function B.Power()
    local tree = ns.TreeNow()
    local kind = tree and (tree.resource or tree.mana and "mana")
    if not (kind and COLOR[kind]) then return nil end
    return kind, tree.points == "combo"
end

-- 1 under the share `at` and 0 over it, worked out by the game: the share itself stays hidden.
local curves = {}
local function under(at)
    if curves[at] == nil then
        curves[at] = false
        local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
        if C_CurveUtil and C_CurveUtil.CreateCurve and step and UnitPowerPercent then
            local ok, c = pcall(function()
                local c = C_CurveUtil.CreateCurve()
                c:SetType(step)
                c:AddPoint(0, 1)
                c:AddPoint(at, 0)
                c:AddPoint(1, 0)
                return c
            end)
            if ok then curves[at] = c end
        end
    end
    return curves[at] or nil
end

local W, H = 200, 12
ns.Frame{ key = "power", at = { "CENTER", "CENTER", 0, -190 }, size = { W, 24 },
    there = function() return B.Power() ~= nil end,
    view = function(sample)
        local power, points = B.Power()
        if not power or not (sample or ns.BlockShows()) then return nil end
        return { power = power, low = power == "mana" and B.LOW or nil, points = points, sample = sample }
    end,
    build = function(f)
        f.back = CreateFrame("Frame", nil, f)
        f.back:SetPoint("TOPLEFT")
        f.back:SetSize(W, H)
        S.Box(f.back, S.INPUT, S.EDGE, 4)
        f.bar = CreateFrame("StatusBar", nil, f.back)
        f.bar:SetPoint("TOPLEFT", 1, -1)
        f.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        f.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        -- the warning lies over the bar, and the game sets how much of it shows
        f.warn = f.bar:CreateTexture(nil, "OVERLAY")
        f.warn:SetPoint("TOPLEFT", f.bar)
        f.warn:SetPoint("BOTTOMRIGHT", f.bar)
        f.warn:SetColorTexture(S.BAD[1], S.BAD[2], S.BAD[3], 0.45)
        f.warn:SetAlpha(0)
        f.mark = f.bar:CreateTexture(nil, "OVERLAY", nil, 2)
        f.mark:SetSize(1, H - 2)
        f.mark:SetColorTexture(S.TEXT[1], S.TEXT[2], S.TEXT[3], 0.8)
        f.text = S.Text(f.bar, 12, S.TEXT, "OUTLINE")
        f.text:SetPoint("CENTER")
        -- five fields under it, filled by one bar behind them
        f.points = CreateFrame("StatusBar", nil, f)
        f.points:SetPoint("TOPLEFT", f.back, "BOTTOMLEFT", 0, -4)
        f.points:SetSize(W, 7)
        f.points:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        f.points:SetStatusBarColor(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
        f.points:SetMinMaxValues(0, 5)
        local base = f.points:CreateTexture(nil, "BACKGROUND")
        base:SetAllPoints()
        base:SetColorTexture(S.INPUT[1], S.INPUT[2], S.INPUT[3], 1)
        for i = 1, 4 do
            local cut = f.points:CreateTexture(nil, "OVERLAY")
            cut:SetColorTexture(0, 0, 0, 1)
            cut:SetSize(3, 7)
            cut:SetPoint("LEFT", i * W / 5 - 1.5, 0)
        end
    end,
    paint = function(f, v)
        local kind, c = TYPE[v.power], COLOR[v.power]
        f.bar:SetStatusBarColor(c[1], c[2], c[3], 1)
        if v.sample then
            f.bar:SetMinMaxValues(0, 100)
            f.bar:SetValue(64)
            f.text:SetText("64")
        else
            -- these may be hidden numbers: they go straight into the game's widgets, untouched
            f.bar:SetMinMaxValues(0, UnitPowerMax("player", kind))
            f.bar:SetValue(UnitPower("player", kind))
            pcall(f.text.SetText, f.text, UnitPower("player", kind))
        end
        f.mark:SetShown(v.low ~= nil)
        local curve = v.low and not v.sample and under(v.low)
        if v.low then
            f.mark:ClearAllPoints()
            f.mark:SetPoint("LEFT", f.bar, "LEFT", (W - 2) * v.low, 0)
        end
        if not (curve and pcall(function() f.warn:SetAlpha(UnitPowerPercent("player", kind, false, curve)) end)) then f.warn:SetAlpha(0) end
        f.points:SetShown(v.points and true or false)
        if v.points then f.points:SetValue(v.sample and 3 or UnitPower("player", POINTS)) end
    end }

-- Sounds -------------------------------------------------------------------------------------------------
-- The game plays them itself when an effect comes or goes. Registered anew out of a fight.

local TRIGGER = { added = "Added", stacks = "ApplicationsIncreased", removed = "Removed" }
local sounds = {}
function B.Sounds()
    if ns.InCombat() then return S.AfterCombat("combat-sounds", B.Sounds) end
    local want = {}
    local function add(ids, unit, on, event)
        local s = ns.SoundOf(event)
        if not s then return end
        for _, id in ipairs(ids or {}) do want[on .. " " .. unit .. " " .. id .. " " .. ns.db[event]] = { unit, id, TRIGGER[on], s } end
    end
    if ns.RulesWanted() then
        for _, x in ipairs(R.SoundsFor(ns.Class(), ns.Tree())) do
            add(x.ids, x.unit, x.on, x.on == "removed" and "soundDrop" or "soundProc")
        end
        if ns.db.soundTank ~= "" and ns.Tank.Role() == "tank" then add(ns.TANK_EFFECTS, "player", "removed", "soundTank") end
        if ns.db.soundDrop ~= "" then
            for _, tree in ipairs(ns.TabTrees()) do
                for _, e in ipairs(B.Effects(tree)) do
                    if e.target and not e.everyone then add(e.ids, "target", "removed", "soundDrop") end
                end
            end
        end
    end
    for key, sound in pairs(sounds) do
        if not want[key] then ns.Auras.Silence(sound); sounds[key] = nil end
    end
    for key, w in pairs(want) do
        if not sounds[key] then sounds[key] = ns.Auras.Sound(w[1], w[2], w[3], w[4]) end
    end
end
ns.sounds = sounds

-- Events -------------------------------------------------------------------------------------------------

local function mine(key) return function(unit) if unit == "player" then ns.RefreshFrame(key) end end end
ns.On("UNIT_POWER_FREQUENT", mine("power"))
ns.On("UNIT_MAXPOWER", mine("power"))
ns.On("UNIT_DISPLAYPOWER", mine("power"))
