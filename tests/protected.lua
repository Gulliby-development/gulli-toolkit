-- Protected frames for the fake clients: the game refuses an addon's change to a secure frame in
-- combat (ADDON_ACTION_BLOCKED), and so do these fakes.
-- Each tests/<name>/wow.lua ends with `dofile("tests/protected.lua")(W)`. After every Fake() the
-- fake CreateFrame is wrapped: a frame made from a Secure*Template raises an error on the calls
-- below while InCombatLockdown() is true, and so do the frames it is anchored to and its parents
-- (moving them would move it). A test of a fight then catches the whole class of blocked calls.
-- W.blocked lists what was refused, for a test that expects nothing.

local OWN = { "SetAttribute", "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints",
              "SetSize", "SetWidth", "SetHeight", "SetScale", "SetParent", "EnableMouse", "RegisterForClicks" }
local PARENT = { "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth",
                 "SetHeight", "SetScale", "SetParent" }

return function(W)
    dofile("tests/texts.lua")()
    local fake = Fake
    if type(fake) ~= "function" then return end

    local function install()
        local base = CreateFrame
        if type(base) ~= "function" then return end
        local made = setmetatable({}, { __mode = "k" })   -- frames CreateFrame made
        local guarded = setmetatable({}, { __mode = "k" }) -- frame -> method -> true
        local names = setmetatable({}, { __mode = "k" })
        W.blocked = {}

        local function locked()
            if W.secureDepth and W.secureDepth > 0 then return false end
            return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
        end

        local mark
        local function guard(f, list, why)
            if type(f) ~= "table" or not made[f] then return end
            guarded[f] = guarded[f] or {}
            for _, m in ipairs(list) do
                if not guarded[f][m] then
                    guarded[f][m] = true
                    local orig = f[m]
                    rawset(f, m, function(self, ...)
                        if locked() then
                            local what = (names[self] or "frame") .. ":" .. m .. "()"
                            W.blocked[#W.blocked + 1] = what
                            error("ADDON_ACTION_BLOCKED: " .. what .. " in combat (" .. why .. ")", 2)
                        end
                        if mark then mark(self, m, ...) end
                        if type(orig) == "function" then return orig(self, ...) end
                    end)
                end
            end
        end

        -- A protected frame protects what it hangs on: its anchor and its parents. The game refuses even
        -- Show and Hide of a frame a secure frame is anchored to (MobFinder's card, #1037).
        local secure = setmetatable({}, { __mode = "k" })
        local function protectParents(p)
            local n = 0
            while type(p) == "table" and made[p] and n < 20 do
                guard(p, PARENT, "parent of a secure frame")
                p = rawget(p, "_gulliParent")
                n = n + 1
            end
        end
        mark = function(self, m, a, b)
            if not secure[self] then return end
            if m == "SetPoint" then
                local rel = type(a) == "table" and a or (type(b) == "table" and b or nil)
                if rel then guard(rel, PARENT, "anchor of a secure frame") end
            elseif m == "SetAllPoints" and type(a) == "table" then
                guard(a, PARENT, "anchor of a secure frame")
            elseif m == "SetParent" then
                protectParents(a)
            end
        end

        CreateFrame = function(kind, name, parent, template, ...)
            local f = base(kind, name, parent, template, ...)
            if type(f) ~= "table" then return f end
            made[f] = true
            names[f] = type(name) == "string" and name or nil
            if type(parent) == "table" then rawset(f, "_gulliParent", parent) end
            if type(template) == "string" and template:find("Secure") then
                secure[f] = true
                guard(f, OWN, "secure frame")
                protectParents(parent)
            end
            return f
        end
    end

    -- Code the game runs as secure (a restricted snippet, the PLAYER_REGEN_DISABLED handlers, which
    -- run just before the lockdown starts) may touch protected frames.
    function W.SecureRun(fn, ...)
        W.secureDepth = (W.secureDepth or 0) + 1
        local r = { pcall(fn, ...) }
        W.secureDepth = W.secureDepth - 1
        if not r[1] then error(r[2], 0) end
        return unpack(r, 2)
    end
    local function secureRegen(fire)
        return function(event, ...)
            if event == "PLAYER_REGEN_DISABLED" then return W.SecureRun(fire, event, ...) end
            return fire(event, ...)
        end
    end
    if type(Fire) == "function" then Fire = secureRegen(Fire) end
    if type(W.Fire) == "function" then W.Fire = secureRegen(W.Fire) end

    Fake = function(...)
        local r = { fake(...) }
        install()
        return unpack(r)
    end
end
