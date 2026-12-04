<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-InstanceLimit</h1>

<p align="center"><b>Counts your dungeon entries this hour and shows when the next one is free.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=InstanceLimit-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="560"></p>

---

The game lets you enter only a few new dungeons per hour. Gulli Instance Limit counts them for you, so you never stand at the portal and see "You have entered too many instances".

## Features

- **Entries left.** A small counter on screen shows how many entries you have left this hour, for example 3/5.
- **When the next one is free.** It shows the time until the oldest entry stops counting.
- **Smart counting.** Going out and back into the same dungeon does not count again. A reset or a new group does, also a reset someone else made with the game's own menu: the addon sees it when a boss you already killed dies again.
- **The slots of the hour.** The window shows one slot for each entry. A used slot names the dungeon and the time until it is free again. Below is the list of your runs of the last 24 hours, grouped by character.
- **"Entry free again".** A sound and a chat line when you can enter a dungeon again. You can also get a warning when only a few entries are left.
- **Learns the real limit.** The addon starts with 5 entries per hour. If the game says "too many instances" earlier, or lets you in more often, the addon changes the number by itself. There is nothing to set.
- **Run stats.** Time inside, XP, money, kills and deaths for each run, with a short line in chat when you leave.
- **Run journal.** The **Runs** page keeps your last runs, so you can compare them: how long each run took, when each boss died (its split time), your deaths, gold, XP and the rare or epic items you looted. Pick one dungeon to see your best and average time, how far each run and each boss is behind your best, and your gold per hour. Point at a run to see every boss by name and every item.
- **Works with your group.** When you lead the group and reset, with **Reset dungeons** or the game's own menu, the group gets a chat line, and group members with the addon also reset their counters. They share how many entries they have left, so you see it for every member. Reset works at once, like the game's own menu: someone still inside keeps the old copy, and the others get a new one.
- **Your counter, your way.** Show it always or only in a group or dungeon; hide it in **Unlock frames** in `/gulli`. Change its size and opacity. It gets a red edge at 0.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Instance Limit comes with it.

**By hand:** download `Gulli-InstanceLimit-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. The counter works on its own after you install it.
2. Type `/gil` to see the list. **Runs** is your run journal. **Settings** has the alerts, group and counter options. `/gil status` prints one line in chat.
3. The counter shows the entries left with one mark per entry. Click it to open the window. It starts hidden: turn it on and place it in **Unlock frames** in `/gulli` (not in the module's window). When an entry is free again, a card at the top of the screen tells you.

## FAQ

<details>
<summary><b>Is the limit really 5 per hour?</b></summary>

Yes. Blizzard's hotfix of November 20, 2026 says it: you can reset and enter each dungeon at most 5 times per hour (it was 10 before). The addon starts with 5 and still corrects itself if the game shows another number. Nobody has confirmed a limit per day in WoW Forever, so the addon does not count one.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
