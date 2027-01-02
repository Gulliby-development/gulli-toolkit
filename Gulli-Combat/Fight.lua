-- The fight timer: how long the fight goes on, with a boss its name and its own time, and before
-- the pull the countdown the game, DBM or BigWigs started. Counted by our own clock, so nothing
-- hidden in a fight matters. The countdown messages are read as HIVE Combat reads them (MIT,
-- Copyright (c) 2026 HIVE Guild).

local _, ns = ...
local S = ns.Skin

local F = { KEEP = 5, PULL_MAX = 60 } -- seconds the time stays after a fight; the longest countdown
ns.Fight = F
local s = {} -- at (time() of the start), ended, boss, pull (when it goes), total
F.state = s

local function clock() return time() end

function F.Start(at)
    s.at, s.ended = at or clock(), nil
    if ns.cdb then ns.cdb.fight = s.at end -- a /reload in the fight goes on counting
    ns.RefreshFrame("fight")
end
function F.Stop()
    if s.at and not s.ended then s.ended = clock() end
    s.boss = nil
    if ns.cdb then ns.cdb.fight = nil end
    ns.RefreshFrame("fight")
end
-- A countdown of `secs` seconds; 0 takes it away.
function F.Pull(secs)
    secs = ns.Num(secs)
    if not secs or not ns.db.countdown or ns.Fighting() then return end
    if secs <= 0 or secs > F.PULL_MAX then s.pull = nil else s.pull, s.total = ns.Now() + secs, secs end
    ns.RefreshFrame("fight")
end

-- "PT" of DBM and "Pull" of BigWigs: the seconds, or nil for another message.
function F.ReadPull(prefix, msg)
    if prefix == "D5" or prefix == "D4" then
        return tonumber(msg:match("^PT\t(%d+%.?%d*)") or msg:match("\tPT\t(%d+%.?%d*)"))
    elseif prefix == "BigWigs" then
        return tonumber(msg:match("^T:Pull (%d+%.?%d*)") or msg:match("^Pull (%d+%.?%d*)") or msg:match("^P%^Pull%^(%d+%.?%d*)"))
    end
end

function F.Text(secs)
    secs = math.max(0, math.floor(secs))
    if secs >= 3600 then return ("%d:%02d:%02d"):format(secs / 3600, secs % 3600 / 60, secs % 60) end
    return ("%d:%02d"):format(secs / 60, secs % 60)
end

-- What the timer shows: { text, sub, pull = the share left of a countdown, done }, or nil.
function F.View(sample)
    if sample then return { text = "2:14" } end
    if s.pull then
        local left = s.pull - ns.Now()
        if left > 0 then return { text = tostring(math.ceil(left)), pull = left / s.total, now = left <= 3 } end
        s.pull = nil
    end
    if not s.at then return nil end
    if s.ended and clock() - s.ended >= F.KEEP then s.at, s.ended = nil, nil return nil end
    return { text = F.Text((s.ended or clock()) - s.at), sub = s.boss, done = s.ended ~= nil }
end

ns.Frame{ key = "fight", at = { "TOP", "TOP", 0, -150 }, size = { 120, 44 }, step = 0.1,
    there = function() return true end,
    view = F.View,
    relay = function()
        if ns.Shown("fight") and ns.db.countdown and not F.asked and C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            F.asked = true
            for _, p in ipairs({ "D5", "D4", "BigWigs" }) do pcall(C_ChatInfo.RegisterAddonMessagePrefix, p) end
        end
    end,
    build = function(f)
        f.time = S.Text(f, 24, S.TEXT, "OUTLINE", "bold")
        f.time:SetPoint("TOP", 0, 0)
        f.sub = S.Text(f, 12, S.GOLD, "OUTLINE")
        f.sub:SetPoint("TOP", 0, -28)
        f.sub:SetWidth(220)
        f.sub:SetWordWrap(false)
        f.track = CreateFrame("Frame", nil, f)
        f.track:SetPoint("TOP", 0, -30)
        f.track:SetSize(100, 6)
        S.Box(f.track, S.INPUT, S.EDGE, 3)
        f.fill = f.track:CreateTexture(nil, "ARTWORK")
        f.fill:SetPoint("TOPLEFT", 1, -1)
        f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    end,
    paint = function(f, v)
        local c = v.pull and (v.now and S.BAD or S.WARN) or v.done and S.MUTED or S.TEXT
        f.time:SetText(v.text)
        f.time:SetTextColor(c[1], c[2], c[3], 1)
        f.sub:SetText(v.sub or "")
        f.track:SetShown(v.pull ~= nil)
        if v.pull then
            f.fill:SetColorTexture(c[1], c[2], c[3], 1)
            f.fill:SetWidth(math.max(1, 98 * math.min(1, v.pull)))
        end
    end }

ns.On("PLAYER_REGEN_DISABLED", function() s.pull = nil; F.Start() end)
ns.On("PLAYER_REGEN_ENABLED", function() F.Stop() end, true)
ns.On("ENCOUNTER_START", function(_, name)
    s.boss = ns.Str(name)
    F.Start()
end)
ns.On("ENCOUNTER_END", function()
    -- a player who was dead or outside the fight hears no other end of it
    if not ns.Fighting() then F.Stop() end
    s.boss = nil
end, true)
ns.On("START_PLAYER_COUNTDOWN", function(_, left) F.Pull(left) end)
ns.On("CANCEL_PLAYER_COUNTDOWN", function() F.Pull(0) end)
ns.On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    if not F.asked or ns.Game.Secret(prefix) or (prefix ~= "D5" and prefix ~= "D4" and prefix ~= "BigWigs") then return end
    if S.CommAccept(msg, channel, sender) then F.Pull(F.ReadPull(prefix, msg)) end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    local at = ns.Num(ns.cdb.fight)
    if ns.fighting then
        if not s.at then F.Start(at and at <= clock() and clock() - at < 7200 and at or nil) end
    else ns.cdb.fight = nil end
end, true)
table.insert(ns.onPause, function() s.pull, s.at, s.ended, s.boss = nil, nil, nil, nil end)
