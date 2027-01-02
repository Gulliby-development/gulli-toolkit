-- What an item or a potion gave the player for a while: procs of weapons, enchants and dungeon sets,
-- combat potions, and a priest's Fear Ward on you. One row, drawn by the game (an aura container that
-- shows only the effects that are up), so it is right in a fight too. It shows until the effect ends,
-- also outside a fight. The ids are from HIVE Combat (MIT, Copyright (c) 2026 HIVE Guild).

local _, ns = ...

local P = { ICON = 34, MANY = 5 }
ns.ItemProcs = P

-- Switch -> buff ids on the player.
ns.ITEM_BUFFS = {
    gearProcs = {
        20007, -- Holy Strength (Crusader)
        1299796, -- Insight
        1248808, 1323377, 1323392, 1323400, 1323410, 1323418, 1323419, -- Revelation, one per class
        17152, -- Destiny
        16916, -- Strength of the Champion (Arcanite Champion)
        16551, -- Felstriker
        16601, -- Fist of Shahram
        16560, -- Flame Wrath
        22640, -- Eskhandar's Rage
        1308843, -- Hexcalibur
        22850, -- Sanctuary (Quel'Serrar)
        27499, -- Crusader's Wrath (Lightforge, Soulforge)
        27775, -- The Furious Storm (The Elements, The Five Thunders)
        27779, -- Divine Protection (Devout, Virtuous)
        27784, 1302707, -- Nature's Bounty, Wild Heart (Wildheart, Feralheart)
        23060, -- Battle Squawk
    },
    potions = {
        1251919, 1251922, 1251923, 1251924, 1251931, 1251932, -- Spellblasting
        1251933, 1251935, 1251936, 1251937, 1251938, 1251940, -- Frenzy
        1251942, 1251944, 1251945, 1251946, 1251947, 1251948, -- Mender's
        1251986, 17528, 6615, 24364, 3169, 11359, 2379, 4941, 17540, 11350, -- Venomous Blood, Mighty Rage, ...
    },
    fearWard = { 6346 },
}
function P.Ids()
    local out = {}
    for _, key in ipairs({ "gearProcs", "potions", "fearWard" }) do
        if ns.db[key] then for _, id in ipairs(ns.ITEM_BUFFS[key]) do out[#out + 1] = id end end
    end
    return out
end

ns.Frame{ key = "items", at = { "CENTER", "CENTER", 0, -8 }, size = { P.MANY * P.ICON + (P.MANY - 1) * 4, P.ICON }, quiet = true,
    there = function() return true end,
    view = function(sample) return { sample = sample } end,
    relay = function(f)
        if not f then return end
        local ids = ns.Shown("items") and not ns.paused and P.Ids() or {}
        ns.Auras.Watch(f.cell, #ids > 0 and { ids = ids, unit = "player", filter = "HELPFUL", size = P.ICON, many = P.MANY } or nil)
    end,
    build = function(f)
        f.cell = CreateFrame("Frame", nil, f)
        f.cell:SetAllPoints()
        f.pics = {}
        for i, id in ipairs({ 20007, 1251940 }) do
            f.pics[i] = CreateFrame("Frame", nil, f)
            ns.Skin.HudIcon(f.pics[i], P.ICON)
            f.pics[i]:SetPoint("LEFT", (i - 1) * (P.ICON + 4), 0)
            f.pics[i]:SetIcon(ns.SpellIconOf(id))
        end
    end,
    paint = function(f, v)
        for _, b in ipairs(f.pics) do b:SetShown(v.sample and true or false) end
    end }
