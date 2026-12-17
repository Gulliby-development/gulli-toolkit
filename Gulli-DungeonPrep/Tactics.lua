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
    [249790] = { { "arena", "oval" }, { "boss", 180, 84 }, { "floor", 208, 80, 8 }, { "tank", 180, 56, 0 }, { "tank", 128, 96, 0 },
        { "mob", 110, 84, 0 }, { "mob", 104, 100, 0 }, { "mob", 118, 112, 0 }, { "grp", 180, 116, 4 },
        { "floor", 96, 170, 1 }, { "floor", 180, 186, 2 }, { "floor", 264, 170, 3 },
        { "grp", 96, 150, 3 }, { "grp", 180, 166, 3 }, { "grp", 264, 150, 3 } },
    [250076] = { { "arena", "oval" }, { "boss", 180, 86 }, { "tank", 180, 58, 0 }, { "floor", 180, 138, 1 },
        { "grp", 180, 120, 6 }, { "zone", 84, 92, 34, 22, "bad" }, { "floor", 104, 170, 2 },
        { "zone", 290, 150, 26, 16, "good" }, { "floor", 290, 150, 3 } },
    [250081] = { { "arena", "oval" }, { "mob", 180, 60, 8 }, { "mob", 110, 130, 7 }, { "mob", 250, 130, 6 },
        { "tank", 180, 84, 0 }, { "tank", 134, 118, 0 }, { "tank", 226, 118, 0 }, { "mob", 64, 178, 0 },
        { "mob", 52, 166, 0 }, { "grp", 180, 176, 7 } },
    [257638] = { { "arena", "oval" }, { "boss", 150, 90 }, { "floor", 122, 88, 8 }, { "tank", 150, 62, 0 }, { "zone", 286, 100, 40, 30, "bad" },
        { "mob", 286, 96, 7 }, { "tank", 266, 112, 0 }, { "floor", 286, 60, 1 }, { "grp", 96, 150, 3 },
        { "grp", 150, 172, 3 }, { "grp", 204, 150, 3 }, { "grp", 120, 196, 2 }, { "grp", 190, 198, 2 } },
    [250070] = { { "arena", "water" }, { "zone", 180, 112, 84, 58, "ring" }, { "boss", 180, 112 }, { "floor", 150, 116, 8 },
        { "tank", 180, 86, 1 }, { "grp", 196, 128, 3 }, { "mob", 214, 90, 7 }, { "mob", 60, 120, 6 },
        { "tank", 82, 108, 0 }, { "grp", 120, 196, 4 }, { "grp", 244, 196, 4 },
        { "floor", 180, 46, 2 }, { "floor", 276, 112, 3 }, { "floor", 180, 178, 4 }, { "floor", 96, 140, 5 } },
    [250075] = { { "arena", "oval" }, { "boss", 170, 96 }, { "floor", 198, 92, 8 }, { "tank", 170, 68, 0 }, { "zone", 170, 134, 30, 14, "bad" },
        { "zone", 300, 150, 44, 36, "water" }, { "floor", 296, 148, 4 }, { "mob", 84, 150, 7 },
        { "tank", 106, 138, 0 }, { "grp", 196, 160, 6 } },
    [250077] = { { "arena", "oval" }, { "boss", 180, 104 }, { "floor", 208, 100, 8 }, { "tank", 180, 76, 0 }, { "grp", 150, 150, 5 },
        { "mob", 52, 70, 0 }, { "mob", 318, 84, 0 }, { "floor", 270, 184, 1 } },
    [249787] = { { "arena", "oval" }, { "boss", 180, 84 }, { "floor", 208, 80, 8 }, { "tank", 180, 56, 0 }, { "floor", 180, 146, 1 },
        { "grp", 180, 128, 6 }, { "floor", 58, 150, 5 }, { "floor", 312, 138, 3 },
        { "zone", 272, 44, 30, 16, "good" }, { "floor", 272, 44, 4 }, { "floor", 70, 52, 2 } },
    [253861] = { { "arena", "oval" }, { "friend", 180, 70 }, { "mob", 76, 96, 4 }, { "tank", 98, 86, 0 },
        { "mob", 284, 96, 5 }, { "tank", 262, 86, 0 }, { "mob", 150, 128, 7 }, { "mob", 210, 128, 6 },
        { "tank", 180, 150, 0 }, { "zone", 180, 204, 90, 14, "water" } },
    [250074] = { { "arena", "oval" }, { "zone", 180, 118, 150, 92, "ring" }, { "boss", 180, 96 }, { "floor", 214, 84, 8 },
        { "tank", 180, 68, 0 }, { "floor", 180, 128, 1 }, { "grp", 152, 112, 3 }, { "grp", 210, 116, 3 } },
    [250082] = { { "arena", "rect" }, { "mob", 70, 60, 1 }, { "tank", 94, 52, 0 }, { "zone", 292, 66, 52, 40, "bad" },
        { "mob", 292, 62, 5 }, { "tank", 268, 52, 0 }, { "mob", 70, 176, 4 }, { "tank", 94, 166, 0 },
        { "mob", 250, 180, 7 }, { "tank", 226, 170, 0 }, { "grp", 150, 118, 7 } },
    [250078] = { { "arena", "oval" }, { "boss", 180, 80 }, { "floor", 208, 76, 8 }, { "tank", 180, 52, 0 }, { "mob", 120, 104, 7 },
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
    [259866] = { { "arena", "oval" }, { "boss", 180, 96 }, { "floor", 208, 90, 8 }, { "tank", 180, 68, 0 }, { "zone", 76, 150, 26, 16, "good" },
        { "floor", 76, 146, 1 }, { "zone", 180, 190, 26, 16, "good" }, { "floor", 180, 186, 2 },
        { "zone", 284, 150, 26, 16, "good" }, { "floor", 284, 146, 3 }, { "grp", 128, 130, 3 }, { "grp", 232, 130, 3 } },
    [259907] = { { "arena", "oval" }, { "wall" }, { "floor", 160, 50, 1 }, { "tank", 180, 52, 0 },
        { "boss", 180, 92 }, { "grp", 180, 140, 6 } },
    -- The Barrow Deeps prison: our own plans, read from logs (no guide yet)
    [259911] = { { "arena", "oval" }, { "boss", 180, 112 }, { "tank", 180, 56, 0 }, { "tank", 150, 64, 0 },
        { "grp", 180, 84, 3 }, { "grp", 100, 172, 3 }, { "grp", 260, 172, 3 },
        { "zone", 100, 100, 22, 14, "bad" }, { "zone", 260, 100, 22, 14, "bad" } },
    [259905] = { { "arena", "oval" }, { "mob", 110, 96, 8 }, { "tank", 110, 68, 0 }, { "mob", 250, 96, 7 },
        { "tank", 250, 68, 0 }, { "grp", 180, 150, 6 }, { "zone", 70, 196, 24, 14, "bad" }, { "floor", 70, 196, 1 },
        { "zone", 290, 196, 24, 14, "bad" }, { "floor", 290, 196, 2 } },
    [278397] = { { "arena", "oval" }, { "boss", 180, 96 }, { "tank", 180, 68, 0 }, { "tank", 150, 76, 0 },
        { "mob", 60, 64, 0 }, { "mob", 300, 64, 0 }, { "mob", 236, 128, 8 }, { "grp", 100, 176, 3 },
        { "grp", 260, 176, 3 }, { "zone", 140, 150, 16, 10, "bad" } },
    [259913] = { { "arena", "oval" }, { "boss", 180, 64 }, { "floor", 208, 60, 8 }, { "tank", 180, 92, 0 },
        { "grp", 180, 140, 6 }, { "floor", 56, 196, 1 }, { "zone", 300, 196, 26, 16, "bad" }, { "floor", 300, 196, 2 },
        { "mob", 84, 110, 7 }, { "tank", 72, 124, 0 }, { "mob", 276, 110, 6 } },
    -- Onyxia's Lair
    [10184] = { { "zone", 22, 118, 26, 34, "dark" }, { "zone", 338, 118, 26, 34, "dark" }, { "arena", "narrow" },
        { "wall" }, { "tank", 58, 118, 0 }, { "tank", 180, 44, 0 }, { "boss", 180, 82 }, { "floor", 212, 84, 8 },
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
    local out = { npc = npc, plan = plan, why = w.why, how = w.how, all = w.all, tank = w.tank, heal = w.heal,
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
                display = ns.DisplayOf and ns.DisplayOf(b) or 0, wing = b[10] or "" }
        end
    end
    return out
end

-- The rows of the Tactics boss list: the bosses under the raid's parts, as the Bosses page has
-- them ({ head = text } before each part), or the plain list for a raid of one part.
function ns.TacticItems(key)
    local list = ns.TacticBosses(key)
    local first, parts
    for _, b in ipairs(list) do
        first = first or b.wing
        if b.wing ~= first then parts = true end
    end
    if not parts then return list end
    local out, wing = {}
    for _, b in ipairs(list) do
        if b.wing ~= wing then
            wing = b.wing
            out[#out + 1] = { head = wing ~= "" and (ns.L["WING_" .. wing] or wing) or ns.L.TAB_BOSSES }
        end
        out[#out + 1] = b
    end
    return out
end

-- The boss the Tactics tab opens on: the Bosses page's boss when the player picked another one
-- there since the tab last showed (`seen`), else the one chosen here, else the first with a tactic.
function ns.TacticPick(key, seen)
    local list = ns.TacticBosses(key)
    local by, first = {}, nil
    for _, b in ipairs(list) do
        by[b.npc] = b
        if b.has and not first then first = b end
    end
    local journal = ns.boss and (by[ns.boss] or by[ns.BossMain and ns.BossMain(ns.boss) or 0])
    if journal and (ns.boss ~= seen or not by[ns.tacBoss or 0]) then return journal end
    return by[ns.tacBoss or 0] or first or list[1]
end

-- A boss chosen on the Tactics tab is the Bosses page's boss too, so the tabs stay on one boss.
function ns.SetTacticBoss(npc)
    ns.tacBoss = npc
    ns.boss, ns.modelBoss = npc, npc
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

-- The raid tracker's short notes of a boss (TacticsNotes.lua, owner's request of 2026-12-13:
-- written for the tracker, to read at a glance, not cut from the long tactic): { npc, main,
-- all = { lines }, role, mine = { lines of that role } } in the client's language, each part
-- falling back to English; nil for a boss nobody wrote notes for.
ns.NOTE_ROLES = { "tank", "heal", "dps" }
function ns.TacticNote(npc, role)
    local en = ns.TacticsNotes and ns.TacticsNotes[npc]
    if type(en) ~= "table" then return nil end
    local own = ns.TacticsNotesL and ns.TacticsNotesL[npc]
    if type(own) ~= "table" then own = en end
    local function part(k, list)
        local v = own[k]
        if list and (type(v) ~= "table" or #v == 0) then v = en[k] end
        if not list and (type(v) ~= "string" or v == "") then v = en[k] end
        return v
    end
    local known
    for _, r in ipairs(ns.NOTE_ROLES) do if r == role then known = r end end
    return { npc = npc, main = part("main") or "", all = part("all", true) or {}, role = known,
             mine = known and part(known, true) or {} }
end

-- The role the tracker's notes are for: the player's pick of this session (a click on the
-- role's chip, memory only), else the game's role, else damage.
function ns.NoteRole()
    return ns.noteRole or ns.TacticRole() or "dps"
end
function ns.StepNoteRole()
    local now, at = ns.NoteRole(), 1
    for i, r in ipairs(ns.NOTE_ROLES) do if r == now then at = i end end
    ns.noteRole = ns.NOTE_ROLES[at % #ns.NOTE_ROLES + 1]
    return ns.noteRole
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
    if kind == "groups" then return ns.AssignLines(npc, name) end
    local out = ns.ChatPieces(head .. (t.chat or ""))
    -- in a group the tactic ends with who stands where, by name
    if kind == "tactic" and ns.AssignLines then
        for _, l in ipairs(ns.AssignLines(npc, "")) do out[#out + 1] = l end
    end
    return out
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
    return ns.Game.Chat(text, channel) and true or false
end

-- Posts a boss's tactic or its marks to the group, only from the player's click. Returns true,
-- or false and why: "group" (not in one), "combat" (the game restricts chat from addons in a
-- fight, so we do not try), "again" (the same post a moment ago), "none", "refused".
ns.POST_GAP = 5
local lastPost = {}
function ns.PostTactic(npc, kind, name)
    kind = (kind == "marks" or kind == "groups") and kind or "tactic"
    if ns.paused then return false, "none" end
    local lines = ns.TacticLines(npc, kind, name)
    if #lines == 0 then return false, "none" end
    local channel = ns.TacticChannel()
    if not channel then return false, "group" end
    if (InCombatLockdown and InCombatLockdown()) or ns.Game.ChatLocked() then return false, "combat" end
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

-- Readable words (owner's request of 2026-12-11) ---------------------------------------------------
-- The names of what a boss does, as the texts of every language write them (English): "a" an
-- ability of the boss or its helpers, "d" a debuff on players. The page shows them apart from
-- the plain words, and with the game's own spell tooltip where ns.TACTIC_SPELL_ID has the spell.
local A, DB = "a", "d"
ns.TACTIC_SPELLS = {
    ["Abyssal Shield"] = A, ["Arcane Wrath"] = A, ["Astral Bulwark"] = A, ["Aura of Fear"] = A,
    ["Barkskin"] = A, ["Bellowing Roar"] = A, ["Berserk"] = A, ["Blizzard"] = A, ["Boiling Scream"] = A,
    ["Breath of Decay"] = A, ["Chain Lightning"] = A, ["Charged Shot"] = A, ["Collapsing Stars"] = A,
    ["Crystal Breaker"] = A, ["Crystallize"] = A, ["Curative Spores"] = A, ["Cyclone"] = A,
    ["Deep Breath"] = A, ["Dreadful Pierce"] = A, ["Dreamfall"] = A, ["Elune's Grace"] = A,
    ["Emerald Lightning"] = A, ["Flame Breath"] = A, ["Flame Nova"] = A, ["Furious Smash"] = A,
    ["Geode Pulse"] = A, ["Gruesome Wail"] = A, ["Heaven's Wrath"] = DB, ["Howling Wind"] = A,
    ["Hurricane"] = A, ["Hydraulic Press"] = A, ["Lightning Aura"] = A, ["Lunar Cascade"] = A,
    ["Lunar Fire"] = A, ["Lunar Rage"] = A, ["Maul"] = A, ["Merciless Flood"] = A, ["Metamorphosis"] = A,
    ["Mournful Blow"] = A, ["Multi-Shot"] = A, ["Phasic Rend"] = A, ["Piercing Wail"] = A,
    ["Prismatic Aegis"] = A, ["Putrefaction"] = A, ["Rain of Arrows"] = A, ["Ricochet"] = A,
    ["Rootbound Agony"] = A, ["Shriek"] = A, ["Singularity"] = A, ["Snowlder Toss"] = A,
    ["Stalagmite Upheaval"] = A, ["Starfall"] = A, ["Storm Leap"] = A, ["Thorns Aura"] = A,
    ["Tranquility"] = A, ["Umbral Fire"] = A, ["Unstable Dream"] = A, ["Violent Swell"] = A,
    ["Wild Slash"] = A, ["Writhing Agony"] = A, ["Wild Form"] = A, ["Fireball"] = A, ["Cleave"] = A,
    ["Arcane Bloom"] = DB, ["Biting Chill"] = DB, ["Bloom"] = DB, ["Crushing Embrace"] = DB,
    ["Curse of the Mountain"] = DB, ["Dire Laceration"] = DB, ["Dreadful Screech"] = DB, ["Enfeeble"] = DB,
    ["Entangling Roots"] = DB, ["Faerie Fire"] = DB, ["Fel Kindling"] = DB, ["Lunar Mark"] = DB,
    ["Malady"] = DB, ["Malignancy"] = DB, ["Mass Insect Swarm"] = DB, ["Moonfire"] = DB, ["Mycosis"] = DB,
    ["Pierce Armor"] = DB, ["Power Overwhelming"] = DB, ["Reeking Miasma"] = DB, ["Rime Slam"] = A,
    ["Rotting Breath"] = DB, ["Ruination"] = DB, ["Ruinous Blight"] = DB, ["Serrated Barb"] = DB,
    ["Shrouding Bolt"] = DB, ["Soul Rip"] = DB, ["Spore-Scarred"] = DB, ["Tortured Mind"] = DB,
    ["Umbral Mark"] = DB, ["Unstable Amethyst"] = DB, ["Vicious Bite"] = DB, ["Wither"] = DB,
    -- named only where the page says how each ability comes (the `how` part)
    ["Force of Nature"] = A, ["Putrid Strike"] = A, ["Spore Explosion"] = A, ["Chaos Brand"] = A,
    ["Glaive"] = A, ["Time-Lost Arrow"] = A, ["Boulder Toss"] = A, ["Avalanche Wave"] = A,
    ["Beseech the Mists"] = A, ["Renewing Fog"] = A, ["Rotting Spit"] = A, ["Unstable Possession"] = A,
    ["Haunt"] = A, ["Soul Tether"] = A, ["Shadow Vent"] = A, ["Lucent Beam"] = A,
    ["Freezing Arrow"] = A, ["Freezing Trap"] = A, ["Burning Blade"] = A, ["Enrage"] = A,
    ["Frigid Squall"] = A, ["Summon Totem"] = A, ["Summon Tears"] = A, ["Wing Buffet"] = A,
    ["Tail Sweep"] = A, ["Knock Away"] = A, ["Lava Eruption"] = A, ["Blast Nova"] = A,
    ["Cosmic Wrath"] = A, ["Fixate"] = A,
    ["Unnerving Mist"] = A, ["Chaotic Attack"] = A, ["Soul Vigor"] = A, ["Kindling Flame"] = A,
    ["Furious Assault"] = A, ["Totemic Resurgence"] = A, ["Coiled Gallows"] = A,
    ["Amethyst Attunement"] = A, ["Amethyst Expulsion"] = A,
    ["Fel Fire"] = DB, ["Rupture"] = DB, ["Rake"] = DB, ["Rip"] = DB, ["Crushing Brambles"] = DB,
    ["Bitter Cold"] = DB, ["Crushing Waters"] = DB, ["Fel Drenched"] = DB, ["Jagged Wounds"] = DB,
    -- The Barrow Deeps prison
    ["Arcane Orb"] = A, ["Inexorable Advance"] = A, ["Overflowing Mana"] = A, ["Arcane Cascade"] = A,
    ["Astral Presence"] = A, ["Time Stop"] = A, ["Ravish"] = A, ["Passion Nova"] = A,
    ["Wicked Discharge"] = A, ["Forceful Kick"] = A, ["Blink"] = A, ["Fan of Knives"] = A,
    ["Enveloping Shadows"] = A, ["Shadow Barrage"] = A, ["Shadow Pool"] = A, ["Avatar of Vengeance"] = A,
    ["Shadow Sphere"] = A, ["Assimilate"] = A, ["Infernal Slash"] = A, ["Marks of the Legion"] = A,
    ["Rain of Chaos"] = A, ["Nether Tear"] = A, ["Phase Explosion"] = A, ["Fel Infusion"] = A,
    ["Hellfire"] = A, ["Might of the Legion"] = A, ["Cave In"] = A, ["Fiery Remains"] = A,
    ["Arcane Vulnerability"] = DB, ["Runic Tempest"] = DB, ["Out With a Bang"] = DB,
    ["Primal Attraction"] = DB, ["Love Crazed"] = DB, ["Shadow Strike"] = DB, ["Deepening Shadows"] = DB,
    ["Mark of the Raven"] = DB, ["Mark of Doom"] = DB, ["Mark of Chaos"] = DB,
}
-- boss -> name -> spell id, since two bosses may use one name for two spells. Only ids a log
-- names: the enemy casts, the raid's damage taken and the players' debuffs of our Warcraft Logs
-- kills (design notes of 2026-12-11); a name without an id is shown apart all the same, only
-- without the game's tooltip. ns.TACTIC_SPELL_ID is for a name that is one spell everywhere.
ns.TACTIC_SPELL_ID = {}
ns.TACTIC_SPELL_BOSS = {
    [249790] = { -- Bandalar
        ["Entangling Roots"] = 1250381, ["Heaven's Wrath"] = 1250387, ["Thorns Aura"] = 1330887,
        ["Wild Slash"] = 1250494,
        ["Force of Nature"] = 1250316,
    },
    [250076] = { -- Ancient of Decay
        ["Mycosis"] = 1258971, ["Putrefaction"] = 1258974, ["Rotting Breath"] = 1258572,
        ["Spore-Scarred"] = 1258753,
        ["Putrid Strike"] = 1258277, ["Spore Explosion"] = 1315458,
    },
    [250081] = { -- Time-Lost Battalion
        ["Arcane Bloom"] = 1291383, ["Bloom"] = 1288559, ["Curse of the Mountain"] = 1313152,
        ["Fel Kindling"] = 1290729, ["Metamorphosis"] = 1291019, ["Phasic Rend"] = 1291146,
        ["Prismatic Aegis"] = 1291148,
        ["Avalanche Wave"] = 1291107, ["Boulder Toss"] = 1291084, ["Chaos Brand"] = 1290793,
        ["Fel Fire"] = 1313148, ["Time-Lost Arrow"] = 1294122, ["Chaotic Attack"] = 1294592,
    },
    [257638] = { -- Sylvestris Dusksong
        ["Charged Shot"] = 1272771, ["Elune's Grace"] = 1272804, ["Lightning Aura"] = 1307007,
        ["Rain of Arrows"] = 1272606, ["Ricochet"] = 1272758, ["Ruination"] = 1272973,
        ["Storm Leap"] = 1272962,
        ["Rupture"] = 1272982,
    },
    [250070] = { -- Old Gloomlurker
        ["Gruesome Wail"] = 1271848, ["Mournful Blow"] = 1306438, ["Writhing Agony"] = 1271868,
        ["Beseech the Mists"] = 1315307, ["Renewing Fog"] = 1289927,
    },
    [250075] = { -- Gharalis the Abyssal
        ["Boiling Scream"] = 1263086, ["Piercing Wail"] = 1287735, ["Reeking Miasma"] = 1298627,
        ["Vicious Bite"] = 1263129,
        ["Rotting Spit"] = 1263738, ["Unstable Possession"] = 1287664,
    },
    [250077] = { -- Kathris the Haunted
        ["Aura of Fear"] = 1294620, ["Malady"] = 1270427, ["Shriek"] = 1269546,
        ["Shrouding Bolt"] = 1269404, ["Soul Rip"] = 1269555, ["Tortured Mind"] = 1289435,
        ["Haunt"] = 1269872, ["Shadow Vent"] = 1289433, ["Soul Tether"] = 1270498,
    },
    [249787] = { -- Anara Chillwind
        ["Astral Bulwark"] = 1271632, ["Collapsing Stars"] = 1271414, ["Lunar Cascade"] = 1288388,
        ["Lunar Fire"] = 1270650, ["Lunar Mark"] = 1271351, ["Singularity"] = 1293989,
        ["Starfall"] = 1286114, ["Umbral Fire"] = 1270651, ["Umbral Mark"] = 1271352,
    },
    [253861] = { -- Elder Minderel
        ["Berserk"] = 1331089, ["Bloom"] = 1288559, ["Crystallize"] = 1293889, ["Cyclone"] = 1289916,
        ["Enfeeble"] = 1288558, ["Faerie Fire"] = 1288561, ["Lunar Rage"] = 1306794,
        ["Moonfire"] = 1331079, ["Wither"] = 1288560,
        ["Lucent Beam"] = 1300821,
    },
    [250074] = { -- Tracker Stillwind
        ["Biting Chill"] = 1289375, ["Howling Wind"] = 1285990, ["Multi-Shot"] = 1293958,
        ["Pierce Armor"] = 1288908, ["Serrated Barb"] = 1287976,
        ["Burning Blade"] = 1294269, ["Enrage"] = 1288972, ["Freezing Arrow"] = 1288850,
        ["Freezing Trap"] = 1294444,
    },
    [250082] = { -- Council of Thorns
        ["Arcane Wrath"] = 1280471, ["Barkskin"] = 1289128, ["Bloom"] = 1288559, ["Enfeeble"] = 1288558,
        ["Hurricane"] = 1289129, ["Mass Insect Swarm"] = 1289133, ["Maul"] = 1289144,
        ["Moonfire"] = 1280468, ["Tranquility"] = 1280634,
        ["Force of Nature"] = 1281765, ["Rake"] = 1289140, ["Rip"] = 1289141,
    },
    [250078] = { -- Nythus the Dreambound
        ["Breath of Decay"] = 1315237, ["Crushing Embrace"] = 1334278, ["Emerald Lightning"] = 1270262,
        ["Rootbound Agony"] = 1270257, ["Unstable Dream"] = 1270643,
        ["Crushing Brambles"] = 1271000,
    },
    [256409] = { -- The Wild King
        ["Chain Lightning"] = 1269904, ["Dire Laceration"] = 1269603, ["Dreadful Screech"] = 1269585,
        ["Dreamfall"] = 1269045, ["Malignancy"] = 1269624, ["Wild Form"] = 1269150,
        ["Cosmic Wrath"] = 1270178, ["Fixate"] = 1327369,
    },
    [259867] = { -- Chillhowl
        ["Blizzard"] = 1311628, ["Furious Smash"] = 1304936, ["Rime Slam"] = 1302623,
        ["Snowlder Toss"] = 1302770, ["Stalagmite Upheaval"] = 1302987,
        ["Bitter Cold"] = 1302609, ["Frigid Squall"] = 1302882,
    },
    [259904] = { -- Elder Tangleclaw
        ["Chain Lightning"] = 1302131, ["Flame Nova"] = 1298920,
        ["Crushing Waters"] = 1301177, ["Summon Totem"] = 1298801,
    },
    [259902] = { -- Khalith the Dreadspinner
        ["Curative Spores"] = 1295371, ["Dreadful Pierce"] = 1292327, ["Ruinous Blight"] = 1292328,
        ["Fixate"] = 1308207,
    },
    [259866] = { -- Well of Sorrow
        ["Hydraulic Press"] = 1293599, ["Merciless Flood"] = 1293569, ["Power Overwhelming"] = 1293537,
        ["Violent Swell"] = 1293604,
        ["Fel Drenched"] = 1311670, ["Summon Tears"] = 1293400,
    },
    [259907] = { -- Amethrax
        ["Crystal Breaker"] = 1322304, ["Geode Pulse"] = 1305867, ["Unstable Amethyst"] = 1306262,
        ["Jagged Wounds"] = 1303673,
    },
    [259911] = { -- Del'lynar Songwood
        ["Arcane Orb"] = 1295752,
        ["Arcane Vulnerability"] = 1298674,
        ["Runic Tempest"] = 1295651,
        ["Inexorable Advance"] = 1296945,
        ["Overflowing Mana"] = 1297904,
        ["Arcane Cascade"] = 1295641,
        ["Astral Presence"] = 1297871,
        ["Time Stop"] = 1297966,
    },
    [259905] = { -- Ravus and Darlissa
        ["Ravish"] = 1292465,
        ["Passion Nova"] = 1293180,
        ["Out With a Bang"] = 1292397,
        ["Wicked Discharge"] = 1292412,
        ["Primal Attraction"] = 1292375,
    },
    [278397] = { -- Sonya Darkhallow
        ["Forceful Kick"] = 1292753,
        ["Shadow Strike"] = 1292387,
        ["Blink"] = 1292467,
        ["Fan of Knives"] = 1292396,
        ["Enveloping Shadows"] = 1292989,
        ["Deepening Shadows"] = 1293002,
        ["Shadow Barrage"] = 1305053,
        ["Shadow Pool"] = 1305343,
        ["Mark of the Raven"] = 1308908,
        ["Avatar of Vengeance"] = 1292836,
        ["Shadow Sphere"] = 1292604,
        ["Assimilate"] = 1292832,
    },
    [259913] = { -- Umbrinoth
        ["Infernal Slash"] = 1295687,
        ["Marks of the Legion"] = 1296016,
        ["Mark of Doom"] = 1295704,
        ["Mark of Chaos"] = 1295767,
        ["Hellfire"] = 1295874,
        ["Rain of Chaos"] = 1295719,
        ["Nether Tear"] = 1295984,
        ["Phase Explosion"] = 1296425,
        ["Fel Infusion"] = 1296695,
        ["Might of the Legion"] = 1295981,
        ["Cave In"] = 1295983,
        ["Fiery Remains"] = 1308537,
    },
    [10184] = { -- Onyxia
        ["Bellowing Roar"] = 22686, ["Cleave"] = 19983, ["Deep Breath"] = 1297517, ["Fireball"] = 18392,
        ["Flame Breath"] = 18435,
        ["Blast Nova"] = 1298428, ["Knock Away"] = 19633, ["Lava Eruption"] = 1297431,
        ["Tail Sweep"] = 15847, ["Wing Buffet"] = 18500,
    },
}
ns.TACTIC_INK = { a = "ffffb45a", d = "ffd29bff", lead = "ffffd100" }

function ns.TacticSpellId(name, npc)
    local own = npc and ns.TACTIC_SPELL_BOSS[npc]
    return own and own[name] or ns.TACTIC_SPELL_ID[name]
end

-- the names longest first, so "Arcane Bloom" is found before "Bloom"
local spellNames
local function names()
    if spellNames then return spellNames end
    spellNames = {}
    for name in pairs(ns.TACTIC_SPELLS) do spellNames[#spellNames + 1] = name end
    table.sort(spellNames, function(a, b)
        if #a ~= #b then return #a > #b end
        return a < b
    end)
    return spellNames
end

-- A text cut into its sentences: after ". ", "! ", "? " and after the Chinese full stop.
function ns.TacticSentences(text)
    local out = {}
    if type(text) ~= "string" or text == "" then return out end
    local s = text:gsub("\227\128\130", "\227\128\130\1"):gsub("([%.!%?]) +", "%1\1")
    for piece in s:gmatch("[^\1]+") do
        piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
        if piece ~= "" then out[#out + 1] = piece end
    end
    return out
end

-- The spells a piece of text names, in order: { from, to, name, kind }, never one inside
-- another and never a part of a longer word.
function ns.TacticSpellsIn(text)
    local found, taken = {}, {}
    for _, name in ipairs(names()) do
        local from = 1
        while true do
            local a, b = text:find(name, from, true)
            if not a then break end
            local before = a > 1 and text:sub(a - 1, a - 1) or " "
            local after = text:sub(b + 1, b + 1)
            local free = not before:find("[%a]") and not after:find("[%a]")
            for i = a, b do if taken[i] then free = false end end
            if free then
                for i = a, b do taken[i] = true end
                found[#found + 1] = { a, b, name, ns.TACTIC_SPELLS[name] }
            end
            from = b + 1
        end
    end
    table.sort(found, function(x, y) return x[1] < y[1] end)
    return found
end

-- One sentence as the page shows it: each spell in its colour, as a link (`links` gets what
-- the link is, for the tooltip) and with its icon when the game knows the spell; a short
-- lead before a colon ("Phase 1:", "Soul Rip on you:") stands out when it names no spell.
function ns.TacticMarkup(sentence, npc, links)
    local function mark(part)
        local out, at, n = {}, 1, 0
        for _, f in ipairs(ns.TacticSpellsIn(part)) do
            n = n + 1
            out[#out + 1] = part:sub(at, f[1] - 1)
            local id = ns.TacticSpellId(f[3], npc)
            local icon = ""
            if id and C_Spell and C_Spell.GetSpellTexture then
                local ok, tex = pcall(C_Spell.GetSpellTexture, id)
                if ok and tex and not ns.Game.Secret(tex) then
                    icon = "|T" .. tostring(tex) .. ":14:14:0:0:64:64:5:59:5:59|t "
                end
            end
            local ref = ""
            if links then
                links[#links + 1] = { name = f[3], kind = f[4], id = id }
                ref = "|Hgdjtac:" .. #links .. "|h"
            end
            out[#out + 1] = icon .. "|c" .. ns.TACTIC_INK[f[4]] .. ref .. f[3] .. (ref ~= "" and "|h" or "") .. "|r"
            at = f[2] + 1
        end
        out[#out + 1] = part:sub(at)
        return table.concat(out), n
    end
    -- the lead: up to the first colon, when it is short
    local stop, len = sentence:find(": ", 1, true), 2
    if not stop then stop, len = sentence:find("\239\188\154", 1, true), 3 end
    if stop and stop > 1 and stop <= 48 and stop + len <= #sentence then
        local lead, n = mark(sentence:sub(1, stop - 1))
        local rest = mark(sentence:sub(stop))
        if n == 0 then lead = "|c" .. ns.TACTIC_INK.lead .. lead .. "|r" end
        return lead .. rest
    end
    return (mark(sentence))
end

-- The parts of a role are folded but for the player's own role, until the player says else.
function ns.TacticOpen(k)
    local saved = ns.db and ns.db.tacOpen
    if type(saved) == "table" and type(saved[k]) == "boolean" then return saved[k] end
    -- how each ability comes is what a player looks up first: open until the player folds it
    if k == "how" then return true end
    return ns.TacticRole() == k
end
function ns.SetTacticOpen(k, on)
    if not ns.db then return end
    if type(ns.db.tacOpen) ~= "table" then ns.db.tacOpen = {} end
    ns.db.tacOpen[k] = on and true or false
end
