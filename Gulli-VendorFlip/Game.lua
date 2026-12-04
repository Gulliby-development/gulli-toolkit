-- The game layer: small wrappers around the game that every module needs, in one place (audit
-- C1). Like Skin.lua, the original lives in Gulli-Toolkit and tools/skin/sync.sh copies it into
-- every module, so a module still works alone. It loads first (the first file of every TOC), so
-- Core.lua can take its helpers at file load: `local G = ns.Game`. Skin.lua also offers each one
-- as S.<Name>. A game wrapper two modules need goes here, with a case in the toolkit test.
-- Nothing here builds a frame, registers an event or reads the game at load.

local _, ns = ...
local G = ns.Game or {}
ns.Game = G

---- Secret values -------------------------------------------------------------------------
-- In a fight the game can hand back secret values (names, health, auras, chat text). No
-- arithmetic, comparison, string work or table key on them: check first.

-- Is v a secret value? Always a boolean.
function G.Secret(v)
    return v ~= nil and issecretvalue ~= nil and issecretvalue(v) == true
end

-- Is v there and readable (not nil, not secret)?
function G.Readable(v)
    return v ~= nil and not G.Secret(v)
end

-- v when it is readable, else nil: `local name = G.Plain(UnitName(unit))`.
function G.Plain(v)
    if G.Secret(v) then return nil end
    return v
end

---- Combat --------------------------------------------------------------------------------

-- Does the game refuse changes to secure frames now (a fight)?
function G.InCombat()
    return InCombatLockdown ~= nil and InCombatLockdown() == true
end

---- Money ---------------------------------------------------------------------------------

-- The player's money in copper; 0 when the game does not tell.
function G.PlayerMoney()
    local m = GetMoney and GetMoney()
    if type(m) ~= "number" or G.Secret(m) then return 0 end
    return m
end

-- Money for a chat line: the game's coin pictures, from 1 gold up without the copper (owner's
-- decision of 2026-11-21); "12g 30s" on a client without them. Windows use S.MoneyText.
function G.ChatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    local neg = copper < 0
    copper = math.abs(copper)
    if copper >= 10000 then copper = copper - copper % 100 end
    local text
    if GetCoinTextureString then
        text = GetCoinTextureString(copper)
    else
        local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
        local parts = {}
        if g > 0 then parts[#parts + 1] = g .. "g" end
        if s > 0 then parts[#parts + 1] = s .. "s" end
        if (c > 0 and g == 0) or #parts == 0 then parts[#parts + 1] = c .. "c" end
        text = table.concat(parts, " ")
    end
    return neg and ("-" .. text) or text
end
