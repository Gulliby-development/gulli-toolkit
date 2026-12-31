local _, ns = ...
ns.Rules.Class("PALADIN", { timers = { holyStrike = { cd = 6 }, judgement = { cd = 10 }, vengeanceBuff = { dur = 8 } },
  trees = { { key = "ret", tab = 3, resource = "mana", swing = { 0 }, cooldowns = { "judgement", "exorcism", "hammerOfWrath" },
  dots = { "judgement" }, buffs = { "vengeanceBuff" }, procs = {}, lit = { "hammerOfWrath" } } } })
