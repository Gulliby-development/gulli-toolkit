-- Seals.lua: which seal a paladin has up, the copies the swings under it left, and when to judge.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local S = {
    TIME = 30,    -- every seal
    EXTRA = .3,   -- a swing this soon after another is an extra attack and leaves no copy
    COPY = 15,    -- how long the copies stay
    REACT = 1,    -- judging later than this before the next swing is too late to change the seal back
    SOON = 1.5,   -- Judgement comes back within this time of the last swing
    JUDGE_CD = 10,
}
R.Seal = S
local s
function S.Clear() s = { copies = 0 } S.state = s end
S.Clear()

local byId
function S.Of(id, name)
    if not byId then
        byId = {}
        for key, ids in pairs(R.SEALS) do for i = 1, #ids do byId[ids[i]] = key end end
    end
    if byId[id] then return byId[id] end
    return name and S.names and S.names[name] or nil
end
-- name(id) -> readable spell name or nil; finds ranks the lists lack
function S.LearnNames(name)
    S.names = {}
    for key, ids in pairs(R.SEALS) do
        local text = name(ids[1])
        if type(text) == "string" and text ~= "" then S.names[text] = key end
    end
end
-- The player cast a seal. Another one than before starts its copies anew.
function S.Cast(id, now, name)
    local key = S.Of(id, name)
    if not key then return nil end
    if key ~= s.seal then s.copies = 0 end
    s.seal, s.id, s.at = key, id, now
    return key
end
function S.Hit(now) -- a main hand swing
    local extra = s.swing and now - s.swing < S.EXTRA
    if extra then return false end
    s.swing = now
    local key = S.Now(now)
    if not key or not R.SEALS[key].copy then return false end
    s.copies, s.stored = s.copies + 1, now
    return true
end
-- The seal, the seconds it has left, its copies (nil for a seal that leaves none), its spell id
function S.Now(now)
    if not s.seal then return nil end
    local left = S.TIME - (now - s.at)
    if left <= 0 then S.Clear() return nil end
    if s.stored and now - s.stored > S.COPY then s.copies, s.stored = 0, nil end
    return s.seal, left, R.SEALS[s.seal].copy and s.copies or nil, s.id
end
-- Out of a fight the aura itself says it: key and seconds left, or key nil for no seal. Never call it with a guess.
function S.Read(key, left, now, id)
    if not key then if s.seal then S.Clear() end return end
    if key ~= s.seal then s.copies, s.stored = 0, nil end
    s.seal, s.id, s.at = key, id or R.SEALS[key][1], now - (S.TIME - (left or S.TIME))
end
-- Judgement's cooldown: Improved Judgement takes 1 s a rank off, five pieces of Justice Battlegear half a second
S.SET = { 280925, 280926, 280927, 280928, 280929, 280930, 273908, 273909, 273910, 273911 }
function S.JudgeCd(improved, pieces) return S.JUDGE_CD - (improved or 0) - ((pieces or 0) >= 5 and .5 or 0) end
-- Judge the seal now? wanted = copies to have first (3 at first), ready = Judgement is off cooldown,
-- cdLeft = its seconds left. "now", "soon" (the copies are there, Judgement comes in time) or nil with a reason.
function S.Judge(now, wanted, ready, cdLeft)
    local key, _, copies = S.Now(now)
    if not key then return nil, "noSeal" end
    if not copies then return ready and "now" or nil, ready and "ready" or "cooling" end
    if copies < (wanted or 3) then return nil, "copies" end
    local left = R.Swings.Left(R.Swings.MAIN, now)
    if ready then
        if left and left < S.REACT then return nil, "swing" end -- it would land under no seal
        return "now", "copies"
    end
    if cdLeft and cdLeft <= S.SOON and (not left or left - cdLeft >= S.REACT) then return "soon", "cooling" end
    return nil, "cooling"
end
