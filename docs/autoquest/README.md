<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-AutoQuest</h1>

<p align="center"><b>Takes and hands in quests for you. You still pick the reward when there is a choice.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=AutoQuest-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="560"></p>

---

Talking to a quest giver takes four or five taps. On a phone that adds up. Gulli Auto Quest does them for you.

## Features

- **Takes quests** when you talk to a quest giver.
- **Hands in finished quests,** before it takes new ones.
- **Skips gray quests** that give you almost no experience. You can turn that off.
- **Your rewards stay your choice.** When a quest has more than one reward, it waits for you and marks the one that sells for the most. A switch lets it take that one for you.
- **No surprise costs.** A quest that asks for gold is never handed in on its own, and a quest that takes cloth, ore or other non-quest items waits for you (a switch changes that).
- **Pause without a keyboard.** A **Pause** switch (also in `/gulli`), a **5 min** button, and a pause key you choose: Shift, Ctrl, Alt or none.
- **Ignore list.** Ignore an NPC or a quest with one tap in the **Ignored** tab, or `/gaq ignore` at an NPC. Remove them from the list there too.
- **A key and a button for quest mobs.** Set a key on the Rules tab, or show the quest mob button on the screen (switch it on and place it with **Unlock frames** in the hub). A press targets the nearest living mob that your quests still need in the zone you are in: mobs to kill, and mobs that drop an item you still collect (for example Gnoll Paw 2/8). A quest from another zone counts too for its mobs that live here (Super Sticky from Tanaris in Un'Goro Crater), and only the mobs of the zone you are in are looked for. Press again while it lives and you get the next mob of the same kind; after a kill the next press tries another kind. The kinds at the top of the list (the ones you fight or just killed) come up more often, and every kind still gets its turn. Under the button is a short list: one row per mob with how many you have killed (for example 3/10) and its face once you have seen it. The mobs you are fighting or just killed come first. It shows 3 rows; choose 0 to 8 under **Rows under the button** on the Rules tab. The button shows the face of the mob its next press looks for. Click a row to target that mob. It never keeps a corpse. It works at the range the game lets you target, and it reads the names from your quest objectives, so it follows your log by itself. Right-click the key button to clear the key.
- **Quest items used for you.** When a quest gives you an item to use on its mob, the key uses it for you: it finds the mob and uses the item on it, so you do not look for it in your bags. The first press only finds the mob and checks that the item works on it; after that one press does both. The item's picture stands on the mob's row. Too far away? Step closer and press again. A mob that just had the item is passed over for the next one. In a fight that began with such a mob, every press uses the item on your target, but an item that can run out is kept for you to use. When a quest asks for more than one thing, or its item is for the ground, yourself or a corpse, you use the item yourself. Turn it off under **Use the quest item** on the Rules tab.
- **Escorts wait for you in a group.** An escort or event quest ties up its NPC once one player starts it, so in a group Auto Quest leaves it for you to take when everyone is ready (Gulli Party Quests shows who is). Alone it takes them as before.
- **Items that start a quest.** When an item that starts a quest comes into your bags, a card shows it, so you do not miss it with fast loot. Right-click the item in your bags to start the quest. In a fight the card waits until the fight is over. Each item is told once until you leave the game, and never when you have the quest or did it already. Turn it off under **Quest starter items** on the Rules tab.
- **Quests from your group** are accepted only when you turn that on (escorts can start without warning).
- **Rules.** Skip elite, dungeon and raid, or group quests; keep some quest log places free; go on by itself through talk where an NPC gives one chat line (on at first; never a vendor, flight master, trainer, bank or inn line; Shift skips it).
- **See what it did.** Taken, handed in and clicks saved for this session (a `/reload`, a dungeon and a quick relog keep them), a line in the Gulli Toolkit feed, and a chat line if you want.
- **Undo.** **Abandon last** drops the last quest it took for you.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Auto Quest comes with it.

**By hand:** download `Gulli-AutoQuest-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. It works on its own.
2. Type `/gaq` to change what it does. `/gaq pause` turns the pause on or off.

## FAQ

<details>
<summary><b>It took a quest I did not want</b></summary>

Press **Abandon last** in `/gaq`. To stop it at that NPC for good, open the **Ignored** tab and press **Ignore** with the NPC's name.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
