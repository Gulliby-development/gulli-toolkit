-- The macros by class, written by hand from the class guides (wowtbc.gg, Icy Veins, Wowhead)
-- and checked against the WoW Forever spell lists. Each one is a template of spell ids, so the
-- names come from the client in its own language and a rank-less /cast takes the highest rank.
--
-- M(key, kind, role, text, extra): kind is h (help, under the mouse), x (harm, under the
-- mouse), f (focus), c (combat), s (stance or form), p (pet), u (useful); role is d (damage),
-- t (tank), h (healer), a (every role) or nil (not in a starter set). Lines are split by "|".
-- In the text:
--   $123     the spell's name; a clause or a line whose spell is not known drops out
--   $p123    a pet spell's name (not checked: the pet knows it, not the player)
--   $r123    the name with its rank, for a low rank on purpose (Earth Shock rank 1)
--   $a1      the first known spell of extra.alts[1] (a newer spell or its older form)
--   $P $P2   the spell the player picked (extra.picks), and its group version
--   &mana    the best item of ns.ITEMS.mana in the bags, else the one the character makes;
--            &petfood the food the pet eats (ns.ITEM_PICK in Core.lua)
--   {H} {HO} {HX} {X} {F} {D}   target conditions (Core.lua, ns.Targets), with {X:extra}
--   {FS} {ATK} {PET} {CF}       whole lines: set the focus, attack, pet attack, leave the form
--   {NX}                         next target: a dead target goes, the nearest enemy comes
--   {M} {M2} {M3} {NM}          the modifiers (the chosen one first), nomod
--   %f768 %f5487+9634            the stance or form number of these spells
--   %e2:15                       an item subclass name in the client's language (Daggers)
--   $R123    that very rank with its rank text (Greater Heal rank 1), whatever is known above it
--   &P       the best item of the picked item list (a pick { list = "pinstant", label = ... })
--   %ndummy  the name of the item &dummy would use, in the client's language
--   {HF} {XF}                    {H} with the focus before the target; {X} where the key held
--                                goes to the focus (both follow the shared focus setting)
--   {?opt}line {?!opt}line       a line only while the macro's option opt is on (or off)
--   {?k123}line {?!k123}line     a line only while the spell or talent 123 is known (or not)
-- extra: main (the spell that must be known: an id, "a1", a list of ids or true; else the first
-- $ id), title (a text key for a macro that is more than one spell), chan (a channelled spell, or a
-- list of them: the "do not clip the channel" option waits while any known one runs; chanOff
-- starts that option off, for a macro that only waits for another spell's channel), alts, picks, faction (A or H), pickIcon (the window's
-- icon: the first of these spells the character knows, else ns.FIXED_ICON), notFor (classes
-- that do not get a macro of every class), off (options the macro starts with off: { pet = true }).
-- An item list of ns.ITEMS with any = true shows its lowest item until the bags hold one.

local _, ns = ...

local M = {}
local function add(class, key, kind, role, text, extra)
    local d = extra or {}
    d.key, d.kind, d.role, d.text, d.class = key, kind, role, text, class
    M[#M + 1] = d
end

-- Warrior ---------------------------------------------------------------------------------------
local W = "WARRIOR"
add(W, "WAR_REND", "x", "d", "{NX}|/cast [nocombat,nostance:%f2457/%f71] $2457|/cast {X} $772", { main = 772 })
add(W, "WAR_SUNDER", "x", "t", "{ATK}|/cast {X} $7386")
add(W, "WAR_TAUNT", "x", "t", "/cast [nostance:%f71] $71|/cast {XF} $355", { main = 355 })
add(W, "WAR_MOCK", "x", nil, "/cast [nostance:%f2457] $2457|/cast {XF} $694", { main = 694 })
add(W, "WAR_KICK", "f", "d", "/cast {F:stance:%f2458} $6552; {F} $72",
    { main = { 72, 6552 }, title = "T_INTERRUPT" })
add(W, "WAR_DISARM", "f", nil, "/cast [nostance:%f71] $71|/cast {F} $676", { main = 676 })
-- with the Vanguard talent (1310317) Charge also works in Defensive Stance, so the macro stays in it
local CHARGE = " $100; [combat,stance:%f2458] $20252; [nocombat] $2457; $2458"
add(W, "WAR_CHARGE", "c", "d", "{ATK}|{?!k1310317}/cast [nocombat,stance:%f2457]" .. CHARGE
    .. "|{?k1310317}/cast [nocombat,stance:%f2457/%f71]" .. CHARGE, { main = 100 })
add(W, "WAR_HS", "c", "d", "{NX}|{ATK}|/cast [{M}] $845; $78", { main = 78 })
add(W, "WAR_EXECUTE", "c", "d", "{NX}|{ATK}|/cast $5308|/cast $12294|/cast $23881", { main = 5308 })
add(W, "WAR_OVERPOWER", "c", nil, "{ATK}|/cast [stance:%f2457] $7384; [stance:%f71] $6572", { main = { 7384, 6572 } })
add(W, "WAR_VICTORY", "c", "d", "/targetenemy [noharm][dead]|{ATK}|/cast $402927")
add(W, "WAR_THUNDER", "c", "t", "{ATK}|/cast [{M}] $1160; [stance:%f2457/%f71] $6343; $2457", { main = 6343 })
add(W, "WAR_WHIRL", "c", nil, "{ATK}|/cast [nostance:%f2458] $2458|/cast $1680", { main = 1680 })
add(W, "WAR_BLOCK", "c", "t", "/cast [nostance:%f71] $71|/cast $2565", { main = 2565 })
add(W, "WAR_BIGCD", "c", nil, "/use 13|/use 14|/cast [stance:%f2457] $20230; [stance:%f71] $871; [stance:%f2458] $1719",
    { main = { 20230, 871, 1719 }, title = "T_BIGCD" })
add(W, "WAR_SHOUT", "c", "d", "/cast [{M}] $2687; $6673", { main = 6673 })
add(W, "WAR_BRAGE", "c", nil, "/cast [nostance:%f2458] $2458|/cast $18499", { main = 18499 })
add(W, "WAR_HAMSTRING", "c", nil, "{ATK}|/cast [stance:%f71] $2457|/cast $1715", { main = 1715 })
add(W, "WAR_FEAR", "c", nil, "/stopattack|/cast $5246")
-- WoW Forever's own warrior spells
add(W, "WAR_SPEAR", "c", nil, "{ATK}|/cast $1310222")
add(W, "WAR_RECKLESS", "c", nil, "/cast $1329555")
add(W, "WAR_STANCES", "s", "d", "/cast [{M}] $71; [{M2}] $2458; $2457", { main = 2457, title = "T_STANCES" })

-- Paladin ---------------------------------------------------------------------------------------
local P = "PALADIN"
local FOL = { 412020, 19750 }
add(P, "PAL_FLASH", "h", "h", "/cast {H:{M}} $635; {H} $a1", { main = "a1", alts = { FOL } })
add(P, "PAL_HOLYLIGHT", "h", nil, "/cast {H} $635")
add(P, "PAL_SHOCK", "h", "h", "/cast {HX} $a1", { alts = { { 1311606, 20473 } }, main = "a1" })
add(P, "PAL_CLEANSE", "h", "h", "/cast {H} $a1", { alts = { { 4987, 1152 } }, main = "a1" })
add(P, "PAL_LOH", "h", nil, "/cast {H} $633")
add(P, "PAL_BLESS", "h", nil, "/cast [{M}] $P2; {H} $P", { main = 19740, title = "T_BLESSING",
    picks = { { 19740, 25782 }, { 19742, 25894 }, { 20217, 25898 }, { 1038, 25895 }, { 19977, 25890 }, { 20911, 25899 } } })
add(P, "PAL_BOP", "h", nil, "/cast {H} $1022")
-- a tank swap without a second tank: the first press drops the dummy, the second one targets it
-- and gives it Blessing of Protection (Method's protection paladin guide)
add(P, "PAL_DUMMY", "u", nil, "/use [@cursor] &dummy|/cleartarget|/target %ndummy|/stopmacro [noexists][dead]|/cast [@target] $1022",
    { main = 1022, title = "T_DUMMY", note = "N_DUMMY" })
add(P, "PAL_FREEDOM", "h", nil, "/cast {H} $1044")
add(P, "PAL_SACRIFICE", "h", nil, "/cast {HO} $6940")
add(P, "PAL_REDEMPTION", "h", nil, "/cast {D} $7328")
add(P, "PAL_VIGIL", "h", nil, "/cast {H} $1310911")
add(P, "PAL_OATH", "h", nil, "/cast {H} $1328548")
add(P, "PAL_WRATH", "x", "d", "{NX}|/cast {X} $24275")
add(P, "PAL_EXORCISM", "x", nil, "{NX}|/cast {X} $879")
add(P, "PAL_HOJ", "f", nil, "/cast {F} $853")
add(P, "PAL_REPENT", "f", nil, "/cast {F} $20066")
add(P, "PAL_TURN", "f", nil, "{FS}|/cast {F} $2878")
add(P, "PAL_JUDGE", "c", "d", "{NX}|{ATK}|/cast [{M}] $20154; [harm] $20271", { main = 20271 })
add(P, "PAL_SEALS", "c", nil, "/cast [{M}] $20166; [{M2}] $20165; [{M3}] $20164; $a1",
    { main = "a1", alts = { { 20375, 20154 } }, title = "T_SEALS" })
add(P, "PAL_HOTR", "c", "t", "{ATK}|/cast [{M}] $26573; $407632", { main = 407632 })
add(P, "PAL_HSHIELD", "c", "t", "/cast [harm] $20271|/cast $20925", { main = 20925 })
add(P, "PAL_DSHIELD", "c", nil, "/cancelaura [{M}] $642|/cast [{NM}] $642")
add(P, "PAL_FAVOR", "c", nil, "/cast $20216|/cast {H} $635")
-- WoW Forever's own paladin spells
add(P, "PAL_HOLYSTRIKE", "c", "d", "{NX}|{ATK}|/cast $10333")
add(P, "PAL_SWIFTJUDGE", "c", nil, "{ATK}|/cast $1310994")
add(P, "PAL_BULWARK", "c", "t", "/cast $1311015")
add(P, "PAL_VOICE", "c", nil, "/cast $1310897")
add(P, "PAL_AURAS", "s", nil, "/cast [{M}] $7294; [{M2}] $19746; $465", { main = 465, title = "T_AURAS" })

-- Hunter ----------------------------------------------------------------------------------------
local H = "HUNTER"
-- the channels the damage macros wait for with "do not clip the channel" (Volley)
local HUN_CH = { 1510 }
add(H, "HUN_MARK", "x", "d", "/cast {X} $1130|{PET}", { chan = HUN_CH, chanOff = true, off = { pet = true } })
add(H, "HUN_SERPENT", "x", "d", "{NX}|/cast {X:{M}} $3034; {X} $1978", { main = 1978, chan = HUN_CH, chanOff = true })
add(H, "HUN_CONCUSSIVE", "x", nil, "/cast {X} $5116")
add(H, "HUN_TRANQ", "f", nil, "/cast {F} $19801")
add(H, "HUN_SCATTER", "f", nil, "/cast {F} $19503")
add(H, "HUN_WYVERN", "f", nil, "{FS}|/cast {F} $19386")
add(H, "HUN_TRAP", "c", nil, "/stopattack [{M}]|/petfollow [{M}]|/cast $1499")
add(H, "HUN_MEND", "p", "d", "/cast [@pet,dead][{M}] $982; [nopet] $883; $136", { main = 883, title = "T_PET_CARE" })
add(H, "HUN_ARCANE", "c", "d", "{NX}|{PET}|/cast $3044|/cast !$75", { main = 3044, chan = HUN_CH, chanOff = true })
add(H, "HUN_AIMED", "c", nil, "{NX}|{PET}|/cast $19434|/cast !$75", { main = 19434, chan = HUN_CH, chanOff = true })
add(H, "HUN_MULTI", "c", "d", "{NX}|{PET}|/cast $2643|/cast !$75", { main = 2643, chan = HUN_CH, chanOff = true })
-- WoW Forever's own hunter spells: the Beast Mastery hawk (two charges), Sniper Shot, Wild Strider
add(H, "HUN_HAWK", "x", "d", "{NX}|{PET}|/cast {X} $1293241", { chan = HUN_CH, chanOff = true })
add(H, "HUN_SNIPER", "c", nil, "{NX}|{PET}|/cast $1310687|/cast !$75", { main = 1310687, chan = HUN_CH, chanOff = true })
add(H, "HUN_STRIDER", "c", nil, "{ATK}|/cast $1317257")
add(H, "HUN_AUTO", "c", "d", "/targetenemy [noharm][dead]|{PET}|/cast !$75")
-- one button at any range: Raptor Strike at the enemy under the mouse (else the target) and
-- Mongoose Bite up close, Auto Shot from afar; whatever is out of its range does nothing
add(H, "HUN_HYBRID", "c", "d", "/targetenemy [noharm][dead]|{PET}|/cast {X} $2973|/cast $1495|/cast !$75|{ATK}",
    { title = "T_HYBRID" })
add(H, "HUN_MELEE", "c", nil, "{ATK}|{PET}|/cast $1495|/cast $19306|/cast $2973", { main = 2973 })
add(H, "HUN_RAPID", "c", nil, "{PET}|/use 13|/use 14|/cast $3045", { main = 3045 })
add(H, "HUN_FEIGN", "c", nil, "/petfollow [{M}]|/cast $5384", { main = 5384 })
-- Eagle Eye looks at the spot under the cursor; "!" keeps a second press from ending it, so each
-- press looks farther (the popular "spammable Eagle Eye"). With the key a plain cast ends it.
add(H, "HUN_EAGLE", "u", nil, "/cast [{M}] $6197; [@cursor] !$6197", { main = 6197, note = "N_EAGLE" })
add(H, "HUN_VOLLEY", "c", nil, "{PET}|/cast [@cursor] $1510", { chan = 1510 })
add(H, "HUN_STINGSHOT", "c", nil, "{PET}|/castsequence reset=target $1978, $3044|/cast !$75",
    { main = 3044, title = "T_STINGSHOT" })
add(H, "HUN_ASPECT", "s", "d", "/cast [{M}] !$13163; [combat] !$13165; !$5118", { main = 13163, title = "T_ASPECT" })
add(H, "HUN_PACK", "s", nil, "/cast [btn:2] !$13159; !$5118", { main = 5118, title = "T_PACK" })
add(H, "HUN_PETATTACK", "p", "d", "/petfollow [{M}]|/stopmacro [{M}]|/petattack {X}", { main = 883, title = "T_PET_ATTACK" })
-- the pet stops and comes back to you
add(H, "HUN_PETFOLLOW", "p", nil, "/petfollow", { main = 883, title = "T_PET_FOLLOW" })
-- the pet runs to a spot: a press shows the circle to click on the ground, with the key held at the cursor
add(H, "HUN_PETMOVE", "p", nil, "/petmoveto [{M},@cursor][]", { main = 883, title = "T_PET_MOVE", note = "N_PET_MOVE" })
add(H, "HUN_PETCALL", "p", nil, "/cast [nopet] $883; $2641", { main = 883 })
add(H, "HUN_GROWL", "p", nil, "/petautocaston [nogroup] $p2649|/petautocastoff [group] $p2649", { main = 883, title = "T_GROWL" })
add(H, "HUN_INTIM", "p", nil, "/cast $19577")
-- Feed Pet with the best food the pet eats (ns.PetFood); without a pet it calls or revives it.
-- The food only goes out of a fight and onto a living pet, so the hunter never eats it.
add(H, "HUN_FEED", "p", "d", "/cast [@pet,dead] $982; [nopet] $883; $6991|/use [@pet,exists,nodead,nocombat] &petfood",
    { main = 6991, title = "T_FEED_PET" })

-- Rogue -----------------------------------------------------------------------------------------
local R = "ROGUE"
add(R, "ROG_KICK", "f", "d", "/cast {F} $1766")
add(R, "ROG_SAP", "f", "d", "{FS}|/cast {F:stealth} $6770")
add(R, "ROG_BLIND", "f", nil, "/cast {F} $2094")
add(R, "ROG_GOUGE", "f", nil, "/cast {F} $1776")
add(R, "ROG_EXPOSE", "x", nil, "/cast {X} $8647")
add(R, "ROG_OPEN", "c", "d", "{?pp}/cast [stealth] $921|{ATK}|/cast [stealth,equipped:%e2:15] $8676; [stealth] $1833; $1752",
    { main = 1752, title = "T_OPENER", off = { pp = true } })
add(R, "ROG_BACKSTAB", "c", "d", "{NX}|{ATK}|/cast [equipped:%e2:15] $53; $1752", { main = 53 })
add(R, "ROG_GARROTE", "c", nil, "{?pp}/cast [stealth] $921|{ATK}|/cast [stealth] $703; $1752", { main = 703, off = { pp = true } })
add(R, "ROG_MUTILATE", "c", nil, "{ATK}|/cast $399960")
-- WoW Forever's own rogue spells
add(R, "ROG_SHANK", "c", "d", "{NX}|{ATK}|/cast $1329283")
add(R, "ROG_DEATHMARK", "c", nil, "{ATK}|/cast $1316709")
add(R, "ROG_EVISCERATE", "c", "d", "{NX}|/cast [{M}] $5171; $2098", { main = 2098 })
add(R, "ROG_KIDNEY", "c", nil, "/cast [{M}] $1943; $408", { main = 408 })
add(R, "ROG_RIPOSTE", "c", nil, "{ATK}|/cast $14251")
add(R, "ROG_VANISH", "c", "d", "/stopattack|/cast [combat] $1856; [nostealth] $1784", { main = 1856 })
add(R, "ROG_ESCAPE", "c", "d", "/cast [{M}] $2983; [{M2}] $1856; $5277", { main = 5277, title = "T_ESCAPE" })
add(R, "ROG_FEINT", "c", nil, "/cast $1966")
add(R, "ROG_DISTRACT", "c", nil, "/cast [@cursor] $1725")
add(R, "ROG_THROW", "c", nil, "/cast [equipped:%e2:16] $2764; [equipped:%e2:18] $7919; [equipped:%e2:3] $7918; $3018",
    { main = { 2764, 3018, 7918, 7919 }, title = "T_THROW" })
add(R, "ROG_STEALTH", "s", "d", "/dismount|/cast !$1784", { main = 1784 })
add(R, "ROG_PICKPOCKET", "u", nil, "/cast [nostealth] $1784; $921", { main = 921 })
-- a poison on the main hand (slot 16) and on the off hand (17): the best of its kind in the bags
local POISONS = { { list = "pinstant", label = "P_INSTANT" }, { list = "pdeadly", label = "P_DEADLY" },
                  { list = "pwound", label = "P_WOUND" }, { list = "pcrippling", label = "P_CRIPPLING" },
                  { list = "pmind", label = "P_MIND" } }
add(R, "ROG_POISON_MH", "u", nil, "/use &P|/use 16", { main = 1752, title = "T_POISON_MH", picks = POISONS })
add(R, "ROG_POISON_OH", "u", nil, "/use &P|/use 17", { main = 1752, title = "T_POISON_OH", picks = POISONS })

-- Priest ----------------------------------------------------------------------------------------
local PR = "PRIEST"
-- the channels the damage macros wait for with "do not clip the channel" (Mind Flay)
local PRI_FLAY_CH = { 15407 }
add(PR, "PRI_FLASH", "h", "h", "/cast {H} $2061")
-- "low": the key casts Greater Heal's first rank, a cheap heal, and a plain press the highest
add(PR, "PRI_HEAL", "h", "h", "{?!low}/cast {H:{M}} $2060; {H} $a1|{?low}/cast {H:{M}} $R2060; {H} $a2",
    { main = "a1", alts = { { 2054, 2050 }, { 2060, 2054, 2050 } }, off = { low = true } })
add(PR, "PRI_RENEW", "h", "h", "/cast {H} $139")
add(PR, "PRI_SHIELD", "h", "h", "/cast {H} $17")
add(PR, "PRI_PENANCE", "h", "h", "/cast {HX} $402284")
add(PR, "PRI_DISPEL", "h", "h", "/cast {HX} $527")
add(PR, "PRI_DISEASE", "h", nil, "/cast {H} $a1", { main = "a1", alts = { { 552, 528 } } })
add(PR, "PRI_FORT", "h", "h", "/cast [{M}] $21562; {H} $1243", { main = 1243 })
add(PR, "PRI_SPIRIT", "h", nil, "/cast [{M}] $27681; {H} $14752", { main = 14752 })
add(PR, "PRI_SHADOWPROT", "h", nil, "/cast [{M}] $27683; {H} $976", { main = 976 })
add(PR, "PRI_FEARWARD", "h", nil, "/cast {H} $6346")
add(PR, "PRI_INFUSION", "h", nil, "/cast {HF} $10060")
add(PR, "PRI_MENDING", "h", "h", "/cast {H} $401859")
add(PR, "PRI_GRACE", "h", nil, "/cast {H} $1277370")
add(PR, "PRI_CONTINGENCY", "h", nil, "/cast {H} $1277462")
add(PR, "PRI_LEVITATE", "h", nil, "/cast {H} $1706")
add(PR, "PRI_RES", "h", "h", "/cast {D} $2006")
add(PR, "PRI_PAIN", "x", "d", "{NX}|/cast {XF} $589", { chan = PRI_FLAY_CH })
add(PR, "PRI_PLAGUE", "x", "d", "{NX}|/cast {XF} $2944", { chan = PRI_FLAY_CH })
add(PR, "PRI_EMBRACE", "x", "d", "{NX}|/cast {XF} $15286", { chan = PRI_FLAY_CH })
add(PR, "PRI_DEATH", "x", nil, "{NX}|/cast {X} $401955", { chan = PRI_FLAY_CH })
add(PR, "PRI_MANABURN", "x", nil, "{NX}|/cast {X} $8129", { chan = PRI_FLAY_CH })
add(PR, "PRI_CHASTISE", "x", nil, "{NX}|/cast {X} $1277331", { chan = PRI_FLAY_CH })
add(PR, "PRI_SHACKLE", "f", nil, "{FS}|/cast {F} $9484")
add(PR, "PRI_SILENCE", "f", nil, "/cast {F} $15487")
add(PR, "PRI_WAND", "c", "d", "/targetenemy [noharm][dead]|/cast {X} !$5019", { title = "T_WAND", chan = PRI_FLAY_CH })
add(PR, "PRI_MB", "c", nil, "{NX}|/cast $8092", { chan = PRI_FLAY_CH, title = "T_MB_TARGET" })
add(PR, "PRI_BLAST", "c", "d", "{NX}|/cast [{M}] $14914; $8092", { main = 8092, chan = PRI_FLAY_CH })
add(PR, "PRI_FLAY", "c", "d", "{NX}|/cast {X} $15407", { chan = 15407 })
add(PR, "PRI_BLASTFLAY", "c", "d", "{NX}|/cast $8092|/cast $15407", { main = 15407, chan = 15407, title = "T_BLASTFLAY" })
add(PR, "PRI_FOCUS", "c", nil, "/cast $14751|/cast {H} $P", { main = 14751, picks = { { 2060 }, { 596 }, { 2061 } } })
add(PR, "PRI_SCREAM", "c", nil, "/cast [{M}] $586; $8122", { main = 8122 })
add(PR, "PRI_SACRIFICE", "c", nil, "/cast $1277324")
add(PR, "PRI_CONFOUND", "c", nil, "/cast $1277455")
add(PR, "PRI_OPENER", "c", nil, "/castsequence [harm,nodead] reset=target/combat $14914, $589, $8092, $5019",
    { main = 589, title = "T_OPENER", chan = PRI_FLAY_CH })
add(PR, "PRI_INNER", "u", nil, "/cast [{M}] $15473; $588", { main = 588 })

-- Shaman ----------------------------------------------------------------------------------------
local SH = "SHAMAN"
add(SH, "SHA_WAVE", "h", "h", "{CF}|/cast {H:{M}} $8004; {H} $331", { main = 331 })
add(SH, "SHA_CHAIN", "h", "h", "{CF}|/cast {H} $1064")
add(SH, "SHA_RIPTIDE", "h", "h", "{CF}|/cast {H} $408521")
add(SH, "SHA_CURE", "h", "h", "/cast {H:{M}} $2870; {H} $526", { main = 526 })
add(SH, "SHA_WATER", "h", nil, "/cast {H:{M}} $546; {H} $131", { main = 131 })
add(SH, "SHA_SPIRIT", "h", "h", "/cast {D} $2008")
add(SH, "SHA_FLAME", "x", "d", "{NX}|/cast {X} $8050")
add(SH, "SHA_FROST", "x", nil, "{NX}|/cast {X} $8056")
add(SH, "SHA_PURGE", "x", nil, "/cast {X} $370")
add(SH, "SHA_KICK", "f", "d", "/cast {F} $r8042", { title = "T_INTERRUPT" })
add(SH, "SHA_BOLT", "c", "d", "{NX}|/cast [{M}] $421; $403", { main = 403 })
add(SH, "SHA_SHOCK", "c", "d", "{NX}|{ATK}|/cast $8042")
add(SH, "SHA_STORM", "c", nil, "{ATK}|/cast $17364")
add(SH, "SHA_NS", "c", nil, "/cast $16188|/cast {H} $331", { main = 16188 })
add(SH, "SHA_MANATIDE", "c", nil, "/cast $16190")
add(SH, "SHA_FARSEER", "c", nil, "/cast $425336")
add(SH, "SHA_EARTH", "c", "d", "/cast [{M}] $8071; [{M2}] $2484; [{M3}] $8143; $8075",
    { main = { 8075, 8071 }, title = "T_TOTEM_EARTH" })
add(SH, "SHA_FIRE", "c", "d", "/cast [{M}] $8190; [{M2}] $a1; $3599", { main = 3599, alts = { { 1535, 408341 } },
    title = "T_TOTEM_FIRE" })
add(SH, "SHA_WATERTOTEM", "c", nil, "/cast [{M}] $5394; [{M2}] $8166; $5675", { main = { 5675, 5394 }, title = "T_TOTEM_WATER" })
add(SH, "SHA_AIR", "c", nil, "/cast [{M}] $8835; [{M2}] $8177; $8512", { main = { 8512, 8177, 8835 }, title = "T_TOTEM_AIR" })
add(SH, "SHA_CALL", "c", "d", "/cast [{M}] $36936; $66842", { main = 66842 })
-- Totemic Call brings the totems that stand to the shaman (to the cursor, should the game ask for a place)
add(SH, "SHA_TOTEMCALL", "c", nil, "/cast [@cursor] $437009")
add(SH, "SHA_TOTEMS", "c", nil, "/castsequence reset=combat/30 $8075, $8512, $5675, $3599", { main = 3599, title = "T_TOTEM_SEQ" })
add(SH, "SHA_SHIELD", "s", "d", "/cast [{M}] $408510; $324", { main = 324 })
add(SH, "SHA_WEAPON", "s", "d", "/cast [{M}] $8017; [{M2}] $8024; [{M3}] $8033; $8232", { main = 8017, title = "T_WEAPON" })
add(SH, "SHA_WOLF", "s", "d", "/cancelform [form]|/cast [noform] $2645")

-- Mage ------------------------------------------------------------------------------------------
local MA = "MAGE"
-- the channels the damage macros wait for with "do not clip the channel" (Arcane Missiles, Blizzard)
local MAG_CH = { 5143, 10 }
add(MA, "MAG_FROSTBOLT", "x", "d", "{NX}|/cast {X} $116", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_FIREBALL", "x", "d", "{NX}|/cast {X} $133", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_FIREBLAST", "x", "d", "{NX}|/cast {X} $2136", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_SCORCH", "x", nil, "{NX}|/cast {X} $2948", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_MISSILES", "x", "d", "{NX}|/cast {X} $5143", { chan = 5143 })
-- WoW Forever's own mage spells
add(MA, "MAG_ABLAST", "x", "d", "{NX}|/cast {X} $400574", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_AWRATH", "x", nil, "{NX}|/cast {X} $1326079", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_FFB", "x", nil, "{NX}|/cast {X} $401502", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_ICELANCE", "x", nil, "{NX}|/cast {X} $1312002", { chan = MAG_CH, chanOff = true })
add(MA, "MAG_COUNTER", "f", "d", "/cast {F} $2139")
add(MA, "MAG_POLY", "f", "d", "{FS}|/cast {F} $118")
add(MA, "MAG_DECURSE", "h", nil, "/cast {H} $475")
add(MA, "MAG_INTELLECT", "h", "d", "/cast [{M}] $23028; {H} $1459", { main = 1459 })
add(MA, "MAG_DAMPEN", "h", nil, "/cast {H:{M}} $1008; {H} $604", { main = 604 })
add(MA, "MAG_SLOWFALL", "h", nil, "/cast {H} $130")
add(MA, "MAG_NOVA", "c", "d", "/cast [{M}] $1953; $122", { main = 122 })
add(MA, "MAG_CONE", "c", nil, "/cast [{M}] $1449; $120", { main = { 120, 1449 }, chan = MAG_CH, chanOff = true })
add(MA, "MAG_BLIZZARD", "c", nil, "/cast [{M},@cursor] $2120; [@cursor] $10", { main = 10, chan = 10 })
add(MA, "MAG_BLOCK", "c", nil, "/cancelaura $11958|/cast $11958", { main = 11958 })
add(MA, "MAG_WARDS", "c", nil, "/cast [{M}] $6143; $543", { main = { 543, 6143 } })
add(MA, "MAG_BARRIER", "c", nil, "/cast [{M}] $1463; $11426", { main = { 11426, 1463 } })
add(MA, "MAG_POM", "c", nil, "/cast $12043|/cast $11366", { main = 12043 })
add(MA, "MAG_POWER", "c", nil, "/use 13|/use 14|/cast $12042|/cast $11129", { main = { 12042, 11129 } })
add(MA, "MAG_WAND", "c", "d", "/targetenemy [noharm][dead]|/cast {X} !$5019", { title = "T_WAND", chan = MAG_CH, chanOff = true })
add(MA, "MAG_OPENER", "c", nil, "/castsequence reset=combat/target $122, $116, $116", { main = 122, title = "T_OPENER", chan = MAG_CH, chanOff = true })
add(MA, "MAG_ARMOR", "s", "d", "/cast [{M}] $6117; $a1", { main = "a1", alts = { { 7302, 168 } } })
add(MA, "MAG_GEM", "u", "d", "/cast [{M}] $12051|/stopmacro [{M}]|/use &mana", { main = 759, title = "T_MANA_GEM" })
add(MA, "MAG_TELEPORT_A", "u", nil, "/cast [{M}] $3562; [{M2}] $3565; [{M3}] $1297659; $3561",
    { main = { 3561, 3562, 3565 }, title = "T_TELEPORT", faction = "A" })
add(MA, "MAG_TELEPORT_H", "u", nil, "/cast [{M}] $3563; [{M2}] $3566; [{M3}] $1297659; $3567",
    { main = { 3567, 3563, 3566 }, title = "T_TELEPORT", faction = "H" })
add(MA, "MAG_PORTAL_A", "u", nil, "/cast [{M}] $11416; [{M2}] $11419; $10059",
    { main = { 10059, 11416, 11419 }, title = "T_PORTAL", faction = "A" })
add(MA, "MAG_PORTAL_H", "u", nil, "/cast [{M}] $11418; [{M2}] $11420; $11417",
    { main = { 11417, 11418, 11420 }, title = "T_PORTAL", faction = "H" })

-- Warlock ---------------------------------------------------------------------------------------
local WL = "WARLOCK"
-- the channels the damage macros wait for with "do not clip the channel" (Drain Life, Drain Soul, Wrack)
local WLK_CH = { 689, 1120, 1316697 }
add(WL, "WLK_AGONY", "x", "d", "{NX}|/cast {XF} $980", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_CORRUPTION", "x", "d", "{NX}|/cast {XF} $172", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_IMMOLATE", "x", "d", "{NX}|/cast {XF} $348", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_SIPHON", "x", nil, "{NX}|/cast {XF} $18265", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_DRAIN", "x", nil, "{NX}|/cast {X} $689", { chan = 689 })
add(WL, "WLK_SOUL", "x", nil, "{NX}|/cast {X} $1120", { chan = 1120 })
add(WL, "WLK_CURSE", "x", "d", "{NX}|/cast {X:{M}} $702; {X} $P", { main = 702, title = "T_CURSE",
    picks = { { 440892 }, { 702 }, { 704 }, { 1714 }, { 18223 }, { 603 } }, chan = WLK_CH, chanOff = true })
add(WL, "WLK_AMPLIFY", "x", nil, "{NX}|/cast $18288|/cast {X} $P", { main = 18288,
    picks = { { 980 }, { 603 }, { 18223 } }, chan = WLK_CH, chanOff = true })
add(WL, "WLK_SHADOWBURN", "x", nil, "{NX}|/cast {X} $17877", { chan = WLK_CH, chanOff = true })
-- WoW Forever's own warlock spells
add(WL, "WLK_INCINERATE", "x", nil, "{NX}|/cast {X} $412758", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_CONFLAG", "x", nil, "{NX}|/cast {X} $1293817", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_WRACK", "x", nil, "{NX}|/cast {X} $1316697", { chan = 1316697 })
add(WL, "WLK_HAVOC", "x", nil, "{NX}|/cast {X} $1225228", { chan = WLK_CH, chanOff = true })
add(WL, "WLK_FEAR", "f", "d", "{FS}|/cast {F} $5782")
add(WL, "WLK_BANISH", "f", nil, "{FS}|/cast {F} $710")
add(WL, "WLK_SEDUCE", "f", nil, "{FS}|/cast {F} $p6358", { main = 712 })
add(WL, "WLK_SPELLLOCK", "f", nil, "/cast {F} $p19244", { main = 691 })
add(WL, "WLK_COIL", "f", nil, "/cast {F} $6789")
add(WL, "WLK_BREATH", "h", nil, "/cast {H:{M}} $132; {H} $5697", { main = 5697 })
add(WL, "WLK_FIRESHIELD", "h", nil, "/cast {H} $p2947", { main = 688 })
add(WL, "WLK_DEVOUR", "h", nil, "/cast {HX} $p19505", { main = 691 })
add(WL, "WLK_BOLT", "c", "d", "{NX}|/petfollow [{M}]|/stopmacro [{M}]|{PET}|/cast $686", { main = 686, chan = WLK_CH, chanOff = true })
add(WL, "WLK_DOTS", "c", "d", "{PET}|/castsequence reset=target $348, $980, $172, $5019", { main = 172, title = "T_DOTS", chan = WLK_CH, chanOff = true })
add(WL, "WLK_WAND", "c", "d", "/targetenemy [noharm][dead]|/cast {X} !$5019", { title = "T_WAND", chan = WLK_CH, chanOff = true })
add(WL, "WLK_TAP", "c", "d", "/cast [nopet] $697; $1454", { main = 1454 })
add(WL, "WLK_HOWL", "c", nil, "/cast $5484")
add(WL, "WLK_DEMON", "p", "d", "/cast [{M}] $688; [{M2}] $712; [{M3}] $691; $697", { main = 688, title = "T_DEMON" })
-- Fel Domination, then the same demons on the same keys
add(WL, "WLK_FELDOM", "p", nil, "/cast $18708|/cast [{M}] $688; [{M2}] $712; [{M3}] $691; $697", { main = 18708 })
-- the pet attacks the unit under the mouse or the target; with the key it comes back and stays passive
add(WL, "WLK_PET", "p", nil, "/petfollow [{M}]|/petpassive [{M}]|/stopmacro [{M}]|/petattack {X}", { main = 688, title = "T_PET_ATTACK" })
add(WL, "WLK_PETSKILL", "p", nil, "/cast [{M}] $p7812; $p3716", { main = 697, title = "T_PET_SKILL" })
add(WL, "WLK_FUNNEL", "p", nil, "/cast [@pet,exists,nodead] $755")
add(WL, "WLK_HEALTHSTONE", "u", "d", "/cast [{M},nocombat] $6201|/stopmacro [{M}]|/use &hs", { main = 6201, title = "T_HEALTHSTONE" })
add(WL, "WLK_SOULSTONE", "u", nil, "/cast [{M},nocombat] $693|/stopmacro [{M}]|/use {H} &ss", { main = 693, title = "T_SOULSTONE" })

-- Druid -----------------------------------------------------------------------------------------
local DR = "DRUID"
local BEAR, CAT = "%f5487+9634", "%f768"
-- the channels the damage macros wait for with "do not clip the channel" (Hurricane)
local DRU_CH = { 16914 }
add(DR, "DRU_REJUV", "h", "h", "{CF}|/cast {H} $774")
add(DR, "DRU_REGROWTH", "h", "h", "{CF}|/cast {H} $8936")
add(DR, "DRU_TOUCH", "h", "h", "{CF}|/cast {H} $5185")
add(DR, "DRU_SWIFTMEND", "h", nil, "/cast {H} $18562")
add(DR, "DRU_GROWTH", "h", "h", "{CF}|/cast {H} $408120")
add(DR, "DRU_CLEANSE", "h", "h", "{CF}|/cast {H:{M}} $a1; {H} $2782", { main = { 2782, 8946 }, alts = { { 2893, 8946 } },
    title = "T_CLEANSE" })
add(DR, "DRU_MARK", "h", "h", "/cast [{M}] $21849; {H:{M2}} $467; {H} $1126", { main = 1126 })
add(DR, "DRU_INNERVATE", "h", "h", "/cast {H} $29166")
add(DR, "DRU_REBIRTH", "h", "h", "{CF}|/cast {D:combat} $20484; {D} $437138", { main = { 20484, 437138 } })
add(DR, "DRU_MOONFIRE", "x", "d", "{NX}|/cast {XF} $8921", { chan = DRU_CH, chanOff = true })
add(DR, "DRU_SWARM", "x", nil, "{NX}|/cast {XF} $5570", { chan = DRU_CH, chanOff = true })
add(DR, "DRU_FAERIE", "x", "d", "/cast {X:form:" .. BEAR .. "/" .. CAT .. "} $16857; {X} $770", { main = 770 })
add(DR, "DRU_GROWL", "x", "t", "/cast {XF} $6795")
add(DR, "DRU_ROOTS", "f", nil, "{CF}|/cast {F} $339")
add(DR, "DRU_HIBERNATE", "f", nil, "{FS}|{CF}|/cast {F} $2637")
-- WoW Forever's Feral Charge works in cat and bear form; the classic one only in bear form
add(DR, "DRU_CHARGE", "f", "t", "/cast {F:form:" .. BEAR .. "/" .. CAT .. "} $a1", { main = "a1", alts = { { 1238122, 16979 } } })
-- "forms" (off at first): one button for three forms, Maul as a bear, Claw as a cat, else Wrath
add(DR, "DRU_WRATH", "c", "d", "{NX}|{?!forms}{CF}|{?forms}/startattack [form:" .. BEAR .. "/" .. CAT .. "]"
    .. "|{?forms}/cast [form:" .. BEAR .. "] $6807; [form:" .. CAT .. "] $1082; [{M}] $2912; $5176"
    .. "|{?!forms}/cast [{M}] $2912; $5176", { main = 5176, chan = DRU_CH, chanOff = true, off = { forms = true } })
add(DR, "DRU_SHRED", "c", "d", "{NX}|{ATK}|/cast [{M}] $1082; $5221", { main = 1082, title = "T_CAT_ATTACK" })
add(DR, "DRU_RAVAGE", "c", nil, "/cast [{M}] $9005; $6785", { main = { 6785, 9005 } })
add(DR, "DRU_BITE", "c", "d", "{NX}|/cast [{M}] $1079; $a1", { main = 1079, alts = { { 1328618, 22568 } }, title = "T_FINISHER" })
add(DR, "DRU_MAUL", "c", "t", "{ATK}|/cast [{M}] $a1; $6807", { main = 6807, alts = { { 779, 411128 } } })
add(DR, "DRU_LACERATE", "c", "t", "{ATK}|/cast $414647")
add(DR, "DRU_PRIMAL", "c", "t", "{ATK}|/cast $407995")
add(DR, "DRU_SHIFTING", "c", nil, "/cast $1322605")
add(DR, "DRU_ROAR", "c", "t", "/cast [{M}] $5229; $99", { main = 99 })
add(DR, "DRU_TRANQ", "c", nil, "/cast $22812|/cast $740", { main = 740, chan = 740 })
add(DR, "DRU_HURRICANE", "c", nil, "/cast [@cursor] $16914", { chan = 16914 })
add(DR, "DRU_NS", "c", nil, "{CF}|/cast $17116|/cast {H} $5185", { main = 17116 })
add(DR, "DRU_OPENER", "c", nil, "{CF}|/castsequence reset=target $770, $8921, $5176", { main = 8921, title = "T_OPENER", chan = DRU_CH, chanOff = true })
-- a form button only goes into the form: a second press in a fight must never drop a bear out of
-- it. Two options of its own, off at first: "leave" (a second press leaves the form) and "shift"
-- (power shift: a press in the form casts the form again).
add(DR, "DRU_CAT", "s", "d", "{?leave}/cancelform [form:" .. CAT .. "]|{?shift}/cast $768|{?!shift}/cast [noform:" .. CAT .. "] $768",
    { main = 768, off = { leave = true, shift = true } })
add(DR, "DRU_BEAR", "s", "t", "{?leave}/cancelform [form:" .. BEAR .. "]|{?shift}/cast $a1|{?!shift}/cast [noform:" .. BEAR .. "] $a1",
    { main = "a1", alts = { { 9634, 5487 } }, off = { leave = true, shift = true } })
add(DR, "DRU_TRAVEL", "s", "d", "/cast [swimming] !$1066; [outdoors] !$783; !$768", { main = { 783, 1066 }, title = "T_TRAVEL" })
add(DR, "DRU_PROWL", "s", nil, "/cast [noform:" .. CAT .. "] $768|/cast [form:" .. CAT .. "] !$5215", { main = 5215 })
add(DR, "DRU_DASH", "s", nil, "/cast [noform:" .. CAT .. "] !$768|/cast [form:" .. CAT .. "] $1850", { main = 1850 })

-- Every class -----------------------------------------------------------------------------------
local ALL = "ALL"
add(ALL, "ALL_TRINKETS", "u", nil, "/use 13|/use 14", { main = true, title = "T_TRINKETS", note = "N_TRINKETS" })
-- one trinket each, for a player who presses them apart (13 is the upper slot, 14 the lower one)
add(ALL, "ALL_TRINKET1", "u", nil, "/use 13", { main = true, title = "T_TRINKET1", note = "N_TRINKET1" })
add(ALL, "ALL_TRINKET2", "u", nil, "/use 14", { main = true, title = "T_TRINKET2", note = "N_TRINKET2" })
add(ALL, "ALL_RACIAL", "u", nil, "/cast $a1", { main = "a1", title = "T_RACIAL",
    alts = { { 20554, 26296, 26297, 20572, 33697, 33702, 20594, 7744, 20589, 20549, 20580, 20577, 20600 } } })
-- one button to spam at low levels: it only starts the attack, never stops it. A hunter's Auto
-- Shot shoots from afar (the line drops for the others) and up close the melee attack starts.
-- The wand classes have their wand macro instead (PRI_WAND, MAG_WAND, WLK_WAND).
add(ALL, "ALL_ATTACK", "c", "a", "/targetenemy [noharm][dead]|/cast {X} !$75|/startattack {X}",
    { main = true, title = "T_ATTACK", note = "N_ATTACK", pickIcon = { 75 },
      notFor = { PRIEST = true, MAGE = true, WARLOCK = true } })
add(ALL, "ALL_NEXT", "u", nil, "/cleartarget [dead]|/targetenemy [noharm]|{ATK}", { main = true, title = "T_NEXT" })
add(ALL, "ALL_FOCUS", "u", "a", "/clearfocus [{M}]|/focus [{NM}]", { main = true, title = "T_FOCUS" })
add(ALL, "ALL_ASSIST", "u", nil, "/assist [@mouseover,help][]", { main = true, title = "T_ASSIST" })
add(ALL, "ALL_HEARTH", "u", nil, "/use item:6948", { main = true, title = "T_HEARTH" })

ns.MACROS = M

-- The items a macro takes the best of: { item, the spell that makes it }, best first.
ns.ITEMS = {
    -- bought items (any = true: the lowest of the list stands in until the bags hold one)
    pinstant = { { 8928 }, { 8927 }, { 8926 }, { 6950 }, { 6949 }, { 6947 }, any = true },
    pdeadly = { { 8985 }, { 8984 }, { 2893 }, { 2892 }, any = true },
    pwound = { { 10922 }, { 10921 }, { 10920 }, { 10918 }, any = true },
    pcrippling = { { 3776 }, { 3775 }, any = true },
    pmind = { { 9186 }, { 6951 }, { 5237 }, any = true },
    dummy = { { 16023 }, { 4392 }, { 4366 }, any = true },
    mana = { { 8008, 10054 }, { 8007, 10053 }, { 5513, 3552 }, { 5514, 759 } },
    hs = { { 9421, 11730 }, { 5510, 11729 }, { 5509, 5699 }, { 5511, 6202 }, { 5512, 6201 } },
    ss = { { 16896, 20757 }, { 16895, 20756 }, { 16893, 20755 }, { 16892, 20752 }, { 5232, 693 } },
}

-- The talent tabs of each class and the role they play; several roles for one tab are kept.
ns.TAB_ROLES = {
    WARRIOR = { "d", "d", "t" }, PALADIN = { "h", "t", "d" }, HUNTER = { "d", "d", "d" },
    ROGUE = { "d", "d", "d" }, PRIEST = { "h", "h", "d" }, SHAMAN = { "d", "d", "h" },
    MAGE = { "d", "d", "d" }, WARLOCK = { "d", "d", "d" }, DRUID = { "d", "dt", "h" },
}
