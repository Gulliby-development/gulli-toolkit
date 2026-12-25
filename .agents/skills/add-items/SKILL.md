---
name: add-items
description: Use every time you put an item id into a Gulli addon (a hand-made list, a generator's extra rows, a test's sample item a module offers) or the owner asks to add a consumable, food, reagent, reward or any item. Checks that WoW Forever really gives the item before it goes in.
---

# Add an item only when WoW Forever gives it

The WoW Forever client knows every item of classic and of Season of Discovery, also the ones the game never gives: Zul'Gurub's oils, Molten Core's recipes, the SoD cooking. A guide, a sim, Wowhead's item page or the client's own item list naming an item proves nothing. Buff Advisor 1.5.1 offered Brilliant Mana Oil and Brilliant Wizard Oil this way, while Atlas Treasury already knew their recipes are not in the game (owner's report of 2026-12-17).

## 1. Look every id up

```sh
python3 tools/items/check.py <id> [<id> ...]
```

Each id gets one state:

- `live`: AllTheThings names it in its live WoW Forever code. Fine.
- `questie`: QuestieDB's Forever data has a source for it (a drop, a vendor, a quest). Fine.
- `dead`: AllTheThings keeps it only commented out or in its `.nyi` folder, or Atlas Treasury's `Data.gone` marks every recipe that makes it. **Never add it.** Tell the owner it is not in the game.
- `unlisted`: the client has it and no source says where it comes from. Do not add it yet: find where it comes from (Wowhead's WoW Forever page of the item and its comments, the owner's screenshot from the game). Only with a source does it go into `ALLOW` of `tools/items/check.py`, with that source in words. Conjured and class-made items (mage food, healthstones) go there too.
- `missing`: the client does not have it: a wrong id. Find the right one.

Look up every id of a set of items, not only the new one: a list that stays is checked again in CI.

## 2. Add it

- A hand-made list of item ids in a module that is not in `LISTS` of `tools/items/check.py` yet gets its row there (file, where the table starts, how to read its ids), so CI checks it from now on. A list that only keeps items (never offers, recommends, buys or uses them, such as QuestCleaner's `PERMANENT`) is not checked.
- A generator that adds items by hand (`EXTRA` rows) drops what `check.status` says is not given, as `tools/buffadvisor/build_data.py` does.
- A test or a preview scene uses items the game gives, so a sample never teaches a wrong item.

## 3. Check before the pull request

```sh
python3 tools/items/check.py
```

It reads every list of `LISTS` and fails on an item the game does not give. CI runs it on every pull request, and the weekly game data job runs it after it rebuilt `tools/items/forever-items.json` from the newest AllTheThings and QuestieDB. When it fails there, a source changed its mind: take the item out (or fix Atlas Treasury when it is wrong), never quiet the check.

When the check is wrong about an item (the owner sees it in the game), the fix is in its source: Atlas Treasury's `gone` rules in `tools/treasury/build_data.py`, or `ALLOW` with the source in words. Data added to one module reaches every module that shows the same item (the cross-module data rule of AGENTS.md).
