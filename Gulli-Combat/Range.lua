-- Out of reach: a word in the middle while a melee character fights and the target stands out of the
-- reach of his swing. The game tells it itself (PLAYER_SWING_RANGE_UPDATE); the range of the class's
-- own strikes stands in until it does.

local _, ns = ...
local L = ns.L
local S = ns.Skin

local MELEE = { -- class -> talent tab -> true; a strike whose range says the same
    WARRIOR = { true, true, true, spell = 1715 }, ROGUE = { true, true, true, spell = 1752 },
    PALADIN = { false, true, true, spell = 10333 }, SHAMAN = { false, true, false, spell = 17364 },
    DRUID = { false, true, false, spell = 1082 },
}
local M = {}
ns.Reach = M
local told -- the game's last word: true in reach, false out of it, nil for nothing said

function M.There()
    local m = MELEE[ns.Class() or ""]
    return m ~= nil and m[ns.Tree() or 1] == true
end
-- true, false or nil (nobody knows, or there is nothing to hit).
function M.In()
    if ns.Rules.Game.Enemy() ~= true then return nil end
    if told ~= nil then return told end
    local m = MELEE[ns.Class() or ""]
    local id = m and ns.KnownSpell(m.spell)
    if not (id and C_Spell and C_Spell.IsSpellInRange) then return nil end
    local ok, yes = pcall(C_Spell.IsSpellInRange, id, "target")
    yes = ok and ns.Game.Plain(yes)
    if yes == true or yes == false then return yes end
end

ns.Frame{ key = "range", at = { "CENTER", "CENTER", 0, 60 }, size = { 220, 24 }, step = 0.2,
    there = M.There,
    view = function(sample)
        if sample then return {} end
        if not ns.Fighting() then return nil end
        if ns.db.rangeNoPvp and ns.Game.Plain(UnitIsPlayer("target")) == true then return nil end
        return M.In() == false and {} or nil
    end,
    build = function(f)
        f.text = S.Text(f, 18, S.WARN, "OUTLINE")
        f.text:SetPoint("CENTER")
        f.text:SetText(L.OUT_OF_REACH)
    end,
    paint = function() end }

ns.On("PLAYER_SWING_RANGE_UPDATE", function(kind, yes, checks)
    if ns.Num(kind) ~= 0 then return end
    told = nil
    if ns.Game.Plain(checks) == true and not ns.Game.Secret(yes) then told = yes == true end
    ns.RefreshFrame("range")
end, true)
ns.On("PLAYER_TARGET_CHANGED", function() told = nil end, true)
-- A frame that hides stops its own clock, so the fight's own looks wake it.
local wait = false
local function look()
    if wait or not ns.Fighting() or not ns.Shown("range") or ns.paused then return end
    wait = true
    C_Timer.After(0.3, function() wait = false; ns.RefreshFrame("range"); look() end)
end
ns.On("PLAYER_REGEN_DISABLED", look)
ns.On("PLAYER_ENTERING_WORLD", look) -- a /reload in a fight
ns.onRelay[#ns.onRelay + 1] = look
