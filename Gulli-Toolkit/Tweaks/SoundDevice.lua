-- Sound follows the device: when the computer's default audio device changes (headphones
-- plugged in, another device picked in the system), the game keeps playing on the old one
-- until its sound restarts. This tweak restarts the game's sound system then, as the game's
-- own Audio options do. Only while the game sends its sound to the system default device
-- (Sound_OutputDriverIndex 0) and the sound is on.
--
-- The game tells no "default device changed". Two signs do: VOICE_CHAT_OUTPUT_DEVICES_UPDATED
-- (the voice service sees the system switch its default; its first answer after login is only
-- a baseline) and SOUND_DEVICE_UPDATE with a changed list of the game's sound drivers (a device
-- added or taken away). Events come in bursts: one look a moment after the last one, and the
-- events of our own restart are let go.

local _, ns = ...

local KEY = "soundDevice"
local SD = {}
ns.SoundDevice = SD
SD.WAIT = 1        -- seconds after the last device event before a look
SD.QUIET = 3       -- seconds after a restart whose device events are our own
SD.EVENTS = { "SOUND_DEVICE_UPDATE", "VOICE_CHAT_OUTPUT_DEVICES_UPDATED" }

local frame
local state = { voice = false, drivers = nil, quiet = 0, seq = 0, sawVoice = false, sawDriver = false }
SD.state = state

local function now() return (GetTime and GetTime()) or 0 end

local function cvar(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    return get and get(name) or nil
end

-- Does the voice service list output devices yet (it connects a while after login)?
function SD.VoiceReady()
    local V = C_VoiceChat
    if not (V and V.GetAvailableOutputDevices) then return false end
    local ok, list = pcall(V.GetAvailableOutputDevices)
    return ok and type(list) == "table" and #list > 0
end

-- The game's sound drivers as one text, which changes when a device comes or goes; nil
-- when the client cannot tell.
function SD.Drivers()
    if not (Sound_GameSystem_GetNumOutputDrivers and Sound_GameSystem_GetOutputDriverNameByIndex) then return nil end
    local ok, n = pcall(Sound_GameSystem_GetNumOutputDrivers)
    if not ok or type(n) ~= "number" or n <= 0 then return nil end
    local names = {}
    for i = 0, n - 1 do
        local got, name = pcall(Sound_GameSystem_GetOutputDriverNameByIndex, i)
        names[#names + 1] = (got and type(name) == "string") and name or ""
    end
    return table.concat(names, "\n")
end

-- The game plays on the system default device with its sound on: only then a restart helps.
function SD.Follows()
    if cvar("Sound_EnableAllSound") == "0" then return false end
    return (tonumber(cvar("Sound_OutputDriverIndex") or "0") or 0) == 0
end

function SD.Baseline()
    state.voice = SD.VoiceReady()
    state.drivers = SD.Drivers()
end

-- Restarts the game's sound (after a fight, when one runs). True when it did or will.
function SD.Restart()
    if not Sound_GameSystem_RestartSoundSystem or not SD.Follows() then return false end
    local function go()
        if not ns.TweakOn(KEY) or not SD.Follows() then return end
        pcall(Sound_GameSystem_RestartSoundSystem)
        state.quiet = now() + SD.QUIET
        state.restarts = (state.restarts or 0) + 1
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(ns.L.TW_SOUNDDEVICE_DONE) end
    end
    local S = ns.Skin
    if S and S.AfterCombat then S.AfterCombat("soundDevice", go) else go() end
    return true
end

-- A look once the events settled: what changed since the baseline.
function SD.Check()
    local voice, driver = state.sawVoice, state.sawDriver
    state.sawVoice, state.sawDriver = false, false
    if not ns.TweakOn(KEY) then return false end
    local was = state.voice
    state.voice = SD.VoiceReady()
    local list = SD.Drivers()
    local changed = driver and state.drivers ~= nil and list ~= nil and list ~= state.drivers
    state.drivers = list or state.drivers
    if changed or (voice and was and state.voice) then return SD.Restart() end
    return false
end

function SD.OnEvent(_, event)
    if now() < state.quiet then return end
    if event == "SOUND_DEVICE_UPDATE" then state.sawDriver = true else state.sawVoice = true end
    state.seq = state.seq + 1
    local seq = state.seq
    if C_Timer and C_Timer.After then
        C_Timer.After(SD.WAIT, function() if seq == state.seq then SD.Check() end end)
    else
        SD.Check()
    end
end

ns.AddTweak({
    key = KEY, group = "ui", icon = "Interface\\Icons\\INV_Misc_Bell_01",
    enable = function()
        frame = frame or CreateFrame("Frame")
        frame:SetScript("OnEvent", SD.OnEvent)
        for _, e in ipairs(SD.EVENTS) do ns.TweakListen(frame, e) end
        SD.Baseline() -- never a restart at the start
    end,
    disable = function()
        if frame then frame:UnregisterAllEvents() end
        state.seq, state.sawVoice, state.sawDriver = state.seq + 1, false, false
    end,
})
