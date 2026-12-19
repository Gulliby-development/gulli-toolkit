"""Boss names of the Dungeon Journal in every language of the addon (owner's request of 2026-12-19).

    python3 tools/dungeonprep/boss_names.py              write Gulli-DungeonPrep/JournalNames_<lang>.lua
    python3 tools/dungeonprep/boss_names.py missing      the npc ids of the journal with no names yet
    python3 tools/dungeonprep/boss_names.py untranslated the ones Wowhead had only in English
    python3 tools/dungeonprep/boss_names.py merge <json> take a new read of Wowhead into the snapshot

The names are the game's own: QuestieDB's l10n lookups (Classic, then Forever) for the classic
bosses, and Wowhead's WoW Forever pages in each language for the rest (its tooltip
service, nether.wowhead.com/forever/<de|es|fr|pt|ru|cn>/tooltip/npc/<id>), on a player's computer
since Wowhead refuses servers: boss-names.json keeps them as npc -> lang -> [name, title]. The
read is a small script in the browser (READ_JS below, with the ids of `missing`), whose answer
`merge` takes. Polish has no game client, so its names are ours (boss-names-pl.json, npc ->
[name, title]): a proper name stays as it is, a title or an epithet is translated.

The journal names an entry of two bosses fought as one "A and B" (D.also), or by the fight
(the third value of build_journal.MERGE). Such an entry gets its name here from the names of its
bosses, joined by the language's word for "and", or from ENTRIES where no creature carries it.
build_journal.py runs this after it writes JournalData.lua. The snapshots are untrusted text,
only read as JSON.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(HERE, "..", "..", "Gulli-DungeonPrep")
JOURNAL = os.path.join(ADDON, "JournalData.lua")
SNAPSHOT = os.path.join(HERE, "boss-names.json")
POLISH = os.path.join(HERE, "boss-names-pl.json")
LANGS = ("de", "es", "fr", "pl", "pt", "ru", "zh")
# Wowhead's language path for each of ours ("" is English).
WOWHEAD = {"en": "", "de": "de", "es": "es", "fr": "fr", "pt": "pt", "ru": "ru", "zh": "cn"}
AND = {"en": " and ", "de": " und ", "es": " y ", "fr": " et ", "pl": " i ", "pt": " e ", "ru": " и ", "zh": "和"}

READ_JS = r"""
// Paste into a tab on www.wowhead.com; set IDS first. Leaves the answer in window.__names.
window.__names = {}; (async () => {
  for (const id of IDS) for (const l of ["en","de","es","fr","pt","ru","cn"]) {
    const u = "https://nether.wowhead.com/forever/" + (l === "en" ? "" : l + "/") + "tooltip/npc/" + id;
    try { const j = await (await fetch(u)).json();
      const rows = [...(j.tooltip || "").matchAll(/<td>(.*?)<\/td>/g)].map(m => m[1].replace(/<[^>]+>/g, ""));
      (window.__names[id] ||= {})[l] = [j.name || "", rows.length >= 3 ? rows[1] : ""]; } catch (e) {}
    await new Promise(s => setTimeout(s, 60));
  } window.__namesDone = true; })();
"""


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def clean(s):
    """A name as the game shows it: Wowhead's non-breaking spaces become plain ones."""
    if not isinstance(s, str):
        return ""
    s = s.replace("\u00a0", " ").replace("&#039;", "'").replace("&quot;", '"').replace("&amp;", "&")
    s = re.sub(r"<[^>]+>", "", s)
    s = re.sub(r"\s+", " ", s).strip()[:120]
    # Wowhead shows a name it has no translation for in brackets: the game's own is not known yet
    return "" if s.startswith("[") and s.endswith("]") else s


def journal():
    """The journal's entries and partners: ({npc: (english name, english title)}, {main: [(npc, name)]})."""
    text = open(JOURNAL, encoding="utf-8").read()
    start = text.index("D.boss = {")
    body = text[start:text.index("\nD.walk", start)]
    rows = {}
    for m in re.finditer(r'^\{(\d+),"((?:[^"\\]|\\.)*)","((?:[^"\\]|\\.)*)"', body, re.M):
        rows[int(m.group(1))] = (m.group(2).replace('\\"', '"'), m.group(3).replace('\\"', '"'))
    also = {}
    if "D.also = {" in text:
        at = text.index("D.also = {")
        for m in re.finditer(r"^\[(\d+)\] = \{(.*)\},$", text[at:text.index("\n}", at)], re.M):
            also[int(m.group(1))] = [(int(n), name) for n, name in re.findall(r'\{(\d+),\d+,"([^"]*)"\}', m.group(2))]
    return rows, also


def npc_ids():
    rows, also = journal()
    ids = set(rows)
    for parts in also.values():
        ids |= {n for n, _ in parts}
    return sorted(ids)


def creature(names, polish, npc, lang):
    """[name, title] of one creature in a language, or None (also while Wowhead has no translation)."""
    if lang == "pl":
        got = polish.get(str(npc))
    else:
        got = (names.get(str(npc)) or {}).get(lang)
    if not isinstance(got, list) or not got or not clean(got[0]):
        return None
    return [clean(got[0]), clean(got[1]) if len(got) > 1 else ""]


def entry_name(names, polish, npc, english, partners, lang):
    """The name of a journal entry of several bosses in a language, or None."""
    en_of = {}
    for n in [npc] + [p for p, _ in partners]:
        got = (names.get(str(n)) or {}).get("en")
        if isinstance(got, list) and got:
            en_of[clean(got[0])] = n
    for p, pname in partners:
        en_of.setdefault(pname, p)
    # an entry named by one of its creatures (Avatar of Hakkar, Time-Lost Battalion)
    if english in en_of:
        got = creature(names, polish, en_of[english], lang)
        return got and got[0]
    # "A and B": each part by its creature
    parts = english.split(" and ")
    if len(parts) > 1 and all(p in en_of for p in parts):
        local = [creature(names, polish, en_of[p], lang) for p in parts]
        if all(local):
            return AND[lang].join(x[0] for x in local)
    # a fight no creature names: ENTRIES of the Polish file or the snapshot
    entries = (polish if lang == "pl" else names).get("_entries") or {}
    got = (entries.get(english) or {}).get(lang) if lang != "pl" else entries.get(english)
    return clean(got) or None


def build():
    names, polish = load(SNAPSHOT), load(POLISH)
    rows, also = journal()
    partners = {p for parts in also.values() for p, _ in parts}
    for lang in LANGS:
        boss, npc_own, tag = {}, {}, {}
        for npc, (english, title) in sorted(rows.items()):
            own = creature(names, polish, npc, lang)
            en = creature(names, polish, npc, "en") if lang != "pl" else None
            # a creature whose English name is not the entry's (an encounter named apart, a
            # boss the journal names in full) gives the entry nothing; nor does a title it lacks
            same = lang == "pl" or (en is not None and en[0] == english)
            if npc not in also and not same:
                own = own and ["", ""]
            if own and lang != "pl" and not (en and en[1] == title):
                own = [own[0], ""]
            if npc in also:
                name = entry_name(names, polish, npc, english, also[npc], lang)
                if name:
                    boss[npc] = name
                if own and own[0] and lang != "pl":  # the target macro's name: no Polish client
                    npc_own[npc] = own[0]
            elif own and own[0]:
                boss[npc] = own[0]
            if title and own and own[1]:
                tag[npc] = own[1]
        for npc in sorted(partners - set(rows)):
            own = creature(names, polish, npc, lang)
            if own:
                boss[npc] = own[0]
        lines = [
            "-- Generated by tools/dungeonprep/boss_names.py from the game's names (QuestieDB, Wowhead) in this language"
            + (" (Polish: ours)" if lang == "pl" else "") + ". Do not edit.",
            "local _, ns = ...",
            'if ns.lang ~= "%s" then return end' % lang,
            "local D = ns.Data",
            "if type(D.L) ~= \"table\" then D.L = {} end",
            "-- boss: the name of a journal entry; npc: the creature's own where the entry's differs; tag: its title.",
        ]
        for kind, got in (("boss", boss), ("npc", npc_own), ("tag", tag)):
            lines.append("D.L.%s = {" % kind)
            lines.extend("[%d] = %s," % (n, lua_str(got[n])) for n in sorted(got))
            lines.append("}")
        path = os.path.join(ADDON, "JournalNames_%s.lua" % lang)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
    miss = missing()
    if miss:
        print("boss names missing for %d npcs: %s" % (len(miss), " ".join(map(str, miss[:20]))))
    print("wrote JournalNames_<lang>.lua")


def missing():
    """Journal npcs never read in some language of the game, or without a Polish one. A name read
    empty is one Wowhead had no translation for (the newest raids): `untranslated` lists those."""
    names, polish = load(SNAPSHOT), load(POLISH)
    out = []
    for npc in npc_ids():
        got = names.get(str(npc)) or {}
        if any(not isinstance(got.get(l), list) for l in WOWHEAD) or str(npc) not in polish:
            out.append(npc)
    return out


def untranslated():
    """Journal npcs whose name Wowhead had in English only when it was read: read them again later."""
    names = load(SNAPSHOT)
    return [npc for npc in npc_ids() if any(not ((names.get(str(npc)) or {}).get(l) or [""])[0] for l in WOWHEAD)]


def merge(path):
    """Takes a read of the browser (window.__names: npc -> Wowhead language -> [name, title])."""
    names = load(SNAPSHOT)
    with open(path, encoding="utf-8") as f:
        got = json.load(f)
    back = {v: k for k, v in WOWHEAD.items()}
    back["en"] = "en"
    n = 0
    for npc, langs in got.items():
        if not str(npc).isdigit() or not isinstance(langs, dict):
            continue
        row = names.setdefault(str(int(npc)), {})
        for wl, pair in langs.items():
            lang = back.get(wl)
            if lang and isinstance(pair, list) and pair:
                row[lang] = [clean(pair[0]), clean(pair[1]) if len(pair) > 1 else ""]
                n += 1
    with open(SNAPSHOT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(names, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print("merged %d names into %s" % (n, os.path.relpath(SNAPSHOT)))


def main(argv):
    if argv[:1] == ["missing"]:
        print(" ".join(map(str, missing())))
    elif argv[:1] == ["untranslated"]:
        print(" ".join(map(str, untranslated())))
    elif argv[:1] == ["merge"] and len(argv) > 1:
        merge(argv[1])
    elif argv[:1] == ["js"]:
        print(READ_JS)
    else:
        build()


if __name__ == "__main__":
    main(sys.argv[1:])
