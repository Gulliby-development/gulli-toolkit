<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Chores</h1>

<p align="center"><b>A to-do list for each character: rested XP, mail, crafting cooldowns, the trainer, repairs and bag space.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Chores-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="560"></p>

---

You have many characters. Gulli Chores remembers what waits for each of them.

## Features

- **Every character.** Each one saves its state when you play it.
- **What waits.** Mail with items or money that runs out soon, ready crafting cooldowns (transmutes, Mooncloth, Cured Rugged Hide, the Salt Shaker), new spells at the trainer (on even levels), a profession at its rank limit, new mail, full rested XP, gear to repair and full bags.
- **Rested XP keeps growing** while you are away, and the card tells you when it is full.
- **The card** of a character: four tiles with rested XP, money, the hearthstone and its home, and played time; each profession with a bar (yellow when the rank is full and the trainer waits), and under it its crafting cooldowns: **Ready**, or how long they still need; letters with items, cash on delivery letters and saved raids when there are some. Write a **note** (bank, crafter...).
- **Cooldowns:** the crafting cooldowns of all your characters in one list, the ready ones first. Log in, craft, log out, go to the next one. On top: how many are ready and how many characters you need to visit. Tap a row to open that character. Transmutes, Mooncloth, Cured Rugged Hide and the Salt Shaker are known; a cooldown of another recipe joins when you open that profession's window while it runs, or when [Craft Profit](../craftprofit/README.md) has seen it. Red is the time left, green is **Ready**.
- **Overview:** every character in one table: level, rested XP, money, gear, free slots, next cooldown and tasks. Tap a column head to sort. Colours show what needs you: gear from 90% and more than 10 free slots are green, gear under your repair limit, fewer than 5 slots and 6 or more tasks are red, the rest in between is yellow. Money shows in gold, silver and copper colours. Under it, your money per region (EU, US or CH: WoW Forever has no realms).
- Show **All** characters, **This region** or **This faction**. **Hide** a bank character so it does not count.
- **At login,** one chat line tells you what waits on your other characters. **While you play,** a notice card with a sound tells you once when a cooldown is ready or rested XP is full on any character, and **Show** opens the list. It can also warn some minutes before a cooldown is ready. Turn off the alerts of one cooldown with the switch on its row, or of one character with the switch under the list; hidden characters can alert too if you want.
- **The ready icon** on the screen lights up while a cooldown is ready on any character (turn it on and place it with **Unlock frames** in the toolkit). The toolkit's minimap button for Chores lists what is ready in its tooltip.
- **More about each character:** item level, auctions on sale, sold or ended (seen at the auction house), the money earned this week, and the **Reputation** tab with every faction and which character is best with it.
- **Settings:** switch each task off, and choose when gear needs repair, how few free slots count as full and how early mail warns you.
- Gulli Tooltip reads the bags and bank that Chores saves, to show what your other characters hold.

<p align="center"><img src="overview.png" alt="All characters" width="560"></p>

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Chores comes with it.

**By hand:** download `Gulli-Chores-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. Log in with each character once.
2. Type `/gch`, or open it from `/gulli`.
3. Pick a character on the left, open **Cooldowns** to see who can craft now, or **Overview** for all of them.
4. Open the mailbox and the bank once on each character, so the mail times and the bank are known.

## FAQ

<details>
<summary><b>The trainer line does not go away</b></summary>

Open the trainer window once. The addon then knows you visited it at this level.
</details>

<details>
<summary><b>The mail warning or the bank is missing</b></summary>

The game shows mail times only at the mailbox, and the bank only at the bank. Open them once on that character.
</details>

<details>
<summary><b>A crafting cooldown is missing</b></summary>

Log in on that character once, and open its profession window or make the craft once. Then the addon knows the recipe and its cooldown, counts it down by itself and shows it on every character.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
