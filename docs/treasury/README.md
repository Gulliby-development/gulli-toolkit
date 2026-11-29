<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Treasury</h1>

<p align="center"><b>Every recipe and every reputation reward outside the dungeons, in one window.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Treasury-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The Professions page" width="380"> <img src="reputations.png" alt="The Reputations page" width="380"></p>

---

Treasury is a catalog for WoW Forever. It shows what the game gives outside the dungeons: the recipes of every profession and the rewards of every reputation. It knows your character, so it also says what you already have, what you can get now and what you still need for the rest.

## Features

- **A lot on one screen.** One line per recipe, in two columns: about forty recipes without scrolling. The rest is on the mouse: point at a row and the tooltip shows the skill, the source, the price and the reagents.
- **Every profession.** All nine professions, also the ones you do not have, one by one or **All professions** at once: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Tailoring, Cooking, First Aid and Mining. More than 2000 recipes, with WoW Forever's own ones.
- **Filter by slot.** Pick a slot in the list on top: head, shoulders, weapon, bag and so on. You see only the recipes for that slot. For Enchanting the slot is where the enchant goes. With **All professions** you see everything any profession makes for that slot.
- **Where a recipe comes from.** Each row names its source and the skill it needs. The tooltip adds the trainer's price, the vendor's place or the standing a faction asks for.
- **What stands in your way.** A dot marks each row: green for what you have, yellow for what you can get now, red for what needs more skill or reputation. The tooltip says it in words. Another character of yours that knows the recipe is named too.
- **Reputations as a ladder.** Pick a faction and see what it gives at Neutral, Friendly, Honored, Revered and Exalted. A line marks where you are now and how much is left to the next standing.
- **Factions in order.** The trade camp is on top with a star. Then come the factions that sell recipes, the other ones, the battleground factions and the cities, each group from the highest level down. Right-click a faction in the list to give it a star of your own.
- **The trade camp by profession.** The Azeroth Commerce Authority and Durotar Supply and Logistics sell hundreds of patterns for Merchant's Favor. A list on top shows only the patterns of one profession.
- **Three states.** **All**, **Missing** (what you do not have) and **Can get now**. The search finds a recipe or a reward by its name.
- **Wish list.** Click a row and press **Want**. The **Wish list** page sorts your wishes: can get now, needs skill or reputation, to find, and what you have by now.
- **Show on map.** Click a row: for a vendor with a known place, **Show on map** puts a pin on the world map.
- **Wowhead.** A button shows the link to the Wowhead page, ready to copy.

Treasury only reads the game. It never buys, learns or crafts anything.

## Install

Download `Gulli-Treasury-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

Treasury works on its own. With the Gulli Toolkit hub it also shows in `/gulli`.

## How to use it

1. Type `/gtr`.
2. On **Professions**, pick a profession (or **All professions**) and a slot in the lists on top.
3. Point at a row to read everything about it. Click it for **Show on map**, **Want** and **Wowhead**.
4. On **Reputations**, pick a faction to see its ladder.
5. Press **Want** on what you are after, and look at the **Wish list** from time to time.

`/gtr rep` opens the reputations, `/gtr want` the wish list, `/gtr reset` clears the wish list and the filter.

## FAQ

<details>
<summary><b>Why does a recipe I know show as not learned?</b></summary>

The game tells an addon about your recipes only after you opened that profession's window. Open it once, and Treasury remembers.
</details>

<details>
<summary><b>Where are the dungeon drops?</b></summary>

Not here. Treasury is for what you get outside the dungeons. For bosses and their loot use Dungeon Journal.
</details>

<details>
<summary><b>Where are the PvP rewards, the sets and the world events?</b></summary>

They are planned. The first version has the professions, the reputations and the wish list.
</details>

<details>
<summary><b>A recipe or a reward is missing or wrong. What can I do?</b></summary>

Tell us on GitHub. WoW Forever changes often, and the data gets there with a delay.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

<details>
<summary><b>Technical details</b></summary>

`Data.lua` is built by `tools/treasury/build_data.py`. The recipes, their skill levels and their sources come from the WoW Forever profession pages of [Wowhead](https://www.wowhead.com/forever) and the [QuestieDB](https://github.com/Questie/QuestieDB) data (through Craft Profit's data). The reputation rewards, their prices and the vendors' places come from the WoW Forever data of [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings). What your character knows is read from the game.
</details>
