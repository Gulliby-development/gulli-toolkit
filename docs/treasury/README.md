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

- **Every profession.** All nine professions, also the ones you do not have: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Tailoring, Cooking, First Aid and Mining. More than 2000 recipes, with WoW Forever's own ones.
- **Filter by slot.** Pick a slot on the left: head, shoulders, weapon, bag and so on. You see only the recipes for that slot. For Enchanting the slot is where the enchant goes.
- **Where a recipe comes from.** Each recipe names its source: the trainer with the price, a vendor with the place, a reputation with the standing, a quest or a drop.
- **What stands in your way.** Each line says it in a word: learned, can get now, needs skill 250, needs Honored, no profession. Another character of yours that knows the recipe is named too.
- **Skill levels on the mouse.** Point at a recipe: the tooltip shows the skill to learn it and where it turns yellow, green and grey.
- **Reputations as a ladder.** Pick a faction and see what it gives at Neutral, Friendly, Honored, Revered and Exalted. A line marks where you are now and how much is left to the next standing.
- **Factions in groups.** The list starts with your favourites. Then come the trade camps, the factions of level 55 and up, the ones for levelling, PvP and the cities. Higher levels stand higher in each group.
- **Favourites.** Press the star over a faction's ladder to keep it at the top. The trade camp of your side is a favourite from the start.
- **The trade camp by profession.** The Azeroth Commerce Authority and Durotar Supply and Logistics sell hundreds of patterns for Merchant's Favor. The icons over the list show only the patterns of one profession.
- **Three quick filters.** **All**, **Missing** (what you do not have) and **Can get now**. The search finds a recipe or a reward by its name.
- **Wish list.** Press **Want** on anything. The **Wish list** page sorts your wishes: can get now, needs skill or reputation, to find, and what you have by now.
- **Show on map.** For a vendor with a known place, one click puts a pin on the world map.
- **Wowhead.** A button shows the link to the Wowhead page, ready to copy.

Treasury only reads the game. It never buys, learns or crafts anything.

## Install

Download `Gulli-Treasury-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

Treasury works on its own. With the Gulli Toolkit hub it also shows in `/gulli`.

## How to use it

1. Type `/gtr`.
2. On **Professions**, pick a profession and then a slot.
3. On **Reputations**, pick a faction to see its ladder.
4. Press **Want** on what you are after, and look at the **Wish list** from time to time.

`/gtr rep` opens the reputations, `/gtr want` the wish list, `/gtr reset` clears the wish list, the filter and the favourites (the trade camp gets its star back).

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
