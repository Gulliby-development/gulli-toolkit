-- Run from the repository root: lua5.1 tests/groupbuffs/test.lua
local W = dofile("tests/groupbuffs/wow.lua")
local failed, count = 0, 0

local function test(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if ok then
        io.write("ok   ", name, "\n")
    else
        failed = failed + 1
        io.write("FAIL ", name, "\n     ", tostring(err), "\n")
    end
end

local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- "spell@unit" for each entry, in order.
local function show(plan)
    local t = {}
    for _, e in ipairs(plan) do t[#t + 1] = e.spell .. "@" .. e.unit end
    return table.concat(t, ",")
end

local PRIEST = { [1243] = true, [21562] = true, [14752] = true, [976] = true, [588] = true }

local function party(extra)
    local units = {
        player = { name = "Me", class = "PRIEST", auras = {} },
        party1 = { name = "Tank", class = "WARRIOR", auras = {}, role = "TANK", inGroup = true },
        party2 = { name = "Mage", class = "MAGE", auras = {}, inGroup = true },
        party3 = { name = "Rogue", class = "ROGUE", auras = {}, inGroup = true },
    }
    for k, v in pairs(extra or {}) do units[k] = v end
    return units
end

test("solo priest: your own buffs, in the class order; unknown and default-off ones are left out", function()
    Fake { known = { [1243] = true, [588] = true, [976] = true }, units = { player = { name = "Me", class = "PRIEST", auras = {} } } }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Inner Fire@player")
end)

test("a buff known only by a higher rank counts for every class", function()
    Fake { known = { [1244] = true }, units = { player = { name = "Me", class = "PRIEST", auras = {} } } }
    eq(show(Load().Plan()), "Power Word: Fortitude@player", "priest rank 2")
    Fake { known = { [5232] = true }, units = { player = { name = "Me", class = "DRUID", auras = {} } } }
    eq(show(Load().Plan()), "Mark of the Wild@player", "druid rank 2")
    Fake { known = { [19834] = true }, units = { player = { name = "Me", class = "PALADIN", auras = {} } } }
    eq(show(Load().Plan()), "Blessing of Might@player", "paladin rank 2")
end)

test("racial self buffs: Touch of Weakness by any known rank, only on you", function()
    Fake { known = { [588] = true, [19262] = true }, db = { groupMin = 0 }, units = party() }
    local ns = Load()
    eq(show(ns.Plan()), "Inner Fire@player,Touch of Weakness@player")
    W.units.player.auras["Touch of Weakness"] = 600
    eq(show(ns.Plan()), "Inner Fire@player")
    local keys = {}
    for _, f in ipairs(ns.Families()) do keys[#keys + 1] = f.key end
    eq(table.concat(keys, ","), "innerfire,touch", "Shadowguard is not known, so it is left out")
end)

test("you first, then the party; no Spirit for classes without mana; self buffs only on you", function()
    Fake { known = PRIEST, db = { groupMin = 0 }, units = party() }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Divine Spirit@player,Inner Fire@player,"
        .. "Power Word: Fortitude@party1,Power Word: Fortitude@party2,Divine Spirit@party2,"
        .. "Power Word: Fortitude@party3")
end)

test("a buff that is there is skipped; one running low comes back", function()
    local units = party()
    units.player.auras = { ["Power Word: Fortitude"] = 1500, ["Inner Fire"] = 0, ["Divine Spirit"] = 30 }
    units.party1.auras = { ["Prayer of Fortitude"] = 40 }
    units.party2.auras = { ["Power Word: Fortitude"] = 1000, ["Divine Spirit"] = 1000 }
    units.party3.auras = { ["Power Word: Fortitude"] = 1000 }
    Fake { known = PRIEST, units = units, db = { low = 60 } }
    local ns = Load()
    eq(show(ns.Plan()), "Divine Spirit@player,Power Word: Fortitude@party1")
    ns.DB().low = 0
    eq(show(ns.Plan()), "", "only when gone")
end)

test("the group spell replaces single casts when enough need it, cast on you", function()
    Fake { known = PRIEST, units = party(), db = { groupMin = 3 } }
    local ns = Load()
    local plan = ns.Plan()
    eq(show(plan), "Prayer of Fortitude@player,Divine Spirit@player,Inner Fire@player,Divine Spirit@party2")
    eq(plan[1].group, true)
    eq(plan[1].covers, 4)
end)

test("no group spell without its reagent, below the threshold, or when not learned", function()
    Fake { known = PRIEST, units = party(), db = { groupMin = 3 }, unusable = { ["Prayer of Fortitude"] = true } }
    local ns = Load()
    eq(ns.Plan()[1].spell, "Power Word: Fortitude", "no reagent")
    Fake { known = PRIEST, units = party(), db = { groupMin = 5 } }
    ns = Load()
    eq(ns.Plan()[1].spell, "Power Word: Fortitude", "threshold")
    Fake { known = { [1243] = true }, units = party(), db = { groupMin = 2 } }
    ns = Load()
    eq(ns.Plan()[1].spell, "Power Word: Fortitude", "not learned")
end)

test("a group buff another player gave counts, also when you cannot cast it", function()
    -- Prayer of Fortitude rank 2 (from another priest) on everybody; you know only the single spell.
    local units = party()
    for _, x in pairs(units) do x.auras = { ["Prayer of Fortitude"] = 3000 } end
    Fake { known = { [1243] = true, [14752] = true }, units = units, db = { groupMin = 3 } }
    local ns = Load()
    eq(show(ns.Plan()), "Divine Spirit@player,Divine Spirit@party2", "no Fortitude for anybody")
    -- Gift of the Wild and Arcane Brilliance count the same way for a druid and a mage.
    for _, x in pairs(units) do x.auras = { ["Gift of the Wild"] = 3000, ["Arcane Brilliance"] = 3000 } end
    Fake { class = "DRUID", known = { [1126] = true }, units = units, db = { groupMin = 3 } }
    eq(show(Load().Plan()), "", "druid")
    Fake { class = "MAGE", known = { [1459] = true }, units = units, db = { groupMin = 3 } }
    eq(show(Load().Plan()), "", "mage")
end)

test("a group buff hidden by the game is asked for by name too", function()
    local units = party()
    for _, x in pairs(units) do x.auras = { ["Prayer of Fortitude"] = 3000 }; x.hidden = true end
    Fake { known = { [1243] = true }, units = units, byName = true, db = { groupMin = 3 } }
    eq(show(Load().Plan()), "")
end)

test("a higher rank of the group spell is enough to cast it; one group cast, no single ones", function()
    Fake { known = { [1243] = true, [21564] = true }, units = party(), db = { groupMin = 3 } }
    local ns = Load()
    local plan = ns.Plan()
    eq(show(plan), "Prayer of Fortitude@player")
    eq(plan[1].id, 21564)
    eq(plan[1].covers, 4)
end)

test("group casts go before every single cast", function()
    local units = party()
    units.player.auras = { ["Power Word: Fortitude"] = 3000 }
    Fake { known = PRIEST, units = units, db = { groupMin = 3 } }
    local plan = Load().Plan()
    eq(plan[1].spell, "Prayer of Fortitude")
    eq(plan[1].covers, 3)
    eq(show(plan), "Prayer of Fortitude@party1,Divine Spirit@player,Inner Fire@player,Divine Spirit@party2")
end)

test("dead and offline members are skipped, those out of range go to the second list", function()
    local units = party()
    units.party1.dead = true
    units.party2.offline = true
    units.party3.far = true
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    local plan, far = ns.Plan()
    eq(show(plan), "Power Word: Fortitude@player")
    eq(show(far), "Power Word: Fortitude@party3")
    eq(show(ns.CombatList(plan, far)), "Power Word: Fortitude@player,Power Word: Fortitude@party3")
end)

test("an aura the game refuses with an error counts as hidden, not as the whole unit", function()
    local units = party()
    units.party1.auras = { ["Some Secret Buff"] = 0 }
    units.party1.refuse = { ["Some Secret Buff"] = true }
    units.party2.auras = { ["Power Word: Fortitude"] = 600 }
    units.party2.refuse = { ["Power Word: Fortitude"] = true }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, byName = true }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@party1,Power Word: Fortitude@party3",
        "party1 misses it, party2 has it, both read past the refused aura")
end)

test("a unit whose buffs the game hides is left alone", function()
    local units = party()
    units.party1.hidden = true
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@party2,Power Word: Fortitude@party3")
end)

test("one hidden buff does not hide the rest: the missing buff is still offered", function()
    local units = party()
    units.party1.auras = { ["Some Secret Buff"] = 0 }
    units.party1.secret = { ["Some Secret Buff"] = true }
    units.party2.auras = { ["Power Word: Fortitude"] = 600 }
    units.party2.secret = { ["Power Word: Fortitude"] = true }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, byName = true }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@party1,Power Word: Fortitude@party3",
        "party1 misses it, party2 has it hidden")
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@party3",
        "without a by-name lookup both are left alone")
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, byName = true }
    ns = Load()
    W.combat = true
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@party3",
        "in a fight a hidden unit with nothing found is left alone")
    W.combat = false
end)

test("the pull of a boss: auras the game leaves out are never taken as missing", function()
    local units = party()
    for _, k in ipairs({ "player", "party1", "party2", "party3" }) do
        units[k].auras = { ["Power Word: Fortitude"] = 1800 }
    end
    units.party3.auras = {}
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, byName = true }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@party3", "before the pull only the rogue misses it")
    -- The pull: the game hides auras before the lockdown and the list comes back empty.
    W.aurasSecret = true
    W.byNameDrops = true
    local plan, far = ns.Plan()
    eq(#plan + #far, 0, "no false alarm while the game hides every aura")
    eq(ns.info.hidden, 4, "everyone is left alone, counted as hidden")
    -- By name the game still answers: the ones who have it count, the rest are left alone.
    W.byNameDrops = false
    plan, far = ns.Plan()
    eq(#plan + #far, 0, "a miss by name proves nothing while auras are hidden")
    -- The bar at the pull: PLAYER_REGEN_DISABLED comes before the lockdown.
    Fire("PLAYER_LOGIN")
    W.aurasSecret = false
    ns.Refresh()
    W.aurasSecret, W.byNameDrops = true, true
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(GulliGroupBuffsButton.attrs["gb-count"], 0, "the key's list holds no one by mistake")
    W.combat, W.aurasSecret, W.byNameDrops = false, false, false
    -- An ordinary fight (the game hides nothing): an empty list is still an empty list.
    W.combat = true
    eq(show(ns.Plan()), "Power Word: Fortitude@party3", "a trash fight still offers the missing buff")
    W.combat = false
    -- A client without C_Secrets takes every fight as hiding auras.
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, byName = true, noSecrets = true }
    ns = Load()
    W.combat = true
    eq(show(ns.Plan()), "", "without C_Secrets a fight never says a buff is missing on an empty list")
    W.combat = false
end)

test("in a raid the group spell is counted over the whole raid (it reaches everyone on Forever)", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = {} } }
    local raid = {}
    for i = 1, 7 do
        local unit = "raid" .. i
        local group = i <= 4 and 1 or 2
        if i == 1 then units[unit] = units.player
        else units[unit] = { name = "R" .. i, class = "WARRIOR", auras = {}, inGroup = true } end
        raid[i] = { name = "R" .. i, group = group }
    end
    Fake { known = { [1243] = true, [21562] = true }, units = units, raid = raid, db = { groupMin = 4 } }
    local ns = Load()
    local plan = ns.Plan()
    eq(show(plan), "Prayer of Fortitude@player", "one cast for both raid groups")
    eq(plan[1].covers, 7)
    -- Below the threshold over the whole raid: single casts.
    ns.DB().groupMin = 8
    eq(#ns.Plan(), 7)
end)

test("thorns go on tanks, or on you when there is no tank", function()
    local units = party()
    units.player.class = "DRUID"
    Fake { known = { [467] = true }, units = units }
    local ns = Load()
    eq(show(ns.Plan()), "Thorns@party1")
    units.party1.role = nil
    eq(show(ns.Plan()), "Thorns@player")
    ns.DB().thorns = "all"
    eq(#ns.Plan(), 4)
end)

test("blessings follow role, then class; a Greater Blessing counts", function()
    local units = party()
    units.player.class = "PALADIN"
    units.party3.auras = { ["Greater Blessing of Might"] = 900 }
    Fake { known = { [19740] = true, [19742] = true, [20217] = true }, units = units }
    local ns = Load()
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Kings@party1,Blessing of Wisdom@party2")
    ns.DB().bless.MAGE = "off"
    ns.DB().bless.TANK = "class"
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Might@party1")
end)

test("a Greater Blessing covers a class when enough of it need the same blessing", function()
    local units = { player = { name = "Me", class = "PALADIN", auras = { ["Blessing of Might"] = 600 } } }
    local raid = {}
    for i = 1, 6 do
        local unit = "raid" .. i
        if i == 1 then units[unit] = units.player
        else units[unit] = { name = "W" .. i, class = i <= 4 and "WARRIOR" or "MAGE", auras = {}, inGroup = true } end
        raid[i] = { name = i == 1 and "Me" or ("W" .. i), group = i <= 3 and 1 or 2 }
    end
    Fake { known = { [19740] = true, [25782] = true, [19742] = true, [25894] = true }, units = units, raid = raid,
           db = { groupMin = 3 } }
    local ns = Load()
    -- Three warriors over two parties need Might: one Greater cast; two mages stay single.
    eq(show(ns.Plan()), "Greater Blessing of Might@raid2,Blessing of Wisdom@raid5,Blessing of Wisdom@raid6")
    eq(ns.Plan()[1].covers, 3)
    -- A warrior tank gets another blessing by role: the two warriors left are too few.
    units.raid2.role = "TANK"
    ns.DB().bless.TANK = "wisdom"
    eq(show(ns.Plan()), "Blessing of Wisdom@raid2,Blessing of Might@raid3,Blessing of Might@raid4,"
        .. "Blessing of Wisdom@raid5,Blessing of Wisdom@raid6")
    -- Three more warriors: the class still gets its Greater Might, and the tank's own
    -- blessing goes after it as a single cast (it replaces the Greater on the tank).
    for i = 7, 8 do
        units["raid" .. i] = { name = "W" .. i, class = "WARRIOR", auras = {}, inGroup = true }
        raid[i] = { name = "W" .. i, group = 2 }
    end
    eq(show(ns.Plan()), "Greater Blessing of Might@raid3,Blessing of Wisdom@raid2,"
        .. "Blessing of Wisdom@raid5,Blessing of Wisdom@raid6")
    eq(ns.Plan()[1].covers, 4)
    units.raid7, units.raid8, raid[7], raid[8] = nil, nil, nil, nil
    -- Without the reagent the single casts stay and the bar says why.
    units.raid2.role = nil
    W.spec.unusable = { ["Greater Blessing of Might"] = true }
    local plan, far = ns.Plan()
    eq(plan[1].spell, "Blessing of Might")
    local keys = {}
    for _, st in ipairs(ns.Status(plan, far)) do keys[st[1]] = st[2] end
    eq(keys.ST_REAGENT, "Greater Blessing of Might")
end)

test("another paladin gave your blessing: your next one goes on that member", function()
    local units = party()
    units.player.class = "PALADIN"
    units.party2.class = "MAGE"
    units.party3.auras = { ["Blessing of Might"] = 900 }
    units.party3.from = { ["Blessing of Might"] = "party1" }
    units.party2.auras = { ["Blessing of Wisdom"] = 900, ["Blessing of Kings"] = 900 }
    units.party2.from = { ["Blessing of Wisdom"] = "party1", ["Blessing of Kings"] = "raid9" }
    Fake { known = { [19740] = true, [19742] = true, [20217] = true, [20911] = true }, units = units }
    local ns = Load()
    -- The rogue gets Kings; the mage has Kings and Wisdom already and Might is no caster's.
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Kings@party1,Blessing of Kings@party3")
    eq(ns.Plan()[3].instead, true)
    -- Your own Might there: nothing more.
    units.party3.from["Blessing of Might"] = "player"
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Kings@party1")
    -- One of yours already on it (Kings from you), the other paladin's Might stays: nothing.
    units.party3.from["Blessing of Might"] = "party1"
    units.party3.auras["Blessing of Kings"] = 900
    units.party3.from["Blessing of Kings"] = "player"
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Kings@party1")
    -- The game does not say who cast it: as before, counted as buffed.
    units.party3.auras = { ["Blessing of Might"] = 900 }
    units.party3.from = nil
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Kings@party1")
    -- A tank whose Kings came from another paladin: Might (warrior), never Wisdom.
    units.party1.auras = { ["Blessing of Kings"] = 900 }
    units.party1.from = { ["Blessing of Kings"] = "party2" }
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Might@party1")
    units.party1.auras["Blessing of Might"] = 900
    units.party1.from["Blessing of Might"] = "party2"
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Sanctuary@party1")
end)

test("a blessing you do not know is not asked for", function()
    local units = party()
    units.player.class = "PALADIN"
    Fake { known = { [19740] = true }, units = units }
    local ns = Load()
    eq(show(ns.Plan()), "Blessing of Might@player,Blessing of Might@party3")
end)

test("shaman: the chosen shield and a weapon imbue that is gone or running low", function()
    local units = { player = { name = "Me", class = "SHAMAN", auras = {} } }
    Fake { known = { [324] = true, [8024] = true }, units = units, db = { weapon = "flametongue" } }
    local ns = Load()
    eq(show(ns.Plan()), "Lightning Shield@player,Flametongue Weapon@player")
    Fake { known = { [324] = true, [8024] = true }, units = units, db = { weapon = "flametongue" }, weapon = 600 }
    ns = Load()
    eq(show(ns.Plan()), "Lightning Shield@player")
    Fake { known = { [324] = true, [8024] = true }, units = units, db = { weapon = "off" } }
    ns = Load()
    eq(show(ns.Plan()), "Lightning Shield@player", "weapon off")
end)

test("who it buffs: a friendly target outside the group, or nobody", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = { ["Power Word: Fortitude"] = 0 } },
                    target = { name = "Stranger", class = "HUNTER", auras = {} } }
    Fake { known = { [1243] = true }, units = units, db = { who = "target" } }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@target")
    ns.DB().who = "group"
    eq(show(ns.Plan()), "")
    units.player.auras = {}
    ns.DB().who = "off"
    eq(show(ns.Plan()), "")
end)

test("a friendly target outside the group is offered by default, also for older saves, until you pick Group", function()
    local function units()
        return { player = { name = "Me", class = "PRIEST", auras = { ["Power Word: Fortitude"] = 0 } },
                 target = { name = "Stranger", class = "HUNTER", auras = {} } }
    end
    Fake { known = { [1243] = true }, units = units() }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@target", "new save")
    Fake { known = { [1243] = true }, units = units(), db = { who = "group" } }
    ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@target", "old default moved once")
    ns.DB().who = "group"
    Fake { known = { [1243] = true }, units = units(), db = ns.DB() }
    ns = Load()
    eq(show(ns.Plan()), "", "a later pick of Group stays")
end)

test("other classes: Battle Shout, the best armor known, an aura, never a passive; Righteous Fury starts off", function()
    Fake { known = { [6673] = true }, units = { player = { name = "Me", class = "WARRIOR", auras = {} } } }
    local ns = Load()
    eq(show(ns.Plan()), "Battle Shout@player")
    -- WoW Forever keeps the ranks apart: a warrior with rank 2 does not know rank 1's id.
    Fake { known = { [5242] = true }, units = { player = { name = "Me", class = "WARRIOR", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "Battle Shout@player", "a higher rank known by name counts")
    Fake { known = {}, units = { player = { name = "Me", class = "WARRIOR", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "", "nothing known, nothing offered")
    Fake { known = { [1459] = true, [168] = true, [7302] = true }, units = { player = { name = "Me", class = "MAGE", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "Arcane Intellect@player,Ice Armor@player", "auto takes the last one known")
    ns.DB().magearmor = "frost"
    eq(show(ns.Plan()), "Arcane Intellect@player,Frost Armor@player")
    ns.DB().magearmor = "off"
    eq(show(ns.Plan()), "Arcane Intellect@player")
    Fake { known = { [687] = true, [706] = true }, units = { player = { name = "Me", class = "WARLOCK", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "Demon Armor@player")
    Fake { known = { [19740] = true, [465] = true, [25780] = true }, units = { player = { name = "Me", class = "PALADIN", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "Blessing of Might@player,Devotion Aura@player")
    ns.DB().watch.fury = true
    eq(show(ns.Plan()), "Blessing of Might@player,Devotion Aura@player,Righteous Fury@player")
    Fake { known = { [1126] = true, [16864] = true }, units = { player = { name = "Me", class = "DRUID", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "Mark of the Wild@player", "Omen of Clarity is passive in WoW Forever")
    ns.DB().watch.omen = true
    eq(show(ns.Plan()), "Mark of the Wild@player", "nor from an older save")
    Fake { known = { [1126] = true, [467] = true }, passive = { [1126] = true },
        units = { player = { name = "Me", class = "DRUID", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()):find("Mark of the Wild", 1, true), nil, "a buff the client calls passive is never offered")
    for class, list in pairs(ns.Buffs.CLASS) do
        for _, f in ipairs(list) do eq(f.id == 16864, false, class .. " lists a passive") end
    end
    Fake { known = { [13165] = true }, units = { player = { name = "Me", class = "HUNTER", auras = {} } } }
    ns = Load()
    eq(show(ns.Plan()), "", "no aspect until one is picked")
    ns.DB().aspect = "hawk"
    eq(show(ns.Plan()), "Aspect of the Hawk@player")
end)

test("a paladin aura or a shaman shield of the moment counts: never asked to swap it", function()
    local function pal(auras)
        return { player = { name = "Me", class = "PALADIN", auras = auras } }
    end
    Fake { known = { [465] = true, [7294] = true, [20218] = true }, units = pal({ ["Retribution Aura"] = 0 }) }
    local ns = Load()
    eq(show(ns.Plan()), "", "Retribution Aura on, Devotion picked")
    Fake { known = { [465] = true, [20218] = true }, units = pal({ ["Sanctity Aura"] = 0 }) }
    ns = Load()
    eq(show(ns.Plan()), "", "Sanctity Aura counts")
    Fake { known = { [465] = true, [7294] = true }, units = pal({}) }
    ns = Load()
    eq(show(ns.Plan()), "Devotion Aura@player", "no aura: the picked one")
    local sham = { player = { name = "Me", class = "SHAMAN", auras = { ["Water Shield"] = 0 } } }
    Fake { known = { [324] = true, [408510] = true }, units = sham }
    ns = Load()
    eq(show(ns.Plan()), "", "Water Shield on, Lightning picked")
end)

test("pets get the buffs for everyone, mana ones only with mana, and can be switched off", function()
    local units = party({
        pet = { name = "Imp", class = "WARLOCK", auras = {}, powerType = 0 },
        partypet2 = { name = "Wolf", class = "HUNTER", auras = {}, powerType = 2 },
    })
    Fake { known = { [1243] = true, [14752] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    local s = show(ns.Plan())
    assert(s:find("Power Word: Fortitude@pet", 1, true), s)
    assert(s:find("Divine Spirit@pet", 1, true), s)
    assert(s:find("Power Word: Fortitude@partypet2", 1, true), s)
    assert(not s:find("Divine Spirit@partypet2", 1, true), "no Spirit for a pet without mana")
    ns.DB().pets = false
    assert(not show(ns.Plan()):find("pet", 1, true), "pets off")
end)

test("a unit is skipped for a while after a cast on it fails, and the bar says why", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100 }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    units.player.auras = { ["Power Word: Fortitude"] = 0 }
    ns.Refresh()
    eq(main.attrs.unit, "party1")
    main.hooks.OnClick(main)
    Fire("UI_ERROR_MESSAGE", 50, "Target not in line of sight")
    ns.Refresh()
    eq(main.attrs.unit, "party2", "the tank is skipped")
    eq(ns.Status(ns.Plan())[1][1], "ST_SKIPPED")
    W.spec.time = 125
    ns.Refresh()
    eq(main.attrs.unit, "party1", "back after the wait")
end)

test("Camp Benefits with as much Stamina or more covers Fortitude; a weaker camp does not", function()
    local units = party()
    -- Rank 4 (2791) gives 32 Stamina; the camp gives 34.
    Fake { known = { [1243] = true, [2791] = true }, units = units, db = { groupMin = 0 },
           camp = { player = { "Gained the following camp benefits:", "First Aid Kit: Stamina increased by 34." } } }
    local ns = Load()
    units.player.auras = { ["Camp Benefits"] = 7200 }
    local plan = ns.Plan()
    assert(not show(plan):find("@player", 1, true), "covered on you: " .. show(plan))
    assert(show(plan):find("Power Word: Fortitude@party1", 1, true), "the others still need it")
    W.camp.player = { "First Aid Kit: Stamina increased by 20." }
    assert(show(ns.Plan()):find("Power Word: Fortitude@player", 1, true), "a weaker camp leaves the buff")
    W.camp.player = { "Sharpening Wheel: Strength increased by 11." }
    assert(show(ns.Plan()):find("Power Word: Fortitude@player", 1, true), "another stat")
end)

test("in a raid your own camp covers only you, never the others", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = { ["Camp Benefits"] = 7200 } } }
    local raid = {}
    for i = 1, 7 do
        local unit = "raid" .. i
        if i == 1 then units[unit] = units.player
        else units[unit] = { name = "R" .. i, class = i == 3 and "DRUID" or "WARRIOR", auras = {}, inGroup = true } end
        raid[i] = { name = i == 1 and "Me" or ("R" .. i), group = i <= 4 and 1 or 2 }
    end
    local stam = { "First Aid Kit: Stamina increased by 34." }
    Fake { known = { [1243] = true, [2791] = true }, units = units, raid = raid, db = { groupMin = 0 },
           camp = { player = stam, raid1 = stam } }
    local ns = Load()
    local plan = show(ns.Plan())
    assert(not plan:find("@player", 1, true) and not plan:find("@raid1,", 1, true), "covered on you: " .. plan)
    for i = 2, 7 do
        assert(plan:find("Power Word: Fortitude@raid" .. i, 1, true), "raid" .. i .. " still needs it: " .. plan)
    end
    local p, far = ns.Plan()
    local st = ns.Status(p, far)
    eq(st[1] and st[1][1], "ST_STRONGER", "/ggb status names the covered unit")
    units.raid4.hidden = true
    p, far = ns.Plan()
    local keys = {}
    for _, s in ipairs(ns.Status(p, far)) do keys[s[1]] = s[2] end
    eq(keys.ST_HIDDEN, 1, "a unit whose buffs the game hides is counted")
end)

test("a game check that fails or hides its answer on one member leaves the others offered", function()
    local units = party()
    units.party1.auras = { ["Camp Benefits"] = 7200 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100,
           camp = { party1 = { "First Aid Kit: Stamina increased by 1." } } }
    local ns = Load()
    -- party1: its camp tooltip raises an error; party2: range and death answers are secret.
    C_TooltipInfo.GetUnitBuffByAuraInstanceID = function(unit) error("tooltip of " .. unit) end
    local range, dead = C_Spell.IsSpellInRange, UnitIsDeadOrGhost
    C_Spell.IsSpellInRange = function(n, unit) if unit == "party2" then return W.SECRET end return range(n, unit) end
    UnitIsDeadOrGhost = function(unit) if unit == "party2" then return W.SECRET end return dead(unit) end
    UnitGroupRolesAssigned = function() error("roles") end
    local plan, far = ns.Plan()
    eq(show(plan), "Power Word: Fortitude@player,Power Word: Fortitude@party2,Power Word: Fortitude@party3")
    local keys = {}
    for _, st in ipairs(ns.Status(plan, far)) do keys[st[1]] = st[2] end
    eq(keys.ST_HIDDEN, 1, "the member the game would not answer for is counted")
    Fire("PLAYER_LOGIN")
    ns.Refresh()
    eq(GulliGroupBuffsButton.attrs.unit, "player", "the bar still shows")
    -- A hidden name is never joined into the caption.
    units.player.auras = { ["Power Word: Fortitude"] = 1800 }
    local name = UnitName
    UnitName = function(unit) if unit == "player" then return name(unit) end return W.SECRET end
    ns.Refresh()
    eq(GulliGroupBuffsButton.attrs.unit, "party2")
    W.combat = true
    Fire("PLAYER_REGEN_DISABLED")
    eq(GulliGroupBuffsButton.attrs["gb-unit1"], "party2")
end)

test("a target whose GUID and name are secret is never used as a table key", function()
    local units = party()
    units.target = { name = "Stranger", class = "WARRIOR", auras = {} }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100 }
    local ns = Load()
    local guid, name = UnitGUID, UnitName
    UnitGUID = function(unit) if unit == "target" then return W.SECRET end return guid(unit) end
    UnitName = function(unit) if unit == "target" then return W.SECRET end return name(unit) end
    ns.Skip("target"); ns.Bounced("target", "Power Word: Fortitude")
    eq(ns.Skipped("target"), false, "no key, so nothing is kept for it")
    eq(ns.IsBounced("target", "Power Word: Fortitude"), false)
    assert(show(ns.Plan()):find("Power Word: Fortitude@party1", 1, true))
end)

test("a bounce on you does not stop the buff on anyone else", function()
    local units = party()
    units.player.auras = { ["Camp Benefits"] = 7200 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100,
           camp = { player = { "First Aid Kit: Stamina increased by 1." } } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    ns.Refresh()
    eq(main.attrs.unit, "player")
    main.hooks.OnClick(main)
    Fire("UI_ERROR_MESSAGE", 50, "A more powerful spell is already active")
    eq(show(ns.Plan()), "Power Word: Fortitude@party1,Power Word: Fortitude@party2,Power Word: Fortitude@party3")
end)

test("a buff the game refuses as weaker is left alone on that unit", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100 }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    ns.Refresh()
    eq(main.attrs.unit, "player")
    main.hooks.OnClick(main)
    Fire("UI_ERROR_MESSAGE", 50, "A more powerful spell is already active")
    ns.Refresh()
    eq(main.attrs.unit, "party1", "you are left alone")
    W.spec.time = 400
    ns.Refresh()
    eq(main.attrs.unit, "party1", "still blocked after five minutes")
    W.spec.time = 800
    ns.Refresh()
    eq(main.attrs.unit, "player", "back after ten minutes")
end)

test("the big button counts what waits and shows the state by colour", function()
    Fake { known = { [1243] = true }, units = party(), db = { groupMin = 0 } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(GulliGroupBuffsButton.count._text, "+3")
end)

test("secret mana in combat never limits the plan", function()
    Fake { known = { [1243] = true }, units = party(), db = { groupMin = 0, mana = 30 }, mana = W.SECRET }
    local ns = Load()
    local plan, far = ns.Plan()
    assert(#plan > 1, "the group is still buffed")
    local st = ns.Status(plan, far)
    assert(not (st[1] and st[1][1] == "ST_MANA"), "no low-mana reason")
end)

test("low on mana only buffs you; /ggb status prints the reason", function()
    Fake { known = { [1243] = true }, units = party(), db = { groupMin = 0, mana = 30 }, mana = 20 }
    local ns = Load()
    local plan, far = ns.Plan()
    eq(show(plan), "Power Word: Fortitude@player")
    eq(ns.Status(plan, far)[1][1], "ST_MANA")
    SlashCmdList.GULLIGROUPBUFFS("status")
    local out = table.concat(W.printed, "\n")
    assert(out:find("only buffing you", 1, true), out)
end)

test("why it is empty: no class buffs, nothing learned, a missing reagent, all out of range", function()
    Fake { units = { player = { name = "Me", class = "ROGUE", auras = {} } } }
    local ns = Load()
    eq(ns.Status(ns.Plan())[1][1], "ST_NO_CLASS")
    Fake { units = { player = { name = "Me", class = "PRIEST", auras = {} } } }
    ns = Load()
    eq(ns.Status(ns.Plan())[1][1], "ST_NONE_KNOWN")
    local units = party()
    units.player.auras = { ["Power Word: Fortitude"] = 0 }
    units.party1.far, units.party2.far, units.party3.far = true, true, true
    Fake { known = { [1243] = true, [21562] = true }, units = units, unusable = { ["Prayer of Fortitude"] = true } }
    ns = Load()
    local plan, far = ns.Plan()
    local keys = {}
    for _, st in ipairs(ns.Status(plan, far)) do keys[#keys + 1] = st[1] end
    eq(table.concat(keys, ","), "ST_FAR,ST_REAGENT")
end)

test("where it shows: hidden in an inn when set, shown on a ready check with a sound", function()
    Fake { known = { [1243] = true }, units = party(), db = { where = "norest" }, resting = true }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(GulliGroupBuffsBar.shown, false, "hidden while resting")
    eq(GulliGroupBuffsButton.attrs.spell ~= nil, true, "the key still works")
    Fire("READY_CHECK")
    eq(GulliGroupBuffsBar.shown, true, "ready check shows it")
    eq(#W.sounds, 1)
    ns.DB().where = "instance"
    W.spec.resting = false
    W.spec.time = 200
    ns.Refresh()
    eq(GulliGroupBuffsBar.shown, false, "only in instances")
    W.spec.instance = "party"
    ns.Refresh()
    eq(GulliGroupBuffsBar.shown, true)
end)

test("the caption beside the big button can be switched off: icons only", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local wide = GulliGroupBuffsBar:GetWidth()
    ns.DB().labels = false
    ns.Refresh()
    assert(GulliGroupBuffsBar:GetWidth() < wide, "the bar gets narrower without the caption")
    eq(GulliGroupBuffsBar.shown, true, "the icons stay")
    ns.DB().labels = true
    ns.Refresh()
    eq(GulliGroupBuffsBar:GetWidth(), wide)
end)

test("marks on the game's party frames show the first missing buff", function()
    local units = party()
    units.party2.auras = { ["Power Word: Fortitude"] = 0 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    CompactPartyFrameMember1 = W.frame(); CompactPartyFrameMember1.unit = "party1"
    CompactPartyFrameMember2 = W.frame(); CompactPartyFrameMember2.unit = "party2"
    local made = {}
    for i = 1, 2 do
        local f = _G["CompactPartyFrameMember" .. i]
        rawset(f, "CreateTexture", function() local t = W.frame(); made[i] = t; return t end)
    end
    local ns = Load()
    Fire("PLAYER_LOGIN")
    assert(made[1] and made[1].shown, "mark on the tank")
    eq(made[2], nil, "no mark on the buffed mage")
    ns.DB().marks = false
    ns.Refresh()
    eq(made[1].shown, false)
    CompactPartyFrameMember1, CompactPartyFrameMember2 = nil, nil
end)

test("a buff that lands or falls off shows on the next frame, not the next tick", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    Load()
    Fire("PLAYER_LOGIN")
    local function frame(dt)
        for _, f in ipairs(W.frames) do
            if f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end
        end
    end
    frame(1)
    eq(GulliGroupBuffsButton.attrs.unit, "player")
    units.player.auras["Power Word: Fortitude"] = 1800
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(GulliGroupBuffsButton.attrs.unit, "party1", "the next one at once")
    units.player.auras["Power Word: Fortitude"] = nil
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(GulliGroupBuffsButton.attrs.unit, "player", "a lost buff at once")
    W.combat = true
    units.player.auras["Power Word: Fortitude"] = 1800
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(GulliGroupBuffsButton.attrs.unit, "player", "in combat the buttons stay")
    W.combat = false
end)

test("in combat a buff of yours that falls off is told once, not cast; hidden auras never", function()
    local units = party()
    units.player.auras["Inner Fire"] = 600
    Fake { known = { [1243] = true, [588] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    local told = {}
    local ok, err = pcall(ns.ShowFaded, { spell = "Inner Fire", icon = "icon588" })
    assert(ok, err)
    ns.ShowFaded = function(e) told[#told + 1] = e.spell end
    Fire("PLAYER_LOGIN")
    local function frame(dt)
        for _, f in ipairs(W.frames) do
            if f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end
        end
    end
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    local count = GulliGroupBuffsButton.attrs["gb-count"]
    units.player.auras["Inner Fire"] = nil
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(table.concat(told, ","), "Inner Fire", "told at once")
    eq(GulliGroupBuffsButton.attrs["gb-count"], count, "the key's list stays")
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(#told, 1, "told once per fight")
    -- Fortitude was on the list from before the fight: the key covers it, no notice.
    eq(#ns.SelfFaded({ { unit = "player", spell = "Inner Fire" },
        { unit = "player", spell = "Power Word: Fortitude" } }), 0)
    -- The game hides your auras: nothing is said.
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    units.player.auras["Inner Fire"] = 600
    ns.Refresh()
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    units.player.hidden = true
    units.player.auras["Inner Fire"] = nil
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(#told, 1, "a hidden aura is never reported")
    units.player.hidden = nil
    -- The switch is off: nothing either.
    ns.DB().fadeAlert = false
    Fire("UNIT_AURA", "player")
    frame(0.016)
    eq(#told, 1, "the switch stops it")
    W.combat = false
end)

test("marks also go on other addons' party frames, found by their unit attribute", function()
    local units = party()
    units.party2.auras = { ["Power Word: Fortitude"] = 0 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local theirs, made = {}, {}
    for i = 1, 3 do
        local f = W.frame()
        f.attrs.unit = ({ "party1", "party2", "nameplate1" })[i]
        rawset(f, "CreateTexture", function() local t = W.frame(); made[i] = t; return t end)
        theirs[i] = f
    end
    local forbidden = W.frame()
    forbidden.attrs.unit = "party1"
    rawset(forbidden, "IsForbidden", function() return true end)
    rawset(forbidden, "CreateTexture", function() error("touched a forbidden frame") end)
    theirs[4] = forbidden
    EnumerateFrames = function(f)
        if not f then return theirs[1] end
        for i, x in ipairs(theirs) do if x == f then return theirs[i + 1] end end
    end
    local walks, walk = 0, EnumerateFrames
    EnumerateFrames = function(f) if not f then walks = walks + 1 end return walk(f) end
    local ns = Load()
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    eq(walks, 0, "never during the loading screen")
    local function at(t) W.spec.time = t; ns.Refresh() end
    at(101.5)
    assert(made[1] and made[1].shown, "mark on party1's frame of another addon")
    eq(walks, 1)
    at(107)
    eq(walks, 2, "once more for frames built late")
    for t = 110, 400, 10 do at(t) end
    eq(walks, 2, "never again on a clock")
    for _ = 1, 20 do Fire("GROUP_ROSTER_UPDATE") end
    at(401.5)
    eq(walks, 3, "a burst of roster changes is one walk")
    -- Alone there is nobody to mark: no walk at all.
    units.party1, units.party2, units.party3 = nil, nil, nil
    Fire("GROUP_ROSTER_UPDATE")
    for t = 410, 500, 10 do at(t) end
    eq(walks, 3, "no walk while alone")
    eq(made[2], nil, "no mark on the buffed one")
    eq(made[3], nil, "nameplates are not group frames")
    EnumerateFrames = nil
end)

test("settings by group size: a raid can use other values than a party", function()
    local units = party()
    units.player.auras = { ["Power Word: Fortitude"] = 30 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0, perSize = true, low = 60 } }
    local ns = Load()
    eq(ns.Size(), "party")
    eq(show(ns.Plan()):find("@player", 1, true) ~= nil, true, "30 s left counts as low in a party")
    ns.DB().size.party.low = 0
    eq(show(ns.Plan()):find("@player", 1, true), nil, "party: only when gone")
    ns.DB().perSize = false
    eq(show(ns.Plan()):find("@player", 1, true) ~= nil, true, "back to the shared value")
end)

test("raid groups: only the chosen groups are buffed, and you always", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = {} } }
    local raid = {}
    for i = 1, 4 do
        local unit = "raid" .. i
        if i == 1 then units[unit] = units.player
        else units[unit] = { name = "R" .. i, class = "WARRIOR", auras = {}, inGroup = true } end
        raid[i] = { name = "R" .. i, group = i }
    end
    Fake { known = { [1243] = true }, units = units, raid = raid, db = { groupMin = 0, raidGroups = "3-4" } }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@raid3,Power Word: Fortitude@raid4")
end)

test("the unit under the mouse, then the target, go first", function()
    local units = party()
    units.player.auras = { ["Power Word: Fortitude"] = 0 }
    units.mouseover = units.party3
    units.target = units.party2
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    eq(show(ns.Plan()), "Power Word: Fortitude@party3,Power Word: Fortitude@party2,Power Word: Fortitude@party1")
    ns.DB().focus = false
    eq(show(ns.Plan()), "Power Word: Fortitude@party1,Power Word: Fortitude@party2,Power Word: Fortitude@party3")
end)

-- Runs the combat snippet the way the restricted environment does: only the calls it has.
local function click(main, down)
    local f = assert(loadstring("local self, button, down = ...\n" .. main.wrapped))
    setfenv(f, {
        PlayerInCombat = function() return W.combat end,
        GetTime = GetTime,
        SecureCmdOptionParse = function(s)
            local unit = s:match("^%[@([%w]+),exists,nodead%] ok$")
            assert(unit, "unexpected conditional " .. s)
            return (UnitExists(unit) and not UnitIsDeadOrGhost(unit)) and "ok" or nil
        end,
    })
    return W.SecureRun(f, main, "LeftButton", down or false)
end

test("out of combat the button is aimed at the next buff and the key is bound", function()
    Fake { known = { [1243] = true }, units = party(), db = { groupMin = 0, key = "F" } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    eq(main.attrs.type, "spell")
    eq(main.attrs.spell, "Power Word: Fortitude")
    eq(main.attrs.unit, "player")
    eq(W.bindings.F, "GulliGroupBuffsButton")
    eq(GulliGroupBuffsButtonMini1.attrs.unit, "party1")
    eq(GulliGroupBuffsBar.shown, true)
    eq(click(main), nil, "the snippet leaves an out-of-combat click alone")
    eq(main.attrs.unit, "player")
end)

test("in combat each press walks the list from before the fight, skips the dead, wraps", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 } }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(main.attrs["gb-count"], 4)
    local function later() W.spec.time = (W.spec.time or 100) + 2 end
    click(main)
    eq(main.attrs.unit, "player")
    units.party1.dead = true
    later(); click(main)
    eq(main.attrs.unit, "party2", "dead tank skipped")
    later(); click(main)
    eq(main.attrs.unit, "party3")
    later(); click(main)
    eq(main.attrs.unit, "player", "wraps to the start")
    later(); click(main, true)
    eq(main.attrs.unit, "player", "the other key edge does not move on")
    ns.Refresh()
    W.combat = false
end)

test("in combat, presses spammed within a global cooldown stay on the same unit", function()
    local units = party()
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100 }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    click(main)
    eq(main.attrs.unit, "player")
    for k = 1, 5 do
        W.spec.time = 100 + k * 0.2
        click(main)
        eq(main.attrs.unit, "player", "press " .. k .. " in the cooldown")
    end
    W.spec.time = 101.6
    click(main)
    eq(main.attrs.unit, "party1", "after the cooldown the next one")
    W.spec.time = 101.7
    click(main)
    eq(main.attrs.unit, "party1")
    W.combat = false
end)

test("in combat a buff our press landed counts as done, even when the auras are hidden", function()
    local units = party()
    units.party1.auras = { ["Power Word: Fortitude"] = 0 }
    units.party2.auras = { ["Power Word: Fortitude"] = 0 }
    units.player.auras = { ["Power Word: Fortitude"] = 0 }
    Fake { known = { [1243] = true }, units = units, db = { groupMin = 0 }, time = 100 }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    local main = GulliGroupBuffsButton
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(main.attrs["gb-count"], 1)
    eq(main.attrs["gb-unit1"], "party3")
    units.party3.hidden = true          -- the game hides its auras in the fight
    click(main)
    main.hooks.OnClick(main)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 1243)
    ns.Refresh()
    eq(main.state, "ok", "nothing left to buff")
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
end)

test("with in-combat buffing off, a press in combat casts nothing", function()
    Fake { known = { [1243] = true }, units = party(), db = { combat = false } }
    Load()
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    eq(click(GulliGroupBuffsButton), false)
    W.combat = false
end)

test("a key set in combat is bound after it", function()
    Fake { known = { [1243] = true }, units = party() }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    W.combat = true
    ns.DB().key = "G"
    ns.ApplyKey()
    eq(W.bindings.G, nil)
    W.combat = false
    Fire("PLAYER_REGEN_ENABLED")
    eq(W.bindings.G, "GulliGroupBuffsButton")
end)

test("the bar hides when nothing is missing, or when set to never", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = { ["Power Word: Fortitude"] = 0 } } }
    Fake { known = { [1243] = true }, units = units }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    eq(GulliGroupBuffsBar.shown, false)
    ns.DB().show = "always"
    ns.Refresh()
    eq(GulliGroupBuffsBar.shown, true)
    units.player.auras = {}
    ns.DB().show = "never"
    ns.Refresh()
    eq(GulliGroupBuffsBar.shown, false)
    eq(GulliGroupBuffsButton.attrs.spell, "Power Word: Fortitude", "the key still works")
end)

test("registers with the toolkit when it is there", function()
    local got
    Fake { units = party(), toolkit = { Register = function(m) got = m end } }
    Load()
    eq(got.key, "GroupBuffs")
    eq(got.slash, "/ggb")
    eq(type(got.open), "function")
    -- the hub's tile: red while a buff is missing, quiet when all is done
    local text, _, stat = got.summary()
    assert(type(text) == "string" and type(stat) == "table", "a line and its tone")
    assert(stat.tone == "bad" or stat.quiet == true, "bad or quiet")
end)

test("the key button takes the mouse wheel and the extra mouse buttons", function()
    Fake { units = party() }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    ns.Toggle()
    local b = ns.keyButton
    assert(b, "no key button")
    local shift = false
    IsAltKeyDown = function() return false end
    IsControlKeyDown = function() return false end
    IsShiftKeyDown = function() return shift end
    b.scripts.OnMouseWheel(b, 1)
    eq(ns.DB().key, nil, "the wheel does nothing while not capturing")
    b.scripts.OnClick(b, "LeftButton")
    eq(b.capturing, true)
    b.scripts.OnMouseWheel(b, -1)
    eq(ns.DB().key, "MOUSEWHEELDOWN")
    eq(W.bindings.MOUSEWHEELDOWN, "GulliGroupBuffsButton")
    eq(b.capturing, false)
    b.scripts.OnClick(b, "LeftButton")
    shift = true
    b.scripts.OnMouseWheel(b, 1)
    eq(ns.DB().key, "SHIFT-MOUSEWHEELUP")
    shift = false
    b.scripts.OnClick(b, "Button4")
    eq(ns.DB().key, "SHIFT-MOUSEWHEELUP", "an extra button does nothing while not capturing")
    b.scripts.OnClick(b, "LeftButton")
    b.scripts.OnClick(b, "Button4")
    eq(ns.DB().key, "BUTTON4")
    b.scripts.OnClick(b, "RightButton")
    eq(ns.DB().key, nil, "a right click still clears it")
end)

test("the settings window builds for every class and its buttons cycle", function()
    for _, class in ipairs({ "PRIEST", "MAGE", "DRUID", "PALADIN", "SHAMAN", "WARRIOR", "WARLOCK", "HUNTER", "ROGUE" }) do
        local units = party()
        units.player.class = class
        Fake { units = units }
        local ns = Load()
        Fire("PLAYER_LOGIN")
        ns.Toggle()
        eq(GulliGroupBuffsSettings.shown, true, class)
    end
    local ns = Load()
    Fire("PLAYER_LOGIN")
    ns.Toggle()
    -- a setting with several values is a cell with a drop-down list
    local who
    for _, f in ipairs(W.frames) do
        if rawget(f, "value") and f.value._text == "Group and target" then who = f end
    end
    assert(who, "no 'Who it buffs' cell")
    local function pick(text)
        who.scripts.OnClick(who, "LeftButton")
        local menu = ns.Skin.pickMenu
        eq(menu.shown, true, "the list opens")
        for _, r in ipairs(menu.rows) do
            if r.shown and r.text._text == text then r.scripts.OnClick(r, "LeftButton"); return end
        end
        error("no '" .. text .. "' in the list")
    end
    pick("Off")
    eq(ns.DB().who, "off")
    eq(who.value._text, "Off")
    eq(ns.Skin.pickMenu.shown, false, "a pick closes the list")
    pick("Group and target")
    eq(ns.DB().who, "target")
    -- an on/off setting is a cell with a small switch
    local combat
    for _, f in ipairs(W.frames) do
        if rawget(f, "switch") and rawget(f, "opt") and f.opt.label == ns.L.COMBAT then combat = f end
    end
    assert(combat, "no 'in combat' cell")
    local was = ns.DB().combat
    combat.scripts.OnClick(combat, "LeftButton")
    eq(ns.DB().combat, not was)
    eq(combat.switch:GetChecked(), not was)
    combat.switch.scripts.OnClick(combat.switch, "LeftButton")
    eq(ns.DB().combat, was)
    eq(ns.DB().locked, nil, "no lock of its own")
    local unlocked = false
    GulliToolkit = { Unlock = function() unlocked = true end }
    SlashCmdList.GULLIGROUPBUFFS("lock")
    eq(unlocked, true, "/ggb lock opens the hub's Unlock mode")
    GulliToolkit = nil
end)

test("the bar starts hidden, once also for older saves, and the hub's switch keeps the choice", function()
    Fake { fresh = true }
    local ns = Load()
    eq(ns.DB().show, "never", "a new bar starts hidden")
    Fake { fresh = true, db = { show = "always", locked = false, hud = 1 } }
    local got
    GulliToolkit = { Register = function(m) got = m end }
    ns = Load()
    GulliToolkit = nil
    eq(ns.DB().show, "never", "hidden once"); eq(ns.DB().locked, nil)
    local fr = got.frames[1]
    eq(fr.get(), false)
    fr.set(true)
    eq(ns.DB().show, "always", "back to the old choice")
    fr.set(false)
    eq(ns.DB().show, "never")
    assert(fr.frame(), "the hub gets the bar")
    ns.Move(true)
    eq(rawget(fr.frame(), "mover"):IsShown(), true, "Unlock mode shows the mover")
    ns.Move(false)
end)

test("the Unlock mode in a fight never touches the secure buttons", function()
    Fake { db = { show = "always" } }
    local got
    GulliToolkit = { Register = function(m) got = m end }
    local ns = Load()
    GulliToolkit = nil
    assert(got.frames[1].frame(), "the bar is built out of combat")
    local sets = 0
    for name, f in pairs(_G) do
        if type(name) == "string" and name:find("^GulliGroupBuffsButton") and type(f) == "table" then
            rawset(f, "SetAttribute", function() sets = sets + 1 end)
        end
    end
    W.combat = true
    ns.Move(true)
    ns.Move(false)
    eq(sets, 0, "no SetAttribute in combat lockdown")
    W.combat = false
end)

test("return the buff: off by default; on, a passer-by who buffed you gets one buff back", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = {} },
                    nameplate3 = { name = "Passer", class = "MAGE", auras = {} } }
    Fake { known = { [1243] = true, [14752] = true }, units = units, db = { who = "group" } }
    local ns = Load()
    W.units.player.auras = { ["Power Word: Fortitude"] = 1500, ["Divine Spirit"] = 1500 }
    local buffed = { addedAuras = { { name = "Arcane Intellect", isHelpful = true, sourceUnit = "nameplate3" } } }
    eq(ns.DB().thank, false, "off by default")
    Fire("UNIT_AURA", "player", buffed)
    eq(show(ns.Plan()), "", "off: nobody is buffed back")
    ns.DB().thank = true
    Fire("UNIT_AURA", "player", buffed)
    eq(show(ns.Plan()), "Power Word: Fortitude@nameplate3", "one buff back, not all")
    eq(ns.Plan()[1].thanks, true)
    local p, f = ns.Plan()
    eq(#ns.CombatList(p, f), 0, "a name plate is not aimed at in a fight")
    ns.Thanked("Player-Passer")
    eq(show(ns.Plan()), "", "thanked once")
    Fire("UNIT_AURA", "player", buffed)
    W.spec.time = 100 + ns.THANK_SECONDS + 1
    eq(show(ns.Plan()), "", "the wait ends")
end)

test("return the buff: never for party or raid members, yourself, enemies or hidden sources", function()
    local units = party({ nameplate1 = { name = "Foe", class = "MAGE", auras = {}, enemy = true } })
    Fake { known = { [1243] = true }, units = units, db = { who = "group", thank = true, groupMin = 0 } }
    local ns = Load()
    for _, u in pairs(W.units) do u.auras = { ["Power Word: Fortitude"] = 1500 } end
    W.units.party2.auras = {}
    local before = show(ns.Plan())
    for _, src in ipairs({ "party2", "player", "nameplate1", W.SECRET }) do
        Fire("UNIT_AURA", "player", { addedAuras = { { name = "X", isHelpful = true, sourceUnit = src } } })
    end
    eq(next(ns.thanked), nil, "nobody noted")
    eq(show(ns.Plan()), before)
    -- One who joins the group after buffing you is a member now.
    W.units.nameplate2 = { name = "Joiner", class = "MAGE", auras = {} }
    Fire("UNIT_AURA", "player", { addedAuras = { { name = "X", isHelpful = true, sourceUnit = "nameplate2" } } })
    W.units.nameplate2.inGroup = true
    eq(show(ns.Plan()), before, "joined the group")
    eq(next(ns.thanked), nil)
end)

test("return the buff: the target passer-by keeps the target's buffs, noted once", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = { ["Power Word: Fortitude"] = 1500, ["Divine Spirit"] = 1500 } },
                    target = { name = "Passer", class = "MAGE", auras = {} } }
    Fake { known = { [1243] = true, [14752] = true }, units = units, db = { who = "target", thank = true } }
    local ns = Load()
    Fire("UNIT_AURA", "player", { addedAuras = { { name = "X", isHelpful = true, sourceUnit = "target" } } })
    eq(show(ns.Plan()), "Power Word: Fortitude@target,Divine Spirit@target", "no second entry")
end)

test("a broken save: wrong values are dropped, the bar still builds and plans", function()
    Fake { known = { [1243] = true }, units = party(), db = {
        perSize = true, low = "x", point = { 5 }, key = 12, who = false,
        watch = { fort = "yes", spirit = false, [3] = true }, bless = { PRIEST = 4, MAGE = "kings" },
        size = { party = 7, raid = { low = "much", groupMin = 2 } } } }
    local ns = Load()
    Fire("ADDON_LOADED", "Gulli-GroupBuffs")
    local d = ns.DB()
    eq(d.point, nil); eq(d.key, nil); eq(d.low, 60); eq(d.who, "target")
    eq(d.watch.fort, nil); eq(d.watch.spirit, false); eq(d.bless.PRIEST, nil); eq(d.bless.MAGE, "kings")
    eq(type(d.size.party), "table"); eq(d.size.raid.low, nil); eq(d.size.raid.groupMin, 2)
    Fire("PLAYER_LOGIN")
    assert(#ns.Plan() > 0, "a plan")
end)

test("a start that fails stops only this module, with one error", function()
    Fake { known = { [1243] = true }, units = party() }
    local ns = Load()
    local told = 0
    geterrorhandler = function() return function() told = told + 1 end end
    ns.DB = function() error("broken") end
    Fire("ADDON_LOADED", "Gulli-GroupBuffs")
    Fire("PLAYER_LOGIN")
    Fire("GROUP_ROSTER_UPDATE")
    geterrorhandler = nil
    eq(ns.broken, true)
    eq(told, 1, "one error")
end)

test("answers the game hides about a member never stop the plan", function()
    local units = party()
    units.player = { name = "Me", class = "PALADIN", auras = {} }
    units.partypet1 = { name = "Cat", auras = {} }
    Fake { known = { [20217] = true }, units = units, db = { bless = { WARRIOR = "kings" } } }
    local ns = Load()
    local class, exists = UnitClass, UnitExists
    UnitClass = function(u) if u == "party1" then return W.SECRET, W.SECRET end return class(u) end
    UnitExists = function(u) if u == "partypet1" then error("secret unit") end return exists(u) end
    eq(ns.BlessingFor("party2") ~= nil, true)
    units.party1.role = nil
    eq(ns.BlessingFor("party1"), nil, "a hidden class has no blessing")
    assert(type(ns.Plan()) == "table")
    -- Hidden says hidden: a secret answer is not "false".
    C_Secrets.ShouldAurasBeSecret = function() return W.SECRET end
    eq(ns.AurasHidden(), true)
end)

test("a hidden subgroup in a raid leaves the plan whole", function()
    local units = { player = { name = "Me", class = "PRIEST", auras = {} },
        raid1 = { name = "Two", class = "MAGE", auras = {} } }
    Fake { known = { [1243] = true }, units = units, raid = { { name = "Two", group = W.SECRET } },
           db = { raidGroups = "1-2", groupMin = 0 } }
    local ns = Load()
    -- The fake's secret is a table; the client's cannot be compared, so neither may ours.
    eq(show(ns.Plan()), "Power Word: Fortitude@player,Power Word: Fortitude@raid1")
end)

test("a weapon enchant the game hides is not a missing one", function()
    Fake { known = { [8017] = true }, units = { player = { name = "Me", class = "SHAMAN", auras = {} } },
           db = { weapon = "rockbiter" } }
    local ns = Load()
    eq(show(ns.Plan()), "Rockbiter Weapon@player")
    GetWeaponEnchantInfo = function() return W.SECRET, W.SECRET end
    eq(show(ns.Plan()), "")
end)

test("the key button never captures in a fight, where it would swallow every key", function()
    Fake { units = party() }
    local ns = Load()
    Fire("PLAYER_LOGIN")
    ns.Toggle()
    local b = ns.keyButton
    b.scripts.OnClick(b, "LeftButton")
    eq(b.capturing, true)
    Fire("PLAYER_REGEN_DISABLED")
    eq(b.capturing, false, "a fight ends the capture")
    W.combat = true
    b.scripts.OnClick(b, "LeftButton")
    eq(b.capturing, false, "and none starts in it")
    W.combat = false
end)

test("every language has every key with the same placeholders", function()
    Fake {}
    local ns = Load()
    local function marks(s)
        local t = {}
        for m in s:gmatch("%%[ds]") do t[#t + 1] = m end
        return table.concat(t)
    end
    for _, tag in ipairs(ns.TAGS) do
        local t = assert(ns.T[tag], "no table for " .. tag)
        for key, en in pairs(ns.T.en) do
            assert(t[key], tag .. " misses " .. key)
            eq(marks(t[key]), marks(en), tag .. "." .. key)
        end
        for key in pairs(t) do assert(ns.T.en[key], tag .. " has extra " .. key) end
    end
end)

io.write(("\n%d tests, %d failed\n"):format(count, failed))
os.exit(failed == 0 and 0 or 1)
