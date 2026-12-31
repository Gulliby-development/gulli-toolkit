-- Swing.lua: the swing of each hand and the Auto Shot, from PLAYER_SWING(span, kind) alone.
-- The orders and conditions follow HIVE Combat 1.11.5 (https://github.com/hive-guild/hive-combat), MIT License,
-- Copyright (c) 2026 HIVE Guild. The notice is in LICENSES.txt and goes along with every copy.
local _, ns = ...
ns.Rules = ns.Rules or {}
local R = ns.Rules

local W = { MAIN = 0, OFF = 1, RANGED = 2, GAPS = 6, MEASURED = 3, GAP_MIN = .8, GAP_MAX = 5 }
R.Swings = W
local at, gaps
function W.Clear() at, gaps = {}, {} end
W.Clear()

-- A swing or a shot; span may be nil when the game hides it (then the rhythm of the last ones is taken)
function W.Hit(kind, span, now)
    local was = at[kind]
    if was then
        local gap = now - was.at
        if gap >= W.GAP_MIN and gap <= W.GAP_MAX then
            local list = gaps[kind] or {}
            gaps[kind] = list
            table.insert(list, gap)
            if #list > W.GAPS then table.remove(list, 1) end
        elseif gap < W.GAP_MIN and kind == W.MAIN and not span then
            return false -- an extra attack
        end
    end
    at[kind] = { at = now, span = span or W.Rhythm(kind) }
    return true
end
-- The lower edge of the last gaps: pauses only ever make a gap longer. nil before three were measured.
function W.Rhythm(kind)
    local list = gaps[kind]
    if not list or #list < W.MEASURED then return nil end
    local low = math.huge
    for i = 1, #list do low = math.min(low, list[i]) end
    return low
end
-- Seconds to the next swing (0 = due), the whole span, how long ago the last one was; nil = not known
function W.Left(kind, now)
    local e = at[kind]
    if not e or not e.span then return nil end
    if now - e.at > e.span + W.GAP_MAX then return nil end -- nobody swings any more
    return math.max(0, e.at + e.span - now), e.span, now - e.at
end
-- Room for a cast before the next Auto Shot: the seconds a cast of `cast` would delay it (0 = none), nil = not known
function W.Delays(cast, now)
    local left = W.Left(W.RANGED, now)
    return left and math.max(0, cast - left) or nil
end
