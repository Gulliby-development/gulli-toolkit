<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Legacy</h1>

<p align="center"><b>Shows the fastest next steps to your Legacy points and to the next reward of the Progress Track.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Legacy-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="560"></p>

---

WoW Forever gives a Legacy point for each of its 65 Legacy challenges: class levels, professions, dungeons, raids, PvP and more. Which one is the quickest to get next? Gulli Legacy tells you.

## Features

- **Next steps, fastest first.** Every open challenge with the time it should take: the levels to go at your pace, the skill points to go, the dungeons you still miss, the areas still dark on the map. The fastest is on top.
- **Your level counts.** A step you are too low for (Lord Valthalak needs level 60, Artisan skill level 35, a raid level 60) adds the levelling to its time and says so, so it moves down the list.
- **Your real pace.** With Gulli XP the level steps use your own XP per hour. Without it, a usual pace for each level.
- **The Progress Track.** Your points out of 65, the rewards at 15, 25, 40 and 55 points, and how many points are still free to spend on this character (16 at most).
- **A goal.** Pick a reward of the track. Gulli Legacy lists the fastest steps that reach it and the time they take together, and under them **More ideas**: the next fastest steps, so you can pick the ones you like best.
- **PvP too.** PvP ranks, Field of Honor and the battleground reputations get a time: the rank points still to go, the Field of Honor quests this character has not done yet (the old weeks stay open), and the week the next rank or quest opens. Rank 2 or an open Field of Honor week often comes first.
- **All your characters.** Each character you log in is saved. A step can be faster on another character (three levels on your warlock), and a class you have no character of is a new point too.
- **Help from other modules.** A button on a step opens the module that helps: Craft Profit for a profession, Bulletin Board to find a group for a dungeon, XP for your pace.
- **How to do it.** Click a step or a challenge. Its page tells you what to do and where to go, lists what is left (the dungeons, the zones and areas still to explore, each zone with its levels, the ones for your level first), and gives a Wowhead link to copy.
- **Where to explore.** For Explore Azeroth, point at a zone on the challenge's page: it lists every dark area with its map coordinates. Click the zone, and a map pin (and TomTom's arrow, if you have TomTom) leads you to the nearest dark area. When the game counts it, the pin moves on to the next one. Or type `/glg explore` in the zone you stand in.
- **Beside the game's window.** When you open the game's Legacy window, a small window opens on its right and closes with it. It shows the track up to the next reward and your next five steps: the pinned ones first, then the fastest. A click on a step shows it in the game's window. **Full window** opens the whole navigator in the middle of the screen. Turn off **Beside the Legacy window** in Settings if you do not want that.

<p align="center"><img src="compact.png" alt="The small window beside the game's Legacy window" width="416"></p>
- **A tracker on the screen.** Pin the steps you work on. Without pins it shows the first three. It starts hidden: turn it on and place it in **Unlock frames** in `/gulli` (not in the module's window).
- **A notice for each new point**, also in the Recent list of the toolkit.
- **In game:** a step opens the game's own Legacy window at its challenge.
- **You choose** what it suggests: dungeons, raids, PvP, other characters, a new class.

<p align="center"><img src="detail.png" alt="How to do a challenge" width="560"></p>

<p align="center"><img src="tracker.png" alt="The tracker" width="380"></p>

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Legacy comes with it.

**By hand:** download `Gulli-Legacy-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. Type `/glg`, or open **Legacy** in `/gulli`. **Plan** shows the track and your next steps.
2. **Change goal** walks through the rewards of the track. **Pin** puts a step on the tracker. **In game** opens it in the game's Legacy window, with the small window beside it.
3. Click a step for its page: how to do it, what is left and a Wowhead link. **Back** returns.
4. **Characters** shows the fastest step of each character. **Challenges** lists all of them, the most finished on top; sort them by **Progress**, **Type** or **Name**. **Settings** has the switches.
5. `/glg game` opens the game's Legacy window. `/glg explore` pins the nearest dark area of the zone you are in, and `/glg stop` takes the pin away.

## FAQ

<details>
<summary><b>Where do the explore coordinates come from?</b></summary>

From [Explore Azeroth Forever](https://github.com/brikr/ExploreAzerothForever) by Brik (MIT License). It reads the game's map files: the ground itself says which area you are in, so the spot is where the game really counts the area. The Undercity is inside a city, so it has no spot: walk into it.
</details>

<details>
<summary><b>The list is empty</b></summary>

The game sends the achievements a few seconds after you log in. Wait a moment. If it stays empty, open the game's Legacy window once.
</details>

<details>
<summary><b>Where are my other characters?</b></summary>

Log in with each character once. Gulli Legacy saves its level and professions then.
</details>

<details>
<summary><b>How exact are the times?</b></summary>

They are estimates. Levels use your pace from Gulli XP when it has seen 15 minutes of play, else a usual pace. A skill point counts 45 seconds, a dungeon an hour with finding the group, a raid boss 20 minutes. A PvP rank counts 150 rank points a won battleground (half the games won) and the Field of Honor quests first, a Field of Honor week its objectives, a reputation 1200 a hour. A step that waits for a later PvP week comes after the ones you can do now.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

<details>
<summary><b>Technical details</b></summary>

The challenges are the game's achievements that give Legacy points (`C_Traits.GetTraitCurrencyForAchievement`, currency 4225). The points come from the Progress Track renown (faction 2802) and the Legacy trees (`C_Traits.GetTreeCurrencyInfo`). Gulli Legacy only reads. It never spends points.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
