---
name: file-issue
description: Use every time you open or update a GitHub issue for a Gulli Toolkit bug (the core or any module). Finds the root cause, sweeps the code for every other place with the same or a neighbouring defect, and files issues that cover all of them.
---

# File an issue with a sibling sweep

A fix that changes only the place where a bug showed up often leaves copies of the bug behind: the same check in another rule, another view or the old API fallback. This skill makes the issue name every affected place before anyone starts the fix.

Run it before you create or extend any Bug issue. Keep the sweep small: about 15 minutes or 20 tool calls. It is research, not a fix.

## 1. Name the root cause

Read the code at the point of failure until you can say in one sentence which rule or computation is wrong. Name the rule, not only the symptom. For example, "an item counts as needed only when its name is in the objectives, not in the quest description", not "the addon deleted my letter".

## 2. Sweep for every occurrence

Start with the machine: `python3 tools/ci/patterns.py` (the bugs we already had), `grep -rn` over `Gulli-*/` for the function, the constant, the text key and the field, and `python3 tools/review/places.py` once you changed something. Then search current `main` for each kind of sibling that fits the bug:

- **The same call in every module.** 33 folders were written from each other: a wrong game call, name comparison, bag or bank list or string cut in one is often in five more. Search all of them, not the module of the report.
- **Copies of the rule.** Other places that decide the same thing their own way (`tests/shared/test.lua` names the known ones), and the generator that writes the data again next week.
- **API paths.** The `C_` function, the old global behind it, and whether the WoW Forever client has either (`tools/apicheck`). Does the fake client give something the real one lacks?
- **States of the module.** Paused, paused at the login and switched on later, alone without the hub, docked in the hub, its window never opened.
- **States of the game.** In a fight (hidden values, protected frames), at the login before data is loaded, an item the client does not know yet or never will, a place left by walking away, a `/reload`, a logout inside a dungeon.
- **Answers.** Late, for another click, twice, or never.
- **Saves.** Empty, older, broken, of another character, imported from another account.
- **Players.** A name with a surname, an empty realm, a group of the group finder, a sender outside the group.
- **Languages.** Every table in `Locales.lua`, Cyrillic and accented letters in a search or a cut, keys made from a state (`L["KIND_" .. x]`).
- **Views and input.** Every page of the window, the hub, a frame on the screen, the hub's Setup and Tweaks pages; mouse, touch and a small 4:3 screen.
- **Edge cases of earlier fixes.** Check `git log -S<symbol>` and recent `bugfix/` merges on the same code for an empty list, a first-match-wins lookup or a name that is part of another name.

Sort each place you check into one of three groups:

- **same defect:** it goes into this issue's scope;
- **related but different:** it gets its own issue, linked from this one;
- **checked, not affected:** list it with the reason.

## 3. Check for duplicates

Search open issues and issues closed in the last two weeks by function, file and text. If a closed fix did not hold, link it and say which place it missed.

## 4. Write the issue

Follow the rules in `AGENTS.md`: the issue type, the labels and the `Priority: P0|P1|P2` first line. The body has these sections:

- **Problem:** the root cause in one or two sentences, with the evidence (steps, the Lua error, a screenshot, the quest and the item).
- **Where:** every affected `file:line` on current `main`, with the sibling places.
- **Scenario:** the quest log, the bags and the clicks that lead to the wrong behaviour.
- **Sweep:** what you searched, the same-defect places, the linked related issues, and the places checked and not affected.
- **Suggested fix:** prefer one shared rule that all places use over a separate patch at each place.
- **Tests:** a case in `tests/<name>/test.lua` that fails without the fix, or the steps in the game for a window bug.
- **Guard:** the check that would have caught the whole class, see step 5.
- **Maintainability:** when the fix adds a shared rule or a table that later code must use or extend, name the rule for `AGENTS.md`. Otherwise write `None`.

## 5. Choose the guard

A test stops this bug; a guard stops the next one like it. Take the first that fits:

1. **The code cannot be written wrong any more:** one shared function (`Game.lua`, `Skin.lua`) that every place uses.
2. **A line that is always wrong** (a call the client lacks, a hand-made bank list): a row in `RULES` of `tools/ci/patterns.py`, or in `CLASSIC_ONLY` of `tools/apicheck/check.py`.
3. **Two places that must say the same:** a case in `tests/shared/test.lua`.
4. **A kind of input** (hidden values, a broken save, a missing answer): `tools/fuzz/fuzz.lua`, so every module gets it.
5. **The fake client was kinder than the game:** make the fake refuse, delay or leave out the same thing (`tests/protected.lua`, `tests/<name>/wow.lua`).
6. **Only a reader can tell:** a row in `tools/review/impact.json` (a second place to look at) or a line in the `review-change` skill.

Try the guard on the code before the fix: it must fail there. Write `None` and the reason when none fits, such as a wrong number in the data.

## 6. When you fix an issue filed this way

Fix every place listed under **Where**. If the issue names a rule under **Maintainability**, add it to `AGENTS.md` in the same pull request. Before you open the pull request, run the sweep searches again on the branch. Fix a new place in the same pull request, or open its own issue and link it.

Report it in a `## Sweep` section of the pull request description:

- each place from **Where**, fixed;
- each new place the second sweep found: fixed here, or the new issue's number;
- the places you checked that are not affected, with the reason.
