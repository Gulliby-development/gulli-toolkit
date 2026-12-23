-- Missing texts for the fake clients: `ns.L` gives a key it does not know back as it is, so in the
-- game a player reads the key (Craft Profit's KIND_keep, #1362). Here such a read ends the test run at
-- once with the key and the place that asked for it, also from inside a pcall.
-- tests/protected.lua calls this for every fake client, so tests, the preview scenes and the CI
-- harnesses all have it. Code that asks whether a text exists asks `ns.Text(key)` (Game.lua), never
-- `ns.L`; a test reads `ns.T.en[key]`.

local function upvalue(fn, name)
    for i = 1, 20 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v end
    end
end

return function()
    if TEXTS_WATCHED then return end
    TEXTS_WATCHED = true
    local real = setmetatable
    function setmetatable(t, mt)
        local index = type(mt) == "table" and rawget(mt, "__index")
        if type(index) == "function" and debug.getinfo(index, "S").source:match("Locales%.lua$") then
            local T = upvalue(index, "T")
            if type(T) == "table" and type(T.en) == "table" then
                mt.__index = function(self, key)
                    if T.en[key] == nil then
                        io.stderr:write(debug.traceback("MISSING TEXT: no text for the key " .. tostring(key)
                            .. " in any language (add it to every language of Locales.lua)", 2), "\n")
                        io.stdout:flush()
                        os.exit(1)
                    end
                    return index(self, key)
                end
            end
        end
        return real(t, mt)
    end
end
