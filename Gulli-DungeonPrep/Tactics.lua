-- Raid tactics (owner's request of 2026-12-11): for each raid boss what happens and what the
-- group does, in plain words, a short line for the raid chat, and the raid leader's marks:
-- icons on targets and markers on the floor, with a small plan of where they stand.
-- The words are in TacticsText.lua (English) and TacticsText_<lang>.lua; TacticsUI.lua draws.
-- The marks are our own suggestion: no guide names them. This file only reads the game and
-- writes to the group's chat from the player's click; a mark is set by a secure button.

local _, ns = ...
local L = ns.L

local function data() return ns.Data or {} end

-- Raid target icons: 1 star, 2 circle, 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull.
ns.MARKS = 8
-- The floor marker of each icon: the game numbers its world markers in another order
-- (1 square, 2 triangle, 3 diamond, 4 cross, 5 star, 6 circle, 7 moon, 8 skull).
ns.WORLD_MARKER = { 5, 6, 3, 2, 7, 1, 4, 8 }
function ns.MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end
function ns.MarkName(i)
    local name = _G["RAID_TARGET_" .. i]
    if type(name) == "string" and name ~= "" then return name end
    return L["MARK_" .. i]
end

-- The plan of each fight on a sheet 360 by 236, the boss's room seen from above:
--   { "arena", "oval" | "rect" | "water" | "narrow" }, { "wall" },
--   { "boss" | "friend", x, y }, { "tank" | "mob", x, y, icon or 0 }, { "grp", x, y, players },
--   { "floor", x, y, icon }, { "zone", x, y, rx, ry, "bad" | "good" | "water" | "ring" | "dark" }.
-- An icon on a tank or a mob is a target icon, a "floor" one a marker on the ground. A new
-- boss gets its plan here and its words in every TacticsText file (the test checks both).
ns.PLAN_W, ns.PLAN_H = 360, 236
ns.TACTIC_PLANS = {
    -- Hyjal Summit
    [249790] = { { "arena", "oval" }, { "boss", 180, 84 }, { "tank", 180, 56, 0 }, { "tank", 128, 96, 0 },
        { "mob", 110, 84, 0 }, { "mob", 104, 100, 0 }, { "mob", 118, 112, 0 }, { "grp", 180, 116, 4 },
        { "floor", 96, 170, 1 }, { "floor", 180, 186, 2 }, { "floor", 264, 170, 3 },
        { "grp", 96, 150, 3 }, { "grp", 180, 166, 3 }, { "grp", 264, 150, 3 } },
    [250076] = { { "arena", "oval" }, { "boss", 180, 86 }, { "tank", 180, 58, 0 }, { "floor", 180, 138, 1 },
        { "grp", 180, 120, 6 }, { "floor", 292, 150, 3 }, { "zone", 84, 92, 34, 22, "bad" }, { "floor", 104, 170, 2 } },
    [250081] = { { "arena", "oval" }, { "mob", 180, 60, 8 }, { "mob", 110, 130, 7 }, { "mob", 250, 130, 6 },
        { "tank", 180, 84, 0 }, { "tank", 134, 118, 0 }, { "tank", 226, 118, 0 }, { "mob", 64, 178, 0 },
        { "mob", 52, 166, 0 }, { "grp", 180, 176, 7 } },
    [257638] = { { "arena", "oval" }, { "boss", 150, 90 }, { "tank", 150, 62, 0 }, { "zone", 286, 100, 40, 30, "bad" },
        { "mob", 286, 96, 7 }, { "tank", 266, 112, 0 }, { "floor", 286, 60, 1 }, { "grp", 96, 150, 3 },
        { "grp", 150, 172, 3 }, { "grp", 204, 150, 3 }, { "grp", 120, 196, 2 }, { "grp", 190, 198, 2 } },
    [250070] = { { "arena", "water" }, { "zone", 180, 112, 84, 58, "ring" }, { "boss", 180, 112 },
        { "tank", 180, 86, 1 }, { "grp", 196, 128, 3 }, { "mob", 214, 90, 7 }, { "mob", 60, 120, 6 },
        { "tank", 82, 108, 0 }, { "grp", 120, 196, 4 }, { "grp", 244, 196, 4 } },
    [250075] = { { "arena", "oval" }, { "boss", 170, 96 }, { "tank", 170, 68, 0 }, { "zone", 170, 134, 30, 14, "bad" },
        { "zone", 300, 150, 44, 36, "water" }, { "floor", 296, 148, 4 }, { "mob", 84, 150, 7 },
        { "tank", 106, 138, 0 }, { "grp", 196, 160, 6 } },
    [250077] = { { "arena", "oval" }, { "boss", 180, 104 }, { "tank", 180, 76, 0 }, { "grp", 150, 150, 5 },
        { "mob", 52, 70, 0 }, { "mob", 318, 84, 0 }, { "floor", 270, 184, 1 } },
    [249787] = { { "arena", "oval" }, { "boss", 180, 84 }, { "tank", 180, 56, 0 }, { "floor", 180, 146, 1 },
        { "grp", 180, 128, 6 }, { "floor", 58, 150, 5 }, { "floor", 312, 138, 3 },
        { "zone", 272, 44, 30, 16, "good" }, { "floor", 272, 44, 4 } },
    [253861] = { { "arena", "oval" }, { "friend", 180, 70 }, { "mob", 76, 96, 4 }, { "tank", 98, 86, 0 },
        { "mob", 284, 96, 5 }, { "tank", 262, 86, 0 }, { "mob", 150, 128, 7 }, { "mob", 210, 128, 6 },
        { "tank", 180, 150, 0 }, { "zone", 180, 204, 90, 14, "water" } },
    [250074] = { { "arena", "oval" }, { "zone", 180, 118, 150, 92, "ring" }, { "boss", 180, 96 },
        { "tank", 180, 68, 0 }, { "floor", 180, 128, 1 }, { "grp", 152, 112, 3 }, { "grp", 210, 116, 3 } },
    [250082] = { { "arena", "rect" }, { "mob", 70, 60, 1 }, { "tank", 94, 52, 0 }, { "zone", 292, 66, 52, 40, "bad" },
        { "mob", 292, 62, 5 }, { "tank", 268, 52, 0 }, { "mob", 70, 176, 4 }, { "tank", 94, 166, 0 },
        { "mob", 250, 180, 7 }, { "tank", 226, 170, 0 }, { "grp", 150, 118, 7 } },
    [250078] = { { "arena", "oval" }, { "boss", 180, 80 }, { "tank", 180, 52, 0 }, { "mob", 120, 104, 7 },
        { "floor", 70, 160, 1 }, { "floor", 140, 190, 2 }, { "floor", 220, 190, 3 }, { "floor", 290, 160, 4 },
        { "grp", 70, 140, 3 }, { "grp", 140, 170, 3 }, { "grp", 220, 170, 3 }, { "grp", 290, 140, 3 } },
    [256409] = { { "arena", "oval" }, { "floor", 180, 36, 1 }, { "tank", 180, 60, 0 }, { "boss", 180, 92 },
        { "zone", 110, 108, 26, 16, "good" }, { "zone", 238, 132, 24, 14, "good" }, { "floor", 96, 176, 2 },
        { "floor", 264, 186, 3 }, { "grp", 96, 156, 5 }, { "grp", 264, 166, 5 }, { "mob", 180, 198, 0 } },
    -- The Barrow Deeps
    [259867] = { { "arena", "oval" }, { "zone", 180, 118, 30, 20, "bad" }, { "floor", 180, 34, 1 },
        { "floor", 300, 150, 2 }, { "floor", 60, 150, 3 }, { "boss", 180, 66 }, { "tank", 204, 62, 0 },
        { "grp", 130, 176, 3 }, { "grp", 230, 180, 3 } },
    [259904] = { { "arena", "oval" }, { "boss", 180, 112 }, { "tank", 180, 84, 0 }, { "mob", 84, 74, 8 },
        { "mob", 276, 74, 7 }, { "mob", 84, 170, 6 }, { "mob", 276, 170, 5 }, { "grp", 180, 176, 4 } },
    [259902] = { { "arena", "oval" }, { "zone", 180, 112, 80, 56, "ring" }, { "mob", 180, 104, 7 },
        { "tank", 206, 96, 0 }, { "mob", 258, 100, 5 }, { "grp", 72, 186, 3 }, { "grp", 292, 186, 3 } },
    [259866] = { { "arena", "oval" }, { "boss", 180, 96 }, { "tank", 180, 68, 0 }, { "zone", 76, 150, 26, 16, "good" },
        { "floor", 76, 146, 1 }, { "zone", 180, 190, 26, 16, "good" }, { "floor", 180, 186, 2 },
        { "zone", 284, 150, 26, 16, "good" }, { "floor", 284, 146, 3 }, { "grp", 128, 130, 3 }, { "grp", 232, 130, 3 } },
    [259907] = { { "arena", "oval" }, { "wall" }, { "floor", 160, 50, 1 }, { "tank", 180, 52, 0 },
        { "boss", 180, 92 }, { "grp", 180, 140, 6 } },
    -- Onyxia's Lair
    [10184] = { { "zone", 22, 118, 26, 34, "dark" }, { "zone", 338, 118, 26, 34, "dark" }, { "arena", "narrow" },
        { "wall" }, { "tank", 58, 118, 0 }, { "tank", 180, 44, 0 }, { "boss", 180, 82 },
        { "zone", 180, 136, 40, 22, "bad" }, { "floor", 96, 96, 1 }, { "grp", 96, 76, 5 },
        { "floor", 264, 96, 2 }, { "grp", 264, 76, 5 } },
}

-- The words of a boss: the client's language, a missing part from English.
local function words(npc)
    local own = ns.TacticsTextL and ns.TacticsTextL[npc]
    local en = ns.TacticsText and ns.TacticsText[npc]
    if not en then return nil end
    if not own then return en end
    return setmetatable({}, { __index = function(_, k)
        local v = own[k]
        if v == nil or v == "" then return en[k] end
        return v
    end }), en
end

-- The marks of a plan in the order they stand in it: the floor markers and the target icons.
function ns.PlanMarks(plan)
    local floor, target, seenF, seenT = {}, {}, {}, {}
    for _, p in ipairs(plan or {}) do
        local kind = p[1]
        if kind == "floor" and not seenF[p[4]] then
            seenF[p[4]] = true
            floor[#floor + 1] = p[4]
        elseif (kind == "mob" or kind == "tank") and (p[4] or 0) > 0 and not seenT[p[4]] then
            seenT[p[4]] = true
            target[#target + 1] = p[4]
        end
    end
    return floor, target
end

-- Everything the page shows for a boss, or nil when nobody wrote its fight down yet.
function ns.Tactic(npc)
    local plan = ns.TACTIC_PLANS[npc]
    local w, en = words(npc)
    if not (plan and w) then return nil end
    en = en or w
    local out = { npc = npc, plan = plan, why = w.why, all = w.all, tank = w.tank, heal = w.heal,
                  chat = w.chat, marks = {} }
    local floor, target = ns.PlanMarks(plan)
    local wf, wt, ef, et = w.floor or {}, w.target or {}, en.floor or {}, en.target or {}
    for _, i in ipairs(target) do
        out.marks[#out.marks + 1] = { kind = "target", icon = i, text = wt[i] or et[i] or ns.MarkName(i) }
    end
    for _, i in ipairs(floor) do
        out.marks[#out.marks + 1] = { kind = "floor", icon = i, text = wf[i] or ef[i] or ns.MarkName(i) }
    end
    return out
end

-- The bosses of a raid in the journal's order (no rares), each with whether it has a tactic.
function ns.TacticBosses(key)
    local out = {}
    for i, b in ipairs((data().boss or {})[key] or {}) do
        if (b[7] or 0) == 0 then
            out[#out + 1] = { npc = b[1], name = b[2], n = i, has = ns.TACTIC_PLANS[b[1]] ~= nil
                and ns.TacticsText ~= nil and ns.TacticsText[b[1]] ~= nil,
                display = ns.DisplayOf and ns.DisplayOf(b) or 0 }
        end
    end
    return out
end

-- The player's role, for the section shown first: "tank", "heal", "dps" or nil when the game
-- does not say (then the sections stand in their usual order).
function ns.TacticRole()
    local role
    if UnitGroupRolesAssigned then
        local ok, r = pcall(UnitGroupRolesAssigned, "player")
        if ok and type(r) == "string" and not ns.Game.Secret(r) then role = r end
    end
    if (not role or role == "NONE") and GetSpecialization and GetSpecializationRole then
        local ok, r = pcall(function() return GetSpecializationRole(GetSpecialization()) end)
        if ok and type(r) == "string" then role = r end
    end
    if role == "TANK" then return "tank" end
    if role == "HEALER" then return "heal" end
    if role == "DAMAGER" then return "dps" end
    return nil
end

-- A chat line holds 255 bytes: a longer text goes out in pieces cut after a sentence, else
-- after a comma or a word, never inside a character.
ns.CHAT_MAX = 255
local BREAKS = { ". ", "。", "! ", "！", "; ", "；", ", ", "，", " " }
function ns.ChatPieces(text, max)
    max = max or ns.CHAT_MAX
    local out = {}
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    while #text > max do
        local cut
        for _, mark in ipairs(BREAKS) do
            local from, best = 1, nil
            while true do
                local s, e = text:find(mark, from, true)
                if not s or e > max then break end
                best, from = e, e + 1
            end
            if best and best > max / 3 then cut = best; break end
        end
        if not cut then
            cut = max
            -- back to the start of a character (a UTF-8 tail byte is 10xxxxxx)
            while cut > 1 do
                local b = text:byte(cut + 1)
                if not b or b < 128 or b >= 192 then break end
                cut = cut - 1
            end
        end
        out[#out + 1] = (text:sub(1, cut):gsub("%s+$", ""))
        text = text:sub(cut + 1):gsub("^%s+", "")
    end
    if text ~= "" then out[#out + 1] = text end
    return out
end

-- The lines a post sends. "tactic": the boss and its short tactic, which never names a marker
-- (a raid may play without them). "marks": every icon with what it is for, as the chat's own
-- icon codes.
function ns.TacticLines(npc, kind, name)
    local t = ns.Tactic(npc)
    if not t then return {} end
    name = name or ""
    local head = name ~= "" and (name .. ": ") or ""
    if kind == "marks" then
        local parts = {}
        for _, m in ipairs(t.marks) do
            parts[#parts + 1] = ("{rt%d} %s"):format(m.icon, m.kind == "floor" and L.TAC_CHAT_FLOOR:format(m.text) or m.text)
        end
        if #parts == 0 then return {} end
        local lines, line = {}, head
        for i, p in ipairs(parts) do
            local add = (line == head or line == "") and p or ("; " .. p)
            if #line + #add > ns.CHAT_MAX and line ~= "" and line ~= head then
                lines[#lines + 1] = line
                line = p
            else
                line = line .. add
            end
            if i == #parts then lines[#lines + 1] = line end
        end
        local out = {}
        for _, l in ipairs(lines) do
            for _, piece in ipairs(ns.ChatPieces(l)) do out[#out + 1] = piece end
        end
        return out
    end
    return ns.ChatPieces(head .. (t.chat or ""))
end

-- Where a post goes: the raid (as a raid warning when the player asked for it and may send
-- one), else the party; nil outside a group.
function ns.TacticChannel()
    if IsInRaid and IsInRaid() then
        if ns.Get("tacWarn") and ((UnitIsGroupLeader and UnitIsGroupLeader("player"))
            or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) then
            return "RAID_WARNING"
        end
        return "RAID"
    end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

local function send(text, channel)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        return pcall(C_ChatInfo.SendChatMessage, text, channel)
    elseif SendChatMessage then
        return pcall(SendChatMessage, text, channel)
    end
    return false
end

-- Posts a boss's tactic or its marks to the group, only from the player's click. Returns true,
-- or false and why: "group" (not in one), "combat" (the game restricts chat from addons in a
-- fight, so we do not try), "again" (the same post a moment ago), "none", "refused".
ns.POST_GAP = 5
local lastPost = {}
function ns.PostTactic(npc, kind, name)
    kind = kind == "marks" and "marks" or "tactic"
    if ns.paused then return false, "none" end
    local lines = ns.TacticLines(npc, kind, name)
    if #lines == 0 then return false, "none" end
    local channel = ns.TacticChannel()
    if not channel then return false, "group" end
    if InCombatLockdown and InCombatLockdown() then return false, "combat" end
    local now = (GetTime and GetTime()) or time()
    local key = npc .. kind
    if lastPost[key] and now - lastPost[key] < ns.POST_GAP then return false, "again" end
    for _, line in ipairs(lines) do
        if not send(line, channel) then return false, "refused" end
    end
    lastPost[key] = now
    return true, channel
end

-- What a secure button needs to set a mark from the player's click: a target icon goes on the
-- player's target, a floor marker is put where the player clicks next.
function ns.MarkAction(kind, icon)
    if kind == "floor" then
        return { type = "worldmarker", marker = ns.WORLD_MARKER[icon], action = "set" }
    end
    return { type = "raidtarget", marker = icon, action = "set", unit = "target" }
end
