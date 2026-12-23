---
name: review-change
description: Use before you open a pull request that changes the code, the rules or the game data of a Gulli module (not only texts, docs or a version). Finds the other places the change needs and the bugs our checks cannot see.
---

# Review a change before its pull request

Most of our bugs were not in the line that changed. They were in the second place that needed the same change, or in a state nobody tried: a fight, a pause, an old save, an answer that came late. CI finds what a machine can. This review looks for the rest.

Read the code as it is, not the description of the change. Keep to what this change touches: about 15 minutes. A finding needs a place and a way to make it go wrong; a feeling is not a finding.

## 1. Which places does it touch

```sh
git fetch -q origin main
python3 tools/review/places.py
```

It names, for this branch, where the same thing also lives and what to ask. Open every `look:` place and answer every `ask:` line with yes, no or "does not apply", and why. Then add what the map cannot know: `grep -rn` the changed function, key and saved field over `Gulli-*/`, `tests/` and `tools/`.

When data was added or corrected, say which modules show, plan with or hide the same thing, and check each one has it.

## 2. Walk the change through these states

Take each new or changed function and ask only the lines that fit it.

- **A fight.** Can this value be hidden (`issecretvalue`) before it is compared, added or used as a key, the class and the spell id too? Is a protected frame touched? Does what was due happen after the fight, or is it lost?
- **Paused and alone.** Does a pause stop a loop that already runs? Does `pause(false)` do what a login does? Is the save at `PLAYER_LOGOUT` still made while paused? Does it work without the hub?
- **Not loaded yet.** An item, name, macro or list that is empty at the login: is "nothing yet" taken for "none", and then saved over good data? Is a refused item (`GET_ITEM_INFO_RECEIVED`, success false) asked for again and again?
- **Late, twice, never.** An answer after the window closed, after a pause, or for the click before: does it reach the right line? What ends the wait when no answer comes? Can a second click act before the bags changed?
- **Between looking and clicking.** What was shown is checked again in the click: the slot, the price, the NPC, the roll.
- **The save.** Broken, older, imported, another character's. Is a new table and each of its entries checked? Does a list grow without an end? Did a key change its form?
- **Rows and numbers.** Is state kept by an id, or by a row number that shifts when the list does?
- **Bursts.** What does a hundred of this event in one frame cost, with the window closed?
- **Others.** A message from a stranger, a name with a surname, a group of the group finder, another addon that replaced the window or global, another module that is off, older or answers with an error. Is an error in a `pcall` told to the log (`ns.Try`)?
- **Money and items.** Unit or stack? Every currency? Is a move between bags, a craft or a purchase in the mail counted as loot? Can something the player needs be sold, deleted or sent?
- **Given back.** A setting, event, alpha, scale or map pin of the game or another addon: is it put back, and only if we took it?
- **What the player reads.** Every text in all eight languages, also keys made from a state; German and Russian fit; a number that is a guess says so.

## 3. Is it tested, and does the test tell the truth

- The new case fails without the change. Try it in a copy, so nobody's work is moved: `git worktree add /tmp/review-old origin/main`, copy the new test there, run it, then `git worktree remove --force /tmp/review-old`.
- The fake client does what the game does: it answers later, refuses, has items it does not know. A fake that offers a call the client lacks hides the bug (`python3 tools/apicheck/check.py`).
- A bug fix has its guard (step 5 of the [file-issue skill](../file-issue/SKILL.md)).
- Run `sh tools/ci/tests.sh -q`, `python3 tools/ci/patterns.py` and `python3 tools/ci/texts.py`.

## 4. Report

List the findings, the worst first: `file:line`, what goes wrong, and the steps that lead there. Then one line per place of step 1: changed, or not needed and why. Say what only the game can show. No praise, no style notes.

The author fixes each finding or says why it stays, and puts the result into the pull request as a `## Reviewed places` section.
