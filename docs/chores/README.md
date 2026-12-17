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

- **Every character.** Each one saves its state when you play it. Two characters with the same first name are kept apart by their surname.
- **What waits.** Mail with items or money that runs out soon, ready crafting cooldowns (transmutes, Mooncloth, Cured Rugged Hide, the Salt Shaker, Dedicated Study), auctions that ended, new spells at the trainer (on even levels), a profession at its rank limit, new mail, full rested XP, gear to repair and full bags.
- **Not for this character.** A bank character always has mail and full bags. Tap the cross on a task (or right-click it) and that kind of task is gone for this one character. The last row of its list counts what you took away; tap it to bring them back.
- **Rested XP keeps growing** while you are away, and the card tells you when it is full. With the Legacy talent **Well Rested** it grows faster and holds more: the tile then says **Rested 120%** (at 5/5) with the percent lit in blue, and its tooltip says why. The tile shows how much you have against how much it can hold, such as **93% / 180%** of a level.
- **The card** of a character: four tiles with rested XP, money, the hearthstone and its home, and played time; each profession with a bar (yellow when the rank is full and the trainer waits), and under it its crafting cooldowns: **Ready**, or how long they still need; letters with items, cash on delivery letters, and auctions when there are some; the saved raids and dungeons as small tiles with the raid's picture, the time until the reset and the bosses killed. Write a **note** (bank, crafter...).
- **Cooldowns:** the crafting cooldowns of all your characters in one list, in three groups: **Ready now**, **Within a day** and **Later**. Log in, craft, log out, go to the next one. On top: how many characters you need to visit. Tap a row to open that character. A cooldown that has waited a day or more says for how long (**Ready for 2 d**). Transmutes, Mooncloth, Cured Rugged Hide and the Salt Shaker are known, and so is **Dedicated Study**, the Legacy talent that raises a profession once in 23 hours, on each character that took it; a cooldown of another recipe joins when you open that profession's window while it runs, or when [Craft Profit](../craftprofit/README.md) has seen it.
- **Overview:** every character in one table: level, rested XP, money, gear, free slots, next cooldown and tasks. Tap a column head to sort; a small arrow shows the order. Colours show what needs you: gear from 90% and more than 10 free slots are green, gear under your repair limit, fewer than 5 slots and 6 or more tasks are red, the rest in between is yellow. Money shows in gold, silver and copper colours. Under it, all your money (per region when you play in more than one: EU, US or CH) and what you earned this week. **Show hidden** adds your hidden characters to the table.
- **Reputation:** a table with a column for each character, so you see at once who stands where with a faction. Type in the search box to find a faction.
- Show **All** characters, **This region** or **This faction**. **Hide** a bank character so it does not count. A character you deleted or renamed can be removed with **Forget character**: Chores asks first, and only **Yes, forget** removes it. The character you play cannot be forgotten.
- **At login,** one chat line tells you what waits on your other characters. A notice card comes on top only when something cannot wait: mail on another character that runs out within a day.
- **While you play,** each thing is told once, when it happens: a cooldown that became ready (on this character too, so you can craft at once), mail on another character that is about to run out, its auctions that ended and its rested XP that became full. It can also warn some minutes before a cooldown is ready. Nothing is told in a fight; it comes right after it.
- **You choose how:** a line in chat, a notice card on the screen, a sound, or all of them. One switch turns everything told while you play off. The card names the character on top and says under it what is ready, or in how many minutes it will be. **Pause between notices** says how often a card may come: every 15 minutes at first, up to every 4 hours, or with no pause. What gets ready meanwhile waits and comes together in one card; the chat line is always said at once. **Remind of what waits** brings the list back while something on it is not done: every hour at first, or every 15, 20 or 30 minutes, every 2 hours, or never. **Try an alert** shows you what it looks like. Turn off the alerts of one cooldown with the switch on its row, or of one character with the switch on its card; hidden characters can alert too if you want.
- **The ready icon** on the screen lights up while a cooldown is ready on any character (turn it on and place it with **Unlock frames** in the toolkit). Its ring is green when this character has something ready and yellow when only another one has. The toolkit's minimap button for Chores lists what is ready in its tooltip.
- **More about each character:** item level, auctions on sale, sold or ended (seen at the auction house), and the money earned this week.
- **Settings:** switch each task off, and choose when gear needs repair, how few free slots count as full and how early mail warns you. Each limit stands beside its task.
- Gulli Tooltip reads the bags and bank that Chores saves, to show what your other characters hold.

<p align="center"><img src="cooldowns.png" alt="The cooldowns of all characters" width="560"></p>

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

A cooldown shows the wrong time? Point at the Salt Shaker (or the spell) on that character: the addon reads the game's own cooldown again and puts its count right, on every character's list. A running cooldown the game shows always wins over the addon's own count.
</details>

<details>
<summary><b>A character I deleted is still in the list</b></summary>

Pick it and press **Hide character**; a hidden one shows again with **Show hidden** in the Overview, or pick it in the list and press **Show character**. To remove it for good, press **Forget character** and answer **Yes, forget**. This cannot be undone.
</details>

<details>
<summary><b>The notice card comes too often</b></summary>

Open **Settings** in the window and set **Pause between notices** to a longer time, up to 4 hours. Nothing is lost: what gets ready meanwhile comes together in the next card, and the chat line is said at once.
</details>

<details>
<summary><b>I do not want alerts</b></summary>

Open **Settings** in the window and turn **Alerts while I play** off. The line at login has its own switch.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
