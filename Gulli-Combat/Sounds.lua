-- The sounds: which one an event plays, if any. Each event is a setting that names a sound ("" is
-- silence): one of ns.SOUNDS, or "own:<file>", a file the player put into the folder ns.OWN_SOUNDS.
-- Effects the game hides from an addon play through the game itself (Auras.lua), the rest here.

local _, ns = ...

ns.OWN_SOUNDS = "Interface\\AddOns\\Gulli-Combat-Sounds\\"
-- key -> sound file id of the game (the ids are stable, their paths are not)
ns.SOUNDS = { alarm1 = 567436, alarm3 = 567458, warning = 567397, ready = 567478, level = 569593 }
ns.SOUND_ORDER = { "", "alarm1", "alarm3", "warning", "ready", "level" }
ns.SOUND_EVENTS = { "soundProc", "soundDrop", "soundNext", "soundCard", "soundMiss", "soundThreat", "soundTank" }

-- What to hand the game: { soundFileID } or { soundFileName }, nil for silence.
function ns.SoundOf(event)
    local v = ns.db and ns.db[event]
    if type(v) ~= "string" or v == "" then return nil end
    local own = v:match("^own:([%w_%-%. ]+)$")
    if own then return { soundFileName = ns.OWN_SOUNDS .. own } end
    return ns.SOUNDS[v] and { soundFileID = ns.SOUNDS[v] } or nil
end
function ns.Play(s)
    if s and PlaySoundFile then PlaySoundFile(s.soundFileID or s.soundFileName, "Master") end
end
-- Plays the sound of an event, at most once in `gap` seconds.
local last = {}
function ns.PlayEvent(event, gap)
    local s = ns.SoundOf(event)
    if not s or ns.paused then return end
    local now = ns.Now()
    if last[event] and now - last[event] < (gap or 0.5) then return end
    last[event] = now
    ns.Play(s)
end
function ns.MendSounds(db)
    for _, key in ipairs(ns.SOUND_EVENTS) do
        local v = db[key]
        if v ~= "" and not ns.SOUNDS[v] and not (type(v) == "string" and v:match("^own:[%w_%-%. ]+$")) then db[key] = "" end
    end
end
