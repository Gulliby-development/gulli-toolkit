-- Runs every module against what the game and an old or broken save can really give it:
--   events   every event it registered, with the values the client documents, plain and hidden
--            (secret values), in a fight too, while the game hides other units;
--   saves    the saved variables its own tests use, each value replaced in turn by one of another kind,
--            then the module logs in, opens its window and answers the hub.
-- An error counts only when the same steps run clean without the hidden value or the broken save,
-- so what a fake client does not know never counts.
--
-- Run from the repository root:
--   lua5.1 tools/fuzz/fuzz.lua                      every module, four at a time
--   lua5.1 tools/fuzz/fuzz.lua <test folder> [-v]   one module (-v: with the stack of each error)
--
-- A value of the top level of a saved variable must be checked by every module. For the values
-- deeper in (an entry of a list), tools/fuzz/known.txt names the places that were not checked when
-- this harness came: "<test folder> <place>". A place that is not there fails, and a place
-- that got its check leaves the list (the run names it). Never add a line for new code.
--   lua5.1 tools/fuzz/fuzz.lua <test folder> -list  prints the places of one module that break
--
-- tools/fuzz/allow.txt has findings that were looked at and are fine: "<test folder> <file>:<text>".
-- tools/fuzz/api.lua is written by tools/fuzz/build_api.py from the client's documentation.

local ONE, VERBOSE, LIST = arg[1], arg[2] == "-v", arg[2] == "-list"
local SAMPLES = 6       -- saves taken from the module's tests, the ones that add the most new places

if not ONE then
    local out = os.tmpname()
    -- the slowest first, so four at a time end together
    local rc = os.execute("(echo craftprofit; echo dungeonprep; ls tests/*/wow.lua | cut -d/ -f2 | grep -vx -e craftprofit -e dungeonprep) | xargs -P 4 -I{} sh -c 'lua5.1 tools/fuzz/fuzz.lua {} 2>&1 || echo \"FAILED {}\"' > " .. out)
    local failed = rc ~= 0
    for line in io.lines(out) do
        if line:find("^FAILED ") then failed = true end
        io.write(line, "\n")
    end
    os.remove(out)
    if failed then
        io.write("\nA hidden (secret) value is asked for with S.Secret/S.Plain before any work on it; a saved value is\n",
            "checked for its kind before it is used (S.FillDefaults for settings, type() for the entries of a list).\n")
        os.exit(1)
    end
    os.exit(0)
end

collectgarbage("setpause", 400) -- memory is cheap here, time is not

local API = dofile("tools/fuzz/api.lua")
local write, realType, realFormat, realExit, realPrint, realDofile = io.write, type, string.format, os.exit, print, dofile
local unpack = unpack

-- a file is read and compiled once; each run still gets its own locals
do
    local compile, chunks = loadfile, {}
    loadfile = function(path)
        if not chunks[path] then
            local fn, err = compile(path)
            if not fn then return fn, err end
            chunks[path] = fn
        end
        return chunks[path]
    end
end

---- hidden values: any work on one is an error, as in the game; only type(), format and .. take it ----
local plainOf = setmetatable({}, { __mode = "k" })
local function hide(v)
    if realType(v) == "nil" or realType(v) == "table" or realType(v) == "function" or plainOf[v] ~= nil then return v end
    local p = newproxy(true)
    local mt = getmetatable(p)
    local function no() error("a hidden (secret) value is used", 2) end
    for _, m in ipairs({ "__index", "__newindex", "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__len", "__lt", "__le", "__call" }) do
        mt[m] = no
    end
    mt.__concat = function() return hide("hidden") end
    mt.__tostring = function() return "<hidden>" end
    plainOf[p] = v
    return p
end
local function isHidden(v) return v ~= nil and plainOf[v] ~= nil end
type = function(...)
    local v = ...
    if select("#", ...) == 0 then error("bad argument #1 to 'type' (value expected)", 2) end
    if isHidden(v) then return realType(plainOf[v]) end
    return realType(v)
end
string.format = function(f, ...)
    for i = 1, select("#", ...) do if isHidden((select(i, ...))) then return hide("hidden") end end
    return realFormat(f, ...)
end
-- the string methods and tonumber already refuse it; pairs of the rest of the library do too

---- the module and its saves ----
local function readToc(dir)
    local saved, toc = {}, io.open(dir .. "/" .. dir .. ".toc")
    for line in toc:lines() do
        local names = line:match("^## SavedVariables[%a]*:%s*(.-)%s*$")
        for n in (names or ""):gmatch("[%w_]+") do saved[#saved + 1] = n end
    end
    toc:close()
    return saved
end
local ADDON
do
    local ls = io.popen("ls -d Gulli-*")
    for d in ls:lines() do if d:lower() == "gulli-" .. ONE then ADDON = d end end
    ls:close()
end
if not ADDON then error("no addon folder for tests/" .. ONE) end
local SAVED = readToc(ADDON)

local function copy(v, seen)
    if realType(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local t = {}
    seen[v] = t
    for k, x in next, v do
        if realType(x) ~= "function" and realType(k) ~= "table" then t[k] = copy(x, seen) end
    end
    return t
end

local W, fake, events, frames
local function wrapFake()
    if fake then return end
    fake = Fake
    Fake = function(spec)
        W = W or {}
        frames, events = {}, {}
        local r = fake(spec)
        local make = CreateFrame
        CreateFrame = function(...)
            local f = make(...)
            frames[#frames + 1] = f
            for _, m in ipairs({ "RegisterEvent", "RegisterUnitEvent" }) do
                local orig = f[m]
                pcall(rawset, f, m, function(self, e, ...)
                    if not events[e] then events[e] = true; events[#events + 1] = e end
                    if realType(orig) == "function" then return orig(self, e, ...) end
                end)
            end
            return f
        end
        return r
    end
end

-- every save the module's own tests start from or leave behind
local seenSaves = {}
local function collect()
    local world = {}
    dofile = function(path)
        local r = realDofile(path)
        if path == "tests/" .. ONE .. "/wow.lua" then
            W = r
            wrapFake()
            local inner = Fake
            local function keep()
                local s, any = {}, false
                for _, n in ipairs(SAVED) do
                    if realType(_G[n]) == "table" then s[n], any = copy(_G[n]), true end
                end
                if any then seenSaves[#seenSaves + 1] = { saves = s, spec = world.spec } end
            end
            Fake = function(spec)
                if world.spec then keep() end
                world.spec = spec
                local a = inner(spec)
                keep()
                return a
            end
            world.restore = function() keep(); Fake = inner end
        end
        return r
    end
    io.write = function() end
    print = function() end
    os.exit = function() error("the tests are done", 0) end
    local globals = {}
    for k, v in pairs(_G) do globals[k] = v end
    pcall(realDofile, "tests/" .. ONE .. "/test.lua")
    os.exit, io.write, dofile = realExit, write, realDofile
    if world.restore then world.restore() end
end
collect()
if not fake then error("tests/" .. ONE .. "/test.lua makes no fake client") end

---- places in a save: a list index or an id counts as one place, so one entry stands for all ----
local function place(path, k)
    if path == "" then return tostring(k) end
    if realType(k) ~= "string" or not k:find("^%l[%a_]*$") then return path .. ".#" end
    return path .. "." .. k
end
local function places(t, path, keys, out, depth)
    if depth > 7 then return out end
    local names = {}
    for k in pairs(t) do names[#names + 1] = k end
    table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(names) do
        local p = place(path, k)
        local ks = {}
        for i = 1, #keys do ks[i] = keys[i] end
        ks[#ks + 1] = k
        if not out[p] then out[p] = ks; out[#out + 1] = p end
        if realType(t[k]) == "table" then places(t[k], p, ks, out, depth + 1) end
    end
    return out
end

---- running a module ----
local function key(err)
    err = tostring(err)
    local file, line = err:match("(Gulli%-[%w%-]+[/\\][%w_/\\%-]+%.lua):(%d+)")
    local text = err:gsub("^.-%.lua:%d+:%s*", ""):gsub("\n.*", "")
    if not file then return nil, text end
    return file .. ":" .. line .. ": " .. text, text, file
end
local function gap(text)   -- the fake client has no such function: says nothing about the module
    return text:find("attempt to call global") or text:find("attempt to call field") or text:find("ADDON_ACTION_BLOCKED")
end

io.stderr = { write = function() end } -- tests/texts.lua names each missing text there
os.exit = function() error("a text is missing in Locales.lua, or os.exit was called") end
local errors
local function try(what, fn, ...)
    local a, n = { ... }, select("#", ...)
    local ok, err = xpcall(function() return fn(unpack(a, 1, n)) end, function(e)
        return { e = e, trace = debug.traceback("", 2) }
    end)
    if ok or not errors then return ok, err end
    local e, trace = err, ""
    if realType(err) == "table" then e, trace = err.e, err.trace end
    local k, text, _ = key(e)
    if not k then
        -- raised inside a library call or the hidden value itself: the nearest line of the module
        local at = trace:match("(Gulli%-[%w%-]+/[%w_/%-]+%.lua:%d+)")
        k = at and (at .. ": " .. text)
    elseif text:find("hidden %(secret%)") == nil and k:find("Skin%.lua") and trace:find(ADDON, 1, true) then
        k = k
    end
    if k and not gap(text) and not errors[k] then
        errors[k] = { what = what, trace = trace }
        errors[#errors + 1] = k
    end
    return ok
end
local function script(f, name)
    local ok, fn = pcall(function() return f:GetScript(name) end)
    if ok and realType(fn) == "function" then return fn end
    fn = rawget(f, "_" .. name) or (rawget(f, "scripts") or {})[name]
    return realType(fn) == "function" and fn or nil
end
local function fire(event, ...)
    for i = 1, #frames do
        local on = script(frames[i], "OnEvent")
        if on then try(event, on, frames[i], event, ...) end
    end
end
local function timers()
    for _ = 1, 3 do
        local t = W.timers
        if realType(t) ~= "table" or #t == 0 then return end
        W.timers = {}
        for _, x in ipairs(t) do
            local fn = realType(x) == "table" and (x.fn or x[2] or x[1]) or x
            if realType(fn) == "function" then try("timer", fn) end
        end
    end
end

-- some fake clients leave ADDON_LOADED to the test
local LOADED
do
    local fh = io.open("tests/" .. ONE .. "/wow.lua")
    LOADED = fh:read("*a"):find("ADDON_LOADED", 1, true) ~= nil
    fh:close()
end
local BASE = { class = "MAGE" }
local loadError
local function start(spec, saves)
    math.randomseed(1)
    issecretvalue = nil
    local s = {}
    for k, v in pairs(spec or BASE) do s[k] = v end
    try("Fake", Fake, s)
    issecretvalue = isHidden
    print = function() end
    for _, n in ipairs(SAVED) do _G[n] = saves and copy(saves[n]) or nil end
    local info
    if ONE ~= "toolkit" then
        GulliToolkit = { Register = function(a, b) info = b or a end, IsProtected = function() return false end, Notify = function() end }
    end
    local ns
    local ok, err = try("load", function() ns = Load() end)
    if not ok and not saves then loadError = loadError or (realType(err) == "table" and err.e or err or "error") end
    if not LOADED then fire("ADDON_LOADED", ADDON) end
    return ns, info
end
local function use(ns, info)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    timers()
    fire("BAG_UPDATE_DELAYED")
    fire("PLAYER_REGEN_DISABLED")
    fire("PLAYER_REGEN_ENABLED")
    timers()
    if info then
        for _, name in ipairs({ "summary", "session", "tip", "export" }) do
            if realType(info[name]) == "function" then try(name, info[name]) end
        end
        for _, row in ipairs(info.tweaks or {}) do if row.get then try("tweak", row.get) end end
        for _, row in ipairs(info.options or {}) do if row.get then try("option", row.get) end end
        if realType(info.window) == "function" then try("window", info.window) end
        if realType(info.open) == "function" then try("open", info.open) end
    end
    if ns then
        for _, name in ipairs({ "Refresh", "OpenTweaks", "OpenSetupPage" }) do
            if realType(ns[name]) == "function" then try(name, ns[name]) end
        end
    end
    timers()
    if info and realType(info.reset) == "function" then try("reset", info.reset) end
    fire("PLAYER_LOGOUT")
end
local function collectErrors(fn)
    errors = {}
    local ok, err = pcall(fn)
    local e = errors
    errors = nil
    if not ok then error(err, 0) end
    return e
end

---- findings ----
local allow = {}
do
    local fh = io.open("tools/fuzz/allow.txt")
    if fh then
        for line in fh:lines() do
            local name, rest = line:match("^(%S+)%s+(.+)$")
            if name == ONE then allow[#allow + 1] = rest end
        end
        fh:close()
    end
end
local knownPlace, hit = {}, {}
do
    local fh = io.open("tools/fuzz/known.txt")
    if fh then
        for line in fh:lines() do
            local name, p = line:match("^(%S+)%s+(%S+)%s*$")
            if name == ONE then knownPlace[p] = true end
        end
        fh:close()
    end
end
local found, count = {}, 0
local function report(base, errs, what, p)
    if p then
        for _, k in ipairs(errs) do
            local fine = base[k] ~= nil
            for _, a in ipairs(allow) do if k:gsub(":%d+:", ":", 1):find(a, 1, true) then fine = true end end
            if not fine then hit[p] = true end
        end
        if knownPlace[p] or LIST then return end
    end
    for _, k in ipairs(errs) do
        if not base[k] and not found[k] then
            local text = k:gsub(":%d+:", ":", 1)
            local fine = false
            for _, a in ipairs(allow) do if text:find(a, 1, true) then fine = true end end
            found[k] = true
            if not fine then
                count = count + 1
                write("  ", ONE, " ", k, "\n      ", what, " (", errs[k].what, ")\n")
                if VERBOSE then write(errs[k].trace, "\n") end
            end
        end
    end
end

---- events ----
local UNITS = { "player", "target", "party1", "nameplate1" }
local PLAIN = { s = "Gulliby", n = 1, b = true, g = "Creature-0-1-1-7-1234-0000000001" }
local function payload(shape, unit, hidden)
    local out = {}
    for i = 1, #shape do
        local c = shape:sub(i, i)
        local l = c:lower()
        local v
        if l == "u" then v = unit elseif l == "t" or l == "?" then v = {} else v = PLAIN[l] end
        if hidden and c ~= l and l ~= "u" then v = hide(v) end
        out[i] = v
    end
    return out, #shape
end
-- what the game hides of other units, laid over the fake client's own answers
local function hideUnits()
    for name, back in pairs(API.secret) do
        local space, fn = name:match("^([%w_]+)%.([%w_]+)$")
        local home = space and _G[space] or not space and _G
        fn = fn or name
        local orig = realType(home) == "table" and rawget(home, fn)
        if realType(orig) == "function" then
            home[fn] = function(unit, ...)
                local r = { orig(unit, ...) }
                if unit == "player" and name:find("^Unit") then return unpack(r, 1, 12) end
                for i = 1, #back do if back:sub(i, i) == "1" and r[i] ~= nil then r[i] = hide(r[i]) end end
                return unpack(r, 1, 12)
            end
        end
    end
    -- an aura is a table: the client's list names no fields, so they are hidden here
    local A = realType(C_UnitAuras) == "table" and C_UnitAuras or {}
    for _, fn in ipairs({ "GetAuraDataByIndex", "GetAuraDataBySpellName", "GetBuffDataByIndex", "GetPlayerAuraBySpellID" }) do
        local orig = rawget(A, fn)
        if realType(orig) == "function" then
            A[fn] = function(...)
                local a = orig(...)
                if realType(a) ~= "table" then return a end
                local out = {}
                for k, v in pairs(a) do out[k] = (k == "auraInstanceID" or realType(v) == "table") and v or hide(v) end
                return out
            end
        end
    end
end
local function runEvents(spec, saves, hidden, fight)
    return collectErrors(function()
        local ns, info = start(spec, saves)
        use(ns, info)
        if hidden then hideUnits() end
        if fight then
            InCombatLockdown = function() return true end
            fire("PLAYER_REGEN_DISABLED")
        end
        local list = {}
        for i = 1, #events do list[i] = events[i] end
        table.sort(list)
        for _, e in ipairs(list) do
            local shape = API.events[e]
            if shape and e ~= "ADDON_LOADED" and e ~= "PLAYER_LOGOUT" then
                for u = 1, shape:find("[uU]") and #UNITS or 1 do
                    local p, n = payload(shape, UNITS[u], hidden)
                    fire(e, unpack(p, 1, n))
                    timers()
                end
            end
        end
        if fight then
            InCombatLockdown = function() return false end
            fire("PLAYER_REGEN_ENABLED")
            timers()
        end
        if ns and hidden then
            -- a hidden value that is saved breaks the save itself
            local function walk(t, path, depth)
                if depth > 6 then return end
                for k, v in pairs(t) do
                    if isHidden(k) or isHidden(v) then error(ADDON .. "/saved.lua:0: a hidden (secret) value is saved in " .. path) end
                    if realType(v) == "table" then walk(v, place(path, k), depth + 1) end
                end
            end
            for _, n in ipairs(SAVED) do if realType(_G[n]) == "table" then try("saved variables", walk, _G[n], n, 0) end end
        end
    end)
end

---- the richest saves first, each only while it adds a place ----
local samples, known = {}, {}
do
    local list = {}
    for i, s in ipairs(seenSaves) do list[i] = { s = s, p = places(s.saves, "", {}, {}, 0) } end
    while #samples < SAMPLES do
        local best, gain = nil, 0
        for _, x in ipairs(list) do
            local g = 0
            for _, p in ipairs(x.p) do if not known[p] then g = g + 1 end end
            if g > gain then best, gain = x, g end
        end
        if not best then break end
        best.new = {}
        for _, p in ipairs(best.p) do if not known[p] then known[p] = true; best.new[#best.new + 1] = p end end
        samples[#samples + 1] = best
    end
end

local worlds = { {} }
for i = 1, math.min(2, #samples) do worlds[#worlds + 1] = samples[i].s end
for _, w in ipairs(worlds) do
    for _, fight in ipairs({ false, true }) do
        report(runEvents(w.spec, w.saves, false, fight), runEvents(w.spec, w.saves, true, fight),
            "a value the game hides" .. (fight and ", in a fight" or ""))
    end
end

---- broken saves ----
local WRONG = { number = { "x", {} }, string = { 5, {} }, boolean = { "x", {} }, table = { 5, "x" } }
local todo = {}
for _, smp in ipairs(samples) do
    for _, p in ipairs(smp.new) do
        local v = smp.s.saves
        for _, k in ipairs(smp.p[p]) do v = v[k] end
        for _, bad in ipairs(WRONG[realType(v)] or {}) do todo[#todo + 1] = { smp = smp, p = p, bad = bad } end
    end
end
for i = 1, #todo do
    local m = todo[i]
    local s = m.smp.s
    m.smp.base = m.smp.base or collectErrors(function() use(start(s.spec, s.saves)) end)
    local broken = copy(s.saves)
    local t, keys = broken, m.smp.p[m.p]
    for j = 1, #keys - 1 do t = t[keys[j]] end
    t[keys[#keys]] = copy(m.bad)
    local errs = collectErrors(function() use(start(s.spec, broken)) end)
    report(m.smp.base, errs, m.p .. " is " .. (realType(m.bad) == "table" and "a table" or "'" .. tostring(m.bad) .. "'"), m.p)
end
if LIST then
    local list = {}
    for p in pairs(hit) do list[#list + 1] = p end
    table.sort(list)
    for _, p in ipairs(list) do write(ONE, " ", p, "\n") end
    realExit(0)
end
for p in pairs(knownPlace) do
    if not hit[p] then write("  ", ONE, " ", p, " does not break any more: take its line out of tools/fuzz/known.txt\n"); count = count + 1 end
end
if loadError then
    write("  ", ONE, " does not load here, so nothing was checked: ", tostring(loadError), "\n")
    count = count + 1
elseif #events == 0 or (#samples == 0 and #SAVED > 0) then
    write("  ", ONE, " nothing was checked: ", #events, " events, ", #samples, " saves\n")
    count = count + 1
end
write(realFormat("%-14s %3d events, %3d broken saves, %d problems\n", ONE, #events, #todo, count))
realExit(count == 0 and 0 or 1)
