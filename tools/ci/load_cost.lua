-- What a module costs before the player opens anything: its Lua work while its files load and
-- while the character enters the game, and the frames it builds by then. Every module pays this
-- on every login and every /reload, all in the same frame, so a module that prepares its data
-- or builds its window there freezes the game (Treasury did, 2026-11-29).
--
-- Run from the repository root:
--   lua5.1 tools/ci/load_cost.lua <test folder>     one module: prints "<name> <load> <login> <frames>"
--   lua5.1 tools/ci/load_cost.lua                   every module, checked against the budget
--
-- load and login are thousands of Lua VM instructions (counted, so the same on every machine;
-- the game runs very roughly fifty thousand of them in a millisecond): `load` from the first
-- file to the end of ADDON_LOADED, `login` for PLAYER_LOGIN and PLAYER_ENTERING_WORLD. `frames`
-- is how many frames exist after that. The fake clients cost nothing for a game call, so this
-- counts our own Lua only; a slow game call at load still needs a look in the game.
--
-- A module must stay within BUDGET (the heaviest module is at about half of it; Treasury was at
-- 669 when it froze the game). The owner may allow one module more in tools/ci/load_cost.txt
-- ("<test folder> <load> <login> <frames>", with the reason in a comment); it then may not grow
-- past its line by more than GROW. There is no such line today, and a new module never gets
-- one: it prepares its data at first use (a lazy table, or S.Job once its window showed).
local BUDGET = { load = 200, login = 60, frames = 30 }
local GROW = 1.15
local ALLOW = "tools/ci/load_cost.txt"

local function measure(name)
    local W = dofile("tests/" .. name .. "/wow.lua")
    local steps = 0
    local function count() steps = steps + 1 end
    Fake({ class = "MAGE" })
    -- every frame the module makes, whatever the module's own fake client keeps
    local frames = {}
    local make = CreateFrame
    CreateFrame = function(...)
        local f = make(...)
        frames[#frames + 1] = f
        return f
    end
    local function fire(event, ...)
        for i = 1, #frames do
            local f = frames[i]
            local ok, on = pcall(function() return f:GetScript("OnEvent") end)
            if ok and type(on) == "function" then pcall(on, f, event, ...) end
        end
    end
    debug.sethook(count, "", 1000)
    local ok, err = pcall(Load)
    debug.sethook()
    if not ok then error(name .. ": " .. tostring(err), 0) end
    local load = steps
    steps = 0
    debug.sethook(count, "", 1000)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    debug.sethook()
    local _ = W
    return load, steps, #frames
end

if arg[1] then
    local load, login, frames = measure(arg[1])
    io.write(arg[1], " ", load, " ", login, " ", frames, "\n")
    os.exit(0)
end

-- every module, each in a process of its own (a fake client sets globals)
local allow = {}
local fh = io.open(ALLOW)
if fh then
    for line in fh:lines() do
        local name, load, login, frames = line:match("^(%S+)%s+(%d+)%s+(%d+)%s+(%d+)")
        if name then allow[name] = { load = tonumber(load), login = tonumber(login), frames = tonumber(frames) } end
    end
    fh:close()
end
local names = {}
local ls = io.popen("ls tests")
for name in ls:lines() do
    local f = io.open("tests/" .. name .. "/wow.lua")
    if f then
        f:close()
        names[#names + 1] = name
    end
end
ls:close()
local bad = 0
for _, name in ipairs(names) do
    local p = io.popen("lua5.1 tools/ci/load_cost.lua " .. name .. " 2>&1")
    local out = p:read("*a")
    p:close()
    local load, login, frames = out:match("^%S+ (%d+) (%d+) (%d+)")
    if not load then
        bad = bad + 1
        io.write("FAIL ", name, ": could not be measured: ", out, "\n")
    else
        local got = { load = tonumber(load), login = tonumber(login), frames = tonumber(frames) }
        local a = allow[name]
        local over = {}
        for _, key in ipairs({ "load", "login", "frames" }) do
            local max = BUDGET[key]
            if a and a[key] > max then max = math.floor(a[key] * GROW) end
            if got[key] > max then over[#over + 1] = key .. " " .. got[key] .. " > " .. max end
        end
        if #over > 0 then
            bad = bad + 1
            io.write("FAIL ", name, ": ", table.concat(over, ", "), "\n")
        else
            io.write("ok   ", name, " ", got.load, " ", got.login, " ", got.frames, a and "  (over the budget, in load_cost.txt)" or "", "\n")
        end
    end
end
if bad > 0 then
    io.write("\nA module does too much before the player opens anything (budget: load ", BUDGET.load, ", login ",
        BUDGET.login, ", frames ", BUDGET.frames, "; see the top of tools/ci/load_cost.lua).\n",
        "Prepare data at first use, build a window when it first shows, run long work as an S.Job.\n")
    os.exit(1)
end
